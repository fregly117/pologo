import SwiftUI

// MARK: - Manevra oku

/// Dönüş oku. Sola çıkan dönel kavşak, sağa dönen simgenin aynadaki hâliyle çizilir.
struct ManeuverIcon: View {
    let maneuver: Maneuver
    var size: CGFloat = 32
    var instruction: String = ""

    // Yalnız tek ve açık bir dönüş tarifinde simgenin yönünü eşleştir.
    private var displayed: Maneuver {
        let words = TR.tokens(instruction)
        let turns = zip(words, words.dropFirst()).compactMap { pair -> Bool? in
            guard ["dön", "dönün", "dönünüz"].contains(pair.1) else { return nil }
            if pair.0 == "sola" { return true }
            if pair.0 == "sağa" { return false }
            return nil
        }
        guard turns.count == 1, let left = turns.first else { return maneuver }
        switch maneuver {
        case .turn, .slight, .sharp, .straight:
            if words.contains("hafif") { return .slight(left: left) }
            if words.contains("keskin") || words.contains("tam") { return .sharp(left: left) }
            return .turn(left: left)
        default: return maneuver
        }
    }

    var body: some View {
        let arrow = displayed
        Image(systemName: arrow.symbol)
            .font(.system(size: size, weight: .bold))
            .scaleEffect(x: arrow.mirrored ? -1 : 1, y: 1)
            .accessibilityHidden(true)
    }
}

// MARK: - Hız sınırı levhası

/// Türkiye tipi hız sınırı levhası: beyaz zemin, kırmızı çember. Sınır aşılınca yanıp söner.
struct SpeedLimitSign: View {
    @EnvironmentObject var limits: SpeedLimitService
    var size: CGFloat = 54
    @State private var flash = false
    @Environment(\.accessibilityReduceMotion) private var reduced

    var body: some View {
        Group {
            if let limit = limits.limit {
                ZStack {
                    Circle().fill(.white)
                    Circle()
                        .strokeBorder(Color(uiColor: UIColor(hex: 0xE3211B)), lineWidth: size * 0.11)
                    Text("\(limit)")
                        .font(.system(size: size * (limit >= 100 ? 0.36 : 0.42), weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.black)
                        .minimumScaleFactor(0.6)
                        .padding(size * 0.14)
                }
                .frame(width: size, height: size)
                .overlay(
                    Circle()
                        .stroke(Color(uiColor: UIColor(hex: 0xFF3B30)), lineWidth: 4)
                        .padding(-5)
                        .opacity(limits.isOver ? (flash || reduced ? 1 : 0.25) : 0)
                )
                .scaleEffect(limits.isOver && flash && !reduced ? 1.06 : 1)
                .shadow(color: .black.opacity(0.28), radius: 5, x: 0, y: 2)
                .opacity(limits.isInferred ? 0.92 : 1)
                .transition(.scale.combined(with: .opacity))
                .onChange(of: limits.isOver) { _, over in
                    if over && !reduced {
                        withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { flash = true }
                    } else {
                        withAnimation(.easeOut(duration: 0.2)) { flash = false }
                    }
                }
                .accessibilityLabel("Hız sınırı \(limit)")
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: limits.limit)
    }
}

// MARK: - Görüşme kartı

/// PoloGo'dan başlatılan arama sürerken üstte görünen kart (CarPlay'deki gibi)
struct CallBanner: View {
    @EnvironmentObject var calls: CallMonitor
    @EnvironmentObject var contacts: ContactsService

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(PP.green.opacity(0.18)).frame(width: 46, height: 46)
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(calls.phase == .ended ? PP.red : PP.green)
                    .symbolEffect(.pulse, isActive: calls.phase == .dialing)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(PP.text)
                    .lineLimit(1)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Text(subtitle(now: ctx.date))
                        .font(.system(size: 13, weight: .medium))
                        .monospacedDigit()
                        .foregroundStyle(PP.sub)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if calls.phase == .ended || calls.phase == .dialing {
                Button { calls.dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(PP.sub)
                        .frame(width: 40, height: 40)
                        .background(PP.cardHi, in: Circle())
                }
                .buttonStyle(PressableStyle())
            }
        }
        .padding(.leading, 10)
        .padding(.trailing, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: 380)
        .liquidGlass(Capsule())
    }

    private var icon: String {
        switch calls.phase {
        case .ended: return "phone.down.fill"
        case .active: return "phone.fill"
        default: return calls.incoming ? "phone.arrow.down.left.fill" : "phone.arrow.up.right.fill"
        }
    }

    private var title: String {
        if let n = calls.name, !n.isEmpty { return n }
        if let num = calls.number {
            return contacts.contacts.first { c in
                c.phones.contains { $0.number.filter(\.isNumber).hasSuffix(String(num.filter(\.isNumber).suffix(10))) }
            }?.name ?? num
        }
        return calls.incoming ? "Gelen arama" : "Telefon"
    }

    private func subtitle(now: Date) -> String {
        switch calls.phase {
        case .dialing: return calls.incoming ? "Çalıyor…" : "Aranıyor…"
        case .ended: return "Arama bitti"
        case .active:
            guard let start = calls.connectedAt else { return "Görüşme" }
            let s = max(0, Int(now.timeIntervalSince(start)))
            return String(format: "Görüşme · %d:%02d", s / 60, s % 60)
        case .idle: return ""
        }
    }
}

// MARK: - Yakıt kartı

/// Anlık / ortalama tüketim ve bu yolculukta yakılan yakıt
struct FuelSummary: View {
    @EnvironmentObject var fuel: FuelService
    @EnvironmentObject var location: LocationService
    var compact = false

    var body: some View {
        HStack(spacing: compact ? 6 : 10) {
            Image(systemName: "fuelpump.fill")
                .font(.system(size: compact ? 13 : 16, weight: .semibold))
                .foregroundStyle(PP.orange)
            VStack(alignment: .leading, spacing: 0) {
                Text(primary)
                    .font(.system(size: compact ? 15 : 18, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(PP.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(secondary)
                    .font(.system(size: compact ? 12 : 13, weight: .medium))
                    .foregroundStyle(PP.sub)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
    }

    private var primary: String {
        if let i = fuel.instantPer100 { return "\(TR.decimal(i)) L/100" }
        if location.speedKmh < 1 && fuel.instantPerHour > 0 { return "\(TR.decimal(fuel.instantPerHour)) L/sa" }
        if let avg = fuel.average(distance: location.tripDistance) { return "\(TR.decimal(avg)) L/100" }
        return "– L/100"
    }

    private var secondary: String {
        let used = "\(TR.decimal(fuel.tripLiters, digits: 2)) L yakıldı"
        if fuel.instantPer100 != nil, let avg = fuel.average(distance: location.tripDistance) {
            return "ort. \(TR.decimal(avg)) · \(used)"
        }
        return used
    }
}

// MARK: - CarPlay tarzı uygulama simgesi

/// iOS 26 CarPlay simgesi: sürekli köşeli kare, katmanlı renk, üstte cam parıltısı, ince kenar.
/// Haritalar, Polo ve Sesli Komut için özel çizim; diğerlerinde SF Symbol.
struct AppIconView: View {
    var symbol: String
    var colors: [Color]
    var size: CGFloat = 60
    var app: AppKind? = nil

    init(symbol: String, colors: [Color], size: CGFloat = 60) {
        self.symbol = symbol
        self.colors = colors
        self.size = size
    }

    init(app: AppKind, size: CGFloat = 60) {
        self.symbol = app.symbol
        self.colors = app.colors
        self.size = size
        self.app = app
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.245, style: .continuous)
        ZStack {
            shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            art
            // üst cam parıltısı
            shape.fill(LinearGradient(stops: [
                .init(color: .white.opacity(0.19), location: 0),
                .init(color: .white.opacity(0.06), location: 0.45),
                .init(color: .clear, location: 0.85)
            ], startPoint: .top, endPoint: .bottom))
            .blendMode(.plusLighter)
            .opacity(app == .maps ? 0.5 : 1)
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(
            shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.08), .black.opacity(0.18)],
                               startPoint: .top, endPoint: .bottom),
                lineWidth: max(0.8, size * 0.016))
        )
        .shadow(color: .black.opacity(0.30), radius: size * 0.09, x: 0, y: size * 0.05)
    }

    @ViewBuilder private var art: some View {
        switch app {
        case .maps: MapsIconArt(size: size)
        case .car: PoloIconArt(size: size)
        case .voice: VoiceIconArt(size: size)
        default:
            Image(systemName: symbol)
                .font(.system(size: size * 0.51, weight: .semibold))
                .symbolRenderingMode(.monochrome)
                .foregroundStyle(
                    LinearGradient(colors: [.white, .white.opacity(0.88)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.25), radius: size * 0.03, x: 0, y: size * 0.02)
        }
    }
}

/// Haritalar simgesi: açık renkli harita karesi, yollar, park alanı, mavi rota ve konum oku
private struct MapsIconArt: View {
    let size: CGFloat
    var body: some View {
        Canvas { ctx, sz in
            let w = sz.width, h = sz.height
            ctx.fill(Path(CGRect(origin: .zero, size: sz)), with: .color(Color(uiColor: UIColor(hex: 0xF2EFE6))))
            // park
            var park = Path()
            park.addRoundedRect(in: CGRect(x: w * 0.55, y: h * 0.05, width: w * 0.5, height: h * 0.34),
                                cornerSize: CGSize(width: w * 0.06, height: w * 0.06))
            ctx.fill(park, with: .color(Color(uiColor: UIColor(hex: 0xBFE3A5))))
            // su
            var water = Path()
            water.move(to: CGPoint(x: 0, y: h * 0.72))
            water.addCurve(to: CGPoint(x: w * 0.42, y: h * 1.02), control1: CGPoint(x: w * 0.18, y: h * 0.74),
                           control2: CGPoint(x: w * 0.3, y: h * 0.86))
            water.addLine(to: CGPoint(x: 0, y: h * 1.02))
            water.closeSubpath()
            ctx.fill(water, with: .color(Color(uiColor: UIColor(hex: 0x9FD3F5))))
            // yollar
            func road(_ a: CGPoint, _ b: CGPoint, _ width: CGFloat, _ color: UInt32) {
                var p = Path(); p.move(to: a); p.addLine(to: b)
                ctx.stroke(p, with: .color(Color(uiColor: UIColor(hex: color))),
                           style: StrokeStyle(lineWidth: width, lineCap: .round))
            }
            road(CGPoint(x: -w * 0.1, y: h * 0.48), CGPoint(x: w * 1.1, y: h * 0.30), w * 0.13, 0xFFFFFF)
            road(CGPoint(x: w * 0.30, y: -h * 0.1), CGPoint(x: w * 0.52, y: h * 1.1), w * 0.10, 0xFFFFFF)
            road(CGPoint(x: -w * 0.1, y: h * 0.48), CGPoint(x: w * 1.1, y: h * 0.30), w * 0.055, 0xFFD25A)
            // rota
            var route = Path()
            route.move(to: CGPoint(x: w * 0.47, y: h * 0.95))
            route.addLine(to: CGPoint(x: w * 0.40, y: h * 0.43))
            route.addLine(to: CGPoint(x: w * 0.95, y: h * 0.33))
            ctx.stroke(route, with: .color(Color(uiColor: UIColor(hex: 0x0A84FF))),
                       style: StrokeStyle(lineWidth: w * 0.075, lineCap: .round, lineJoin: .round))
            // ok
            let c = CGPoint(x: w * 0.46, y: h * 0.74)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - w * 0.13, y: c.y - w * 0.13, width: w * 0.26, height: w * 0.26)),
                     with: .color(.white))
            var arrow = Path()
            arrow.move(to: CGPoint(x: c.x, y: c.y - w * 0.09))
            arrow.addLine(to: CGPoint(x: c.x + w * 0.07, y: c.y + w * 0.075))
            arrow.addLine(to: CGPoint(x: c.x, y: c.y + w * 0.035))
            arrow.addLine(to: CGPoint(x: c.x - w * 0.07, y: c.y + w * 0.075))
            arrow.closeSubpath()
            ctx.fill(arrow, with: .color(Color(uiColor: UIColor(hex: 0x0A84FF))))
        }
        .frame(width: size, height: size)
    }
}

/// Polo simgesi: koyu zemin üzerinde beyaz Polo'nun yandan görünüşü
private struct PoloIconArt: View {
    let size: CGFloat
    var body: some View {
        ZStack {
            RadialGradient(colors: [Color(uiColor: UIColor(hex: 0x3B6FD8)).opacity(0.55), .clear],
                           center: .init(x: 0.5, y: 0.75), startRadius: 0, endRadius: size * 0.6)
            Image("PoloSide")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: size * 0.92)
                .offset(y: size * 0.06)
                .shadow(color: .black.opacity(0.5), radius: size * 0.04, x: 0, y: size * 0.03)
        }
        .frame(width: size, height: size)
    }
}

/// Sesli komut simgesi: koyu zemin üzerinde parlayan renkli küre
private struct VoiceIconArt: View {
    let size: CGFloat
    var body: some View {
        ZStack {
            Circle()
                .fill(AngularGradient(colors: [
                    Color(uiColor: UIColor(hex: 0xFF4FA3)), Color(uiColor: UIColor(hex: 0x8A5CFF)),
                    Color(uiColor: UIColor(hex: 0x2FB8FF)), Color(uiColor: UIColor(hex: 0x3CF0C4)),
                    Color(uiColor: UIColor(hex: 0xFF4FA3))
                ], center: .center))
                .frame(width: size * 0.62, height: size * 0.62)
                .blur(radius: size * 0.05)
            Circle()
                .fill(RadialGradient(colors: [.white.opacity(0.95), .white.opacity(0.0)],
                                     center: .init(x: 0.42, y: 0.38), startRadius: 0, endRadius: size * 0.26))
                .frame(width: size * 0.5, height: size * 0.5)
            Image(systemName: "waveform")
                .font(.system(size: size * 0.26, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.3), radius: 2)
        }
    }
}
