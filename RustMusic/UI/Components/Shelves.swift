import SwiftUI

// Les pièces des écrans de la télé : rangées de pochettes qui défilent avec le focus, grilles,
// cartes d'album, d'artiste, de playlist, de genre et de mix.
//
// Les cartes sont des boutons « sans bordure » : tvOS soulève la pochette survolée, avec le reflet
// et l'inclinaison qui suivent le doigt sur la télécommande (`hoverEffect(.highlight)`), comme
// dans les apps d'Apple. Le texte reste dessous, et s'éclaire.

// MARK: - Titres et rangées

/// Titre d'une rangée ou d'une section (« Ajouts récents ») ; `detail` : une précision grisée à côté.
struct ShelfHeader: View {
    var title: String
    var detail: String?

    @Environment(\.palette) private var rm

    init(_ title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 18) {
            Text(title)
                .font(.rm(.text, size: 20, weight: .extraBold, relativeTo: .title3))
                .tracking(-0.03 * 20 * tvTextScale)
                .foregroundStyle(rm.label)
            if let detail {
                Text(detail).rmStyle(.bodyMedium).foregroundStyle(rm.tertiary)
            }
        }
        .accessibilityAddTraits(.isHeader)
    }
}

/// Une rangée : son titre, puis des cartes qui défilent de gauche à droite en suivant le focus.
/// La rangée est une section de focus : ↓ depuis la rangée du dessus y entre toujours, même
/// quand rien ne se trouve juste en dessous.
struct Shelf<Items: RandomAccessCollection, Cell: View>: View where Items.Element: Identifiable {
    var title: String
    var detail: String?
    var items: Items
    var spacing: CGFloat
    @ViewBuilder var cell: (Items.Element) -> Cell

    init(_ title: String, detail: String? = nil, items: Items, spacing: CGFloat = 44, @ViewBuilder cell: @escaping (Items.Element) -> Cell) {
        self.title = title
        self.detail = detail
        self.items = items
        self.spacing = spacing
        self.cell = cell
    }

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ShelfHeader(title, detail: detail)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: spacing) {
                        ForEach(items) { cell($0) }
                    }
                    // De l'air pour la carte soulevée (elle grossit et projette son ombre)
                    .padding(.vertical, 34)
                }
                .scrollClipDisabled()
            }
            .focusSection()
        }
    }
}

/// Une grille de cartes à colonnes fixes (bibliothèque, genres) : `columns` colonnes de `width`.
struct CardGrid<Items: RandomAccessCollection, Cell: View>: View where Items.Element: Identifiable {
    var items: Items
    var columns: Int
    var spacing: CGFloat = 48
    @ViewBuilder var cell: (Items.Element) -> Cell

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing, alignment: .top), count: columns), spacing: 56) {
            ForEach(items) { cell($0) }
        }
    }
}

// MARK: - Carte générique

/// Une carte : une image carrée (ou ronde) de `width` de côté, un titre et un sous-titre dessous.
/// Survolée, l'image se soulève (effet du système) et le titre s'éclaire.
struct PosterCard<Art: View>: View {
    var title: String
    var subtitle: String?
    /// Une troisième ligne, plus discrète (« 12 titres · 48 min » sous les artistes d'un mix).
    var detail: String? = nil
    var width: CGFloat
    var round: Bool = false
    var badge: Quality? = nil
    @ViewBuilder var art: Art
    var action: () -> Void

    @Environment(\.palette) private var rm

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                VStack(alignment: round ? .center : .leading, spacing: 0) {
                    art
                        .frame(width: width, height: width)
                        .clipShape(round ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 14, style: .continuous)))
                        .contentShape(.hoverEffect, round ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 14, style: .continuous)))
                        .hoverEffect(.highlight)
                    Spacer().frame(height: focused ? 30 : 18)
                    Text(title)
                        .font(.rm(.text, size: 13.5, weight: .semibold, relativeTo: .subheadline))
                        .foregroundStyle(focused ? rm.label : rm.soft)
                        .lineLimit(1)
                    HStack(spacing: 10) {
                        if let subtitle {
                            Text(subtitle).lineLimit(1)
                        }
                        if badge?.hiRes == true { QualityTag(badge).fixedSize() }
                    }
                    .rmStyle(.bodySmall)
                    .foregroundStyle(rm.secondary)
                    .padding(.top, 4)
                    if let detail {
                        Text(detail)
                            .rmStyle(.bodySmall)
                            .foregroundStyle(rm.tertiary)
                            .lineLimit(1)
                            .padding(.top, 2)
                    }
                }
                .frame(width: width, alignment: round ? .center : .leading)
                .multilineTextAlignment(round ? .center : .leading)
                .animation(.easeOut(duration: 0.2), value: focused)
            }
        }
        .buttonStyle(.borderless)
    }
}

// MARK: - Cartes de la bibliothèque

/// Un album : pochette, titre, « artiste · année » et étiquette Hi-Res.
struct AlbumCard: View {
    var album: Album
    var width: CGFloat = 260
    var showArtist = true

    @Environment(Navigator.self) private var nav

    var body: some View {
        let a = album
        let subtitle = dotJoined(showArtist && !a.artist.isEmpty ? a.artist : nil, a.year.map(String.init))
        PosterCard(title: a.title, subtitle: subtitle, width: width, badge: a.quality) {
            Artwork(a.cover, seed: a.title, shape: .square)
        } action: {
            nav.open(.album(library: a.libraryId, id: a.id))
        }
    }
}

/// Un artiste : portrait rond, nom et nombre d'albums centrés.
struct ArtistCard: View {
    var artist: Artist
    var library: Int64
    var width: CGFloat = 240

    @Environment(Navigator.self) private var nav

    var body: some View {
        let subtitle = artist.totalAlbums > 0
            ? String(localized: "\(artist.totalAlbums) albums", comment: "Carte d'artiste : son nombre d'albums")
            : String(localized: "\(artist.totalTracks) titres")
        PosterCard(title: artist.name, subtitle: subtitle, width: width, round: true) {
            ArtistPortrait(artist.thumbnailPath, name: artist.name)
        } action: {
            nav.open(.artist(library: library, id: artist.id))
        }
    }
}

/// Une playlist : la mosaïque de ses pochettes (ou sa couleur), son nom et son nombre de titres.
struct PlaylistCard: View {
    var playlist: Playlist
    var covers: [String]
    var width: CGFloat = 260

    @Environment(Navigator.self) private var nav

    var body: some View {
        let p = playlist
        PosterCard(title: p.name, subtitle: String(localized: "\(p.trackCount) titres"), width: width) {
            if covers.isEmpty {
                ColorTile(color: Color(hexString: p.color) ?? .emerald, symbol: "music.note.list")
            } else {
                Mosaic(covers, seed: p.name, shape: .square)
            }
        } action: {
            nav.open(.playlist(id: p.id))
        }
    }
}

/// Les titres aimés, en carte : cœur sur un dégradé d'accent.
struct LikedCard: View {
    var count: Int?
    var width: CGFloat = 260

    @Environment(Navigator.self) private var nav
    @Environment(\.palette) private var rm

    var body: some View {
        PosterCard(
            title: String(localized: "Titres aimés"),
            subtitle: count.map { String(localized: "\($0) titres") } ?? String(localized: "Vos favoris"),
            width: width
        ) {
            ColorTile(color: rm.accent, symbol: "heart.fill")
        } action: {
            nav.open(.liked)
        }
    }
}

/// Un genre : trois pochettes du genre en mosaïque teintée, son nom et son nombre de titres.
struct GenreCard: View {
    var name: String
    var covers: [String]
    var tracks: Int64?
    var width: CGFloat = 260

    @Environment(Navigator.self) private var nav

    var body: some View {
        PosterCard(title: name, subtitle: tracks.map { String(localized: "\($0) titres") }, width: width) {
            ZStack {
                if covers.isEmpty {
                    ColorTile(color: Color.hsv(hueOf(name), 0.55, 0.55), symbol: genreIconName(name))
                } else {
                    Mosaic(covers, seed: name, shape: .square)
                    LinearGradient(colors: [.clear, Color.hsv(hueOf(name), 0.6, 0.3).opacity(0.85)], startPoint: .top, endPoint: .bottom)
                    Image(systemName: genreIconName(name))
                        .font(.system(size: width * 0.16, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                        .padding(22)
                }
            }
        } action: {
            nav.open(.genre(name: name))
        }
    }
}

/// Un mix : ses pochettes sous un voile de sa teinte, son nom en grand dessus.
///
/// `showsDraw` (onglet Mix) : la carte montre le tirage du jour, `draw` : ses pochettes, ses
/// artistes principaux, puis le compte et la durée ; « Tirage en cours… » tant qu'il n'est pas
/// arrivé.
struct MixCard: View {
    var mix: Mix
    var width: CGFloat = 300
    var showsDraw = false
    var draw: MixDraw?

    @Environment(Navigator.self) private var nav

    var body: some View {
        let tint = Color.hsv(mix.hue, 0.6, 0.45)
        let (covers, subtitle, detail): ([String], String, String?) =
            if !showsDraw {
                (mix.covers, mix.subtitle, nil)
            } else if let draw {
                draw.preview.map { ($0.covers.isEmpty ? mix.covers : $0.covers, $0.artists, $0.meta) }
                    ?? (mix.covers, String(localized: "Pas assez de titres"), nil)
            } else {
                (mix.covers, String(localized: "Tirage en cours…"), nil)
            }
        PosterCard(title: mix.title, subtitle: subtitle, detail: detail, width: width) {
            ZStack(alignment: .bottomLeading) {
                if covers.isEmpty {
                    LinearGradient(colors: [Color.hsv(mix.hue, 0.55, 0.6), Color.hsv(mix.hue + 30, 0.6, 0.25)], startPoint: .topLeading, endPoint: .bottomTrailing)
                } else {
                    Mosaic(covers, seed: mix.title, shape: .square)
                    LinearGradient(colors: [tint.opacity(0.25), tint.opacity(0.92)], startPoint: .top, endPoint: .bottom)
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(mix.tag.uppercased())
                        .font(.rm(.text, size: 9, weight: .bold, relativeTo: .caption2))
                        .tracking(0.14 * 9 * tvTextScale)
                        .foregroundStyle(.white.opacity(0.8))
                    Text(mix.title)
                        .font(.rm(.text, size: 17, weight: .extraBold, relativeTo: .title3))
                        .tracking(-0.03 * 17 * tvTextScale)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                }
                .padding(24)
            }
        } action: {
            nav.open(.mix(mix.route))
        }
    }
}

/// Une tuile unie à sa couleur, un symbole au centre (playlist sans pochette, titres aimés).
struct ColorTile: View {
    var color: Color
    var symbol: String

    var body: some View {
        ZStack {
            LinearGradient(colors: [color, color.lerp(.black, 0.45)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: symbol)
                .font(.system(size: 70, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
        }
    }
}
