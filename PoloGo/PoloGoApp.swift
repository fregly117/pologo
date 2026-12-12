import SwiftUI

@main
struct PoloGoApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.location)
                .environmentObject(model.nav)
                .environmentObject(model.music)
                .environmentObject(model.spotify)
                .environmentObject(model.media)
                .environmentObject(model.contacts)
                .environmentObject(model.voice)
                .environmentObject(model.weather)
                .environmentObject(model.volume)
                .environmentObject(model.audio)
                .environmentObject(model.tracker)
                .environmentObject(model.speedLimit)
                .environmentObject(model.fuel)
                .environmentObject(model.calls)
        }
    }
}
