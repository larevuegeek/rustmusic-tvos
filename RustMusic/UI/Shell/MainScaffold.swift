import SwiftUI

/// La coquille de l'app, une fois le profil choisi.
///
/// Provisoire (étape 2 du portage) : elle montre le profil ouvert et permet de se déconnecter, en
/// attendant les onglets, les écrans et le lecteur.
struct MainScaffold: View {
    @Environment(AppContainer.self) private var app
    @Environment(SessionStore.self) private var store
    @Environment(\.profil) private var profil
    @Environment(\.palette) private var rm

    var body: some View {
        VStack(spacing: 30) {
            RustMusicWordmark(fontSize: 40)
            Text(profil?.name ?? "…")
                .rmStyle(.headlineMedium)
                .foregroundStyle(rm.label)
            Text(store.session.serverName ?? store.session.serverUrl ?? "")
                .rmStyle(.bodyLarge)
                .foregroundStyle(rm.secondary)
            Spacer().frame(height: 30)
            GhostButton(String(localized: "Se déconnecter"), icon: "rectangle.portrait.and.arrow.right") { app.signOut() }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(rm.background)
    }
}
