import SwiftUI
import MessageUI

/// Sesli asistan katmanı
struct VoiceOverlay: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var voice: VoiceAssistant

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let examples = ["“Annemi ara”", "“Kadıköy'e git”", "“Tarkan çal”", "“Ahmet'e mesaj at yoldayım”", "“Eve git”"]

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.60)
                .overlay {
                    RoundedRectangle(cornerRadius: 34, style: .continuous)
                        .strokeBorder(AngularGradient(colors: [.cyan, .blue, .purple, .pink, .orange, .cyan],
                                                      center: .center), lineWidth: 6)
                        .blur(radius: reduceMotion ? 2 : 5)
                        .allowsHitTesting(false)
                }
                .ignoresSafeArea()
                .onTapGesture { model.cancelVoice() }

            VStack(spacing: 10) {
                HStack(spacing: 0) {
                    VoiceIconArt(size: 68).frame(width: 54, height: 54)
                    Waveform(level: reduceMotion ? 0.55 : voice.level, active: voice.phase == .listening && !reduceMotion)
                    .frame(height: 48)
                    .background(RadialGradient(colors: [PP.sky.opacity(0.19), .clear], center: .center,
                                               startRadius: 0, endRadius: 84))
                    .accessibilityHidden(true)
                }
                .accessibilityHidden(true)

                Text(headline)
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(PP.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(3).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)

                if !voice.reply.isEmpty && !voice.transcript.isEmpty {
                    Text(voice.reply)
                        .font(.system(size: 15))
                        .foregroundStyle(PP.sub)
                        .multilineTextAlignment(.center)
                        .lineLimit(3).minimumScaleFactor(0.8)
                }

                if voice.phase == .listening && voice.transcript.isEmpty && !voice.isDictation {
                    HStack(spacing: 8) {
                        ForEach(examples.prefix(3), id: \.self) { ex in
                            Text(ex)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(PP.sub)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(PP.cardHi)
                                .clipShape(Capsule())
                        }
                    }
                }

                if voice.phase == .listening {
                    HStack(spacing: 12) {
                        Button { model.cancelVoice() } label: {
                            Text("İptal")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(PP.text)
                                .frame(width: 130, height: 48)
                                .background(PP.cardHi)
                                .clipShape(Capsule())
                        }
                        Button { voice.finish() } label: {
                            Text("Bitti")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 130, height: 48)
                                .background(Color(uiColor: UIColor(hex: 0x0067DB)))
                                .clipShape(Capsule())
                        }
                    }
                }
            }
            .padding(20)
            .frame(maxWidth: 570)
            .sheetGlass(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(.bottom, 12)
            .padding(.horizontal, 20)
        }
    }

    private var headline: String {
        if !voice.transcript.isEmpty { return voice.transcript }
        if !voice.reply.isEmpty { return voice.reply }
        return voice.isDictation ? "Mesajınızı söyleyin…" : "Dinliyorum…"
    }
}

struct Waveform: View {
    let level: CGFloat
    let active: Bool
    private let weights: [CGFloat] = [0.2, 0.45, 0.64, 0.82, 0.64, 1, 0.82, 0.74, 0.88, 0.63, 0.48, 0.32, 0.2]

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: !active)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: 5) {
                ForEach(0..<weights.count, id: \.self) { i in
                    let wobble = CGFloat((sin(t * 7 + Double(i) * 0.9) + 1) / 2)
                    let base: CGFloat = active ? 0.15 + wobble * 0.15 : 0.12
                    let h = 8 + 38 * min(1, base + level * weights[i])
                    Capsule()
                        .fill(.white)
                        .frame(width: 5, height: h)
                }
            }
            .overlay {
                LinearGradient(colors: [PP.lagoon, PP.sky, .indigo, .pink],
                               startPoint: .leading, endPoint: .trailing)
                    .blendMode(.sourceAtop)
            }
            .compositingGroup()
            .animation(.easeOut(duration: 0.12), value: level)
        }
    }
}

/// iOS mesaj gönderme ekranı
struct MessageComposeView: UIViewControllerRepresentable {
    let recipients: [String]
    let body: String
    var onFinish: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> MFMessageComposeViewController {
        let vc = MFMessageComposeViewController()
        vc.recipients = recipients
        vc.body = body
        vc.messageComposeDelegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: MFMessageComposeViewController, context: Context) {}

    final class Coordinator: NSObject, MFMessageComposeViewControllerDelegate {
        let onFinish: () -> Void
        init(onFinish: @escaping () -> Void) { self.onFinish = onFinish }

        func messageComposeViewController(_ controller: MFMessageComposeViewController,
                                          didFinishWith result: MessageComposeResult) {
            onFinish()
        }
    }
}
