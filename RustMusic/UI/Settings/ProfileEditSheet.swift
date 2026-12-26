import SwiftUI

/// Le nom, l'icône et la couleur d'un profil. Une photo envoyée depuis l'ordinateur passe devant
/// l'icône : en choisir une la retire, à l'enregistrement seulement.
struct ProfileEditSheet: View {
    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav
    @Environment(\.palette) private var rm
    @Environment(\.dismiss) private var dismiss
    @State private var draft: ProfileDraft
    @State private var busy = false
    @State private var error: String?

    init(profil: Profil) { _draft = State(initialValue: ProfileDraft(profil)) }

    private var color: Color { Color(hexString: draft.color) ?? rm.accent }

    var body: some View {
        let note = error ?? (draft.removesAvatar ? String(localized: "La photo actuelle sera retirée à l'enregistrement.") : nil)
        PlayerSheet(
            icon: "pencil", title: String(localized: "Modifier le profil"),
            subtitle: note, subtitleColor: error != nil ? rm.danger : nil
        ) {
            VStack(alignment: .leading, spacing: 36) {
                HStack(spacing: 40) {
                    ProfileAvatar(draft.preview).frame(width: 130, height: 130).accessibilityHidden(true)
                    Field(text: $draft.name, label: String(localized: "Nom"), capitalization: .words)
                }
                .focusSection()
                LazyVGrid(columns: Array(repeating: GridItem(.fixed(80), spacing: 28), count: 7), alignment: .leading, spacing: 24) {
                    ForEach(ProfileFaceChoice.all(for: draft.profil)) { faceButton($0) }
                }
                .focusSection()
                ColorSwatches(selected: color.hexString) { draft.color = $0 }
                    .focusSection()
                HStack(spacing: 30) {
                    GhostButton(String(localized: "Annuler")) { dismiss() }
                    PrimaryButton(String(localized: "Enregistrer"), enabled: draft.isValid, busy: busy, action: save)
                }
                .frame(maxWidth: .infinity)
                .focusSection()
            }
            .frame(width: 900)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: draft) {
            error = nil
            if draft.name.count > profileNameLength.upperBound { draft.name = String(draft.name.prefix(profileNameLength.upperBound)) }
        }
        .interactiveDismissDisabled(busy)
    }

    /// Un choix : un disque voilé, ou à la couleur du profil quand c'est le sien.
    private func faceButton(_ choice: ProfileFaceChoice) -> some View {
        let active = draft.face == choice
        return Button { draft.face = choice } label: {
            FocusAware { focused in
                ZStack {
                    Circle().fill(active ? color : rm.label.opacity(0.1))
                    switch choice {
                    case .avatar: ProfileAvatar(draft.profil).padding(active ? 6 : 0)
                    case .letter: Text(firstGrapheme(draft.name)?.uppercased() ?? "?").font(.rm(.text, size: 17, weight: .bold))
                    case .icon(let id): Image(systemName: profileIcons.first { $0.id == id }?.symbol ?? "music.note").font(.system(size: 32, weight: .medium))
                    }
                }
                .foregroundStyle(active ? color.faceInk : rm.soft)
                .overlay { Circle().strokeBorder(active ? .white : .clear, lineWidth: 4) }
                .frame(width: 80, height: 80)
                .focusLift(focused, scale: 1.2, shadow: active ? color : .white)
            }
        }
        .buttonStyle(PressStyle(scale: 0.9))
        .accessibilityLabel(choice.label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private func save() {
        guard draft.isValid, !busy else { return }
        busy = true
        error = nil
        Task {
            do {
                try await draft.save(repository)
                nav.show(String(localized: "Profil modifié"))
                dismiss()
            } catch {
                self.error = error.readable
            }
            busy = false
        }
    }
}
