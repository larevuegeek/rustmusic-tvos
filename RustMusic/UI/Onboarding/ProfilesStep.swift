import SwiftUI
import UIKit

// MARK: - Choix du profil : chaque profil est un disque vinyle, étiquette à sa couleur

/// Les profils en une rangée de disques, centrée (elle défile si elle déborde, en suivant le
/// focus) ; le serveur en dessous, avec « Changer ».
struct ProfilesStep: View {
    var model: OnboardingModel
    var profils: [Profil]

    @Environment(SessionStore.self) private var store
    /// Un seul choix à la fois : pendant qu'un disque tourne, les autres ne répondent plus.
    @State private var picked: Int64?

    var body: some View {
        VStack(spacing: 0) {
            StepTitle(
                title: String(localized: "Qui écoute ?", comment: "Titre du choix du profil d'écoute"),
                subtitle: String(localized: "Choisissez votre disque : chaque profil garde ses favoris, ses playlists et son historique.", comment: "Chaque profil est dessiné comme un disque vinyle"),
                eyebrow: String(localized: "Bienvenue", comment: "Surtitre, affiché en capitales espacées"),
                alignment: .center
            )
            Spacer().frame(height: 50)
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 70) {
                    ForEach(Array(profils.enumerated()), id: \.element.id) { i, profil in
                        VinylProfile(
                            profil: profil, size: 250, enabled: picked == nil || picked == profil.id,
                            onPick: { picked = profil.id }, onChosen: { model.choose(profil) }
                        )
                        .rise(3 + min(i, 5))
                    }
                }
                .padding(.horizontal, 60)
                .padding(.vertical, 50)
                .frame(minWidth: 1740)
            }
            .scrollClipDisabled()
            Spacer().frame(height: 30)
            if let url = store.session.serverUrl {
                ServerChip(name: store.session.serverName, url: url, onChange: model.changeServer)
                    .frame(width: 760)
                    .rise(6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Un profil en disque vinyle : sillons fins, reflets fixes, étiquette à la couleur du profil
/// portant son icône ou son initiale. Survolé, le disque se soulève dans le halo de sa couleur ;
/// choisi, il tourne (l'étiquette avec lui, les reflets restent) avant d'ouvrir le profil.
private struct VinylProfile: View {
    var profil: Profil
    var size: CGFloat
    var enabled: Bool
    var onPick: () -> Void
    var onChosen: () -> Void

    @Environment(\.palette) private var rm
    @State private var spin: Double = 0
    @State private var spinning = false

    var body: some View {
        let color = Color(hexString: profil.color) ?? rm.accent
        // Le disque n'est jamais désactivé : il garde le focus pendant qu'il tourne
        Button {
            guard enabled, !spinning else { return }
            spinning = true
            onPick()
            withAnimation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.9)) {
                spin = 540
            } completion: {
                onChosen()
            }
        } label: {
            FocusAware { focused in
                VStack(spacing: 0) {
                    ZStack {
                        VinylGrooves()
                        // Étiquette : tourne avec le disque
                        ProfileDiscLabel(profil: profil, size: size * 0.40)
                            .rotationEffect(.degrees(spin))
                    }
                    .frame(width: size, height: size)
                    .shadow(color: color.opacity(focused ? 0.8 : 0.4), radius: focused ? 44 : 22)
                    .scaleEffect(focused ? 1.12 : 1)
                    Spacer().frame(height: focused ? 36 : 24)
                    Text(profil.name)
                        .rmStyle(.titleMedium)
                        .foregroundStyle(focused ? rm.label : rm.soft)
                        .lineLimit(1)
                        .truncationMode(.tail)
                    if isAdmin(profil.role) {
                        Spacer().frame(height: 10)
                        AdminBadge()
                    }
                }
                .frame(width: size + 40)
                .animation(.spring(response: 0.35, dampingFraction: 0.75), value: focused)
            }
        }
        .buttonStyle(PressStyle(scale: 0.95))
        .opacity(enabled ? 1 : 0.35)
        .animation(.easeInOut(duration: 0.25), value: enabled)
        .accessibilityHint("Choisir ce profil")
    }
}

/// Badge « Admin » : couronne et texte dorés sur un fond doré très atténué, en aplat.
private struct AdminBadge: View {
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "crown.fill").font(.system(size: 18, weight: .semibold))
            Text("Admin").font(.rm(.text, size: 11, weight: .semibold, relativeTo: .caption))
        }
        .foregroundStyle(Color.gold)
        .padding(.leading, 14)
        .padding(.trailing, 18)
        .padding(.vertical, 6)
        .onboardingGoldPill()
    }
}

private func isAdmin(_ role: String) -> Bool {
    ["admin", "owner", "administrateur"].contains(role.lowercased())
}

// MARK: - Étiquette

/// L'étiquette ronde d'un disque de profil : sa couleur en dégradé, et son visage dessus
/// (icône choisie, photo servie par le serveur, ou initiale).
private struct ProfileDiscLabel: View {
    var profil: Profil
    var size: CGFloat

    @Environment(AppContainer.self) private var app
    @Environment(\.palette) private var rm
    @Environment(\.displayScale) private var displayScale
    @State private var photo: UIImage?

    var body: some View {
        let color = Color(hexString: profil.color) ?? rm.accent
        ZStack {
            Circle().fill(LinearGradient(colors: [color, color.lerp(.black, 0.3)], startPoint: .topLeading, endPoint: .bottomTrailing))
            if let icon = profilePresetIcon(profil.avatar) {
                Image(systemName: icon).font(.system(size: size * 0.36, weight: .semibold)).foregroundStyle(.white)
            } else if let photo {
                Image(uiImage: photo).resizable().scaledToFill()
            } else {
                // Taille en points de télé : `Font.rm` l'agrandirait encore
                Text(firstGrapheme(profil.name)?.uppercased() ?? "?")
                    .font(.rm(.text, size: size * 0.46 / tvTextScale, weight: .extraBold))
                    .tracking(-0.04 * size * 0.46)
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .task(id: profil.avatar) { await loadPhoto() }
    }

    /// La photo du profil (elle n'est pas publique : le pipeline d'images l'envoie avec les
    /// en-têtes de la session), décodée hors du fil principal à la taille de l'étiquette.
    private func loadPhoto() async {
        guard let avatar = profil.avatar, avatar.hasPrefix("/"), let base = app.client.serverURL() else { return }
        let url = base.appending(path: "api/account/profils/\(profil.id)/avatar")
        guard let image = try? await ImagePipeline.shared.image(url, pixels: ImagePipeline.bucket(size * displayScale), client: app.client),
              !Task.isCancelled
        else { return }
        photo = image
    }
}
