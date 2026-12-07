import SwiftUI

/// Ce qu'ouvre un raccourci.
nonisolated enum ShortcutTarget: Hashable, Sendable {
    case liked
    case album(library: Int64, id: String)
    case artist(library: Int64, id: String)
    case playlist(Int64)
    /// La `index`-ième écoute récente (lue avec la suite des écoutes).
    case recent(Int)
}

/// Un raccourci de la grille du haut.
nonisolated struct Shortcut: Hashable, Sendable, Identifiable {
    /// Identifiant stable, pour pouvoir le masquer.
    var key: String
    var title: String
    var subtitle: String
    var cover: String?
    var covers: [String]?
    var liked = false
    /// Couleur de l'étiquette du vinyle quand il n'y a pas de pochette (« #rrggbb »).
    var color: String?
    /// Un titre écouté récemment : son chemin, pour le disque qui tourne quand il joue.
    var path: String?
    /// Une playlist : son nombre de titres, en pastille après le sous-titre.
    var count: Int?
    var target: ShortcutTarget
    var id: String { key }
}

/// La clé d'un raccourci masqué dans la session : propre au profil.
nonisolated func hiddenShortcutKey(profil: Int64, key: String) -> String { "\(profil)|\(key)" }

/// Les raccourcis de l'accueil : les titres aimés, les épinglés, les playlists épinglées puis les
/// écoutes récentes (sauf la première, déjà en reprise) ; sans les masqués du profil, six au plus.
nonisolated func homeShortcuts(_ data: HomeData, profil: Int64, hidden: Set<String>) -> [Shortcut] {
    var list = [Shortcut(key: "liked", title: String(localized: "Titres aimés"), subtitle: String(localized: "Vos favoris"), liked: true, target: .liked)]
    for p in data.pins {
        let album = p.kind == "album"
        list.append(Shortcut(
            key: "pin:\(p.kind):\(p.id)", title: p.title, subtitle: p.subtitle ?? (album ? String(localized: "Album") : String(localized: "Artiste")), cover: p.cover,
            target: album ? .album(library: data.libraryId, id: p.id) : .artist(library: data.libraryId, id: p.id)
        ))
    }
    // Seules les playlists épinglées à l'accueil y ont un raccourci
    for p in data.playlists where p.pinned {
        let covers = playlistCovers(p, in: data.covers)
        list.append(Shortcut(
            key: "playlist:\(p.id)", title: p.name, subtitle: String(localized: "Playlist"),
            cover: p.cover, covers: covers.isEmpty ? nil : covers, color: p.color, count: Int(p.trackCount), target: .playlist(p.id)
        ))
    }
    for (i, r) in data.recent.enumerated().dropFirst() {
        list.append(Shortcut(
            key: "recent:\(r.path)", title: r.title ?? r.path.components(separatedBy: "/").last ?? r.path,
            subtitle: r.artist ?? r.album ?? String(localized: "Écouté récemment"), cover: data.recentCovers[r.path],
            path: r.path, target: .recent(i)
        ))
    }
    var seen = Set<String>()
    return Array(
        list.filter { seen.insert($0.key).inserted && !hidden.contains(hiddenShortcutKey(profil: profil, key: $0.key)) }
            .prefix(6)
    )
}
