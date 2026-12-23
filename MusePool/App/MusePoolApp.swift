import SwiftUI

@main
struct MusePoolApp: App {
    @State private var model = AppModel.makeDefault()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .onChange(of: scenePhase) { _, phase in
                    switch phase {
                    case .active: model.sceneDidBecomeActive()
                    case .background: model.sceneDidEnterBackground()
                    case .inactive: break
                    @unknown default: break
                    }
                }
        }
    }
}
