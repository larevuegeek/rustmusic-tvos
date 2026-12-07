import SwiftUI

/// Ce qu'une ligne de morceau montre à gauche : son numéro (album), sa pochette (listes mêlées).
enum TrackLeading {
    case number(Int?)
    case cover
}

/// Une ligne de morceau, à la télécommande : numéro ou pochette, titre, artiste (et album),
/// étiquette Hi-Res, durée. Survolée, elle devient une plaque blanche au texte sombre, comme les
/// listes de tvOS ; le morceau en cours a son titre en accent et une petite onde à gauche.
///
/// Un appui long sur le bouton central ouvre le menu du morceau : lire ensuite, ajouter à la file,
/// aimer, aller à l'album ou à l'artiste.
struct TrackRow: View {
    var track: Track
    var leading: TrackLeading = .cover
    var showAlbum = false
    /// Remplace la ligne « artiste · album » (la page d'un artiste : « album · année »).
    var subtitle: String? = nil
    var action: () -> Void

    @Environment(Player.self) private var player
    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav
    @Environment(\.palette) private var rm

    var body: some View {
        let t = track
        let current = player.currentPath == t.path
        Button(action: action) {
            FocusAware { focused in
                let label: Color = focused ? .nightInk : (current ? rm.accentText : rm.label)
                let secondary: Color = focused ? .nightInk.opacity(0.62) : rm.secondary
                HStack(spacing: 26) {
                    leadingView(current: current, focused: focused)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(t.title)
                            .font(.rm(.text, size: 14.5, weight: .semibold, relativeTo: .body))
                            .foregroundStyle(label)
                            .lineLimit(1)
                        if let subtitle = subtitle ?? dotJoined(t.artist, showAlbum ? t.album : nil) {
                            Text(subtitle).rmStyle(.bodySmall).foregroundStyle(secondary).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if repository.isLiked(t) {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(focused ? Color.nightInk.opacity(0.7) : rm.accentText)
                    }
                    if t.quality?.hiRes == true {
                        QualityTag(t.quality).fixedSize()
                    }
                    Text(formatTime(t.duration))
                        .font(.rm(.mono, size: 12, weight: .medium, relativeTo: .caption))
                        .foregroundStyle(secondary)
                        .frame(minWidth: 90, alignment: .trailing)
                }
                .padding(.horizontal, 26)
                .frame(height: 100)
                .background(focused ? Color.softWhite : .clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .scaleEffect(focused ? 1.02 : 1)
                .shadow(color: .black.opacity(focused ? 0.4 : 0), radius: 20, y: 10)
                .opacity(t.isAvailable ? 1 : 0.4)
                .animation(.easeOut(duration: 0.18), value: focused)
            }
        }
        .buttonStyle(PressStyle(scale: 0.99))
        .contextMenu { TrackMenu(track: t) }
    }

    @ViewBuilder
    private func leadingView(current: Bool, focused: Bool) -> some View {
        switch leading {
        case .number(let n):
            ZStack {
                if current {
                    Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(focused ? Color.nightInk : rm.accentText)
                        .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                } else {
                    Text(n.map(String.init) ?? "–")
                        .font(.rm(.mono, size: 13, weight: .medium, relativeTo: .body))
                        .foregroundStyle(focused ? Color.nightInk.opacity(0.6) : rm.tertiary)
                }
            }
            .frame(width: 56)
        case .cover:
            ZStack {
                Artwork(track.thumbnailPath, seed: track.album ?? track.title, shape: .rounded(10))
                if current {
                    Color.black.opacity(0.45).clipShape(RoundedRectangle(cornerRadius: 10))
                    Image(systemName: player.isPlaying ? "waveform" : "pause.fill")
                        .font(.system(size: 26, weight: .semibold))
                        .foregroundStyle(.white)
                        .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                }
            }
            .frame(width: 72, height: 72)
        }
    }
}

/// Le menu d'un morceau (appui long) : les actions de la feuille d'iOS, en menu de tvOS.
struct TrackMenu: View {
    var track: Track

    @Environment(Player.self) private var player
    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav

    var body: some View {
        let t = track
        let liked = repository.isLiked(t)
        Button(String(localized: "Lire ensuite"), systemImage: "text.line.first.and.arrowtriangle.forward") {
            player.playNext([t])
            nav.show(String(localized: "Lu juste après le titre en cours"))
        }
        Button(String(localized: "Ajouter à la file d'attente"), systemImage: "text.append") {
            player.addToQueue([t])
            nav.show(String(localized: "Ajouté à la file d'attente"))
        }
        Button(liked ? String(localized: "Retirer des titres aimés") : String(localized: "Aimer"), systemImage: liked ? "heart.slash" : "heart") {
            Task {
                do {
                    try await repository.setLiked(t, !liked)
                } catch {
                    if !error.isCancellation { nav.show(error.readable) }
                }
            }
        }
        if let library = t.libraryId {
            if let album = t.albumId {
                Button(String(localized: "Aller à l'album"), systemImage: "square.stack") {
                    nav.open(.album(library: library, id: album))
                }
            }
            if let artist = t.artistId {
                Button(String(localized: "Aller à l'artiste"), systemImage: "music.microphone") {
                    nav.open(.artist(library: library, id: artist))
                }
            }
        }
    }
}
