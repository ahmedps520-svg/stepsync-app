import SwiftUI

@main
struct StepSyncApp: App {
    @Environment(\.scenePhase) private var scene

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .persistentSystemOverlays(.hidden)
                .statusBarHidden()
                .onChange(of: scene) { _, now in Director.shared.active(now == .active) }
        }
    }
}
