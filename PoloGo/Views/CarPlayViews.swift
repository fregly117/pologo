import SwiftUI

// MARK: - Sol kenar çubuğu

struct Sidebar: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var voice: VoiceAssistant
    @EnvironmentObject var media: MediaHub

    var body: some View {
        GeometryReader { g in
            // saat bloğu + 5 düğme dikeyde sığacak şekilde
            let icon: CGFloat = min(54, max(36, (g.size.height - 92) / 5))
            VStack(spacing: 0) {
                ClockBlock()
                    .padding(.top, 8)

                Spacer(minLength: 2)

                VStack(spacing: 8) {
                    sideApp(AppIconView(app: .maps, size: icon), size: icon, title: "Haritalar",
                            active: model.screen == .map && model.panel == .none) {
                        model.openMap()
                    }
                    sideApp(media.source == .appleMusic
                                ? AppIconView(app: .music, size: icon)
                                : AppIconView(symbol: media.source.icon, colors: media.source.colors, size: icon),
                            size: icon, title: media.source.title, active: model.panel == .music) {
                        model.toggle(.music)
                    }
                    sideApp(AppIconView(app: AppKind.from(model.lastApp), size: icon), size: icon, title: model.lastApp.title,
                            active: model.panel == model.lastApp) {
                        model.toggle(model.lastApp)
                    }
                }

                Spacer(minLength: 2)

                SideMicButton(size: icon, listening: voice.phase == .listening) {
                    model.startVoice()
                }

                Spacer(minLength: 2)

                Button {
                    model.homeButton()
                } label: {
                    Image(systemName: homeIcon)
                        .font(.system(size: icon * 0.51, weight: .bold))
                        .foregroundStyle(PP.text)
                        .frame(width: max(44, icon), height: max(44, icon))
                        .contentShape(Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(model.screen == .dashboard && model.panel == .none ? "Uygulamalar" : "Gösterge")
                .padding(.bottom, 8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(.black.opacity(0.18), in: RoundedRectangle(cornerRadius: 29, style: .continuous))
        .liquidGlass(RoundedRectangle(cornerRadius: 29, style: .continuous))
        .environment(\.colorScheme, .dark)
    }

    private var homeIcon: String {
        (model.screen == .dashboard && model.panel == .none) ? "square.grid.3x3.fill" : "rectangle.grid.1x2.fill"
    }

    private func sideApp(_ iconView: AppIconView, size: CGFloat, title: String, active: Bool,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            iconView
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.245 + 3, style: .continuous)
                        .stroke(PP.text.opacity(active ? 0.94 : 0), lineWidth: 2)
                        .padding(-2.5)
                )
                .frame(width: size + 10, height: max(44, size))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(title)
        .accessibilityAddTraits(active ? .isSelected : [])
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
                    .font(.system(size: 20, weight: .bold, design: .rounded))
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
            .dynamicTypeSize(...DynamicTypeSize.large)
        }
    }
}

struct SideMicButton: View {
    let size: CGFloat
    let listening: Bool
    let action: () -> Void


    var body: some View {
        Button(action: action) {
            VoiceIconArt(size: size * 1.26)
                .frame(width: max(44, size), height: max(44, size))
                .scaleEffect(listening ? 1.06 : 0.94)
                .contentShape(Circle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Sesli komut")
    }
}

// MARK: - Uygulama ızgarası

struct AppGridView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var media: MediaHub

    // Sesli komut her sayfada kenar çubuğunda.
    private let apps: [AppKind] = [.phone, .music, .maps, .messages, .car, .whatsapp, .search, .settings]

    var body: some View {
        GeometryReader { g in
            let width = g.size.width / 4
            let height = max(0, (g.size.height - 22) / 2)
            let size: CGFloat = max(44, min(104, width * 0.68, height - 38))
            VStack(spacing: 0) {
                ForEach(0..<2, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<4, id: \.self) { column in
                            tile(apps[row * 4 + column], size: size)
                                .frame(width: width, height: height)
                        }
                    }
                }
                HStack(spacing: 8) {
                    Circle().fill(.white.opacity(0.44)).frame(width: 7, height: 7)
                    Circle().fill(.white).frame(width: 7, height: 7)
                }
                .padding(.horizontal, 11).frame(height: 20)
                .background(.black.opacity(0.26), in: Capsule()).accessibilityHidden(true)
            }
        }
        .contentShape(Rectangle())
    }

    private func tile(_ app: AppKind, size: CGFloat) -> some View {
        let title = app == .music && media.source != .other ? media.source.title : app.title
        return Button { model.open(app) } label: {
            VStack(spacing: 7) {
                iconView(app, size: size)
                Text(title)
                    .font(.system(size: size < 78 ? 16 : 18, weight: .semibold))
                    .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.76)
                    .shadow(color: .black.opacity(0.92), radius: 3, y: 1)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }.buttonStyle(PressableStyle()).accessibilityLabel(title)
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
            let width = min(max(g.size.width * 0.425, 240), 352)
            let playerHeight = max(122, (g.size.height - 10) * 0.50)
            HStack(spacing: 10) {
                MapCard().frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(spacing: 10) {
                    PoloWidget(compact: g.size.height < 338)
                        .frame(height: max(0, g.size.height - playerHeight - 10))
                    NowPlayingCard(compact: playerHeight < 160)
                        .frame(height: playerHeight)
                }
                .frame(width: width)
            }
        }
        .contentShape(Rectangle())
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
            .onTapGesture { if !model.showSearch { model.openMap() } }
            .accessibilityAction(named: Text("Haritayı büyüt")) { model.openMap() }
            .shadow(color: .black.opacity(0.2), radius: 10, x: 0, y: 4)
    }
}

/// Şimdi Çalıyor kartı
struct NowPlayingCard: View {
    var compact = false
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var media: MediaHub
    @EnvironmentObject var volume: VolumeController

    var body: some View {
        VStack(spacing: compact ? 4 : 7) {
            HStack(spacing: 10) {
                Artwork(image: media.artwork, size: compact ? 48 : 66, radius: 13, source: media.source)
                    .shadow(color: .black.opacity(0.36), radius: 6, y: 3)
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
                if !compact {
                    AppIconView(symbol: media.source.icon, colors: media.source.colors, size: 26)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { model.show(.music) }
            .accessibilityAddTraits(.isButton)

            if media.hasNowPlaying {
                ProgressBar(value: media.duration > 0 ? media.position / media.duration : 0)
                    .frame(height: 3)
            }

            HStack(spacing: 0) {
                control(volume.volume < 0.01 ? "speaker.slash.fill" : "speaker.wave.1.fill", 16,
                        tint: volume.volume < 0.01 ? PP.red : PP.sub) { volume.step(-0.0625) }
                control("backward.fill", 20) { media.previous() }
                control(playIcon, 26) { media.togglePlay() }
                control("forward.fill", 20) { media.next() }
                control("speaker.wave.3.fill", 16, tint: PP.sub) { volume.step(0.0625) }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, compact ? 6 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(PlayerBackdrop(artwork: media.artwork, colors: media.source.colors))
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.26)))
        .environment(\.colorScheme, .dark)
    }

    private var playIcon: String {
        media.isPlaying ? "pause.fill" : "play.fill"
    }

    private func controlTitle(_ icon: String) -> String {
        switch icon {
        case "backward.fill": return "Önceki parça"
        case "forward.fill": return "Sonraki parça"
        case "pause.fill": return "Duraklat"
        case "play.fill": return "Oynat"
        case "speaker.wave.3.fill": return "Sesi artır"
        default: return "Sesi azalt"
        }
    }

    private func control(_ icon: String, _ size: CGFloat, tint: Color = PP.text,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(icon == playIcon ? Color.black : tint)
                .frame(maxWidth: .infinity)
                .frame(height: compact ? 44 : 48)
                .background(icon == playIcon ? Color.white : Color.clear, in: Circle())
                .accessibilityLabel(controlTitle(icon))
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
    }
}

/// Polo widget'ı: hız, yolculuk / sonraki dönüş, aracın yan görünümü
struct PoloWidget: View {
    var compact = false
    @EnvironmentObject var limits: SpeedLimitService
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var location: LocationService
    @EnvironmentObject var nav: NavigationEngine

    var body: some View {
        VStack(spacing: 3) {
            HStack(spacing: 3) {
                VStack(alignment: .leading, spacing: -4) {
                    Text("\(Int(location.speedKmh.rounded()))")
                        .font(.system(size: compact ? 46 : 58, weight: .bold, design: .rounded))
                        .monospacedDigit().contentTransition(.numericText())
                        .foregroundStyle(limits.isOver ? PP.red : PP.text)
                        .lineLimit(1).minimumScaleFactor(0.55)
                    Text("km/sa").font(.system(size: 13, weight: .semibold)).foregroundStyle(PP.sub)
                }
                .frame(width: compact ? 74 : 92, alignment: .leading)
                Image("PoloSide")
                    .resizable().scaledToFit()
                    .shadow(color: .black.opacity(0.38), radius: 5, y: 5)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                if limits.limit != nil { SpeedLimitSign(size: compact ? 34 : 40) }
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 4) {
                info
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
                    .foregroundStyle(PP.sub).accessibilityHidden(true)
            }
            .padding(.horizontal, 10).frame(height: compact ? 44 : 48)
            .background(PP.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .padding(.horizontal, 10).padding(.vertical, compact ? 6 : 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(LinearGradient(colors: [PP.sky.opacity(0.18), .clear, PP.lagoon.opacity(0.21)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .liquidGlass(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .onTapGesture { model.show(.car) }
        .onLongPressGesture(minimumDuration: 0.6) { model.saveParkingManually() }
        .accessibilityAction(named: Text("Polo bilgileri")) { model.show(.car) }
        .accessibilityAction(named: Text("Park yerini kaydet")) { model.saveParkingManually() }
    }

    @ViewBuilder private var info: some View {
        if nav.isNavigating {
            HStack(spacing: 8) {
                ManeuverIcon(maneuver: nav.maneuver, size: 22, instruction: nav.upcomingInstruction)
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
            Text("km/sa")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(PP.sub)
        }
        .frame(width: 64, height: 64)
        .liquidGlass(Circle())
        .overlay {
            Circle().trim(from: 0, to: CGFloat(min(max(location.speedKmh / 200, 0), 1)) * 0.78)
                .stroke(limits.isOver ? PP.red : PP.sky, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(130)).padding(3)
                .allowsHitTesting(false)
        }
    }
}

// MARK: - Uygulama sayfası (CarPlay şablonu gibi: geri düğmesi + başlık)

struct PanelScreen: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var media: MediaHub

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
                        .liquidGlass(Circle(), interactive: true)
                        .contentShape(Circle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Geri")

                Spacer(minLength: 0)
                if model.panel == .music {
                    AppIconView(symbol: media.source.icon, colors: media.source.colors, size: 33)
                } else {
                    AppIconView(app: AppKind.from(model.panel), size: 33)
                }
                Text(model.panel == .music && media.source != .other ? media.source.title : model.panel.title)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(PP.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
                Button {
                    model.closePanel()
                    model.screen = .apps
                } label: {
                    Image(systemName: "square.grid.3x3.fill")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(PP.text).frame(width: 48, height: 48)
                        .liquidGlass(Circle(), interactive: true)
                }.buttonStyle(PressableStyle()).accessibilityLabel("Uygulamalar")
            }
            .padding(.horizontal, 10)
            .frame(height: 56)
            .background(LinearGradient(colors: [(AppKind.from(model.panel).colors.last ?? PP.sky).opacity(0.21), .clear], startPoint: .leading, endPoint: .trailing))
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
