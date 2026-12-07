import AVFoundation
import Combine
import SwiftUI

/// Ce que montre la partie « Sur le réseau » du choix de sortie.
private enum Devices {
    case searching
    /// Le compte n'est pas administrateur : les appareils de la maison lui sont fermés.
    case notAdmin
    /// AirPlay et UPnP sont coupés sur le serveur.
    case disabled(NetworkSettings)
    case found([NetworkDevice])
    case failed(String)
}

extension NetworkDevice {
    /// L'icône d'un appareil : AirPlay, ou une enceinte (UPnP, Sonos).
    fileprivate var icon: String { isAirplay ? "airplayaudio" : "hifispeaker.fill" }

    /// « AirPlay · HomePod », « UPnP · Denon AVR-X2700H ».
    fileprivate var detail: String {
        let product = [manufacturer, model].filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }.joined(separator: " ")
        return [isAirplay ? "AirPlay" : "UPnP", product].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// Où joue l'Apple TV : la télé (HDMI), une barre de son, un HomePod choisi dans tvOS.
private func currentRouteName() -> String {
    AVAudioSession.sharedInstance().currentRoute.outputs.first?.portName ?? ""
}

/// Les changements de sortie de tvOS (HomePod choisi…), reçus sur le fil principal.
private let routeChanges = NotificationCenter.default
    .publisher(for: AVAudioSession.routeChangeNotification)
    .receive(on: DispatchQueue.main)

/// « Écouter sur… » : cette Apple TV, ou un appareil du réseau (AirPlay, UPnP/DLNA, Sonos) que le
/// serveur fait jouer. Choisir un appareil y envoie la file et la position en cours ; l'Apple TV
/// devient la télécommande. La sortie de l'Apple TV elle-même (HomePod, casque Bluetooth) se
/// choisit dans le Centre de contrôle de tvOS : la feuille le rappelle.
struct OutputSheet: View {
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav
    @Environment(\.palette) private var rm
    @Environment(\.dismiss) private var dismiss
    @State private var devices = Devices.searching
    @State private var search = 0
    /// L'appareil en cours de connexion (« » : l'Apple TV).
    @State private var connecting: String?
    @State private var problem: String?
    @State private var enabling = false
    /// La sortie de tvOS, tenue à jour : elle change quand on en choisit une dans le choix natif.
    @State private var routeName = currentRouteName()

    var body: some View {
        let output = player.output
        PlayerSheet(
            icon: "hifispeaker.2.fill",
            title: String(localized: "Écouter sur"),
            subtitle: problem ?? String(localized: "La musique part du serveur vers l'appareil choisi ; l'Apple TV devient la télécommande."),
            subtitleColor: problem != nil ? rm.danger : nil
        ) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    OutputGroup {
                        OutputRow(
                            icon: "appletv.fill",
                            title: String(localized: "Cette Apple TV"),
                            detail: routeName,
                            selected: output == nil,
                            busy: connecting == ""
                        ) { listenHere() }
                    }
                    OutputNote(text: String(localized: "Pour un HomePod ou un casque Bluetooth, choisissez la sortie de l'Apple TV dans son Centre de contrôle (maintenez le bouton TV)."))

                    HStack(spacing: 20) {
                        GroupLabel(String(localized: "Sur le réseau", comment: "Les appareils du réseau local (AirPlay, UPnP)"))
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if case .found = devices { refresh } else if case .failed = devices { refresh }
                    }
                    .padding(.top, 44)
                    .padding(.bottom, 14)

                    network(output)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
                .animation(.easeOut(duration: 0.2), value: connecting)
            }
            .scrollClipDisabled()
        }
        .task(id: search) { await discover() }
        .onReceive(routeChanges) { _ in routeName = currentRouteName() }
    }

    private var refresh: some View {
        TextAction(String(localized: "Chercher à nouveau")) { search += 1 }
    }

    @ViewBuilder
    private func network(_ output: NetworkDevice?) -> some View {
        switch devices {
        case .searching:
            HStack(spacing: 24) {
                ProgressView().tint(rm.accent)
                Text("Recherche des appareils…").rmStyle(.bodyLarge).foregroundStyle(rm.secondary)
            }
            .padding(.vertical, 20)
        case .notAdmin:
            OutputNote(text: String(localized: "Les appareils de la maison sont réservés aux administrateurs du serveur."))
        case .disabled(let settings):
            VStack(alignment: .leading, spacing: 24) {
                OutputNote(text: String(localized: "AirPlay et UPnP sont désactivés sur le serveur : il ne cherche pas les appareils du réseau."))
                PrimaryButton(String(localized: "Activer AirPlay et UPnP"), icon: "hifispeaker.2.fill", busy: enabling) {
                    enable(settings)
                }
            }
        case .failed(let message):
            OutputNote(text: message, danger: true)
        case .found(let list):
            if list.isEmpty {
                OutputNote(text: String(localized: "Aucun appareil trouvé. Vérifiez qu'il est allumé et sur le même réseau que le serveur."))
            } else {
                OutputGroup {
                    ForEach(list) { device in
                        OutputRow(
                            icon: device.icon, title: device.name, detail: device.detail,
                            selected: output?.id == device.id, busy: connecting == device.id
                        ) { listen(on: device) }
                    }
                }
            }
        }
    }

    private func discover() async {
        devices = .searching
        do {
            let settings = try await player.networkSettings()
            if !settings.upnp && !settings.airplay {
                devices = .disabled(settings)
            } else {
                devices = .found(try await player.discoverDevices())
            }
        } catch {
            if error.isCancellation { return }
            let code = (error as? ApiError)?.httpCode
            devices = code == 403 || code == 401 ? .notAdmin : .failed(error.readable)
        }
    }

    private func enable(_ settings: NetworkSettings) {
        guard !enabling else { return }
        enabling = true
        problem = nil
        Task {
            do {
                _ = try await player.enableNetworkPlayers(settings)
                search += 1
            } catch {
                problem = error.readable
            }
            enabling = false
        }
    }

    private func listenHere() {
        if player.output == nil { return dismiss() }
        guard connecting == nil else { return }
        connecting = ""
        Task {
            _ = await player.switchOutput(nil)
            connecting = nil
            dismiss()
            nav.show(String(localized: "Lecture sur cette Apple TV"))
        }
    }

    private func listen(on device: NetworkDevice) {
        if player.output?.id == device.id { return dismiss() }
        // Une seule connexion à la fois
        guard connecting == nil else { return }
        connecting = device.id
        problem = nil
        Task {
            let error = await player.switchOutput(device)
            connecting = nil
            if let error {
                problem = error
            } else {
                dismiss()
                nav.show(String(localized: "Lecture sur \(device.name)", comment: "La musique joue maintenant sur cet appareil du réseau"))
            }
        }
    }
}

/// Un groupe de sorties, en lignes espacées.
private struct OutputGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) { content }
    }
}

private struct OutputNote: View {
    var text: String
    var danger = false
    @Environment(\.palette) private var rm

    var body: some View {
        Text(text)
            .rmStyle(.bodyLarge)
            .foregroundStyle(danger ? rm.danger : rm.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, 12)
    }
}

/// Une sortie : icône, nom et détail ; la choisie cochée, celle qui se connecte avec un indicateur.
private struct OutputRow: View {
    var icon: String
    var title: String
    var detail: String
    var selected: Bool
    var busy: Bool
    var action: () -> Void
    @Environment(\.palette) private var rm

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                OutputRowContent(icon: icon, title: title, detail: detail, selected: selected, busy: busy, focused: focused)
            }
        }
        .buttonStyle(PressStyle(scale: 0.99))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityLabel(selected ? String(localized: "\(title), choisi", comment: "VoiceOver : la sortie audio choisie") : title)
    }
}

/// Le contenu d'une ligne de sortie : voile clair survolé, liseré d'accent.
private struct OutputRowContent: View {
    var icon: String
    var title: String
    var detail: String
    var selected: Bool
    var busy: Bool
    var focused: Bool
    @Environment(\.palette) private var rm

    var body: some View {
        HStack(spacing: 30) {
            Image(systemName: icon)
                .font(.system(size: 36, weight: .medium))
                .foregroundStyle(selected ? rm.accentText : rm.secondary)
                .frame(width: 50)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .rmStyle(.bodyLarge)
                    .foregroundStyle(selected ? rm.accentText : rm.label)
                    .lineLimit(1)
                if !detail.isEmpty {
                    Text(detail).rmStyle(.bodySmall).foregroundStyle(rm.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Group {
                if busy {
                    ProgressView().tint(rm.accent)
                } else if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(rm.accentText)
                }
            }
            .frame(width: 44)
        }
        .padding(.horizontal, 30)
        .padding(.vertical, 22)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 26, style: .continuous))
        .focusRow(focused, cornerRadius: 26)
        .scaleEffect(focused ? 1.02 : 1)
        .animation(.easeOut(duration: 0.18), value: focused)
    }
}
