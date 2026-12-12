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
    @AppStorage("map.satellite") private var satellite = false
    @AppStorage("map.traffic") private var traffic = true
    @AppStorage("voiceGuidance") private var voiceGuidance = true

    @State private var position: MapCameraPosition = .userLocation(fallback: .automatic)
    @State private var following = true
    @State private var cameraHeading: Double = 0
    @State private var lastInteraction = Date.distantPast

    var body: some View {
        mapView
            .allowsHitTesting(!compact)
            .overlay { if compact { compactOverlays } else { overlays } }
            .clipped()
        .animation(.easeInOut(duration: 0.25), value: nav.isNavigating)
        .onReceive(location.$location.compactMap { $0 }) { loc in
            followCamera(loc)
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
            if let loc = location.location {
                Annotation("", coordinate: loc.coordinate, anchor: .center) {
                    NavArrow(rotation: arrowHeading - cameraHeading)
                }
                .annotationTitles(.hidden)
            }
            if let route = nav.route {
                MapPolyline(route)
                    .stroke(PP.accent, style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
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
            cameraHeading = context.camera.heading
        }
        .mapControls {
            MapCompass().mapControlVisibility(.hidden)
            MapPitchToggle().mapControlVisibility(.hidden)
        }
        .simultaneousGesture(DragGesture(minimumDistance: 12).onChanged { _ in userMovedMap() })
        .simultaneousGesture(MagnifyGesture().onChanged { _ in userMovedMap() })
        .ignoresSafeArea(.container, edges: .trailing)
    }

    private var arrowHeading: Double {
        let moving = location.course >= 0 && location.speedKmh > 5
        if moving { return location.course }
        if nav.isNavigating && nav.routeBearing >= 0 { return nav.routeBearing }
        return max(location.course, 0)
    }

    private func userMovedMap() {
        following = false
        lastInteraction = Date()
    }

    /// Haritayı elle gezdikten sonra araca dönüş (Tesla gibi):
    /// navigasyonda 6 sn, normalde sürerken 10 sn dokunulmazsa.
    private func autoReturn() {
        guard !following, let loc = location.location else { return }
        let idle = Date().timeIntervalSince(lastInteraction)
        if (nav.isNavigating && idle > 6) || (!nav.isNavigating && location.speedKmh > 8 && idle > 10) {
            following = true
            followCamera(loc)
        }
    }

    private func followCamera(_ loc: CLLocation) {
        guard following else { return }
        let navigating = nav.isNavigating
        let speed = location.speedKmh
        let moving = location.course >= 0 && speed > 5

        if navigating {
            // Yön: giderken araç yönü, dururken rotanın yönü → gideceğin yol hep yukarıda
            let heading = moving ? location.course : (nav.routeBearing >= 0 ? nav.routeBearing : max(location.course, 0))
            // Yakınlık: hıza göre; dönüşe yaklaşırken yakınlaşır
            var distance: Double
            switch speed {
            case ..<30: distance = 420
            case ..<60: distance = 600
            case ..<90: distance = 850
            default: distance = 1200
            }
            if nav.distanceToManeuver < 250 { distance = min(distance, 380) }
            // Araç ekranın alt üçte birinde: kamera aracın önüne bakar
            let center = Self.offset(loc.coordinate, meters: distance * 0.12, bearing: heading)
            let camera = MapCamera(centerCoordinate: center, distance: distance, heading: heading, pitch: 60)
            withAnimation(.linear(duration: 0.9)) { position = .camera(camera) }
        } else {
            let heading = moving ? location.course : 0
            let camera = MapCamera(centerCoordinate: loc.coordinate, distance: 1800,
                                   heading: moving ? heading : 0, pitch: 0)
            withAnimation(.linear(duration: 0.9)) { position = .camera(camera) }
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
        following = false
        let r = route.polyline.boundingMapRect
        let padded = r.insetBy(dx: -r.size.width * 0.25, dy: -r.size.height * 0.25)
        withAnimation(.easeInOut(duration: 0.6)) {
            position = .rect(padded)
        }
    }

    private func recenter() {
        following = true
        if let loc = location.location { followCamera(loc) }
    }

    // MARK: Üst katman

    private var compactOverlays: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top) {
                if nav.isNavigating {
                    ManeuverCard(compact: true)
                } else {
                    SearchPill()
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            Spacer(minLength: 0)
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

            HStack(alignment: .bottom) {
                SpeedBubble()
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
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(voiceGuidance ? PP.text : PP.red)
                            .frame(width: 52, height: 48)
                            .background(PP.cardHi)
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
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
                .animation(.easeOut(duration: 0.5), value: rotation)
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
                .frame(width: 40, height: 40)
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

/// "Nereye gidiyoruz?" düğmesi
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
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(PP.sub)
                }
                Text(nav.isCalculating ? "Rota hesaplanıyor…" : "Nereye gidiyoruz?")
                    .font(.system(size: 16, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(nav.isCalculating ? PP.text : PP.sub)
            }
            .padding(.horizontal, 16)
            .frame(height: 50)
            .frame(maxWidth: 270, alignment: .leading)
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
                Image(systemName: nav.maneuverSymbol)
                    .font(.system(size: compact ? 26 : 32, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: compact ? 36 : 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text(TR.distance(nav.distanceToManeuver))
                        .font(.system(size: compact ? 21 : 25, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(nav.upcomingInstruction)
                        .font(.system(size: compact ? 13 : 14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.85))
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(compact ? 10 : 12)

            if !compact, let after = nav.afterInstruction {
                Rectangle().fill(.white.opacity(0.18)).frame(height: 0.5)
                HStack(spacing: 8) {
                    Text("Sonra")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                    Image(systemName: NavigationEngine.symbol(for: after))
                        .font(.system(size: 14, weight: .bold))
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
        .frame(maxWidth: compact ? 250 : 270, alignment: .leading)
        .background(
            LinearGradient(colors: [Color(uiColor: UIColor(hex: 0x1F6B4A, alpha: 0.95)),
                                    Color(uiColor: UIColor(hex: 0x14523A, alpha: 0.95))],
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
    @ViewBuilder var buttons: () -> Buttons

    var body: some View {
        HStack(spacing: 0) {
            stat(TR.time(nav.arrivalDate), "varış")
            divider
            stat(TR.duration(nav.remainingTime), "kalan")
            divider
            stat(TR.distance(nav.remainingDistance), nav.transport == .walking ? "yürüyüş" : "mesafe")
            Spacer(minLength: 6)
            HStack(spacing: 6) { buttons() }
            Button {
                nav.end(announce: true)
            } label: {
                Text("Bitir")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 20)
                    .frame(height: 48)
                    .background(PP.red)
                    .clipShape(Capsule())
            }
            .buttonStyle(PressableStyle())
            .padding(.leading, 8)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .liquidGlass(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var divider: some View {
        Rectangle().fill(PP.line).frame(width: 0.5, height: 28).padding(.horizontal, 9)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(size: 19, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(PP.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(PP.sub)
                .lineLimit(1)
        }
    }
}
