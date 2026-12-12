import SwiftUI

/// Polo paneli: yolculuk bilgisayarı ve park yeri
struct CarInfoPanel: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var location: LocationService
    @EnvironmentObject var fuel: FuelService
    @EnvironmentObject var limits: SpeedLimitService
    @AppStorage("car.engine") private var engineRaw = PoloEngine.tsi90.rawValue
    @AppStorage("car.view2") private var view = 0
    @State private var confirmReset = false
    @State private var calibrating = false
    @State private var dashboardAvg = ""

    private let views = [("Yan", "PoloSide"), ("Üst", "PoloTop"), ("Ön", "PoloFront"), ("Arka", "PoloRear")]

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                hero
                SectionTitle(text: "Yolculuk")
                HStack(spacing: 8) {
                    StatTile(value: TR.distance(location.tripDistance), label: "Mesafe", icon: "road.lanes")
                    StatTile(value: TR.duration(location.tripMovingTime), label: "Süre", icon: "timer")
                    StatTile(value: "\(Int(location.tripAverageSpeed.rounded()))", label: "Ort. km/h",
                             icon: "gauge.with.dots.needle.33percent")
                    StatTile(value: "\(Int(location.tripMaxSpeed.rounded()))", label: "Maks. km/h",
                             icon: "gauge.with.dots.needle.100percent")
                }
                SectionTitle(text: "Yakıt")
                fuelSection
                SectionTitle(text: "Park yeri")
                parkingSection
            }
            .padding(12)
        }
        .confirmationDialog("Yolculuk bilgileri sıfırlansın mı?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Sıfırla", role: .destructive) { model.resetTrip() }
            Button("Vazgeç", role: .cancel) {}
        }
        .alert("Aracın göstergesindeki ortalama", isPresented: $calibrating) {
            TextField("ör. 6,4", text: $dashboardAvg)
                .keyboardType(.decimalPad)
            Button("Kaydet") {
                if let v = Double(dashboardAvg.replacingOccurrences(of: ",", with: ".")), v > 2, v < 25 {
                    fuel.calibrate(dashboardAverage: v, tripDistance: location.tripDistance)
                    model.showToast("Yakıt hesabı aracına göre ayarlandı")
                }
                dashboardAvg = ""
            }
            Button("Vazgeç", role: .cancel) { dashboardAvg = "" }
        } message: {
            Text("Yolculuğu sıfırladığın andan beri aracın yol bilgisayarının gösterdiği L/100 km değerini gir. PoloGo hesabını buna göre düzeltir.")
        }
    }

    // MARK: Araç

    private var hero: some View {
        HStack(spacing: 10) {
            VStack(spacing: 6) {
                Image(views[max(0, min(view, views.count - 1))].1)
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(maxWidth: .infinity)
                    .frame(height: 122)
                    .background(RadialGradient(colors: [PP.sky.opacity(0.23), .clear], center: .center,
                                               startRadius: 0, endRadius: 116))
                    .shadow(color: .black.opacity(0.35), radius: 10, x: 0, y: 6)
                    .id(view)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                DriveTabs(items: views.map { $0.0 }, selection: $view.animation(.easeInOut(duration: 0.2)))
                    .frame(maxWidth: 300)
            }
            .frame(minWidth: 202, maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 4) {
                Text("Volkswagen Polo")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(PP.text)
                Text("2014 · 6C · Beyaz · Sunroof")
                    .font(.system(size: 13))
                    .foregroundStyle(PP.sub)
                Menu {
                    Picker("Motor", selection: $engineRaw) {
                        ForEach(PoloEngine.allCases) { e in Text(e.title).tag(e.rawValue) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(PoloEngine(rawValue: engineRaw)?.title ?? "1.2 TSI")
                            .font(.system(size: 13, weight: .semibold))
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(PP.sky)
                    .frame(minHeight: 44)
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    Text(TR.dayTime(location.tripStart)).accessibilityLabel("Yolculuk başlangıcı \(TR.dayTime(location.tripStart))")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(PP.sub)
                        .lineLimit(1)
                    Button { confirmReset = true } label: {
                        Text("Sıfırla").frame(minWidth: 54, minHeight: 44).contentShape(Rectangle())
                    }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(PP.accent)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(LinearGradient(colors: [PP.sky.opacity(0.35), .clear, PP.lagoon.opacity(0.18)],
                                   startPoint: .leading, endPoint: .trailing))
        .ppCard(radius: 21, fill: PP.card)
    }

    // MARK: Yakıt

    private var fuelSection: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                StatTile(value: "\(TR.decimal(fuel.tripLiters, digits: 2)) L", label: "Yakılan", icon: "fuelpump.fill")
                StatTile(value: fuel.average(distance: location.tripDistance).map { TR.decimal($0) } ?? "–",
                         label: "Ort. L/100 km", icon: "chart.line.uptrend.xyaxis")
                StatTile(value: fuel.instantPer100.map { TR.decimal($0) } ?? (location.speedKmh < 1 ? "\(TR.decimal(fuel.instantPerHour)) L/sa" : "–"),
                         label: fuel.instantPer100 == nil && location.speedKmh < 1 ? "Anlık tüketim" : "Anlık L/100 km", icon: "speedometer")
                StatTile(value: "₺\(Int((fuel.tripLiters * fuel.price).rounded()))", label: "Yakıt tutarı", icon: "turkishlirasign.circle")
            }
            HStack(spacing: 10) {
                Image(systemName: "info.circle")
                    .foregroundStyle(PP.sub)
                Text("GPS hızı, ivme ve yokuştan hesaplanır (\(PoloEngine(rawValue: engineRaw)?.title ?? "1.2 TSI")). Göstergeyle eşitlemek için kalibre et.")
                    .font(.system(size: 11))
                    .foregroundStyle(PP.sub)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                PillButton(title: "Kalibre et", icon: "slider.horizontal.3", filled: false) {
                    calibrating = true
                }
                .disabled(location.tripDistance < 5000)
                .opacity(location.tripDistance < 5000 ? 0.5 : 1)
            }
            .padding(.horizontal, 4)
        }
    }

    private var parkingSection: some View {
        HStack(spacing: 10) {
            Image(systemName: "parkingsign.circle.fill")
                .font(.system(size: 28))
                .foregroundStyle(PP.accent)
            VStack(alignment: .leading, spacing: 1) {
                if let park = location.parking {
                    Text(park.address ?? "Park yeri kayıtlı")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PP.text)
                        .lineLimit(1)
                    Text(TR.dayTime(park.date))
                        .font(.system(size: 11))
                        .foregroundStyle(PP.sub)
                } else {
                    Text("Park yeri kayıtlı değil")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PP.text)
                        .lineLimit(1)
                    Text("Park edince kaydet")
                        .font(.system(size: 11))
                        .foregroundStyle(PP.sub)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if location.parking != nil {
                Button { location.clearParking() } label: {
                    Image(systemName: "trash").accessibilityLabel("Park kaydını sil")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(PP.red)
                        .frame(width: 46, height: 46)
                        .background(PP.cardHi)
                        .clipShape(Circle())
                }
                .buttonStyle(PressableStyle())
                PillButton(title: "Polo'ya git", icon: "figure.walk", filled: true) {
                    model.closePanel()
                    model.navigateToCar()
                }
            }
            PillButton(title: location.parking == nil ? "Kaydet" : "Güncelle", icon: "mappin.and.ellipse",
                       filled: location.parking == nil) {
                if location.saveParking() {
                    model.showToast("Park yeri kaydedildi")
                } else {
                    model.showToast("Konum henüz alınamadı")
                }
            }
        }
        .padding(10)
        .ppCard(radius: 14, fill: PP.cardHi)
    }
}

struct StatTile: View {
    private var tint: Color {
        switch icon {
        case "fuelpump.fill", "turkishlirasign.circle", "chart.line.uptrend.xyaxis", "speedometer": return PP.lagoon
        default: return PP.sky
        }
    }
    let value: String
    let label: String
    let icon: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30).background(tint.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(.system(size: 17, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(PP.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(label).lineLimit(1).minimumScaleFactor(0.76)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(PP.sub)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .ppCard(radius: 15, fill: PP.card)
    }
}

struct PillButton: View {
    let title: String
    let icon: String
    var filled: Bool = true
    var tint: Color = PP.accent
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 14, weight: .semibold))
                .lineLimit(1)
                .fixedSize()
                .foregroundStyle(filled ? Color.white : PP.text)
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(filled ? tint : PP.cardHi)
                .clipShape(Capsule())
        }
        .buttonStyle(PressableStyle())
    }
}
