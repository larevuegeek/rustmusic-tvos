import SwiftUI

/// Une page d'album chargée, avec ce que l'affichage en tire : calculé une fois au chargement,
/// pas à chaque rendu.
struct AlbumPage {
    var album: Album
    var tracks: [Track]
    var more: [Album]
    var similar: [Album]
    /// Les titres par disque.
    var discs: [AlbumDisc]
    /// « Rock · 12 titres · 48 min · 1,2 Go »
    var meta: String
    var release: AlbumRelease

    init(album: Album, tracks: [Track], more: [Album], similar: [Album]) {
        self.album = album
        self.tracks = tracks
        self.more = more
        self.similar = similar
        discs = albumDiscs(tracks)
        meta = [album.genre, tracksMeta(tracks)].compactMap { $0 }.joined(separator: " · ")
        release = AlbumRelease(tracks: tracks)
    }
}

/// Les titres d'un disque : son numéro et la position de ses titres dans la liste de l'album.
nonisolated struct AlbumDisc: Identifiable, Equatable, Sendable {
    var id: Int
    var indices: [Int]
}

/// Les titres par disque, les disques dans l'ordre de leur première apparition.
nonisolated func albumDiscs(_ tracks: [Track]) -> [AlbumDisc] {
    var order: [Int] = []
    var byDisc: [Int: [Int]] = [:]
    for (i, t) in tracks.enumerated() {
        if byDisc[t.discNumber] == nil { order.append(t.discNumber) }
        byDisc[t.discNumber, default: []].append(i)
    }
    return order.map { AlbumDisc(id: $0, indices: byDisc[$0] ?? []) }
}

/// L'album : pochette, titre, artiste, chiffres et boutons à gauche ; titres (par disque), puis
/// les autres albums de l'artiste et des albums du même genre, à droite.
struct AlbumScreen: View {
    var library: Int64
    var id: String

    @Environment(Repository.self) private var repository
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav
    @State private var loader = Loader<AlbumPage>()

    var body: some View {
        let album = loader.value?.album
        DetailLoadView(loader) { page in
            DetailPane {
                header(page)
            } content: {
                tracks(page)
                VStack(alignment: .leading, spacing: 30) {
                    Shelf(String(localized: "Du même artiste"), items: page.more) { AlbumCard(album: $0, width: 220, showArtist: false) }
                    Shelf(String(localized: "Dans le même genre"), items: page.similar) { AlbumCard(album: $0, width: 220) }
                }
                .padding(.top, 50)
            }
        }
        .background { CoverBackdrop(path: album?.cover, seed: album?.title ?? id) }
        .load(loader, id: id, library: false) { try await load() }
    }

    private func header(_ page: AlbumPage) -> some View {
        let a = page.album
        let overline = dotJoined(a.albumType == "album" ? String(localized: "Album") : a.albumType.capitalized, a.year.map(String.init))
        return VStack(alignment: .leading, spacing: 0) {
            Artwork(a.cover, seed: a.title, shape: .rounded(18), full: true)
                .frame(width: 420, height: 420)
                .coverShadow(radius: 40, opacity: 0.6)
            Spacer().frame(height: 40)
            DetailHeading(
                overline: overline, title: a.title, subtitle: a.artist.nonBlank,
                onSubtitle: a.artistId.map { artist in { nav.open(.artist(library: library, id: artist)) } },
                meta: page.meta
            )
            if a.quality?.hiRes == true {
                QualityBadge(a.quality, onDark: true).padding(.top, 14)
            }
            Spacer().frame(height: 36)
            PlayButtons {
                player.play(page.tracks)
            } onShuffle: {
                player.play(page.tracks, shuffle: true)
            }
        }
    }

    @ViewBuilder
    private func tracks(_ page: AlbumPage) -> some View {
        let multi = page.discs.count > 1
        ForEach(page.discs) { disc in
            if multi { DiscHeader(number: disc.id) }
            ForEach(disc.indices, id: \.self) { i in
                let t = page.tracks[i]
                TrackRow(track: t, leading: .number(t.trackNumber)) { player.play(page.tracks, startIndex: i) }
            }
        }
        // Sortie, label et copyright, discrets sous les titres
        ForEach(page.release.lines(year: page.album.year), id: \.self) { line in
            Text(line)
                .rmStyle(.bodySmall)
                .foregroundStyle(Color.white.opacity(0.4))
                .padding(.leading, 26)
        }
        .padding(.top, 8)
    }

    private func load() async throws -> AlbumPage {
        let (album, tracks) = try await repository.album(library: library, id: id)
        async let more = moreAlbums(album)
        async let similar = similarAlbums(album)
        return AlbumPage(album: album, tracks: tracks, more: await more, similar: await similar)
    }

    /// Les autres albums de l'artiste (sans ses participations), du plus récent au plus ancien.
    private func moreAlbums(_ album: Album) async -> [Album] {
        guard let artistId = album.artistId else { return [] }
        let list = (try? await repository.client.artistAlbums(library: library, id: artistId).data) ?? []
        return list.filter { $0.id != album.id && !$0.participation }.sortedByKey(by: >) { $0.year ?? 0 }
    }

    /// Albums du même genre, d'autres artistes : un tirage stable pour cet album, dans sa
    /// bibliothèque (celle de la liste en cache si c'est l'active).
    private func similarAlbums(_ album: Album) async -> [Album] {
        guard let genre = album.genre else { return [] }
        let pool: [Album]
        do {
            if try await repository.libraryId() == library {
                pool = try await repository.albums()
            } else {
                pool = try await repository.client.albums(library: library).unwrap()
            }
        } catch {
            return []
        }
        var rng = SeededRandom(seed: UInt64(bitPattern: Int64(javaHashCode(album.id))))
        let picked = pool
            .filter { $0.genre == genre && $0.id != album.id && $0.artistId != album.artistId && !$0.participation }
            .shuffled(using: &rng)
            .sortedByKey { $0.cover == nil ? 1 : 0 } // les pochettes d'abord
        return Array(picked.prefix(12))
    }
}
