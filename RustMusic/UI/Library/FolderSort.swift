import Foundation

/// Le tri des sous-dossiers d'un dossier.
nonisolated enum FolderSort: CaseIterable, Sendable {
    case name, tracks, albums, quality

    var label: String {
        switch self {
        case .name: String(localized: "Nom", comment: "Critère de tri")
        case .tracks: String(localized: "Nombre de titres", comment: "Critère de tri")
        case .albums: String(localized: "Nombre d'albums", comment: "Critère de tri")
        case .quality: String(localized: "Qualité", comment: "Critère de tri")
        }
    }
}

nonisolated extension Optional where Wrapped == FolderPreview {
    /// Rang de qualité d'un dossier : DSD, puis profondeur, puis fréquence ; le compressé (sans
    /// profondeur) en dernier.
    fileprivate var qualityRank: Int64 {
        guard let p = self else { return 0 }
        let dsd = Quality.of(p.bestFormat, bits: p.bestBits, rate: p.bestRate)?.label == "DSD"
        return (dsd ? 1_000_000_000 : 0) + Int64(p.bestBits ?? 0) * 1_000_000 + Int64(p.bestRate ?? 0)
    }
}

nonisolated extension Array where Element == DirEntry {
    func sortedFor(_ sort: FolderSort) -> [DirEntry] {
        switch sort {
        case .name: sortedByKey { $0.name.lowercased() }
        case .tracks: sortedByKey(by: libraryCountThenName) { ($0.preview?.trackCount ?? 0, $0.name.lowercased()) }
        case .albums: sortedByKey(by: libraryCountThenName) { ($0.preview?.albumCount ?? 0, $0.name.lowercased()) }
        case .quality: sortedByKey(by: libraryCountThenName) { ($0.preview.qualityRank, $0.name.lowercased()) }
        }
    }
}
