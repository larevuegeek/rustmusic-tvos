import SwiftUI

/// Le texte des paroles : Sora extra-grasse, serrée, comme les titres de l'app.
private func lyricFont(_ size: CGFloat) -> Font { .rm(.text, size: size, weight: .extraBold) }

/// La ligne chantée s'allume un peu avant son instant, pour ne pas paraître en retard.
private let lyricLeadMs: Int64 = 250

/// Les paroles prêtes à afficher : synchronisées (déjà lues), en texte simple, ou aucune.
nonisolated enum LyricsText: Equatable, Sendable {
    case synced([LyricLine])
    case plain(String)
    case empty

    /// Les paroles synchronisées d'abord, sinon le texte simple ; un texte blanc ne compte pas.
    init(_ lyrics: Lyrics?) {
        if let synced = lyrics?.synced, !synced.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self = .synced(parseLrc(synced))
        } else if let plain = lyrics?.plain, !plain.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self = .plain(plain)
        } else {
            self = .empty
        }
    }
}

/// L'indice de la ligne chantée à `ms` : la dernière qui a commencé (la première avant le début,
/// comme sur Android). `lines` est trié par instant (`parseLrc`) : recherche dichotomique, la
/// position change quatre fois par seconde.
nonisolated func lyricIndex(at ms: Int64, in lines: [LyricLine]) -> Int {
    var low = 0
    var high = lines.count
    // Invariant : les lignes avant `low` ont commencé, celles à partir de `high` pas encore
    while low < high {
        let mid = (low + high) / 2
        if lines[mid].timeMs <= ms { low = mid + 1 } else { high = mid }
    }
    return max(0, low - 1)
}

/// Les paroles du morceau : synchronisées (la ligne chantée suit la lecture), en texte simple, ou rien.
struct LyricsPanel: View {
    var track: Track
    @Environment(Repository.self) private var repository
    /// La réponse garde le chemin demandé : au changement de morceau, rien de l'ancien ne reste
    /// affiché. Les paroles sont lues (LRC) une fois, à l'arrivée, pas à chaque rendu.
    @State private var loaded: (path: String, text: LyricsText)?

    var body: some View {
        ZStack {
            if let loaded, loaded.path == track.path {
                switch loaded.text {
                case .synced(let lines):
                    SyncedLyrics(lines: lines)
                case .plain(let plain):
                    PlainLyrics(text: plain)
                case .empty:
                    PlayerEmptyPanel(
                        icon: "quote.bubble", title: String(localized: "Pas de paroles"),
                        text: String(localized: "Ce morceau n'a pas de paroles enregistrées.")
                    )
                }
            } else {
                ProgressView().tint(onPlayer)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .fadeEdges(top: 60, bottom: 100)
        .task(id: track.path) {
            let path = track.path
            let lyrics = await repository.lyrics(path: path)
            guard !Task.isCancelled else { return }
            loaded = (path, LyricsText(lyrics))
        }
    }
}

/// Les paroles synchronisées : la ligne chantée, nette, suit la lecture au tiers de la hauteur ;
/// les autres s'estompent et se floutent avec la distance. Le focus sur une ligne suspend le suivi
/// (on parcourt les paroles) ; le clic y saute ; en quittant les paroles, le suivi reprend.
private struct SyncedLyrics: View {
    var lines: [LyricLine]
    @Environment(Player.self) private var player
    @State private var current = 0
    @FocusState private var focusedLine: Int?

    /// La ligne chantée se tient au tiers de la hauteur.
    private let anchor = UnitPoint(x: 0, y: 0.32)

    var body: some View {
        let browsing = focusedLine != nil
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    // Les lignes ne changent pas tant que la vue vit (un autre morceau la remplace)
                    ForEach(lines.indices, id: \.self) { i in
                        LyricRow(line: lines[i], active: i == current, distance: abs(i - current), browsing: browsing) {
                            player.seek(to: Double(lines[i].timeMs) / 1000)
                        }
                        .focused($focusedLine, equals: i)
                        .id(i)
                    }
                }
                .padding(.top, 80)
                .padding(.bottom, 300)
                .padding(.horizontal, 30)
            }
            .scrollIndicators(.hidden)
            .background {
                // Lit la position (quatre fois par seconde) sans redessiner les paroles : seul
                // l'indice de la ligne chantée est remonté quand il change
                LyricClock(lines: lines) { i in if i != current { current = i } }
            }
            .onChange(of: current) {
                guard !browsing, !lines.isEmpty else { return }
                withAnimation(.spring(duration: 0.6)) { proxy.scrollTo(current, anchor: anchor) }
            }
            .onChange(of: browsing) {
                guard !browsing, !lines.isEmpty else { return }
                withAnimation(.spring(duration: 0.6)) { proxy.scrollTo(current, anchor: anchor) }
            }
            .onAppear { proxy.scrollTo(current, anchor: anchor) }
        }
    }
}

/// La ligne chantée à la position du lecteur. Seule vue des paroles à lire la position.
private struct LyricClock: View {
    var lines: [LyricLine]
    var onLine: (Int) -> Void
    @Environment(Player.self) private var player

    var body: some View {
        let index = lyricIndex(at: Int64(player.clock.position * 1000) + lyricLeadMs, in: lines)
        Color.clear
            .onAppear { onLine(index) }
            .onChange(of: index) { onLine(index) }
    }
}

private struct LyricRow: View {
    var line: LyricLine
    var active: Bool
    var distance: Int
    var browsing: Bool
    var action: () -> Void

    var body: some View {
        let alpha: Double = active ? 1 : browsing ? 0.55 : distance == 1 ? 0.42 : 0.26
        let blur: CGFloat = active || browsing ? 0 : CGFloat(min(distance, 3)) * 1.6
        Button(action: action) {
            FocusAware { focused in
                Text(line.text.trimmingCharacters(in: .whitespaces).isEmpty ? "♪" : line.text)
                    .font(lyricFont(28))
                    .tracking(-0.5 * tvTextScale)
                    .lineSpacing(6)
                    .foregroundStyle(onPlayer)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 14)
                    .padding(.horizontal, 28)
                    .background(.white.opacity(focused ? 0.12 : 0), in: .rect(cornerRadius: 24, style: .continuous))
                    .opacity(focused ? 1 : alpha)
                    .blur(radius: focused ? 0 : blur)
                    .scaleEffect(active || focused ? 1 : 0.96, anchor: .leading)
                    .animation(.easeOut(duration: 0.35), value: active)
                    .animation(.easeOut(duration: 0.35), value: distance)
                    .animation(.easeOut(duration: 0.35), value: browsing)
                    .animation(.easeOut(duration: 0.18), value: focused)
            }
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Les paroles en texte simple, par couplets : chacun prend le focus, pour que la télécommande
/// fasse défiler le texte.
private struct PlainLyrics: View {
    var text: String
    @FocusState private var focused: Int?

    var body: some View {
        let stanzas = text
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
                ForEach(stanzas.indices, id: \.self) { i in
                    Text(stanzas[i])
                        .font(lyricFont(24))
                        .tracking(-0.4 * tvTextScale)
                        .lineSpacing(10)
                        .foregroundStyle(onPlayer.opacity(focused == i ? 1 : 0.8))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 18)
                        .padding(.horizontal, 28)
                        .background(.white.opacity(focused == i ? 0.1 : 0), in: .rect(cornerRadius: 24, style: .continuous))
                        .focusable()
                        .focused($focused, equals: i)
                        .animation(.easeOut(duration: 0.18), value: focused == i)
                }
            }
            .padding(.top, 60)
            .padding(.bottom, 160)
            .padding(.horizontal, 30)
        }
        .scrollIndicators(.hidden)
    }
}
