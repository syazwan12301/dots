import SwiftUI

/// Shown over the finished board: who won, both scores and what to do next.
struct ResultView: View {
    let model: GameModel
    let winner: Player
    let onRematch: () -> Void
    let onExit: () -> Void

    var body: some View {
        VStack(spacing: 16) {
            Text(title)
                .font(.system(.largeTitle, design: .rounded, weight: .black))
                .accessibilityAddTraits(.isHeader)

            HStack(spacing: 12) {
                score(for: .black)
                Text("–").font(.game(.title)).accessibilityHidden(true)
                score(for: .red)
            }

            Button(action: onRematch) {
                Label("Play Again", systemImage: "arrow.counterclockwise")
            }
            .buttonStyle(ChunkyButtonStyle(fill: Theme.highlighter))

            Button("Home", action: onExit)
                .font(.game(.headline))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .foregroundStyle(Theme.ink)
        .padding(20)
        .background(Theme.paper, in: .rect(cornerRadius: 28))
        .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(Theme.ink, lineWidth: 2.5) }
    }

    private var title: String {
        guard model.options.opponent == .computer else { return "\(model.name(of: winner)) wins!" }
        return winner == .black ? "You win!" : "Computer wins"
    }

    private func score(for player: Player) -> some View {
        VStack(spacing: 4) {
            PlayerDot(player: player, size: 22)
            Text("\(model.board.score(for: player))")
                .font(.system(size: 44, weight: .black, design: .rounded))
                .monospacedDigit()
            Text(model.name(of: player)).font(.game(.subheadline, weight: .semibold))
        }
        .foregroundStyle(Theme.color(for: player))
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// Dots falling once in the winner's colors.
struct Confetti: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now
    /// Where each dot falls (x) and how long it waits (y), from 0 to 1.
    @State private var pieces = (0..<60).map { _ in
        CGPoint(x: Double.random(in: 0...1), y: Double.random(in: 0...1))
    }

    var body: some View {
        if !reduceMotion {
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let time = timeline.date.timeIntervalSince(start)
                    for (i, piece) in pieces.enumerated() {
                        let (across, delay) = (piece.x, piece.y)
                        let fall = (time - delay) / 2.4
                        guard fall > 0, fall < 1 else { continue }
                        let radius = 5.0 + Double(i % 4) * 2
                        let x = across * size.width + sin(fall * 8 + Double(i)) * 14
                        let y = fall * (size.height + 40) - 20
                        let color = [Theme.highlighter, Theme.red, Theme.ink][i % 3]
                        context.fill(
                            Path(ellipseIn: CGRect(
                                x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)),
                            with: .color(color))
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
