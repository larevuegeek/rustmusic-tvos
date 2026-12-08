import SwiftUI

// Les pages de détail de la télé (album, playlist, mix, titres aimés) : en deux volets. À
// gauche, fixe, la pochette, le titre et les boutons ; à droite, les titres, qui défilent. Le
// fond prend les couleurs de la pochette.

/// Fond d'une page : les deux couleurs dominantes de la pochette en dégradé sombre (celles du
/// texte `seed` sans pochette).
struct CoverBackdrop: View {
    var path: String?
    var seed: String
    /// Couleur imposée (playlist, mix, genre) plutôt que celles de la pochette.
    var tint: Color?

    @Environment(AppContainer.self) private var app
    @Environment(\.palette) private var rm
    @State private var colors: CoverColors?

    var body: some View {
        let c = colors ?? .fallback(seed: seed)
        let top = tint ?? c.top
        let bottom = tint?.lerp(.black, 0.6) ?? c.bottom
        ZStack {
            rm.background
            LinearGradient(colors: [top.opacity(0.62), bottom.opacity(0.4), rm.background.opacity(0)], startPoint: .topLeading, endPoint: .bottomTrailing)
            LinearGradient(colors: [.clear, rm.background.opacity(0.7)], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .animation(.easeOut(duration: 0.5), value: colors)
        .task(id: path) {
            guard tint == nil, let url = app.client.coverURL(path) else { return }
            colors = await ImagePipeline.shared.colors(url, client: app.client)
        }
    }
}

/// Les deux volets d'une page : `header` à gauche (520 pt, fixe), `content` à droite (défile).
/// Chaque volet est une section de focus : ← revient toujours aux boutons de gauche.
struct DetailPane<Header: View, Content: View>: View {
    @ViewBuilder var header: Header
    @ViewBuilder var content: Content

    /// « Lecture » prend le focus à l'ouverture de la page.
    @FocusState private var playFocused: Bool
    /// Le focus n'est posé qu'à la première apparition : au retour d'une page ouverte depuis
    /// celle-ci, tvOS le rend là où il était.
    @State private var focusPlaced = false

    var body: some View {
        HStack(alignment: .top, spacing: 90) {
            VStack(alignment: .leading, spacing: 0) { header }
                .frame(width: 500, alignment: .leading)
                .frame(maxHeight: .infinity, alignment: .top)
                .focusSection()
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) { content }
                    .padding(.vertical, 24)
            }
            .scrollClipDisabled()
            .focusSection()
        }
        .environment(\.playFocus, $playFocused)
        // La page arrive après son chargement : tvOS pose le focus sur le premier bouton venu
        // (le lien de l'artiste, au-dessus de « Lecture ») ; on le déplace sur « Lecture »
        .task {
            guard !focusPlaced else { return }
            focusPlaced = true
            try? await Task.sleep(for: .milliseconds(50))
            playFocused = true
        }
    }
}

extension EnvironmentValues {
    /// Le focus de « Lecture » dans la page ouverte (`DetailPane`), s'il y en a une.
    @Entry var playFocus: FocusState<Bool>.Binding? = nil
}

extension View {
    /// `focused(_:)` quand il y a un état de focus, rien sinon.
    @ViewBuilder
    func focused(_ binding: FocusState<Bool>.Binding?) -> some View {
        if let binding {
            focused(binding)
        } else {
            self
        }
    }
}

/// Le titre d'une page : surtitre (« ALBUM · 2019 »), titre extra-gras, sous-titre, chiffres.
struct DetailHeading: View {
    var overline: String?
    var title: String
    /// L'artiste d'un album, la description d'une playlist.
    var subtitle: String?
    /// Le sous-titre ouvre une page (l'artiste) : il devient un bouton.
    var onSubtitle: (() -> Void)?
    /// « 12 titres · 48 min · 1,2 Go »
    var meta: String?

    @Environment(\.palette) private var rm

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let overline {
                Overline(overline, tracking: 0.16).padding(.bottom, 12)
            }
            Text(title)
                .font(.rm(.text, size: 24, weight: .extraBold, relativeTo: .title))
                .tracking(-0.03 * 24 * tvTextScale)
                .foregroundStyle(rm.label)
                .lineLimit(3)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
            if let subtitle {
                if let onSubtitle {
                    TextAction(subtitle, color: rm.soft, style: .titleMedium, action: onSubtitle)
                        .padding(.leading, -24)
                        .padding(.top, 4)
                } else {
                    Text(subtitle)
                        .rmStyle(.bodyMedium)
                        .foregroundStyle(rm.soft)
                        .lineLimit(3)
                        .padding(.top, 10)
                }
            }
            if let meta {
                Text(meta)
                    .rmStyle(.bodySmall)
                    .foregroundStyle(rm.secondary)
                    .padding(.top, 10)
            }
        }
    }
}

/// « Lecture » et « Aléatoire », côte à côte ; `extra` : un troisième bouton (nouveau tirage).
struct PlayButtons<Extra: View>: View {
    var playLabel: String
    var onPlay: () -> Void
    var onShuffle: () -> Void
    @ViewBuilder var extra: Extra

    @Environment(\.playFocus) private var playFocus

    init(playLabel: String = String(localized: "Lecture"), onPlay: @escaping () -> Void, onShuffle: @escaping () -> Void, @ViewBuilder extra: () -> Extra) {
        self.playLabel = playLabel
        self.onPlay = onPlay
        self.onShuffle = onShuffle
        self.extra = extra()
    }

    var body: some View {
        HStack(spacing: 24) {
            // À l'ouverture d'un album, le focus vient ici, pas sur le lien de l'artiste au-dessus
            PrimaryButton(playLabel, icon: "play.fill", action: onPlay)
                .focused(playFocus)
            IconButton(symbol: "shuffle", label: String(localized: "Aléatoire"), action: onShuffle)
            extra
        }
    }
}

extension PlayButtons where Extra == EmptyView {
    init(playLabel: String = String(localized: "Lecture"), onPlay: @escaping () -> Void, onShuffle: @escaping () -> Void) {
        self.init(playLabel: playLabel, onPlay: onPlay, onShuffle: onShuffle) { EmptyView() }
    }
}

/// Bouton rond à symbole seul (aléatoire, aimer, nouveau tirage) : voile clair, blanc survolé.
struct IconButton: View {
    var symbol: String
    var label: String
    var tint: Color? = nil
    var action: () -> Void

    @Environment(\.palette) private var rm

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                Image(systemName: symbol)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(focused ? Color.nightInk : (tint ?? rm.label))
                    .frame(width: 80, height: 80)
                    .background(focused ? Color.softWhite : .white.opacity(0.08), in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(focused ? 0 : 0.16), lineWidth: 2))
                    .focusLift(focused, scale: 1.1)
            }
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}

/// « Épingler à l'accueil » d'un artiste ou d'une playlist : l'épingle pleine, en accent, quand
/// c'est fait ; l'appui bascule.
struct PinButton: View {
    var pinned: Bool
    var action: () -> Void

    @Environment(\.palette) private var rm

    var body: some View {
        IconButton(
            symbol: pinned ? "pin.fill" : "pin",
            label: pinned ? String(localized: "Retirer de l'accueil") : String(localized: "Épingler à l'accueil"),
            tint: pinned ? rm.accentText : nil,
            action: action
        )
    }
}

/// En-tête d'un disque, dans la liste d'un album à plusieurs disques.
struct DiscHeader: View {
    var number: Int
    @Environment(\.palette) private var rm

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "opticaldisc").font(.system(size: 24, weight: .semibold))
            Text(String(localized: "Disque \(number)")).rmStyle(.labelLarge)
        }
        .foregroundStyle(rm.secondary)
        .padding(.leading, 26)
        .padding(.top, 30)
        .padding(.bottom, 10)
    }
}

/// Page en attente ou en échec, centrée à la place des deux volets.
struct DetailLoadView<Value, Content: View>: View {
    var loader: Loader<Value>
    @ViewBuilder var content: (Value) -> Content

    init(_ loader: Loader<Value>, @ViewBuilder content: @escaping (Value) -> Content) {
        self.loader = loader
        self.content = content
    }

    var body: some View {
        switch loader.state {
        case .loading:
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed(let message):
            ErrorState(message) { loader.reload() }.frame(maxWidth: .infinity, maxHeight: .infinity)
        case .loaded(let value, _):
            content(value)
        }
    }
}
