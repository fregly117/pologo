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

    private let waGreen = Color(uiColor: UIColor(hex: 0x1FAF5A))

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
        HStack(spacing: 0) {
            recipientList
                .frame(width: 200)
            Rectangle().fill(PP.line).frame(width: 0.5)
            composeArea
                .frame(maxWidth: .infinity)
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
            .padding(.vertical, 5)
            .background(selected?.id == c.id ? waGreen.opacity(0.18) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var composeArea: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                if let c = selected {
                    Avatar(name: c.name, imageData: c.thumbnail, size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(c.name).font(.system(size: 15, weight: .bold)).foregroundStyle(PP.text).lineLimit(1)
                        Text(c.primaryPhone?.number ?? "").font(.system(size: 12)).foregroundStyle(PP.sub)
                    }
                    Button {
                        model.whatsapp(to: c.primaryPhone?.number, body: "")
                    } label: {
                        Image(systemName: "bubble.left.and.bubble.right.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(waGreen)
                            .frame(width: 38, height: 38)
                            .background(waGreen.opacity(0.15), in: Circle())
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Sohbeti aç")
                } else {
                    Image(systemName: "person.crop.circle")
                        .font(.system(size: 30))
                        .foregroundStyle(PP.sub)
                    Text("Kişi seç")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(PP.sub)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Button {
                    model.dictate { text in dictated = text }
                } label: {
                    Label("Sesle yaz", systemImage: "mic.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
                        .background(waGreen)
                        .clipShape(Capsule())
                }
                .buttonStyle(PressableStyle())
                Button {
                    model.whatsapp(to: nil, body: "")
                } label: {
                    Text("WhatsApp")
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                        .fixedSize()
                        .foregroundStyle(PP.text)
                        .padding(.horizontal, 12)
                        .frame(height: 36)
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
                    .font(.system(size: 14, weight: highlighted ? .semibold : .regular))
                    .foregroundStyle(PP.text)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "paperplane.circle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(selected == nil ? PP.sub : waGreen)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(highlighted ? waGreen.opacity(0.14) : PP.cardHi)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(PressableStyle())
    }
}
