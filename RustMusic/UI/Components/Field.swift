import SwiftUI
import UIKit

/// Champ de saisie de l'app : libellé (et icône) au-dessus, champ de tvOS dessous.
///
/// Sur Apple TV, un champ choisi ouvre le clavier plein écran du système (ou celui de l'iPhone
/// à proximité) : on garde donc le champ du système, qui sait déjà se soulever au focus et
/// proposer les identifiants enregistrés (`contentType`), et on l'habille seulement.
///
/// - `prompt` : l'exemple grisé dans le champ vide (le libellé sinon).
/// - `password` : texte masqué.
/// - `mono` : chiffres et lettres en chasse fixe (codes).
/// - `onSubmit` : la touche « OK » du clavier.
/// - `focus` : pour suivre ou déplacer le focus de l'extérieur ; `autofocus` : le champ prend le
///   focus à son apparition (le premier champ d'une étape).
///
/// ```swift
/// Field(text: $login, label: "Nom d'utilisateur", icon: "person.fill", contentType: .username)
/// ```
struct Field: View {
    @Binding var text: String
    var label: String
    var icon: String?
    var prompt: String?
    var password: Bool
    var mono: Bool
    var keyboard: UIKeyboardType
    var contentType: UITextContentType?
    var capitalization: TextInputAutocapitalization
    var autocorrect: Bool
    var focus: FocusState<Bool>.Binding?
    var autofocus: Bool
    var onSubmit: () -> Void

    init(
        text: Binding<String>, label: String, icon: String? = nil, prompt: String? = nil, password: Bool = false,
        mono: Bool = false, keyboard: UIKeyboardType = .default, contentType: UITextContentType? = nil,
        capitalization: TextInputAutocapitalization = .sentences, autocorrect: Bool = true,
        focus: FocusState<Bool>.Binding? = nil, autofocus: Bool = false, onSubmit: @escaping () -> Void = {}
    ) {
        _text = text
        self.label = label; self.icon = icon; self.prompt = prompt; self.password = password; self.mono = mono
        self.keyboard = keyboard; self.contentType = contentType; self.capitalization = capitalization
        self.autocorrect = autocorrect && !password; self.focus = focus; self.autofocus = autofocus
        self.onSubmit = onSubmit
    }

    @Environment(\.palette) private var rm
    @FocusState private var ownFocus: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 22, weight: .semibold))
                }
                Text(label).rmStyle(.labelMedium)
            }
            .foregroundStyle(rm.secondary)
            .padding(.leading, 6)
            .accessibilityHidden(true)

            Group {
                if password {
                    SecureField(label, text: $text, prompt: Text(prompt ?? label))
                } else {
                    TextField(label, text: $text, prompt: Text(prompt ?? label))
                }
            }
            .font(mono ? .rm(.mono, size: 16, weight: .semibold) : .rm(.bodyLarge))
            // Survolé, le champ de tvOS devient une plaque claire : le texte passe en sombre
            .foregroundStyle((focus ?? $ownFocus).wrappedValue ? Color.nightInk : rm.label)
            .keyboardType(keyboard)
            .textContentType(contentType)
            .textInputAutocapitalization(password ? .never : capitalization)
            .autocorrectionDisabled(!autocorrect)
            .onSubmit(onSubmit)
            .focused(focus ?? $ownFocus)
            .accessibilityLabel(label)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 8)
        .task { if autofocus { (focus ?? $ownFocus).wrappedValue = true } }
    }
}
