import SwiftUI
import MapKit

/// Harita: konum takibi, rota, dönüş kartı, varış çubuğu, arama.
struct MapPanel: View {
    /// Dashboard kartındaki küçük harita: dokunma haritaya değil karta gider, az öğe gösterilir
    var compact = false

    init(compact: Bool = false) {
        self.compact = compact
    }

    @EnvironmentObject var model: AppModel
    @EnvironmentObject var nav: NavigationEngine
    @EnvironmentObject var location: LocationService
    @EnvironmentObject var tracker: PoseTracker
    @AppStorage("map.satellite") private var satellite = false
    @AppStorage("map.traffic") private var traffic = true
    @AppStorage("voiceGuidance") private var voiceGuidance = true

    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var following = true
    @State private var cameraHeading: Double = 0
    @State private var cameraPitch: Double = 0
    @AppStorage("map.car3D") private var car3D = true
    @State private var lastInteraction = Date.distantPast
    @State private var camDistance: Double = 420
    @State private var camHeading: Double = 0
    @State private var camPitch: Double = 60
    @State private var transitionUntil = Date.distantPast

    var body: some View {
        mapView
            .allowsHitTesting(!compact)
            .overlay { if compact { compactOverlays } else { overlays } }
            .clipped()
        .animation(.easeInOut(duration: 0.25), value: nav.isNavigating)
        .onReceive(tracker.$pose.compactMap { $0 }) { pose in
            followCamera(pose)
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { _ in autoReturn() }
        .onChange(of: nav.routeRevision) { _, _ in recenter() }
        .onChange(of: nav.isNavigating) { _, _ in recenter() }
        .onAppear {
            // Ekran değişince harita yeniden oluşur: araç dururken konum güncellemesi gelmese de
            // kamerayı hemen 3B takip görünümüne al
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { recenter() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { if following { recenter() } }
        }
    }

    // MARK: Harita

    private var mapStyle: MapStyle {
        satellite
            ? .hybrid(elevation: .realistic, showsTraffic: traffic)
            : .standard(elevation: .realistic, emphasis: .muted, showsTraffic: traffic)
    }

    private var mapView: some View {
        Map(position: $position) {
            if let pose = tracker.pose {
                Annotation("", coordinate: pose.coordinate, anchor: .center) {
                    let rot = following ? arrowRotationFollowing(pose) : pose.heading - cameraHeading
                    if car3D {
                        Polo3DMarker(yaw: rot, pitch: following ? camPitch : cameraPitch,
                                     size: compact ? 62 : 78)
                    } else {
                        NavArrow(rotation: rot)
                    }
                }
                .annotationTitles(.hidden)
            }
            if let route = nav.route {
                MapPolyline(route)
                    .stroke(Color(uiColor: UIColor(hex: 0x043D92)), style: StrokeStyle(lineWidth: 10, lineCap: .round, lineJoin: .round))
                MapPolyline(route)
                    .stroke(Color(uiColor: UIColor(hex: 0x249BFF)), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
            }
            if let dest = nav.destination {
                Marker(dest.name ?? "Hedef", systemImage: "flag.checkered", coordinate: dest.placemark.coordinate)
                    .tint(PP.red)
            }
            if let park = location.parking, !(nav.transport == .walking && nav.isNavigating) {
                Annotation("Polo", coordinate: park.coordinate) {
                    ParkPin()
                }
            }
        }
        .mapStyle(mapStyle)
        .onMapCameraChange(frequency: .continuous) { context in
            // takipte kamera yönü zaten aracın yönü; her karede durumu değiştirmeyelim
            if !following {
                cameraHeading = context.camera.heading
                cameraPitch = context.camera.pitch
            }
        }
        .mapControls {
            MapCompass().mapControlVisibility(.hidden)
            MapPitchToggle().mapControlVisibility(.hidden)
        }
        .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { _ in userMovedMap() })
        .simultaneousGesture(MagnifyGesture().onChanged { _ in userMovedMap() })
        .ignoresSafeArea(.container, edges: .trailing)
    }

    /// Takipte ok, kameranın yönüne göre çizilir (navigasyonda hep yukarı bakar)
    private func arrowRotationFollowing(_ pose: PoseTracker.Pose) -> Double {
        pose.heading - camHeading
    }

    private func userMovedMap() {
        if following { cameraHeading = camHeading; cameraPitch = camPitch }
        following = false
        lastInteraction = Date()
    }

    /// Haritayı elle gezdikten sonra araca dönüş (Tesla gibi):
    /// navigasyonda 6 sn, normalde sürerken 10 sn dokunulmazsa.
    private func autoReturn() {
        guard !following else { return }
        let idle = Date().timeIntervalSince(lastInteraction)
        if (nav.isNavigating && idle > 6) || (!nav.isNavigating && location.speedKmh > 8 && idle > 10) {
            recenter()
        }
    }

    /// Kamerayı her karede araca göre konumlar (PoseTracker ~30 kare/sn). Animasyon kullanılmaz:
    /// hareket zaten akıcı olduğundan harita kaymaz, ışınlanmaz.
    private func followCamera(_ pose: PoseTracker.Pose, animated: Bool = false) {
        guard following else { return }
        if !animated && Date() < transitionUntil { return }
        let navigating = nav.isNavigating
        let kmh = pose.speed * 3.6

        var targetDistance: Double
        var targetPitch: Double
        var targetHeading: Double
        if navigating {
            switch kmh {
            case ..<30: targetDistance = 430
            case ..<60: targetDistance = 600
            case ..<90: targetDistance = 850
            default: targetDistance = 1150
            }
            if nav.distanceToManeuver < 250 { targetDistance = min(targetDistance, 380) }
            targetPitch = 60
            targetHeading = pose.heading
        } else {
            targetDistance = kmh > 50 ? 2200 : 1700
            targetPitch = kmh > 8 ? 45 : 0
            // sürerken araç yönü yukarıda; dururken son yön korunur (birden kuzeye dönmez)
            targetHeading = kmh > 8 ? pose.heading : camHeading
        }

        if animated {
            camDistance = targetDistance
            camPitch = targetPitch
            camHeading = targetHeading
        } else {
            camDistance += (targetDistance - camDistance) * 0.04
            camPitch += (targetPitch - camPitch) * 0.06
            var dh = targetHeading - camHeading
            while dh > 180 { dh -= 360 }
            while dh < -180 { dh += 360 }
            camHeading = (camHeading + dh * (navigating ? 1 : 0.15) + 360).truncatingRemainder(dividingBy: 360)
        }

        // navigasyonda araç ekranın alt kısmında: kamera aracın önüne bakar
        let lead = navigating ? camDistance * 0.12 : 0
        let center = Self.offset(pose.coordinate, meters: lead, bearing: camHeading)
        let camera = MapCamera(centerCoordinate: center, distance: camDistance, heading: camHeading, pitch: camPitch)
        if animated {
            transitionUntil = Date().addingTimeInterval(0.65)
            withAnimation(.easeInOut(duration: 0.6)) { position = .camera(camera) }
        } else {
            position = .camera(camera)
        }
    }

    private static func offset(_ c: CLLocationCoordinate2D, meters: Double, bearing: Double) -> CLLocationCoordinate2D {
        guard meters > 0 else { return c }
        let rad = bearing * .pi / 180
        let dLat = meters * cos(rad) / 111_320
        let dLon = meters * sin(rad) / (111_320 * max(cos(c.latitude * .pi / 180), 0.01))
        return CLLocationCoordinate2D(latitude: c.latitude + dLat, longitude: c.longitude + dLon)
    }

    private func showOverview() {
        guard let route = nav.route else { return }
        cameraHeading = 0
        cameraPitch = 0
        lastInteraction = Date()
        following = false
        let r = route.polyline.boundingMapRect
        let padded = r.insetBy(dx: -r.size.width * 0.25, dy: -r.size.height * 0.25)
        withAnimation(.easeInOut(duration: 0.6)) {
            position = .rect(padded)
        }
    }

    private func recenter() {
        following = true
        if let pose = tracker.pose { followCamera(pose, animated: true) }
    }

    // MARK: Üst katman

    private var compactOverlays: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                if nav.isNavigating {
                    ManeuverCard(compact: true)
                } else {
                    SearchPill()
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            Spacer(minLength: 0)
            if nav.isNavigating {
                HStack(spacing: 6) {
                    Image(systemName: "flag.checkered").foregroundStyle(PP.green)
                    Text(TR.time(nav.arrivalDate)).bold()
                    Text(TR.duration(nav.remainingTime))
                    Text(TR.distance(nav.remainingDistance)).foregroundStyle(PP.sub)
                }
                .font(.system(size: 15, weight: .medium)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.72)
                .padding(.horizontal, 12).frame(height: 40)
                .liquidGlass(Capsule()).padding(.horizontal, 6).padding(.bottom, 31)
            }
        }
    }

    private var overlays: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                if nav.isNavigating {
                    ManeuverCard()
                } else {
                    SearchPill()
                }
                Spacer(minLength: 8)
                if !nav.isNavigating {
                    RoundIconButton(icon: "square.3.layers.3d", tint: satellite ? PP.accent : PP.text) {
                        satellite.toggle()
                    }
                }
            }
            .padding(10)

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 8) {
                SpeedBubble()
                SpeedLimitSign(size: 54)
                Spacer()
                if !following {
                    RoundIconButton(icon: "location.fill", tint: PP.accent) { recenter() }
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .padding(.horizontal, 10)
            // navigasyon yokken Apple Maps yazısı ve "Legal" bağlantısının üstünde dur
            .padding(.bottom, nav.isNavigating ? 8 : 34)

            if nav.isNavigating {
                TripBar {
                    Menu {
                        Button {
                            voiceGuidance.toggle()
                            if !voiceGuidance { AudioRouter.shared.stopSpeaking() }
                        } label: {
                            Label(voiceGuidance ? "Sesli yönlendirmeyi kapat" : "Sesli yönlendirmeyi aç",
                                  systemImage: voiceGuidance ? "speaker.slash" : "speaker.wave.2")
                        }
                        Button { showOverview() } label: {
                            Label("Rotanın tamamını göster", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                        }
                        Button { satellite.toggle() } label: {
                            Label(satellite ? "Standart harita" : "Uydu görünümü", systemImage: "square.3.layers.3d")
                        }
                    } label: {
                        Image(systemName: voiceGuidance ? "ellipsis" : "speaker.slash.fill")
                            .accessibilityLabel("Rota ve ses seçenekleri")
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(voiceGuidance ? PP.text : PP.red)
                            .frame(width: 48, height: 48)
                            .background(PP.cardHi)
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 26)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: following)
    }

}

/// Tesla tarzı kırmızı konum oku (dururken de yönü gösterir)
/// CarPlay / Apple Haritalar konum imleci: beyaz yuvarlak zemin üzerinde mavi navigasyon oku
struct NavArrow: View {
    let rotation: Double

    var body: some View {
        ZStack {
            Circle()
                .fill(.white)
                .frame(width: 40, height: 40)
                .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 2)
            ChevronShape()
                .fill(LinearGradient(colors: [Color(uiColor: UIColor(hex: 0x3D9BFF)), PP.accent],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 20, height: 24)
                .offset(y: -1)
                .rotationEffect(.degrees(rotation))
        }
        .frame(width: 44, height: 44)
    }
}

/// Alt kenarı içe kavisli üçgen (navigasyon oku)
struct ChevronShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.26))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

/// Varış çubuğundaki küçük yuvarlak düğme
struct SmallMapButton: View {
    let icon: String
    var tint: Color = PP.text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(PP.cardHi)
                .clipShape(Circle())
        }
        .buttonStyle(PressableStyle())
    }
}

struct ParkPin: View {
    var body: some View {
        Image(systemName: "car.fill")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 30, height: 30)
            .background(PP.accent)
            .clipShape(Circle())
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(radius: 3)
    }
}

/// "Hedef ara" düğmesi
struct SearchPill: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var nav: NavigationEngine

    var body: some View {
        Button {
            model.openSearch(.navigate)
        } label: {
            HStack(spacing: 8) {
                if nav.isCalculating {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white).frame(width: 32, height: 32)
                        .background(PP.accent.gradient, in: Circle())
                }
                Text(nav.isCalculating ? "Rota hesaplanıyor…" : "Hedef ara")
                    .font(.system(size: 16, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(PP.text)
            }
            .padding(.horizontal, 16)
            .frame(height: 50)
            .frame(maxWidth: 176, alignment: .leading)
            .liquidGlass(Capsule(), interactive: true)
        }
        .buttonStyle(PressableStyle())
    }
}

/// Saat + dış sıcaklık
struct StatusPill: View {
    @EnvironmentObject var weather: WeatherService

    var body: some View {
        TimelineView(.everyMinute) { context in
            HStack(spacing: 10) {
                Text(TR.time(context.date))
                    .font(.system(size: 15, weight: .semibold))
                    .monospacedDigit()
                if let t = weather.temperature {
                    HStack(spacing: 4) {
                        Image(systemName: weather.symbol)
                            .symbolRenderingMode(.multicolor)
                            .font(.system(size: 13))
                        Text("\(Int(t.rounded()))°")
                            .font(.system(size: 15, weight: .semibold))
                    }
                }
            }
            .foregroundStyle(PP.text)
            .padding(.horizontal, 12)
            .frame(height: 34)
            .liquidGlass(Capsule())
        }
    }
}

/// CarPlay Haritalar tarzı manevra kartı (sol üst)
struct ManeuverCard: View {
    @EnvironmentObject var nav: NavigationEngine
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: compact ? 10 : 14) {
                ManeuverIcon(maneuver: nav.maneuver, size: compact ? 27 : 34, instruction: nav.upcomingInstruction)
                    .foregroundStyle(.white)
                    .frame(width: compact ? 42 : 56, height: compact ? 42 : 56)
                    .background(.white.opacity(0.17), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 1) {
                    Text(TR.distance(nav.distanceToManeuver))
                        .font(.system(size: compact ? 23 : 29, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(nav.upcomingInstruction)
                        .font(.system(size: compact ? 14 : 15, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.97))
                        .lineLimit(2)
                        .minimumScaleFactor(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(compact ? 10 : 12)

            if !compact, let after = nav.afterInstruction, let afterM = nav.afterManeuver {
                Rectangle().fill(.white.opacity(0.18)).frame(height: 0.5)
                HStack(spacing: 8) {
                    Text("Sonra")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    ManeuverIcon(maneuver: afterM, size: 16, instruction: after)
                        .foregroundStyle(.white)
                    Text(after)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            }
        }
        .frame(maxWidth: compact ? 274 : 308, alignment: .leading)
        .background(
            LinearGradient(colors: [Color(uiColor: UIColor(hex: 0x007659, alpha: 0.95)),
                                    Color(uiColor: UIColor(hex: 0x003941, alpha: 0.95))],
                           startPoint: .top, endPoint: .bottom),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(.white.opacity(0.2), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.3), radius: 10, x: 0, y: 4)
    }
}

/// Varış saati, kalan süre/mesafe, harita düğmeleri, bitir
struct TripBar<Buttons: View>: View {
    @EnvironmentObject var nav: NavigationEngine
    @EnvironmentObject var fuel: FuelService

    private var fuelLeft: Double? {
        guard let total = nav.route?.distance else { return nil }
        return fuel.remainingLiters(remaining: nav.remainingDistance, total: total)
    }
    @ViewBuilder var buttons: () -> Buttons

    var body: some View {
        HStack(spacing: 0) {
            Image(systemName: "flag.checkered").foregroundStyle(PP.lagoon)
                .padding(.trailing, 6).accessibilityHidden(true)
            stat(TR.time(nav.arrivalDate), "varış")
            divider
            stat(TR.duration(nav.remainingTime), "kalan")
            divider
            stat(TR.distance(nav.remainingDistance), nav.transport == .walking ? "yürüyüş" : "mesafe")
            if nav.transport != .walking, let liters = fuelLeft {
                divider
                stat("\(TR.decimal(liters, digits: liters < 10 ? 1 : 0)) L", "₺\(Int((liters * fuel.price).rounded())) yakıt")
            }
            Spacer(minLength: 6)
            HStack(spacing: 6) { buttons() }
            Button {
                nav.end(announce: true)
            } label: {
                Text("Bitir").accessibilityLabel("Navigasyonu bitir")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 16)
                    .frame(height: 48)
                    .background(Color(uiColor: UIColor(hex: 0xCF2929)))
                    .clipShape(Capsule())
            }
            .buttonStyle(PressableStyle())
            .padding(.leading, 8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .liquidGlass(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var divider: some View {
        Rectangle().fill(PP.line).frame(width: 0.5, height: 28).padding(.horizontal, 6)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .center, spacing: 1) {
            Text(value)
                .font(.system(size: 19, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(PP.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(PP.sub)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}
