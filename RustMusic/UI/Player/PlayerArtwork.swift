import SwiftUI

// Le décor du lecteur plein écran : le fond aux couleurs de la pochette, et la pochette devant
// son vinyle qui tourne.

/// Fond : les couleurs de la pochette en dégradé, puis la pochette elle-même très floutée, sous un
/// voile qui s'assombrit vers le bas (là où sont la barre de progression et les commandes).
struct PlayerBackdrop: View {
    var track: Track
    var colors: CoverColors

    var body: some View {
        let page = Color.nightInk
        ZStack {
            LinearGradient(colors: [colors.top.lerp(.black, 0.35), colors.bottom.lerp(.black, 0.5), page], startPoint: .top, endPoint: .bottom)
            BlurredArtwork(track.thumbnailPath, seed: track.title, radius: 120)
                .scaleEffect(1.3)
                .opacity(0.85)
            LinearGradient(stops: [
                .init(color: .black.opacity(0.36), location: 0),
                .init(color: .black.opacity(0.42), location: 0.5),
                .init(color: page.opacity(0.82), location: 0.82),
                .init(color: page.opacity(0.94), location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// La part du disque qui dépasse de la pochette pendant la lecture.
private let vinylPeek: CGFloat = 0.22

/// La pochette, avec un vinyle qui sort de derrière pendant la lecture : la pochette en étiquette,
/// le disque tourne. En pause, le disque rentre et la pochette se rétracte un peu.
struct BigArtwork: View {
    var track: Track
    var colors: CoverColors
    @Environment(Player.self) private var player

    var body: some View {
        let playing = player.isPlaying
        GeometryReader { geo in
            // La pochette et le disque qui dépasse tiennent dans la largeur
            let side = max(0, min(geo.size.width / 1.24, geo.size.height))
            let peek = playing ? side * vinylPeek : 0
            let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
            ZStack {
                // Le disque, derrière la pochette
                PlayerVinyl(track: track, size: side * 0.94, playing: playing)
                    .shadow(color: colors.top.opacity(0.5), radius: 18)
                    .offset(x: peek)
                    .animation(.spring(response: 0.55, dampingFraction: 0.7), value: playing)
                ZStack {
                    Artwork(track.thumbnailPath, seed: track.album ?? track.title, shape: .rounded(28), full: true)
                        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.22), .clear, .white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2))
                        .id(track.thumbnailPath ?? track.id)
                        .transition(.opacity)
                }
                .frame(width: side, height: side)
                .animation(.easeInOut(duration: 0.35), value: track.id)
                .shadow(color: .black.opacity(0.5), radius: playing ? 30 : 14, y: playing ? 20 : 8)
                .shadow(color: colors.top.opacity(0.45), radius: playing ? 44 : 16)
            }
            .frame(width: side, height: side)
            .offset(x: -peek / 2)
            .scaleEffect(playing ? 1 : 0.92)
            .animation(.spring(response: 0.45, dampingFraction: 0.62), value: playing)
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .accessibilityElement()
        .accessibilityLabel(
            track.album.map { String(localized: "Pochette de \($0)", comment: "Suivi du nom de l'album") } ?? String(localized: "Pochette")
        )
    }
}

/// Le vinyle : la pochette en étiquette, un tour en 7 s pendant la lecture ; il garde son angle en pause.
private struct PlayerVinyl: View {
    var track: Track
    var size: CGFloat
    var playing: Bool

    var body: some View {
        SpinningDisc(spinning: playing, secondsPerTurn: 7) {
            VinylDisc(size: size, labelFraction: 0.34, hole: 12) {
                Artwork(track.thumbnailPath, seed: track.album ?? track.title, shape: .circle)
            }
            .overlay(Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.30), .white.opacity(0.04), .white.opacity(0.14)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 2))
        }
    }
}

/// Fait tourner `content` d'un tour toutes les `secondsPerTurn` secondes tant que `spinning` est
/// vrai ; à l'arrêt il garde son angle et repart de là.
struct SpinningDisc<Content: View>: View {
    var spinning: Bool
    var secondsPerTurn: Double
    @ViewBuilder var content: Content

    /// L'angle parcouru aux tours précédents (degrés), et le début du tour en cours. L'angle
    /// n'est pas ramené dans [0, 360[ : un saut de 360° serait animé à l'arrêt.
    @State private var turned: Double = 0
    @State private var since: Date?

    init(spinning: Bool, secondsPerTurn: Double, @ViewBuilder content: () -> Content) {
        self.spinning = spinning
        self.secondsPerTurn = secondsPerTurn
        self.content = content()
    }

    var body: some View {
        TimelineView(.animation(paused: !spinning)) { timeline in
            content.rotationEffect(.degrees(angle(at: timeline.date)))
        }
        .onChange(of: spinning, initial: true) { _, now in
            if now {
                since = .now
            } else if let since {
                turned += Date.now.timeIntervalSince(since) * degreesPerSecond
                self.since = nil
            }
        }
    }

    private var degreesPerSecond: Double { 360 / max(secondsPerTurn, 0.1) }

    private func angle(at date: Date) -> Double {
        turned + (since.map { max(0, date.timeIntervalSince($0)) * degreesPerSecond } ?? 0)
    }
}
