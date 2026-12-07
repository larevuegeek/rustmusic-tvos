import SwiftUI

// Ce que partagent les écrans du lecteur plein écran : le texte clair, les boutons ronds de la
// télécommande, le fondu des panneaux.

/// Texte clair sur le fond sombre du lecteur.
let onPlayer = Color.softWhite

/// Bouton rond du lecteur (commandes, panneaux, minuterie) : un glyphe sans fond au repos ;
/// survolé, un disque blanc, glyphe sombre, qui se soulève. `active` : le mode ou le panneau est
/// allumé (glyphe d'accent et point dessous).
struct PlayerRoundButton<Glyph: View>: View {
    var label: String
    var size: CGFloat = 84
    var active = false
    var enabled = true
    var action: () -> Void
    @ViewBuilder var glyph: Glyph

    @Environment(\.palette) private var rm

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                VStack(spacing: 8) {
                    glyph
                        .foregroundStyle(focused ? Color.nightInk : active ? rm.accentText : onPlayer.opacity(enabled ? 0.85 : 0.3))
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: size, height: size)
                        .background(focused ? Color.softWhite : .white.opacity(0.001), in: .circle)
                        .focusLift(focused, scale: 1.14)
                    Circle().fill(active ? rm.accent : .clear).frame(width: 8, height: 8)
                }
            }
        }
        .buttonStyle(PressStyle(scale: 0.9))
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

extension PlayerRoundButton where Glyph == PlayerSymbol {
    init(_ symbol: String, label: String, size: CGFloat = 84, active: Bool = false, enabled: Bool = true, action: @escaping () -> Void) {
        self.init(label: label, size: size, active: active, enabled: enabled, action: action) {
            PlayerSymbol(name: symbol, size: size)
        }
    }
}

/// Le symbole d'un bouton rond, à 40 % de son diamètre.
struct PlayerSymbol: View {
    var name: String
    var size: CGFloat

    var body: some View {
        Image(systemName: name).font(.system(size: size * 0.4, weight: .semibold))
    }
}

extension View {
    /// Fondu progressif en haut et en bas : le texte s'efface au lieu d'être coupé net.
    func fadeEdges(top: CGFloat = 40, bottom: CGFloat = 80) -> some View {
        mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: top)
                Rectangle().fill(.black)
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: bottom)
            }
        }
    }
}

/// Un texte d'une ligne qui défile lentement quand il dépasse (titre, artiste du lecteur), après
/// une pause de 2,5 s à chaque tour ; tient en place sinon.
struct PlayerMarquee: View {
    var text: String
    var font: Font
    var tracking: CGFloat = 0
    var color: Color

    @State private var textWidth: CGFloat = 0
    @State private var boxWidth: CGFloat = 0
    @State private var start = Date.now

    private let gap: CGFloat = 90
    /// Vitesse du défilement (pt/s) et pause avant chaque tour (s).
    private let speed: CGFloat = 55
    private let pause: Double = 2.5

    var body: some View {
        let overflow = textWidth > boxWidth + 1 && boxWidth > 0
        Text(text)
            .font(font)
            .tracking(tracking)
            .foregroundStyle(color)
            .lineLimit(1)
            .hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { boxWidth = $0 }
            .overlay(alignment: .leading) {
                TimelineView(.animation(minimumInterval: 1 / 60, paused: !overflow)) { timeline in
                    let loop = Double((textWidth + gap) / speed)
                    let t = timeline.date.timeIntervalSince(start).truncatingRemainder(dividingBy: loop + pause)
                    let x = overflow ? -CGFloat(max(0, t - pause)) * speed : 0
                    HStack(spacing: gap) {
                        line
                        if overflow { line }
                    }
                    .offset(x: x)
                }
                .frame(width: boxWidth, alignment: .leading)
                .clipped()
                .mask {
                    HStack(spacing: 0) {
                        LinearGradient(colors: [overflow ? .clear : .black, .black], startPoint: .leading, endPoint: .trailing).frame(width: 16)
                        Rectangle()
                        LinearGradient(colors: [.black, overflow ? .clear : .black], startPoint: .leading, endPoint: .trailing).frame(width: 24)
                    }
                }
            }
            .onChange(of: text) { start = .now }
            .accessibilityElement()
            .accessibilityLabel(text)
    }

    private var line: some View {
        Text(text)
            .font(font)
            .tracking(tracking)
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { textWidth = $0 }
    }
}

/// Panneau vide : une icône, un titre et une phrase.
struct PlayerEmptyPanel: View {
    var icon: String
    var title: String
    var text: String

    var body: some View {
        VStack(spacing: 0) {
            Image(systemName: icon)
                .font(.system(size: 80, weight: .regular))
                .foregroundStyle(onPlayer.opacity(0.5))
            Text(title)
                .font(.rm(.text, size: 18, weight: .bold))
                .foregroundStyle(onPlayer)
                .padding(.top, 24)
            Text(text)
                .font(.rm(.text, size: 14))
                .foregroundStyle(onPlayer.opacity(0.55))
                .multilineTextAlignment(.center)
                .padding(.top, 8)
        }
        .frame(maxWidth: 800)
        .padding(.horizontal, 40)
    }
}

/// Un lien du lecteur (artiste, album) : le texte seul au repos ; survolé, une pilule claire.
struct PlayerLink<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: Label

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                label
                    .padding(.horizontal, 20)
                    .padding(.vertical, 6)
                    .background(.white.opacity(focused ? 0.16 : 0), in: Capsule())
                    .focusLift(focused, scale: 1.04)
            }
        }
        .buttonStyle(PressStyle())
        .padding(.horizontal, -20)
    }
}
