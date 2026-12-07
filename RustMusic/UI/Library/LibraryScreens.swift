import SwiftUI

// Les sections de la bibliothèque, chacune une entrée de la barre latérale : Albums, Artistes,
// Morceaux, Playlists, Genres et Dossiers. Un grand titre, les tris en pastilles, puis une
// grille de cartes (ou une liste de titres).

/// Le grand titre d'un écran, et le nombre d'éléments à côté.
struct ScreenTitle: View {
    var title: String
    var count: Int?

    @Environment(\.palette) private var rm

    init(_ title: String, count: Int? = nil) {
        self.title = title
        self.count = count
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            Text(title)
                .font(.rm(.text, size: 30, weight: .extraBold, relativeTo: .largeTitle))
                .tracking(-0.04 * 30 * tvTextScale)
                .foregroundStyle(rm.label)
            if let count {
                Text(formatCount(count)).rmStyle(.titleMedium).foregroundStyle(rm.tertiary)
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// Les tris d'une section, en pastilles : celle du tri en cours en accent doux.
struct SortPills<T: Hashable>: View {
    var options: [T]
    @Binding var selection: T
    var label: (T) -> String

    var body: some View {
        HStack(spacing: 16) {
            ForEach(options, id: \.self) { option in
                FilterPill(label(option), selected: option == selection) { selection = option }
            }
        }
        .focusSection()
    }
}

/// Une pastille de filtre ou de tri : accent doux quand elle est choisie, blanche survolée.
struct FilterPill: View {
    var label: String
    var selected: Bool
    var action: () -> Void

    init(_ label: String, selected: Bool, action: @escaping () -> Void) {
        self.label = label
        self.selected = selected
        self.action = action
    }

    @Environment(\.palette) private var rm

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                Text(label)
                    .rmStyle(.labelMedium)
                    .lineLimit(1)
                    .foregroundStyle(focused ? Color.nightInk : (selected ? rm.accentText : rm.soft))
                    .padding(.horizontal, 30)
                    .frame(height: 64)
                    .background(focused ? Color.softWhite : (selected ? rm.accentSoft : .white.opacity(0.06)), in: Capsule())
                    .overlay(Capsule().strokeBorder(selected && !focused ? rm.accentBorder : .clear, lineWidth: 2))
                    .focusLift(focused, scale: 1.06)
            }
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Le gabarit d'une section : titre et tris en tête, contenu dessous, le tout défilant.
struct SectionPage<Controls: View, Content: View>: View {
    var title: String
    var count: Int?
    @ViewBuilder var controls: Controls
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                ScreenTitle(title, count: count)
                controls
                content
            }
            .padding(.bottom, 60)
        }
        .scrollClipDisabled()
    }
}

// MARK: - Albums

struct AlbumsScreen: View {
    @Environment(Repository.self) private var repository
    @State private var loader = Loader<[Album]>()
    @State private var sort = AlbumSort.recent

    var body: some View {
        SectionPage(title: String(localized: "Albums"), count: loader.value?.count) {
            SortPills(options: AlbumSort.allCases, selection: $sort, label: \.label)
        } content: {
            LoadView(loader) { albums in
                if albums.isEmpty {
                    EmptyState(String(localized: "Aucun album"), message: String(localized: "Lancez un scan depuis l'interface web du serveur."), icon: "square.stack")
                } else {
                    CardGrid(items: albums.sortedFor(sort), columns: 6) { AlbumCard(album: $0, width: 230) }
                        .focusSection()
                }
            }
        }
        .load(loader) { try await repository.albums() }
    }
}

// MARK: - Artistes

struct ArtistsScreen: View {
    @Environment(Repository.self) private var repository
    @State private var loader = Loader<(Int64, [Artist])>()
    @State private var sort = LibraryArtistSort.name

    var body: some View {
        SectionPage(title: String(localized: "Artistes"), count: loader.value?.1.count) {
            SortPills(options: LibraryArtistSort.allCases, selection: $sort, label: \.label)
        } content: {
            LoadView(loader) { library, artists in
                CardGrid(items: artists.sortedFor(sort), columns: 7) { ArtistCard(artist: $0, library: library, width: 200) }
                    .focusSection()
            }
        }
        .load(loader) { (try await repository.libraryId(), try await repository.artists()) }
    }
}

// MARK: - Morceaux

/// Tous les morceaux, page par page (cent à la fois) : la page suivante se charge quand le focus
/// approche de la fin de la liste.
struct SongsScreen: View {
    @Environment(Repository.self) private var repository
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav
    @State private var sort = LibrarySongSort.title
    @State private var tracks: [Track] = []
    @State private var total: Int?
    @State private var loading = false
    @State private var error: String?

    var body: some View {
        SectionPage(title: String(localized: "Morceaux"), count: total) {
            HStack(spacing: 30) {
                SortPills(options: LibrarySongSort.allCases, selection: $sort, label: \.label)
                Spacer()
                if !tracks.isEmpty {
                    IconButton(symbol: "shuffle", label: String(localized: "Aléatoire")) { player.play(tracks, shuffle: true) }
                }
            }
        } content: {
            LazyVStack(spacing: 4) {
                ForEach(Array(tracks.enumerated()), id: \.offset) { i, t in
                    TrackRow(track: t, leading: .cover, showAlbum: true) { player.play(tracks, startIndex: i) }
                        .onAppear { if i >= tracks.count - 20 { loadMore() } }
                }
            }
            .focusSection()
            if loading { CenteredProgress() }
            if let error, tracks.isEmpty { ErrorState(error) { loadMore() } }
        }
        .task(id: sort) {
            tracks = []
            total = nil
            error = nil
            loading = false
            loadMore()
        }
    }

    private func loadMore() {
        guard !loading, total.map({ tracks.count < $0 }) ?? true else { return }
        loading = true
        let sort = sort
        let offset = tracks.count
        Task {
            defer { loading = false }
            do {
                let page = try await repository.tracksPage(offset: offset, limit: 100, sortBy: sort.key, sortDir: sort.dir)
                // Tri changé entre-temps : cette page ne sert plus
                guard sort == self.sort, offset == tracks.count else { return }
                tracks += page.tracks
                total = Int(page.total)
            } catch {
                if !error.isCancellation { self.error = error.readable }
            }
        }
    }
}

// MARK: - Playlists

struct PlaylistsScreen: View {
    @Environment(Repository.self) private var repository
    @State private var loader = Loader<([Playlist], [String: [String]])>()
    @State private var sort = LibraryPlaylistSort.order

    var body: some View {
        SectionPage(title: String(localized: "Playlists"), count: loader.value?.0.count) {
            SortPills(options: LibraryPlaylistSort.allCases, selection: $sort, label: \.label)
        } content: {
            LoadView(loader) { playlists, covers in
                CardGrid(items: [PlaylistItemCard.liked] + playlists.sortedFor(sort).map(PlaylistItemCard.playlist), columns: 6) { item in
                    switch item {
                    case .liked: LikedCard(count: repository.liked.count, width: 230)
                    case .playlist(let p): PlaylistCard(playlist: p, covers: playlistCovers(p, in: covers), width: 230)
                    }
                }
                .focusSection()
            }
        }
        .load(loader, version: repository.playlistsVersion, library: false) {
            (try await repository.playlists(), await repository.collectionCovers())
        }
    }
}

/// Une case de la grille des playlists : les titres aimés en premier, puis les playlists.
private enum PlaylistItemCard: Identifiable {
    case liked
    case playlist(Playlist)

    var id: String {
        switch self {
        case .liked: "liked"
        case .playlist(let p): "p\(p.id)"
        }
    }
}

/// Les pochettes d'une playlist : celles que le serveur a réunies (`collectionCovers`), sinon la
/// sienne.
nonisolated func playlistCovers(_ p: Playlist, in covers: [String: [String]]) -> [String] {
    covers["playlist:\(p.id)"] ?? [p.cover].compactMap { $0 }
}

// MARK: - Genres

struct GenresScreen: View {
    @Environment(Repository.self) private var repository
    @State private var loader = Loader<[Genre]>()
    @State private var sort = LibraryGenreSort.tracks

    var body: some View {
        SectionPage(title: String(localized: "Genres"), count: loader.value?.count) {
            SortPills(options: LibraryGenreSort.allCases, selection: $sort, label: \.label)
        } content: {
            LoadView(loader) { genres in
                CardGrid(items: genres.sortedFor(sort), columns: 6) { g in
                    GenreCard(name: g.name, covers: Array(g.covers.prefix(4)), tracks: g.totalTracks, width: 230)
                }
                .focusSection()
            }
        }
        .load(loader) { try await repository.genres() }
    }
}

// MARK: - Dossiers

/// Un dossier : ses sous-dossiers en cartes, puis ses morceaux. `path` nil : la racine (le
/// dossier importé s'il n'y en a qu'un, sinon la liste des dossiers importés).
struct FoldersScreen: View {
    var path: String?

    @Environment(Repository.self) private var repository
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav
    @State private var loader = Loader<FolderView>()
    @State private var sort = FolderSort.name

    var body: some View {
        let title = path.map { ($0 as NSString).lastPathComponent } ?? String(localized: "Dossiers")
        SectionPage(title: title, count: nil) {
            if let folder = loader.value, !folder.tracks.isEmpty || folder.folders.count > 1 {
                HStack(spacing: 50) {
                    if !folder.tracks.isEmpty {
                        PlayButtons {
                            player.play(folder.tracks)
                        } onShuffle: {
                            player.play(folder.tracks, shuffle: true)
                        }
                    }
                    if folder.folders.count > 1 {
                        SortPills(options: FolderSort.allCases, selection: $sort, label: \.label)
                    }
                }
                .focusSection()
            }
        } content: {
            LoadView(loader) { folder in
                if !folder.folders.isEmpty {
                    CardGrid(items: folder.folders.sortedFor(sort), columns: 6) { entry in
                        let covers = entry.preview?.covers ?? []
                        PosterCard(
                            title: entry.name,
                            subtitle: entry.preview.map { String(localized: "\($0.trackCount) titres") },
                            width: 230
                        ) {
                            if covers.isEmpty {
                                ColorTile(color: Color.hsv(hueOf(entry.name), 0.45, 0.45), symbol: "folder.fill")
                            } else {
                                Mosaic(covers, seed: entry.name, shape: .square)
                            }
                        } action: {
                            nav.open(.folder(entry.path))
                        }
                    }
                    .focusSection()
                }
                if !folder.tracks.isEmpty {
                    LazyVStack(spacing: 4) {
                        ForEach(Array(folder.tracks.enumerated()), id: \.offset) { i, t in
                            TrackRow(track: t, leading: .number(t.trackNumber)) { player.play(folder.tracks, startIndex: i) }
                        }
                    }
                    .focusSection()
                }
                if folder.folders.isEmpty && folder.tracks.isEmpty {
                    EmptyState(String(localized: "Dossier vide"), message: String(localized: "Aucun morceau dans ce dossier."), icon: "folder")
                }
            }
        }
        .load(loader, id: path) { try await repository.folder(path) }
    }
}
