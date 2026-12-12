import SwiftUI

/// Ayarlar: görünüm, navigasyon, ses çıkışı/mikrofon, ekran
struct SettingsPanel: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var nav: NavigationEngine
    @EnvironmentObject var audio: AudioRouter
    @EnvironmentObject var media: MediaHub
    @EnvironmentObject var spotify: SpotifyService
    @AppStorage("theme") private var theme = "auto"
    @AppStorage("map.satellite") private var satellite = false
    @AppStorage("map.traffic") private var traffic = true
    @AppStorage("voiceGuidance") private var voiceGuidance = true
    @AppStorage("keepAwake") private var keepAwake = true
    @AppStorage("map.car3D") private var car3D = true
    @AppStorage("speedLimit.enabled") private var limitOn = true
    @AppStorage("speedLimit.voice") private var limitVoice = true
    @AppStorage("speedLimit.tolerance") private var limitTolerance = 5.0
    @AppStorage("fuel.price") private var fuelPrice = 72.70
    @AppStorage("fuel.calibration") private var fuelCalibration = 1.0
    @AppStorage("car.engine") private var engineRaw = PoloEngine.tsi90.rawValue
    @AppStorage("ui.launchGrid") private var launchGrid = true
    @AppStorage("ui.darkIcons") private var darkIcons = false
    @State private var category = 0
    @State private var priceText = ""

    var body: some View {
        VStack(spacing: 0) {
            DriveTabs(items: ["Görünüm", "Sürüş", "Araç", "Ses ve müzik"], selection: $category)
                .padding(.horizontal, 12).padding(.top, 5)
            ScrollView {
                VStack(spacing: 14) {
                    switch category {
                    case 1: routeOptions
                    case 2: fuelOptions
                    case 3: audioOptions
                    default:
                        appearance
                        permissions
                    }
                }
                .padding(12)
            }
            .id(category)
        }
        .onAppear {
            audio.refreshRoute()
            priceText = TR.decimal(fuelPrice, digits: 2)
        }
    }

    @ViewBuilder private var appearance: some View {
        group("Görünüm") {
            row(icon: "circle.lefthalf.filled", title: "Tema") {
                DriveTabs(items: ["Otomatik", "Koyu", "Açık"], selection: Binding(
                    get: { theme == "dark" ? 1 : theme == "light" ? 2 : 0 },
                    set: { theme = $0 == 1 ? "dark" : $0 == 2 ? "light" : "auto" }
                ))
                .frame(width: 240)
            }
            divider
            row(icon: "square.stack.3d.up.fill", title: "Simgeler") {
                DriveTabs(items: ["Renkli", "Koyu"], selection: Binding(
                    get: { darkIcons ? 1 : 0 }, set: { darkIcons = $0 == 1 }
                )).frame(width: 180)
            }
            divider
            toggleRow(icon: "square.grid.3x3.fill", title: "Uygulamalarla başlat", isOn: $launchGrid)
            divider
            toggleRow(icon: "globe.europe.africa.fill", title: "Uydu görünümü", isOn: $satellite)
            divider
            toggleRow(icon: "car.2.fill", title: "Trafik yoğunluğu", isOn: $traffic)
        }
    }

    @ViewBuilder private var routeOptions: some View {
        group("Navigasyon") {
            toggleRow(icon: "speaker.wave.2.fill", title: "Sesli yönlendirme", isOn: $voiceGuidance)
            divider
            placeRow(icon: "house.fill", title: "Ev", place: nav.home,
                     set: { model.openSearch(.setHome) }, clear: { nav.home = nil })
            divider
            placeRow(icon: "briefcase.fill", title: "İş", place: nav.work,
                     set: { model.openSearch(.setWork) }, clear: { nav.work = nil })
        }

        group("Harita") {
            toggleRow(icon: "car.side.fill", title: "Haritada 3B Polo (kapalıysa ok)", isOn: $car3D)
        }

        group("Hız sınırı") {
            toggleRow(icon: "exclamationmark.octagon.fill", title: "Hız sınırını göster", isOn: $limitOn)
            divider
            toggleRow(icon: "speaker.wave.2.fill", title: "Sınır aşılınca sesli uyar", isOn: $limitVoice)
            divider
            row(icon: "plusminus", title: "Uyarı payı") {
                Picker("", selection: $limitTolerance) {
                    Text("0").tag(0.0)
                    Text("+3").tag(3.0)
                    Text("+5").tag(5.0)
                    Text("+10").tag(10.0)
                }
                .pickerStyle(.segmented)
                .frame(width: 190)
            }
        }
    }

    @ViewBuilder private var fuelOptions: some View {
        group("Yakıt") {
            row(icon: "engine.combustion.fill", title: "Motor") {
                Picker("", selection: $engineRaw) {
                    ForEach(PoloEngine.allCases) { e in Text(e.title).tag(e.rawValue) }
                }
                .pickerStyle(.menu)
                .tint(PP.accent)
            }
            divider
            row(icon: "fuelpump.fill", title: "Benzin litre fiyatı (₺)") {
                TextField("72,70", text: $priceText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(PP.text)
                    .frame(width: 90)
                    .onSubmit(savePrice)
                    .onChange(of: priceText) { _, _ in savePrice() }
            }
            divider
            row(icon: "slider.horizontal.3", title: "Kalibrasyon") {
                Text(fuelCalibration == 1 ? "Yok" : "%\(Int(((fuelCalibration - 1) * 100).rounded()))")
                    .font(.system(size: 13))
                    .foregroundStyle(PP.sub)
                if fuelCalibration != 1 {
                    Button("Sıfırla") { fuelCalibration = 1 }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PP.accent)
                }
            }
        }
    }

    @ViewBuilder private var audioOptions: some View {
        group("Müzik") {
            row(icon: "music.note.list", title: "Kaynak") {
                Picker("", selection: $media.source) {
                    ForEach(MediaSource.allCases) { s in
                        Text(s.title).tag(s)
                    }
                }
                .pickerStyle(.menu)
                .tint(PP.accent)
            }
            divider
            row(icon: "dot.radiowaves.left.and.right", title: "Spotify") {
                if spotify.isConnected {
                    Text(spotify.premiumRequired ? "Bağlı (Premium yok)" : "Bağlı")
                        .font(.system(size: 13))
                        .foregroundStyle(PP.green)
                    Button("Çıkış") { spotify.disconnect() }
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PP.red)
                } else {
                    Button("Bağla") {
                        media.source = .spotify
                        model.toggle(.music)
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(PP.accent)
                }
            }
        }

        VStack(spacing: 6) {
            SectionTitle(text: "YouTube Music ve diğer uygulamalar").padding(.leading, 4)
            ShortcutSetupSteps()
        }

        group("Ses") {
            row(icon: "cable.connector", title: "Çıkış") {
                HStack(spacing: 6) {
                    if audio.isWiredOutput {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(PP.green)
                    }
                    Text(audio.outputName)
                        .font(.system(size: 13))
                        .foregroundStyle(PP.sub)
                        .lineLimit(1)
                }
            }
            divider
            row(icon: "mic.fill", title: "Mikrofon") {
                Text("iPhone mikrofonu (sabit)")
                    .font(.system(size: 13))
                    .foregroundStyle(PP.sub)
            }
            divider
            row(icon: "waveform", title: "Ses testi") {
                Button("Çal") {
                    AudioRouter.shared.speak("PoloGo ses testi. Sesi arabanın hoparlörlerinden duyuyorsanız bağlantı tamam.")
                }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(PP.accent)
            }
        }
    }

    @ViewBuilder private var permissions: some View {
        group("Ekran ve izinler") {
            toggleRow(icon: "sun.max.fill", title: "Ekran hep açık kalsın", isOn: $keepAwake)
            divider
            row(icon: "lock.shield.fill", title: "İzinler (konum, mikrofon, kişiler, müzik)") {
                Button("Ayarları aç") { openAppSettings() }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(PP.accent)
            }
        }

        Text("PoloGo \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0") · VW Polo 2014 · Arayüz 2")
            .font(.system(size: 12))
            .foregroundStyle(PP.sub)
            .padding(.bottom, 6)
    }

    private func savePrice() {
        if let v = Double(priceText.replacingOccurrences(of: ",", with: ".")), v > 1, v < 1000 {
            fuelPrice = v
        }
    }

    // MARK: Parçalar

    private var divider: some View {
        Rectangle().fill(PP.line).frame(height: 0.5).padding(.leading, 54)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 6) {
            SectionTitle(text: title).padding(.leading, 4)
            VStack(spacing: 0) { content() }
                .ppCard(radius: 18, fill: PP.card)
        }
    }

    private func iconColor(_ icon: String) -> Color {
        switch icon {
        case "engine.combustion.fill", "fuelpump.fill", "sun.max.fill", "plusminus": return .orange
        case "music.note.list", "exclamationmark.octagon.fill": return .pink
        case "mic.fill", "waveform", "speaker.wave.2.fill": return .purple
        case "globe.europe.africa.fill", "car.2.fill", "dot.radiowaves.left.and.right": return .teal
        default: return .blue
        }
    }

    private func row<Trailing: View>(icon: String, title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(iconColor(icon).gradient, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
                .font(.system(size: 15))
                .foregroundStyle(PP.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Spacer(minLength: 8)
            trailing()
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 51)
    }

    private func toggleRow(icon: String, title: String, isOn: Binding<Bool>) -> some View {
        row(icon: icon, title: title) {
            Toggle(title, isOn: isOn).labelsHidden().tint(PP.accent)
        }
    }

    private func placeRow(icon: String, title: String, place: SavedPlace?,
                          set: @escaping () -> Void, clear: @escaping () -> Void) -> some View {
        row(icon: icon, title: title) {
            if let place {
                Text(place.name)
                    .font(.system(size: 13))
                    .foregroundStyle(PP.sub)
                    .lineLimit(1)
                Button { clear() } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(PP.sub).frame(width: 44, height: 44).accessibilityLabel("Adresi kaldır")
                }
            }
            Button(place == nil ? "Ekle" : "Değiştir") { set() }
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(PP.accent)
        }
    }
}
