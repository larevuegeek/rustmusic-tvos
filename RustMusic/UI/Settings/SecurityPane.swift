import SwiftUI

// MARK: - Sécurité

/// Appareils connectés (révocables), mot de passe, double authentification.
struct SecurityPane: View {
    var data: SettingsData
    @Environment(\.palette) private var rm
    @State private var password = false

    var body: some View {
        VStack(alignment: .leading, spacing: 60) {
            SettingsGroup {
                SettingButton(String(localized: "Mot de passe"), subtitle: String(localized: "Celui de votre compte RustMusic"), icon: "lock", action: { password = true }) { focused in
                    Text("Modifier").rmStyle(.labelLarge).foregroundStyle(focused ? rm.label : rm.accentText)
                }
                let tf = data.twoFactor.value
                SettingRow(
                    String(localized: "Double authentification"),
                    subtitle: tf.map {
                        $0.enabled
                            ? String(localized: "Activée · \($0.recoveryCodesLeft) codes de secours", comment: "Double authentification activée ; nombre de codes de secours restants")
                            : String(localized: "Désactivée · à activer depuis l'interface web", comment: "Double authentification désactivée")
                    },
                    icon: "checkmark.shield"
                ) {
                    if let tf {
                        FlatTag(
                            tf.enabled ? String(localized: "ACTIVÉE", comment: "Étiquette en capitales : double authentification activée") : String(localized: "DÉSACTIVÉE", comment: "Étiquette en capitales : double authentification désactivée"),
                            foreground: tf.enabled ? rm.lossless : rm.secondary,
                            background: tf.enabled ? rm.losslessBg : rm.label.opacity(0.07)
                        )
                    }
                }
            }
            DevicesGroup(data: data)
        }
        .sheet(isPresented: $password) { PasswordSheet() }
    }
}

// MARK: - Appareils connectés

private extension DeviceSession {
    var label: String {
        if let clientName, !clientName.trimmingCharacters(in: .whitespaces).isEmpty { return clientName }
        let parts = [browser, os].compactMap { $0 }
        return parts.isEmpty ? String(localized: "Appareil", comment: "Appareil connecté inconnu (ni nom, ni navigateur, ni système)") : parts.joined(separator: " · ")
    }

    var symbol: String {
        if clientType == "tv" || os?.lowercased().contains("tvos") == true { return "appletv" }
        if deviceType == "mobile" || clientType == "mobile" { return "iphone" }
        if clientType == "desktop" { return "desktopcomputer" }
        return "globe"
    }
}

/// Les appareils connectés au compte, celui-ci en tête ; choisir un autre propose de le retirer.
private struct DevicesGroup: View {
    var data: SettingsData
    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav
    @Environment(\.palette) private var rm
    @State private var revoke: DeviceSession?

    var body: some View {
        let sessions = data.sessions
        SettingsGroup(String(localized: "Appareils connectés")) {
            switch sessions.state {
            case .loading:
                SettingsLoadingRow()
            case .failed:
                SettingsFailedRow(title: String(localized: "Appareils connectés"), icon: nil, loader: sessions)
            case .loaded(let list, _):
                ForEach(list) { s in
                    let detail = s.current
                        ? String(localized: "Cette Apple TV")
                        : relativeServerTime(s.lastUsedAt).map { String(localized: "Actif \($0)", comment: "Dernière activité d'un appareil ; %@ : temps écoulé, ex. « il y a 3 h »") }
                    if s.current {
                        SettingsRowContent(title: s.label, subtitle: detail) {
                            // Cet appareil est forcément l'Apple TV, quoi qu'en dise le serveur
                            SettingIcon("appletv")
                        } trailing: {
                            EmptyView()
                        }
                    } else {
                        SettingButton(title: s.label, subtitle: detail, action: { revoke = s }) {
                            SettingIcon(s.symbol, tint: rm.secondary)
                        } trailing: { focused in
                            Text("Retirer", comment: "Retirer un appareil connecté")
                                .rmStyle(.labelLarge)
                                .foregroundStyle(focused ? rm.danger : rm.secondary)
                        }
                    }
                }
            }
        }
        .alert(
            "Retirer cet appareil ?",
            isPresented: Binding(get: { revoke != nil }, set: { if !$0 { revoke = nil } }),
            presenting: revoke
        ) { s in
            Button("Annuler", role: .cancel) {}
            Button("Retirer", role: .destructive) { remove(s) }
        } message: { s in
            Text("« \(s.label) » devra se reconnecter pour accéder à votre musique.")
        }
    }

    private func remove(_ s: DeviceSession) {
        let sessions = data.sessions
        // Retiré de la liste tout de suite ; relu ensuite
        sessions.update { $0.removeAll { $0.id == s.id } }
        Task {
            do {
                try await repository.revokeSession(s.id)
                nav.show(String(localized: "Appareil retiré"))
            } catch {
                nav.show(error.readable)
            }
            sessions.reload(silent: true)
        }
    }
}

// MARK: - Mot de passe

/// Changer le mot de passe : l'actuel, le nouveau deux fois ; l'erreur du serveur s'affiche dessous.
private struct PasswordSheet: View {
    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var rm
    @State private var current = ""
    @State private var next = ""
    @State private var again = ""
    @State private var busy = false
    @State private var error: String?

    private var valid: Bool { !current.isEmpty && !next.isEmpty && next == again }

    var body: some View {
        let mismatch = !again.isEmpty && again != next
        let message = error ?? (mismatch ? String(localized: "Les deux mots de passe ne sont pas identiques.") : nil)
        PlayerSheet(
            icon: "lock.fill", title: String(localized: "Changer le mot de passe"),
            subtitle: message, subtitleColor: message != nil ? rm.danger : nil
        ) {
            VStack(spacing: 24) {
                SecureField("Mot de passe actuel", text: $current)
                    .textContentType(.password)
                SecureField("Nouveau mot de passe", text: $next)
                    .textContentType(.newPassword)
                SecureField("Confirmation", text: $again)
                    .textContentType(.newPassword)
                HStack(spacing: 30) {
                    GhostButton(String(localized: "Annuler")) { dismiss() }
                    PrimaryButton(String(localized: "Enregistrer"), enabled: valid, busy: busy, action: save)
                }
                .padding(.top, 20)
            }
            .font(.rm(.bodyLarge))
            .frame(width: 900)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: [current, next, again]) { error = nil }
        .interactiveDismissDisabled(busy)
    }

    private func save() {
        guard valid, !busy else { return }
        busy = true
        Task {
            do {
                try await repository.changePassword(current: current, password: next)
                nav.show(String(localized: "Mot de passe modifié"))
                dismiss()
            } catch {
                self.error = error.readable
            }
            busy = false
        }
    }
}
