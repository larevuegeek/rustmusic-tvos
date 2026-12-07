import SwiftUI

/// Tout ce que montre l'accueil, lu d'un coup.
nonisolated struct HomeData: Sendable {
    var recent: [RecentFile]
    var mixes: [Mix]
    var genres: [GenreMix]
    var genreCovers: [String: [String]]
    /// Pochette de chaque écoute récente (celle de son album si le fichier n'en a pas).
    var recentCovers: [String: String]
    var pins: [LibraryPin]
    var recentlyAdded: [Album]
    var playlists: [Playlist]
    var covers: [String: [String]]
    var libraryId: Int64
}

nonisolated extension HomeData {
    /// L'accueil assemblé à partir de ce que le serveur a rendu (logique pure) : les écoutes sans
    /// doublon (20 au plus) et leurs pochettes, les mix du jour, les dix genres les plus fournis,
    /// les 24 derniers albums ajoutés, les playlists épinglées d'abord.
    init(
        libraryId: Int64, recent allRecent: [RecentFile], genres: [GenreMix], pins: [LibraryPin], albums all: [Album],
        playlists: [Playlist], covers: [String: [String]], featured: [Mix]
    ) {
        var seen = Set<String>()
        let recent = Array(allRecent.filter { seen.insert($0.path).inserted }.prefix(20))
        let topGenres = Array(genres.filter { $0.tracks > 0 }.sortedByKey(by: >) { $0.tracks }.prefix(10))

        // La pochette d'une écoute sans la sienne : celle de son album (même titre et même artiste,
        // sinon même titre seulement)
        func same(_ a: String?, _ b: String?) -> Bool {
            guard let a, let b else { return false }
            return a.caseInsensitiveCompare(b) == .orderedSame
        }
        let covered = all.filter { $0.cover != nil }
        var recentCovers: [String: String] = [:]
        for r in recent {
            recentCovers[r.path] = r.thumbnailPath
                ?? covered.first { same($0.title, r.album) && (r.artist == nil || same($0.artist, r.artist)) }?.cover
                ?? covered.first { same($0.title, r.album) }?.cover
        }

        self.init(
            recent: recent,
            mixes: featured + dailyGenreMixes(genreMixes(genres: genres, albums: all)),
            genres: topGenres,
            genreCovers: Dictionary(topGenres.map { ($0.name, RustMusic.genreCovers(albums: all, genre: $0.name, count: 3)) }, uniquingKeysWith: { a, _ in a }),
            recentCovers: recentCovers,
            pins: pins,
            recentlyAdded: all.recentlyAdded(limit: 24),
            // Les épinglées d'abord (« Épingler à l'accueil »), puis les autres, comme sur le bureau
            playlists: playlists.filter(\.pinned) + playlists.filter { !$0.pinned },
            covers: covers,
            libraryId: libraryId
        )
    }

    /// Le même assemblage, hors du fil principal : il parcourt toute la bibliothèque (des milliers
    /// d'albums pour les genres, les pochettes et les ajouts récents).
    @concurrent
    static func assemble(
        libraryId: Int64, recent: [RecentFile], genres: [GenreMix], pins: [LibraryPin], albums: [Album],
        playlists: [Playlist], covers: [String: [String]], featured: [Mix]
    ) async -> HomeData {
        HomeData(
            libraryId: libraryId, recent: recent, genres: genres, pins: pins, albums: albums,
            playlists: playlists, covers: covers, featured: featured
        )
    }
}

/// Tout ce que montre l'accueil, lu en parallèle. Chaque partie peut manquer (sa section reste
/// vide, les écoutes viennent du cache hors ligne) ; seule la bibliothèque active est indispensable.
func loadHome(_ repo: Repository) async throws -> HomeData {
    let libraryId = try await repo.libraryId()
    async let recent = repo.recent()
    async let genres = repo.mixGenres()
    async let pins = repo.pins()
    async let albums = (try? await repo.albums()) ?? []
    async let playlists = (try? await repo.playlists()) ?? []
    async let covers = repo.collectionCovers()
    async let featured = repo.featuredMixes()
    return await HomeData.assemble(
        libraryId: libraryId, recent: try await recent, genres: await genres, pins: await pins, albums: await albums,
        playlists: await playlists, covers: await covers, featured: await featured
    )
}

/// « Bonjour », « Bon après-midi » ou « Bonsoir », selon l'heure, suivi du prénom du profil s'il
/// y en a un (« Bonjour, Camille ») : une phrase entière par moment de la journée.
func greeting(_ name: String?, _ date: Date = Date()) -> String {
    switch Calendar.current.component(.hour, from: date) {
    case 5...11:
        name.map { String(localized: "Bonjour, \($0)", comment: "Salutation du matin (5 h – 11 h) ; %@ : le nom du profil") }
            ?? String(localized: "Bonjour", comment: "Salutation du matin (5 h – 11 h), titre de l'accueil")
    case 12...17:
        name.map { String(localized: "Bon après-midi, \($0)", comment: "Salutation de l'après-midi (12 h – 17 h) ; %@ : le nom du profil") }
            ?? String(localized: "Bon après-midi", comment: "Salutation de l'après-midi (12 h – 17 h), titre de l'accueil")
    default:
        name.map { String(localized: "Bonsoir, \($0)", comment: "Salutation du soir et de la nuit ; %@ : le nom du profil") }
            ?? String(localized: "Bonsoir", comment: "Salutation du soir et de la nuit, titre de l'accueil")
    }
}

