import SwiftUI

/// Des clés stables et uniques pour les lignes d'une liste de titres : l'id, suivi de son rang
/// d'apparition (« id#1 », puis « id#2 » quand un même titre revient dans une file ou une
/// playlist). Retirer un titre ne change pas la clé des suivants, contrairement à leur position :
/// SwiftUI anime le retrait au lieu de recréer toutes les lignes d'après.
nonisolated func occurrenceKeys(_ ids: [String]) -> [String] {
    var seen: [String: Int] = [:]
    return ids.map { id in
        let n = seen[id, default: 0] + 1
        seen[id] = n
        return "\(id)#\(n)"
    }
}

/// Les tris d'une liste de titres ; le premier garde l'ordre de la liste.
enum TrackSort: CaseIterable {
    case order, title, artist, album, duration

    func label(order: String) -> String {
        switch self {
        case .order: order
        case .title: String(localized: "Titre", comment: "Tri des titres : par titre")
        case .artist: String(localized: "Artiste", comment: "Tri des titres : par artiste")
        case .album: String(localized: "Album", comment: "Tri des titres : par album")
        case .duration: String(localized: "Durée", comment: "Tri des titres : par durée")
        }
    }
}

nonisolated extension Array {
    /// Les éléments dans l'ordre `sort`, chacun lu comme le titre `track`. `title` : la clé du
    /// tri par titre (en minuscules par défaut). Les clés sont calculées une fois par élément,
    /// pas à chaque comparaison.
    func sortedFor(_ sort: TrackSort, title: (Track) -> String = { $0.title.lowercased() }, track: (Element) -> Track) -> [Element] {
        switch sort {
        case .order:
            return self
        case .title:
            return sortedByKey { title(track($0)) }
        case .artist:
            return sortedByKey(by: { ($0.0, $0.1, $0.2) < ($1.0, $1.1, $1.2) }) { e in
                let t = track(e)
                return (t.artist?.lowercased() ?? "", t.album?.lowercased() ?? "", t.trackNumber ?? 0)
            }
        case .album:
            return sortedByKey(by: { ($0.0, $0.1, $0.2) < ($1.0, $1.1, $1.2) }) { e in
                let t = track(e)
                return (t.album?.lowercased() ?? "", t.discNumber, t.trackNumber ?? 0)
            }
        case .duration:
            return sortedByKey(by: >) { track($0).duration ?? 0 }
        }
    }
}

