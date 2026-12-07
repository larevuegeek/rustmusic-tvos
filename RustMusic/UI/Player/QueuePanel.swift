import SwiftUI

/// Un morceau à suivre tel qu'affiché : l'élément du lecteur (avec son index) et sa clé stable.
private struct QueueRow: Identifiable {
    var entry: QueueEntry
    /// Clé stable par morceau (un même titre peut revenir : voir `occurrenceKeys`).
    var id: String
}

private func queueRows(_ list: [QueueEntry]) -> [QueueRow] {
    zip(list, occurrenceKeys(list.map(\.track.id))).map { QueueRow(entry: $0, id: $1) }
}

/// La file : « Ensuite », le prochain morceau en vedette (grande carte aux couleurs de sa pochette,
/// heure de début), les suivants numérotés. Le clic y saute ; l'appui long ouvre le menu d'une
/// ligne (lire ensuite, monter, descendre, retirer). « Historique » bascule sur les morceaux déjà
/// écoutés de cette file (le clic y revient), puis l'historique d'écoute du serveur. Le morceau en
/// cours n'y est pas : la colonne de gauche le montre déjà.
struct QueuePanel: View {
    @Environment(Player.self) private var player
    @Environment(Repository.self) private var repository
    @Environment(\.palette) private var rm
    /// L'historique est affiché à la place de la file.
    @State private var showHistory = false
    /// Historique du serveur (tous appareils), chargé à la première ouverture de l'historique.
    @State private var history: [Track]?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
                if showHistory { historySections } else { queueSection }
            }
            .padding(.top, 30)
            .padding(.bottom, 120)
            .padding(.horizontal, 30)
        }
        .scrollIndicators(.hidden)
        .fadeEdges(top: 30, bottom: 80)
        .animation(.easeInOut(duration: 0.2), value: showHistory)
        .task(id: showHistory) { if showHistory { await loadHistory() } }
    }

    /// Bascule entre la file et l'historique (en accent ouvert).
    private var historyButton: some View {
        Button { showHistory.toggle() } label: {
            FocusAware { focused in
                HStack(spacing: 12) {
                    Image(systemName: showHistory ? "list.bullet" : "clock.arrow.circlepath")
                        .font(.system(size: 26, weight: .semibold))
                    Text(showHistory ? String(localized: "File d'attente") : String(localized: "Historique"))
                        .font(.rm(.text, size: 13, weight: .semibold))
                }
                .foregroundStyle(focused ? Color.nightInk : onPlayer.opacity(0.8))
                .padding(.horizontal, 26)
                .frame(height: 60)
                .background(focused ? Color.softWhite : .white.opacity(0.08), in: Capsule())
                .focusLift(focused, scale: 1.06)
            }
        }
        .buttonStyle(PressStyle())
    }

    // MARK: File

    @ViewBuilder
    private var queueSection: some View {
        let upNext = player.upNext
        let order = queueRows(upNext)
        let remaining = upNext.reduce(0) { $0 + ($1.track.duration ?? 0) }
        // Sur un appareil du réseau, la file ne se réordonne pas et rien ne s'en retire
        let editable = player.output == nil

        QueueSectionHead(
            title: String(localized: "Ensuite", comment: "File d'attente : le morceau qui suit, puis les autres"),
            detail: upNext.isEmpty ? nil : String(localized: "\(upNext.count) titres") + " · " + formatLongDuration(remaining)
        ) { historyButton }
        if upNext.isEmpty {
            Text("Rien après ce morceau.")
                .font(.rm(.text, size: 15))
                .foregroundStyle(onPlayer.opacity(0.55))
                .padding(.vertical, 20)
        }

        ForEach(Array(order.enumerated()), id: \.element.id) { i, row in
            Group {
                if i == 0 {
                    Button { player.skip(to: row.entry.index) } label: {
                        FocusAware { focused in
                            FeaturedNext(track: row.entry.track, focused: focused)
                        }
                    }
                    .buttonStyle(PressStyle(scale: 0.98))
                    .padding(.bottom, 18)
                } else {
                    Button { player.skip(to: row.entry.index) } label: {
                        FocusAware { focused in
                            QueueTrackLine(track: row.entry.track, number: i + 1)
                                .queueRowFocus(focused)
                        }
                    }
                    .buttonStyle(PressStyle(scale: 0.99))
                }
            }
            .contextMenu {
                if editable {
                    if i > 0 {
                        Button(String(localized: "Lire ensuite"), systemImage: Glyphs.playNext) { move(row, to: 0, in: order) }
                        Button(String(localized: "Monter", comment: "File d'attente : avancer le morceau d'une place"), systemImage: "arrow.up") {
                            move(row, to: i - 1, in: order)
                        }
                    }
                    if i < order.count - 1 {
                        Button(String(localized: "Descendre", comment: "File d'attente : reculer le morceau d'une place"), systemImage: "arrow.down") {
                            move(row, to: i + 1, in: order)
                        }
                    }
                }
                // Sur un appareil du réseau, le lecteur refuse (et le dit)
                Button(String(localized: "Retirer de la file"), systemImage: "trash", role: .destructive) {
                    player.remove(at: row.entry.index)
                }
            }
        }
    }

    /// Déplace la ligne `row` à la place `to` de la file affichée : le lecteur la déplace à la place
    /// de celle qu'elle remplace (indices dans sa file).
    private func move(_ row: QueueRow, to: Int, in order: [QueueRow]) {
        guard player.output == nil, let from = order.firstIndex(where: { $0.id == row.id }), to != from, order.indices.contains(to) else { return }
        player.move(from: order[from].entry.index, to: order[to].entry.index)
    }

    // MARK: Historique

    /// Les morceaux déjà écoutés de cette file (le plus récent d'abord ; le clic y revient), puis
    /// l'historique d'écoute du serveur (le clic le joue tout de suite).
    @ViewBuilder
    private var historySections: some View {
        let played = player.played
        if !played.isEmpty {
            QueueSectionHead(title: String(localized: "Déjà écoutés"), detail: String(localized: "\(played.count) titres")) { historyButton }
            ForEach(played.reversed()) { e in
                Button { player.skip(to: e.index) } label: {
                    FocusAware { focused in
                        // Estompé : déjà écouté
                        QueueTrackLine(track: e.track).opacity(focused ? 1 : 0.6).queueRowFocus(focused)
                    }
                }
                .buttonStyle(PressStyle(scale: 0.99))
            }
        }
        QueueSectionHead(title: String(localized: "Historique d'écoute")) {
            if played.isEmpty { historyButton }
        }
        .padding(.top, played.isEmpty ? 0 : 30)
        historyRows
    }

    private func loadHistory() async {
        do {
            var seen = Set<String>()
            let recent = try await repository.recent().filter { seen.insert($0.path).inserted }
            let byPath = Dictionary(try await repository.tracksByPaths(recent.map(\.path)).map { ($0.path, $0) }) { a, _ in a }
            history = recent.compactMap { byPath[$0.path] }
        } catch {
            if error.isCancellation { return }
            if history == nil { history = [] }
        }
    }

    @ViewBuilder
    private var historyRows: some View {
        if let list = history {
            if list.isEmpty {
                Text("Aucun morceau écouté pour l'instant.")
                    .font(.rm(.text, size: 14))
                    .foregroundStyle(onPlayer.opacity(0.55))
                    .padding(.vertical, 12)
            } else {
                ForEach(list, id: \.path) { track in
                    // Le clic le joue tout de suite, inséré juste après le morceau en cours
                    Button { player.playNow(track) } label: {
                        FocusAware { focused in
                            QueueTrackLine(track: track).opacity(focused ? 1 : 0.6).queueRowFocus(focused)
                        }
                    }
                    .buttonStyle(PressStyle(scale: 0.99))
                }
            }
        } else {
            ProgressView()
                .tint(onPlayer)
                .frame(maxWidth: .infinity)
                .padding(30)
        }
    }
}

extension View {
    /// Une ligne survolée de la file : voile clair arrondi, qui se soulève à peine.
    fileprivate func queueRowFocus(_ focused: Bool) -> some View {
        padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(.white.opacity(focused ? 0.14 : 0), in: .rect(cornerRadius: 22, style: .continuous))
            .focusLift(focused, scale: 1.02)
    }
}

/// Titre de section du panneau : surtitre espacé en accent, le détail (« 5 titres · 9 min »)
/// discret à droite, puis `trailing` (le bouton de l'historique).
private struct QueueSectionHead<Trailing: View>: View {
    var title: String
    var detail: String? = nil
    @ViewBuilder var trailing: Trailing
    @Environment(\.palette) private var rm

    var body: some View {
        HStack(spacing: 24) {
            Text(title.uppercased())
                .font(.rm(.text, size: 12, weight: .bold))
                .tracking(1.6 * tvTextScale)
                .foregroundStyle(rm.accentText)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .font(.rm(.text, size: 13))
                    .foregroundStyle(onPlayer.opacity(0.55))
            }
            Spacer(minLength: 0)
            trailing
        }
        .frame(minHeight: 70)
        .padding(.bottom, 10)
    }
}

/// Numéro (s'il y en a un), pochette, titre et artiste, puis le format (« FLAC », « 24/96 ») et
/// la durée : le contenu commun aux lignes du panneau.
private struct QueueTrackLine: View {
    var track: Track
    var number: Int? = nil

    var body: some View {
        HStack(spacing: 24) {
            if let number {
                Text("\(number)")
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(onPlayer.opacity(0.4))
                    .frame(minWidth: 44)
            }
            Artwork(track.thumbnailPath, seed: track.album ?? track.title, shape: .rounded(10))
                .frame(width: 72, height: 72)
            VStack(alignment: .leading, spacing: 4) {
                Text(track.title)
                    .font(.rm(.text, size: 15, weight: .semibold))
                    .foregroundStyle(onPlayer)
                    .lineLimit(1)
                HStack(spacing: 14) {
                    Text(track.artist ?? "")
                        .font(.rm(.text, size: 13))
                        .foregroundStyle(onPlayer.opacity(0.6))
                        .lineLimit(1)
                    QueueFormat(track: track)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let d = track.duration {
                Text(formatTime(d))
                    .font(.rm(.mono, size: 12))
                    .monospacedDigit()
                    .foregroundStyle(onPlayer.opacity(0.55))
            }
        }
    }
}

/// Le format du morceau, en petit et sans fond (« WAV », « FLAC », « MP3 320 ») ; l'or seulement
/// pour le Hi-Res (« 24/96 »).
private struct QueueFormat: View {
    var track: Track
    @Environment(\.palette) private var rm

    var body: some View {
        if let text = track.formatTagText {
            Text(text)
                .font(.rm(.mono, size: 10, weight: .medium))
                .tracking(0.4 * tvTextScale)
                .foregroundStyle(track.quality?.hiRes == true ? rm.gold.opacity(0.85) : onPlayer.opacity(0.45))
                .lineLimit(1)
                .fixedSize()
        }
    }
}

/// Le prochain morceau, en vedette : grande pochette, titre, « artiste · durée », format et heure
/// de début, sur une carte aux couleurs de sa pochette.
private struct FeaturedNext: View {
    var track: Track
    var focused: Bool
    @State private var colors: CoverColors

    init(track: Track, focused: Bool) {
        self.track = track
        self.focused = focused
        _colors = State(initialValue: knownArtColors(track.thumbnailPath, seed: track.album ?? track.title))
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        HStack(spacing: 28) {
            Artwork(track.thumbnailPath, seed: track.album ?? track.title, shape: .rounded(16))
                .frame(width: 140, height: 140)
                .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
            VStack(alignment: .leading, spacing: 6) {
                Text(track.title)
                    .font(.rm(.text, size: 19, weight: .bold))
                    .foregroundStyle(onPlayer)
                    .lineLimit(1)
                Text([track.artist, track.duration.map { formatTime($0) }].compactMap { $0 }.joined(separator: " · "))
                    .font(.rm(.text, size: 14))
                    .foregroundStyle(onPlayer.opacity(0.7))
                    .lineLimit(1)
                HStack(spacing: 16) {
                    StartsAt()
                    QueueFormat(track: track)
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(22)
        .background(
            // La couleur profonde de la pochette d'abord, la vive en fondu vers la droite
            LinearGradient(colors: [colors.bottom.opacity(0.95), colors.top.opacity(0.5)], startPoint: .leading, endPoint: .trailing),
            in: shape
        )
        .overlay(shape.strokeBorder(.white.opacity(focused ? 0.7 : 0.1), lineWidth: focused ? 3 : 1.5))
        .focusLift(focused, scale: 1.03)
        .artColors(track.thumbnailPath, seed: track.album ?? track.title, into: $colors)
        .animation(.easeInOut(duration: 0.4), value: colors)
    }
}

/// « Commence à 18:07 » : la fin du morceau en cours, d'après l'heure et la position (seule cette
/// vue suit la position).
private struct StartsAt: View {
    @Environment(Player.self) private var player
    @Environment(\.palette) private var rm

    var body: some View {
        if player.duration > 0 {
            TimelineView(.periodic(from: .now, by: 10)) { context in
                let at = context.date.addingTimeInterval(max(0, player.duration - player.clock.position))
                Text("Commence à \(at.formatted(date: .omitted, time: .shortened))", comment: "File d'attente : l'heure à laquelle le prochain morceau commencera")
                    .font(.rm(.text, size: 12, weight: .semibold))
                    .foregroundStyle(rm.accentText)
                    .lineLimit(1)
            }
        }
    }
}
