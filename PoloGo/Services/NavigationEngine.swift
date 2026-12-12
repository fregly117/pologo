import Foundation
import MapKit
import CoreLocation
import Combine

struct SavedPlace: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var subtitle: String
    var latitude: Double
    var longitude: Double

    var coordinate: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) }

    var mapItem: MKMapItem {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate))
        item.name = name
        return item
    }

    init(item: MKMapItem) {
        name = item.name ?? "Konum"
        subtitle = item.placemark.title ?? ""
        latitude = item.placemark.coordinate.latitude
        longitude = item.placemark.coordinate.longitude
    }
}

/// Arama, rota ve adım adım sesli navigasyon (MapKit).
final class NavigationEngine: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    // Arama
    @Published var query = "" { didSet { updateCompleter() } }
    @Published private(set) var completions: [MKLocalSearchCompletion] = []

    // Rota
    @Published private(set) var route: MKRoute?
    @Published private(set) var destination: MKMapItem?
    @Published private(set) var transport: MKDirectionsTransportType = .automobile
    @Published private(set) var legIndex = 0
    @Published private(set) var distanceToManeuver: CLLocationDistance = 0
    @Published private(set) var remainingDistance: CLLocationDistance = 0
    @Published private(set) var remainingTime: TimeInterval = 0
    @Published private(set) var isCalculating = false
    /// Rotanın araçtan ileriye doğru yönü (derece, -1: bilinmiyor). Dururken kamerayı rotaya çevirmek için.
    @Published private(set) var routeBearing: Double = -1
    @Published private(set) var routeRevision = 0

    // Kayıtlı yerler
    @Published var home: SavedPlace? { didSet { Self.store(home, key: "nav.home") } }
    @Published var work: SavedPlace? { didSet { Self.store(work, key: "nav.work") } }
    @Published private(set) var recents: [SavedPlace] = []

    /// Sesli yönlendirme metni (AppModel bağlar)
    var speak: ((String) -> Void)?
    /// Kullanıcıya kısa bildirim (AppModel bağlar)
    var onMessage: ((String) -> Void)?

    var isNavigating: Bool { route != nil }
    var arrivalDate: Date { Date().addingTimeInterval(remainingTime) }

    var upcomingInstruction: String {
        guard let r = route else { return "" }
        let next = legIndex + 1
        if next < r.steps.count {
            let text = r.steps[next].instructions.trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty { return text }
        }
        return "Varış noktası"
    }

    var afterInstruction: String? {
        guard let r = route else { return nil }
        let i = legIndex + 2
        guard i < r.steps.count else { return nil }
        let text = r.steps[i].instructions.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// Sonraki manevranın simgesi. Yön, talimat metninden değil rotanın geometrisinden hesaplanır
    /// (Apple'ın Türkçe metni dönel kavşaklarda ve bazı dönüşlerde yanlış yön veriyordu).
    var maneuver: Maneuver {
        guard let r = route else { return .straight }
        let next = legIndex + 1
        if next >= r.steps.count { return .arrive }
        return next < maneuvers.count ? maneuvers[next] : Maneuver.fromText(upcomingInstruction)
    }

    /// "Sonra" satırındaki manevra
    var afterManeuver: Maneuver? {
        guard let r = route else { return nil }
        let i = legIndex + 2
        guard i < r.steps.count else { return nil }
        if i == r.steps.count - 1 && r.steps[i].distance < 1 { return .arrive }
        return i < maneuvers.count ? maneuvers[i] : Maneuver.fromText(r.steps[i].instructions)
    }

    var maneuverSymbol: String { maneuver.symbol }

    /// Rotaya oturtulmuş son konum (araç işaretinin akıcı ve yolun üstünde gitmesi için)
    private(set) var snapped: (coordinate: CLLocationCoordinate2D, bearing: Double)?

    private let completer = MKLocalSearchCompleter()
    private var lastLocation: CLLocation?
    private var lastRegionUpdate = Date.distantPast

    // Rota geometrisi (metre cinsinden rota boyunca mesafe)
    private var points: [MKMapPoint] = []
    private var cumulative: [Double] = []
    private var legEndIndex: [Int] = []
    private var maneuvers: [Maneuver] = []
    private var lastSegment = 0

    private var announced: Set<String> = []
    private var offRouteCount = 0
    private var lastReroute = Date.distantPast

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = [.address, .pointOfInterest]
        home = Self.load("nav.home")
        work = Self.load("nav.work")
        recents = Self.loadRecents()
    }

    // MARK: Arama

    private func updateCompleter() {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty {
            completer.cancel()
            completions = []
        } else {
            completer.queryFragment = q
        }
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        completions = Array(completer.results.prefix(12))
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        completions = []
    }

    private func searchRegion() -> MKCoordinateRegion? {
        guard let loc = lastLocation else { return nil }
        return MKCoordinateRegion(center: loc.coordinate, latitudinalMeters: 120_000, longitudinalMeters: 120_000)
    }

    /// Öneriyi gerçek konuma çevirir.
    func resolve(_ completion: MKLocalSearchCompletion, done: @escaping (MKMapItem?) -> Void) {
        let request = MKLocalSearch.Request(completion: completion)
        if let region = searchRegion() { request.region = region }
        MKLocalSearch(request: request).start { response, _ in
            DispatchQueue.main.async { done(response?.mapItems.first) }
        }
    }

    /// Serbest metin araması; bulamazsa sıradaki adayı dener.
    func search(candidates: [String], done: @escaping (MKMapItem?) -> Void) {
        let list = candidates.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard let first = list.first else { done(nil); return }
        let rest = Array(list.dropFirst())
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = first
        if let region = searchRegion() { request.region = region }
        MKLocalSearch(request: request).start { [weak self] response, _ in
            DispatchQueue.main.async {
                if let item = response?.mapItems.first {
                    done(item)
                } else if let self, !rest.isEmpty {
                    self.search(candidates: rest, done: done)
                } else {
                    done(nil)
                }
            }
        }
    }

    func select(_ completion: MKLocalSearchCompletion) {
        isCalculating = true
        resolve(completion) { [weak self] item in
            guard let self else { return }
            if let item {
                self.navigate(to: item)
            } else {
                self.isCalculating = false
                self.onMessage?("Konum bulunamadı")
            }
        }
    }

    // MARK: Rota

    func navigate(to item: MKMapItem, transport: MKDirectionsTransportType = .automobile, isReroute: Bool = false) {
        let request = MKDirections.Request()
        if let loc = lastLocation, isReroute {
            let src = MKMapItem(placemark: MKPlacemark(coordinate: loc.coordinate))
            request.source = src
        } else {
            request.source = MKMapItem.forCurrentLocation()
        }
        request.destination = item
        request.transportType = transport
        request.requestsAlternateRoutes = false
        isCalculating = true
        MKDirections(request: request).calculate { [weak self] response, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isCalculating = false
                guard let r = response?.routes.first else {
                    if !isReroute { self.onMessage?("Rota oluşturulamadı") }
                    return
                }
                self.transport = transport
                self.destination = item
                self.apply(r)
                if isReroute {
                    self.speak?("Rota yeniden hesaplandı.")
                } else {
                    self.addRecent(item)
                    self.routeRevision += 1
                    let name = item.name ?? "Hedef"
                    self.speak?("\(name) için rota hazır. \(TR.distance(r.distance, spoken: true)), yaklaşık \(TR.spokenDuration(r.expectedTravelTime)).")
                }
                if let loc = self.lastLocation { self.update(location: loc) }
            }
        }
    }

    func end(announce: Bool = false) {
        routeBearing = -1
        route = nil
        destination = nil
        points = []
        cumulative = []
        legEndIndex = []
        maneuvers = []
        snapped = nil
        announced = []
        legIndex = 0
        distanceToManeuver = 0
        remainingDistance = 0
        remainingTime = 0
        if announce { speak?("Navigasyon sonlandırıldı.") }
    }

    private func apply(_ r: MKRoute) {
        route = r
        points = Self.mapPoints(of: r.polyline)
        var cum = [Double](repeating: 0, count: points.count)
        if points.count > 1 {
            for i in 1..<points.count { cum[i] = cum[i - 1] + points[i - 1].distance(to: points[i]) }
        }
        cumulative = cum

        // Her adımın bittiği noktanın rota üzerindeki indeksi
        var ends: [Int] = []
        var from = 0
        for step in r.steps {
            let stepPts = Self.mapPoints(of: step.polyline)
            guard let target = stepPts.last, !points.isEmpty else { ends.append(from); continue }
            var best = from
            var bestD = Double.greatestFiniteMagnitude
            var j = from
            while j < points.count {
                let d = points[j].distance(to: target)
                if d < bestD { bestD = d; best = j }
                if bestD < 0.5 && d > 200 { break }
                j += 1
            }
            ends.append(best)
            from = best
        }
        if !ends.isEmpty { ends[ends.count - 1] = max(0, points.count - 1) }
        legEndIndex = ends
        maneuvers = computeManeuvers(r)

        lastSegment = 0
        legIndex = 0
        announced = []
        offRouteCount = 0
        remainingDistance = r.distance
        remainingTime = r.expectedTravelTime
        distanceToManeuver = ends.first.map { cum.isEmpty ? 0 : cum[$0] } ?? r.distance
    }

    // MARK: Konum güncellemesi (her GPS ölçümünde)

    func update(location: CLLocation) {
        lastLocation = location
        if Date().timeIntervalSince(lastRegionUpdate) > 60 {
            lastRegionUpdate = Date()
            completer.region = MKCoordinateRegion(center: location.coordinate,
                                                  latitudinalMeters: 60_000, longitudinalMeters: 60_000)
        }
        guard let r = route, points.count > 1, !legEndIndex.isEmpty, let p = project(location) else {
            snapped = nil
            return
        }
        let snapLimit: Double = transport == .walking ? 12 : 28
        if p.offset < snapLimit && location.horizontalAccuracy < 40 {
            snapped = (coordinate(atAlong: p.along), bearing(fromAlong: p.along - 8, toAlong: p.along + 18))
        } else {
            snapped = nil
        }

        // Rotadan çıkma → yeniden hesapla
        if p.offset > (transport == .walking ? 40 : 60) && location.horizontalAccuracy < 35 {
            offRouteCount += 1
            if offRouteCount >= 4, Date().timeIntervalSince(lastReroute) > 12, let dest = destination {
                lastReroute = Date()
                offRouteCount = 0
                navigate(to: dest, transport: transport, isReroute: true)
            }
        } else {
            offRouteCount = 0
        }

        let total = cumulative.last ?? r.distance
        let remaining = max(0, total - p.along)
        remainingDistance = remaining
        remainingTime = r.expectedTravelTime * remaining / max(total, 1)

        // Varış
        if remaining < (transport == .walking ? 15 : 30) {
            let name = destination?.name ?? "Hedefinize"
            speak?(name == "Hedefinize" ? "Hedefinize ulaştınız." : "\(name) noktasına ulaştınız.")
            end()
            return
        }

        // Hangi adımdayız
        var leg = legEndIndex.count - 1
        for (i, e) in legEndIndex.enumerated() where e > p.segment {
            leg = i
            break
        }
        // sıfır uzunluklu başlangıç adımlarını atla
        while leg < legEndIndex.count - 1 && cumulative[legEndIndex[leg]] - p.along < 1 { leg += 1 }

        if leg != legIndex { legIndex = leg }
        routeBearing = bearingAhead(fromSegment: p.segment, along: p.along)
        let endIdx = legEndIndex[min(leg, legEndIndex.count - 1)]
        distanceToManeuver = max(0, cumulative[endIdx] - p.along)

        announce(speedKmh: max(0, location.speed * 3.6))
    }

    private func announce(speedKmh: Double) {
        guard route != nil else { return }
        let d = distanceToManeuver
        let walking = transport == .walking
        let far: Double = walking ? 120 : (speedKmh > 80 ? 1200 : 600)
        let near: Double = walking ? 25 : max(70, speedKmh / 3.6 * 7)
        let instruction = upcomingInstruction
        let key = "\(legIndex)"

        if d <= near {
            if !announced.contains(key + "n") {
                announced.insert(key + "n")
                announced.insert(key + "f")
                speak?(instruction)
            }
        } else if d <= far {
            if !announced.contains(key + "f") && d > near * 1.8 {
                announced.insert(key + "f")
                speak?("\(TR.distance(d, spoken: true)) sonra, \(instruction)")
            }
        } else if !announced.contains(key + "c") && d > 2000 {
            announced.insert(key + "c")
            if legIndex > 0 { speak?("\(TR.distance(d, spoken: true)) boyunca devam edin.") }
        }
    }

    /// Konumu rotaya izdüşürür: (segment indeksi, rota başından mesafe, rotaya uzaklık)
    private func project(_ location: CLLocation) -> (segment: Int, along: Double, offset: Double)? {
        let target = MKMapPoint(location.coordinate)
        let n = points.count
        guard n > 1 else { return nil }

        func scan(_ lo: Int, _ hi: Int) -> (Int, Double, Double) {
            var bestSeg = lo, bestAlong = 0.0, bestD = Double.greatestFiniteMagnitude
            var i = lo
            while i < hi {
                let a = points[i], b = points[i + 1]
                let dx = b.x - a.x, dy = b.y - a.y
                let len2 = dx * dx + dy * dy
                var t = len2 > 0 ? ((target.x - a.x) * dx + (target.y - a.y) * dy) / len2 : 0
                t = min(max(t, 0), 1)
                let proj = MKMapPoint(x: a.x + t * dx, y: a.y + t * dy)
                let d = proj.distance(to: target)
                if d < bestD {
                    bestD = d
                    bestSeg = i
                    bestAlong = cumulative[i] + t * (cumulative[i + 1] - cumulative[i])
                }
                i += 1
            }
            return (bestSeg, bestAlong, bestD)
        }

        let lo = max(0, lastSegment - 15)
        let hi = min(n - 1, lastSegment + 600)
        var result = scan(lo, hi)
        if result.2 > 80 { result = scan(0, n - 1) }
        lastSegment = result.0
        return (result.0, result.1, result.2)
    }

    /// İzdüşüm noktasından ~40 m ilerideki rota noktasına olan yön
    private func bearingAhead(fromSegment seg: Int, along: Double) -> Double {
        guard seg < points.count - 1 else { return -1 }
        let startPoint = points[seg]
        var j = seg + 1
        while j < points.count - 1 && cumulative[j] - along < 40 { j += 1 }
        return Self.bearing(startPoint.coordinate, points[j].coordinate)
    }

    // MARK: Yardımcılar

    static func mapPoints(of polyline: MKPolyline) -> [MKMapPoint] {
        let n = polyline.pointCount
        guard n > 0 else { return [] }
        let ptr = polyline.points()
        return (0..<n).map { ptr[$0] }
    }

    // MARK: Manevra geometrisi

    /// Rota başından `along` metre ilerideki nokta
    private func mapPoint(atAlong along: Double) -> MKMapPoint {
        guard let last = cumulative.last, points.count > 1 else { return points.first ?? MKMapPoint() }
        let a = min(max(along, 0), last)
        var lo = 0, hi = cumulative.count - 1
        while hi - lo > 1 {
            let mid = (lo + hi) / 2
            if cumulative[mid] <= a { lo = mid } else { hi = mid }
        }
        let span = cumulative[hi] - cumulative[lo]
        let t = span > 0 ? (a - cumulative[lo]) / span : 0
        let p = points[lo], q = points[hi]
        return MKMapPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t)
    }

    func coordinate(atAlong along: Double) -> CLLocationCoordinate2D {
        mapPoint(atAlong: along).coordinate
    }

    private func bearing(fromAlong a: Double, toAlong b: Double) -> Double {
        Self.bearing(mapPoint(atAlong: a).coordinate, mapPoint(atAlong: b).coordinate)
    }

    static func bearing(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let lat1 = a.latitude * .pi / 180, lat2 = b.latitude * .pi / 180
        let dLon = (b.longitude - a.longitude) * .pi / 180
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        let deg = atan2(y, x) * 180 / .pi
        return deg < 0 ? deg + 360 : deg
    }

    /// Her adımın başındaki manevrayı rotanın çizgisinden hesaplar: girişteki yön ile
    /// çıkıştaki yön arasındaki açı (Türkiye: sağdan trafik, dönel kavşak saat yönünün tersine).
    private func computeManeuvers(_ r: MKRoute) -> [Maneuver] {
        var list: [Maneuver] = []
        for (k, step) in r.steps.enumerated() {
            let text = step.instructions
            if k == 0 { list.append(.straight); continue }
            if k == r.steps.count - 1 && step.distance < 1 { list.append(.arrive); continue }
            let startIdx = legEndIndex[min(k - 1, legEndIndex.count - 1)]
            let a = cumulative.isEmpty ? 0 : cumulative[startIdx]
            let len = max(step.distance, 1)
            let prevLen = max(r.steps[k - 1].distance, 1)
            let back = min(30, prevLen * 0.9)
            if back < 8 || a < 8 {
                // önceki adım çok kısa (ör. başlangıç): yön ölçülemez, metne güven
                list.append(Maneuver.fromText(text)); continue
            }
            let inB = bearing(fromAlong: a - back, toAlong: a - min(3, back * 0.2))
            let folded = TR.fold(text)
            let roundabout = folded.contains("donel") || folded.contains("kavsak") || folded.contains("roundabout")
            let outB: Double
            if roundabout {
                // Kavşaktan çıkıştan sonraki yol yönü (kavşak içi kıvrımı atla)
                let x = min(len, 140)
                outB = bearing(fromAlong: a + max(x - 30, x * 0.6), toAlong: a + x)
            } else {
                let x = min(len, 32)
                outB = bearing(fromAlong: a + min(3, x * 0.2), toAlong: a + x)
            }
            var delta = outB - inB
            while delta > 180 { delta -= 360 }
            while delta <= -180 { delta += 360 }
            list.append(Maneuver.resolve(delta: delta, text: text, roundabout: roundabout))
        }
        return list
    }

    private func addRecent(_ item: MKMapItem) {
        let place = SavedPlace(item: item)
        var list = recents.filter {
            !($0.name == place.name && abs($0.latitude - place.latitude) < 0.0005 && abs($0.longitude - place.longitude) < 0.0005)
        }
        list.insert(place, at: 0)
        recents = Array(list.prefix(10))
        if let data = try? JSONEncoder().encode(recents) {
            UserDefaults.standard.set(data, forKey: "nav.recents")
        }
    }

    func removeRecent(_ place: SavedPlace) {
        recents.removeAll { $0.id == place.id }
        if let data = try? JSONEncoder().encode(recents) {
            UserDefaults.standard.set(data, forKey: "nav.recents")
        }
    }

    private static func loadRecents() -> [SavedPlace] {
        guard let data = UserDefaults.standard.data(forKey: "nav.recents") else { return [] }
        return (try? JSONDecoder().decode([SavedPlace].self, from: data)) ?? []
    }

    private static func store(_ place: SavedPlace?, key: String) {
        if let place, let data = try? JSONEncoder().encode(place) {
            UserDefaults.standard.set(data, forKey: key)
        } else {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    private static func load(_ key: String) -> SavedPlace? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(SavedPlace.self, from: data)
    }
}

/// Dönüş tipi: hangi ok gösterilecek
enum Maneuver: Equatable {
    case straight
    case slight(left: Bool)
    case turn(left: Bool)
    case sharp(left: Bool)
    case uTurn
    case roundabout(left: Bool, straight: Bool)
    case arrive

    var symbol: String {
        switch self {
        case .straight: return "arrow.up"
        case .slight(let l): return l ? "arrow.up.left" : "arrow.up.right"
        case .turn(let l): return l ? "arrow.turn.up.left" : "arrow.turn.up.right"
        case .sharp(let l): return l ? "arrow.down.left" : "arrow.down.right"
        case .uTurn: return "arrow.uturn.down"
        case .roundabout: return "arrow.triangle.turn.up.right.circle"
        case .arrive: return "flag.checkered"
        }
    }

    /// Sola çıkan dönel kavşak simgesi, sağa dönen simgenin aynadaki hâli
    var mirrored: Bool {
        if case .roundabout(let l, let straight) = self { return l && !straight }
        return false
    }

    static func resolve(delta: Double, text: String, roundabout: Bool) -> Maneuver {
        let t = TR.fold(text)
        if t.contains("u donus") || t.contains("u-donus") || t.contains("geri don") || t.contains("u-turn") { return .uTurn }
        let ad = abs(delta)
        let left = delta < 0
        if roundabout {
            return .roundabout(left: left, straight: ad < 30)
        }
        if ad >= 155 { return .uTurn }
        if ad >= 120 { return .sharp(left: left) }
        if ad >= 55 { return .turn(left: left) }
        if ad >= 18 { return .slight(left: left) }
        // Geometri neredeyse düz: metin "sağdan/soldan devam" diyorsa hafif oku göster
        let tl = t.contains("sola") || t.contains("soldan") || t.contains("solda")
        let tr = t.contains("saga") || t.contains("sagdan") || t.contains("sagda")
        if tl != tr { return .slight(left: tl) }
        return .straight
    }

    /// Geometri yoksa yalnızca metinden tahmin
    static func fromText(_ text: String) -> Maneuver {
        let t = TR.fold(text)
        if t.contains("varis") || t.contains("hedef") || t.contains("destination") { return .arrive }
        if t.contains("u donus") || t.contains("u-donus") { return .uTurn }
        let left = t.contains("sola") || t.contains("soldan") || t.contains("solda")
        let right = t.contains("saga") || t.contains("sagdan") || t.contains("sagda")
        if t.contains("donel") || t.contains("kavsak") { return .roundabout(left: left && !right, straight: !left && !right) }
        let slight = t.contains("hafif") || t.contains("devam") || t.contains("cikis") || t.contains("bagl")
        if left != right { return slight ? .slight(left: left) : .turn(left: left) }
        return .straight
    }
}
