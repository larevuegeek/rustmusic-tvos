import SwiftUI

/// La fiche du morceau : qualité, fichier audio, tags, écoutes et emplacement, en tuiles de verre
/// sur deux colonnes. Titre, artiste, album et genre mènent à leur page (le titre : son album).
/// Chaque ligne prend le focus, pour que la télécommande fasse défiler la fiche.
struct InfoPanel: View {
    var track: Track
    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav
    /// Tags du fichier (compositeur, commentaire, totaux…) et nom/taille, lus à part du catalogue.
    /// La réponse garde le chemin demandé : au changement de morceau, rien de l'ancien ne reste affiché.
    @State private var loaded: (path: String, details: TrackDetails)?

    var body: some View {
        let details = loaded.flatMap { $0.path == track.path ? $0.details : nil }
        ScrollView {
            VStack(alignment: .leading, spacing: 30) {
                if let q = track.quality {
                    HStack(spacing: 20) {
                        QualityBadge(q, onDark: true)
                        Text(q.hiRes ? "Haute résolution, au-delà de la qualité CD" : q.lossless ? "Sans perte, qualité CD" : "Compressé")
                            .font(.rm(.text, size: 14))
                            .foregroundStyle(onPlayer.opacity(0.75))
                    }
                }
                HStack(alignment: .top, spacing: 40) {
                    VStack(alignment: .leading, spacing: 30) {
                        InfoGroup(
                            title: String(localized: "Morceau", comment: "Fiche du morceau : groupe des tags (titre, artiste, album…)"),
                            rows: about(details), mono: false
                        )
                        InfoGroup(
                            title: String(localized: "Écoute", comment: "Fiche du morceau : groupe des écoutes, de la note et du favori"),
                            rows: listening, mono: false
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                    VStack(alignment: .leading, spacing: 30) {
                        InfoGroup(title: String(localized: "Fichier audio"), rows: technical(details), mono: true)
                        InfoGroup(
                            title: String(localized: "Emplacement", comment: "Fiche du morceau : groupe du fichier et du dossier"),
                            rows: location(details), mono: true, lines: 4
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
            .padding(.top, 30)
            .padding(.bottom, 100)
            .padding(.horizontal, 30)
        }
        .scrollIndicators(.hidden)
        .fadeEdges(top: 30, bottom: 80)
        .task(id: track.path) {
            let path = track.path
            let details = await repository.trackDetails(path: path)
            guard !Task.isCancelled else { return }
            loaded = (path, details)
        }
    }

    private func technical(_ details: TrackDetails?) -> [InfoRow] {
        let resolution = [
            track.bitsPerSample.flatMap { $0 > 1 ? "\($0) bit" : nil },
            formatKhz(track.sampleRate).map { "\($0) kHz" },
        ].compactMap { $0 }.joined(separator: " · ")
        return [
            InfoRow(String(localized: "Format", comment: "Fiche du morceau : format audio"), track.formatName),
            InfoRow(String(localized: "Résolution", comment: "Fiche du morceau : bits et kHz"), resolution.isEmpty ? nil : resolution),
            InfoRow(String(localized: "Débit", comment: "Fiche du morceau : débit audio"), kbps(track.bitrate).map { "\($0) kb/s" }),
            InfoRow(String(localized: "Canaux", comment: "Fiche du morceau"), track.channels.map(channelsText)),
            InfoRow(String(localized: "Durée", comment: "Fiche du morceau"), track.duration.map { formatTime($0) }),
            InfoRow(
                String(localized: "Taille", comment: "Fiche du morceau : taille du fichier"),
                // Le fichier lu à part, sinon la taille du catalogue (que tous les serveurs donnent)
                [details?.file?.size, track.fileSize].lazy.compactMap { $0 }.first { $0 > 0 }.map { formatBytes($0, .megabytes) }
            ),
        ]
    }

    /// La page d'un album ou d'un artiste du morceau, s'il en a l'identifiant.
    private func link(_ route: @escaping (Int64, String) -> Route, _ id: String?) -> (() -> Void)? {
        guard let lib = track.libraryId, let id else { return nil }
        return { nav.open(route(lib, id)) }
    }

    private func about(_ details: TrackDetails?) -> [InfoRow] {
        let tags = details?.tags
        func ofTotal(_ n: Int?, _ total: Int?) -> String? {
            guard let n else { return nil }
            if let total, total >= n { return "\(n) / \(total)" }
            return "\(n)"
        }
        let disc = track.discNumber > 1 || (tags?.totalDiscs ?? 1) > 1 ? ofTotal(track.discNumber, tags?.totalDiscs) : nil
        let album = link(Route.album, track.albumId)
        let artist = link(Route.artist, track.artistId)
        let albumArtist = tags?.albumArtist ?? track.albumArtist
        let genre = track.genre.nonBlank
        return [
            // Le morceau : dans son album
            InfoRow(String(localized: "Titre", comment: "Fiche du morceau"), track.title, open: album),
            InfoRow(String(localized: "Artiste", comment: "Fiche du morceau"), track.artist, open: artist),
            // Seul l'artiste du morceau a un identifiant : celui de l'album n'y mène que s'il est le même
            InfoRow(String(localized: "Artiste de l'album", comment: "Fiche du morceau"), albumArtist, open: albumArtist == track.artist ? artist : nil),
            InfoRow(String(localized: "Album", comment: "Fiche du morceau"), track.album, open: album),
            InfoRow(String(localized: "Année", comment: "Fiche du morceau"), yearText(track.year ?? tags?.year)),
            InfoRow(String(localized: "Genre", comment: "Fiche du morceau : genre musical"), genre, open: genre.map { g in { nav.open(.genre(name: g)) } }),
            InfoRow(String(localized: "Piste", comment: "Fiche du morceau : numéro de piste"), ofTotal(track.trackNumber, tags?.totalTracks)),
            InfoRow(String(localized: "Disque", comment: "Fiche du morceau : numéro du disque"), disc),
            InfoRow(String(localized: "Compositeur", comment: "Fiche du morceau"), tags?.composer.nonBlank),
            InfoRow(String(localized: "Commentaire", comment: "Fiche du morceau : commentaire du fichier"), tags?.comment.nonBlank),
        ]
    }

    private var listening: [InfoRow] {
        [
            InfoRow(String(localized: "Écoutes", comment: "Fiche du morceau : nombre d'écoutes"), "\(track.playCount)"),
            InfoRow(String(localized: "Note", comment: "Fiche du morceau : note sur 5"), track.rating.flatMap { $0 > 0 ? "★ \(decimal($0)) / 5" : nil }),
            InfoRow(
                String(localized: "Favori", comment: "Fiche du morceau : le morceau est aimé"),
                // Pas `track.favorite` : la file garde celui du moment où elle a été lancée
                repository.isLiked(track) ? String(localized: "Oui", comment: "Fiche du morceau : valeur de « Favori »") : nil
            ),
        ]
    }

    /// « Mono », « Stéréo », « 6 canaux ».
    private func channelsText(_ n: Int) -> String {
        switch n {
        case 1: "Mono"
        case 2: String(localized: "Stéréo")
        default: String(localized: "\(n) canaux", comment: "Nombre de canaux audio")
        }
    }

    private func location(_ details: TrackDetails?) -> [InfoRow] {
        let path = track.path
        let slash = path.lastIndex(of: "/")
        let folder = slash.map { String(path[..<$0]) }.flatMap { $0.isEmpty ? nil : $0 }
        let name = slash.map { String(path[path.index(after: $0)...]) } ?? path
        return [
            InfoRow(String(localized: "Fichier", comment: "Fiche du morceau : nom du fichier"), details?.file?.filename ?? name),
            InfoRow(String(localized: "Dossier", comment: "Fiche du morceau : dossier du fichier"), folder),
        ]
    }
}

/// Une ligne de la fiche : libellé, valeur (absente : la ligne est omise) et, si elle mène
/// quelque part, l'action qui l'ouvre.
private struct InfoRow {
    var label: String
    var value: String?
    var open: (() -> Void)?

    init(_ label: String, _ value: String?, open: (() -> Void)? = nil) {
        self.label = label
        self.value = value
        self.open = open
    }
}

/// Un groupe de la fiche : surtitre, puis libellé et valeur par ligne (les valeurs absentes sont
/// omises). Une ligne qui mène à une page est un bouton, valeur en gras et chevron ; les autres
/// prennent le focus sans rien faire, pour le défilement.
private struct InfoGroup: View {
    var title: String
    var rows: [InfoRow]
    var mono: Bool
    var lines = 2

    var body: some View {
        let shown = rows.compactMap { row in row.value.map { (row.label, $0, row.open) } }
        if !shown.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Overline(title, size: 12)
                let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
                VStack(spacing: 0) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { i, row in
                        if i > 0 {
                            Rectangle().fill(onPlayer.opacity(0.08)).frame(height: 2).padding(.leading, 28)
                        }
                        if let open = row.2 {
                            Button(action: open) {
                                FocusAware { focused in line(row.0, row.1, linked: true, focused: focused) }
                            }
                            .buttonStyle(PressStyle(scale: 0.99))
                            .accessibilityHint(Text("Ouvrir"))
                        } else {
                            InfoStaticLine { focused in line(row.0, row.1, linked: false, focused: focused) }
                        }
                    }
                }
                .background(.white.opacity(0.07), in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.1), lineWidth: 1.5))
            }
        }
    }

    /// Le libellé garde sa largeur ; la valeur prend le reste et passe à la ligne si besoin.
    private func line(_ label: String, _ value: String, linked: Bool, focused: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 24) {
            Text(label)
                .font(.rm(.text, size: 13))
                .foregroundStyle(focused ? Color.nightInk.opacity(0.7) : onPlayer.opacity(0.6))
                .lineLimit(1)
                .fixedSize()
            Text(value)
                .font(mono ? .rm(.mono, size: 12) : .rm(.text, size: 13, weight: linked ? .semibold : .regular))
                .foregroundStyle(focused ? Color.nightInk : onPlayer)
                .multilineTextAlignment(.trailing)
                .lineLimit(lines)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .trailing)
            if linked {
                Image(systemName: "chevron.right")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(focused ? Color.nightInk.opacity(0.6) : onPlayer.opacity(0.4))
            }
        }
        .padding(.horizontal, 28)
        .padding(.vertical, 18)
        .background(focused ? Color.softWhite : .clear, in: .rect(cornerRadius: 22, style: .continuous))
        .scaleEffect(focused ? 1.02 : 1)
        .animation(.easeOut(duration: 0.15), value: focused)
        .contentShape(.rect)
    }
}

/// Une ligne sans lien : elle prend le focus (pour le défilement) sans rien faire.
private struct InfoStaticLine<Content: View>: View {
    @ViewBuilder var content: (Bool) -> Content
    @FocusState private var focused: Bool

    var body: some View {
        content(focused)
            .focusable()
            .focused($focused)
    }
}
