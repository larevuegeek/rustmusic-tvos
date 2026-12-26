import SwiftUI

// Les réglages de l'Apple TV : les rubriques en colonne à gauche, la rubrique survolée à droite
// (comme les Réglages de l'iPad, à la télécommande). Pas de thème clair (la télé reste en
// sombre), pas de qualité « réseau mobile », pas de choix des onglets : la barre latérale de
// tvOS les montre tous.

/// Les rubriques des réglages.
enum SettingsPane: String, CaseIterable, Identifiable, Hashable {
    case profile, appearance, quality, volume, storage, scrobble, library, security, server, about

    var id: String { rawValue }

    var label: String {
        switch self {
        case .profile: String(localized: "Profil d'écoute")
        case .appearance: String(localized: "Apparence")
        case .quality: String(localized: "Qualité d'écoute")
        case .volume: String(localized: "Volume", comment: "Rubrique des réglages : normalisation du volume")
        case .storage: String(localized: "Stockage")
        case .scrobble: String(localized: "Suivi d'écoute")
        case .library: String(localized: "Ma bibliothèque")
        case .security: String(localized: "Sécurité")
        case .server: String(localized: "Serveur")
        case .about: String(localized: "À propos", comment: "Rubrique des réglages : version et politique de confidentialité")
        }
    }

    var icon: String {
        switch self {
        case .profile: "person.crop.circle"
        case .appearance: "paintpalette"
        case .quality: "waveform"
        case .volume: "speaker.wave.2"
        case .storage: "internaldrive"
        case .scrobble: "clock.arrow.circlepath"
        case .library: "music.note.house"
        case .security: "lock"
        case .server: "server.rack"
        case .about: "info.circle"
        }
    }
}

/// Ce que chargent les réglages, partagé par les rubriques (les données restent quand on passe
/// de l'une à l'autre).
@Observable
final class SettingsData {
    let me = Loader<MeResponse>()
    let libraries = Loader<[Library]>()
    let stats = Loader<(LibraryStats, String?)>()
    let scrobble = Loader<ScrobbleState>()
    let sessions = Loader<[DeviceSession]>()
    let twoFactor = Loader<TwoFactorStatus>()
    /// Les appareils du réseau (AirPlay, UPnP) activés sur le serveur ; en échec (403) pour qui
    /// n'est pas administrateur.
    let network = Loader<NetworkSettings>()

    /// Les écritures de chaque réglage du serveur, l'une après l'autre.
    let scrobbleWrites = SerialWrites()
    let networkWrites = SerialWrites()
}

/// Des écritures vers le serveur, faites l'une après l'autre dans l'ordre demandé.
///
/// Deux bascules rapides envoyées en parallèle pouvaient se croiser : le serveur recevait la
/// seconde avant la première (et gardait l'ancien réglage), ou la réponse de la première, arrivée
/// après celle de la seconde, remettait l'écran sur l'ancien état. Ici chacune attend la
/// précédente, et `then` dit si une autre a été demandée depuis (`isLatest` faux) : seule la
/// dernière doit montrer sa réponse.
final class SerialWrites {
    private var tail: Task<Void, Never>?
    private var requested = 0

    func enqueue<T>(
        _ write: @escaping () async throws -> T,
        then: @escaping (_ result: Result<T, Error>, _ isLatest: Bool) -> Void
    ) {
        requested += 1
        let ticket = requested
        let previous = tail
        tail = Task {
            await previous?.value
            let result: Result<T, Error>
            do { result = .success(try await write()) } catch { result = .failure(error) }
            then(result, ticket == requested)
        }
    }

    /// Attend la fin des écritures déjà demandées.
    func settle() async {
        await tail?.value
    }
}

/// La politique de confidentialité des apps (exigée par les stores), sur le site, dans la langue de
/// l'app : le français à la racine, les autres langues sous leur code.
let privacyPolicyURL: URL = {
    let language = Bundle.main.preferredLocalizations.first.map { String($0.prefix(2)) } ?? "en"
    let path = switch language {
    case "fr": "privacy/apps"
    case "es", "de", "it": "\(language)/privacy/apps"
    default: "en/privacy/apps"
    }
    return URL(string: "https://rustmusic.dev/\(path)")!
}()

/// « RustMusic pour Apple TV 1.2 ».
let versionLine = String(localized: "RustMusic pour Apple TV \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")")

struct SettingsScreen: View {
    @Environment(Repository.self) private var repository
    @Environment(Player.self) private var player
    @Environment(\.profil) private var profil
    @Environment(\.palette) private var rm
    @State private var data = SettingsData()
    @State private var pane: SettingsPane = .profile
    @FocusState private var focusedPane: SettingsPane?

    var body: some View {
        HStack(alignment: .top, spacing: 70) {
            sidebar
                .frame(width: 560)
            ScrollView {
                VStack(alignment: .leading, spacing: 44) {
                    Text(pane.label)
                        .rmStyle(.headlineMedium)
                        .foregroundStyle(rm.label)
                        .accessibilityAddTraits(.isHeader)
                    SettingsPaneContent(pane: pane, data: data)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
                .padding(.bottom, 80)
                .id(pane)
                .transition(.opacity)
            }
            .scrollClipDisabled()
            .focusSection()
            .animation(.easeOut(duration: 0.2), value: pane)
        }
        .settingsLoads(data, repository: repository, player: player)
        // La rubrique suit la ligne survolée, comme la barre latérale de tvOS
        .onChange(of: focusedPane) {
            if let focusedPane { pane = focusedPane }
        }
    }

    /// Le titre et les rubriques (« Se déconnecter » est dans le profil, avec le compte).
    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ScreenTitle(String(localized: "Réglages"))
                    .padding(.bottom, 20)
                ForEach(SettingsPane.allCases) { p in
                    PaneRow(pane: p, selected: p == pane, profil: p == .profile ? profil : nil)
                        .focused($focusedPane, equals: p)
                }
            }
            .padding(.bottom, 40)
        }
        .scrollClipDisabled()
        // En revenant de la rubrique, le focus retrouve sa ligne (pas la plus proche à l'écran)
        .defaultFocus($focusedPane, pane, priority: .userInitiated)
        .focusSection()
    }
}

/// Une ligne de la colonne des rubriques : l'icône et le nom ; la rubrique ouverte sur un voile
/// d'accent. Le profil y montre son disque et son nom.
private struct PaneRow: View {
    var title: String
    var icon: String
    var selected: Bool
    var profil: Profil?

    @Environment(\.palette) private var rm

    init(pane: SettingsPane, selected: Bool, profil: Profil?) {
        self.title = profil?.name ?? pane.label
        self.icon = pane.icon
        self.selected = selected
        self.profil = profil
    }

    var body: some View {
        // Rien à faire à l'appui : la rubrique s'ouvre déjà au survol
        Button {} label: {
            FocusAware { focused in
                HStack(spacing: 26) {
                    Group {
                        if let profil {
                            ProfileDisc(profil, size: 56, active: true)
                        } else {
                            Image(systemName: icon)
                                .font(.system(size: 30, weight: .medium))
                                .foregroundStyle(focused ? Color.nightInk : (selected ? rm.accentText : rm.secondary))
                        }
                    }
                    .frame(width: 60)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .rmStyle(profil != nil ? .titleMedium : .bodyLarge)
                            .lineLimit(1)
                        if profil != nil {
                            Text(SettingsPane.profile.label)
                                .rmStyle(.bodySmall)
                                .foregroundStyle(focused ? Color.nightInk.opacity(0.6) : rm.secondary)
                        }
                    }
                    .foregroundStyle(focused ? Color.nightInk : rm.label)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 30)
                .padding(.vertical, profil != nil ? 8 : 14)
                .background(
                    focused ? Color.softWhite : selected ? rm.accentSoft : .clear,
                    in: .rect(cornerRadius: 24, style: .continuous)
                )
                .focusLift(focused, scale: 1.03)
            }
        }
        .buttonStyle(PressStyle(scale: 0.98))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

extension View {
    /// Les chargements des réglages, posés une fois sur l'écran.
    fileprivate func settingsLoads(_ data: SettingsData, repository: Repository, player: Player) -> some View {
        self
            .load(data.me, version: repository.profilVersion, library: false) { try await repository.me() }
            .load(data.libraries, library: false) { try await repository.libraries(force: true) }
            .load(data.stats) { try await repository.libraryStats() }
            .load(data.scrobble, library: false) { try await repository.scrobbleState() }
            .load(data.sessions, library: false) {
                try await repository.sessions().sorted {
                    if $0.current != $1.current { return $0.current }
                    return ($0.lastUsedAt ?? "") > ($1.lastUsedAt ?? "")
                }
            }
            .load(data.twoFactor, library: false) { try await repository.twoFactor() }
            .load(data.network, library: false) { try await player.networkSettings() }
    }
}

/// Le contenu d'une rubrique.
struct SettingsPaneContent: View {
    var pane: SettingsPane
    var data: SettingsData

    var body: some View {
        switch pane {
        case .profile: ProfilePane(data: data)
        case .appearance: AppearancePane()
        case .quality: QualityPane()
        case .volume: VolumePane()
        case .storage: StoragePane()
        case .scrobble: ScrobblePane(data: data)
        case .library: LibraryPane(data: data)
        case .security: SecurityPane(data: data)
        case .server: ServerPane(data: data)
        case .about: AboutPane()
        }
    }
}
