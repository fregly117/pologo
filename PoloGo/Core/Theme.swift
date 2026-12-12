import SwiftUI
import UIKit

// MARK: - Renkler (iOS 26 CarPlay görünümü; koyu / açık tema otomatik)

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255,
                  green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255,
                  alpha: alpha)
    }
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}

enum PP {
    static let lagoon = Color(light: 0x00696C, dark: 0x68E5D4)
    static let sky = Color(light: 0x005BB7, dark: 0x77BBFF)
    static let solid = Color(light: 0xEDF3FA, dark: 0x122136)
    // iOS 26 CarPlay: duvar kağıdı üzerinde yarı saydam cam katmanlar
    static let bg      = Color(light: 0xDCE6F1, dark: 0x060E1B)
    static let panel   = Color(light: 0xE3E8EF, dark: 0x0B1322)
    static let card    = Color(light: 0xFFFFFF, dark: 0xFFFFFF, lightAlpha: 0.62, darkAlpha: 0.09)
    static let cardHi  = Color(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.07, darkAlpha: 0.115)
    static let sheet   = Color(light: 0xF1F5FD, dark: 0x050812, lightAlpha: 0.78, darkAlpha: 0.80)
    static let dock    = Color(light: 0xF6F6F7, dark: 0x101113)
    static let text    = Color(light: 0x0C0D10, dark: 0xFAFCFF)
    static let sub     = Color(light: 0x435167, dark: 0xB8C5D7)
    static let line    = Color(light: 0x000000, dark: 0xFFFFFF, lightAlpha: 0.10, darkAlpha: 0.13)
    static let road    = Color(light: 0xCDCFD4, dark: 0x17181B)
    static let roadLine = Color(light: 0xFFFFFF, dark: 0x5A5D64)

    static let accent  = Color(uiColor: UIColor(hex: 0x0A84FF))   // iOS mavisi
    static let red     = Color(uiColor: UIColor(hex: 0xFF3B30))
    static let green   = Color(uiColor: UIColor(hex: 0x30D158))
    static let pink    = Color(uiColor: UIColor(hex: 0xFA2D55))
    static let orange  = Color(uiColor: UIColor(hex: 0xFF9F0A))
}

extension Color {
    init(light: UInt32, dark: UInt32, lightAlpha: CGFloat, darkAlpha: CGFloat) {
        self.init(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(hex: dark, alpha: darkAlpha)
                : UIColor(hex: light, alpha: lightAlpha)
        })
    }
}

// MARK: - Liquid Glass

/// iOS 26'da gerçek Liquid Glass, daha eski sürümlerde buzlu cam + ince ışık kenarı
struct LiquidGlass<S: Shape>: ViewModifier {
    let shape: S
    var interactive = false
    @Environment(\.accessibilityReduceTransparency) private var opaque

    func body(content: Content) -> some View {
        if opaque {
            content.background(PP.solid, in: shape)
                .overlay(shape.stroke(PP.line, lineWidth: 1).allowsHitTesting(false))
        } else {
            #if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                if interactive {
                    content.glassEffect(.regular.interactive(), in: shape)
                } else {
                    content.glassEffect(.regular, in: shape)
                }
            } else {
                fallback(content)
            }
            #else
            fallback(content)
            #endif
        }
    }

    private func fallback(_ content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: shape)
            .overlay(
                shape.stroke(
                    LinearGradient(colors: [.white.opacity(0.38), .white.opacity(0.06)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(0.18), radius: 10, x: 0, y: 4)
    }
}

/// Büyük sayfalar için okunaklı (daha koyu) cam
struct SheetGlass<S: Shape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var opaque
    let shape: S
    func body(content: Content) -> some View {
        content
            .background(opaque ? PP.solid : PP.sheet, in: shape)
            .background(.regularMaterial, in: shape)
            .overlay(
                shape.stroke(
                    LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.04)],
                                   startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(0.25), radius: 16, x: 0, y: 6)
    }
}

extension View {
    func liquidGlass<S: Shape>(_ shape: S, interactive: Bool = false) -> some View {
        modifier(LiquidGlass(shape: shape, interactive: interactive))
    }

    func sheetGlass<S: Shape>(_ shape: S) -> some View {
        modifier(SheetGlass(shape: shape))
    }
}

/// Yatay ekrana uyarlanan, taşan kenarları kesilen üç katmanlı duvar kâğıdı.
struct Wallpaper: View {
    @Environment(\.colorScheme) private var scheme
    private func ink(_ hex: UInt32) -> Color { Color(uiColor: UIColor(hex: hex)) }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: [ink(0x040E22), ink(0x032865), ink(0x050925)],
                               startPoint: .bottomLeading, endPoint: .topTrailing).frame(width: w, height: h)
                Circle()
                    .fill(RadialGradient(colors: [ink(0x092635), ink(0x005F66), ink(0x08A89D), ink(0x87F7DA)],
                                         center: UnitPoint(x: 0.4, y: 0.48),
                                         startRadius: w * 0.12, endRadius: w * 0.62))
                    .overlay(Circle().stroke(.white.opacity(0.36), lineWidth: 1))
                    .frame(width: w * 1.06, height: w * 1.06)
                    .offset(x: -w * 0.33, y: h * 0.84 - w * 1.06)
                Circle()
                    .fill(LinearGradient(colors: [ink(0xADC8FF), ink(0x5278ED), ink(0x0A2883), ink(0x01051B)],
                                         startPoint: .topLeading, endPoint: .trailing))
                    .overlay(Circle().stroke(.white.opacity(0.25), lineWidth: 1))
                    .frame(width: w * 0.80, height: w * 0.80)
                    .offset(x: w * 0.45, y: h * 0.30)
                let wave = Path { path in
                    path.move(to: CGPoint(x: 0, y: h * 0.15))
                    path.addCurve(to: CGPoint(x: w, y: h * 0.81),
                                  control1: CGPoint(x: w * 0.22, y: h),
                                  control2: CGPoint(x: w * 0.73, y: h * 1.11))
                    path.addLine(to: CGPoint(x: w, y: h + 5))
                    path.addLine(to: CGPoint(x: -5, y: h + 5))
                    path.closeSubpath()
                }
                wave.fill(LinearGradient(colors: [ink(0x001634), ink(0x030922), ink(0x083E9A)],
                                         startPoint: .topLeading, endPoint: .bottom))
                wave.stroke(ink(0x218CFF).opacity(0.55), lineWidth: 2)
            }
            .frame(width: w, height: h, alignment: .topLeading).clipped()
            .overlay(Color.black.opacity(scheme == .dark ? 0.23 : 0.10))
        }
        .ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Arka planın renklerini, çok açık kapak görsellerinde bile metni okunur tutarak gösterir.
struct PlayerBackdrop: View {
    let artwork: UIImage?
    let colors: [Color]
    @Environment(\.accessibilityReduceTransparency) private var opaque
    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black
                if !opaque {
                    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                    if let artwork {
                        Image(uiImage: artwork).resizable().scaledToFill()
                            .frame(width: geo.size.width, height: geo.size.height)
                            .clipped().blur(radius: 24)
                    }
                    LinearGradient(colors: [.black.opacity(0.54), .black.opacity(0.79)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height).clipped()
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Tek seçimli, tam genişlikte dokunma alanları.
struct DriveTabs: View {
    let items: [String]
    @Binding var selection: Int
    var body: some View {
        HStack(spacing: 0) {
            ForEach(items.indices, id: \.self) { i in
                Button { selection = i } label: {
                    Text(items[i])
                        .font(.system(size: 14, weight: selection == i ? .bold : .medium))
                        .foregroundStyle(selection == i ? Color.white : PP.text)
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background {
                            if selection == i {
                                Capsule().fill(Color(uiColor: UIColor(hex: 0x0065D9)).gradient)
                                    .overlay(Capsule().strokeBorder(.white.opacity(0.34)))
                                    .shadow(color: PP.accent.opacity(0.28), radius: 5, y: 2)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(selection == i ? .isSelected : [])
            }
        }
        .padding(2).background(PP.cardHi, in: Capsule())
    }
}

// MARK: - Ortak görünümler

// MARK: - Ortak görünümler

struct CardBackground: ViewModifier {
    var radius: CGFloat = 16
    var fill: Color = PP.card
    func body(content: Content) -> some View {
        content
            .background(fill, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(PP.line.opacity(0.62), lineWidth: 0.7).allowsHitTesting(false))
    }
}

extension View {
    func ppCard(radius: CGFloat = 16, fill: Color = PP.card) -> some View {
        modifier(CardBackground(radius: radius, fill: fill))
    }

    func floatingShadow() -> some View {
        shadow(color: .black.opacity(0.22), radius: 12, x: 0, y: 4)
    }
}

/// Harita üzerindeki yuvarlak kontrol düğmesi
struct RoundIconButton: View {
    let icon: String
    var tint: Color = PP.text
    var size: CGFloat = 50
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: size, height: size)
                .liquidGlass(Circle(), interactive: true)
        }
        .buttonStyle(PressableStyle())
    }
}

/// Basınca hafif küçülen düğme stili
struct PressableStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduced
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduced ? 0.965 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Arama kutusu
struct SearchField: View {
    @Binding var text: String
    var placeholder: String
    var onSubmit: () -> Void = {}

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(PP.sky)
            TextField(placeholder, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .onSubmit(onSubmit)
                .foregroundStyle(PP.text)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(PP.sub).frame(width: 44, height: 44).accessibilityLabel("Temizle")
                }
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 46)
        .background(PP.cardHi, in: Capsule())
    }
}

/// Kişi fotoğrafı ya da baş harfler
struct Avatar: View {
    let name: String
    var imageData: Data? = nil
    var size: CGFloat = 44

    private static let palette: [Color] = [
        Color(uiColor: UIColor(hex: 0x5E81F4)), Color(uiColor: UIColor(hex: 0x2FB57A)),
        Color(uiColor: UIColor(hex: 0xF0774A)), Color(uiColor: UIColor(hex: 0xA25CF0)),
        Color(uiColor: UIColor(hex: 0xE5486B)), Color(uiColor: UIColor(hex: 0x2EA8C9)),
        Color(uiColor: UIColor(hex: 0xD9A021))
    ]

    private var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        let s = parts.compactMap { $0.first.map(String.init) }.joined()
        return s.isEmpty ? "#" : s.uppercased(with: TR.locale)
    }

    private var color: Color {
        let sum = name.unicodeScalars.reduce(0) { $0 + Int($1.value) }
        return Self.palette[sum % Self.palette.count]
    }

    var body: some View {
        Group {
            if let imageData, let image = UIImage(data: imageData) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack {
                    LinearGradient(colors: [color, color.opacity(0.74)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Text(initials)
                        .font(.system(size: size * 0.36, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

/// Bölüm başlığı
struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(PP.text)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Boş durum mesajı
struct EmptyHint: View {
    let icon: String
    let text: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 26, weight: .medium)).foregroundStyle(PP.sky)
                .frame(width: 54, height: 54).background(PP.sky.opacity(0.13), in: Circle())
            Text(text).font(.subheadline).foregroundStyle(PP.sub).multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(action: action) { Text(actionTitle).padding(.horizontal, 14).frame(minHeight: 44).background(PP.cardHi, in: Capsule()) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(PP.accent)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

func openAppSettings() {
    if let url = URL(string: UIApplication.openSettingsURLString) {
        UIApplication.shared.open(url)
    }
}
