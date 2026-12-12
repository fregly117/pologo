import SwiftUI

/// Ana ekran (iOS 26 CarPlay düzeni): solda cam kenar çubuğu, sağda Dashboard / uygulama ızgarası /
/// tam ekran harita. Uygulamalar CarPlay şablonu gibi kendi sayfasında açılır.
struct RootView: View {
    @EnvironmentObject var model: AppModel
    @State private var launched = false
    @AppStorage("ui.launchGrid") private var launchGrid = true
    @EnvironmentObject var calls: CallMonitor
    @EnvironmentObject var voice: VoiceAssistant
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("theme") private var theme = "auto"
    @AppStorage("keepAwake") private var keepAwake = true

    private var pageSwipe: some Gesture {
        DragGesture(minimumDistance: 26).onEnded { drag in
            let dx = drag.translation.width
            guard abs(dx) > 56, abs(dx) > abs(drag.translation.height) * 1.6,
                  model.panel == .none, !model.showSearch, !voice.isPresented else { return }
            if (model.screen == .apps && dx > 0) || (model.screen == .dashboard && dx < 0) {
                model.homeButton()
            }
        }
    }

    var body: some View {
        GeometryReader { geo in
            let sidebarW = min(max(geo.size.width * 0.105, 66), 86)
            HStack(spacing: 12) {
                Sidebar()
                    .frame(width: sidebarW)
                ZStack {
                    Group {
                        switch model.screen {
                        case .dashboard:
                            DashboardView().simultaneousGesture(pageSwipe)
                                .transition(reduced ? .opacity : .move(edge: .leading))
                        case .apps:
                            AppGridView().simultaneousGesture(pageSwipe)
                                .transition(reduced ? .opacity : .move(edge: .trailing))
                        case .map: MapScreen()
                        }
                    }
                    .opacity(model.panel == .none ? 1 : 0)
                    .allowsHitTesting(model.panel == .none)
                    .accessibilityHidden(model.panel != .none)
                    .clipped()
                    if model.panel != .none {
                        PanelScreen()
                            .transition(reduced ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                            .zIndex(2)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(geo.size.height < 350 ? 5 : 8)
        }
        .ignoresSafeArea(.keyboard)
        .background(Wallpaper())
        .overlay {
            if model.showSearch {
                SearchOverlay()
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: model.showSearch)
        .overlay {
            if voice.isPresented {
                VoiceOverlay()
                    .transition(.opacity)
                    .zIndex(10)
            }
        }
        .overlay {
            GeometryReader { g in
                if g.size.height > g.size.width {
                    RotateHint()
                }
            }
            .ignoresSafeArea()
        }
        .overlay(alignment: .top) {
            if calls.isVisible {
                CallBanner()
                    .padding(.top, 10)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: calls.phase)
        .overlay(alignment: .top) {
            if let toast = model.toast {
                ToastView(text: toast)
                    .padding(.top, calls.isVisible ? 84 : 10)
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .background(SystemVolumeHost().frame(width: 2, height: 2).allowsHitTesting(false))
        .background(YTParkingHost().frame(width: 2, height: 2).allowsHitTesting(false))
        .animation(.spring(response: 0.36, dampingFraction: 0.88), value: model.panel)
        .animation(.easeInOut(duration: 0.22), value: model.screen)
        .animation(.easeInOut(duration: 0.2), value: voice.isPresented)
        .animation(.easeInOut(duration: 0.25), value: model.toast)
        .transaction { transaction in
            if reduced { transaction.disablesAnimations = true; transaction.animation = nil }
        }
        .sheet(item: $model.composer) { req in
            MessageComposeView(recipients: req.recipients, body: req.body) {
                model.composer = nil
            }
            .ignoresSafeArea()
        }
        .preferredColorScheme(theme == "dark" ? .dark : (theme == "light" ? .light : nil))
        .statusBarHidden(true)
        .persistentSystemOverlays(.hidden)
        .onAppear {
            if !launched {
                launched = true
                if launchGrid && model.screen == .dashboard && model.panel == .none && !model.nav.isNavigating {
                    model.screen = .apps
                }
            }
            model.bootstrap()
            UIApplication.shared.isIdleTimerDisabled = keepAwake
        }
        .onChange(of: keepAwake) { _, value in
            UIApplication.shared.isIdleTimerDisabled = value
        }
        .onChange(of: scenePhase) { _, phase in
            model.media.foreground = phase == .active
            if phase == .active {
                UIApplication.shared.isIdleTimerDisabled = keepAwake
                model.music.refresh()
                model.spotify.refreshPlayer()
                model.audio.refreshRoute()
            }
        }
    }
}

/// Dikey tutulduğunda gösterilir
struct RotateHint: View {
    var body: some View {
        ZStack {
            PP.bg
            VStack(spacing: 16) {
                Image(systemName: "rotate.right")
                    .font(.system(size: 44, weight: .semibold))
                    .foregroundStyle(PP.accent)
                Text("Telefonu yatay çevir")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(PP.text)
                Text("PoloGo araç tutucuda yatay kullanılır.")
                    .font(.system(size: 14))
                    .foregroundStyle(PP.sub)
            }
            .padding(30)
        }
        .ignoresSafeArea()
    }
}

struct ToastView: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(PP.text)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .liquidGlass(Capsule())
    }
}
