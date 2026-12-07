import SwiftUI

/// La coquille de l'app connectée : la barre latérale de tvOS (Écouter, Mix, Rechercher, les
/// sections de la Bibliothèque, Réglages), une pile de navigation par onglet, les messages brefs
/// et le bandeau hors ligne.
struct MainScaffold: View {
    @Environment(AppContainer.self) private var app
    @Environment(Player.self) private var player
    @Environment(\.palette) private var rm
    @State private var nav = Navigator()

    /// Les sections de la Bibliothèque, regroupées sous leur titre dans la barre latérale.
    private static let library: [AppTab] = [.albums, .artists, .songs, .playlists, .genres, .folders]

    var body: some View {
        @Bindable var nav = nav
        TabView(selection: tabSelection) {
            // Pendant une écoute, le lecteur en tête de la barre latérale
            if player.current != nil {
                Tab(AppTab.nowPlaying.label, systemImage: AppTab.nowPlaying.icon, value: AppTab.nowPlaying) {
                    // Seulement l'onglet ouvert : sinon un second lecteur suivrait la lecture
                    // en coulisse, sous celui qui s'ouvre en plein écran
                    if nav.tab == .nowPlaying {
                        NavigationStack(path: nav.path(for: .nowPlaying)) {
                            NowPlayingScreen(embedded: true)
                                .navigationDestination(for: Route.self) { destination($0) }
                        }
                    }
                }
            }
            tab(.home)
            tab(.mixes)
            tab(.search)
            TabSection(AppTab.library.label) {
                ForEach(Self.library) { tab($0) }
            }
            tab(.settings)
        }
        .tabViewStyle(.sidebarAdaptable)
        // Une écoute lancée ouvre le lecteur plein écran ; Menu le referme et rend la page d'où
        // elle est partie
        .fullScreenCover(isPresented: $nav.playerOpen) { NowPlayingScreen() }
        .onChange(of: player.starts) {
            if nav.tab != .nowPlaying { nav.playerOpen = true }
        }
        // Plus rien en lecture (déconnexion) : l'onglet du lecteur disparaît
        .onChange(of: player.current == nil) {
            if player.current == nil {
                nav.playerOpen = false
                if nav.tab == .nowPlaying { nav.tab = .home }
            }
        }
        // Lecture/pause de la télécommande, partout dans l'app
        .onPlayPauseCommand { player.togglePlay() }
        .overlay(alignment: .top) { ReachBanner() }
        .overlay(alignment: .bottom) { ToastHost(toast: $nav.toast) }
        .environment(nav)
        .background(rm.background.ignoresSafeArea())
        // Les erreurs de lecture passent par le même bandeau que les autres messages
        .onChange(of: player.toast) {
            if let t = player.toast { nav.toast = t; player.toast = nil }
        }
        // Au démarrage, la dernière écoute attend dans le lecteur, en pause
        .task { await app.restoreLastListen() }
    }

    private func tab(_ tab: AppTab) -> some TabContent<AppTab> {
        Tab(tab.label, systemImage: tab.icon, value: tab, role: tab == .search ? .search : nil) {
            NavigationStack(path: nav.path(for: tab)) {
                root(tab)
                    .navigationDestination(for: Route.self) { destination($0) }
            }
        }
    }

    /// Choisir l'onglet ouvert ramène à sa page de départ.
    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { nav.tab },
            set: { selected in
                if selected == nav.tab { nav.popToRoot(selected) } else { nav.tab = selected }
            }
        )
    }

    @ViewBuilder
    private func root(_ tab: AppTab) -> some View {
        switch tab {
        case .home: HomeScreen()
        case .mixes: MixesScreen()
        case .search: SearchScreen()
        case .settings: SettingsScreen()
        default: LibrarySection(section: tab.section ?? AppTab.albums.rawValue)
        }
    }

    @ViewBuilder
    private func destination(_ route: Route) -> some View {
        switch route {
        case .album(let library, let id): AlbumScreen(library: library, id: id)
        case .artist(let library, let id): ArtistScreen(library: library, id: id)
        case .playlist(let id): PlaylistScreen(id: id)
        case .liked: LikedScreen()
        case .mix(let mix): MixScreen(route: mix)
        case .genre(let name): GenreScreen(name: name)
        case .albums: AlbumsScreen()
        case .playlists: PlaylistsScreen()
        case .section(let s): LibrarySection(section: s)
        case .folder(let path): FoldersScreen(path: path)
        case .settings: SettingsScreen()
        case .mixEditor, .tabsSettings: ComingSoon()
        }
    }
}

/// Une section de la bibliothèque par son nom stable (`AppTab.rawValue`).
struct LibrarySection: View {
    var section: String

    var body: some View {
        switch AppTab(rawValue: section) {
        case .artists: ArtistsScreen()
        case .songs: SongsScreen()
        case .playlists: PlaylistsScreen()
        case .genres: GenresScreen()
        case .folders: FoldersScreen(path: nil)
        default: AlbumsScreen()
        }
    }
}

/// Réglages (provisoire, étape 3 du portage) : le profil ouvert, le serveur, et la déconnexion.
struct SettingsScreen: View {
    @Environment(AppContainer.self) private var app
    @Environment(SessionStore.self) private var store
    @Environment(\.profil) private var profil
    @Environment(\.palette) private var rm

    var body: some View {
        VStack(alignment: .leading, spacing: 40) {
            ScreenTitle(String(localized: "Réglages"))
            VStack(alignment: .leading, spacing: 12) {
                Text(profil?.name ?? "…")
                    .rmStyle(.headlineMedium)
                    .foregroundStyle(rm.label)
                Text(store.session.serverName ?? store.session.serverUrl ?? "")
                    .rmStyle(.bodyLarge)
                    .foregroundStyle(rm.secondary)
            }
            GhostButton(String(localized: "Se déconnecter"), icon: "rectangle.portrait.and.arrow.right") { app.signOut() }
                .fixedSize()
            Spacer()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Un écran qui n'est pas encore porté sur la télé.
struct ComingSoon: View {
    var body: some View {
        EmptyState(
            String(localized: "Bientôt sur Apple TV"),
            message: String(localized: "Cet écran arrive dans une prochaine version."),
            icon: "sparkles.tv"
        )
    }
}

/// Hors ligne, ou serveur injoignable : une pastille discrète, avec « Réessayer ».
struct ReachBanner: View {
    @Environment(Reachability.self) private var reach
    @Environment(\.palette) private var rm

    var body: some View {
        Group {
            if reach.state != .online {
                HStack(spacing: 16) {
                    Image(systemName: reach.state == .noNetwork ? "wifi.slash" : "exclamationmark.icloud")
                    Text(reach.state == .noNetwork ? "Hors ligne" : "Serveur injoignable")
                        .rmStyle(.labelMedium)
                    if reach.state == .serverDown {
                        TextAction(String(localized: "Réessayer"), style: .labelMedium) { reach.retry() }
                    }
                }
                .padding(.horizontal, 30)
                .padding(.vertical, 16)
                .glassEffect(.regular, in: .capsule)
                .padding(.top, 20)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.35), value: reach.state)
    }
}

/// Le bandeau des messages brefs, qui s'efface seul.
struct ToastHost: View {
    @Binding var toast: Toast?

    /// Le temps d'affichage d'un message.
    private static let lifetime: Duration = .seconds(4)

    var body: some View {
        Group {
            if let toast {
                Text(toast.message)
                    .rmStyle(.bodyMedium)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 1100)
                    .padding(.horizontal, 36)
                    .padding(.vertical, 24)
                    .glassEffect(.regular, in: .rect(cornerRadius: 30))
                    .padding(.bottom, 50)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .task(id: toast.id) {
                        // Annulée quand un autre message arrive : c'est lui qui repart pour 4 s
                        guard (try? await Task.sleep(for: Self.lifetime)) != nil else { return }
                        withAnimation { self.toast = nil }
                    }
            }
        }
        .animation(.spring(duration: 0.35), value: toast)
        .allowsHitTesting(false)
    }
}
