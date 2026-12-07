import SwiftUI

/// Premier écran : la marque à gauche (et la démo, pour qui n'a pas de serveur), à droite les
/// serveurs trouvés sur le réseau ou une adresse à saisir.
struct ServerStep: View {
    var model: OnboardingModel

    @Environment(SessionStore.self) private var store
    @Environment(\.palette) private var rm
    @State private var address = ""
    @State private var servers: [DiscoveredServer] = []
    @FocusState private var addressFocused: Bool
    /// Le serveur trouvé qui a le focus (son adresse).
    @FocusState private var serverFocus: String?

    var body: some View {
        StepColumns {
            brand
        } form: {
            PremiumCard {
                serversHeader
                serversList
                OrDivider()
                Field(
                    text: $address, label: String(localized: "Adresse du serveur"), icon: "link",
                    prompt: String(localized: "Ex. 192.168.1.20:3000 ou musique.exemple.fr"),
                    keyboard: .URL, contentType: .URL, capitalization: .never, autocorrect: false,
                    focus: $addressFocused,
                    onSubmit: { if address.nonBlank != nil { model.connect(address) } }
                )
                StepError(error: model.error)
                StepButton(text: String(localized: "Continuer"), busy: model.busy, enabled: address.nonBlank != nil) { model.connect(address) }
            }
            .rise(3)

            Spacer().frame(height: 36)
            HStack(spacing: 32) {
                GhostButton(String(localized: "Code d'appairage"), icon: "key.fill") { model.go(.pair(url: nil, name: nil)) }
                InfoNote(text: String(localized: "Le code se crée dans Réglages › Applications mobiles, sur l'interface web.", comment: "« Réglages › Applications mobiles » : menu de l'interface web de RustMusic Server, à traduire comme dans cette interface"))
            }
            .rise(4)
        }
        .onAppear { if address.isEmpty { address = store.current.serverUrl ?? "" } }
        .task {
            for await found in discoverServers() { servers = found }
        }
        // Le focus de départ : le premier serveur trouvé (presque toujours celui qu'on veut, une
        // seule pression pour s'y connecter), sinon l'adresse. On laisse un instant à la recherche,
        // sous le splash ; un serveur trouvé plus tard reprend le focus tant qu'on n'a rien saisi.
        .task {
            try? await Task.sleep(for: .milliseconds(500))
            if let first = servers.first { serverFocus = first.id } else { addressFocused = true }
        }
        .onChange(of: servers) { old, new in
            if old.isEmpty, let first = new.first, addressFocused, address.isEmpty { serverFocus = first.id }
        }
    }

    // MARK: Marque

    private var brand: some View {
        VStack(alignment: .leading, spacing: 0) {
            RustMusicIcon(size: 170)
                .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
                .rise(0)
            Spacer().frame(height: 44)
            RustMusicWordmark(fontSize: 40).rise(1)
            Spacer().frame(height: 14)
            Text("Votre musique en qualité studio, partout.")
                .rmStyle(.bodyLarge)
                .foregroundStyle(rm.soft)
                .rise(2)
            Spacer().frame(height: 20)
            // Ce que RustMusic est, en une ligne discrète
            HStack(spacing: 0) {
                Image(systemName: "chevron.left.forwardslash.chevron.right")
                    .font(.system(size: 20, weight: .bold)).foregroundStyle(rm.accent)
                Spacer().frame(width: 10)
                Text("Open source").rmStyle(.bodySmall).foregroundStyle(rm.secondary)
                Circle().fill(rm.tertiary).frame(width: 6, height: 6).padding(.horizontal, 18)
                Image(systemName: "heart").font(.system(size: 22, weight: .semibold)).foregroundStyle(rm.accent)
                Spacer().frame(width: 10)
                Text("Gratuit").rmStyle(.bodySmall).foregroundStyle(rm.secondary)
            }
            .rise(2)
            Spacer().frame(height: 28)
            // Les qualités audio que l'application sait lire (le reste est converti en FLAC par le serveur)
            HStack(spacing: 12) {
                ForEach(["HI-RES", "DSD", "SACD", "FLAC", "ALAC", "WAV"], id: \.self) { GoldPill(label: $0) }
            }
            .rise(2)

            // Pas encore de serveur : une bibliothèque de démonstration, sans compte ni réseau
            Spacer().frame(height: 70)
            Text("Pas encore de serveur ? Découvrez l'app avec une bibliothèque de démonstration.")
                .rmStyle(.bodySmall)
                .foregroundStyle(rm.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .rise(5)
            Spacer().frame(height: 20)
            GhostButton(String(localized: "Essayer la démo"), icon: "play.circle") { if !model.busy { model.startDemo() } }
                .rise(5)
        }
    }

    // MARK: Serveurs du réseau

    private var serversHeader: some View {
        HStack(spacing: 0) {
            Image(systemName: "wifi").font(.system(size: 22, weight: .semibold)).foregroundStyle(rm.heading)
            Spacer().frame(width: 12)
            Text("SUR CE RÉSEAU")
                .font(.rm(.text, size: 11, weight: .bold, relativeTo: .caption))
                .tracking(0.1 * 11 * tvTextScale)
                .foregroundStyle(rm.heading)
            Spacer(minLength: 16)
            if servers.isEmpty {
                ProgressView().scaleEffect(0.6).frame(width: 40, height: 30)
                Spacer().frame(width: 10)
                Text("Recherche…").rmStyle(.bodySmall).foregroundStyle(rm.secondary)
            }
        }
        .padding(.bottom, 18)
    }

    @ViewBuilder
    private var serversList: some View {
        if servers.isEmpty {
            HStack(spacing: 20) {
                GlassTile(size: 64, radius: 18) {
                    Image(systemName: "wifi.exclamationmark").font(.system(size: 28, weight: .medium)).foregroundStyle(rm.soft)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Aucun serveur détecté").rmStyle(.bodyMedium).foregroundStyle(rm.soft)
                    Text("Le serveur doit être sur le même réseau que l'Apple TV").rmStyle(.bodySmall).foregroundStyle(rm.tertiary)
                }
                Spacer(minLength: 0)
            }
            .padding(22)
            .frame(maxWidth: .infinity)
            .glassInset(cornerRadius: 26)
        } else {
            // Trois serveurs visibles au plus : la liste défile au-delà, en suivant le focus
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(servers) { server in
                        ServerRow(server: server) { if !model.busy { model.connect(server.url) } }
                            .focused($serverFocus, equals: server.id)
                    }
                }
                .padding(8)
            }
            .scrollClipDisabled()
            .frame(maxHeight: CGFloat(min(servers.count, 3)) * 112 + 16)
            .glassInset(cornerRadius: 26)
            .animation(.easeInOut(duration: 0.25), value: servers)
        }
    }
}

/// Un serveur trouvé sur le réseau : son nom et son adresse ; le choisir s'y connecte.
private struct ServerRow: View {
    var server: DiscoveredServer
    var action: () -> Void

    @Environment(\.palette) private var rm

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                HStack(spacing: 20) {
                    ServerTile(size: 64, radius: 18, icon: 28)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(server.name).rmStyle(.titleMedium).foregroundStyle(rm.label).lineLimit(1)
                        Text(server.url.replacingOccurrences(of: "http://", with: ""))
                            .font(.rm(.mono, size: 12, weight: .medium, relativeTo: .caption))
                            .foregroundStyle(rm.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    DisclosureChevron(color: focused ? rm.accentText : nil)
                }
                .padding(.horizontal, 18)
                .frame(height: 104)
                .focusRow(focused)
            }
        }
        .buttonStyle(PressStyle(scale: 0.98))
    }
}

/// Le serveur visé, rappelé en haut de la carte ; `onChange` ajoute « Changer ».
struct ServerChip: View {
    var name: String?
    var url: String
    var onChange: (() -> Void)? = nil

    @Environment(\.palette) private var rm

    var body: some View {
        HStack(spacing: 20) {
            ServerTile(size: 60, radius: 17, icon: 26)
            VStack(alignment: .leading, spacing: 4) {
                Text(name ?? String(localized: "Votre serveur", comment: "Serveur choisi dont on ne connaît pas le nom")).rmStyle(.titleSmall).foregroundStyle(rm.label).lineLimit(1)
                Text(url.components(separatedBy: "://").last ?? url)
                    .font(.rm(.mono, size: 12, weight: .medium, relativeTo: .caption))
                    .foregroundStyle(rm.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            Spacer(minLength: 0)
            if let onChange {
                TextAction(String(localized: "Changer", comment: "Changer de serveur"), style: .labelMedium, action: onChange)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .glassInset(cornerRadius: 24)
    }
}

/// Pastille d'un serveur : icône de serveur d'accent sur fond d'accent doux.
private struct ServerTile: View {
    var size: CGFloat
    var radius: CGFloat
    var icon: CGFloat
    @Environment(\.palette) private var rm

    var body: some View {
        Image(systemName: "server.rack")
            .font(.system(size: icon, weight: .medium))
            .foregroundStyle(rm.accentText)
            .frame(width: size, height: size)
            .background(rm.accentSoft, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

private struct OrDivider: View {
    @Environment(\.palette) private var rm

    var body: some View {
        HStack(spacing: 20) {
            rm.separator.frame(height: 1.5)
            Text("ou").rmStyle(.bodySmall).foregroundStyle(rm.tertiary)
            rm.separator.frame(height: 1.5)
        }
        .padding(.vertical, 26)
    }
}

/// Pilule d'un format audio, en aplat : or sur fond or très atténué, sans bordure ni dégradé.
private struct GoldPill: View {
    var label: String

    var body: some View {
        Text(label)
            .font(.rm(.text, size: 10, weight: .semibold, relativeTo: .caption2))
            .tracking(0.12 * 10 * tvTextScale)
            .foregroundStyle(Color.gold)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 18)
            .padding(.vertical, 9)
            .onboardingGoldPill()
    }
}
