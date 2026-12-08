import SwiftUI

// Le tirage d'un mix et ce qu'on en dit sous sa carte (pochettes, artistes principaux, compte et
// durée), et ce qu'on en fait depuis le menu : le garder en playlist.

/// Ce qu'on dit d'un tirage sous sa carte : pochettes, artistes principaux, compte et durée.
nonisolated struct MixPreview: Hashable, Sendable {
    var covers: [String]
    var artists: String
    var meta: String
}

nonisolated func mixPreview(_ tracks: [Track]) -> MixPreview {
    let covers = Array(tracks.compactMap(\.thumbnailPath).uniqued().prefix(4))
    var counts: [String: Int] = [:]
    for t in tracks {
        guard let a = t.artist, !a.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
        counts[a, default: 0] += 1
    }
    // Le plus présent d'abord, puis par ordre alphabétique
    let head = counts.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }
    let names = head.prefix(3).map(\.key).joined(separator: ", ")
    let artists = head.count > 3 ? String(localized: "\(names) et d'autres", comment: "Les trois artistes principaux d'un mix (%@, séparés par des virgules), puis d'autres") : names
    let meta = "\(String(localized: "\(tracks.count) titres")) · \(formatLongDuration(tracks.reduce(0) { $0 + ($1.duration ?? 0) }))"
    return MixPreview(covers: covers, artists: artists, meta: meta)
}

/// Le tirage d'un mix et ce qu'on en dit sous sa carte : calculé une fois à son arrivée, pas à
/// chaque `body` de chaque carte.
nonisolated struct MixDraw: Sendable {
    var tracks: [Track]
    /// nil : un tirage vide (« Pas assez de titres »).
    var preview: MixPreview?

    init(_ tracks: [Track]) {
        self.tracks = tracks
        preview = tracks.isEmpty ? nil : mixPreview(tracks)
    }
}

/// Le jour d'un tirage gardé en playlist : « 5 déc. 2026 » en français, comme Android ; ailleurs,
/// l'ordre et les abréviations de la langue de l'appareil (« Dec 5, 2026 »).
nonisolated func mixKeptDay(_ date: Date, locale: Locale = .autoupdatingCurrent) -> String {
    let f = DateFormatter()
    f.locale = locale
    f.setLocalizedDateFormatFromTemplate("dMMMyyyy")
    return f.string(from: date)
}

/// Garde un tirage dans une nouvelle playlist « Nom · 5 déc. 2026 », et le dit.
@MainActor
func keepMix(title: String, tracks: [Track], repository: Repository, nav: Navigator) async {
    let name = "\(title) · \(mixKeptDay(Date()))"
    do {
        // Sans identifiant dans la réponse, la playlist existe quand même : on la retrouve par son nom
        let created = try await repository.createPlaylist(name: name)
        let found = created == nil ? try await repository.playlists().last { $0.name == name }?.id : nil
        guard let id = created ?? found else { throw ApiError.invalid(String(localized: "Playlist non créée")) }
        try await repository.addToPlaylist(id, tracks: tracks)
        nav.show(String(localized: "\(tracks.count) titres gardés dans « \(name) »", comment: "Message : %lld titres du mix enregistrés dans la playlist %@"))
    } catch {
        if !error.isCancellation { nav.show(error.readable) }
    }
}
