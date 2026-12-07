import SwiftUI

/// Une page de genre chargée, avec ce que l'en-tête en tire (calculé une fois au chargement).
private struct GenrePage {
    var libraryId: Int64
    var albums: [Album]
    /// Les artistes du genre, du plus présent (albums du genre) au moins présent.
    var artists: [Artist]
    var tracks: [Track]
    /// Les pochettes de la mosaïque : celles du genre, sinon les quatre premières de ses albums.
    var covers: [String]
    /// « 24 albums · 310 titres · 12 artistes · 1965 – 2019 »
    var meta: String

    init(libraryId: Int64, genre: Genre?, albums: [Album], artists: [Artist], tracks: [Track]) {
        self.libraryId = libraryId
        self.albums = albums
        self.artists = artists
        self.tracks = tracks
        if let c = genre?.covers, c.count >= 4 {
            covers = c
        } else {
            covers = Array(albums.compactMap(\.cover).uniqued().prefix(4))
        }
        let albumCount = albums.isEmpty ? (genre?.totalAlbums ?? 0) : Int64(albums.count)
        meta = [
            String(localized: "\(albumCount) albums"),
            String(localized: "\(tracks.count) titres"),
            artists.isEmpty ? nil : String(localized: "\(artists.count) artistes"),
            yearRange(albums.compactMap(\.year).filter { (1900...2100).contains($0) }),
        ].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Le genre : mosaïque, nom, chiffres et « Lancer le mix » en tête ; ses artistes en rangée, puis
/// ses albums en grille.
struct GenreScreen: View {
    var name: String

    @Environment(Repository.self) private var repository
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav
    @State private var loader = Loader<GenrePage>()

    var body: some View {
        let hue = hueOf(name)
        let color = Color.hsv(hue, 0.55, 0.62)
        DetailLoadView(loader) { page in
            ScrollView {
                VStack(alignment: .leading, spacing: 50) {
                    HStack(alignment: .center, spacing: 60) {
                        Group {
                            if page.covers.isEmpty {
                                ColorTile(color: color, symbol: genreIconName(name))
                            } else {
                                Mosaic(page.covers, seed: name, shape: .square)
                            }
                        }
                        .frame(width: 300, height: 300)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .coverShadow(radius: 40, opacity: 0.6)
                        VStack(alignment: .leading, spacing: 0) {
                            DetailHeading(overline: String(localized: "Genre"), title: name, meta: page.meta)
                            Spacer().frame(height: 34)
                            PlayButtons(playLabel: String(localized: "Lancer le mix")) {
                                playMix()
                            } onShuffle: {
                                player.play(page.tracks, shuffle: true)
                            }
                        }
                        .focusSection()
                    }
                    .padding(.top, 20)
                    Shelf(String(localized: "Artistes"), items: page.artists) { ArtistCard(artist: $0, library: page.libraryId, width: 220) }
                    if !page.albums.isEmpty {
                        VStack(alignment: .leading, spacing: 30) {
                            ShelfHeader(String(localized: "Albums"), detail: String(page.albums.count))
                            CardGrid(items: page.albums.sortedFor(.year), columns: 6) { AlbumCard(album: $0, width: 230) }
                        }
                        .focusSection()
                    }
                }
                .padding(.bottom, 60)
            }
            .scrollClipDisabled()
        }
        .background { CoverBackdrop(path: nil, seed: name, tint: color) }
        .load(loader, id: name) { try await load() }
    }

    /// Le mix du genre (un tirage parmi ses titres, renouvelé chaque jour).
    private func playMix() {
        Task {
            do {
                let tracks = try await repository.mix(kind: "genre", genre: name)
                if !tracks.isEmpty { player.play(tracks) }
            } catch {
                if !error.isCancellation { nav.show(error.readable) }
            }
        }
    }

    private func load() async throws -> GenrePage {
        let name = name
        async let genres = (try? await repository.genres()) ?? []
        async let albums = repository.albums()
        async let artists = repository.artists()
        async let tracks = repository.genreTracks(name)
        let own = try await albums.filter { !$0.participation && $0.genre?.caseInsensitiveCompare(name) == .orderedSame }
        let allArtists = try await artists
        let byId = Dictionary(allArtists.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let byName = Dictionary(allArtists.map { ($0.name.lowercased(), $0) }, uniquingKeysWith: { a, _ in a })
        // Les artistes par nombre d'albums du genre (à égalité, dans l'ordre des albums)
        var order: [String] = []
        var groups: [String: [Album]] = [:]
        for a in own {
            let key = a.artistId ?? a.artist.lowercased()
            if groups[key] == nil { order.append(key) }
            groups[key, default: []].append(a)
        }
        var seen = Set<String>()
        let ranked = order.sortedByKey(by: >) { groups[$0]?.count ?? 0 }
            .compactMap { key in byId[key] ?? groups[key]?.first.flatMap { byName[$0.artist.lowercased()] } }
            .filter { seen.insert($0.id).inserted }
        return GenrePage(
            libraryId: try await repository.libraryId(),
            genre: await genres.first { $0.name.caseInsensitiveCompare(name) == .orderedSame },
            albums: own,
            artists: ranked,
            tracks: try await tracks
        )
    }
}
