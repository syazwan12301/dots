import SwiftUI

/// The look of the game: ink and red pen on math paper.
enum Theme {
    static let paper = Color(red: 1, green: 0.988, blue: 0.96)
    static let ink = Color(red: 0.106, green: 0.106, blue: 0.122)
    static let red = Color(red: 0.929, green: 0.2, blue: 0.141)
    static let gridLine = Color(red: 0.835, green: 0.87, blue: 0.91)
    static let highlighter = Color(red: 1, green: 0.85, blue: 0.3)

    static func color(for player: Player) -> Color {
        player == .black ? ink : red
    }
}

extension Font {
    static func game(_ style: TextStyle, weight: Weight = .bold) -> Font {
        .system(style, design: .rounded, weight: weight)
    }
}

/// Math paper that fills whatever is behind it.
struct PaperBackground: View {
    var spacing: CGFloat = 44

    var body: some View {
        Canvas { context, size in
            var lines = Path()
            for x in stride(from: spacing / 2, to: size.width, by: spacing) {
                lines.move(to: CGPoint(x: x, y: 0))
                lines.addLine(to: CGPoint(x: x, y: size.height))
            }
            for y in stride(from: spacing / 2, to: size.height, by: spacing) {
                lines.move(to: CGPoint(x: 0, y: y))
                lines.addLine(to: CGPoint(x: size.width, y: y))
            }
            context.stroke(lines, with: .color(Theme.gridLine), lineWidth: 1.5)
        }
        .background(Theme.paper)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// A player's dot: solid for black, a ring for red, so color isn't the only cue.
struct PlayerDot: View {
    let player: Player
    var size: CGFloat = 20
    /// Replaces the player's color, for use on a colored background.
    var tint: Color?

    var body: some View {
        let color = tint ?? Theme.color(for: player)
        Circle()
            .strokeBorder(color, lineWidth: player == .black ? size / 2 : size * 0.25)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A chunky card with an ink outline that presses down onto its own edge.
struct ChunkyButtonStyle: ButtonStyle {
    var fill: Color = .white
    var foreground: Color = Theme.ink

    func makeBody(configuration: Configuration) -> some View {
        let depth: CGFloat = 5
        let shape = RoundedRectangle(cornerRadius: 18)
        configuration.label
            .font(.game(.headline))
            .foregroundStyle(foreground)
            .padding(.horizontal, 18)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(fill, in: shape)
            .overlay { shape.strokeBorder(Theme.ink, lineWidth: 2.5) }
            .offset(y: configuration.isPressed ? depth : 0)
            .background { shape.fill(Theme.ink).offset(y: depth) }
            .padding(.bottom, depth)
            .contentShape(shape)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
    }
}

/// A round icon button, 48 points across.
struct IconButton: View {
    let title: LocalizedStringKey
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(Theme.ink)
                .frame(width: 48, height: 48)
                .background(.white, in: .circle)
                .overlay { Circle().strokeBorder(Theme.ink, lineWidth: 2.5) }
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(title))
    }
}
