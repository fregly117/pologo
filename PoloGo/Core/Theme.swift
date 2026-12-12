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
    static let sheet   = Color(light: 0xF4F6FA, dark: 0x071526, lightAlpha: 0.84, darkAlpha: 0.89)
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

/// CarPlay (iOS 26) tarzı duvar kağıdı: koyu lacivert zemin, yeşil-turkuaz ve mavi kıvrımlar
struct Wallpaper: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            let height = geo.size.height
            ZStack {
                LinearGradient(colors: [Color(light: 0xA1E3D9, dark: 0x075956),
                                        Color(light: 0xD5E7FA, dark: 0x05172F),
                                        Color(light: 0x91B9EA, dark: 0x133883)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color(light: 0x74D9D0, dark: 0x00847E), .clear],
                               center: UnitPoint(x: 0.26, y: 0), startRadius: 0, endRadius: width * 0.52)
                ForEach(0..<3, id: \.self) { i in
                    let inset = CGFloat(i) * height * 0.16
                    let curve = Path { p in
                        p.move(to: CGPoint(x: width * 0.12 + inset, y: height))
                        p.addCurve(to: CGPoint(x: width, y: inset),
                                   control1: CGPoint(x: width * 0.5, y: height * 0.98),
                                   control2: CGPoint(x: width * 0.51, y: inset - height * 0.12))
                        p.addLine(to: CGPoint(x: width, y: height))
                        p.closeSubpath()
                    }
                    curve.fill(LinearGradient(colors: [PP.sky.opacity(0.19), .clear, PP.lagoon.opacity(0.14)],
                                              startPoint: .top, endPoint: .bottomTrailing))
                    curve.stroke(.white.opacity(scheme == .dark ? 0.12 : 0.32), lineWidth: 0.8)
                }
            }.clipped()
        }
        .ignoresSafeArea()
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
                        .foregroundStyle(selection == i ? PP.text : PP.sub)
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(selection == i ? PP.cardHi : Color.clear, in: Capsule())
                        .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(selection == i ? .isSelected : [])
            }
        }
        .padding(2).background(PP.card, in: Capsule())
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
        Text(text.uppercased(with: TR.locale))
            .font(.system(size: 12, weight: .bold))
            .tracking(0.6)
            .foregroundStyle(PP.sub)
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
            Image(systemName: icon).font(.system(size: 28)).foregroundStyle(PP.sub)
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
