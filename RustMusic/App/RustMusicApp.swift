import SwiftUI

@main
struct RustMusicApp: App {
    private let container = AppContainer.shared

    var body: some Scene {
        WindowGroup {
            AppRoot()
                .environment(container)
                .environment(container.store)
                .environment(container.reach)
                .environment(container.repository)
                .environment(container.player)
                .preferredColorScheme(.dark)
        }
    }
}
