import SwiftUI

/// Le choix d'une couleur (accent, profil) : les couleurs de l'app sur deux rangées, et en dernier la
/// couleur libre. `selected` et la couleur rendue par `onPick` sont des codes « #RRGGBB ».
///
/// tvOS n'a pas de nuancier, et un curseur se règle mal à la télécommande : la couleur libre se
/// choisit dans une planche de nuances (`ColorChart`).
struct ColorSwatches: View {
    var selected: String
    var onPick: (String) -> Void
    @State private var chart = false

    init(selected: String, onPick: @escaping (String) -> Void) {
        self.selected = selected
        self.onPick = onPick
    }

    var body: some View {
        let custom = !accentPresets.contains { $0.1.hexString == selected }
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(70), spacing: 30), count: (accentPresets.count + 1) / 2), alignment: .leading, spacing: 30) {
            ForEach(accentPresets, id: \.0) { name, color in
                ColorSwatch(name: name, color: color, selected: color.hexString == selected) { onPick(color.hexString) }
            }
            ColorSwatch(
                name: String(localized: "Couleur libre"), color: custom ? Color(hexString: selected) : nil,
                selected: custom, id: "couleur-libre"
            ) { chart = true }
        }
        .sheet(isPresented: $chart) { ColorChart(selected: selected, onPick: onPick) }
    }
}

/// Une pastille ; la choisie cerclée de blanc. `color` nul : l'arc-en-ciel de la couleur libre.
private struct ColorSwatch: View {
    var name: String
    var color: Color?
    var selected: Bool
    var size: CGFloat = 70
    var id = ""
    var action: () -> Void

    private static let rainbow = AngularGradient(colors: (0...6).map { Color(hue: Double($0 % 6) / 6, saturation: 1, brightness: 1) }, center: .center)

    var body: some View {
        Button(action: action) {
            FocusAware { focused in
                Circle()
                    .fill(color.map { AnyShapeStyle($0) } ?? AnyShapeStyle(Self.rainbow))
                    .overlay {
                        if color == nil { Image(systemName: "plus").font(.system(size: 30, weight: .bold)).foregroundStyle(.white) }
                    }
                    .padding(selected ? 9 : 0)
                    .overlay { Circle().strokeBorder(selected ? .white : .clear, lineWidth: 4) }
                    .frame(width: size, height: size)
                    .focusLift(focused, scale: 1.25, shadow: color ?? .white)
            }
        }
        .buttonStyle(PressStyle(scale: 0.9))
        .accessibilityLabel(name)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }
}

/// La planche des nuances : douze teintes, de la plus claire à la plus sombre, et les gris.
private struct ColorChart: View {
    var selected: String
    var onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    static let rows: [[Color]] = {
        let shades: [(saturation: Double, brightness: Double)] = [(0.35, 1), (0.6, 1), (0.85, 0.95), (0.9, 0.7), (0.9, 0.45)]
        return shades.map { s in (0..<12).map { Color(hue: Double($0) / 12, saturation: s.saturation, brightness: s.brightness) } }
            + [(0..<12).map { Color(white: 1 - Double($0) / 11) }]
    }()

    var body: some View {
        PlayerSheet(icon: "paintpalette.fill", title: String(localized: "Couleur libre")) {
            VStack(spacing: 24) {
                ForEach(Self.rows.indices, id: \.self) { r in
                    HStack(spacing: 24) {
                        ForEach(Self.rows[r].indices, id: \.self) { i in
                            let hex = Self.rows[r][i].hexString
                            ColorSwatch(name: hex, color: Self.rows[r][i], selected: hex == selected, size: 62) {
                                onPick(hex)
                                dismiss()
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
        }
    }
}
