import SwiftUI

// MARK: - Liste groupée par lettre (logique pure)

/// Un élément d'une liste groupée : la lettre d'un groupe, une rangée de grille ou une ligne.
/// `key` est aussi son identité dans la liste (et la cible de `ScrollViewProxy.scrollTo`).
nonisolated enum GroupEntry<T>: Identifiable {
    case header(Character, key: AnyHashable)
    case cells([T], key: AnyHashable)
    case single(T, key: AnyHashable)

    var key: AnyHashable {
        switch self {
        case .header(_, let key), .cells(_, let key), .single(_, let key): key
        }
    }

    var id: AnyHashable { key }
}

/// Une liste groupée calculée une fois (à garder hors de `body`, ou dans un `@State` / une valeur
/// dérivée mise en cache) : la pile paresseuse n'a plus qu'à émettre ses éléments.
nonisolated struct LetterLayout<T> {
    /// Le nombre d'éléments rangés.
    var size: Int
    var entries: [GroupEntry<T>]
    /// Colonnes en grille, nil en lignes.
    var columns: Int?
    /// Lettre → indice de son titre dans `entries`.
    var start: [Character: Int]
    /// Clé d'un élément → son indice dans `entries`.
    var localOf: [AnyHashable: Int]
    /// Les lettres présentes, « # » en premier (vide sans groupes).
    var letters: [Character]

    /// La clé du titre d'une lettre, pour `ScrollViewProxy.scrollTo(_:anchor:)`.
    func anchor(for letter: Character) -> AnyHashable? {
        start[letter].map { entries[$0].key }
    }
}

/// Range `list` (déjà triée) : avec `letter`, en groupes sous des lettres d'accent (clé
/// `headerKey`, « # » en premier) ; en rangées de `columns` (clé `rowKey`) ou en lignes (clé
/// `itemKey`). Note où commence chaque lettre, pour l'alphabet du bord.
nonisolated func letterLayout<T>(
    _ list: [T],
    letter: ((T) -> Character)?,
    columns: Int?,
    headerKey: (Character) -> AnyHashable,
    rowKey: ([T]) -> AnyHashable,
    itemKey: (T) -> AnyHashable
) -> LetterLayout<T> {
    var groups: [(Character?, [T])] = []
    if let letter {
        // Groupes dans l'ordre de leur première apparition, puis triés par lettre (« # » d'abord)
        var order: [Character] = []
        var members: [Character: [T]] = [:]
        for item in list {
            let l = letter(item)
            if members[l] == nil { order.append(l) }
            members[l, default: []].append(item)
        }
        let sorted = order.sortedByKey { $0 == "#" ? Character(" ") : $0 }
        groups = sorted.map { ($0, members[$0]!) }
    } else {
        groups = [(nil, list)]
    }
    var entries: [GroupEntry<T>] = []
    var start: [Character: Int] = [:]
    var localOf: [AnyHashable: Int] = [:]
    for (l, members) in groups {
        if let l {
            let key = headerKey(l)
            start[l] = entries.count
            localOf[key] = entries.count
            entries.append(.header(l, key: key))
        }
        if let columns, columns > 0 {
            for from in stride(from: 0, to: members.count, by: columns) {
                let row = Array(members[from..<min(from + columns, members.count)])
                let key = rowKey(row)
                localOf[key] = entries.count
                entries.append(.cells(row, key: key))
            }
        } else {
            for m in members {
                let key = itemKey(m)
                localOf[key] = entries.count
                entries.append(.single(m, key: key))
            }
        }
    }
    return LetterLayout(
        size: list.count, entries: entries, columns: columns, start: start, localOf: localOf,
        letters: letter != nil ? groups.compactMap(\.0) : []
    )
}

/// Les albums groupés (voir `AlbumItems`) : à calculer une fois, pas à chaque `body`.
nonisolated func albumLayout(_ list: [Album], letter: ((Album) -> Character)?, columns: Int?) -> LetterLayout<Album> {
    letterLayout(
        list, letter: letter, columns: columns,
        headerKey: { "alh-\($0)" },
        rowKey: { row in "alr-" + row.map(\.id).joined(separator: ", ") },
        itemKey: { "al-" + $0.id }
    )
}
