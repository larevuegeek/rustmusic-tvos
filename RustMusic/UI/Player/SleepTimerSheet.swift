import SwiftUI

/// Les durées et les textes de la minuterie (minutes, temps restant, heure d'arrêt).
nonisolated enum SleepTimes {
    /// Durées proposées, en minutes.
    static let presets = [5, 15, 30, 45, 60, 90]
    /// Bornes de la durée personnalisée, en minutes (12 h au plus).
    static let customRange = 5...720

    /// Temps restant, en entier : « 4:59 », « 1:29:59 ».
    static func clock(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return s >= 3600
            ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60)
            : String(format: "%d:%02d", s / 60, s % 60)
    }

    /// Temps restant, court, pour l'intérieur du bouton : « 4:59 », « 45 », « 1h29 ». Au-delà de
    /// dix minutes, les minutes sont arrondies au-dessus, la retenue passant aux heures (1:59:30 →
    /// « 2h00 », pas « 1h00 » comme sur Android).
    static func short(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        if s < 600 { return String(format: "%d:%02d", s / 60, s % 60) }
        let minutes = (s + 59) / 60
        if s < 3600 { return "\(minutes)" }
        return String(
            localized: "\(minutes / 60)h\(twoDigits(minutes % 60))",
            comment: "Temps restant de la minuterie, très court (« 1h29 ») : heures, puis minutes sur deux chiffres"
        )
    }

    /// « 20 min », « 1 h », « 1 h 15 ».
    static func label(_ minutes: Int) -> String {
        if minutes < 60 { return String(localized: "\(minutes) min", comment: "Durée de la minuterie, en minutes") }
        if minutes % 60 == 0 { return String(localized: "\(minutes / 60) h", comment: "Durée de la minuterie, en heures pleines") }
        return String(
            localized: "\(minutes / 60) h \(twoDigits(minutes % 60))",
            comment: "Durée de la minuterie (« 1 h 15 ») : heures, puis minutes sur deux chiffres"
        )
    }

    /// Le libellé d'une durée proposée : « 15 minutes », « 1 heure », « 1 h 30 ».
    static func presetLabel(_ minutes: Int) -> String {
        minutes < 60 ? String(localized: "\(minutes) minutes", comment: "Durée proposée par la minuterie")
            : minutes == 60 ? String(localized: "1 heure", comment: "Durée proposée par la minuterie") : label(minutes)
    }

    /// « 05 » : les minutes d'une heure, sur deux chiffres.
    private static func twoDigits(_ n: Int) -> String { String(format: "%02d", n) }

    /// L'heure d'arrêt dans `minutes` : « 23:15 ».
    static func until(_ minutes: Int, from now: Date = .now) -> String {
        now.addingTimeInterval(Double(minutes) * 60).formatted(date: .omitted, time: .shortened)
    }

    /// Pas du réglage : 5 min jusqu'à 2 h, puis 15 min (jusqu'à 12 h).
    static func stepUp(_ minutes: Int) -> Int { min(minutes < 120 ? minutes + 5 : minutes + 15, customRange.upperBound) }
    static func stepDown(_ minutes: Int) -> Int { max(minutes <= 120 ? minutes - 5 : minutes - 15, customRange.lowerBound) }

    /// Une durée personnalisée gardée, ramenée dans les bornes.
    static func clamp(_ minutes: Int) -> Int { min(max(minutes, customRange.lowerBound), customRange.upperBound) }
}

/// Une feuille du lecteur (minuterie, sortie audio), à la télé : un panneau centré, l'icône, le
/// titre et une phrase en tête, puis `content`.
struct PlayerSheet<Content: View>: View {
    var icon: String
    var title: String
    var subtitle: String?
    var subtitleColor: Color?
    @ViewBuilder var content: Content

    @Environment(\.palette) private var rm

    var body: some View {
        VStack(alignment: .leading, spacing: 44) {
            HStack(spacing: 30) {
                Image(systemName: icon)
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(rm.accentText)
                    .frame(width: 96, height: 96)
                    .background(rm.accent.opacity(0.18), in: .circle)
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).rmStyle(.headlineSmall)
                    if let subtitle {
                        Text(subtitle)
                            .rmStyle(.bodyMedium)
                            .foregroundStyle(subtitleColor ?? rm.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            content
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 30)
    }
}

/// Choix de la minuterie : une durée (le son baisse doucement à la fin), ou la fin du morceau.
struct SleepTimerSheet: View {
    @Environment(Player.self) private var player
    @Environment(SessionStore.self) private var store
    @Environment(Navigator.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @State private var custom = false

    var body: some View {
        Group {
            if custom {
                PlayerSheet(icon: "slider.horizontal.3", title: String(localized: "Durée personnalisée")) {
                    CustomDuration(initial: store.session.sleepCustomMin) { min in
                        store.update { $0.sleepCustomMin = min }
                        player.sleepIn(minutes: min)
                        close(stopsIn(min))
                    }
                }
                .transition(.opacity)
            } else {
                PlayerSheet(
                    icon: "moon.zzz.fill", title: String(localized: "Minuterie"),
                    subtitle: player.sleep == nil ? String(localized: "La musique s'arrête doucement à l'heure choisie.") : nil
                ) {
                    choices
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: custom)
        // Menu, dans la durée personnalisée : retour aux durées
        .onExitCommand(perform: custom ? { custom = false } : nil)
    }

    /// « Arrêt dans 20 min », une fois la minuterie lancée.
    private func stopsIn(_ minutes: Int) -> String {
        String(localized: "Arrêt dans \(SleepTimes.label(minutes))", comment: "La minuterie vient d'être lancée (« Arrêt dans 20 min »)")
    }

    private func close(_ message: String) {
        dismiss()
        nav.show(message)
    }

    /// Minuterie en cours, durées en tuiles, puis « Fin du morceau » et « Personnalisée ».
    private var choices: some View {
        let timer = player.sleep
        return VStack(spacing: 34) {
            if let timer {
                ActiveSleep(timer: timer) {
                    player.extendSleep(minutes: 5)
                } onCancel: {
                    player.cancelSleep()
                    close(String(localized: "Minuterie désactivée"))
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }

            // L'heure d'arrêt de chaque durée suit l'horloge tant que la feuille est ouverte
            TimelineView(.everyMinute) { context in
                VStack(spacing: 28) {
                    HStack(spacing: 20) {
                        ForEach(SleepTimes.presets, id: \.self) { min in
                            SleepTile(accessibility: SleepTimes.presetLabel(min), detail: String(localized: "jusqu'à \(SleepTimes.until(min, from: context.date))")) {
                                DurationText(minutes: min, size: 28)
                            } action: {
                                player.sleepIn(minutes: min)
                                close(stopsIn(min))
                            }
                        }
                    }
                    HStack(spacing: 24) {
                        let end = timer == .endOfTrack
                        SleepTile(
                            accessibility: String(localized: "Fin du morceau", comment: "Minuterie : s'arrêter à la fin du morceau"),
                            detail: trackEnd(context.date),
                            icon: end ? "checkmark.circle.fill" : "music.note",
                            selected: end
                        ) {
                            Text("Fin du morceau", comment: "Minuterie : s'arrêter à la fin du morceau")
                                .font(.rm(.text, size: 16, weight: .semibold))
                        } action: {
                            player.sleepAtEndOfTrack()
                            close(String(localized: "Arrêt à la fin du morceau"))
                        }
                        SleepTile(
                            accessibility: String(localized: "Personnalisée"),
                            detail: SleepTimes.label(store.session.sleepCustomMin),
                            icon: "slider.horizontal.3"
                        ) {
                            Text("Personnalisée")
                                .font(.rm(.text, size: 16, weight: .semibold))
                        } action: {
                            custom = true
                        }
                    }
                }
            }
        }
        .animation(.snappy, value: timer)
    }

    /// L'heure de fin du morceau en cours (« jusqu'à 17:16 »), s'il a une durée.
    private func trackEnd(_ now: Date) -> String? {
        guard player.duration > 0 else { return nil }
        let at = now.addingTimeInterval(max(0, player.duration - player.clock.position))
        return String(localized: "jusqu'à \(at.formatted(date: .omitted, time: .shortened))")
    }
}

/// La minuterie en cours : un anneau qui se vide, le temps restant en grand, l'heure d'arrêt,
/// puis « + 5 min » (minuterie à durée) et « Désactiver ».
private struct ActiveSleep: View {
    var timer: SleepTimer
    var onExtend: () -> Void
    var onCancel: () -> Void
    @Environment(Player.self) private var player
    @Environment(\.palette) private var rm

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 36, style: .continuous)
        HStack(spacing: 36) {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let (left, fraction, caption) = state(context.date)
                HStack(spacing: 30) {
                    ZStack {
                        ProgressRing(fraction: fraction, color: rm.accent, trackColor: rm.label.opacity(0.12), lineWidth: 9)
                        Image(systemName: timer == .endOfTrack ? "music.note" : "moon.fill")
                            .font(.system(size: 34, weight: .semibold))
                            .foregroundStyle(rm.accentText)
                    }
                    .frame(width: 116, height: 116)
                    .animation(.linear(duration: 1), value: fraction)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(SleepTimes.clock(left))
                            .font(.rm(.text, size: 36, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(rm.label)
                            .contentTransition(.numericText(countsDown: true))
                        Text(caption)
                            .rmStyle(.bodyMedium)
                            .foregroundStyle(rm.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if case .at = timer {
                GhostButton(SleepTimes.label(5), icon: "plus", action: onExtend)
                    .accessibilityLabel(String(localized: "Ajouter 5 minutes"))
            }
            GhostButton(String(localized: "Désactiver", comment: "Arrêter la minuterie"), icon: "xmark", tint: rm.danger, action: onCancel)
        }
        .padding(30)
        .background(rm.accent.opacity(0.1), in: shape)
        .overlay(shape.strokeBorder(rm.accent.opacity(0.3), lineWidth: 2))
    }

    /// Temps restant, part restante (pour l'anneau) et légende.
    private func state(_ now: Date) -> (TimeInterval, Double, String) {
        switch timer {
        case .at(let endsAt, let total):
            let left = max(0, endsAt.timeIntervalSince(now))
            let at = endsAt.formatted(date: .omitted, time: .shortened)
            return (left, total > 0 ? left / total : 0, String(localized: "jusqu'à \(at)"))
        case .endOfTrack:
            let d = player.duration
            let left = max(0, d - player.clock.position)
            return (left, d > 0 ? left / d : 0, String(localized: "Arrêt à la fin du morceau"))
        }
    }
}

/// « 15 min », « 1 h 30 » : les chiffres en grand, les unités en petit.
private struct DurationText: View {
    var minutes: Int
    var size: CGFloat
    var focused = false
    @Environment(\.palette) private var rm

    var body: some View {
        var text = AttributedString()
        for part in SleepTimes.label(minutes).split(separator: " ") {
            var piece = AttributedString(String(part))
            let digits = part.allSatisfy(\.isNumber)
            piece.font = digits
                ? .rm(.text, size: size, weight: .semibold)
                : .rm(.text, size: size * 0.5, weight: .semibold)
            if !text.characters.isEmpty { text += AttributedString(" ") }
            text += piece
        }
        return Text(text).lineLimit(1).minimumScaleFactor(0.6)
    }
}

/// Une tuile de la minuterie : son contenu en haut (durée, ou icône et titre), le détail
/// (« jusqu'à 23:15 ») dessous. `selected` : la minuterie en cours, en accent. Survolée, elle
/// devient blanche, texte sombre, et se soulève.
private struct SleepTile<Content: View>: View {
    var accessibility: String
    var detail: String?
    var icon: String? = nil
    var selected = false
    @ViewBuilder var content: Content
    var action: () -> Void
    @Environment(\.palette) private var rm

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
        Button(action: action) {
            FocusAware { focused in
                VStack(alignment: .leading, spacing: 8) {
                    if let icon {
                        Image(systemName: icon)
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundStyle(focused ? Color.nightInk : rm.accentText)
                            .frame(height: 44)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    content.foregroundStyle(focused ? Color.nightInk : rm.label)
                    if let detail {
                        Text(detail)
                            .font(.rm(.text, size: 12, weight: .medium))
                            .foregroundStyle(focused ? Color.nightInk.opacity(0.65) : selected ? rm.accentText : rm.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.vertical, 22)
                .background(focused ? Color.softWhite : selected ? rm.accent.opacity(0.16) : .white.opacity(0.07), in: shape)
                .overlay(shape.strokeBorder(selected && !focused ? rm.accent.opacity(0.55) : .white.opacity(focused ? 0 : 0.1), lineWidth: 2))
                .focusLift(focused, scale: 1.06)
            }
        }
        .buttonStyle(PressStyle(scale: 0.96))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
        .accessibilityValue(detail ?? "")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }
}

/// Durée personnalisée : la durée en grand entre « − » et « + » (appui long : défile vite),
/// l'heure d'arrêt dessous, et « Lancer la minuterie ».
private struct CustomDuration: View {
    var onStart: (Int) -> Void
    @State private var min: Int
    @Environment(\.palette) private var rm

    init(initial: Int, onStart: @escaping (Int) -> Void) {
        self.onStart = onStart
        _min = State(initialValue: SleepTimes.clamp(initial))
    }

    var body: some View {
        VStack(spacing: 50) {
            HStack(spacing: 60) {
                SleepStepButton(
                    icon: "minus", label: String(localized: "Moins", comment: "Raccourcir la durée de la minuterie"),
                    enabled: min > SleepTimes.customRange.lowerBound
                ) { min = SleepTimes.stepDown(min) }
                VStack(spacing: 6) {
                    Text(SleepTimes.label(min))
                        .font(.rm(.text, size: 44, weight: .regular))
                        .foregroundStyle(rm.label)
                        .lineLimit(1)
                        .contentTransition(.numericText(value: Double(min)))
                    TimelineView(.everyMinute) { context in
                        Text("jusqu'à \(SleepTimes.until(min, from: context.date))").rmStyle(.bodyLarge).foregroundStyle(rm.secondary)
                    }
                }
                .frame(width: 520)
                .animation(.snappy, value: min)
                SleepStepButton(
                    icon: "plus", label: String(localized: "Plus", comment: "Allonger la durée de la minuterie"),
                    enabled: min < SleepTimes.customRange.upperBound
                ) { min = SleepTimes.stepUp(min) }
            }
            .frame(maxWidth: .infinity)
            PrimaryButton(String(localized: "Lancer la minuterie"), icon: "moon.zzz.fill") { onStart(min) }
        }
    }
}

/// Bouton rond « − » / « + » : un clic fait un pas, un appui long défile (répétition native).
private struct SleepStepButton: View {
    var icon: String
    var label: String
    var enabled: Bool
    var step: () -> Void
    @Environment(\.palette) private var rm

    var body: some View {
        Button(action: step) {
            FocusAware { focused in
                Image(systemName: icon)
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(focused ? Color.nightInk : enabled ? rm.accentText : rm.secondary.opacity(0.4))
                    .frame(width: 110, height: 110)
                    .background(focused ? Color.softWhite : .white.opacity(enabled ? 0.08 : 0.04), in: .circle)
                    .focusLift(focused, scale: 1.1)
            }
        }
        .buttonStyle(PressStyle(scale: 0.92))
        .buttonRepeatBehavior(.enabled)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}
