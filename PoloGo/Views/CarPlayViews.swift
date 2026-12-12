import SwiftUI

// MARK: - Sol kenar çubuğu

struct Sidebar: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var voice: VoiceAssistant
    @EnvironmentObject var media: MediaHub

    var body: some View {
        GeometryReader { g in
            // saat bloğu + 5 düğme dikeyde sığacak şekilde
            let icon = max(40, min(54, (g.size.height - 118) / 5.0))
            VStack(spacing: 0) {
                ClockBlock()
                    .padding(.top, 12)

                Spacer(minLength: 6)

                VStack(spacing: 8) {
                    sideApp(AppIconView(app: .maps, size: icon), size: icon,
                            active: model.screen == .map && model.panel == .none) {
                        model.openMap()
                    }
                    sideApp(media.source == .appleMusic
                                ? AppIconView(app: .music, size: icon)
                                : AppIconView(symbol: media.source.icon, colors: media.source.colors, size: icon),
                            size: icon, active: model.panel == .music) {
                        model.toggle(.music)
                    }
                    sideApp(AppIconView(app: AppKind.from(model.lastApp), size: icon), size: icon,
                            active: model.panel == model.lastApp) {
                        model.toggle(model.lastApp)
                    }
                }

                Spacer(minLength: 6)

                SideMicButton(size: icon, listening: voice.phase == .listening) {
                    model.startVoice()
                }

                Spacer(minLength: 6)

                Button {
                    model.homeButton()
                } label: {
                    Image(systemName: homeIcon)
                        .font(.system(size: icon * 0.38, weight: .semibold))
                        .foregroundStyle(PP.text)
                        .frame(width: icon, height: icon)
                        .background(PP.cardHi, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Ana ekran")
                .padding(.bottom, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .liquidGlass(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }

    private var homeIcon: String {
        (model.screen == .dashboard && model.panel == .none) ? "square.grid.3x3.fill" : "rectangle.grid.1x2.fill"
    }

    private func sideApp(_ iconView: AppIconView, size: CGFloat, active: Bool,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            iconView
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.2237 + 4, style: .continuous)
                        .stroke(PP.text.opacity(active ? 0.9 : 0), lineWidth: 2)
                        .padding(-4)
                )
                .frame(width: size + 10, height: size + 2)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

/// Saat, sıcaklık ve AUX göstergesi
struct ClockBlock: View {
    @EnvironmentObject var weather: WeatherService
    @EnvironmentObject var audio: AudioRouter

    var body: some View {
        TimelineView(.everyMinute) { context in
            VStack(spacing: 3) {
                Text(TR.time(context.date))
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(PP.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                HStack(spacing: 5) {
                    if let t = weather.temperature {
                        Text("\(Int(t.rounded()))°")
                            .font(.system(size: 13, weight: .semibold))
                            .monospacedDigit()
                    }
                    Image(systemName: audio.isWiredOutput ? "cable.connector" : "iphone")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(audio.isWiredOutput ? PP.green : PP.sub)
                }
                .foregroundStyle(PP.text)
                .lineLimit(1)
            }
            .padding(.horizontal, 4)
        }
    }
}

struct SideMicButton: View {
    let size: CGFloat
    let listening: Bool
    let action: () -> Void
    @State private var pulse = false

    var body: some View {
        Button(action: action) {
            ZStack {
                if listening {
                    Circle()
                        .fill(PP.accent.opacity(0.3))
                        .frame(width: size + 8, height: size + 8)
                        .scaleEffect(pulse ? 1.12 : 0.92)
                        .animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: pulse)
                        .onAppear { pulse = true }
                        .onDisappear { pulse = false }
                }
                Image(systemName: "mic.fill")
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: size, height: size)
                    .background(
                        LinearGradient(colors: listening ? [PP.accent, PP.accent] : AppKind.voice.colors,
                                       startPoint: .top, endPoint: .bottom),
                        in: Circle()
                    )
                    .overlay(Circle().stroke(.white.opacity(0.3), lineWidth: 1))
            }
            .frame(width: size + 10, height: size + 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Sesli komut")
    }
}

// MARK: - Uygulama ızgarası

struct AppGridView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var media: MediaHub

    private let apps: [AppKind] = [.maps, .music, .phone, .messages, .whatsapp, .car, .voice, .search, .settings]

    var body: some View {
        GeometryReader { g in
            let cols = 5
            let rows = 2
            let cellW = g.size.width / CGFloat(cols)
            let cellH = g.size.height / CGFloat(rows)
            let icon = max(50, min(cellW - 34, cellH - 50, 88))
            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { r in
                    HStack(spacing: 0) {
                        ForEach(0..<cols, id: \.self) { c in
                            let index = r * cols + c
                            if index < apps.count {
                            let app = apps[index]
                            Button {
                                model.open(app)
                            } label: {
                                VStack(spacing: 8) {
                                    iconView(app, size: icon)
                                    Text(app.title)
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(PP.text)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                        .shadow(color: .black.opacity(0.25), radius: 2, x: 0, y: 1)
                                }
                                .frame(width: cellW, height: cellH)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(PressableStyle())
                            } else {
                                Color.clear.frame(width: cellW, height: cellH)
                            }
                        }
                    }
                }
            }
        }
    }

    private func iconView(_ app: AppKind, size: CGFloat) -> AppIconView {
        if app == .music && media.source != .appleMusic {
            return AppIconView(symbol: media.source.icon, colors: media.source.colors, size: size)
        }
        return AppIconView(app: app, size: size)
    }
}

// MARK: - Dashboard

struct DashboardView: View {
    var body: some View {
        GeometryReader { g in
            let rightW = min(max(g.size.width * 0.40, 236), 300)
            HStack(spacing: 10) {
                MapCard()
                VStack(spacing: 10) {
                    NowPlayingCard()
                        .frame(maxHeight: .infinity)
                    PoloWidget()
                        .frame(maxHeight: .infinity)
                }
                .frame(width: rightW)
            }
        }
    }
}

/// Dashboard'daki küçük harita; dokununca tam ekran harita açılır
struct MapCard: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        MapPanel(compact: true)
            .clipShape(shape)
            .overlay(shape.stroke(.white.opacity(0.18), lineWidth: 1))
            .contentShape(shape)
            .onTapGesture { model.openMap() }
            .shadow(color: .black.opacity(0.2), radius: 10, x: 0, y: 4)
    }
}

/// Şimdi Çalıyor kartı
struct NowPlayingCard: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var media: MediaHub
    @EnvironmentObject var volume: VolumeController

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 12) {
                Artwork(image: media.artwork, size: 70, radius: 14, source: media.source)
                VStack(alignment: .leading, spacing: 3) {
                    Text(media.title)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(PP.text)
                        .lineLimit(1)
                    Text(media.subtitle)
                        .font(.system(size: 14))
                        .foregroundStyle(PP.sub)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture { model.show(.music) }

            if media.hasNowPlaying {
                ProgressBar(value: media.duration > 0 ? media.position / media.duration : 0)
                    .frame(height: 3)
            }

            Spacer(minLength: 0)

            HStack(spacing: 0) {
                control(volume.volume < 0.01 ? "speaker.slash.fill" : "speaker.wave.1.fill", 16,
                        tint: volume.volume < 0.01 ? PP.red : PP.sub) { volume.step(-0.0625) }
                control("backward.fill", 20) { media.previous() }
                control(playIcon, 26) { media.togglePlay() }
                control("forward.fill", 20) { media.next() }
                control("speaker.wave.3.fill", 16, tint: PP.sub) { volume.step(0.0625) }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(RoundedRectangle(cornerRadius: 26, style: .continuous))
    }

    private var playIcon: String {
        media.isPlaying ? "pause.fill" : "play.fill"
    }

    private func control(_ icon: String, _ size: CGFloat, tint: Color = PP.text,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(tint)
                .frame(maxWidth: .infinity)
                .frame(height: 50)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

/// Polo widget'ı: hız, yolculuk / sonraki dönüş, aracın üstten görünümü
struct PoloWidget: View {
    @EnvironmentObject var limits: SpeedLimitService
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var location: LocationService
    @EnvironmentObject var nav: NavigationEngine

    var body: some View {
        HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(Int(location.speedKmh.rounded()))")
                        .font(.system(size: 58, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(limits.isOver ? PP.red : PP.text)
                        .contentTransition(.numericText())
                        .animation(.easeOut(duration: 0.25), value: Int(location.speedKmh.rounded()))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("km/h")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(PP.sub)
                        .lineLimit(1)
                        .fixedSize()
                }
                Spacer(minLength: 4)
                info
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack(alignment: .topTrailing) {
                Image("PoloTop")
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(maxWidth: 66)
                    .shadow(color: .black.opacity(0.35), radius: 8, x: 0, y: 5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                SpeedLimitSign(size: 40)
                    .offset(x: 6, y: -4)
            }
            .frame(width: 84)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .liquidGlass(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .onTapGesture { model.show(.car) }
        .onLongPressGesture(minimumDuration: 0.6) { model.saveParkingManually() }
    }

    @ViewBuilder private var info: some View {
        if nav.isNavigating {
            HStack(spacing: 8) {
                ManeuverIcon(maneuver: nav.maneuver, size: 22)
                    .foregroundStyle(PP.accent)
                VStack(alignment: .leading, spacing: 0) {
                    Text(TR.distance(nav.distanceToManeuver))
                        .font(.system(size: 19, weight: .bold))
                        .monospacedDigit()
                        .foregroundStyle(PP.text)
                        .lineLimit(1)
                    Text("Varış \(TR.time(nav.arrivalDate))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(PP.sub)
                        .lineLimit(1)
                }
            }
        } else if !location.isAuthorized && location.authorization != .notDetermined {
            Button {
                openAppSettings()
            } label: {
                Label("Konum izni", systemImage: "location.slash.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(PP.orange)
                    .lineLimit(1)
                    .fixedSize()
                    .frame(height: 44)
            }
        } else {
            FuelSummary(compact: true)
        }
    }
}

// MARK: - Tam ekran harita

struct MapScreen: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        MapPanel()
            .clipShape(shape)
            .overlay(shape.stroke(.white.opacity(0.14), lineWidth: 1))
    }
}

/// Haritada sol altta hız balonu
struct SpeedBubble: View {
    @EnvironmentObject var location: LocationService
    @EnvironmentObject var limits: SpeedLimitService

    var body: some View {
        VStack(spacing: -2) {
            Text("\(Int(location.speedKmh.rounded()))")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(limits.isOver ? PP.red : PP.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text("km/h")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(PP.sub)
        }
        .frame(width: 64, height: 64)
        .liquidGlass(Circle())
    }
}

// MARK: - Uygulama sayfası (CarPlay şablonu gibi: geri düğmesi + başlık)

struct PanelScreen: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Button {
                    model.closePanel()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(PP.text)
                        .frame(width: 48, height: 48)
                        .background(PP.cardHi, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Geri")

                Text(model.panel.title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(PP.text)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 10)
            .frame(height: 64)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 15).onEnded { v in
                if v.translation.height > 60 { model.closePanel() }
            })

            Rectangle().fill(PP.line).frame(height: 0.5)

            Group {
                switch model.panel {
                case .car: CarInfoPanel()
                case .phone: PhonePanel()
                case .music: MusicPanel()
                case .messages: MessagesPanel()
                case .whatsapp: WhatsAppPanel()
                case .settings: SettingsPanel()
                case .none: EmptyView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .clipShape(shape)
        .sheetGlass(shape)
    }
}
