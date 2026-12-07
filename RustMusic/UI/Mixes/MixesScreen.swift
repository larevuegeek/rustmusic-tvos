import SwiftUI

/// Lance un mix (son tirage gardé, s'il existe).
func playMix(_ mix: Mix, repository: Repository, player: Player, nav: Navigator) async {
    do {
        let tracks = try await repository.mix(kind: mix.kind, genre: mix.genre, decade: mix.decade, playlist: mix.playlist)
        if tracks.isEmpty { nav.show(String(localized: "Ce mix est vide pour l'instant")) } else { player.play(tracks) }
    } catch {
        if !error.isCancellation { nav.show(error.readable) }
    }
}

nonisolated extension Playlist {
    /// Un de vos mix, en tuile.
    func toMix() -> Mix {
        Mix(kind: "perso", title: name, subtitle: String(localized: "Tiré chaque jour parmi \(trackCount) titres", comment: "Sous-titre d'un de vos mix ; %lld : le nombre de titres qui suivent ses ingrédients"),
            tag: String(localized: "VOTRE MIX", comment: "Étiquette en capitales d'un mix créé par l'utilisateur"), hue: hueOf(name), playlist: id)
    }
}

/// Les sections de l'onglet Mix.
nonisolated struct MixesPage: Sendable {
    var forYou: [Mix]
    var shuffle: Mix?
    var yours: [Mix]
    var genres: [Mix]
    var decades: [Mix]

    /// Les mix du jour, les deux fixes et vos mix rangés comme sur le bureau. L'onglet dit
    /// « QUALITÉ STUDIO » là où l'accueil dit « 24 BIT + ».
    init(genres: [GenreMix], albums: [Album], customs: [Playlist]) {
        let byGenre = genreMixes(genres: genres, albums: albums)
        let daily = dailyGenreMixes(byGenre).map { m -> Mix in var m = m; m.tag = String(localized: "MIX DU JOUR", comment: "Étiquette en capitales d'un mix renouvelé chaque jour"); return m }
        var hiRes = fixedMixes[1]
        hiRes.tag = String(localized: "QUALITÉ STUDIO", comment: "Étiquette en capitales du mix Hi-Res (24 bits et plus)")
        forYou = daily + [fixedMixes[0], hiRes]
        shuffle = fixedMixes[2]
        yours = customs.map { $0.toMix() }
        self.genres = byGenre.filter { g in !daily.contains { $0.genre == g.genre } }
        decades = decadeMixes(albums: albums)
    }

    /// La même page, rangée hors du fil principal : les mix de genre et de décennie parcourent
    /// toute la bibliothèque (des milliers d'albums).
    @concurrent
    static func build(genres: [GenreMix], albums: [Album], customs: [Playlist]) async -> MixesPage {
        MixesPage(genres: genres, albums: albums, customs: customs)
    }
}

/// Onglet Mix, comme sur le bureau : pour vous (renouvelés chaque jour), vos mix, par genre, par
/// décennie, en rangées. Un mix s'ouvre sur sa page (titres, lecture, nouveau tirage).
struct MixesScreen: View {
    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav

    @State private var page = Loader<MixesPage>()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                HStack(alignment: .firstTextBaseline) {
                    ScreenTitle(String(localized: "Mix", comment: "Titre de l'onglet des mix (sélections musicales)"))
                    Spacer()
                    GhostButton(String(localized: "Nouveaux tirages"), icon: "arrow.clockwise") {
                        repository.forgetMixes()
                        page.reload(silent: true)
                        nav.show(String(localized: "Nouveaux tirages", comment: "Message : tous les mix ont été tirés à nouveau"))
                    }
                }
                LoadView(page) { page in
                    VStack(alignment: .leading, spacing: 40) {
                        Shelf(
                            String(localized: "Pour vous", comment: "Section des mix proposés à l'utilisateur"),
                            detail: String(localized: "Renouvelés chaque jour"),
                            items: page.forYou + (page.shuffle.map { [$0] } ?? [])
                        ) { MixCard(mix: $0) }
                        Shelf(String(localized: "Vos mix"), detail: String(localized: "Tirés chaque jour dans vos ingrédients"), items: page.yours) { MixCard(mix: $0) }
                        Shelf(String(localized: "Par genre"), items: page.genres) { MixCard(mix: $0) }
                        Shelf(String(localized: "Au fil des décennies"), items: page.decades) { MixCard(mix: $0) }
                    }
                }
            }
            .padding(.bottom, 60)
        }
        .scrollClipDisabled()
        // Un mix créé, modifié ou supprimé relit la page
        .load(page, version: repository.playlistsVersion) {
            async let customs = (try? await repository.customMixes()) ?? []
            async let genres = repository.mixGenres()
            let albums = (try? await repository.albums()) ?? []
            return await MixesPage.build(genres: await genres, albums: albums, customs: await customs)
        }
    }
}
