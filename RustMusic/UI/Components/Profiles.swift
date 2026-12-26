import SwiftUI

// Pas de `ProfileToolbarItem` comme sur iPhone : tvOS n'a pas de barre d'outils en haut à droite
// des pages. Le profil s'ouvre depuis l'onglet Réglages de la barre du haut.

/// Avatar rond d'un profil (en-têtes, réglages) : icône choisie, photo, ou initiale sur sa couleur.
/// Remplit son cadre.
struct ProfileAvatar: View {
    var profil: Profil?
    @Environment(\.palette) private var rm

    init(_ profil: Profil?) { self.profil = profil }

    var body: some View {
        let color = Color(hexString: profil?.color) ?? rm.accent
        ProfileLook(profil: profil) { icon in
            ZStack {
                color
                GeometryReader { geo in
                    Image(systemName: icon)
                        .resizable()
                        .scaledToFit()
                        .foregroundStyle(color.faceInk)
                        .frame(width: geo.size.width * 0.5, height: geo.size.height * 0.5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        } initial: {
            GeometryReader { geo in
                Text(firstGrapheme(profil?.name)?.uppercased() ?? "?")
                    .font(.rm(.text, size: max(geo.size.width * 0.42, 1), weight: .bold))
                    .foregroundStyle(color.faceInk)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(LinearGradient(colors: [color, color.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
        }
        .clipShape(.circle)
        .accessibilityLabel(profil?.name ?? String(localized: "Profil"))
    }
}

/// Le profil en petit disque (réglages, choix du profil) : une galette de vinyle, l'étiquette à
/// sa couleur ; l'actif cerclé d'un fin anneau d'accent, les autres atténués.
struct ProfileDisc: View {
    var profil: Profil
    var size: CGFloat
    var active: Bool
    @Environment(\.palette) private var rm

    init(_ profil: Profil, size: CGFloat, active: Bool) {
        self.profil = profil
        self.size = size
        self.active = active
    }

    var body: some View {
        ZStack {
            VinylGrooves()
            ProfileLabel(profil, size: size * 0.40)
        }
        .padding(4)
        .overlay {
            // L'actif : un fin anneau d'accent autour du disque (pas de lueur colorée)
            if active { Circle().strokeBorder(rm.accent.opacity(0.8), lineWidth: 1.5) }
        }
        .frame(width: size, height: size)
        .opacity(active ? 1 : 0.55)
    }
}

/// L'étiquette ronde d'un disque de profil : sa couleur en dégradé, et son visage (photo, icône
/// choisie ou initiale) dessus.
struct ProfileLabel: View {
    var profil: Profil
    var size: CGFloat
    @Environment(\.palette) private var rm

    init(_ profil: Profil, size: CGFloat) {
        self.profil = profil
        self.size = size
    }

    var body: some View {
        let color = Color(hexString: profil.color) ?? rm.accent
        ZStack {
            LinearGradient(colors: [color, color.lerp(.black, 0.3)], startPoint: .topLeading, endPoint: .bottomTrailing)
            ProfileFace(profil, size: size)
        }
        .frame(width: size, height: size)
        .clipShape(.circle)
    }
}

/// Contenu d'un avatar posé sur la couleur du profil : photo, icône choisie ou initiale.
struct ProfileFace: View {
    var profil: Profil
    var size: CGFloat
    @Environment(\.palette) private var rm

    init(_ profil: Profil, size: CGFloat) {
        self.profil = profil
        self.size = size
    }

    var body: some View {
        let color = Color(hexString: profil.color) ?? rm.accent
        ProfileLook(profil: profil) { icon in
            Image(systemName: icon)
                .resizable()
                .scaledToFit()
                .foregroundStyle(color.faceInk)
                .frame(width: size * 0.42, height: size * 0.42)
        } initial: {
            Text(firstGrapheme(profil.name)?.uppercased() ?? "?")
                .font(.rm(.text, size: size * 0.46, weight: .extraBold))
                .tracking(-0.04 * size * 0.46)
                .foregroundStyle(color.faceInk)
        }
    }
}

/// Ce que montre un profil : sa photo servie par le serveur, l'icône choisie (`preset`), ou son
/// initiale ; `initial` sert aussi de repli si la photo ne charge pas.
private struct ProfileLook<Preset: View, Initial: View>: View {
    var profil: Profil?
    @ViewBuilder var preset: (String) -> Preset
    @ViewBuilder var initial: () -> Initial
    @Environment(SessionStore.self) private var store

    var body: some View {
        if let url = profilePhotoURL(profil, server: store.session.serverUrl) {
            RemoteImage(url: url) { initial() }
        } else if let icon = profileSymbol(profil) {
            preset(icon)
        } else {
            initial()
        }
    }
}

/// L'adresse de la photo d'un profil ; nil s'il n'en a pas. Le nom du fichier est dans l'adresse :
/// une nouvelle photo ne montre pas l'ancienne, gardée en cache.
nonisolated func profilePhotoURL(_ profil: Profil?, server: String?) -> URL? {
    guard let profil, let server, let photo = profil.photo else { return nil }
    return URL(string: "\(server)/api/account/profils/\(profil.id)/avatar")?.appending(queryItems: [URLQueryItem(name: "v", value: photo)])
}

/// Le symbole SF d'un profil : l'avatar du bureau s'il est une icône, sinon l'icône choisie.
nonisolated func profileSymbol(_ profil: Profil?) -> String? {
    profilePresetIcon(profil?.avatar) ?? profileIcons.first { $0.id == profil?.icon }?.symbol
}

/// Les icônes de profil de RustMusic Server, par leur nom chez lui.
nonisolated let profileIcons: [(id: String, symbol: String)] = [
    ("casque", "headphones"),
    ("vinyle", "opticaldisc.fill"),
    ("note", "music.note"),
    ("micro", "mic.fill"),
    ("piano", "pianokeys"),
    ("cassette", "recordingtape"),
    ("enceinte", "hifispeaker.fill"),
    ("onde", "waveform"),
    ("radio", "radio.fill"),
    ("etoile", "star.fill"),
    ("lune", "moon.fill"),
]

extension Color {
    /// L'icône ou l'initiale posée sur la couleur d'un profil : en blanc, ou en sombre sur une couleur
    /// libre trop claire (toutes celles de l'app portent du blanc).
    var faceInk: Color { luminance > 0.6 ? .nightInk : .white }
}

/// Longueur d'un nom de profil, celle que RustMusic Server accepte.
nonisolated let profileNameLength = 2...64

/// Avatars du bureau (`preset:<icône>`) : le symbole SF le plus
/// proche. nil pour une photo, aucun avatar ou une icône inconnue.
nonisolated func profilePresetIcon(_ avatar: String?) -> String? {
    guard let avatar, avatar.hasPrefix("preset:") else { return nil }
    var name = String(avatar.dropFirst("preset:".count))
    if let colon = name.firstIndex(of: ":") { name = String(name[name.index(after: colon)...]) }
    if name.hasSuffix("-duotone") { name = String(name.dropLast("-duotone".count)) }
    switch name {
    case "headphones": return "headphones"
    case "disc-3", "vinyl-record", "cassette-tape": return "opticaldisc.fill"
    case "music", "music-notes", "guitar": return "music.note"
    case "mic", "microphone-stage": return "mic.fill"
    case "piano", "piano-keys": return "pianokeys"
    case "speaker", "speaker-hifi": return "hifispeaker.fill"
    case "audio-waveform", "waveform", "equalizer": return "waveform"
    case "radio": return "radio.fill"
    case "star": return "star.fill"
    case "moon": return "moon.fill"
    case "metronome": return "metronome.fill"
    default: return nil
    }
}
