import SwiftUI
import UIKit

// MARK: - Couleurs de base

extension Color {
    /// Vert RustMusic (celui de l'application de bureau 0.5).
    static let emerald = Color(hex: 0x22C55E)
    /// Or du Hi-Res sur fond sombre.
    static let gold = Color(hex: 0xE8C46A)
    /// Fond du thème sombre.
    static let nightInk = Color(hex: 0x0B0D0C)
    static let softWhite = Color(hex: 0xF2F5F3)

    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }

    /// « #RRGGBB » → couleur ; nil si le texte n'en est pas une.
    init?(hexString: String?) {
        guard var s = hexString?.trimmingCharacters(in: .whitespaces) else { return nil }
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(hex: v)
    }

    var rgba: (r: Double, g: Double, b: Double, a: Double) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Double(r), Double(g), Double(b), Double(a))
    }

    /// « #RRGGBB ».
    var hexString: String {
        // Une couleur hors du sRGB (nuancier d'iOS) dépasse 0…1 : ramenée dans les bornes
        func byte(_ v: Double) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
        let c = rgba
        return String(format: "#%02X%02X%02X", byte(c.r), byte(c.g), byte(c.b))
    }

    /// Mélange linéaire avec `other` (0 : cette couleur, 1 : l'autre).
    func lerp(_ other: Color, _ t: Double) -> Color {
        let a = rgba, b = other.rgba
        return Color(.sRGB, red: a.r + (b.r - a.r) * t, green: a.g + (b.g - a.g) * t, blue: a.b + (b.b - a.b) * t, opacity: a.a + (b.a - a.a) * t)
    }

    /// Luminance relative (WCAG).
    var luminance: Double {
        func lin(_ c: Double) -> Double { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        let c = rgba
        return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)
    }

    /// Le contraste avec une autre couleur, de 1 (les mêmes) à 21 (noir sur blanc).
    func contrast(with other: Color) -> Double {
        let a = luminance + 0.05, b = other.luminance + 0.05
        return max(a, b) / min(a, b)
    }

    /// Cette couleur, éclaircie (ou assombrie, sur un fond clair) juste assez pour se voir sur
    /// `background` : l'accent se choisit librement, jusqu'au noir. Celles qui se voient déjà ne
    /// changent pas.
    func legible(on background: Color, min: Double) -> Color {
        if contrast(with: background) >= min { return self }
        let toward: Color = background.luminance < 0.5 ? .white : .black
        return (1...20).lazy.map { lerp(toward, Double($0) / 20) }.first { $0.contrast(with: background) >= min } ?? toward
    }

    /// Un accent choisi, tel qu'il se montre sur les fonds sombres (thème sombre, logo, widget).
    var accentOnDark: Color { legible(on: .nightInk, min: 2.6) }
}

/// Les couleurs d'accent proposées : celles de RustMusic 0.5, et quelques-unes de plus.
let accentPresets: [(String, Color)] = [
    (String(localized: "Vert", comment: "Couleur d'accent : vert"), Color(hex: 0x22C55E)),
    (String(localized: "Sarcelle", comment: "Couleur d'accent : bleu-vert sarcelle"), Color(hex: 0x14B8A6)),
    (String(localized: "Cyan", comment: "Couleur d'accent : cyan"), Color(hex: 0x06B6D4)),
    (String(localized: "Bleu ciel", comment: "Couleur d'accent : bleu ciel"), Color(hex: 0x0EA5E9)),
    (String(localized: "Bleu", comment: "Couleur d'accent : bleu"), Color(hex: 0x3B82F6)),
    (String(localized: "Indigo", comment: "Couleur d'accent : indigo"), Color(hex: 0x6366F1)),
    (String(localized: "Violet", comment: "Couleur d'accent : violet"), Color(hex: 0xA855F7)),
    (String(localized: "Fuchsia", comment: "Couleur d'accent : fuchsia"), Color(hex: 0xD946EF)),
    (String(localized: "Rose", comment: "Couleur d'accent : rose (la couleur)"), Color(hex: 0xEC4899)),
    (String(localized: "Framboise", comment: "Couleur d'accent : rose framboise"), Color(hex: 0xF43F5E)),
    (String(localized: "Rouge", comment: "Couleur d'accent : rouge"), Color(hex: 0xEF4444)),
    (String(localized: "Orange", comment: "Couleur d'accent : orange (la couleur)"), Color(hex: 0xF97316)),
    (String(localized: "Ambre", comment: "Couleur d'accent : ambre (jaune orangé)"), Color(hex: 0xF59E0B)),
    (String(localized: "Jaune", comment: "Couleur d'accent : jaune"), Color(hex: 0xEAB308)),
    (String(localized: "Citron vert", comment: "Couleur d'accent : vert citron"), Color(hex: 0x84CC16)),
]

// MARK: - Palette

struct Palette: Equatable {
    /// Remplissage d'accent (boutons principaux).
    var accent: Color
    /// Texte et icônes d'accent.
    var accentText: Color
    /// Fond doux d'accent (puces actives, onglet actif).
    var accentSoft: Color
    var accentBorder: Color
    /// Texte posé sur `accent`.
    var onAccent: Color
    /// L'accent du logo, dont le fond est noir dans les deux thèmes.
    var brand: Color
    var background: Color
    /// Cartes, champs.
    var surface: Color
    /// Niveau 2 : contrôles segmentés, boutons ronds.
    var surfaceHigh: Color
    var label: Color
    /// Texte secondaire fort (puces, artistes).
    var soft: Color
    /// Méta-données (sous-titres, durées).
    var secondary: Color
    var tertiary: Color
    /// Titres de section en capitales.
    var heading: Color
    /// Traits fins entre les lignes.
    var separator: Color
    var border: Color
    var borderStrong: Color
    var bar: Color
    var gold: Color
    var goldBg: Color
    var goldBorder: Color
    var lossless: Color
    var losslessBg: Color
    var danger: Color
    var isDark: Bool

    private static func onAccent(for accent: Color) -> Color {
        accent.luminance > 0.33 ? Color(hex: 0x04140A) : .white
    }

    static func dark(accent chosen: Color) -> Palette {
        let bg = Color.nightInk
        let accent = chosen.accentOnDark
        return Palette(
            accent: accent,
            accentText: accent.lerp(.white, 0.3).legible(on: bg, min: 4.5),
            accentSoft: bg.lerp(accent, 0.18),
            accentBorder: bg.lerp(accent, 0.34),
            onAccent: onAccent(for: accent),
            brand: accent,
            background: bg,
            surface: Color(hex: 0x131715),
            surfaceHigh: Color(hex: 0x1B211E),
            label: .softWhite,
            soft: Color(hex: 0xCFD6D2),
            secondary: Color(hex: 0x8B948F),
            tertiary: Color(hex: 0x6B746F),
            heading: Color(hex: 0x9AA39E),
            separator: Color(hex: 0x1A1F1C),
            border: Color(hex: 0x1F2522),
            borderStrong: Color(hex: 0x2A312D),
            bar: bg,
            gold: .gold,
            goldBg: Color(hex: 0x231D0E),
            goldBorder: Color(hex: 0x4A3D1C),
            lossless: Color(hex: 0x6EE7A0),
            losslessBg: Color(hex: 0x0F2016),
            danger: Color(hex: 0xF87171),
            isDark: true
        )
    }

    static func light(accent base: Color) -> Palette {
        let bg = Color(hex: 0xF6F4EF)
        let accent = base.lerp(.black, 0.12).legible(on: bg, min: 1.5)
        return Palette(
            accent: accent,
            accentText: base.lerp(.black, 0.45).legible(on: bg, min: 4),
            accentSoft: Color.white.lerp(base, 0.14),
            accentBorder: Color.white.lerp(base, 0.32),
            onAccent: onAccent(for: accent),
            brand: base.accentOnDark,
            background: bg,
            surface: .white,
            surfaceHigh: Color(hex: 0xEFECE5),
            label: Color(hex: 0x1A1C1A),
            soft: Color(hex: 0x3D4440),
            secondary: Color(hex: 0x5F6762),
            tertiary: Color(hex: 0x8A918C),
            heading: Color(hex: 0x6B736E),
            separator: Color(hex: 0xE9E5DC),
            border: Color(hex: 0xE2DDD3),
            borderStrong: Color(hex: 0xD3CDC1),
            bar: bg,
            gold: Color(hex: 0x8A6412),
            goldBg: Color(hex: 0xF6ECD2),
            goldBorder: Color(hex: 0xE3CF9B),
            lossless: Color(hex: 0x166534),
            losslessBg: Color(hex: 0xDCFCE7),
            danger: Color(hex: 0xDC2626),
            isDark: false
        )
    }
}

extension Palette {
    @MainActor private static var cache: [PaletteKey: Palette] = [:]
    private struct PaletteKey: Hashable { var accent: Color; var dark: Bool }

    /// La palette d'un accent et d'un thème, calculée une fois : ses mélanges passent par
    /// `UIColor`, et la racine de l'app redessine à chaque changement de la session.
    @MainActor
    static func cached(accent: Color, dark: Bool) -> Palette {
        let key = PaletteKey(accent: accent, dark: dark)
        if let hit = cache[key] { return hit }
        let palette = dark ? Palette.dark(accent: accent) : Palette.light(accent: accent)
        // Un nuancier qu'on fait glisser essaie des centaines d'accents : on n'en garde que quelques-uns
        if cache.count >= 8 { cache.removeAll() }
        cache[key] = palette
        return palette
    }
}

extension EnvironmentValues {
    /// Les couleurs RustMusic du thème en cours (`@Environment(\.palette) var rm`).
    @Entry var palette: Palette = .dark(accent: .emerald)
}

/// Applique le thème choisi : palette, schéma de couleurs, teinte d'accent.
struct RustMusicTheme: ViewModifier {
    var accent: Color
    var mode: ThemeMode
    @Environment(\.colorScheme) private var system

    func body(content: Content) -> some View {
        let dark: Bool = switch mode {
        case .dark: true
        case .light: false
        case .system: system == .dark
        }
        let palette = Palette.cached(accent: accent, dark: dark)
        content
            .environment(\.palette, palette)
            .tint(palette.accent)
            .preferredColorScheme(mode == .system ? nil : (dark ? .dark : .light))
            .foregroundStyle(palette.label)
            .font(.rm(.bodyMedium))
    }
}

extension View {
    func rustMusicTheme(accent: Color, mode: ThemeMode) -> some View {
        modifier(RustMusicTheme(accent: accent, mode: mode))
    }
}

// MARK: - Polices

/// Les polices sont des fichiers variables : la graisse se règle par l'axe « wght ».
enum RMFamily: String {
    /// Police de l'interface (textes, titres, boutons) : Sora, comme sur Android.
    case text = "Sora-Regular"
    /// Le logotype « RustMusic » reste en Inter, comme dans la 0.5.
    case brand = "Inter-Regular"
    /// Infos techniques (formats, durées) : chasse fixe.
    case mono = "JetBrainsMono-Regular"

    /// La police utilisée. En russe, les textes passent en Inter : Sora n'a pas de cyrillique, et les
    /// mots mêleraient deux polices.
    var fontName: String { self == .text && appLanguage == "ru" ? RMFamily.brand.rawValue : rawValue }
}

enum RMWeight: CGFloat {
    case regular = 400, medium = 500, semibold = 600, bold = 700, extraBold = 800
}

/// Les styles de texte de l'app (mêmes rôles que la typographie Material de l'app Android).
enum RMTextStyle {
    case displaySmall, headlineMedium, headlineSmall, titleLarge, titleMedium, titleSmall
    case bodyLarge, bodyMedium, bodySmall, labelLarge, labelMedium, labelSmall, mono

    var spec: (family: RMFamily, size: CGFloat, weight: RMWeight, tracking: CGFloat, relative: Font.TextStyle) {
        switch self {
        case .displaySmall: (.text, 30, .bold, -0.02, .largeTitle)
        case .headlineMedium: (.text, 28, .bold, -0.02, .title)
        case .headlineSmall: (.text, 24, .bold, -0.01, .title2)
        case .titleLarge: (.text, 21, .bold, -0.01, .title3)
        case .titleMedium: (.text, 16, .semibold, 0, .headline)
        case .titleSmall: (.text, 15, .semibold, 0, .subheadline)
        case .bodyLarge: (.text, 15, .medium, 0, .body)
        case .bodyMedium: (.text, 14, .regular, 0, .callout)
        case .bodySmall: (.text, 12, .regular, 0, .footnote)
        case .labelLarge: (.text, 15, .extraBold, 0, .body)
        case .labelMedium: (.text, 13, .semibold, 0, .footnote)
        case .labelSmall: (.text, 11, .bold, 0.1, .caption)
        case .mono: (.mono, 12, .medium, 0, .caption)
        }
    }
}

/// Les polices déjà construites. Une police variable se règle par un descripteur, et chaque
/// `Text` de chaque ligne de liste en redemande une à chaque rendu : on ne la crée qu'une fois.
@MainActor
private enum FontCache {
    struct UIKey: Hashable { var family: RMFamily; var size: CGFloat; var weight: RMWeight }
    struct ScaledKey: Hashable { var font: UIKey; var style: Font.TextStyle; var category: UIContentSizeCategory }

    static var uiFonts: [UIKey: UIFont] = [:]
    /// Par taille de texte d'iOS aussi : la police mise à l'échelle en dépend.
    static var fonts: [ScaledKey: Font] = [:]
}

extension UIFont {
    /// Une police variable à la graisse voulue (l'axe « wght » réglé explicitement).
    static func rm(_ family: RMFamily, size: CGFloat, weight: RMWeight) -> UIFont {
        let key = FontCache.UIKey(family: family, size: size, weight: weight)
        if let cached = FontCache.uiFonts[key] { return cached }
        let wght: UInt32 = 0x7767_6874 // 'wght'
        let descriptor = UIFontDescriptor(fontAttributes: [
            .name: family.fontName,
            UIFontDescriptor.AttributeName(rawValue: kCTFontVariationAttribute as String): [wght: weight.rawValue],
        ])
        let font = UIFont(descriptor: descriptor, size: size)
        FontCache.uiFonts[key] = font
        return font
    }
}

/// Agrandissement des tailles de texte pour la télé : le code garde les tailles d'iOS (15 pt pour
/// le corps), affichées 1,9 fois plus grandes (29 pt, le corps de texte de tvOS), parce qu'une
/// télé se regarde à trois mètres sur un écran de 1920 points de large. Les autres mesures
/// (marges, cadres, icônes) sont données directement en points de télé.
let tvTextScale: CGFloat = 1.9

extension Font {
    /// Un style de texte de l'app, qui suit la taille de texte choisie dans iOS.
    static func rm(_ style: RMTextStyle) -> Font {
        let s = style.spec
        return rm(s.family, size: s.size, weight: s.weight, relativeTo: s.relative)
    }

    /// Une police de l'app à une taille donnée (suit aussi la taille de texte d'iOS).
    static func rm(_ family: RMFamily = .text, size: CGFloat, weight: RMWeight = .regular, relativeTo: Font.TextStyle = .body) -> Font {
        let size = size * tvTextScale
        // La taille de texte de l'app : la clé du cache et la mise à l'échelle lisent la même
        // (`UITraitCollection.current` n'est pas fiable pendant un calcul de vue SwiftUI)
        let category = UIApplication.shared.preferredContentSizeCategory
        let key = FontCache.ScaledKey(font: .init(family: family, size: size, weight: weight), style: relativeTo, category: category)
        if let cached = FontCache.fonts[key] { return cached }
        let base = UIFont.rm(family, size: size, weight: weight)
        let metrics = UIFontMetrics(forTextStyle: relativeTo.uiTextStyle)
        let traits = UITraitCollection(preferredContentSizeCategory: category)
        let font = Font(metrics.scaledFont(for: base, compatibleWith: traits))
        FontCache.fonts[key] = font
        return font
    }
}

extension Font.TextStyle {
    var uiTextStyle: UIFont.TextStyle {
        switch self {
        // tvOS n'a pas de `largeTitle` côté UIKit : le plus grand titre suit `title1`.
        case .largeTitle, .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .body: .body
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}

extension View {
    /// Police et interlettrage d'un style de l'app.
    func rmStyle(_ style: RMTextStyle) -> some View {
        let s = style.spec
        return font(.rm(style)).tracking(s.tracking * s.size * tvTextScale)
    }
}
