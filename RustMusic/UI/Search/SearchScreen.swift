import SwiftUI

private enum SearchFilter: CaseIterable {
    case all, tracks, albums, artists

    var label: String {
        switch self {
        case .all: String(localized: "Tout", comment: "Filtre de recherche : tous les types de résultats")
        case .tracks: String(localized: "Morceaux")
        case .albums: String(localized: "Albums")
        case .artists: String(localized: "Artistes")
        }
    }

    var type: String? {
        switch self {
        case .all: nil
        case .tracks: "track"
        case .albums: "album"
        case .artists: "artist"
        }
    }
}

/// Les résultats d'une recherche, avec la saisie qui les a donnés.
private struct SearchFound {
    var query: String
    var results: [SearchResult]
    /// Les morceaux trouvés, en fiches complètes : mêmes lignes que la Bibliothèque (qualité, année).
    var trackOf: [String: Track]
}

/// L'échec d'une recherche, pour la saisie qui l'a lancée.
private struct SearchFailure {
    var query: String
    var message: String
}

/// L'onglet Rechercher (rôle `.search`) : le clavier de la télé en haut ; sans recherche, les
/// recherches récentes puis les genres à parcourir ; sinon le meilleur résultat, puis les rangées
/// d'artistes et d'albums et la liste des morceaux, ou un seul type avec les pastilles de filtre.
struct SearchScreen: View {
    @Environment(Repository.self) private var repository
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav
    @Environment(SessionStore.self) private var store

    @State private var filter = SearchFilter.all
    /// Les derniers résultats : ceux d'une saisie précédente restent affichés pendant que la
    /// nouvelle est cherchée.
    @State private var found: SearchFound?
    @State private var failure: SearchFailure?
    @State private var genres = Loader<[Genre]>()
    @State private var history = SearchHistory()

    @State private var query = ""
    private var trimmed: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 40) {
                content
            }
            .padding(.bottom, 60)
        }
        .scrollClipDisabled()
        .searchable(text: $query, prompt: "Artistes, albums, morceaux…")
        // Une saisie validée au clavier entre dans l'historique
        .onSubmit(of: .search) {
            if trimmed.count >= 2 { remember(.query(trimmed)) }
        }
        .load(genres) { Array(try await repository.genres().sortedByKey(by: >) { $0.totalTracks }.prefix(24)) }
        .task(id: trimmed) { await search(trimmed) }
    }

    @ViewBuilder
    private var content: some View {
        // Lus une fois : l'état peut changer pendant la construction
        let q = trimmed
        let found = found
        let shown = found?.results.filter { filter.type == nil || $0.type == filter.type } ?? []
        if q.count < 2 {
            idle
        } else if let failure, failure.query == q {
            EmptyState(String(localized: "Recherche impossible"), message: failure.message, icon: "exclamationmark.magnifyingglass")
        } else if let found {
            if found.query == q || !shown.isEmpty {
                SortPills(options: SearchFilter.allCases, selection: $filter, label: \.label)
            }
            if !shown.isEmpty {
                results(shown, found: found)
            } else if found.query == q {
                // « Aucun résultat » seulement pour la saisie affichée, pas pendant qu'on la cherche
                EmptyState(String(localized: "Aucun résultat"), message: String(localized: "Rien ne correspond à « \(q) ».", comment: "%@ : la recherche saisie"), icon: "magnifyingglass")
            } else {
                CenteredProgress()
            }
        } else {
            CenteredProgress()
        }
    }

    /// Sans recherche : les recherches récentes, puis les genres.
    @ViewBuilder
    private var idle: some View {
        let recent = history.entries(profil: profil)
        if !recent.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    ShelfHeader(String(localized: "Recherches récentes"))
                    Spacer()
                    TextAction(String(localized: "Effacer", comment: "Vider l'historique des recherches")) {
                        withAnimation(.snappy) { history.clear(profil: profil) }
                    }
                }
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 40) {
                        ForEach(recent.prefix(12)) { entry in
                            SearchHistoryCard(entry: entry) {
                                pick(entry)
                            } onRemove: {
                                withAnimation(.snappy) { history.remove(entry, profil: profil) }
                            }
                        }
                    }
                    .padding(.vertical, 34)
                }
                .scrollClipDisabled()
            }
            .focusSection()
        }
        VStack(alignment: .leading, spacing: 30) {
            ShelfHeader(String(localized: "Parcourir par genre"))
            LoadView(genres) { list in
                CardGrid(items: list, columns: 6) { g in
                    GenreCard(name: g.name, covers: Array(g.covers.prefix(4)), tracks: g.totalTracks, width: 230)
                }
                .focusSection()
            }
        }
    }

    @ViewBuilder
    private func results(_ shown: [SearchResult], found: SearchFound) -> some View {
        let items = shown.map(SearchItem.init)
        if filter == .all {
            let top = searchTopResult(shown, query: found.query)
            SearchTopResult(result: top) {
                open(top, trackOf: found.trackOf)
            } onPlay: {
                remember(.result(top))
                play(top, trackOf: found.trackOf)
            }
            let rest = items.filter { $0.result != top }
            Shelf(String(localized: "Artistes"), items: rest.filter { $0.result.type == "artist" }) { item in
                SearchResultCard(result: item.result) { open(item.result, trackOf: found.trackOf) }
            }
            Shelf(String(localized: "Albums"), items: rest.filter { $0.result.type == "album" }) { item in
                SearchResultCard(result: item.result) { open(item.result, trackOf: found.trackOf) }
            }
            trackList(rest.filter { $0.result.type == "track" }.map(\.result), trackOf: found.trackOf, titled: true)
        } else if filter == .tracks {
            trackList(shown, trackOf: found.trackOf, titled: false)
        } else {
            CardGrid(items: items, columns: 6) { item in
                SearchResultCard(result: item.result, width: 230) { open(item.result, trackOf: found.trackOf) }
            }
            .focusSection()
        }
    }

    /// Les morceaux trouvés, en lignes de la Bibliothèque : en choisir un lance la lecture de la
    /// liste à partir de lui.
    @ViewBuilder
    private func trackList(_ list: [SearchResult], trackOf: [String: Track], titled: Bool) -> some View {
        let rows = list.compactMap { r in r.path.flatMap { trackOf[$0] }.map { (result: r, track: $0) } }
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 20) {
                if titled { ShelfHeader(String(localized: "Morceaux")) }
                VStack(spacing: 4) {
                    let playable = rows.map(\.track)
                    ForEach(Array(rows.enumerated()), id: \.element.result.rowKey) { i, row in
                        TrackRow(track: row.track, leading: .cover, showAlbum: true) {
                            remember(.result(row.result))
                            player.play(playable, startIndex: i)
                        }
                    }
                }
            }
            .focusSection()
        }
    }

    // MARK: Recherche

    /// Une frappe relance la tâche (`task(id:)`) et annule la recherche en cours : l'annulation
    /// n'est jamais montrée comme une erreur ni suivie d'une écriture. De retour sur l'onglet (la
    /// tâche repart à l'apparition), une saisie déjà cherchée n'est pas redemandée.
    private func search(_ q: String) async {
        if q.count < 2 {
            found = nil
            failure = nil
            return
        }
        if found?.query == q { return }
        try? await Task.sleep(for: .milliseconds(280))
        if Task.isCancelled { return }
        do {
            let r = try await repository.search(q)
            let kept = searchWithArtistArt(r.filter { ["track", "album", "artist"].contains($0.type) })
            let paths = kept.filter { $0.type == "track" }.compactMap(\.path)
            let tracks = (try? await repository.tracksByPaths(paths)) ?? []
            // Par sûreté : une réponse d'une ancienne saisie n'écrase jamais la nouvelle
            guard !Task.isCancelled, trimmed == q else { return }
            found = SearchFound(query: q, results: kept, trackOf: Dictionary(tracks.map { ($0.path, $0) }, uniquingKeysWith: { a, _ in a }))
            failure = nil
        } catch {
            guard !Task.isCancelled, !error.isCancellation, trimmed == q else { return }
            failure = SearchFailure(query: q, message: error.readable)
        }
    }

    // MARK: Historique

    private var profil: Int64? { store.scope.profilId }

    private func remember(_ entry: SearchHistoryEntry) {
        history.add(entry, profil: profil)
    }

    /// Une recherche récente choisie : la saisie est reprise, le résultat rouvert (et remonte).
    private func pick(_ entry: SearchHistoryEntry) {
        if let r = entry.result {
            open(r, trackOf: [:])
        } else if let q = entry.query {
            query = q
            remember(entry)
        }
    }

    private func open(_ r: SearchResult, trackOf: [String: Track]) {
        remember(.result(r))
        let lib = r.libraryId
        switch r.type {
        case "album": if let lib { nav.open(.album(library: lib, id: r.id)) }
        case "artist": if let lib { nav.open(.artist(library: lib, id: r.id)) }
        case "track":
            if let path = r.path, let t = trackOf[path] {
                player.play([t])
                return
            }
            Task {
                do {
                    let t: Track?
                    if let lib { t = try await repository.track(library: lib, id: r.id) } else {
                        t = try await repository.tracksByPaths([r.path].compactMap { $0 }).first
                    }
                    if let t { player.play([t]) }
                } catch {
                    if !error.isCancellation { nav.show(error.readable) }
                }
            }
        default: break
        }
    }

    private func play(_ r: SearchResult, trackOf: [String: Track]) {
        guard r.type != "track", let lib = r.libraryId else { open(r, trackOf: trackOf); return }
        Task {
            do {
                let tracks = r.type == "album"
                    ? try await repository.album(library: lib, id: r.id).1
                    : try await repository.artistPage(library: lib, id: r.id).topTracks
                if !tracks.isEmpty { player.play(tracks) }
            } catch {
                if !error.isCancellation { nav.show(error.readable) }
            }
        }
    }
}

// MARK: - Logique (testée dans BrowseScreensTests)

/// Le meilleur résultat : correspondance exacte, puis début d'un mot du nom (artiste > album >
/// morceau), sinon l'ordre du serveur. `shown` n'est jamais vide.
nonisolated func searchTopResult(_ shown: [SearchResult], query q: String) -> SearchResult {
    let rank = ["artist": 0, "album": 1, "track": 2]
    if let exact = shown.first(where: { $0.title.caseInsensitiveCompare(q) == .orderedSame }) { return exact }
    let starts = shown.filter { r in
        r.title.split(separator: " ").contains { $0.range(of: q, options: [.caseInsensitive, .anchored]) != nil }
    }
    return starts.min { (rank[$0.type] ?? 3) < (rank[$1.type] ?? 3) } ?? shown[0]
}

/// Le serveur ne renvoie pas d'image pour un artiste sans portrait : on lui prête la pochette
/// d'un de ses albums ou morceaux présents dans les résultats.
nonisolated func searchWithArtistArt(_ results: [SearchResult]) -> [SearchResult] {
    results.map { r in
        guard r.type == "artist", r.thumbnailPath == nil else { return r }
        var r = r
        r.thumbnailPath = results.first { o in
            o.type != "artist" && o.thumbnailPath != nil && o.subtitle?.range(of: r.title, options: .caseInsensitive) != nil
        }?.thumbnailPath
        return r
    }
}

// MARK: - Vues

private extension SearchResult {
    /// Un album et un artiste peuvent avoir le même identifiant : la clé tient compte du type.
    var rowKey: String { "\(type)-\(id)" }

    /// Le sous-titre, s'il dit quelque chose.
    var detail: String? { subtitle.flatMap { $0.trimmingCharacters(in: .whitespaces).isEmpty ? nil : $0 } }
}

/// Un résultat dans une rangée ou une grille (identifié par type et identifiant).
private struct SearchItem: Identifiable {
    var result: SearchResult
    var id: String { result.rowKey }
}

/// Le surtitre du meilleur résultat, avec son type : une phrase entière par type.
private func searchTopKicker(_ r: SearchResult) -> String {
    switch r.type {
    case "artist": String(localized: "MEILLEUR RÉSULTAT · ARTISTE", comment: "Surtitre en capitales du meilleur résultat de recherche, un artiste")
    case "album": String(localized: "MEILLEUR RÉSULTAT · ALBUM", comment: "Surtitre en capitales du meilleur résultat de recherche, un album")
    default: String(localized: "MEILLEUR RÉSULTAT · MORCEAU", comment: "Surtitre en capitales du meilleur résultat de recherche, un morceau")
    }
}

/// « Meilleur résultat » : le bandeau de « Reprendre l'écoute » (pochette floutée en fond), le
/// type en surtitre, Écouter et Ouvrir.
private struct SearchTopResult: View {
    var result: SearchResult
    var onOpen: () -> Void
    var onPlay: () -> Void

    @Environment(\.palette) private var rm

    var body: some View {
        let r = result
        HStack(alignment: .center, spacing: 50) {
            Group {
                if r.type == "artist" {
                    ArtistPortrait(r.thumbnailPath, name: r.title, rimTop: 0.26, shadow: 30, full: true)
                } else {
                    Artwork(r.thumbnailPath, seed: r.title, shape: .rounded(18), full: true, fallback: .icon(Glyphs.album))
                        .coverShadow(radius: 36, opacity: 0.6)
                }
            }
            .frame(width: 260, height: 260)
            VStack(alignment: .leading, spacing: 0) {
                Overline(searchTopKicker(r), tracking: 0.16).lineLimit(1)
                Spacer().frame(height: 14)
                Text(r.title)
                    .font(.rm(.text, size: 24, weight: .extraBold, relativeTo: .title))
                    .tracking(-0.03 * 24 * tvTextScale)
                    .foregroundStyle(rm.label)
                    .lineLimit(2)
                if let sub = r.detail {
                    Text(sub).rmStyle(.bodyLarge).foregroundStyle(rm.soft).lineLimit(1).padding(.top, 8)
                }
                Spacer().frame(height: 30)
                HStack(spacing: 30) {
                    PrimaryButton(String(localized: "Écouter", comment: "Bouton : lire le meilleur résultat de recherche"), icon: "play.fill", action: onPlay)
                    if r.type != "track" {
                        GhostButton(String(localized: "Ouvrir"), icon: r.type == "artist" ? "music.microphone" : Glyphs.album, action: onOpen)
                    }
                }
                .fixedSize()
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            CoverBackdrop(path: r.thumbnailPath, seed: r.title)
                .clipShape(RoundedRectangle(cornerRadius: 44, style: .continuous))
        }
        .overlay(RoundedRectangle(cornerRadius: 44, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1.5))
        // Sur toute la largeur du bandeau : ↓ depuis n'importe quel filtre (même « Tout », à
        // gauche des boutons) entre dans le bandeau au lieu de sauter aux albums
        .focusSection()
    }
}

/// Un album ou un artiste trouvé : pochette (ou portrait rond), nom, sous-titre.
private struct SearchResultCard: View {
    var result: SearchResult
    var width: CGFloat = 240
    var action: () -> Void

    var body: some View {
        let r = result
        let artist = r.type == "artist"
        PosterCard(title: r.title, subtitle: artist ? String(localized: "Artiste") : r.detail, width: width, round: artist) {
            if artist {
                ArtistPortrait(r.thumbnailPath, name: r.title)
            } else {
                Artwork(r.thumbnailPath, seed: r.title, shape: .square, fallback: .icon(Glyphs.album))
            }
        } action: {
            action()
        }
    }
}

/// Une recherche récente : le résultat ouvert (pochette ou portrait, nom, type) ou la saisie
/// (loupe). Le menu contextuel (appui long) la retire de l'historique.
private struct SearchHistoryCard: View {
    var entry: SearchHistoryEntry
    var action: () -> Void
    var onRemove: () -> Void

    @Environment(\.palette) private var rm

    var body: some View {
        let r = entry.result
        PosterCard(title: r?.title ?? entry.query ?? "", subtitle: subtitle, width: 200, round: r?.type == "artist") {
            if let r {
                if r.type == "artist" {
                    ArtistPortrait(r.thumbnailPath, name: r.title)
                } else {
                    Artwork(r.thumbnailPath, seed: r.title, shape: .square, fallback: .icon(r.type == "album" ? Glyphs.album : "music.note"))
                }
            } else {
                ZStack {
                    Color.white.opacity(0.07)
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 60, weight: .semibold))
                        .foregroundStyle(rm.secondary)
                }
            }
        } action: {
            action()
        }
        .contextMenu {
            Button(String(localized: "Retirer de l'historique"), systemImage: "xmark", role: .destructive, action: onRemove)
        }
    }

    /// Le type du résultat, suivi de son sous-titre (l'artiste) quand il en a un.
    private var subtitle: String? {
        guard let r = entry.result else { return String(localized: "Recherche", comment: "Recherche récente : une saisie (pas un résultat)") }
        let detail = r.detail
        switch r.type {
        case "artist": return String(localized: "Artiste")
        case "album": return detail.map { String(localized: "Album · \($0)", comment: "Recherche récente : un album, puis son artiste") } ?? String(localized: "Album")
        default: return detail.map { String(localized: "Morceau · \($0)", comment: "Recherche récente : un morceau, puis son artiste") } ?? String(localized: "Morceau")
        }
    }
}
