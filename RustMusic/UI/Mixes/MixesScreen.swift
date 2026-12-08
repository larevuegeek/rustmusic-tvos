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
/// décennie, en rangées. Chaque carte montre son tirage du jour ; elle s'ouvre sur sa page
/// (titres, lecture, nouveau tirage), et l'appui long ouvre son menu.
struct MixesScreen: View {
    @Environment(Repository.self) private var repository
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav

    @State private var page = Loader<MixesPage>()
    /// Chaque « Nouveaux tirages » fait relire toutes les cartes.
    @State private var round = 0
    /// Le tirage de chaque mix (`Mix.key`), tel que montré sur sa carte et lu par son menu.
    @State private var draws: [String: MixDraw] = [:]
    /// Le mix à supprimer, après confirmation.
    @State private var deleting: Mix?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                HStack(alignment: .firstTextBaseline, spacing: 24) {
                    ScreenTitle(String(localized: "Mix", comment: "Titre de l'onglet des mix (sélections musicales)"))
                    Spacer()
                    GhostButton(String(localized: "Créer un mix"), icon: "plus") { nav.open(.mixEditor(id: nil)) }
                    GhostButton(String(localized: "Nouveaux tirages"), icon: "arrow.clockwise") {
                        repository.forgetMixes()
                        draws.removeAll()
                        round += 1
                        nav.show(String(localized: "Nouveaux tirages", comment: "Message : tous les mix ont été tirés à nouveau"))
                    }
                }
                .focusSection()
                LoadView(page) { page in
                    VStack(alignment: .leading, spacing: 40) {
                        Shelf(
                            String(localized: "Pour vous", comment: "Section des mix proposés à l'utilisateur"),
                            detail: String(localized: "Renouvelés chaque jour"),
                            items: page.forYou + (page.shuffle.map { [$0] } ?? [])
                        ) { cell($0) }
                        Shelf(String(localized: "Vos mix"), detail: String(localized: "Tirés chaque jour dans vos ingrédients"), items: page.yours) { cell($0) }
                        Shelf(String(localized: "Par genre"), items: page.genres) { cell($0) }
                        Shelf(String(localized: "Au fil des décennies"), items: page.decades) { cell($0) }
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
        // À chaque retour sur l'onglet et à chaque changement de playlists : vos mix modifiés
        // entre-temps ont un nouveau tirage
        .task(id: repository.playlistsVersion) { await redrawYours() }
        .alert(
            "Supprimer « \(deleting?.title ?? "") » ?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { mix in
            Button("Supprimer", role: .destructive) { delete(mix) }
            Button("Annuler", role: .cancel) {}
        } message: { _ in
            Text("Le mix et ses ingrédients seront supprimés. Les playlists gardées depuis ce mix restent.")
        }
    }

    /// Une carte, qui tire son mix à l'apparition (une fois par tirage), et son menu.
    private func cell(_ mix: Mix) -> some View {
        MixCell(mix: mix, draw: draws[mix.key], round: round) { draws[mix.key] = $0 }
            .contextMenu { menu(mix) }
    }

    /// Le menu d'un mix : lire, nouveau tirage, garder en playlist ; vos mix : modifier, supprimer.
    @ViewBuilder
    private func menu(_ mix: Mix) -> some View {
        let tracks = draws[mix.key]?.tracks ?? []
        Button("Lecture", systemImage: "play.fill") { play(mix) }
        Button(String(localized: "Nouveau tirage", comment: "Action : tirer à nouveau les titres du mix"), systemImage: "arrow.clockwise") { redraw(mix) }
        if !tracks.isEmpty {
            Button(String(localized: "Garder en playlist", comment: "Action : enregistrer le tirage actuel du mix dans une nouvelle playlist"), systemImage: Glyphs.addToPlaylist) {
                Task { await keepMix(title: mix.title, tracks: tracks, repository: repository, nav: nav) }
            }
        }
        if let id = mix.playlist {
            Button(String(localized: "Modifier le mix"), systemImage: "slider.horizontal.3") { nav.open(.mixEditor(id: id)) }
            Button(String(localized: "Supprimer le mix"), systemImage: "trash", role: .destructive) { deleting = mix }
        }
    }

    private func play(_ mix: Mix) {
        if let draw = draws[mix.key]?.tracks, !draw.isEmpty {
            player.play(draw)
        } else {
            Task { await playMix(mix, repository: repository, player: player, nav: nav) }
        }
    }

    private func redraw(_ mix: Mix) {
        Task {
            do {
                let tracks = try await repository.mix(kind: mix.kind, genre: mix.genre, decade: mix.decade, fresh: true, playlist: mix.playlist)
                draws[mix.key] = MixDraw(tracks)
                nav.show(String(localized: "Nouveau tirage pour « \(mix.title) »", comment: "Message : le mix %@ a été tiré à nouveau"))
            } catch {
                if !error.isCancellation { nav.show(error.readable) }
            }
        }
    }

    private func delete(_ mix: Mix) {
        guard let id = mix.playlist else { return }
        Task {
            do {
                try await repository.deletePlaylist(id)
                draws[mix.key] = nil
                nav.show(String(localized: "Mix supprimé"))
            } catch {
                if !error.isCancellation { nav.show(error.readable) }
            }
        }
    }

    /// Un de vos mix modifié dans l'éditeur : le dépôt a oublié son tirage, mais la carte garderait
    /// l'ancien. On relit le tirage de vos mix déjà tirés, sans vider les cartes ; le dépôt rend
    /// aussitôt ceux qui n'ont pas changé.
    private func redrawYours() async {
        let started = round
        for mix in page.value?.yours ?? [] where draws[mix.key] != nil {
            guard let tracks = try? await repository.mix(kind: mix.kind, playlist: mix.playlist) else { continue }
            // « Nouveaux tirages » entre-temps : les cartes retirent d'elles-mêmes
            guard !Task.isCancelled, round == started else { return }
            draws[mix.key] = MixDraw(tracks)
        }
    }
}

/// Ce qui relance le tirage d'une carte : un nouveau tour, ou un tirage oublié.
private struct DrawRequest: Hashable {
    var round: Int
    var missing: Bool
}

/// Une carte de mix qui tire son mix à l'apparition.
private struct MixCell: View {
    var mix: Mix
    var draw: MixDraw?
    var round: Int
    var onDraw: (MixDraw) -> Void
    @Environment(Repository.self) private var repository

    var body: some View {
        MixCard(mix: mix, showsDraw: true, draw: draw)
            .task(id: DrawRequest(round: round, missing: draw == nil)) {
                guard draw == nil else { return }
                // Échec : la carte reste « Tirage en cours… » et réessaie à sa prochaine apparition
                if let tracks = try? await repository.mix(kind: mix.kind, genre: mix.genre, decade: mix.decade, playlist: mix.playlist),
                   !Task.isCancelled {
                    onDraw(MixDraw(tracks))
                }
            }
    }
}
