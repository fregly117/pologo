import Foundation
import CoreLocation
import MapKit
import Combine

/// Polo'nun motor seçenekleri (2014 · 1.2 TSI)
enum PoloEngine: String, CaseIterable, Identifiable {
    case tsi90 = "tsi90"     // 6C makyajlı, 66 kW, 160 Nm
    case tsi105 = "tsi105"   // 6R, 77 kW, 175 Nm
    case tsi110 = "tsi110"   // 6C makyajlı, 81 kW, 175 Nm

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tsi105: return "1.2 TSI 105 PS"
        case .tsi90: return "1.2 TSI 90 PS"
        case .tsi110: return "1.2 TSI 110 PS"
        }
    }

    /// Boş ağırlık (kg)
    var kerb: Double {
        switch self {
        case .tsi105: return 1104
        case .tsi90: return 1107
        case .tsi110: return 1129
        }
    }

    var maxPowerW: Double {
        switch self {
        case .tsi105: return 77_000
        case .tsi90: return 66_000
        case .tsi110: return 81_000
        }
    }

    /// Motor + şanzıman verimi (marjinal). EA211 (makyajlı) motorlar biraz daha verimli.
    var efficiency: Double {
        switch self {
        case .tsi105: return 0.325
        case .tsi90, .tsi110: return 0.34
        }
    }
}

/// Yakıt hesabı: GPS hızından anlık tüketim, yolculukta yakılan yakıt ve rota için tahmin.
///
/// Fiziksel model (Willans çizgisi): tekerleğe giden güç = ivmelenme + hava direnci + yuvarlanma
/// + yokuş. Yakıt gücü = rölanti + iç sürtünme + tekerlek gücü / verim. Yavaşlarken (motor freni)
/// TSI enjeksiyonu keser, yakıt harcanmaz. Değerler Polo 6R 1.2 TSI'nin resmi verileriyle
/// (Cd 0,32, ağırlık) ve gerçek kullanıcı ortalamalarıyla (karışık ~6,3 L/100 km) ayarlandı.
/// Ayarlar'daki kalibrasyonla aracın kendi göstergesine eşitlenebilir.
final class FuelService: ObservableObject {
    // Yolculuk
    @Published private(set) var tripLiters: Double = 0
    /// Son ~10 sn ortalaması (L/100 km); dururken nil
    @Published private(set) var instantPer100: Double?
    /// Anlık L/saat (dururken rölanti)
    @Published private(set) var instantPerHour: Double = 0

    // Rota tahmini
    @Published private(set) var routeLiters: Double?
    @Published private(set) var routeClimb: Double?      // toplam tırmanış (m)
    @Published private(set) var routeLoading = false

    private static let petrolKWhPerLiter = 8.9           // benzin ~32 MJ/L
    private let rho = 1.2
    private let cdA = 0.32 * 2.10                         // Cd × ön alan (m²)
    private let crr = 0.011
    private let g = 9.81

    private var lastFix: CLLocation?
    private var lastSpeed: Double = 0
    private var smoothAccel: Double = 0
    private var altFilter: Double?
    private var altAnchor: (alt: Double, dist: Double)?
    private var distSinceAnchor: Double = 0
    private var grade: Double = 0
    private var window: [(liters: Double, meters: Double, time: Date)] = []
    private var lastSave = Date.distantPast
    private var routeID: ObjectIdentifier?

    var engine: PoloEngine {
        PoloEngine(rawValue: UserDefaults.standard.string(forKey: "car.engine") ?? "") ?? .tsi90
    }

    /// Kullanıcı kalibrasyonu (aracın göstergesi / uygulama)
    var calibration: Double {
        let v = UserDefaults.standard.double(forKey: "fuel.calibration")
        return v > 0.5 && v < 2 ? v : 1.0
    }

    var price: Double {
        let v = UserDefaults.standard.double(forKey: "fuel.price")
        return v > 0 ? v : 72.70
    }

    private var mass: Double {
        let extra = UserDefaults.standard.double(forKey: "car.load")    // yolcu/yük
        return engine.kerb + 80 + (extra > 0 ? extra : 0) + 20         // sürücü + yarım depo
    }

    init() {
        tripLiters = UserDefaults.standard.double(forKey: "trip.fuel")
    }

    // MARK: Anlık

    func update(location loc: CLLocation) {
        guard loc.horizontalAccuracy >= 0, loc.horizontalAccuracy < 50 else { return }
        defer { lastFix = loc }
        guard let prev = lastFix else { lastSpeed = max(0, loc.speed); return }
        let dt = loc.timestamp.timeIntervalSince(prev.timestamp)
        guard dt > 0.2, dt < 10 else { lastSpeed = max(0, loc.speed); return }

        let v = max(0, loc.speed >= 0 ? loc.speed : loc.distance(from: prev) / dt)
        let accel = (v - lastSpeed) / dt
        smoothAccel += (max(-4, min(3, accel)) - smoothAccel) * 0.6
        lastSpeed = v
        let dist = v * dt

        // Eğim: GPS yüksekliği gürültülü; süzülüp en az 60 m'lik aralıklarla hesaplanır
        if loc.verticalAccuracy > 0 && loc.verticalAccuracy < 15 {
            altFilter = altFilter.map { $0 + (loc.altitude - $0) * 0.25 } ?? loc.altitude
            distSinceAnchor += dist
            if let anchor = altAnchor, let alt = altFilter {
                if distSinceAnchor >= 60 {
                    let raw = (alt - anchor.alt) / distSinceAnchor
                    grade += (max(-0.12, min(0.12, raw)) - grade) * 0.5
                    altAnchor = (alt, 0)
                    distSinceAnchor = 0
                }
            } else if let alt = altFilter {
                altAnchor = (alt, 0)
                distSinceAnchor = 0
            }
        }
        if v < 1 { grade *= 0.9 }

        let litersPerSec = fuelRate(v: v, a: smoothAccel, grade: grade)
        let liters = litersPerSec * dt
        tripLiters += liters
        instantPerHour = litersPerSec * 3600

        window.append((liters, dist, loc.timestamp))
        let cutoff = loc.timestamp.addingTimeInterval(-10)
        window.removeAll { $0.time < cutoff }
        let wm = window.reduce(0) { $0 + $1.meters }
        let wl = window.reduce(0) { $0 + $1.liters }
        instantPer100 = (wm > 25 && v > 1.5) ? min(99, wl / wm * 100_000) : nil

        if Date().timeIntervalSince(lastSave) > 15 {
            lastSave = Date()
            UserDefaults.standard.set(tripLiters, forKey: "trip.fuel")
        }
    }

    func resetTrip() {
        tripLiters = 0
        window = []
        UserDefaults.standard.set(0.0, forKey: "trip.fuel")
    }

    /// Yolculuk ortalaması (L/100 km)
    func average(distance meters: Double) -> Double? {
        meters > 500 ? tripLiters / meters * 100_000 : nil
    }

    /// Aracın göstergesindeki ortalamaya göre kalibre et
    func calibrate(dashboardAverage: Double, tripDistance: Double) {
        guard let app = average(distance: tripDistance), app > 0 else { return }
        let raw = app / calibration                         // kalibrasyonsuz değer
        let factor = max(0.6, min(1.6, dashboardAverage / raw))
        UserDefaults.standard.set(factor, forKey: "fuel.calibration")
        tripLiters = dashboardAverage * tripDistance / 100_000
        objectWillChange.send()
    }

    // MARK: Model

    /// Litre / saniye
    func fuelRate(v: Double, a: Double, grade: Double) -> Double {
        let m = mass
        let inertia = 1.08                                    // dönen parçalar
        var pWheel = m * inertia * a * v + 0.5 * rho * cdA * v * v * v + crr * m * g * v + m * g * grade * v
        pWheel = min(pWheel, engine.maxPowerW)
        let idleKW = 0.75 * Self.petrolKWhPerLiter            // ~0,75 L/saat (klima/şarj dahil)
        let kmh = v * 3.6
        let fuelKW: Double
        if pWheel <= 0 {
            // Yavaşlama: 15 km/h üstünde enjeksiyon kesilir
            fuelKW = kmh > 15 ? 0 : idleKW
        } else {
            let friction = 0.05 * kmh                        // devirle artan iç kayıp (kW)
            fuelKW = idleKW + friction + pWheel / 1000 / engine.efficiency
        }
        return fuelKW / Self.petrolKWhPerLiter / 3600 * calibration
    }

    /// Sabit hızda ve tipik dur-kalklarla 1 m'de harcanan yakıt (L)
    private func litersPerMeter(cruise v: Double, grade: Double) -> Double {
        guard v > 0.5 else { return 0 }
        return fuelRate(v: v, a: 0, grade: grade) / v
    }

    /// v1 → v2 hızlanma (ve sonraki frenleme) için ek yakıt (L)
    private func accelerationLiters(from v1: Double, to v2: Double) -> Double {
        guard v2 > v1 else { return 0 }
        let energy = 0.5 * mass * 1.08 * (v2 * v2 - v1 * v1)   // J
        return energy / 3_600_000 / engine.efficiency / Self.petrolKWhPerLiter * calibration
    }

    // MARK: Rota tahmini

    var routeCost: Double? { routeLiters.map { $0 * price } }

    /// Rota seçilince çağrılır: rota adımlarından hız profili, Open-Meteo'dan yükseklik profili alınır.
    func estimate(route: MKRoute?) {
        guard let route else {
            routeID = nil
            routeLiters = nil
            routeClimb = nil
            return
        }
        let id = ObjectIdentifier(route)
        routeID = id
        if route.transportType == .walking {
            routeLiters = nil
            return
        }
        let profile = speedProfile(route)
        routeLiters = integrate(route: route, profile: profile, elevations: nil)   // önce yüksekliksiz
        routeLoading = true
        let samples = samplePoints(route.polyline, count: 100)
        fetchElevations(samples.map { $0.coordinate }) { [weak self] elevs in
            guard let self, self.routeID == id else { return }
            self.routeLoading = false
            guard let elevs, elevs.count == samples.count else { return }
            self.routeLiters = self.integrate(route: route, profile: profile,
                                              elevations: zip(samples.map { $0.along }, elevs).map { ($0, $1) })
        }
    }

    /// Kalan yol için tahmin (rota boyunca kalan oran)
    func remainingLiters(remaining: Double, total: Double) -> Double? {
        guard let routeLiters, total > 0 else { return nil }
        return routeLiters * max(0, min(1, remaining / total))
    }

    /// Adım uzunluğundan yol tipi tahmini → serbest akış hızı; sonra toplam süre Apple'ın
    /// trafikli varış süresine eşitlenir.
    private func speedProfile(_ r: MKRoute) -> [(start: Double, end: Double, speed: Double, stops: Double)] {
        var raw: [(Double, Double, Double)] = []
        var along = 0.0
        for step in r.steps where step.distance > 0 {
            let d = step.distance
            let free: Double
            switch d {
            case ..<300: free = 25
            case ..<1000: free = 38
            case ..<3000: free = 52
            case ..<8000: free = 72
            default: free = 98
            }
            raw.append((along, along + d, free / 3.6))
            along += d
        }
        guard !raw.isEmpty else { return [] }
        let freeTime = raw.reduce(0) { $0 + ($1.1 - $1.0) / $1.2 }
        let scale = r.expectedTravelTime > 0 ? freeTime / r.expectedTravelTime : 1
        return raw.map { seg in
            let v = max(8 / 3.6, min(130 / 3.6, seg.2 * scale))
            let len = seg.1 - seg.0
            // şehir içinde ~600 m'de bir duruş (ışık, yaya), ana yolda nadiren
            let stopsPerKm = v < 40 / 3.6 ? 1.6 : (v < 65 / 3.6 ? 0.7 : 0.08)
            return (start: seg.0, end: seg.1, speed: v, stops: stopsPerKm * len / 1000)
        }
    }

    private func integrate(route: MKRoute,
                           profile: [(start: Double, end: Double, speed: Double, stops: Double)],
                           elevations: [(Double, Double)]?) -> Double {
        guard !profile.isEmpty else { return 0 }
        var liters = 0.0
        // Her adım: ~50 m'lik dilimler; eğim yükseklik profilinden
        for (i, seg) in profile.enumerated() {
            let len = seg.end - seg.start
            let slices = max(1, Int(len / 50))
            let dl = len / Double(slices)
            for s in 0..<slices {
                let a = seg.start + Double(s) * dl
                let gr = elevations.map { Self.grade(at: a, length: dl, profile: $0) } ?? 0
                liters += litersPerMeter(cruise: seg.speed, grade: gr) * dl
            }
            // Dur-kalklar + adım sonundaki dönüş için yavaşlayıp hızlanma
            let cruise = seg.speed
            liters += seg.stops * (accelerationLiters(from: 0, to: cruise) + idleLiters(seconds: 12))
            if i < profile.count - 1 {
                liters += accelerationLiters(from: min(cruise, 20 / 3.6), to: cruise)
            }
        }
        return liters
    }

    private func idleLiters(seconds: Double) -> Double {
        0.75 / 3600 * seconds * calibration
    }

    private static func grade(at along: Double, length: Double, profile: [(Double, Double)]) -> Double {
        func elev(_ x: Double) -> Double {
            guard let first = profile.first, let last = profile.last else { return 0 }
            if x <= first.0 { return first.1 }
            if x >= last.0 { return last.1 }
            var lo = 0, hi = profile.count - 1
            while hi - lo > 1 {
                let mid = (lo + hi) / 2
                if profile[mid].0 <= x { lo = mid } else { hi = mid }
            }
            let span = profile[hi].0 - profile[lo].0
            let t = span > 0 ? (x - profile[lo].0) / span : 0
            return profile[lo].1 + (profile[hi].1 - profile[lo].1) * t
        }
        guard length > 0 else { return 0 }
        return max(-0.15, min(0.15, (elev(along + length) - elev(along)) / length))
    }

    private func samplePoints(_ line: MKPolyline, count: Int) -> [(coordinate: CLLocationCoordinate2D, along: Double)] {
        let pts = NavigationEngine.mapPoints(of: line)
        guard pts.count > 1 else { return pts.map { (coordinate: $0.coordinate, along: 0) } }
        var cum = [0.0]
        for i in 1..<pts.count { cum.append(cum[i - 1] + pts[i - 1].distance(to: pts[i])) }
        let total = cum.last ?? 0
        let n = max(2, min(count, Int(total / 40) + 2))
        var result: [(coordinate: CLLocationCoordinate2D, along: Double)] = []
        var j = 0
        for k in 0..<n {
            let target = total * Double(k) / Double(n - 1)
            while j < cum.count - 2 && cum[j + 1] < target { j += 1 }
            let span = cum[j + 1] - cum[j]
            let t = span > 0 ? (target - cum[j]) / span : 0
            let p = MKMapPoint(x: pts[j].x + (pts[j + 1].x - pts[j].x) * t,
                               y: pts[j].y + (pts[j + 1].y - pts[j].y) * t)
            result.append((coordinate: p.coordinate, along: target))
        }
        return result
    }

    /// Open-Meteo yükseklik API'si (ücretsiz, anahtarsız, tek istekte 100 nokta)
    private func fetchElevations(_ coords: [CLLocationCoordinate2D], done: @escaping ([Double]?) -> Void) {
        let lats = coords.map { String(format: "%.5f", $0.latitude) }.joined(separator: ",")
        let lons = coords.map { String(format: "%.5f", $0.longitude) }.joined(separator: ",")
        guard let url = URL(string: "https://api.open-meteo.com/v1/elevation?latitude=\(lats)&longitude=\(lons)") else {
            done(nil); return
        }
        struct Resp: Decodable { let elevation: [Double] }
        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            let elevs = data.flatMap { try? JSONDecoder().decode(Resp.self, from: $0) }?.elevation
            DispatchQueue.main.async {
                if let elevs {
                    var climb = 0.0
                    for i in 1..<max(1, elevs.count) where elevs[i] > elevs[i - 1] { climb += elevs[i] - elevs[i - 1] }
                    self?.routeClimb = climb
                }
                done(elevs)
            }
        }.resume()
    }
}
