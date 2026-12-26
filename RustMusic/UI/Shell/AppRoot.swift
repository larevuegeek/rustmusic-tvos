import SwiftUI

extension EnvironmentValues {
    /// Le profil actif (nil tant qu'il n'est pas chargé).
    @Entry var profil: Profil? = nil
}

/// La racine : l'accueil tant qu'aucun profil n'est choisi, l'app ensuite ; le splash par-dessus
/// au lancement.
struct AppRoot: View {
    @Environment(AppContainer.self) private var app
    @Environment(SessionStore.self) private var store
    @Environment(Reachability.self) private var reach
    @State private var profil: Profil?
    @State private var splashDone = false

    private var session: Session { store.session }
    private var ready: Bool { session.isSignedIn && session.profilId != nil }

    var body: some View {
        ZStack {
            if ready {
                // Un autre profil : coquille neuve (onglets, piles et chargements repartent de zéro)
                MainScaffold()
                    .environment(\.profil, profil)
                    .id(session.profilId)
            } else {
                OnboardingScreen()
            }
            if !splashDone {
                SplashOverlay { splashDone = true }
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        // Le profil actif donne sa couleur à l'application (toujours en sombre sur la télé)
        .rustMusicTheme(accent: Color(hexString: session.accent) ?? .emerald, mode: .dark)
        // À l'ouverture de la session et à chaque changement de profil : le profil, ses favoris
        .task(id: ProfilKey(ready: ready, profilId: session.profilId)) {
            profil = nil
            guard ready else { return }
            // Un appareil du réseau joue peut-être déjà pour ce profil : l'interface le reprend
            app.player.connect()
            await loadProfil()
            await app.repository.refreshLikes()
        }
        // Modifié dans les réglages : son nouveau nom, son icône ou sa couleur partout
        .onChange(of: app.repository.profilVersion) { Task { await loadProfil() } }
        // Profil manqué au démarrage (serveur injoignable, rien en cache) : le reprendre au retour
        .onChange(of: reach.reconnections) {
            guard ready else { return }
            Task {
                if profil == nil { await loadProfil() }
                await app.repository.refreshLikes()
            }
        }
    }

    private struct ProfilKey: Hashable { var ready: Bool; var profilId: Int64? }

    private func loadProfil() async {
        guard let me = try? await app.repository.me() else { return }
        profil = me.profils.first { $0.id == store.session.profilId }
    }
}

extension AppContainer {
    /// Se déconnecter : d'abord sur l'appareil, tout de suite ; puis le serveur, au mieux et hors
    /// de l'écran (un serveur lent ou injoignable ne doit pas empêcher de se déconnecter).
    func signOut() {
        let refresh = store.session.refreshToken
        let client = client
        endSession()
        if let refresh {
            Task.detached { _ = try? await client.logout(RefreshRequest(refreshToken: refresh)) }
        }
    }
}
