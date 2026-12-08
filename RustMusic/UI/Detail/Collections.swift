import SwiftUI

// Les listes de titres : playlists, titres aimés et mix. Même page pour toutes : l'image à
// gauche (mosaïque ou couleur), le titre, les boutons ; les titres à droite.

/// La page d'une liste de titres. `art` : l'image de gauche (carrée) ; `extra` : des boutons de
/// plus à côté de « Lecture » et « Aléatoire » (nouveau tirage d'un mix).
struct TrackCollection<Art: View, Extra: View>: View {
    var title: String
    var state: LoadState<[Track]>
    var onRetry: () -> Void
    var kind: String
    var description: String?
    var color: Color
    var emptyTitle: String
    var emptyMessage: String
    var emptyIcon: String
    @ViewBuilder var art: ([Track]) -> Art
    @ViewBuilder var extra: Extra

    @Environment(Player.self) private var player

    var body: some View {
        Group {
            switch state {
            case .loading:
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let message):
                ErrorState(message, onRetry: onRetry).frame(maxWidth: .infinity, maxHeight: .infinity)
            case .loaded(let tracks, _):
                DetailPane {
                    art(tracks)
                        .frame(width: 420, height: 420)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .coverShadow(radius: 40, opacity: 0.6)
                    Spacer().frame(height: 40)
                    DetailHeading(overline: kind, title: title, subtitle: description?.nonBlank, meta: tracksMeta(tracks))
                    Spacer().frame(height: 36)
                    if !tracks.isEmpty {
                        PlayButtons {
                            player.play(tracks)
                        } onShuffle: {
                            player.play(tracks, shuffle: true)
                        } extra: {
                            extra
                        }
                    }
                } content: {
                    if tracks.isEmpty {
                        EmptyState(emptyTitle, message: emptyMessage, icon: emptyIcon)
                    } else {
                        ForEach(Array(zip(occurrenceKeys(tracks.map(\.id)), tracks.indices)), id: \.0) { _, i in
                            TrackRow(track: tracks[i], leading: .cover, showAlbum: true) { player.play(tracks, startIndex: i) }
                        }
                    }
                }
            }
        }
        .background { CoverBackdrop(path: nil, seed: title, tint: color) }
    }
}

extension TrackCollection where Extra == EmptyView {
    init(
        title: String, state: LoadState<[Track]>, onRetry: @escaping () -> Void, kind: String, description: String? = nil,
        color: Color, emptyTitle: String, emptyMessage: String, emptyIcon: String, @ViewBuilder art: @escaping ([Track]) -> Art
    ) {
        self.init(
            title: title, state: state, onRetry: onRetry, kind: kind, description: description, color: color,
            emptyTitle: emptyTitle, emptyMessage: emptyMessage, emptyIcon: emptyIcon, art: art
        ) { EmptyView() }
    }
}

/// L'image d'une liste : la mosaïque des pochettes de ses titres, sinon sa couleur et son symbole.
struct ListArt: View {
    var tracks: [Track]
    var color: Color
    var icon: String
    var seed: String

    var body: some View {
        let covers = Array(tracks.compactMap(\.thumbnailPath).uniqued().prefix(4))
        if covers.isEmpty {
            ColorTile(color: color, symbol: icon)
        } else {
            Mosaic(covers, seed: seed, shape: .square)
        }
    }
}

// MARK: - Titres aimés

struct LikedScreen: View {
    @Environment(Repository.self) private var repository
    @Environment(\.palette) private var rm
    @State private var loader = Loader<[Track]>()

    var body: some View {
        // Un morceau retiré des favoris disparaît de la liste
        let state: LoadState<[Track]> = switch loader.state {
        case .loaded(let list, let refreshing): .loaded(list.filter { repository.liked.contains($0.path) }, refreshing: refreshing)
        case let other: other
        }
        TrackCollection(
            title: String(localized: "Titres aimés"), state: state, onRetry: { loader.reload() },
            kind: String(localized: "Collection", comment: "Surtitre de la page des titres aimés"), color: rm.accent,
            emptyTitle: String(localized: "Aucun titre aimé"),
            emptyMessage: String(localized: "Maintenez le bouton central sur un titre, puis choisissez « Aimer », pour le retrouver ici."),
            emptyIcon: Glyphs.liked
        ) { _ in
            ColorTile(color: rm.accent, symbol: Glyphs.liked)
        }
        .load(loader, library: false) { try await repository.likedTracks() }
    }
}

// MARK: - Playlists

private struct PlaylistPage {
    var playlist: Playlist
    var tracks: [Track]
}

struct PlaylistScreen: View {
    var id: Int64

    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav
    @Environment(\.palette) private var rm
    @State private var loader = Loader<PlaylistPage>()

    var body: some View {
        let playlist = loader.value?.playlist
        let color = Color(hexString: playlist?.color) ?? rm.accent
        let icon = playlist?.fallbackIcon ?? "music.note.list"
        let state: LoadState<[Track]> = switch loader.state {
        case .loading: .loading
        case .failed(let message): .failed(message)
        case .loaded(let p, let refreshing): .loaded(p.tracks, refreshing: refreshing)
        }
        TrackCollection(
            title: playlist?.name ?? "", state: state, onRetry: { loader.reload() }, kind: playlist?.kind ?? String(localized: "Playlist"),
            description: playlist?.description, color: color, emptyTitle: String(localized: "Playlist vide"),
            emptyMessage: String(localized: "Ajoutez-y des titres depuis l'app iPhone ou l'interface web."), emptyIcon: icon
        ) { list in
            ListArt(tracks: list, color: color, icon: icon, seed: playlist?.name ?? "playlist")
        } extra: {
            if let playlist {
                PinButton(pinned: playlist.pinned) { togglePin(playlist) }
            }
        }
        .load(loader, id: id, version: repository.playlistsVersion, library: false) {
            let (p, t) = try await repository.playlist(id)
            return PlaylistPage(playlist: p, tracks: t)
        }
    }

    /// Épingle la playlist à l'accueil (ou l'en retire) : tout de suite à l'écran ; le dépôt fait
    /// relire les playlists ensuite.
    private func togglePin(_ playlist: Playlist) {
        let pinned = playlist.pinned
        let id = playlist.id
        loader.update { $0.playlist.pinned = !pinned }
        Task {
            do {
                try await repository.setPlaylistPinned(id, pinned: !pinned)
                nav.show(pinned
                    ? String(localized: "Retirée de l'accueil", comment: "Une playlist")
                    : String(localized: "Épinglée à l'accueil", comment: "Une playlist"))
            } catch {
                loader.update { $0.playlist.pinned = pinned }
                nav.show(error.readable)
            }
        }
    }
}

// MARK: - Mix

struct MixScreen: View {
    var route: MixRoute

    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav
    @State private var loader = Loader<[Track]>()
    /// Chaque nouveau tirage relit le mix sans passer par le cache.
    @State private var round = 0

    private var kindLabel: String {
        switch route.kind {
        case "genre": String(localized: "Mix · genre", comment: "Surtitre d'un mix : le mix d'un genre musical")
        case "decennie": String(localized: "Mix · décennie", comment: "Surtitre d'un mix : le mix d'une décennie")
        case "perso": String(localized: "Votre mix", comment: "Surtitre d'un mix créé par l'utilisateur")
        default: String(localized: "mix.one", defaultValue: "Mix", comment: "Nature d'une playlist, au singulier : un mix (sélection automatique de titres)")
        }
    }

    private var description: String {
        let text: String?
        if route.kind == "genre" {
            text = route.artists.map { String(localized: "Tiré parmi \($0) artistes, renouvelé chaque jour") }
        } else {
            text = route.subtitle
        }
        guard let text, !text.trimmingCharacters(in: .whitespaces).isEmpty else { return String(localized: "Renouvelé chaque jour") }
        return text
    }

    var body: some View {
        let color = Color.hsv(route.hue, 0.55, 0.6)
        let fresh = round > 0
        let route = route
        TrackCollection(
            title: route.title, state: loader.state, onRetry: { loader.reload() }, kind: kindLabel, description: description,
            color: color, emptyTitle: String(localized: "Mix vide"), emptyMessage: String(localized: "Pas assez de titres pour ce mix."),
            emptyIcon: Glyphs.shuffle
        ) { list in
            ListArt(tracks: list, color: color, icon: Glyphs.shuffle, seed: route.title)
        } extra: {
            IconButton(symbol: "arrow.triangle.2.circlepath", label: String(localized: "Nouveau tirage", comment: "Tirer le mix à nouveau")) {
                round += 1
                nav.show(String(localized: "Nouveau tirage", comment: "Un mix vient d'être tiré à nouveau"))
            }
            if let tracks = loader.value, !tracks.isEmpty {
                IconButton(symbol: Glyphs.addToPlaylist, label: String(localized: "Garder en playlist", comment: "Action : enregistrer le tirage actuel du mix dans une nouvelle playlist")) {
                    Task { await keepMix(title: route.title, tracks: tracks, repository: repository, nav: nav) }
                }
            }
            // Vos mix : modifier les ingrédients
            if let id = route.playlist {
                IconButton(symbol: "slider.horizontal.3", label: String(localized: "Modifier le mix")) { nav.open(.mixEditor(id: id)) }
            }
        }
        .load(
            loader,
            id: "mix:\(route.kind):\(route.genre ?? "-"):\(route.decade.map(String.init) ?? "-"):\(route.playlist.map(String.init) ?? "-"):\(round)",
            version: route.playlist != nil ? repository.playlistsVersion : 0
        ) {
            try await repository.mix(kind: route.kind, genre: route.genre, decade: route.decade, fresh: fresh, playlist: route.playlist)
        }
    }
}
