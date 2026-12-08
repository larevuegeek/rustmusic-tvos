import SwiftUI

// Les rubriques simples des réglages : profil, apparence, qualité, volume, stockage,
// bibliothèque, serveur et « À propos ». Le suivi d'écoute et la sécurité ont leur fichier.

// MARK: - Profil d'écoute

/// Tous les profils du compte en rangée de disques, l'actif cerclé d'accent ; en choisir un
/// autre y passe.
struct ProfilePane: View {
    var data: SettingsData
    @Environment(AppContainer.self) private var app
    @Environment(\.profil) private var profil
    @Environment(\.palette) private var rm
    @State private var confirmLogout = false

    var body: some View {
        let profils = data.me.value?.profils ?? []
        let shown = profils.isEmpty ? [profil].compactMap { $0 } : profils
        let account = data.me.value.map { String(localized: "Compte \($0.user.displayName ?? $0.user.username)", comment: "%@ : nom du compte RustMusic") }
        VStack(alignment: .leading, spacing: 60) {
        SettingsGroup(
            note: [account, String(localized: "Chaque profil garde ses favoris, ses playlists et son historique.")]
                .compactMap { $0 }.joined(separator: " · ")
        ) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 50) {
                    ForEach(shown) { ProfileChoice(profil: $0) }
                }
                .padding(.horizontal, 30)
                .padding(.vertical, 40)
            }
            .scrollClipDisabled()
        }
        SettingsGroup(note: String(localized: "Cette Apple TV sera retirée des appareils connectés de votre compte.")) {
            SettingButton(
                String(localized: "Se déconnecter"), icon: "rectangle.portrait.and.arrow.right", titleColor: rm.danger,
                action: { confirmLogout = true }
            ) { _ in EmptyView() }
        }
        }
        .alert("Se déconnecter ?", isPresented: $confirmLogout) {
            Button("Annuler", role: .cancel) {}
            Button("Se déconnecter", role: .destructive) { app.signOut() }
        } message: {
            Text("Cette Apple TV sera retirée des appareils connectés de votre compte.")
        }
    }
}

private struct ProfileChoice: View {
    var profil: Profil
    @Environment(SessionStore.self) private var store
    @Environment(Repository.self) private var repository
    @Environment(Player.self) private var player
    @Environment(\.palette) private var rm

    var body: some View {
        let active = profil.id == store.session.profilId
        let color = Color(hexString: profil.color) ?? rm.accent
        Button { switchTo() } label: {
            FocusAware { focused in
                VStack(spacing: 22) {
                    ProfileDisc(profil, size: 170, active: active)
                        .shadow(color: color.opacity(focused ? 0.8 : 0), radius: 36)
                        .scaleEffect(focused ? 1.1 : 1)
                    VStack(spacing: 4) {
                        Text(profil.name)
                            .rmStyle(.titleSmall)
                            .foregroundStyle(active || focused ? rm.label : rm.secondary)
                            .lineLimit(1)
                        Text(active ? String(localized: "Profil actif") : " ")
                            .rmStyle(.bodySmall)
                            .foregroundStyle(rm.accentText)
                    }
                }
                .frame(width: 220)
                .animation(.spring(response: 0.35, dampingFraction: 0.75), value: focused)
            }
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .accessibilityHint(active ? "" : String(localized: "Changer de profil"))
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    /// Comme sur le bureau : la lecture du profil quitté s'arrête, puis la coquille repart sur
    /// l'accueil du nouveau (AppRoot la recrée à chaque profil).
    private func switchTo() {
        guard profil.id != store.session.profilId else { return }
        player.stop()
        repository.clearCaches()
        store.update {
            $0.profilId = profil.id
            $0.libraryId = nil
        }
    }
}

// MARK: - Apparence

/// Couleur d'accent et raccourcis masqués de l'accueil.
struct AppearancePane: View {
    @Environment(SessionStore.self) private var store
    @Environment(\.palette) private var rm

    var body: some View {
        let session = store.session
        let accent = (Color(hexString: session.accent) ?? .emerald).hexString
        let prefix = "\(session.profilId ?? 0)|"
        let hidden = session.hiddenShortcuts.filter { $0.hasPrefix(prefix) }.count
        VStack(alignment: .leading, spacing: 60) {
            SettingsGroup(
                String(localized: "Couleur d'accent"),
                note: accentPresets.first { $0.1.hexString == accent }?.0 ?? String(localized: "Personnalisée", comment: "Couleur d'accent choisie hors des couleurs proposées")
            ) {
                HStack(spacing: 26) {
                    ForEach(accentPresets.indices, id: \.self) { i in
                        let (name, color) = accentPresets[i]
                        AccentSwatch(color: color, selected: color.hexString == accent, name: name) {
                            store.update { $0.accent = color.hexString }
                        }
                    }
                }
                .padding(.horizontal, 30)
                .padding(.vertical, 20)
            }

            SettingsGroup(
                String(localized: "Raccourcis de l'accueil"),
                note: String(localized: "Sur l'accueil, maintenez le bouton central sur un raccourci pour l'épingler ou le masquer.")
            ) {
                if hidden == 0 {
                    SettingRow(String(localized: "Aucun raccourci masqué"), icon: "square.grid.2x2")
                } else {
                    SettingButton(
                        String(localized: "\(hidden) raccourcis masqués"), icon: "eye.slash",
                        action: { store.update { s in s.hiddenShortcuts = s.hiddenShortcuts.filter { !$0.hasPrefix(prefix) } } }
                    ) { focused in
                        Text("Tout réafficher")
                            .rmStyle(.labelLarge)
                            .foregroundStyle(focused ? rm.label : rm.accentText)
                    }
                }
            }
        }
    }
}

/// Une pastille de couleur d'accent ; la choisie cerclée de blanc.
private struct AccentSwatch: View {
    var color: Color
    var selected: Bool
    var name: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                Circle()
                    .fill(color)
                    .padding(selected ? 9 : 0)
                    .overlay { Circle().strokeBorder(selected ? .white : .clear, lineWidth: 4) }
                    .frame(width: 70, height: 70)
                    .focusLift(focused, scale: 1.25, shadow: color)
            }
        }
        .buttonStyle(PressStyle(scale: 0.9))
        .accessibilityLabel(name)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

// MARK: - Qualité d'écoute

/// La qualité d'écoute de l'Apple TV (en Wi-Fi comme en Ethernet : une seule pour la télé).
struct QualityPane: View {
    @Environment(SessionStore.self) private var store

    var body: some View {
        let current = store.session.wifiQuality
        SettingsGroup(note: String(localized: "« Sans perte » envoie le fichier d'origine quand l'Apple TV sait le lire (FLAC, MP3, AAC, ALAC, WAV). Les autres formats (DSD, SACD, APE, Opus…) sont convertis en FLAC par le serveur.")) {
            ForEach(StreamQuality.allCases) { q in
                ChoiceRow(q.label, subtitle: q.detail, selected: q == current) {
                    // La télé n'a qu'un réseau : la qualité vaut aussi pour un partage de connexion
                    store.update {
                        $0.wifiQuality = q
                        $0.cellularQuality = q
                    }
                }
            }
        }
    }
}

// MARK: - Volume

/// Normalisation du volume (ReplayGain).
struct VolumePane: View {
    @Environment(SessionStore.self) private var store

    var body: some View {
        let current = store.session.normalization
        SettingsGroup(
            String(localized: "Normaliser le volume"),
            note: String(localized: "Tous les morceaux sortent au même niveau, d'après leurs infos ReplayGain. Ceux qui n'en ont pas sont réglés au niveau moyen de la bibliothèque.")
        ) {
            ForEach(Normalization.allCases) { n in
                ChoiceRow(n.label, subtitle: n.detail, selected: n == current) {
                    store.update { $0.normalization = n }
                }
            }
        }
    }
}

// MARK: - Stockage

/// Tailles proposées pour le cache d'écoute, en Mo.
private let cacheSizes = [512, 1024, 2048, 5120, 10240]

private func sizeLabel(_ mb: Int) -> String {
    mb >= 1024
        ? String(localized: "\(mb / 1024) Go", comment: "Taille du cache d'écoute, en gigaoctets")
        : String(localized: "\(mb) Mo", comment: "Taille du cache d'écoute, en mégaoctets")
}

private struct Usage: Sendable {
    var audio: Int64
    var tracks: Int
    var covers: Int64
}

/// Le cache d'écoute (taille au choix, place prise, morceaux gardés en entier) et celui des
/// pochettes, chacun avec « Vider ».
struct StoragePane: View {
    @Environment(SessionStore.self) private var store
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav
    @Environment(\.palette) private var rm
    @State private var usage: Usage?
    @State private var version = 0
    @State private var confirmClear = false

    var body: some View {
        let mb = store.session.audioCacheMb
        let maxBytes = Int64(mb) * 1024 * 1024
        let used = usage?.audio ?? 0
        VStack(alignment: .leading, spacing: 60) {
            SettingsGroup(
                String(localized: "Cache d'écoute"),
                note: String(localized: "Les morceaux écoutés restent sur l'Apple TV : réécoute sans téléchargement. tvOS peut vider ce cache s'il manque de place.")
            ) {
                HStack(spacing: 16) {
                    ForEach(cacheSizes, id: \.self) { size in
                        FilterPill(sizeLabel(size), selected: size == mb) { resize(size) }
                    }
                }
                .padding(.horizontal, 30)
                .padding(.vertical, 12)
                .focusSection()

                VStack(alignment: .leading, spacing: 16) {
                    // Jauge : place prise sur la limite choisie
                    ProgressView(value: min(1, max(0, Double(used) / Double(max(maxBytes, 1)))))
                        .progressViewStyle(.linear)
                        .tint(rm.accent)
                    Text(usage.map { formatBytes($0.audio, .cache) + " · " + String(localized: "\($0.tracks) morceaux gardés", comment: "Morceaux gardés en entier dans le cache d'écoute") } ?? "…")
                        .rmStyle(.bodySmall)
                        .foregroundStyle(rm.secondary)
                }
                .padding(.horizontal, 30)
                .padding(.vertical, 20)

                if used > 0 {
                    SettingButton(String(localized: "Vider le cache d'écoute"), icon: "trash", action: { confirmClear = true }) { _ in EmptyView() }
                }
            }

            SettingsGroup(String(localized: "Pochettes", comment: "Cache des pochettes d'albums")) {
                if (usage?.covers ?? 0) > 0 {
                    SettingButton(
                        String(localized: "Effacer les pochettes"), subtitle: usage.map { formatBytes($0.covers, .cache) },
                        icon: "photo.stack", action: clearCovers
                    ) { _ in EmptyView() }
                } else {
                    SettingRow(String(localized: "Pochettes", comment: "Cache des pochettes d'albums"), subtitle: usage.map { formatBytes($0.covers, .cache) } ?? "…", icon: "photo.stack")
                }
            }
        }
        .task(id: version) { await measure() }
        .alert("Vider le cache d'écoute ?", isPresented: $confirmClear) {
            Button("Annuler", role: .cancel) {}
            Button("Vider", role: .destructive) { clearAudio() }
        } message: {
            Text("Les morceaux seront de nouveau téléchargés à la prochaine écoute.")
        }
    }

    private func measure() async {
        let cache = player.audioCache
        usage = await Task.detached(priority: .utility) {
            Usage(audio: cache.usedBytes, tracks: cache.completeCount, covers: ImagePipeline.shared.diskSize())
        }.value
    }

    private func resize(_ mb: Int) {
        // Le lecteur suit aussi `audioCacheMb` ; on applique ici pour mesurer juste après
        store.update { $0.audioCacheMb = mb }
        let cache = player.audioCache
        Task {
            await Task.detached(priority: .utility) { cache.resize(bytes: Int64(mb) * 1024 * 1024) }.value
            version += 1
        }
    }

    private func clearAudio() {
        let cache = player.audioCache
        Task {
            await Task.detached(priority: .utility) { cache.clear() }.value
            version += 1
            nav.show(String(localized: "Cache d'écoute vidé"))
        }
    }

    /// Effacer le disque prend du temps : jamais sur le fil principal.
    private func clearCovers() {
        Task {
            await Task.detached(priority: .utility) { ImagePipeline.shared.clear() }.value
            version += 1
            nav.show(String(localized: "Pochettes effacées"))
        }
    }
}

// MARK: - Ma bibliothèque

/// La bibliothèque active (au choix s'il y en a plusieurs), ses chiffres, la place des formats et
/// le dernier scan.
struct LibraryPane: View {
    var data: SettingsData
    @Environment(SessionStore.self) private var store

    var body: some View {
        VStack(alignment: .leading, spacing: 60) {
            if let libs = data.libraries.value, libs.count > 1, let active = libs.active(store.session.libraryId) {
                SettingsGroup(String(localized: "Bibliothèque")) {
                    ForEach(libs) { lib in
                        ChoiceRow(
                            lib.name,
                            subtitle: String(localized: "\(lib.totalTracks) titres") + " · " + String(localized: "\(lib.totalAlbums) albums"),
                            icon: "music.note.house", selected: lib.id == active.id
                        ) {
                            store.update { $0.libraryId = lib.id }
                        }
                    }
                }
            }
            switch data.stats.state {
            case .loading:
                SettingsLoadingRow()
            case .failed:
                // Sans quoi la rubrique resterait vide, sans moyen de relancer
                SettingsFailedRow(title: String(localized: "Statistiques indisponibles"), icon: nil, loader: data.stats)
            case .loaded(let value, _):
                StatsCard(stats: value.0, scan: value.1)
            }
        }
    }
}

private struct StatsCard: View {
    var stats: LibraryStats
    var scan: String?
    @Environment(\.palette) private var rm

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 30) {
                StatCell(value: stats.totalTracks, label: String(localized: "titres", comment: "Sous le nombre de titres de la bibliothèque (le nombre est affiché au-dessus, en grand)"))
                StatCell(value: stats.totalAlbums, label: String(localized: "albums", comment: "Sous le nombre d'albums de la bibliothèque (le nombre est affiché au-dessus, en grand)"))
                StatCell(value: stats.totalArtists, label: String(localized: "artistes", comment: "Sous le nombre d'artistes de la bibliothèque (le nombre est affiché au-dessus, en grand)"))
                StatCell(value: stats.totalGenres, label: String(localized: "genres", comment: "Sous le nombre de genres de la bibliothèque (le nombre est affiché au-dessus, en grand)"))
            }
            FormatsBar(stats: stats)
                .padding(.top, 40)
            Text(
                [
                    String(localized: "\(formatLongDuration(stats.totalDurationSec, days: true)) d'écoute", comment: "Durée totale de la bibliothèque, ex. « 3 j 4 h d'écoute »"),
                    formatBytes(stats.totalSizeBytes, .library),
                    relativeServerTime(scan).map { String(localized: "scan \($0)", comment: "Dernier scan de la bibliothèque ; %@ : temps écoulé, ex. « il y a 3 h »") },
                ].compactMap { $0 }.joined(separator: " · ")
            )
            .rmStyle(.bodySmall)
            .foregroundStyle(rm.secondary)
            .padding(.top, 30)
        }
        .padding(40)
        .background(.white.opacity(0.06), in: .rect(cornerRadius: 30, style: .continuous))
    }
}

private struct StatCell: View {
    var value: Int64
    var label: String
    @Environment(\.palette) private var rm

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(formatCount(value))
                .font(.rm(.text, size: 24, weight: .extraBold, relativeTo: .title2))
                .tracking(-0.03 * 24 * tvTextScale)
                .foregroundStyle(rm.label)
            Text(label)
                .rmStyle(.bodySmall)
                .foregroundStyle(rm.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Couleur d'un format : or pour le DSD, vert pour le sans perte, gris pour le compressé.
private func formatColor(_ name: String, _ rm: Palette) -> Color {
    switch name.uppercased() {
    case "DSF", "DFF", "DSD", "ISO": rm.gold
    case "FLAC", "ALAC", "WAV", "AIFF", "APE", "WV": rm.lossless
    default: Color.white.opacity(0.35)
    }
}

/// La part de chaque format, en une barre, et les principaux en légende.
private struct FormatsBar: View {
    var stats: LibraryStats
    @Environment(\.palette) private var rm

    var body: some View {
        let total = stats.formats.reduce(Int64(0)) { $0 + $1.count }
        if total > 0 {
            // Les formats proches gardent leur famille de couleur, mais restent distincts par l'opacité
            let shown = stats.formats.sorted { $0.count > $1.count }
            // Sous 0,4 % un format ne serait qu'un trait : il n'a pas de part dans la barre
            let parts = shown.enumerated().filter { Double($0.element.count) / Double(total) >= 0.004 }
            VStack(alignment: .leading, spacing: 22) {
                GeometryReader { geo in
                    let gaps = CGFloat(max(0, parts.count - 1)) * 4
                    let kept = parts.reduce(Int64(0)) { $0 + $1.element.count }
                    HStack(spacing: 4) {
                        ForEach(parts, id: \.element.name) { i, f in
                            Rectangle()
                                .fill(formatColor(f.name, rm).opacity(1 - 0.12 * Double(i % 3)))
                                .frame(width: max(0, (geo.size.width - gaps) * CGFloat(f.count) / CGFloat(max(kept, 1))))
                        }
                    }
                }
                .frame(height: 16)
                .clipShape(.capsule)

                HStack(spacing: 30) {
                    ForEach(shown.prefix(5), id: \.name) { f in
                        HStack(spacing: 10) {
                            Circle().fill(formatColor(f.name, rm)).frame(width: 14, height: 14)
                            Text("\(f.name) \(max(1, f.count * 100 / total)) %", comment: "Part d'un format audio dans la bibliothèque ; %@ : le format (FLAC, MP3…), %lld : le pourcentage")
                                .font(.rm(.text, size: 12, weight: .medium, relativeTo: .caption))
                                .foregroundStyle(rm.soft)
                                .lineLimit(1)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Serveur

/// Le serveur : son nom, son adresse et l'état du réseau ; pour un administrateur, les appareils
/// du réseau (AirPlay, UPnP) que le serveur peut chercher.
struct ServerPane: View {
    var data: SettingsData
    @Environment(SessionStore.self) private var store
    @Environment(Reachability.self) private var reach

    var body: some View {
        let session = store.session
        VStack(alignment: .leading, spacing: 60) {
            SettingsGroup {
                SettingRow(
                    session.serverName ?? "RustMusic Server",
                    subtitle: session.serverUrl.map { $0.components(separatedBy: "://").last ?? $0 },
                    icon: "server.rack"
                ) {
                    // L'état du réseau, pas celui du compte : /me peut venir du cache hors ligne
                    ServerStatus(online: reach.state == .online && data.me.value != nil, known: reach.state == .online && data.me.error == nil)
                }
            }
            if let network = data.network.value {
                NetworkPlayersGroup(data: data, settings: network)
            }
        }
    }
}

private struct ServerStatus: View {
    var online: Bool
    /// Faux : hors ligne pour sûr ; vrai sans `online` : on ne sait pas encore.
    var known: Bool
    @Environment(\.palette) private var rm

    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(online ? rm.accent : rm.tertiary).frame(width: 12, height: 12)
            Text(online ? String(localized: "Connecté", comment: "État du serveur") : !known ? String(localized: "Hors ligne", comment: "État du serveur") : "…")
                .rmStyle(.labelMedium)
                .foregroundStyle(online ? rm.accentText : rm.secondary)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 10)
        .background(online ? rm.accentSoft : rm.surfaceHigh, in: .capsule)
    }
}

/// Les familles d'appareils du réseau que le serveur cherche (réglage du serveur, réservé aux
/// administrateurs : le groupe n'apparaît pas pour les autres).
private struct NetworkPlayersGroup: View {
    var data: SettingsData
    var settings: NetworkSettings
    @Environment(AppContainer.self) private var app
    @Environment(Navigator.self) private var nav

    var body: some View {
        SettingsGroup(
            String(localized: "Sur le réseau", comment: "Rubrique : appareils du réseau local (AirPlay, UPnP)"),
            note: String(localized: "La musique part du serveur vers l'appareil choisi ; l'Apple TV devient la télécommande.")
        ) {
            ToggleRow("AirPlay", icon: "airplayaudio", isOn: settings.airplay) { set(\.airplay, $0) }
            ToggleRow("UPnP / DLNA", icon: "hifispeaker.2", isOn: settings.upnp) { set(\.upnp, $0) }
        }
    }

    /// Tout de suite à l'écran ; le serveur suit, une écriture après l'autre (voir `SerialWrites`).
    private func set(_ key: WritableKeyPath<NetworkSettings, Bool>, _ on: Bool) {
        var next = settings
        next[keyPath: key] = on
        let network = data.network
        let client = app.client
        let nav = nav
        network.set(next)
        data.networkWrites.enqueue({ try await client.saveNetworkSettings(next).unwrap() }) { result, isLatest in
            switch result {
            case .success(let saved):
                if isLatest { network.set(saved) }
            case .failure(let error):
                if !error.isCancellation { nav.show(error.readable) }
                if isLatest { network.reload(silent: true) }
            }
        }
    }
}

// MARK: - À propos

/// La version de l'app et la politique de confidentialité, en code QR (pas de navigateur sur la
/// télé).
struct AboutPane: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 60) {
            SettingsGroup(String(localized: "Politique de confidentialité")) {
                QRCodeBlock(
                    url: privacyPolicyURL.absoluteString,
                    message: String(localized: "RustMusic ne collecte aucune donnée : l'app ne parle qu'à votre serveur. Scannez ce code avec votre téléphone pour lire la politique de confidentialité.")
                )
                .padding(.horizontal, 30)
                .padding(.vertical, 10)
            }
            SettingsGroup(String(localized: "Version")) {
                SettingRow(versionLine, icon: "appletv")
            }
        }
    }
}
