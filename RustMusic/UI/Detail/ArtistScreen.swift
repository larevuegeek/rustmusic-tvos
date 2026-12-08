import SwiftUI

/// Les rayons de la discographie, dans l'ordre ; seuls ceux qui ont des albums s'affichent.
enum ArtistShelf: CaseIterable {
    case albums, singles, compilations, appears

    var label: String {
        switch self {
        case .albums: String(localized: "Albums", comment: "Rayon de la discographie d'un artiste")
        case .singles: String(localized: "Singles & EP", comment: "Rayon de la discographie d'un artiste")
        case .compilations: String(localized: "Compilations", comment: "Rayon de la discographie d'un artiste")
        case .appears: String(localized: "Participations", comment: "Rayon de la discographie : les albums d'autres artistes où il apparaît")
        }
    }

    /// Les albums du rayon, du plus récent au plus ancien.
    func albums(_ page: ArtistPage) -> [Album] {
        let list: [Album] = switch self {
        case .albums: page.albums.filter { !["single", "ep", "compilation"].contains($0.albumType.lowercased()) }
        case .singles: page.albums.filter { ["single", "ep"].contains($0.albumType.lowercased()) }
        case .compilations: page.albums.filter { $0.albumType.lowercased() == "compilation" }
        case .appears: page.appearsOn
        }
        return list.sortedByKey(by: >) { $0.year ?? 0 }
    }
}

/// Une page d'artiste chargée, avec ce que l'affichage en tire : calculé une fois au chargement,
/// pas à chaque rendu (rayons triés, titres mis en avant, genres, chiffres).
struct LoadedArtist {
    var page: ArtistPage
    /// Les rayons qui ont des albums, avec leurs albums triés.
    var shelves: [(shelf: ArtistShelf, albums: [Album])]
    /// Tous les titres, les plus écoutés d'abord (puis les autres, dans leur ordre) : les premiers
    /// sont mis en avant.
    var featured: [Track]
    /// Au moins un titre a été écouté : la section s'appelle « Les plus écoutés ».
    var hasPlays: Bool
    /// Les trois genres les plus présents.
    var genres: [String]
    /// « 12 albums · 140 titres · 9 h 30 min · 1991 – 2016 »
    var meta: String
    /// Les artistes similaires montrés (sans les « Various Artists »), dix au plus.
    var similar: [Artist]
    /// Épinglé à l'accueil.
    var pinned: Bool

    init(page: ArtistPage, pinned: Bool) {
        self.page = page
        self.pinned = pinned
        shelves = ArtistShelf.allCases.map { ($0, $0.albums(page)) }.filter { !$0.1.isEmpty }
        let played = page.topTracks.filter { $0.playCount > 0 }
        let playedIds = Set(played.map(\.id))
        featured = played + page.allTracks.filter { !playedIds.contains($0.id) }
        hasPlays = !played.isEmpty
        genres = topGenres(page.allTracks)
        meta = artistMeta(page)
        similar = Array(page.similar.filter {
            $0.name.range(of: "various", options: .caseInsensitive) == nil && $0.name.range(of: "divers", options: .caseInsensitive) == nil
        }.prefix(10))
    }
}

/// L'artiste : portrait, nom, chiffres, genres et boutons en tête ; puis ses titres (les plus
/// écoutés d'abord, deux colonnes, dépliables), un rang par rayon de la discographie et des
/// artistes proches.
struct ArtistScreen: View {
    var library: Int64
    var id: String

    @Environment(Repository.self) private var repository
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav
    @State private var loader = Loader<LoadedArtist>()
    /// Le portrait cherché en ligne, s'il manquait.
    @State private var portrait: String?
    @State private var showAll = false

    /// Titres montrés avant « Tous les titres » : deux colonnes de cinq.
    private let featuredCount = 10

    var body: some View {
        let artist = loader.value?.page.artist
        let image = portrait ?? artist?.thumbnailPath
        DetailLoadView(loader) { a in
            ScrollView {
                VStack(alignment: .leading, spacing: 50) {
                    header(a, image: image)
                    tracks(a)
                    ForEach(a.shelves, id: \.shelf) { shelf, albums in
                        Shelf(shelf.label, detail: albums.count > 1 ? String(albums.count) : nil, items: albums) {
                            AlbumCard(album: $0, width: 260, showArtist: shelf == .appears)
                        }
                    }
                    Shelf(String(localized: "Artistes similaires"), items: a.similar) { ArtistCard(artist: $0, library: library, width: 220) }
                }
                .padding(.bottom, 60)
            }
            .scrollClipDisabled()
        }
        .background { CoverBackdrop(path: image, seed: artist?.name ?? id) }
        .load(loader, id: id, library: false) {
            async let pins = repository.pins(library: library)
            let page = try await repository.artistPage(library: library, id: id)
            return LoadedArtist(page: page, pinned: await pins.contains { $0.kind.hasPrefix("artist") && $0.id == page.artist.id })
        }
        // Le portrait manquant est cherché en ligne à la visite (le serveur ne remplace jamais un portrait posé)
        .task(id: artist?.id) {
            guard let artist, (artist.thumbnailPath ?? "").trimmingCharacters(in: .whitespaces).isEmpty else { return }
            portrait = await repository.fetchArtistPortrait(library: library, artist: artist)
        }
    }

    private func header(_ a: LoadedArtist, image: String?) -> some View {
        let tracks = a.page.allTracks
        return HStack(alignment: .center, spacing: 60) {
            ArtistPortrait(image, name: a.page.artist.name, shadow: 40, full: true)
                .frame(width: 300, height: 300)
            VStack(alignment: .leading, spacing: 0) {
                DetailHeading(overline: String(localized: "Artiste"), title: a.page.artist.name, meta: a.meta)
                Spacer().frame(height: 30)
                HStack(spacing: 40) {
                    PlayButtons {
                        player.play(tracks)
                    } onShuffle: {
                        player.play(tracks, shuffle: true)
                    } extra: {
                        PinButton(pinned: a.pinned) { togglePin(a) }
                    }
                    // Les genres de l'artiste, qui ouvrent leur page
                    if !a.genres.isEmpty {
                        HStack(spacing: 14) {
                            ForEach(a.genres, id: \.self) { g in
                                FilterPill(g, selected: false) { nav.open(.genre(name: g)) }
                            }
                        }
                    }
                }
            }
            .focusSection()
        }
        .padding(.top, 20)
    }

    /// Épingle l'artiste à l'accueil (ou l'en retire) : tout de suite à l'écran, puis sur le
    /// serveur ; le dépôt fait relire leurs épinglés à l'accueil.
    private func togglePin(_ a: LoadedArtist) {
        let on = !a.pinned
        let id = a.page.artist.id
        loader.update { $0.pinned = on }
        Task {
            do {
                try await repository.setArtistPinned(library: library, id: id, pinned: on)
                nav.show(on
                    ? String(localized: "Épinglé à l'accueil", comment: "Un artiste")
                    : String(localized: "Retiré de l'accueil", comment: "Un artiste"))
            } catch {
                loader.update { $0.pinned = !on }
                nav.show(error.readable)
            }
        }
    }

    /// Les plus écoutés s'il y a des écoutes, sinon les premiers titres, en deux colonnes ;
    /// « Tous les titres » déplie la liste.
    @ViewBuilder
    private func tracks(_ a: LoadedArtist) -> some View {
        let all = a.page.allTracks
        if !all.isEmpty {
            let shown = showAll ? all : Array(a.featured.prefix(featuredCount))
            // Clés stables : en dépliant, les titres déjà là gardent leur ligne
            let keys = occurrenceKeys(shown.map(\.id))
            let half = (shown.count + 1) / 2
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .firstTextBaseline, spacing: 30) {
                    ShelfHeader(a.hasPlays && !showAll
                        ? String(localized: "Les plus écoutés")
                        : String(localized: "Titres", comment: "Section des titres d'un artiste"))
                    if all.count > featuredCount {
                        TextAction(showAll ? String(localized: "Réduire") : String(localized: "Tous les titres · \(all.count)")) {
                            withAnimation(.snappy) { showAll.toggle() }
                        }
                    }
                }
                HStack(alignment: .top, spacing: 40) {
                    column(shown, keys: keys, range: 0..<half)
                    column(shown, keys: keys, range: half..<shown.count)
                }
            }
            .focusSection()
        }
    }

    private func column(_ shown: [Track], keys: [String], range: Range<Int>) -> some View {
        VStack(spacing: 4) {
            ForEach(range, id: \.self) { i in
                let t = shown[i]
                TrackRow(track: t, leading: .cover, subtitle: dotJoined(t.album, yearText(t.year))) {
                    player.play(shown, startIndex: i)
                }
                .id(keys[i])
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .focusSection()
    }
}

// MARK: - Chiffres

/// « 12 albums · 140 titres · 9 h 30 min · 1991 – 2016 »
private func artistMeta(_ page: ArtistPage) -> String {
    let own = page.albums
    return [
        own.isEmpty ? nil : String(localized: "\(own.count) albums"),
        String(localized: "\(page.allTracks.count) titres"),
        formatLongDuration(page.allTracks.reduce(0) { $0 + ($1.duration ?? 0) }),
        yearRange(own.compactMap(\.year).filter { $0 > 0 }),
    ].compactMap { $0 }.joined(separator: " · ")
}

/// Les trois genres les plus présents dans `tracks` (à égalité, dans l'ordre d'apparition).
nonisolated func topGenres(_ tracks: [Track]) -> [String] {
    var order: [String] = []
    var counts: [String: Int] = [:]
    for t in tracks {
        guard let g = t.genre, !g.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
        if counts[g] == nil { order.append(g) }
        counts[g, default: 0] += 1
    }
    return Array(order.sortedByKey(by: >) { counts[$0] ?? 0 }.prefix(3))
}
