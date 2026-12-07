import SwiftUI

@main
struct RustMusicApp: App {
    private let container = AppContainer.shared

    init() {
        #if DEBUG
        // Tests d'interface : `-resetSession` repart de l'accueil, déconnecté
        if ProcessInfo.processInfo.arguments.contains("-resetSession") { container.store.signOut() }
        #endif
    }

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
