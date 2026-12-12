import SwiftUI
import WebKit
import Combine

/// Arama, müzik çalan sayfayı değiştirmeden aynı oturumun ayrı bir görünümünde yapılır.
@MainActor
final class PoloMusicFinder: ObservableObject {
    struct Track: Identifiable, Decodable {
        let id: String
        let title: String
        let detail: String
        let cover: String
    }

    @Published var query = ""
    @Published private(set) var rows: [Track] = []
    @Published private(set) var history: [String] = []
    @Published private(set) var busy = false
    @Published private(set) var message = ""
    @Published private(set) var pending: String?
    @Published private(set) var term = ""
    private var task: Task<Void, Never>?
    private var browser: WKWebView?
    weak var searchHost: UIView?

    // Yalnız müzik sayfasındaki oynatılabilir bağlantıları al. URL veya kodu sayfadan çalıştırma.
    static let extract = #"""
    (() => {
      if (location.origin !== 'https://music.youtube.com' || location.pathname !== '/search') return '[]';
      const items = [], seen = new Set();
      const text = node => (node?.textContent || '').replace(/\s+/g,' ').trim();
      const selectors = 'ytmusic-responsive-list-item-renderer,ytmusic-card-shelf-renderer,ytmusic-two-row-item-renderer,ytm-compact-video-renderer,ytm-video-with-context-renderer';
      const anchors = document.querySelectorAll('a[href*="watch?"]');
      for (const a of anchors) {
        const url = new URL(a.href, location.href);
        const id = url.searchParams.get('v');
        if (url.origin !== location.origin || url.pathname !== '/watch' || !id || !/^[A-Za-z0-9_-]{11}$/.test(id) || seen.has(id)) continue;
        const row = a.closest(selectors) || a.parentElement;
        if (!row || row.closest('ytmusic-player-bar,ytmusic-player-queue,ytmusic-player-page,ytmusic-menu-popup-renderer')) continue;
        const title = text(row.querySelector('.title a, .title, h3, .headline')) || text(a) || a.getAttribute('title');
        if (!title) continue;
        const desc = Array.from(row.querySelectorAll('.secondary-flex-columns, .subtitle, .byline, .secondary-text, .flex-column, .metadata-snippet-container'))
          .map(text).filter(x => x && x !== title);
        const detail = desc[0] || text(row.querySelector('a[href*="/channel/"], a[href*="/browse/"]'));
        const img = row.querySelector('img');
        const src = img?.currentSrc || img?.src || '';
        const cover = /^https:\/\/([a-z0-9-]+\.)*(ytimg\.com|ggpht\.com|googleusercontent\.com)\//i.test(src) ? src : '';
        seen.add(id);
        items.push({id,title:title.slice(0,200),detail:detail.slice(0,200),cover});
        if (items.length >= 32) break;
      }
      // Bazı mobil satırlarda başlık bağlantı değildir, video kimliği kapakta bulunur.
      for (const row of document.querySelectorAll('ytmusic-responsive-list-item-renderer, ytm-compact-video-renderer, ytm-video-with-context-renderer')) {
        if (items.length >= 32) break;
        if (row.closest('ytmusic-player-bar,ytmusic-player-queue,ytmusic-player-page') || row.querySelector('a[href*="watch?"]')) continue;
        const img = row.querySelector('img');
        const cover = img?.currentSrc || img?.src || '';
        const match = cover.match(/^https:\/\/[a-z0-9-]+\.ytimg\.com\/(?:vi|vi_webp)\/([A-Za-z0-9_-]{11})\//i);
        if (!match || seen.has(match[1])) continue;
        const title = text(row.querySelector('.title, h3, .headline, .flex-column'));
        if (!title) continue;
        const detail = text(row.querySelector('.secondary-flex-columns, .subtitle, .byline, .secondary-text'));
        seen.add(match[1]);
        items.push({id:match[1], title:title.slice(0,200), detail:detail.slice(0,200), cover});
      }
      return JSON.stringify(items);
    })()
    """#

    private func searchURL(_ value: String) -> URL? {
        var parts = URLComponents(string: "https://music.youtube.com/search")
        parts?.queryItems = [URLQueryItem(name: "q", value: value)]
        let encoded = parts?.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        parts?.percentEncodedQuery = encoded
        return parts?.url
    }

    func cancel() {
        task?.cancel()
        task = nil
        browser?.stopLoading()
        browser?.removeFromSuperview()
        browser = nil
        busy = false
        pending = nil
    }

    func clear() {
        cancel()
        rows = []
        term = ""
        query = ""
        message = ""
    }

    func search() {
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, let url = searchURL(value) else { return }
        cancel()
        term = value
        query = value
        rows = []
        message = ""
        busy = true
        history = [value] + Array(history.filter { $0 != value }.prefix(5))

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.mediaTypesRequiringUserActionForPlayback = .all
        let page = WKWebView(frame: CGRect(x: 0, y: 0, width: 920, height: 900), configuration: config)
        browser = page
        searchHost?.addSubview(page)
        page.load(URLRequest(url: url, timeoutInterval: 15))
        task = Task { [weak self] in
            for tick in 0..<30 {
                do { try await Task.sleep(nanoseconds: 500_000_000) } catch { return }
                guard !Task.isCancelled, self?.browser === page else { return }
                guard let result = try? await page.evaluateJavaScript(Self.extract),
                      let json = result as? String,
                      let list = try? JSONDecoder().decode([Track].self, from: Data(json.utf8)),
                      !list.isEmpty else { continue }
                guard !Task.isCancelled, self?.browser === page else { return }
                self?.rows = list
                self?.busy = false
                if list.count >= 6 || tick >= 8 { break }
            }
            guard !Task.isCancelled, let self, self.browser === page else { return }
            self.busy = false
            page.removeFromSuperview()
            self.browser = nil
            if self.rows.isEmpty {
                self.message = "Şarkılar alınamadı. Yeniden ara veya web görünümünde kontrol et."
            }
        }
    }

    func openWebSearch() {
        guard let url = searchURL(term), !term.isEmpty else { return }
        let player = YTMusicPlayer.shared
        player.start()
        player.webView?.load(URLRequest(url: url))
    }

    func choose(_ track: Track, played: @escaping () -> Void) {
        guard pending == nil, track.id.count == 11,
              track.id.range(of: "^[A-Za-z0-9_-]{11}$", options: .regularExpression) != nil,
              let url = URL(string: "https://music.youtube.com/watch?v=\(track.id)") else { return }
        cancel()
        message = ""
        pending = track.id
        let player = YTMusicPlayer.shared
        player.start()
        guard let page = player.webView else {
            pending = nil
            message = "Oynatıcı açılamadı."
            return
        }
        page.load(URLRequest(url: url))
        task = Task { [weak self] in
            var playAttempts = 0
            for tick in 0..<26 {
                do { try await Task.sleep(nanoseconds: 500_000_000) } catch { return }
                guard !Task.isCancelled, self?.pending == track.id else { return }
                guard !page.isLoading, let current = page.url,
                      current.host == "music.youtube.com", current.path == "/watch",
                      URLComponents(url: current, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "v" })?.value == track.id else { continue }
                let state = try? await page.evaluateJavaScript("(() => { const m = window.__pg?.media(); return !m ? 'waiting' : m.paused ? 'paused' : m.readyState >= 2 ? 'playing' : 'waiting'; })()")
                guard !Task.isCancelled, self?.pending == track.id else { return }
                if (state as? String) == "playing" {
                    self?.pending = nil
                    played()
                    return
                }
                if (state as? String) == "paused", tick >= 3, playAttempts < 2, tick % 3 == 0 {
                    playAttempts += 1
                    player.play()
                }
            }
            guard !Task.isCancelled, self?.pending == track.id else { return }
            self?.pending = nil
            self?.message = "Oynatma doğrulanamadı. Web sekmesinden parçayı kontrol et."
        }
    }
}

/// Arama sayfasının yerleşim ve zamanlayıcıları etkin kalır. Giriş ve oynatma ana sayfada yapılır.
private struct SearchPageHost: UIViewRepresentable {
    let finder: PoloMusicFinder

    func makeUIView(context: Context) -> UIView {
        let host = UIView()
        host.clipsToBounds = true
        host.isUserInteractionEnabled = false
        finder.searchHost = host
        return host
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}

struct PoloYTLibrary: View {
    @ObservedObject var finder: PoloMusicFinder
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    @State private var web = false

    var body: some View {
        VStack(spacing: 8) {
            if !focused || web {
                toolbar
            }
            if web {
                YTMusicWebContainer()
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                searchBar.disabled(finder.pending != nil)
                results
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6)
        .background(PP.panel.ignoresSafeArea())
        .background {
            SearchPageHost(finder: finder).frame(width: 2, height: 2)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
        .onDisappear { finder.cancel() }
        .statusBarHidden(true)
    }

    private var toolbar: some View {
        HStack(spacing: 8) {
            Button { dismiss() } label: {
                Label("Şimdi Çalıyor", systemImage: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                    .padding(.horizontal, 14).frame(height: 44)
                    .liquidGlass(Capsule(), interactive: true)
            }
            Spacer(minLength: 0)
            if web {
                Button { YTMusicPlayer.shared.goBack() } label: {
                    Image(systemName: "chevron.backward").frame(width: 44, height: 44)
                }.accessibilityLabel("Önceki sayfa")
                Button { YTMusicPlayer.shared.goHome() } label: {
                    Image(systemName: "house.fill").frame(width: 44, height: 44)
                }.accessibilityLabel("YouTube Music ana sayfası")
            } else if !focused {
                Text("YouTube Music").font(.headline).lineLimit(1).minimumScaleFactor(0.72)
            }
            Spacer(minLength: 0)
            Button {
                focused = false
                finder.cancel()
                web.toggle()
            } label: {
                Label(web ? "Şarkı ara" : "Web", systemImage: web ? "magnifyingglass" : "globe")
                    .padding(.horizontal, 15).frame(height: 44).background(PP.cardHi, in: Capsule())
            }
        }
        .foregroundStyle(PP.text).buttonStyle(PressableStyle())
    }

    private var results: some View {
        ScrollView {
            VStack(spacing: 8) {
                if finder.query.trimmingCharacters(in: .whitespacesAndNewlines) != finder.term {
                    suggestions
                } else {
                    if finder.busy {
                        ProgressView("Şarkılar aranıyor…").padding(.vertical, 16)
                    } else if !finder.message.isEmpty {
                        Text(finder.message).font(.subheadline).multilineTextAlignment(.center)
                        HStack {
                            Button("Tekrar ara") { submit() }
                                .frame(minHeight: 44)
                            if finder.rows.isEmpty {
                                Button("Web’de ara") {
                                    finder.openWebSearch()
                                    web = true
                                }.frame(minHeight: 44)
                            }
                        }.buttonStyle(.bordered)
                    }
                    if finder.rows.isEmpty && !finder.busy && finder.message.isEmpty {
                        suggestions
                    }
                    LazyVStack(spacing: 6) {
                        ForEach(finder.rows) { item in
                            result(item)
                        }
                    }
                }
            }.frame(maxWidth: .infinity)
        }.scrollDismissesKeyboard(.immediately).id(finder.term)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass").foregroundStyle(PP.sub)
                TextField("Şarkı veya sanatçı ara", text: $finder.query)
                    .focused($focused).font(.system(size: 18, weight: .medium))
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                    .submitLabel(.search).onSubmit(submit)
                if !finder.query.isEmpty || !finder.term.isEmpty {
                    Button { finder.clear(); focused = true } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(PP.sub)
                            .frame(width: 44, height: 44)
                    }.accessibilityLabel("Aramayı temizle")
                }
            }
            .padding(.leading, 16).frame(height: 50).background(PP.cardHi, in: Capsule())
            if focused {
                Button { focused = false } label: {
                    Image(systemName: "keyboard.chevron.compact.down").frame(width: 44, height: 44)
                }.accessibilityLabel("Klavyeyi kapat")
            }
            Button(action: submit) {
                Text("Ara").font(.headline).foregroundStyle(.white)
                    .frame(width: 90, height: 50)
                    .background(Color(uiColor: UIColor(hex: 0xD60C32)).gradient, in: Capsule())
            }
            .disabled(finder.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }.buttonStyle(PressableStyle())
    }

    private func submit() {
        focused = false
        finder.search()
    }

    private var suggestions: some View {
        VStack(spacing: 8) {
            if !finder.history.isEmpty {
                SectionTitle(text: "Son aramalar")
                ForEach(finder.history, id: \.self) { value in
                    Button {
                        finder.query = value
                        submit()
                    } label: {
                        HStack {
                            Image(systemName: "clock.arrow.circlepath")
                            Text(value).lineLimit(1)
                            Spacer()
                            Image(systemName: "arrow.up.left")
                        }.padding(.horizontal, 16).frame(height: 50).ppCard()
                    }.buttonStyle(PressableStyle())
                }
            } else {
                Image(systemName: "music.note.list").font(.system(size: 30)).foregroundStyle(PP.pink)
                Text("Bir şarkı bulmak için adını veya sanatçıyı yaz.")
                    .font(.headline).multilineTextAlignment(.center)
                Text("Giriş ve çalma listeleri için Web’i aç.")
                    .font(.subheadline).foregroundStyle(PP.sub)
            }
        }.padding(.vertical, 10).foregroundStyle(PP.text)
    }

    private func result(_ track: PoloMusicFinder.Track) -> some View {
        Button {
            focused = false
            finder.choose(track) { dismiss() }
        } label: {
            HStack(spacing: 14) {
                AsyncImage(url: URL(string: track.cover)) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        Image(systemName: "music.note").font(.title2).foregroundStyle(PP.pink)
                    }
                }
                .frame(width: 54, height: 54).background(PP.cardHi)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text(track.title).font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(PP.text).lineLimit(1)
                    if !track.detail.isEmpty {
                        Text(track.detail).font(.system(size: 15)).foregroundStyle(PP.sub).lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                if finder.pending == track.id {
                    ProgressView().frame(width: 44, height: 44)
                } else {
                    Image(systemName: "play.fill").font(.system(size: 18, weight: .bold))
                        .foregroundStyle(PP.pink).frame(width: 44, height: 44)
                        .background(PP.pink.opacity(0.14), in: Circle())
                }
            }
            .padding(.vertical, 8).padding(.horizontal, 12)
            .ppCard(radius: 18).contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .disabled(finder.pending != nil)
        .accessibilityHint("Şarkıyı çal")
    }
}
