import SwiftUI

/// Identifiant et mot de passe, sur le serveur choisi.
///
/// Les champs déclarent ce qu'ils attendent (`.username`, `.password`) : tvOS propose alors de
/// les remplir depuis un iPhone à proximité.
struct LoginStep: View {
    var model: OnboardingModel
    var url: String
    var name: String?

    @State private var login = ""
    @State private var password = ""

    private var canSubmit: Bool {
        !login.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !password.isEmpty
    }

    private func submit() {
        if canSubmit { model.login(login, password: password) }
    }

    var body: some View {
        StepColumns {
            StepLogo()
            StepTitle(
                title: String(localized: "Connexion", comment: "Titre de l'étape de connexion"),
                subtitle: String(localized: "Identifiez-vous avec votre compte pour retrouver votre bibliothèque."),
                eyebrow: String(localized: "Votre compte", comment: "Surtitre, affiché en capitales espacées")
            )
        } form: {
            PremiumCard {
                ServerChip(name: name, url: url, onChange: { model.go(.server) })
                Spacer().frame(height: 18)
                Field(
                    text: $login, label: String(localized: "Nom d'utilisateur ou e-mail"), icon: "person.fill",
                    keyboard: .emailAddress, contentType: .username, capitalization: .never, autocorrect: false,
                    autofocus: true
                )
                Field(
                    text: $password, label: String(localized: "Mot de passe"), icon: "lock.fill", password: true,
                    contentType: .password, onSubmit: submit
                )
                StepError(error: model.error)
                StepButton(text: String(localized: "Se connecter"), busy: model.busy, enabled: canSubmit, action: submit)
            }
            .rise(3)

            Spacer().frame(height: 36)
            HStack(spacing: 32) {
                GhostButton(String(localized: "Code d'appairage"), icon: "key.fill") { model.go(.pair(url: url, name: name)) }
                InfoNote(text: String(localized: "Sans mot de passe : appairez l'Apple TV avec un code créé dans Réglages › Applications mobiles.", comment: "« Réglages › Applications mobiles » : menu de l'interface web de RustMusic Server"))
            }
            .rise(4)
        }
    }
}

/// Longueur d'un code de double authentification (TOTP).
nonisolated let totpLength = 6

/// Le code à 6 chiffres de l'application d'authentification, après le mot de passe.
struct TwoFactorStep: View {
    var model: OnboardingModel
    var challenge: String

    @State private var code = ""

    /// Les chiffres de la saisie, 6 au plus.
    nonisolated static func digits(_ raw: String) -> String {
        String(raw.filter(\.isASCIIDigit).prefix(totpLength))
    }

    private func submit() {
        if code.count == totpLength, !model.busy { model.verify(challenge: challenge, code: code) }
    }

    var body: some View {
        StepColumns {
            StepBadge(symbol: "checkmark.shield.fill")
            StepTitle(
                title: String(localized: "Double authentification"),
                subtitle: String(localized: "Saisissez le code à 6 chiffres affiché par votre application d'authentification."),
                eyebrow: String(localized: "Sécurité")
            )
            Spacer().frame(height: 40)
            InfoNote(text: String(localized: "Le code se trouve dans l'application où vous avez ajouté RustMusic : Google Authenticator, Aegis, 2FAS…"))
                .rise(4)
        } form: {
            PremiumCard {
                CodeInput(title: String(localized: "Code de double authentification"), code: $code, length: totpLength, normalize: Self.digits, numeric: true, autofocus: true, onDone: submit)
                Spacer().frame(height: 14)
                CodeHint(icon: "timer", text: String(localized: "Le code change toutes les 30 secondes"))
                StepError(error: model.error)
                StepButton(text: String(localized: "Valider", comment: "Valider le code de double authentification"), busy: model.busy, enabled: code.count == totpLength, action: submit)
            }
            .rise(3)
        }
    }
}

nonisolated private extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
