import SwiftUI

/// L'accueil : choix du serveur, connexion (mot de passe, double authentification, ou code
/// d'appairage), puis choix du profil. La coquille ouvre l'app dès qu'un profil est choisi.
///
/// Sur la télé, chaque étape tient sur un écran, en deux colonnes : à gauche ce qu'elle est
/// (titre, explications), à droite ce qu'on y fait (la carte en verre). Le bouton Menu de la
/// télécommande ramène à l'étape d'avant.
struct OnboardingScreen: View {
    @Environment(AppContainer.self) private var app
    @State private var model: OnboardingModel?

    var body: some View {
        ZStack {
            GlowBackdrop()
            if let model {
                OnboardingContent(model: model)
            }
        }
        .onAppear {
            guard model == nil else { return }
            let m = OnboardingModel(app: app)
            model = m
            m.restart()
            #if DEBUG
            if let step = OnboardingStep.launchArgument { m.go(step) }
            // Tests d'interface : `-demo` entre directement dans la démo
            if ProcessInfo.processInfo.arguments.contains("-demo") { m.startDemo() }
            #endif
        }
    }
}

private struct OnboardingContent: View {
    var model: OnboardingModel

    @Environment(SessionStore.self) private var store

    /// Le choix du serveur et celui du profil n'ont pas d'étape d'avant : Menu y quitte l'app.
    private var canGoBack: Bool { model.step != .server && !model.step.isProfiles }

    var body: some View {
        let step = model.step
        ZStack {
            stepView(step)
                .id(step.screenKey)
                .transition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.easeInOut(duration: 0.3), value: step.screenKey)
        .onExitCommand(perform: canGoBack ? { model.back() } : nil)
        .onChange(of: store.session.isSignedIn) { _, signedIn in
            model.sessionChanged(signedIn: signedIn)
        }
    }

    @ViewBuilder
    private func stepView(_ step: OnboardingStep) -> some View {
        switch step {
        case .server: ServerStep(model: model)
        case .login(let url, let name): LoginStep(model: model, url: url, name: name)
        case .twoFactor(_, let challenge): TwoFactorStep(model: model, challenge: challenge)
        case .pair(let url, let name): PairStep(model: model, url: url, name: name)
        case .profiles(let profils): ProfilesStep(model: model, profils: profils)
        }
    }
}

#if DEBUG
extension OnboardingStep {
    /// L'étape demandée au lancement (`-onboardingStep login|twoFactor|pair|profiles`), pour les tests
    /// d'interface et les captures : sans serveur ni compte, on y va directement.
    static var launchArgument: OnboardingStep? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-onboardingStep"), i + 1 < args.count else { return nil }
        let url = "http://192.168.1.20:4747", name = "Salon"
        switch args[i + 1] {
        case "login": return .login(url: url, name: name)
        case "twoFactor": return .twoFactor(url: url, challenge: "demo")
        case "pair": return .pair(url: nil, name: nil)
        case "profiles": return .profiles([
            Profil(id: 1, name: "David", color: "#22c55e", role: "admin"),
            Profil(id: 2, name: "Camille", color: "#a855f7"),
            Profil(id: 3, name: "Léo", color: "#f97316"),
            Profil(id: 4, name: "Salon", color: "#3b82f6"),
        ])
        default: return nil
        }
    }
}
#endif

// MARK: - Pièces communes des étapes

/// Apparition échelonnée : fondu et léger glissement vers le haut.
private struct Rise: ViewModifier {
    var order: Int
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 36)
            .onAppear {
                withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.56).delay(Double(order) * 0.09)) { shown = true }
            }
    }
}

extension View {
    /// Apparition échelonnée d'un élément de l'accueil (`order` : son rang).
    func rise(_ order: Int) -> some View { modifier(Rise(order: order)) }
}

/// Une étape en deux colonnes : `info` à gauche (titre, explications), `form` à droite (la carte
/// en verre et ses boutons).
///
/// Chaque colonne est une section de focus : ← et → passent d'une colonne à l'autre même quand
/// rien ne se trouve juste en face (le bouton de démo, en bas à gauche, depuis le haut de la carte).
struct StepColumns<Info: View, Form: View>: View {
    @ViewBuilder var info: Info
    @ViewBuilder var form: Form

    var body: some View {
        HStack(alignment: .center, spacing: 110) {
            VStack(alignment: .leading, spacing: 0) { info }
                .frame(width: 600, alignment: .leading)
                .focusSection()
            VStack(spacing: 0) { form }
                .frame(width: 860)
                .focusSection()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Le logo en tête d'étape.
struct StepLogo: View {
    var body: some View { RustMusicIcon(size: 130).rise(0) }
}

/// Une pastille en verre et son symbole, en tête d'étape (double authentification, appairage).
struct StepBadge: View {
    var symbol: String
    @Environment(\.palette) private var rm

    var body: some View {
        GlassTile(size: 130, radius: 38) {
            Image(systemName: symbol).font(.system(size: 54, weight: .medium)).foregroundStyle(rm.accent)
        }
        .rise(0)
    }
}

/// Titre de page : surtitre vert espacé, titre extra-gras serré (comme le logotype), sous-titre adouci.
/// `alignment` : à gauche dans une colonne, centré seul à l'écran.
struct StepTitle: View {
    var title: String
    var subtitle: String
    var eyebrow: String?
    var alignment: HorizontalAlignment = .leading

    @Environment(\.palette) private var rm

    private var textAlignment: TextAlignment { alignment == .center ? .center : .leading }

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            Spacer().frame(height: 44)
            if let eyebrow {
                Overline(eyebrow, tracking: 0.18).rise(1)
                Spacer().frame(height: 16)
            }
            Text(title)
                .font(.rm(.text, size: 30, weight: .extraBold, relativeTo: .largeTitle))
                .tracking(-0.04 * 30 * tvTextScale)
                .multilineTextAlignment(textAlignment)
                .foregroundStyle(rm.label)
                .rise(1)
            Spacer().frame(height: 18)
            Text(subtitle)
                .rmStyle(.bodyLarge)
                .foregroundStyle(rm.secondary)
                .multilineTextAlignment(textAlignment)
                .frame(maxWidth: 820, alignment: alignment == .center ? .center : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .rise(2)
        }
    }
}

/// Message d'erreur d'une étape, centré en rouge.
struct StepError: View {
    var error: String?
    @Environment(\.palette) private var rm

    var body: some View {
        if let error {
            Text(error)
                .rmStyle(.bodyMedium)
                .foregroundStyle(rm.danger)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .transition(.opacity)
        }
    }
}

/// Le bouton principal d'une étape : pleine largeur, sous les champs.
struct StepButton: View {
    var text: String
    var busy: Bool
    var enabled: Bool = true
    var trailing: String? = "arrow.right"
    var action: () -> Void

    var body: some View {
        PrimaryButton(text, trailingIcon: trailing, enabled: enabled, busy: busy, wide: true, action: action)
            .padding(.top, 14)
    }
}

/// Remarque discrète sous les boutons, précédée d'une icône d'information.
struct InfoNote: View {
    var text: String
    @Environment(\.palette) private var rm

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: "info.circle.fill").font(.system(size: 22))
            Text(text).rmStyle(.bodySmall).fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(rm.tertiary)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Verre

/// Carte « verre liquide » : les lueurs du fond réfractées au travers (verre natif de tvOS 26),
/// voile sombre, reflet diagonal et liseré spéculaire (vif en haut à gauche, éteint au milieu,
/// rappel en bas à droite).
struct PremiumCard<Content: View>: View {
    @ViewBuilder var content: Content

    @Environment(\.palette) private var rm

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 48, style: .continuous)
        let sheen: [Color] = [.white.opacity(0.13), .clear, .white.opacity(0.06)]
        let rim: [Color] = [.white.opacity(0.6), .white.opacity(0.08), .white.opacity(0.3)]
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(44)
            .frame(maxWidth: .infinity)
            .background {
                ZStack {
                    shape.fill(rm.background.opacity(0.16))
                    shape.fill(LinearGradient(colors: sheen, startPoint: .topLeading, endPoint: .bottomTrailing))
                }
                .allowsHitTesting(false)
            }
            .glassEffect(.regular, in: shape)
            .overlay {
                shape.strokeBorder(LinearGradient(colors: rim, startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5)
                    .allowsHitTesting(false)
            }
    }
}

/// Pastille en verre : voile clair dégradé et liseré lumineux en haut, comme la carte.
struct GlassTile<Content: View>: View {
    var size: CGFloat
    var radius: CGFloat
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [.white.opacity(0.10), .white.opacity(0.03)], startPoint: .top, endPoint: .bottom),
                in: shape
            )
            .overlay(
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom),
                    lineWidth: 1.5
                )
            )
    }
}

extension View {
    /// Encart posé dans la carte en verre (serveurs trouvés, serveur choisi) : voile blanc uni, liseré clair.
    func glassInset(cornerRadius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self
            .background(.white.opacity(0.05), in: shape)
            .overlay(shape.strokeBorder(.white.opacity(0.08), lineWidth: 1.5))
    }

    /// Fond des pilules dorées (formats audio, badge « Admin ») : or très atténué, en aplat, sans bordure.
    func onboardingGoldPill() -> some View {
        background(Color.gold.opacity(0.12), in: Capsule())
    }
}

/// Fond : quelques lueurs colorées très douces qui dérivent lentement, sur un noir profond.
private struct GlowBackdrop: View {
    @Environment(\.palette) private var rm
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var t: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let unit = min(w, 900)
            let strength = 0.7
            ZStack {
                rm.background
                glow(rm.accent, 0.30 * strength, CGPoint(x: w * (0.10 + 0.05 * t), y: h * 0.16), 0.75 * unit)
                // Deux lueurs derrière la carte (colonne de droite), pour que le verre ait de la couleur à réfracter
                glow(rm.accent, 0.30 * strength, CGPoint(x: w * (0.56 + 0.04 * t), y: h * 0.48), 0.40 * unit)
                glow(Color(hex: 0x14B8A6), 0.28 * strength, CGPoint(x: w * (0.80 - 0.04 * t), y: h * (0.60 + 0.04 * t)), 0.42 * unit)
                glow(Color(hex: 0x6366F1), 0.5 * strength, CGPoint(x: w * 0.88, y: h * (0.86 - 0.05 * t)), 0.6 * unit)
                glow(.gold, 0.10 * strength, CGPoint(x: w * (0.06 + 0.04 * t), y: h * 0.88), 0.45 * unit)
                // « Noir profond » : vignette sur les bords, fondu au noir dans la moitié basse
                RadialGradient(colors: [.clear, .black.opacity(0.35)], center: UnitPoint(x: 0.5, y: 0.45), startRadius: 0, endRadius: max(w, h) * 0.7)
                LinearGradient(stops: [.init(color: .clear, location: 0.5), .init(color: .black.opacity(0.45), location: 1)], startPoint: .top, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 16).repeatForever(autoreverses: true)) { t = 1 }
        }
    }

    private func glow(_ color: Color, _ alpha: Double, _ center: CGPoint, _ r: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color.opacity(alpha), color.opacity(0)], center: .center, startRadius: 0, endRadius: r))
            .frame(width: r * 2, height: r * 2)
            .position(center)
    }
}
