import CoreImage.CIFilterBuiltins
import SwiftUI

// Les pièces des rubriques des réglages, à la télécommande : groupes titrés, lignes (affichées ou
// à choisir), choix cochés, interrupteurs, code QR ; puis les dates du serveur.

// MARK: - Groupes et lignes

/// Un groupe de lignes : son libellé en tête, une note discrète dessous.
struct SettingsGroup<Content: View>: View {
    var title: String?
    var note: String?
    @ViewBuilder var content: Content

    @Environment(\.palette) private var rm

    init(_ title: String? = nil, note: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.note = note
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title {
                GroupLabel(title).padding(.leading, 30).padding(.bottom, 8)
            }
            content
            if let note {
                Text(note)
                    .rmStyle(.bodySmall)
                    .foregroundStyle(rm.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 30)
                    .padding(.top, 8)
            }
        }
        .focusSection()
    }
}

/// Le contenu d'une ligne : icône (ou `leading`), titre, sous-titre, et ce qu'on met à droite.
/// `focused` : survolée (voile clair, liseré d'accent, à peine agrandie).
struct SettingsRowContent<Leading: View, Trailing: View>: View {
    var title: String
    var subtitle: String?
    var titleColor: Color?
    var focused = false
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    @Environment(\.palette) private var rm

    var body: some View {
        HStack(spacing: 28) {
            leading
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .rmStyle(.bodyLarge)
                    .foregroundStyle(titleColor ?? rm.label)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .rmStyle(.bodySmall)
                        .foregroundStyle(rm.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, 30)
        .padding(.vertical, 22)
        .frame(minHeight: 100)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 26, style: .continuous))
        .focusRow(focused, cornerRadius: 26)
        .scaleEffect(focused ? 1.02 : 1)
        .animation(.easeOut(duration: 0.18), value: focused)
    }
}

/// L'icône d'une ligne de réglage (rien si `symbol` est nil).
struct SettingIcon: View {
    var symbol: String?
    var tint: Color?

    @Environment(\.palette) private var rm

    init(_ symbol: String?, tint: Color? = nil) {
        self.symbol = symbol
        self.tint = tint
    }

    var body: some View {
        if let symbol {
            Image(systemName: symbol)
                .font(.system(size: 32, weight: .medium))
                .foregroundStyle(tint ?? rm.accentText)
                .frame(width: 50)
        }
    }
}

/// Une ligne de réglage affichée (rien à choisir).
struct SettingRow<Trailing: View>: View {
    var title: String
    var subtitle: String?
    var icon: String?
    @ViewBuilder var trailing: Trailing

    init(_ title: String, subtitle: String? = nil, icon: String?, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.trailing = trailing()
    }

    var body: some View {
        SettingsRowContent(title: title, subtitle: subtitle) { SettingIcon(icon) } trailing: { trailing }
    }
}

extension SettingRow where Trailing == EmptyView {
    init(_ title: String, subtitle: String? = nil, icon: String?) {
        self.init(title, subtitle: subtitle, icon: icon) { EmptyView() }
    }
}

/// Une ligne qu'on choisit à la télécommande.
struct SettingButton<Leading: View, Trailing: View>: View {
    var title: String
    var subtitle: String?
    var titleColor: Color?
    var selected = false
    var action: () -> Void
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: (_ focused: Bool) -> Trailing

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                SettingsRowContent(title: title, subtitle: subtitle, titleColor: titleColor, focused: focused) {
                    leading
                } trailing: {
                    trailing(focused)
                }
            }
        }
        .buttonStyle(PressStyle(scale: 0.99))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension SettingButton where Leading == SettingIcon {
    init(
        _ title: String, subtitle: String? = nil, icon: String?, titleColor: Color? = nil, selected: Bool = false,
        action: @escaping () -> Void, @ViewBuilder trailing: @escaping (_ focused: Bool) -> Trailing
    ) {
        self.init(
            title: title, subtitle: subtitle, titleColor: titleColor, selected: selected, action: action,
            leading: { SettingIcon(icon, tint: titleColor) }, trailing: trailing
        )
    }
}

extension SettingButton where Leading == SettingIcon, Trailing == SettingsChevron {
    /// Une ligne qui ouvre quelque chose (feuille, page) : chevron à droite.
    init(_ title: String, subtitle: String? = nil, icon: String?, titleColor: Color? = nil, action: @escaping () -> Void) {
        self.init(title, subtitle: subtitle, icon: icon, titleColor: titleColor, action: action) { _ in SettingsChevron() }
    }
}

/// Le chevron d'une ligne qui ouvre quelque chose.
struct SettingsChevron: View {
    var body: some View { DisclosureChevron() }
}

/// Un choix parmi d'autres : coché quand il est retenu.
struct ChoiceRow: View {
    var title: String
    var subtitle: String?
    var icon: String?
    var selected: Bool
    var action: () -> Void

    @Environment(\.palette) private var rm

    init(_ title: String, subtitle: String? = nil, icon: String? = nil, selected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.subtitle = subtitle
        self.icon = icon
        self.selected = selected
        self.action = action
    }

    var body: some View {
        SettingButton(title, subtitle: subtitle, icon: icon, titleColor: selected ? rm.accentText : nil, selected: selected, action: action) { _ in
            Image(systemName: "checkmark")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(rm.accentText)
                .opacity(selected ? 1 : 0)
                .frame(width: 44)
        }
    }
}

/// Un interrupteur : la ligne entière le bascule.
struct ToggleRow<Leading: View>: View {
    var title: String
    var subtitle: String?
    var isOn: Bool
    var onChange: (Bool) -> Void
    @ViewBuilder var leading: Leading

    var body: some View {
        SettingButton(title: title, subtitle: subtitle, selected: isOn, action: { onChange(!isOn) }, leading: { leading }) { _ in
            SwitchMark(isOn: isOn)
        }
        .accessibilityValue(isOn ? String(localized: "Activé") : String(localized: "Désactivé"))
    }
}

extension ToggleRow where Leading == SettingIcon {
    init(_ title: String, subtitle: String? = nil, icon: String?, isOn: Bool, onChange: @escaping (Bool) -> Void) {
        self.init(title: title, subtitle: subtitle, isOn: isOn, onChange: onChange) { SettingIcon(icon) }
    }
}

/// L'interrupteur dessiné à droite d'une `ToggleRow`.
private struct SwitchMark: View {
    var isOn: Bool
    @Environment(\.palette) private var rm

    var body: some View {
        Capsule()
            .fill(isOn ? rm.accent : .white.opacity(0.18))
            .frame(width: 96, height: 56)
            .overlay(alignment: isOn ? .trailing : .leading) {
                Circle().fill(.white).padding(5)
            }
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isOn)
    }
}

/// Une ligne « indisponible » : le message de l'échec et de quoi relancer.
struct SettingsFailedRow<Value>: View {
    var title: String
    var icon: String?
    var loader: Loader<Value>

    var body: some View {
        SettingButton(title, subtitle: loader.error, icon: icon, action: { loader.reload() }) { _ in
            Image(systemName: "arrow.clockwise").font(.system(size: 28, weight: .semibold))
        }
    }
}

/// L'attente d'une rubrique, sur une ligne.
struct SettingsLoadingRow: View {
    @Environment(\.palette) private var rm

    var body: some View {
        ProgressView()
            .tint(rm.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 30)
    }
}

// MARK: - Code QR

/// Une adresse en code QR, à ouvrir avec l'appareil photo d'un téléphone : la télé n'a pas de
/// navigateur. Modules noirs sur fond blanc (les lecteurs lisent mal l'inverse), bords nets.
struct QRCodeView: View {
    var url: String
    var size: CGFloat = 300

    var body: some View {
        Group {
            if let image = Self.image(url) {
                Image(decorative: image, scale: 1)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
            } else {
                Color.white
            }
        }
        .frame(width: size, height: size)
        .padding(size * 0.07)
        .background(.white, in: .rect(cornerRadius: size * 0.06, style: .continuous))
        .accessibilityLabel(String(localized: "Code QR", comment: "VoiceOver : code QR à scanner avec un téléphone"))
    }

    /// Le code QR de `text`, un pixel par module (correction moyenne).
    static func image(_ text: String) -> CGImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        return CIContext().createCGImage(output, from: output.extent)
    }
}

/// Un code QR et ce qu'il ouvre : la consigne, puis l'adresse en clair.
struct QRCodeBlock: View {
    var url: String
    var message: String

    @Environment(\.palette) private var rm

    var body: some View {
        HStack(alignment: .center, spacing: 50) {
            QRCodeView(url: url)
            VStack(alignment: .leading, spacing: 16) {
                Text(message)
                    .rmStyle(.bodyLarge)
                    .foregroundStyle(rm.soft)
                    .fixedSize(horizontal: false, vertical: true)
                Text(url.components(separatedBy: "://").last ?? url)
                    .font(.rm(.mono, size: 12, weight: .regular, relativeTo: .caption))
                    .foregroundStyle(rm.secondary)
                    .lineLimit(2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Dates du serveur

/// « 2026-12-03T15:02:24Z » : l'ISO 8601 du serveur.
nonisolated private let isoStrategy = Date.ISO8601FormatStyle()
/// La même, avec les fractions de seconde.
nonisolated private let isoFractionalStrategy = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
/// « 2026-12-03 19:19:25 », en UTC, sans fuseau : le format de SQLite.
nonisolated private let sqliteStrategy = Date.ISO8601FormatStyle(dateTimeSeparator: .space, timeZone: .gmt)
    .year().month().day().time(includingFractionalSeconds: false)

/// Un instant donné par le serveur, en ISO 8601 ou au format de SQLite (UTC) ; nil s'il est
/// absent ou illisible.
nonisolated func parseServerTime(_ s: String?) -> Date? {
    guard let s, !s.isEmpty else { return nil }
    if let d = try? isoStrategy.parse(s) { return d }
    if let d = try? isoFractionalStrategy.parse(s) { return d }
    // Les 19 premiers caractères (« T » ou espace entre la date et l'heure) : sans fractions ni fuseau
    return try? sqliteStrategy.parse(String(s.replacingOccurrences(of: "T", with: " ").prefix(19)))
}

/// « à l'instant », « il y a 12 min », « il y a 3 h », « il y a 4 j », « il y a 2 mois ».
nonisolated func relativeServerTime(_ s: String?, now: Date = .now) -> String? {
    guard let t = parseServerTime(s) else { return nil }
    let minutes = Int(now.timeIntervalSince(t) / 60)
    let hours = minutes / 60
    let days = hours / 24
    if minutes < 1 { return String(localized: "à l'instant", comment: "Il y a moins d'une minute (dernier scan, appareil actif)") }
    if minutes < 60 { return String(localized: "il y a \(minutes) min", comment: "Temps écoulé, en minutes abrégées") }
    if hours < 24 { return String(localized: "il y a \(hours) h", comment: "Temps écoulé, en heures abrégées") }
    if days < 30 { return String(localized: "il y a \(days) j", comment: "Temps écoulé, en jours abrégés") }
    return String(localized: "il y a \(days / 30) mois", comment: "Temps écoulé, en mois")
}
