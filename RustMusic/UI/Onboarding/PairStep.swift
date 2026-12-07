import SwiftUI

/// Longueur d'un code d'appairage (celui de l'interface web).
nonisolated let pairCodeLength = 10

/// Le code tel que le serveur l'attend : 10 lettres ou chiffres, sans tiret ni espace (« abcde-fghjk » → « ABCDEFGHJK »).
nonisolated func normalizePairCode(_ raw: String) -> String {
    String(raw.uppercased().filter { ("A"..."Z").contains($0) || ("0"..."9").contains($0) }.prefix(pairCodeLength))
}

/// Connexion sans mot de passe : le code d'appairage créé sur l'interface web. Sur la télé, c'est
/// la façon la plus simple de se connecter (pas de mot de passe à taper à la télécommande).
struct PairStep: View {
    var model: OnboardingModel
    /// Le serveur déjà choisi (sinon l'adresse est à saisir).
    var url: String?
    var name: String?

    @State private var address = ""
    @State private var code = ""

    private var ready: Bool {
        code.count == pairCodeLength && !address.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func submit() {
        if ready, !model.busy { model.pair(url: address, code: code) }
    }

    var body: some View {
        StepColumns {
            StepBadge(symbol: "key.fill")
            StepTitle(
                title: String(localized: "Code d'appairage"),
                subtitle: String(localized: "Saisissez le code à 10 caractères créé sur l'interface web de votre serveur."),
                eyebrow: String(localized: "Sans mot de passe", comment: "Surtitre, affiché en capitales espacées : connexion sans mot de passe")
            )
            Spacer().frame(height: 56)
            PairHowTo().rise(5)
        } form: {
            PremiumCard {
                if let url {
                    ServerChip(name: name, url: url)
                    Spacer().frame(height: 26)
                } else {
                    Field(
                        text: $address, label: String(localized: "Adresse du serveur"), icon: "link",
                        prompt: String(localized: "Ex. 192.168.1.20:3000 ou musique.exemple.fr"),
                        keyboard: .URL, contentType: .URL, capitalization: .never, autocorrect: false,
                        autofocus: true
                    )
                    Spacer().frame(height: 18)
                }
                Overline(String(localized: "CODE", comment: "En-tête en capitales au-dessus des cases du code (appairage ou double authentification)"), color: rm.heading)
                    .padding(.leading, 6)
                    .padding(.bottom, 14)
                CodeInput(title: String(localized: "Code d'appairage"), code: $code, length: pairCodeLength, normalize: normalizePairCode, autofocus: url != nil, onDone: submit)
                Spacer().frame(height: 14)
                CodeHint(icon: "timer", text: String(localized: "Valable 5 minutes · lettres et chiffres", comment: "Le code d'appairage"))
                StepError(error: model.error)
                StepButton(text: String(localized: "Appairer", comment: "Bouton : connecter cet appareil avec le code d'appairage"), busy: model.busy, enabled: ready, action: submit)
            }
            .rise(3)
        }
        .onAppear { if address.isEmpty { address = url ?? "" } }
    }

    @Environment(\.palette) private var rm
}

/// Où trouver le code : trois étapes numérotées.
private struct PairHowTo: View {
    @Environment(\.palette) private var rm

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Overline(String(localized: "OÙ TROUVER LE CODE ?", comment: "Surtitre en capitales"), color: rm.heading)
                .padding(.bottom, 4)
            ForEach(Array([
                String(localized: "Ouvrez l'interface web de votre serveur", comment: "Étape 1 de 3 pour trouver le code d'appairage"),
                String(localized: "Allez dans Réglages › Applications mobiles", comment: "Étape 2 de 3 pour trouver le code d'appairage ; « Réglages › Applications mobiles » : menu de l'interface web de RustMusic Server"),
                String(localized: "Créez un code d'appairage", comment: "Étape 3 de 3 pour trouver le code d'appairage (Apple TV : pas de QR code)"),
            ].enumerated()), id: \.offset) { i, text in
                HStack(spacing: 20) {
                    GlassTile(size: 52, radius: 26) {
                        Text(i + 1, format: .number)
                            .font(.rm(.mono, size: 12, weight: .semibold, relativeTo: .caption))
                            .foregroundStyle(rm.accentText)
                    }
                    Text(text).rmStyle(.bodyMedium).foregroundStyle(rm.soft)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
