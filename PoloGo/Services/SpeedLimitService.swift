import Foundation
import CoreLocation
import Combine

/// Bulunulan yolun hız sınırı. Veriler OpenStreetMap'ten (Overpass API) gelir: araç çevresindeki
/// ~400 m içindeki yollar indirilir ve her GPS ölçümünde araç en yakın, yönü uyan yola eşlenir.
/// Ağ isteği yalnızca araç indirilen bölgenin kenarına yaklaşınca yapılır.
final class SpeedLimitService: ObservableObject {
    /// km/h; bilinmiyorsa nil
    @Published private(set) var limit: Int?
    /// Etikette yazmıyor, yol türünden Türkiye yasal sınırı kullanıldı
    @Published private(set) var isInferred = false
    @Published private(set) var roadName: String?
    /// Sınır aşılıyor (tolerans dahil)
    @Published private(set) var isOver = false

    /// Uyarı sesi (AppModel bağlar)
    var warn: ((Int) -> Void)?

    private struct Way {
        let id: Int
        let pts: [CLLocationCoordinate2D]
        let forward: Int?
        let backward: Int?
        let inferred: Bool
        let oneway: Int        // 0: çift yön, 1: çizim yönünde, -1: ters
        let name: String?
        let highway: String
    }

    private var ways: [Way] = []
    private var fetchCenter: CLLocation?
    private var fetching = false
    private var lastFetchAttempt = Date.distantPast
    private var currentWayID: Int?
    private var overSince: Date?
    private var warnedFor: Int?

    private let radius: Double = 420
    private static let endpoints = [
        "https://overpass-api.de/api/interpreter",
        "https://overpass.kumi.systems/api/interpreter"
    ]
    private var endpointIndex = 0

    var enabled: Bool { UserDefaults.standard.object(forKey: "speedLimit.enabled") as? Bool ?? true }

    // MARK: Konum

    func update(location: CLLocation, speedKmh: Double, course: Double) {
        guard enabled, location.horizontalAccuracy >= 0, location.horizontalAccuracy < 60 else { return }
        if let c = fetchCenter, location.distance(from: c) < radius - 140 {
            // bölge içinde
        } else if !fetching && Date().timeIntervalSince(lastFetchAttempt) > 6 {
            fetch(around: location)
        }
        match(location: location, course: speedKmh > 6 ? course : -1)
        evaluate(speedKmh: speedKmh)
    }

    private func evaluate(speedKmh: Double) {
        guard let limit else {
            if isOver { isOver = false }
            overSince = nil
            return
        }
        let tolerance = UserDefaults.standard.object(forKey: "speedLimit.tolerance") as? Double ?? 5
        let over = speedKmh > Double(limit) + tolerance
        if over {
            if overSince == nil { overSince = Date() }
            // 2 sn boyunca aşılırsa uyar (anlık GPS sıçramalarında ötmesin)
            if Date().timeIntervalSince(overSince!) >= 2 {
                if !isOver { isOver = true }
                if warnedFor != limit {
                    warnedFor = limit
                    let voice = UserDefaults.standard.object(forKey: "speedLimit.voice") as? Bool ?? true
                    if voice { warn?(limit) }
                }
            }
        } else {
            overSince = nil
            if isOver { isOver = false }
            // sınırın 5 km/h altına inince bir sonraki aşımda yeniden uyar
            if speedKmh < Double(limit) - 5 { warnedFor = nil }
        }
    }

    // MARK: Eşleme

    private func match(location: CLLocation, course: Double) {
        guard !ways.isEmpty else { return }
        let here = location.coordinate
        let cosLat = cos(here.latitude * .pi / 180)
        func xy(_ c: CLLocationCoordinate2D) -> (Double, Double) {
            ((c.longitude - here.longitude) * 111_320 * cosLat, (c.latitude - here.latitude) * 111_320)
        }

        var best: (way: Way, score: Double, dist: Double, alongForward: Bool)?
        for w in ways {
            guard w.pts.count > 1 else { continue }
            var a = xy(w.pts[0])
            for i in 1..<w.pts.count {
                let b = xy(w.pts[i])
                let dx = b.0 - a.0, dy = b.1 - a.1
                let len2 = dx * dx + dy * dy
                var t = len2 > 0 ? -(a.0 * dx + a.1 * dy) / len2 : 0
                t = min(max(t, 0), 1)
                let px = a.0 + t * dx, py = a.1 + t * dy
                let d = (px * px + py * py).squareRoot()
                if d < 35 {
                    var score = d
                    var forward = true
                    if course >= 0 && len2 > 1 {
                        var segB = atan2(dx, dy) * 180 / .pi
                        if segB < 0 { segB += 360 }
                        var diff = abs(course - segB).truncatingRemainder(dividingBy: 360)
                        if diff > 180 { diff = 360 - diff }
                        forward = diff <= 90
                        let undirected = min(diff, 180 - diff)      // 0…90
                        score += undirected / 90 * 22
                        if (w.oneway == 1 && !forward) || (w.oneway == -1 && forward) { score += 30 }
                    }
                    if w.id == currentWayID { score -= 4 }          // gereksiz yol değişimini önle
                    if best == nil || score < best!.score { best = (w, score, d, forward) }
                }
                a = b
            }
        }

        guard let best, best.dist < 28 else {
            // yol bulunamadı: 3 ölçüm boyunca sınırı koru, sonra temizle
            missCount += 1
            if missCount > 3 { setLimit(nil, inferred: false, name: nil); currentWayID = nil }
            return
        }
        missCount = 0
        currentWayID = best.way.id
        let value = best.alongForward ? (best.way.forward ?? best.way.backward) : (best.way.backward ?? best.way.forward)
        setLimit(value, inferred: best.way.inferred, name: best.way.name)
    }

    private var missCount = 0

    private func setLimit(_ value: Int?, inferred: Bool, name: String?) {
        if limit != value { limit = value; warnedFor = nil }
        if isInferred != inferred { isInferred = inferred }
        if roadName != name { roadName = name }
    }

    // MARK: Overpass

    private func fetch(around location: CLLocation) {
        fetching = true
        lastFetchAttempt = Date()
        let c = location.coordinate
        let query = """
        [out:json][timeout:12];
        way(around:\(Int(radius)),\(String(format: "%.6f", c.latitude)),\(String(format: "%.6f", c.longitude)))
        [highway~"^(motorway|motorway_link|trunk|trunk_link|primary|primary_link|secondary|secondary_link|tertiary|tertiary_link|unclassified|residential|living_street|service|road)$"];
        out tags geom;
        """
        guard let url = URL(string: Self.endpoints[endpointIndex % Self.endpoints.count]) else { fetching = false; return }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.setValue("PoloGo/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        let body = "data=" + (query.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
        req.httpBody = body.data(using: .utf8)

        URLSession.shared.dataTask(with: req) { [weak self] data, response, _ in
            let ok = (response as? HTTPURLResponse)?.statusCode == 200
            let parsed = ok ? data.flatMap(Self.parse) : nil
            DispatchQueue.main.async {
                guard let self else { return }
                self.fetching = false
                if let parsed {
                    self.ways = parsed
                    self.fetchCenter = location
                } else {
                    self.endpointIndex += 1      // sıradaki sunucuyu dene
                }
            }
        }.resume()
    }

    private struct Response: Decodable {
        struct Element: Decodable {
            let id: Int
            let tags: [String: String]?
            let geometry: [Pt]?
        }
        struct Pt: Decodable { let lat: Double; let lon: Double }
        let elements: [Element]
    }

    private static func parse(_ data: Data) -> [Way]? {
        guard let r = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        return r.elements.compactMap { e in
            guard let tags = e.tags, let hw = tags["highway"], let geom = e.geometry, geom.count > 1 else { return nil }
            var oneway = 0
            switch tags["oneway"] {
            case "yes", "true", "1": oneway = 1
            case "-1", "reverse": oneway = -1
            default: oneway = (hw == "motorway" || hw == "motorway_link" || tags["junction"] == "roundabout") ? 1 : 0
            }
            let both = parseSpeed(tags["maxspeed"]) ?? parseSpeed(tags["maxspeed:type"]) ?? parseSpeed(tags["source:maxspeed"])
            var fwd = parseSpeed(tags["maxspeed:forward"]) ?? both
            var bwd = parseSpeed(tags["maxspeed:backward"]) ?? both
            var inferred = false
            if fwd == nil && bwd == nil, let d = legalDefault(hw, tags: tags) {
                fwd = d; bwd = d; inferred = true
            }
            return Way(id: e.id, pts: geom.map { .init(latitude: $0.lat, longitude: $0.lon) },
                       forward: fwd, backward: bwd, inferred: inferred, oneway: oneway,
                       name: tags["name"] ?? tags["ref"], highway: hw)
        }
    }

    /// "50", "50 mph", "TR:urban" …
    static func parseSpeed(_ raw: String?) -> Int? {
        guard let raw = raw?.trimmingCharacters(in: .whitespaces).lowercased(), !raw.isEmpty else { return nil }
        switch raw {
        case "tr:urban": return 50
        case "tr:rural": return 90
        case "tr:trunk": return 110
        case "tr:motorway": return 120
        case "tr:living_street": return 20
        default: break
        }
        let first = raw.split(separator: ";").first.map(String.init) ?? raw
        let digits = first.prefix { $0.isNumber }
        guard let v = Int(digits), v > 0, v <= 160 else { return nil }
        if first.contains("mph") { return Int((Double(v) * 1.609).rounded()) }
        return v
    }

    /// Etiket yoksa Türkiye'de otomobil için yasal sınır, yalnızca yol türü kesin bir sınır veriyorsa
    private static func legalDefault(_ highway: String, tags: [String: String]) -> Int? {
        switch highway {
        case "motorway": return 120          // otoyol
        case "living_street": return 20      // yaya öncelikli yol
        case "residential": return 50        // yerleşim yeri içi sokak
        default: return nil                  // ana yollarda tahmin yürütme
        }
    }
}
