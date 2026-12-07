import SwiftUI

// Les boutons de l'app, à la télécommande. Le focus doit se voir de loin : le bouton survolé
// grossit, s'éclaire et projette une ombre ; l'appui l'enfonce à peine. Les icônes sont des noms
// de SF Symbols.
//
// Un style de bouton personnalisé n'a aucun effet de focus du système : chaque bouton dessine le
// sien, en lisant `isFocused` dans son contenu (`FocusAware`).

/// Appui commun aux boutons de l'app : un léger enfoncement, sans autre décor.
struct PressStyle: ButtonStyle {
    var scale: CGFloat = 0.96

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Donne à son contenu le focus du bouton qui l'entoure.
///
/// `Button { … } label: { FocusAware { focused in … } }`
struct FocusAware<Content: View>: View {
    @ViewBuilder var content: (Bool) -> Content

    @Environment(\.isFocused) private var focused

    var body: some View { content(focused) }
}

extension View {
    /// L'élément survolé se soulève : il grossit et projette une ombre.
    func focusLift(_ focused: Bool, scale: CGFloat = 1.06, shadow: Color = .black) -> some View {
        self
            .scaleEffect(focused ? scale : 1)
            .shadow(color: shadow.opacity(focused ? 0.5 : 0), radius: focused ? 26 : 0, y: focused ? 16 : 0)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: focused)
    }

    /// Une ligne survolée (serveur trouvé, réglage) : voile clair et liseré d'accent, sans changer
    /// de taille (elle reste alignée sur ses voisines).
    func focusRow(_ focused: Bool, cornerRadius: CGFloat = 20) -> some View {
        modifier(FocusRow(focused: focused, cornerRadius: cornerRadius))
    }
}

private struct FocusRow: ViewModifier {
    var focused: Bool
    var cornerRadius: CGFloat

    @Environment(\.palette) private var rm

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(.white.opacity(focused ? 0.14 : 0), in: shape)
            .overlay(shape.strokeBorder(rm.accent.opacity(focused ? 0.8 : 0), lineWidth: 3))
            .animation(.easeOut(duration: 0.18), value: focused)
    }
}

/// Bouton principal : pilule d'accent, 80 pt de haut.
///
/// - `icon` / `trailingIcon` : SF Symbols avant / après le texte.
/// - `busy` : une roue remplace le contenu et l'appui ne fait plus rien. Le bouton reste
///   sélectionnable : le désactiver ferait sauter le focus ailleurs pendant l'attente.
/// - `wide` : occupe toute la largeur offerte.
///
/// Au repos, accent atténué ; survolé, accent plein qui se soulève avec un halo de sa couleur.
/// Désactivé (rien à valider), voile de verre : la télécommande ne s'y arrête pas.
struct PrimaryButton: View {
    var text: String
    var icon: String? = nil
    var trailingIcon: String? = nil
    var enabled: Bool = true
    var busy: Bool = false
    var wide: Bool = false
    var action: () -> Void

    init(
        _ text: String, icon: String? = nil, trailingIcon: String? = nil,
        enabled: Bool = true, busy: Bool = false, wide: Bool = false, action: @escaping () -> Void
    ) {
        self.text = text; self.icon = icon; self.trailingIcon = trailingIcon
        self.enabled = enabled; self.busy = busy; self.wide = wide; self.action = action
    }

    @Environment(\.palette) private var rm

    var body: some View {
        Button {
            if !busy { action() }
        } label: {
            FocusAware { focused in
                let bg: Color = !enabled ? .white.opacity(0.06) : focused ? rm.accent : rm.accent.opacity(0.32)
                let fg: Color = !enabled ? .white.opacity(0.36) : focused ? rm.onAccent : rm.accentText
                HStack(spacing: 0) {
                    if busy {
                        ProgressView().tint(fg)
                    } else {
                        if let icon {
                            Image(systemName: icon).font(.system(size: 30, weight: .semibold))
                            Spacer().frame(width: 12)
                        }
                        Text(text).rmStyle(.labelLarge).lineLimit(1)
                        if let trailingIcon {
                            Spacer().frame(width: 14)
                            Image(systemName: trailingIcon).font(.system(size: 28, weight: .bold))
                        }
                    }
                }
                .foregroundStyle(fg)
                .padding(.horizontal, 44)
                .frame(maxWidth: wide ? .infinity : nil, minHeight: 80, maxHeight: 80)
                .background(bg, in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(enabled ? 0 : 0.12), lineWidth: 2))
                .focusLift(focused, scale: wide ? 1.03 : 1.06, shadow: rm.accent)
                .animation(.easeInOut(duration: 0.22), value: enabled)
            }
        }
        .buttonStyle(PressStyle())
        .disabled(!enabled)
    }
}

/// Bouton secondaire : voile clair et contour fin au repos ; survolé, il devient blanc, texte
/// sombre, comme les boutons de tvOS. `tint` : couleur du texte et de l'icône au repos ; `wide` :
/// toute la largeur offerte.
struct GhostButton: View {
    var text: String
    var icon: String? = nil
    var tint: Color? = nil
    var wide: Bool = false
    var action: () -> Void

    init(_ text: String, icon: String? = nil, tint: Color? = nil, wide: Bool = false, action: @escaping () -> Void) {
        self.text = text; self.icon = icon; self.tint = tint; self.wide = wide; self.action = action
    }

    @Environment(\.palette) private var rm

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                HStack(spacing: 14) {
                    if let icon { Image(systemName: icon).font(.system(size: 28, weight: .medium)) }
                    Text(text).rmStyle(.titleSmall).lineLimit(1).truncationMode(.tail)
                }
                .foregroundStyle(focused ? Color.nightInk : (tint ?? rm.label))
                .padding(.horizontal, 40)
                .frame(maxWidth: wide ? .infinity : nil, minHeight: 80, maxHeight: 80)
                .background(focused ? Color.softWhite : .white.opacity(0.08), in: Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(focused ? 0 : 0.16), lineWidth: 2))
                .focusLift(focused, scale: wide ? 1.03 : 1.06)
            }
        }
        .buttonStyle(PressStyle())
    }
}

/// Action en texte seul (« Tout voir », « Changer ») : texte d'accent ; survolée, pilule blanche
/// et texte sombre.
struct TextAction: View {
    var text: String
    var color: Color? = nil
    var style: RMTextStyle = .labelLarge
    var action: () -> Void

    init(_ text: String, color: Color? = nil, style: RMTextStyle = .labelLarge, action: @escaping () -> Void) {
        self.text = text; self.color = color; self.style = style; self.action = action
    }

    @Environment(\.palette) private var rm

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                Text(text)
                    .rmStyle(style)
                    .foregroundStyle(focused ? Color.nightInk : (color ?? rm.accentText))
                    .padding(.horizontal, 24)
                    .padding(.vertical, 12)
                    .background(focused ? Color.softWhite : .clear, in: Capsule())
                    .focusLift(focused, scale: 1.08)
            }
        }
        .buttonStyle(PressStyle(scale: 0.94))
    }
}
