import SwiftUI

@main
struct RustMusicApp: App {
    private let container = AppContainer.shared

    var body: some Scene {
        WindowGroup {
            SocleScreen()
                .environment(container)
                .environment(container.store)
                .environment(container.reach)
                .environment(container.repository)
                .environment(container.player)
                .preferredColorScheme(.dark)
        }
    }
}

/// Écran provisoire de l'étape « socle » : il prouve que les couches données et lecture tournent
/// sur Apple TV (session lue, démo jouable), en attendant la connexion et la navigation.
private struct SocleScreen: View {
    @Environment(SessionStore.self) private var store
    @Environment(Player.self) private var player

    var body: some View {
        VStack(spacing: 40) {
            Text("RustMusic")
                .font(.system(size: 96, weight: .bold))
            Text(store.session.isSignedIn ? "Session ouverte" : "Aucune session")
                .font(.title2)
                .foregroundStyle(.secondary)
            if let track = player.current {
                Text(track.title)
                    .font(.title3)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color("LaunchBackground"))
    }
}
