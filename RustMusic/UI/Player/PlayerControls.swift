import SwiftUI

/// La barre de progression du lecteur, pilotée à la télécommande : survolée, elle s'épaissit et
/// montre sa tête de lecture ; ← et → reculent ou avancent de 10 s, le clic met en pause ou
/// relance. Dessous, le temps écoulé, la qualité et le temps restant.
struct PlayerProgress: View {
    @Environment(Player.self) private var player
    @Environment(\.palette) private var rm

    var body: some View {
        let duration = player.duration
        // Durée inconnue (flux, début de chargement) : pas de barre à remplir ni de saut possible
        let known = duration > 0
        Button { player.togglePlay() } label: {
            FocusAware { focused in
                VStack(spacing: 14) {
                    ProgressTrack(duration: duration, known: known, focused: focused)
                    HStack(spacing: 0) {
                        ProgressTime(duration: duration, known: known, remaining: false)
                        Group {
                            if let t = player.current {
                                QualityBadge(t.quality, onDark: true, text: t.qualityLine)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        ProgressTime(duration: duration, known: known, remaining: true)
                    }
                    .opacity(focused ? 1 : 0.8)
                }
                .padding(.vertical, 10)
                .contentShape(.rect)
            }
        }
        .buttonStyle(PressStyle(scale: 1))
        .onMoveCommand { direction in
            guard known else { return }
            switch direction {
            case .left: player.seek(by: -10)
            case .right: player.seek(by: 10)
            default: break
            }
        }
        .accessibilityLabel("Position dans le morceau")
        .accessibilityValue(formatTime(player.clock.position))
        .accessibilityHint("Gauche ou droite : reculer ou avancer de 10 secondes")
    }
}

/// Le rail et sa part écoulée : seule vue (avec les temps) à suivre la position.
private struct ProgressTrack: View {
    var duration: Double
    var known: Bool
    var focused: Bool
    @Environment(Player.self) private var player
    @Environment(\.palette) private var rm

    var body: some View {
        let fraction = known ? progressFraction(player.clock.position, of: duration) : 0
        let height: CGFloat = focused ? 16 : 8
        GeometryReader { geo in
            let x = geo.size.width * fraction
            ZStack(alignment: .leading) {
                Capsule().fill(onPlayer.opacity(focused ? 0.28 : 0.18))
                Capsule().fill(focused ? rm.accent : onPlayer.opacity(0.9))
                    .frame(width: max(height, x))
                if focused {
                    Circle()
                        .fill(onPlayer)
                        .frame(width: 34, height: 34)
                        .shadow(color: .black.opacity(0.4), radius: 8, y: 3)
                        .offset(x: x - 17)
                }
            }
            .frame(height: height)
            .frame(maxHeight: .infinity)
        }
        .frame(height: 34)
        .animation(.easeOut(duration: 0.18), value: focused)
        .animation(.linear(duration: 0.25), value: fraction)
    }
}

/// Un temps de la barre de progression : écoulé, ou restant (« -2:31 »).
private struct ProgressTime: View {
    var duration: Double
    var known: Bool
    var remaining: Bool
    @Environment(Player.self) private var player

    var body: some View {
        let shown = player.clock.position
        let text = if remaining {
            known ? "-" + formatTime(max(0, duration - shown.rounded(.down))) : "--:--"
        } else {
            formatTime(shown)
        }
        Text(text)
            .font(.rm(.mono, size: 13, weight: .medium))
            .foregroundStyle(onPlayer.opacity(0.7))
            .monospacedDigit()
            .frame(minWidth: 160, alignment: remaining ? .trailing : .leading)
    }
}

/// Ce que fait le bouton de lecture : « Pause » pendant la lecture, « Lecture » sinon.
func playLabel(_ playing: Bool) -> String {
    playing ? String(localized: "Pause", comment: "Bouton : mettre en pause") : String(localized: "Lecture", comment: "Bouton : lancer la lecture")
}

/// Le contenu du disque de lecture : l'icône lecture/pause en `ink`, ou un indicateur pendant le
/// chargement. Le disque lui-même (taille, fond) est posé par l'appelant.
struct PlayPauseGlyph: View {
    var playing: Bool
    var buffering: Bool
    var iconSize: CGFloat
    var ink: Color = .nightInk

    var body: some View {
        if buffering && !playing {
            ProgressView().tint(ink)
        } else {
            Image(systemName: playing ? "pause.fill" : "play.fill")
                .font(.system(size: iconSize, weight: .bold))
                .foregroundStyle(ink)
                .contentTransition(.symbolEffect(.replace))
        }
    }
}

/// Aléatoire, −10 s, précédent, lecture, suivant, +10 s, répéter : des plus discrètes (les modes,
/// aux bouts) à la plus marquée (la lecture, au centre). `playFocus` : le focus posé sur la
/// lecture à l'ouverture du lecteur.
struct PlayerControlsRow: View {
    var playFocus: FocusState<Bool>.Binding
    @Environment(Player.self) private var player

    var body: some View {
        let playing = player.isPlaying
        let seekable = player.duration > 0
        HStack(spacing: 22) {
            PlayerRoundButton(
                "shuffle",
                label: player.shuffle ? String(localized: "Désactiver la lecture aléatoire") : String(localized: "Lecture aléatoire"),
                size: 76, active: player.shuffle
            ) { player.toggleShuffle() }
            PlayerRoundButton("gobackward.10", label: String(localized: "Reculer de 10 secondes"), size: 76, enabled: seekable) {
                player.seek(by: -10)
            }
            PlayerRoundButton(label: String(localized: "Précédent", comment: "Bouton : morceau précédent"), size: 88) {
                player.previous()
            } glyph: {
                TrackSkipGlyph(forward: false, size: 34)
            }
            PlayDisc(playing: playing)
                .focused(playFocus)
                .padding(.horizontal, 10)
            PlayerRoundButton(label: String(localized: "Suivant", comment: "Bouton : morceau suivant"), size: 88, enabled: player.hasNext) {
                player.next()
            } glyph: {
                TrackSkipGlyph(forward: true, size: 34)
            }
            PlayerRoundButton("goforward.10", label: String(localized: "Avancer de 10 secondes"), size: 76, enabled: seekable) {
                player.seek(by: 10)
            }
            PlayerRoundButton(
                player.repeatMode == .one ? "repeat.1" : "repeat",
                label: repeatLabel(player.repeatMode),
                size: 76, active: player.repeatMode != .off
            ) { player.cycleRepeat() }
        }
    }
}

/// Lecture : le plus grand disque de la rangée, voilé au repos ; survolé, blanc, icône sombre,
/// comme les autres boutons.
private struct PlayDisc: View {
    var playing: Bool
    @Environment(Player.self) private var player
    @Environment(\.palette) private var rm

    var body: some View {
        Button { player.togglePlay() } label: {
            FocusAware { focused in
                PlayPauseGlyph(playing: playing, buffering: player.isBuffering, iconSize: 44, ink: focused ? .nightInk : onPlayer)
                    .frame(width: 124, height: 124)
                    .background(focused ? onPlayer : onPlayer.opacity(0.16), in: .circle)
                    .overlay(Circle().strokeBorder(onPlayer.opacity(focused ? 0 : 0.22), lineWidth: 2))
                    .focusLift(focused, scale: 1.12)
                    .padding(.bottom, 16)
            }
        }
        .buttonStyle(PressStyle(scale: 0.92))
        .accessibilityLabel(playLabel(player.isStarted))
    }
}

/// Ce que fait le bouton répéter, selon le mode en cours.
private func repeatLabel(_ mode: RepeatMode) -> String {
    switch mode {
    case .off: String(localized: "Répéter")
    case .all: String(localized: "Répéter le titre")
    case .one: String(localized: "Ne plus répéter")
    }
}

/// Morceau suivant (ou précédent, `forward` faux) : le triangle plein et arrondi de la lecture, et
/// une barre fine (celle de `forward.end` ; le symbole plein du système a une barre épaisse).
struct TrackSkipGlyph: View {
    var forward: Bool
    var size: CGFloat

    var body: some View {
        HStack(spacing: size * 0.08) {
            Image(systemName: "play.fill").font(.system(size: size, weight: .medium))
            Capsule().frame(width: size * 0.12, height: size * 0.86)
        }
        .scaleEffect(x: forward ? 1 : -1)
    }
}

/// Le volume de l'appareil du réseau qui joue (0 à 100) : survolé, ← et → le baissent ou le
/// montent de 5, le clic coupe ou rend le son.
struct RemoteVolume: View {
    @Environment(Player.self) private var player
    @Environment(\.palette) private var rm
    /// Le niveau d'avant la coupure, pour le rendre d'un clic.
    @State private var beforeMute = 0

    var body: some View {
        let volume = player.remoteVolume
        let level = volume ?? 0
        Button {
            if level == 0 {
                set(beforeMute > 0 ? beforeMute : 33)
            } else {
                beforeMute = level
                set(0)
            }
        } label: {
            FocusAware { focused in
                HStack(spacing: 18) {
                    Image(systemName: speakerIcon(level))
                        .font(.system(size: 28, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 44)
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule().fill(onPlayer.opacity(0.2))
                            Capsule().fill(focused ? rm.accent : onPlayer.opacity(0.85))
                                .frame(width: geo.size.width * Double(level) / 100)
                        }
                    }
                    .frame(width: 220, height: 10)
                    Text("\(level)")
                        .font(.rm(.mono, size: 12, weight: .medium))
                        .monospacedDigit()
                        .frame(width: 70, alignment: .trailing)
                }
                .foregroundStyle(onPlayer.opacity(volume == nil ? 0.4 : 0.9))
                .padding(.horizontal, 26)
                .frame(height: 76)
                .background(.white.opacity(focused ? 0.16 : 0.06), in: Capsule())
                .focusLift(focused, scale: 1.05)
            }
        }
        .buttonStyle(PressStyle())
        .disabled(volume == nil)
        .onMoveCommand { direction in
            switch direction {
            case .left: set(level - 5)
            case .right: set(level + 5)
            default: break
            }
        }
        .accessibilityLabel("Volume")
        .accessibilityValue("\(level)")
    }

    private func set(_ value: Int) {
        let v = min(max(value, 0), 100)
        guard player.remoteVolume != nil, v != player.remoteVolume else { return }
        player.setRemoteVolume(v)
    }

    private func speakerIcon(_ level: Int) -> String {
        if level == 0 { return "speaker.slash.fill" }
        return level < 50 ? "speaker.wave.1.fill" : "speaker.wave.3.fill"
    }
}
