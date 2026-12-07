import SwiftUI

/// Saisie d'un code : une case par caractère, en deux blocs, lisible de loin.
///
/// Un vrai champ, presque transparent, est posé sous les cases : c'est lui que la télécommande
/// sélectionne, et il ouvre le clavier plein écran de tvOS. Les cases montrent le code saisi, et
/// la case en cours s'allume tant que le champ a le focus. La touche « OK » du clavier valide
/// (`onDone`).
///
/// - `title` : le titre du clavier plein écran (« Code d'appairage »).
/// - `normalize` : ramène la saisie à ce que le serveur attend (chiffres, capitales…).
/// - `autofocus` : la saisie prend le focus à son apparition.
struct CodeInput: View {
    var title: String
    @Binding var code: String
    var length: Int
    var normalize: (String) -> String
    var numeric: Bool = false
    var autofocus: Bool = false
    var onDone: () -> Void

    @Environment(\.palette) private var rm
    @FocusState private var focused: Bool
    @State private var field = ""

    var body: some View {
        let chars = Array(code)
        let cell: CGFloat = length > 6 ? 64 : 92
        let gap: CGFloat = length > 6 ? 8 : 14
        ZStack {
            TextField(title, text: $field)
                .focused($focused)
                .keyboardType(numeric ? .numberPad : .asciiCapable)
                .textContentType(numeric ? .oneTimeCode : nil)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
                .onSubmit(onDone)
                .opacity(0.02)
                .accessibilityValue(code)

            HStack(spacing: 0) {
                ForEach(0..<length, id: \.self) { i in
                    // Peu d'espace entre les cases, un espace plus large entre les deux moitiés
                    if i > 0 { Spacer().frame(width: i == length / 2 ? gap * 3 : gap) }
                    CodeCell(
                        char: i < chars.count ? chars[i] : nil,
                        active: focused && i == min(chars.count, length - 1)
                    )
                    .frame(width: cell)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
        .frame(height: 100)
        .focusLift(focused, scale: 1.04, shadow: rm.accent)
        .onAppear { field = code }
        .task { if autofocus { focused = true } }
        .onChange(of: code) { _, new in if field != new { field = new } }
        .onChange(of: field) { _, value in
            let normalized = normalize(value)
            // Le champ suit toujours le code normalisé (pas de caractère refusé qui y traîne)
            if normalized != value { field = normalized }
            if normalized != code { code = normalized }
        }
    }
}

/// Une case du code : fond sombre, liseré discret, bordure d'accent sur la case en cours.
private struct CodeCell: View {
    var char: Character?
    var active: Bool

    @Environment(\.palette) private var rm

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let edge: Color = if active { rm.accent }
            else if char != nil { .white.opacity(0.18) }
            else { .white.opacity(0.08) }
        ZStack {
            if let char {
                Text(String(char))
                    .font(.rm(.mono, size: 20, weight: .semibold, relativeTo: .body))
                    .foregroundStyle(rm.label)
            } else {
                Circle().fill(rm.tertiary.opacity(active ? 1 : 0.6)).frame(width: 8, height: 8)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 100)
        .background(.black.opacity(active ? 0.4 : 0.28), in: shape)
        .overlay(shape.strokeBorder(edge, lineWidth: active ? 3 : 1.5))
        .animation(.easeOut(duration: 0.18), value: active)
    }
}

/// Petite indication sous une saisie de code.
struct CodeHint: View {
    var icon: String
    var text: String

    @Environment(\.palette) private var rm

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 22, weight: .medium))
            Text(text).rmStyle(.bodySmall)
            Spacer(minLength: 0)
        }
        .foregroundStyle(rm.tertiary)
        .padding(.leading, 6)
    }
}
