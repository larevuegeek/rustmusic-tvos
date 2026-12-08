import SwiftUI

private struct HomeVersion: Hashable {
    var playlists: Int
    var pins: Int
}

/// L'onglet « Écouter » : la salutation, la reprise de la dernière écoute en grand, puis des
/// rangées : raccourcis, mix pour vous, ajouts récents, vos playlists et genres.
struct HomeScreen: View {
    @Environment(Repository.self) private var repository
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav
    @Environment(SessionStore.self) private var store
    @Environment(\.profil) private var profil

    @State private var home = Loader<HomeData>()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                ScreenTitle(greeting(profil?.name))
                LoadView(home) { data in
                    if data.recent.isEmpty && data.recentlyAdded.isEmpty {
                        EmptyState(
                            String(localized: "Bibliothèque vide"),
                            message: String(localized: "Ajoutez des dossiers de musique depuis l'interface web du serveur, puis lancez un scan."),
                            icon: "headphones"
                        )
                    } else {
                        content(data)
                    }
                }
            }
            .padding(.bottom, 60)
        }
        .scrollClipDisabled()
        .load(home, version: HomeVersion(playlists: repository.playlistsVersion, pins: repository.pinsVersion)) {
            try await loadHome(repository)
        }
    }

    @ViewBuilder
    private func content(_ data: HomeData) -> some View {
        let session = store.session
        let shortcuts = homeShortcuts(data, profil: session.profilId ?? 0, hidden: session.hiddenShortcuts)
        VStack(alignment: .leading, spacing: 40) {
            if let last = data.recent.first {
                ResumeHero(last: last, cover: data.recentCovers[last.path]) { resume(data) }
            }
            Shelf(String(localized: "Raccourcis"), items: shortcuts) { s in
                ShortcutCard(shortcut: s) { open(s, data) }
                    // Maintenir le bouton central : masquer le raccourci, ou désépingler
                    .contextMenu { shortcutMenu(s) }
            }
            Shelf(String(localized: "Mix pour vous"), items: data.mixes) { MixCard(mix: $0, width: 300) }
            Shelf(String(localized: "Ajouts récents"), items: data.recentlyAdded) { AlbumCard(album: $0, width: 260) }
            Shelf(String(localized: "Vos playlists"), items: data.playlists) { p in
                PlaylistCard(playlist: p, covers: playlistCovers(p, in: data.covers), width: 260)
            }
            Shelf(String(localized: "Genres"), items: data.genres) { g in
                GenreCard(name: g.name, covers: data.genreCovers[g.name] ?? [], tracks: g.tracks, width: 260)
            }
        }
    }

    /// Le menu d'un raccourci : le retirer de l'accueil (artiste ou playlist épinglés, pour tous
    /// les appareils), ou le masquer (sur cette Apple TV seulement, pour ce profil).
    @ViewBuilder
    private func shortcutMenu(_ s: Shortcut) -> some View {
        switch s.target {
        case .artist(let library, let id) where s.key.hasPrefix("pin:artist"):
            Button("Retirer de l'accueil", systemImage: "pin.slash") { unpinArtist(library: library, id: id) }
        case .playlist(let id):
            Button("Retirer de l'accueil", systemImage: "pin.slash") { unpinPlaylist(id) }
        default:
            EmptyView()
        }
        Button("Masquer", systemImage: "eye.slash", role: .destructive) {
            let profil = store.session.profilId ?? 0
            store.update { $0.hiddenShortcuts.insert(hiddenShortcutKey(profil: profil, key: s.key)) }
            nav.show(String(localized: "Raccourci masqué · Réglages › Apparence pour le réafficher"))
        }
    }

    private func unpinArtist(library: Int64, id: String) {
        Task {
            do {
                // Le dépôt fait relire leurs épinglés à l'accueil
                try await repository.setArtistPinned(library: library, id: id, pinned: false)
                nav.show(String(localized: "Retiré de l'accueil", comment: "Un artiste"))
            } catch {
                nav.show(error.readable)
            }
        }
    }

    private func unpinPlaylist(_ id: Int64) {
        Task {
            do {
                try await repository.setPlaylistPinned(id, pinned: false)
                nav.show(String(localized: "Retirée de l'accueil", comment: "Une playlist"))
            } catch {
                nav.show(error.readable)
            }
        }
    }

    private func open(_ s: Shortcut, _ data: HomeData) {
        switch s.target {
        case .liked: nav.open(.liked)
        case .album(let library, let id): nav.open(.album(library: library, id: id))
        case .artist(let library, let id): nav.open(.artist(library: library, id: id))
        case .playlist(let id): nav.open(.playlist(id: id))
        case .recent(let i): playRecent(data.recent, i)
        }
    }

    /// Lit les écoutes récentes à partir de `index` ; `resume` : à la position où elle en était.
    private func playRecent(_ list: [RecentFile], _ index: Int, resume: Bool = false) {
        Task {
            do {
                let tracks = try await repository.tracksByPaths(list.map(\.path))
                guard !tracks.isEmpty else { return }
                let found = tracks.firstIndex { $0.path == list[index].path }
                // Morceau introuvable : on part du premier, depuis son début (pas à la position d'un autre)
                let position = resume && found != nil ? list[index].lastPosition : 0
                player.play(tracks, startIndex: found ?? 0, startPosition: position)
            } catch {
                if !error.isCancellation { nav.show(error.readable) }
            }
        }
    }

    private func resume(_ data: HomeData) {
        guard let last = data.recent.first else { return }
        // Déjà chargée dans le lecteur (en pause) : reprendre là où elle en est, lecteur ouvert
        // (comme une écoute lancée)
        if player.currentPath == last.path {
            if !player.isPlaying { player.togglePlay() }
            nav.playerOpen = true
            return
        }
        let repository = repository
        Task {
            // La file gardée sur l'Apple TV, si elle s'arrêtait sur ce morceau : on la retrouve
            // telle quelle, à la position exacte ; sinon les écoutes du serveur
            let local = await Task.detached { repository.localResume() }.value
            if let local, local.tracks.indices.contains(local.index), local.tracks[local.index].path == last.path {
                player.play(local.tracks, startIndex: local.index, startPosition: Double(local.positionMs) / 1000)
            } else {
                playRecent(data.recent, 0, resume: true)
            }
        }
    }
}

// MARK: - Reprise

/// La dernière écoute, en grand : pochette, titre, artiste, où elle en était, et « Reprendre ».
private struct ResumeHero: View {
    var last: RecentFile
    var cover: String?
    var onResume: () -> Void

    @Environment(Player.self) private var player
    @Environment(\.palette) private var rm

    var body: some View {
        let seed = last.album ?? last.title ?? last.path
        HStack(alignment: .center, spacing: 50) {
            Artwork(cover, seed: seed, shape: .rounded(18), full: true)
                .frame(width: 300, height: 300)
                .coverShadow(radius: 36, opacity: 0.6)
            VStack(alignment: .leading, spacing: 0) {
                Overline(String(localized: "Reprendre l'écoute", comment: "Surtitre de la dernière écoute, à l'accueil"), tracking: 0.16)
                Spacer().frame(height: 14)
                Text(last.title ?? (last.path as NSString).lastPathComponent)
                    .font(.rm(.text, size: 24, weight: .extraBold, relativeTo: .title))
                    .tracking(-0.03 * 24 * tvTextScale)
                    .foregroundStyle(rm.label)
                    .lineLimit(2)
                if let subtitle = dotJoined(last.artist, last.album) {
                    Text(subtitle).rmStyle(.bodyLarge).foregroundStyle(rm.soft).lineLimit(1).padding(.top, 8)
                }
                Spacer().frame(height: 30)
                HStack(spacing: 40) {
                    PrimaryButton(String(localized: "Reprendre", comment: "Bouton : reprendre la lecture là où elle s'était arrêtée"), icon: "play.fill", action: onResume)
                    ResumeProgress(last: last)
                        .frame(width: 420)
                }
            }
            .focusSection()
        }
        .padding(40)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            CoverBackdrop(path: cover, seed: seed)
                .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 44, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1.5))
    }
}

/// Où en est l'écoute : temps écoulé sur la durée, et la barre. La position réelle du lecteur si
/// c'est ce morceau qui y est chargé, sinon celle gardée par le serveur.
private struct ResumeProgress: View {
    var last: RecentFile

    @Environment(Player.self) private var player
    @Environment(\.palette) private var rm

    var body: some View {
        let duration = max(last.duration ?? 0, 0)
        let raw = player.currentPath == last.path ? player.clock.position : last.lastPosition
        let position = min(max(raw, 0), duration)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 0) {
                Text(formatTime(position)).foregroundStyle(rm.label)
                Text(" / " + formatTime(duration)).foregroundStyle(rm.tertiary)
            }
            .font(.rm(.mono, size: 12, weight: .medium, relativeTo: .caption))
            .monospacedDigit()
            Capsule()
                .fill(.white.opacity(0.14))
                .frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { geo in
                        Capsule().fill(rm.accent).frame(width: geo.size.width * progressFraction(position, of: duration))
                    }
                }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Raccourcis

/// Un raccourci : sa pochette (ou mosaïque, ou cœur des titres aimés), son titre et sa nature.
private struct ShortcutCard: View {
    var shortcut: Shortcut
    var action: () -> Void

    @Environment(\.palette) private var rm

    var body: some View {
        let s = shortcut
        PosterCard(title: s.title, subtitle: s.subtitle, width: 220) {
            if s.liked {
                ColorTile(color: rm.accent, symbol: Glyphs.liked)
            } else if let covers = s.covers, covers.count >= 4 {
                Mosaic(covers, seed: s.title, shape: .square)
            } else if s.cover == nil, let color = Color(hexString: s.color) {
                ColorTile(color: color, symbol: "music.note.list")
            } else {
                Artwork(s.cover, seed: s.title, shape: .square)
            }
        } action: {
            action()
        }
    }
}
