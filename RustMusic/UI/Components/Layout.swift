import SwiftUI

// MARK: - Titres

/// Surtitre d'accent en petites capitales espacées (« À SUIVRE », « DISQUE 2 », « ARTISTE ») :
/// le labelSmall du thème en demi-gras. Les en-têtes d'affiche l'espacent davantage (0,16 em).
struct Overline: View {
    var text: String
    var color: Color?
    /// Interlettrage, en em.
    var tracking: CGFloat = 0.14
    /// Taille, en points d'iOS (agrandie de `tvTextScale`).
    var size: CGFloat = 11
    @Environment(\.palette) private var rm

    init(_ text: String, color: Color? = nil, tracking: CGFloat = 0.14, size: CGFloat = 11) {
        self.text = text
        self.color = color
        self.tracking = tracking
        self.size = size
    }

    var body: some View {
        Text(text.uppercased())
            .font(.rm(.text, size: size, weight: .semibold, relativeTo: .caption))
            .tracking(tracking * size * tvTextScale)
            .foregroundStyle(color ?? rm.accentText)
    }
}

/// Libellé gris d'un groupe (« SUR CE RÉSEAU », « QUALITÉ D'ÉCOUTE ») : le labelSmall du thème tel quel.
struct GroupLabel: View {
    var text: String
    @Environment(\.palette) private var rm

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .rmStyle(.labelSmall)
            .foregroundStyle(rm.heading)
    }
}

/// Le chevron d'une ligne qui ouvre une page ou une liste (« › » à droite), discret
/// (`color`, `rm.tertiary` par défaut).
struct DisclosureChevron: View {
    var color: Color?
    @Environment(\.palette) private var rm

    init(color: Color? = nil) { self.color = color }

    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 24, weight: .semibold))
            .foregroundStyle(color ?? rm.tertiary)
            .accessibilityHidden(true)
    }
}
