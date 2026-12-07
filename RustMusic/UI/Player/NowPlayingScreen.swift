import SwiftUI

/// Les panneaux du lecteur, ouverts à la place de la grande pochette.
enum PlayerPanel: Hashable {
    case lyrics, queue, info
}

/// Le lecteur plein écran, à la télécommande. Présenté par la coquille quand une écoute commence
/// (Menu le referme et rend la page d'où elle est partie), ou dans l'onglet « En lecture » de la
/// barre latérale (`embedded`).
///
/// En haut, la grande pochette devant son vinyle, le titre, l'artiste et l'album ; ou, panneau
/// ouvert, la pochette réduite et les paroles, la file d'attente ou la fiche du morceau. En bas,
/// la barre de progression (← → : 10 s), puis une rangée : les panneaux, les commandes de lecture
/// au centre, la sortie audio, la minuterie, « J'aime » et le menu du morceau.
struct NowPlayingScreen: View {
    var embedded = false
    @Environment(Player.self) private var player

    var body: some View {
        Group {
            if let track = player.current {
                NowPlayingContent(initial: track, embedded: embedded)
            } else {
                Color.nightInk.ignoresSafeArea()
            }
        }
        .environment(\.colorScheme, .dark)
        .foregroundStyle(onPlayer)
    }
}

private struct NowPlayingContent: View {
    var embedded: Bool
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav
    @State private var panel: PlayerPanel?
    @State private var sleepMenu = false
    @State private var outputMenu = false
    @State private var colors: CoverColors
    /// La lecture prend le focus à l'ouverture du lecteur (une fois).
    @FocusState private var playFocused: Bool
    @State private var focusPlaced = false

    init(initial: Track, embedded: Bool) {
        self.embedded = embedded
        _colors = State(initialValue: knownArtColors(initial.thumbnailPath, seed: initial.album ?? initial.title))
    }

    var body: some View {
        @Bindable var nav = nav
        if let track = player.current {
            VStack(spacing: 0) {
                ZStack {
                    if let panel {
                        withPanel(panel, track: track)
                            .transition(.opacity)
                    } else {
                        artworkLayout(track)
                            .transition(.opacity)
                    }
                }
                .frame(maxHeight: .infinity)
                .animation(.easeInOut(duration: 0.3), value: panel)
                .focusSection()

                bottomBand(track)
                    .padding(.top, 30)
                    .focusSection()
            }
            .padding(.horizontal, 30)
            .padding(.top, 10)
            .background { PlayerBackdrop(track: track, colors: colors) }
            .overlay(alignment: .bottom) {
                if !embedded { ToastHost(toast: $nav.toast) }
            }
            .artColors(track.thumbnailPath, seed: track.album ?? track.title, into: $colors)
            .sheet(isPresented: $sleepMenu) { SleepTimerSheet() }
            .sheet(isPresented: $outputMenu) { OutputSheet() }
            // Menu referme d'abord le panneau ouvert, puis le lecteur
            .onExitCommand(perform: panel == nil ? nil : { panel = nil })
            // Présenté en plein écran, le lecteur ne voit pas les touches que reçoit la coquille :
            // Lecture/pause de la télécommande est gérée ici aussi (dans l'onglet, par la coquille)
            .onPlayPauseCommand(perform: embedded ? nil : { player.togglePlay() })
            .task {
                guard !focusPlaced else { return }
                focusPlaced = true
                try? await Task.sleep(for: .milliseconds(80))
                playFocused = true
            }
        }
    }

    // MARK: Haut

    /// Sans panneau : la grande pochette et son vinyle, puis le titre, l'artiste et l'album.
    private func artworkLayout(_ track: Track) -> some View {
        HStack(spacing: 70) {
            BigArtwork(track: track, colors: colors)
                .frame(width: 780)
            PlayerHeading(track: track)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// Un panneau ouvert : la pochette réduite et le titre à gauche, le panneau à droite.
    private func withPanel(_ panel: PlayerPanel, track: Track) -> some View {
        HStack(alignment: .top, spacing: 80) {
            VStack(alignment: .leading, spacing: 30) {
                Artwork(track.thumbnailPath, seed: track.album ?? track.title, shape: .rounded(24), full: true)
                    .frame(width: 400, height: 400)
                    .shadow(color: .black.opacity(0.45), radius: 24, y: 14)
                    .shadow(color: colors.top.opacity(0.4), radius: 30)
                CompactHeading(track: track)
            }
            .frame(width: 400)
            .padding(.top, 20)
            Group {
                switch panel {
                case .lyrics: LyricsPanel(track: track)
                case .queue: QueuePanel()
                case .info: InfoPanel(track: track)
                }
            }
            .id(panel)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .focusSection()
        }
    }

    // MARK: Bas

    private func bottomBand(_ track: Track) -> some View {
        VStack(spacing: 20) {
            PlayerProgress()
            HStack(alignment: .top, spacing: 0) {
                HStack(spacing: 14) {
                    panelButton(.lyrics, icon: "quote.bubble", openIcon: "quote.bubble.fill", label: String(localized: "Paroles"))
                    panelButton(.queue, icon: "list.bullet", openIcon: "list.bullet", label: String(localized: "À suivre", comment: "Panneau du lecteur : la file d'attente"))
                    panelButton(.info, icon: "info.circle", openIcon: "info.circle.fill", label: String(localized: "Infos", comment: "Panneau du lecteur : la fiche du morceau"))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                PlayerControlsRow(playFocus: $playFocused)
                HStack(spacing: 14) {
                    let remote = player.output != nil
                    PlayerRoundButton(remote ? "hifispeaker.2.fill" : "hifispeaker", label: String(localized: "Écouter sur…"), size: 76, active: remote) {
                        outputMenu = true
                    }
                    SleepButton { sleepMenu = true }
                    LikeButton(track: track)
                    TrackMoreButton(track: track)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            // Sur un appareil du réseau, la télécommande de l'Apple TV n'y change rien : son volume ici
            if player.output != nil {
                RemoteVolume()
            }
        }
    }

    /// Ouvre le panneau `p` à la place de la pochette, ou revient à la pochette s'il l'est déjà.
    private func panelButton(_ p: PlayerPanel, icon: String, openIcon: String, label: String) -> some View {
        let open = panel == p
        return PlayerRoundButton(open ? openIcon : icon, label: label, size: 76, active: open) {
            panel = open ? nil : p
        }
    }
}

// MARK: - Titres

/// Sous la grande pochette : « Sur l'appareil » ou « En lecture », le titre en grand, puis
/// l'artiste et l'album (et l'année), qui mènent à leur page.
private struct PlayerHeading: View {
    var track: Track
    @Environment(Player.self) private var player
    @Environment(Navigator.self) private var nav
    @Environment(\.palette) private var rm

    var body: some View {
        let year = yearText(track.year)
        VStack(alignment: .leading, spacing: 14) {
            Overline(
                player.output.map { String(localized: "Sur \($0.name)", comment: "L'appareil du réseau qui joue la musique") }
                    ?? String(localized: "En lecture", comment: "Surtitre du lecteur plein écran"),
                color: rm.accentText, tracking: 0.18, size: 12
            )
            PlayerMarquee(text: track.title, font: .rm(.text, size: 36, weight: .extraBold), tracking: -1.4, color: onPlayer)
            if let artist = track.artist {
                PlayerLink { nav.openArtist(of: track) } label: {
                    Text(artist)
                        .font(.rm(.text, size: 21, weight: .semibold))
                        .foregroundStyle(onPlayer.opacity(0.8))
                        .lineLimit(1)
                }
                .disabled(track.artistId == nil)
            }
            if track.album != nil || year != nil {
                PlayerLink { nav.openAlbum(of: track) } label: {
                    Text(dotJoined(track.album, year) ?? "")
                        .font(.rm(.text, size: 16))
                        .foregroundStyle(onPlayer.opacity(0.58))
                        .lineLimit(1)
                }
                .disabled(track.albumId == nil)
            }
        }
        .focusSection()
    }
}

/// Sous la pochette réduite (panneau ouvert) : titre et artiste.
private struct CompactHeading: View {
    var track: Track

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PlayerMarquee(text: track.title, font: .rm(.text, size: 20, weight: .bold), tracking: -0.5, color: onPlayer)
            Text(dotJoined(track.artist, track.album) ?? "")
                .font(.rm(.text, size: 15))
                .foregroundStyle(onPlayer.opacity(0.62))
                .lineLimit(2)
        }
    }
}

// MARK: - Actions

/// « J'aime » : le cœur, en accent quand le morceau est aimé.
private struct LikeButton: View {
    var track: Track
    @Environment(Repository.self) private var repository
    @Environment(Navigator.self) private var nav

    var body: some View {
        let liked = repository.isLiked(track)
        PlayerRoundButton(
            liked ? Glyphs.liked : Glyphs.like,
            label: liked ? String(localized: "Retirer des favoris") : String(localized: "J'aime"),
            size: 76, active: liked
        ) {
            Task {
                do {
                    try await repository.setLiked(track, !liked)
                } catch {
                    if !error.isCancellation { nav.show(error.readable) }
                }
            }
        }
    }
}

/// La minuterie : une lune ; en accent quand elle tourne, avec le temps restant (ou la lune
/// pleine pour « Fin du morceau »).
private struct SleepButton: View {
    var action: () -> Void
    @Environment(Player.self) private var player

    var body: some View {
        PlayerRoundButton(label: label, size: 76, active: player.sleep != nil, action: action) {
            switch player.sleep {
            case nil:
                PlayerSymbol(name: "moon.zzz", size: 76)
            case .endOfTrack:
                PlayerSymbol(name: "moon.fill", size: 76)
            case .at(let endsAt, _):
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    Text(SleepTimes.short(max(0, endsAt.timeIntervalSince(context.date))))
                        .font(.rm(.mono, size: 11, weight: .semibold))
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                        .padding(.horizontal, 6)
                }
            }
        }
    }

    private var label: String {
        if case .endOfTrack = player.sleep { return String(localized: "Minuterie : fin du morceau") }
        return String(localized: "Minuterie")
    }
}

/// Le menu du morceau (lire ensuite, aimer, aller à l'album, à l'artiste), en menu de tvOS.
private struct TrackMoreButton: View {
    var track: Track

    var body: some View {
        Menu {
            TrackMenu(track: track)
        } label: {
            FocusAware { focused in
                VStack(spacing: 8) {
                    PlayerSymbol(name: Glyphs.more, size: 76)
                        .foregroundStyle(focused ? Color.nightInk : onPlayer.opacity(0.85))
                        .frame(width: 76, height: 76)
                        .background(focused ? Color.softWhite : .white.opacity(0.001), in: .circle)
                        .focusLift(focused, scale: 1.14)
                    Color.clear.frame(width: 8, height: 8)
                }
            }
        }
        .buttonStyle(PressStyle(scale: 0.9))
        .accessibilityLabel(String(localized: "Plus d'actions"))
    }
}

extension Navigator {
    /// La page de l'album du morceau (le lecteur se referme), s'il est connu.
    fileprivate func openAlbum(of track: Track) {
        guard let lib = track.libraryId, let album = track.albumId else { return }
        open(.album(library: lib, id: album))
    }

    /// La page de l'artiste du morceau (le lecteur se referme), s'il est connu.
    fileprivate func openArtist(of track: Track) {
        guard let lib = track.libraryId, let artist = track.artistId else { return }
        open(.artist(library: lib, id: artist))
    }
}
