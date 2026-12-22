import SwiftUI

/// A small still picture of a board, for the home screen and the rules.
struct MiniBoard: View {
    let board: Board
    let columns: Int
    let rows: Int
    var showsGrid = true

    var body: some View {
        Canvas { context, size in
            let step = min(size.width / CGFloat(columns), size.height / CGFloat(rows))
            let origin = CGPoint(
                x: (size.width - step * CGFloat(columns - 1)) / 2,
                y: (size.height - step * CGFloat(rows - 1)) / 2
            )
            func position(_ point: Point) -> CGPoint {
                CGPoint(
                    x: origin.x + CGFloat(point.column) * step,
                    y: origin.y + CGFloat(point.row) * step
                )
            }

            if showsGrid {
                var grid = Path()
                for column in 0..<columns {
                    let x = position(Point(column: column, row: 0)).x
                    grid.move(to: CGPoint(x: x, y: origin.y - step / 2))
                    grid.addLine(to: CGPoint(x: x, y: size.height - origin.y + step / 2))
                }
                for row in 0..<rows {
                    let y = position(Point(column: 0, row: row)).y
                    grid.move(to: CGPoint(x: origin.x - step / 2, y: y))
                    grid.addLine(to: CGPoint(x: size.width - origin.x + step / 2, y: y))
                }
                context.stroke(grid, with: .color(Theme.gridLine), lineWidth: 1.5)
            }

            for capture in board.captures {
                let outline = CaptureOutline(capture)
                let color = Theme.color(for: capture.player)
                var fill = Path()
                for piece in outline.pieces {
                    fill.addLines(piece.map { position($0) })
                    fill.closeSubpath()
                }
                context.fill(fill, with: .color(color.opacity(0.14)))
                var loop = Path()
                for line in outline.lines {
                    loop.move(to: position(line.start))
                    loop.addLine(to: position(line.end))
                }
                context.stroke(
                    loop, with: .color(color),
                    style: StrokeStyle(lineWidth: step * 0.12, lineCap: .round))
            }

            for (point, player) in board.dots {
                let color = Theme.color(for: player)
                let radius = step * 0.23
                let center = position(point)
                let circle = Path(ellipseIn: CGRect(
                    x: center.x - radius, y: center.y - radius,
                    width: radius * 2, height: radius * 2))
                var layer = context
                layer.opacity = board.isCaptured(point) ? 0.45 : 1
                // Fade the finished dot, not its fill and outline separately.
                layer.drawLayer { dot in
                    dot.fill(circle, with: .color(player == .black ? color : .white))
                    dot.stroke(circle, with: .color(color), lineWidth: step * 0.1)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

extension Board {
    /// Builds a still position from dots placed in order.
    init(black: [(Int, Int)], red: [(Int, Int)]) {
        self.init(target: 100)
        for (column, row) in red { place(at: Point(column: column, row: row), by: .red) }
        for (column, row) in black { place(at: Point(column: column, row: row), by: .black) }
    }
}
