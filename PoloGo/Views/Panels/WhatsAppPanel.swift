import SwiftUI

/// WhatsApp: kişi seç → hazır yanıt ya da sesle yaz → WhatsApp'ta sohbet mesaj yazılı açılır.
/// (WhatsApp, başka uygulamaların mesajları okumasına ya da kendi kendine göndermesine izin vermez;
/// göndermek için WhatsApp'ta ➤ düğmesine bir kez dokunulur.)
struct WhatsAppPanel: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var contacts: ContactsService
    @EnvironmentObject var nav: NavigationEngine
    @State private var selected: ContactEntry?
    @State private var query = ""
    @State private var dictated = ""

    private let waGreen = Color(uiColor: UIColor(hex: 0x087D45))

    private var templates: [String] {
        var list: [String] = []
        if nav.isNavigating {
            list.append("Yoldayım, tahmini varış \(TR.time(nav.arrivalDate)) (\(TR.duration(nav.remainingTime))).")
        }
        list += [
            "Yoldayım, birazdan oradayım.",
            "Araç kullanıyorum, sonra yazarım.",
            "Trafikteyim, biraz gecikeceğim.",
            "Geldim, aşağıdayım.",
            "Tamam 👍"
        ]
        return list
    }

    var body: some View {
        GeometryReader { geo in
            HStack(spacing: 6) {
                recipientList
                    .frame(width: min(232, max(158, geo.size.width * 0.31)))
                    .frame(maxHeight: .infinity)
                    .background(waGreen.opacity(0.07))
                    .ppCard(radius: 22)
                composeArea(narrow: geo.size.width < 656 || selected != nil, tiny: geo.size.width < 566)
                    .frame(maxWidth: .infinity)
            }
            .padding(7)
        }
        .onAppear { if contacts.status == .notDetermined { contacts.requestAccess() } }
    }

    private var recipientList: some View {
        VStack(spacing: 8) {
            SearchField(text: $query, placeholder: "Kişi ara")
            if !contacts.hasAccess {
                EmptyHint(icon: "person.crop.circle.badge.exclamationmark", text: "Kişi izni gerekli.",
                          actionTitle: "Ayarları aç") { openAppSettings() }
            } else {
                ScrollView {
                    LazyVStack(spacing: 2) {
                        let favs = contacts.favorites
                        if query.isEmpty && !favs.isEmpty {
                            SectionTitle(text: "Favoriler").padding(.vertical, 4)
                            ForEach(favs) { c in row(c) }
                            SectionTitle(text: "Tüm kişiler").padding(.vertical, 4)
                        }
                        ForEach(contacts.filtered(query).prefix(150)) { c in row(c) }
                    }
                }
                .scrollDismissesKeyboard(.immediately)
            }
        }
        .padding(10)
    }

    private func row(_ c: ContactEntry) -> some View {
        Button {
            selected = c
        } label: {
            HStack(spacing: 8) {
                Avatar(name: c.name, imageData: c.thumbnail, size: 32)
                Text(c.name)
                    .font(.system(size: 14, weight: selected?.id == c.id ? .bold : .regular))
                    .foregroundStyle(PP.text)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .frame(minHeight: 48)
            .background(selected?.id == c.id ? waGreen.opacity(0.18) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func composeArea(narrow: Bool, tiny: Bool) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: tiny ? 5 : 10) {
                if let c = selected {
                    if !tiny { Avatar(name: c.name, imageData: c.thumbnail, size: 36) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(c.name).font(.system(size: 15, weight: .bold)).foregroundStyle(PP.text).lineLimit(1)
                        Text(c.primaryPhone?.number ?? "").lineLimit(1).minimumScaleFactor(0.8).font(.system(size: 12)).foregroundStyle(PP.sub)
                    }
                    Button {
                        model.whatsapp(to: c.primaryPhone?.number, body: "")
                    } label: {
                        Image(systemName: "bubble.left.and.bubble.right.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(waGreen)
                            .frame(width: 44, height: 44)
                            .background(waGreen.opacity(0.15), in: Circle())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Sohbeti aç")
                } else {
                    if !tiny { Image(systemName: "person.crop.circle").font(.system(size: 30)).foregroundStyle(PP.sub) }
                    Text("Kişi seç")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(PP.sub)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Button {
                    model.dictate { text in dictated = text }
                } label: {
                    Group {
                        if narrow { Image(systemName: "mic.fill") }
                        else { Label("Sesle yaz", systemImage: "mic.fill") }
                    }.accessibilityLabel("Sesle yaz")
                        .frame(minWidth: 24)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(waGreen)
                        .clipShape(Capsule())
                }
                .buttonStyle(PressableStyle())
                Button {
                    model.whatsapp(to: nil, body: "")
                } label: {
                    Group {
                        if narrow { Image(systemName: "arrow.up.forward.app.fill").frame(minWidth: 20) }
                        else { Text("WhatsApp") }
                    }.accessibilityLabel("WhatsApp’ı aç")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(PP.text)
                        .padding(.horizontal, 12)
                        .frame(height: 44)
                        .background(PP.cardHi)
                        .clipShape(Capsule())
                }
                .buttonStyle(PressableStyle())
            }

            ScrollView {
                VStack(spacing: 6) {
                    if !dictated.isEmpty { template(dictated, highlighted: true) }
                    ForEach(templates, id: \.self) { t in template(t, highlighted: false) }
                }
            }
        }
        .padding(12)
    }

    private func template(_ text: String, highlighted: Bool) -> some View {
        Button {
            guard let c = selected else {
                model.showToast("Önce bir kişi seç")
                return
            }
            model.whatsapp(to: c.primaryPhone?.number, body: text)
        } label: {
            HStack(spacing: 10) {
                Text(text)
                    .font(.system(size: 15, weight: highlighted ? .bold : .medium))
                    .foregroundStyle(PP.text)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "paperplane.circle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(selected == nil ? PP.sub : waGreen)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 50)
            .background(highlighted ? waGreen.opacity(0.28) : waGreen.opacity(0.13))
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 22,
                                              bottomTrailingRadius: 6, topTrailingRadius: 22))
            .padding(.leading, 10)
        }
        .buttonStyle(PressableStyle())
    }
}
