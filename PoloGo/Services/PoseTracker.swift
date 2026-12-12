import Foundation
import CoreLocation
import QuartzCore
import Combine

/// Haritadaki araç işaretinin akıcı hareketi (Apple Haritalar gibi).
/// GPS saniyede bir konum verir; işaret o noktaya ışınlanmak yerine hız ve yön kullanılarak
/// ekran tazelenme hızında ileri doğru tahmin edilir ve yeni ölçüme yumuşakça yaklaşır.
/// Navigasyonda konum rotanın çizgisine oturtulur.
final class PoseTracker: ObservableObject {
    struct Pose: Equatable {
        var coordinate: CLLocationCoordinate2D
        var heading: Double      // derece, 0 = kuzey
        var speed: Double        // m/s

        static func == (a: Pose, b: Pose) -> Bool {
            a.coordinate.latitude == b.coordinate.latitude && a.coordinate.longitude == b.coordinate.longitude
                && a.heading == b.heading && a.speed == b.speed
        }
    }

    @Published private(set) var pose: Pose?

    private struct Fix {
        var coordinate: CLLocationCoordinate2D
        var heading: Double
        var speed: Double
        var time: CFTimeInterval
    }

    private var fix: Fix?
    private var link: CADisplayLink?
    private var lastTick: CFTimeInterval = 0
    private var stillFrames = 0

    /// Yeni GPS ölçümü. `heading` < 0 ise önceki yön korunur.
    func ingest(coordinate: CLLocationCoordinate2D, heading: Double, speed: Double) {
        let now = CACurrentMediaTime()
        let h = heading >= 0 ? heading : (fix?.heading ?? pose?.heading ?? 0)
        fix = Fix(coordinate: coordinate, heading: h, speed: max(0, speed), time: now)
        if pose == nil {
            pose = Pose(coordinate: coordinate, heading: h, speed: max(0, speed))
        }
        startLink()
    }

    private func startLink() {
        stillFrames = 0
        if let link { link.isPaused = false; return }
        let l = CADisplayLink(target: DisplayLinkProxy(self), selector: #selector(DisplayLinkProxy.tick(_:)))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 30)
        l.add(to: .main, forMode: .common)
        link = l
        lastTick = CACurrentMediaTime()
    }

    fileprivate func tick(_ l: CADisplayLink) {
        guard let fix, var current = pose else { return }
        let now = CACurrentMediaTime()
        let dt = min(max(now - lastTick, 0.001), 0.1)
        lastTick = now

        // Ölçümden bu yana geçen süre kadar ileri tahmin (en çok 1,6 sn: GPS gecikirse araç donar, kaçmaz)
        let age = min(now - fix.time, 1.6)
        let moving = fix.speed > 0.8
        let target = moving
            ? Self.offset(fix.coordinate, meters: fix.speed * age, bearing: fix.heading)
            : fix.coordinate

        let gap = Self.distance(current.coordinate, target)
        if gap > 80 {
            current.coordinate = target          // büyük sıçrama (tünel çıkışı vb.)
        } else {
            let a = 1 - exp(-dt / 0.28)
            current.coordinate = CLLocationCoordinate2D(
                latitude: current.coordinate.latitude + (target.latitude - current.coordinate.latitude) * a,
                longitude: current.coordinate.longitude + (target.longitude - current.coordinate.longitude) * a)
        }

        var dh = fix.heading - current.heading
        while dh > 180 { dh -= 360 }
        while dh < -180 { dh += 360 }
        let ha = 1 - exp(-dt / 0.35)
        var h = current.heading + dh * ha
        if h < 0 { h += 360 }
        if h >= 360 { h -= 360 }
        current.heading = h
        current.speed += (fix.speed - current.speed) * smooth(dt, 0.5)

        // Araç durdu ve işaret yerine oturdu: pil için kareleri durdur
        if !moving && gap < 0.2 && abs(dh) < 0.3 {
            stillFrames += 1
            if stillFrames > 20 { l.isPaused = true }
        } else {
            stillFrames = 0
        }
        pose = current
    }

    private func smooth(_ dt: Double, _ tau: Double) -> Double { 1 - exp(-dt / tau) }

    static func offset(_ c: CLLocationCoordinate2D, meters: Double, bearing: Double) -> CLLocationCoordinate2D {
        guard meters > 0 else { return c }
        let rad = bearing * .pi / 180
        let dLat = meters * cos(rad) / 111_320
        let dLon = meters * sin(rad) / (111_320 * max(cos(c.latitude * .pi / 180), 0.01))
        return CLLocationCoordinate2D(latitude: c.latitude + dLat, longitude: c.longitude + dLon)
    }

    static func distance(_ a: CLLocationCoordinate2D, _ b: CLLocationCoordinate2D) -> Double {
        let dLat = (b.latitude - a.latitude) * 111_320
        let dLon = (b.longitude - a.longitude) * 111_320 * cos(a.latitude * .pi / 180)
        return (dLat * dLat + dLon * dLon).squareRoot()
    }
}

/// CADisplayLink hedefini zayıf tutar (döngüsel referans olmasın)
private final class DisplayLinkProxy {
    weak var owner: PoseTracker?
    init(_ owner: PoseTracker) { self.owner = owner }
    @objc func tick(_ link: CADisplayLink) {
        if let owner { owner.tick(link) } else { link.invalidate() }
    }
}
