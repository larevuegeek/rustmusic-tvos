import SwiftUI

// MARK: - Suivi d'écoute

/// L'autorisation sur le site de Last.fm est attendue 5 minutes au plus : 150 relances, toutes
/// les 2 s (plus longtemps que sur l'iPhone : il faut sortir son téléphone et scanner le code).
private let lastfmPollInterval: Duration = .seconds(2)
private let lastfmPollAttempts = 150

/// La page du site de ListenBrainz où se trouve le jeton de l'utilisateur.
private let listenBrainzTokenPage = "https://listenbrainz.org/settings/"

/// ListenBrainz (jeton) et Last.fm (autorisation sur le site, par code QR) pour le profil actif ;
/// une fois relié, on peut aussi annoncer le morceau en cours. Le serveur envoie les écoutes.
struct ScrobblePane: View {
    var data: SettingsData
    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav
    @State private var tokenSheet = false
    @State private var lastfmURL: String?
    /// La demande d'autorisation part : un second appui sur « Relier » n'en ouvre pas une autre.
    @State private var lastfmStarting = false
    @State private var unlink: String?

    var body: some View {
        let loaded = data.scrobble
        SettingsGroup(note: String(localized: "Une écoute compte à la moitié du morceau ou après 4 minutes ; le serveur l'envoie aux services reliés.")) {
            if loaded.error != nil {
                // Échec du chargement : le dire et proposer de relancer, plutôt que « Non relié » et « Relier »
                SettingsFailedRow(title: String(localized: "Suivi d'écoute indisponible"), icon: "clock.arrow.circlepath", loader: loaded)
            } else {
                // Pendant le chargement, rien n'est encore dit de la liaison ni proposé
                let state = loaded.value
                let known = state != nil
                ServiceRows(
                    name: "ListenBrainz", badge: "LB", color: Color(hex: 0xEB743B), account: state?.listenbrainz,
                    notLinked: known ? String(localized: "Non relié · jeton de votre compte ListenBrainz") : "…",
                    onLink: known ? { tokenSheet = true } : nil,
                    onUnlink: { unlink = "ListenBrainz" },
                    onNowPlaying: { on in nowPlaying(lastfm: false, on) }
                )
                ServiceRows(
                    name: "Last.fm", badge: "fm", color: Color(hex: 0xD51007), account: state?.lastfm,
                    notLinked: !known ? "…"
                        : state?.lastfmBuiltinKey == true ? String(localized: "Non relié · autorisation sur le site de Last.fm")
                        : String(localized: "Clé d'API Last.fm à poser depuis l'interface web"),
                    onLink: state?.lastfmBuiltinKey == true ? { beginLastfm() } : nil,
                    onUnlink: { unlink = "Last.fm" },
                    onNowPlaying: { on in nowPlaying(lastfm: true, on) }
                )
            }
        }
        .sheet(isPresented: $tokenSheet) {
            ListenBrainzTokenSheet { loaded.reload(silent: true) }
        }
        .sheet(isPresented: Binding(get: { lastfmURL != nil }, set: { if !$0 { lastfmURL = nil } })) {
            if let lastfmURL {
                LastfmSheet(url: lastfmURL) { loaded.reload(silent: true) }
            }
        }
        .alert(
            "Délier \(unlink ?? "") ?",
            isPresented: Binding(get: { unlink != nil }, set: { if !$0 { unlink = nil } }),
            presenting: unlink
        ) { service in
            Button("Annuler", role: .cancel) {}
            Button("Délier", role: .destructive) { disconnect(service) }
        } message: { _ in
            Text("Vos prochaines écoutes ne lui seront plus envoyées.")
        }
    }

    private func nowPlaying(lastfm: Bool, _ on: Bool) {
        // Tout de suite à l'écran ; le serveur suit
        data.scrobble.update { s in
            if lastfm { s.lastfm?.nowPlaying = on } else { s.listenbrainz?.nowPlaying = on }
        }
        let repository = repository
        write {
            if lastfm { try await repository.lastfmNowPlaying(on) } else { try await repository.listenbrainzNowPlaying(on) }
        }
    }

    private func disconnect(_ service: String) {
        let repository = repository
        write {
            if service == "Last.fm" { try await repository.lastfmDisconnect() } else { try await repository.listenbrainzDisconnect() }
        }
    }

    /// Une écriture du suivi d'écoute, après celles déjà en route ; l'état est relu une fois la
    /// dernière arrivée (une réponse intermédiaire ne fait pas clignoter l'interrupteur).
    private func write(_ request: @escaping () async throws -> Void) {
        let loaded = data.scrobble
        let nav = nav
        data.scrobbleWrites.enqueue(request) { result, isLatest in
            if case .failure(let error) = result, !error.isCancellation { nav.show(error.readable) }
            if isLatest { loaded.reload(silent: true) }
        }
    }

    private func beginLastfm() {
        guard !lastfmStarting, lastfmURL == nil else { return }
        lastfmStarting = true
        Task {
            do {
                lastfmURL = try await repository.lastfmBegin()
            } catch {
                if !error.isCancellation { nav.show(error.readable) }
            }
            lastfmStarting = false
        }
    }
}

/// Un service de suivi : relié ou non, et l'annonce du morceau en cours une fois relié.
private struct ServiceRows: View {
    var name: String
    var badge: String
    var color: Color
    var account: ScrobbleAccount?
    var notLinked: String
    var onLink: (() -> Void)?
    var onUnlink: () -> Void
    var onNowPlaying: (Bool) -> Void
    @Environment(\.palette) private var rm

    var body: some View {
        if let account {
            SettingButton(
                title: name,
                subtitle: ([String(localized: "Relié · \(account.userName)", comment: "Service de suivi d'écoute relié ; %@ : nom du compte")]
                    + (account.pending > 0 ? [String(localized: "\(account.pending) en attente", comment: "Écoutes pas encore envoyées au service")] : [])).joined(separator: " · "),
                action: onUnlink
            ) {
                ServiceBadge(badge: badge, color: color)
            } trailing: { focused in
                Text("Délier").rmStyle(.labelLarge).foregroundStyle(focused ? rm.danger : rm.secondary)
            }
            ToggleRow(title: String(localized: "Annoncer le morceau en cours"), subtitle: name, isOn: account.nowPlaying, onChange: onNowPlaying) {
                Color.clear.frame(width: 60, height: 1)
            }
        } else if let onLink {
            SettingButton(title: name, subtitle: notLinked, action: onLink) {
                ServiceBadge(badge: badge, color: color)
            } trailing: { focused in
                Text("Relier").rmStyle(.labelLarge).foregroundStyle(focused ? rm.label : rm.accentText)
            }
        } else {
            SettingsRowContent(title: name, subtitle: notLinked) {
                ServiceBadge(badge: badge, color: color)
            } trailing: {
                EmptyView()
            }
        }
    }
}

/// Le logo d'un service, en pastille à sa couleur.
private struct ServiceBadge: View {
    var badge: String
    var color: Color

    var body: some View {
        Text(badge)
            .font(.rm(.text, size: 13, weight: .extraBold, relativeTo: .footnote))
            .foregroundStyle(.white)
            .frame(width: 60, height: 60)
            .background(color, in: .rect(cornerRadius: 16, style: .continuous))
    }
}

/// Relier Last.fm : le code QR de la page d'autorisation, à ouvrir sur un téléphone ; on
/// redemande au serveur tant que l'autorisation n'est pas donnée.
private struct LastfmSheet: View {
    var url: String
    var onLinked: () -> Void
    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var rm
    @State private var linked = false

    var body: some View {
        PlayerSheet(
            icon: "qrcode", title: String(localized: "Autoriser sur Last.fm"),
            subtitle: String(localized: "Scannez ce code avec votre téléphone et autorisez RustMusic sur la page de Last.fm : la liaison se fait toute seule.")
        ) {
            VStack(alignment: .leading, spacing: 40) {
                QRCodeView(url: url, size: 380)
                    .frame(maxWidth: .infinity)
                HStack(spacing: 24) {
                    ProgressView().tint(rm.accent)
                    Text("En attente de l'autorisation…").rmStyle(.bodyLarge).foregroundStyle(rm.secondary)
                    Spacer()
                    GhostButton(String(localized: "Annuler")) { dismiss() }
                }
            }
            .frame(width: 1000)
            .frame(maxWidth: .infinity)
        }
        .task { await poll() }
        .onDisappear {
            // Fermée sans liaison : abandonner aussi la demande côté serveur
            guard !linked else { return }
            let repository = repository
            Task { await repository.lastfmCancel() }
        }
    }

    private func poll() async {
        for _ in 0..<lastfmPollAttempts {
            guard (try? await Task.sleep(for: lastfmPollInterval)) != nil else { return }
            if let name = (try? await repository.lastfmFinish()) ?? nil {
                linked = true
                onLinked()
                nav.show(String(localized: "Last.fm relié : \(name)", comment: "%@ : nom du compte Last.fm"))
                dismiss()
                return
            }
        }
        // Délai dépassé
        dismiss()
    }
}

/// Relier ListenBrainz : le jeton du compte, tapé (ou dicté depuis un iPhone) ; l'erreur du
/// serveur s'affiche dessous. Le code QR mène à la page du site où le trouver.
private struct ListenBrainzTokenSheet: View {
    var onLinked: () -> Void
    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav
    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var rm
    @State private var token = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        PlayerSheet(
            icon: "key.fill", title: String(localized: "Relier ListenBrainz"),
            subtitle: error, subtitleColor: error != nil ? rm.danger : nil
        ) {
            VStack(alignment: .leading, spacing: 40) {
                QRCodeBlock(
                    url: listenBrainzTokenPage,
                    message: String(localized: "Votre jeton est sur listenbrainz.org, menu de votre profil, « Settings ». Scannez ce code pour ouvrir la page sur votre téléphone.", comment: "« Settings » : nom du menu sur le site listenbrainz.org, en anglais")
                )
                TextField("Jeton utilisateur", text: $token)
                    .font(.rm(.mono, size: 14, weight: .regular, relativeTo: .body))
                    .keyboardType(.asciiCapable)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onChange(of: token) { error = nil }
                    .onSubmit(save)
                HStack(spacing: 30) {
                    GhostButton(String(localized: "Annuler")) { dismiss() }
                    PrimaryButton(String(localized: "Relier"), enabled: !token.trimmingCharacters(in: .whitespaces).isEmpty, busy: busy, action: save)
                }
            }
            .frame(width: 1100)
            .frame(maxWidth: .infinity)
        }
    }

    private func save() {
        guard !busy, !token.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        busy = true
        Task {
            do {
                try await repository.listenbrainzConnect(token.trimmingCharacters(in: .whitespaces))
                onLinked()
                nav.show(String(localized: "ListenBrainz relié"))
                dismiss()
            } catch {
                self.error = error.readable
            }
            busy = false
        }
    }
}
