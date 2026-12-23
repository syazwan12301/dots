import SwiftUI

/// A small still picture of a board, seen from straight above, for the rules.
struct MiniBoard: View {
    let board: Board
    let columns: Int
    let rows: Int
    /// An empty crossing to point out.
    var mark: Point?
    /// A closed loop that hasn't captured anything, in order.
    var emptyLoop: [Point] = []

    var body: some View {
        ZStack {
            // The floor, lit in the middle.
            EllipticalGradient(
                stops: [
                    .init(color: Theme.slate.opacity(0.9), location: 0),
                    .init(color: Theme.basalt.opacity(0.7), location: 0.55),
                    .init(color: Theme.basalt.opacity(0), location: 1)
                ])
                .padding(.vertical, -20)
            MiniGrid(columns: columns, rows: rows)
                .stroke(Theme.bronze.opacity(0.6), lineWidth: 1)
                .mask { fade(from: .leading, to: .trailing) }
                .mask { fade(from: .top, to: .bottom) }
            Canvas { context, size in
                draw(in: &context, step: size.width / CGFloat(columns))
            }
        }
        .aspectRatio(CGFloat(columns) / CGFloat(rows), contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private func fade(from start: UnitPoint, to end: UnitPoint) -> some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.18),
                .init(color: .black, location: 0.82),
                .init(color: .clear, location: 1)
            ],
            startPoint: start, endPoint: end)
    }

    private func draw(in context: inout GraphicsContext, step: CGFloat) {
        func position(_ point: Point) -> CGPoint {
            CGPoint(x: (CGFloat(point.column) + 0.5) * step, y: (CGFloat(point.row) + 0.5) * step)
        }

        for capture in board.captures {
            let outline = CaptureOutline(capture)
            var ground = Path()
            for piece in outline.pieces {
                ground.addLines(piece.map { position($0) })
                ground.closeSubpath()
            }
            var border = Path()
            for line in outline.lines {
                border.move(to: position(line.start))
                border.addLine(to: position(line.end))
            }
            let centers = capture.region.map { position($0) }
            if capture.player == .black {
                drawWater(ground, centers: centers, border: border, in: context, step: step)
            } else {
                drawCracks(ground, centers: centers, border: border, in: context, step: step)
            }
        }

        if !emptyLoop.isEmpty {
            var loop = Path()
            loop.addLines(emptyLoop.map { position($0) })
            loop.closeSubpath()
            context.stroke(
                loop, with: .color(Theme.corona.opacity(0.8)),
                style: StrokeStyle(lineWidth: 1.3, dash: [4, 5]))
        }

        if let mark {
            let center = position(mark)
            context.stroke(circle(at: center, radius: step * 0.3), with: .color(Theme.bone), lineWidth: 1.5)
            context.stroke(
                circle(at: center, radius: step * 0.48), with: .color(Theme.bone.opacity(0.35)), lineWidth: 1)
        }

        for (point, player) in board.dots {
            let center = position(point)
            let isCaptured = board.isCaptured(point)
            if player == .black {
                drawOnyx(at: center, radius: step * 0.3, isCaptured: isCaptured, in: context)
            } else {
                drawEmber(at: center, radius: step * 0.3, isCaptured: isCaptured, in: context)
            }
        }
    }

    /// Onyx sinks the floor under still black water.
    private func drawWater(
        _ ground: Path, centers: [CGPoint], border: Path, in context: GraphicsContext, step: CGFloat
    ) {
        context.fill(ground, with: .color(Color(red: 0.008, green: 0.012, blue: 0.016)))
        var glints = Path()
        for center in centers {
            glints.move(to: CGPoint(x: center.x - step * 0.42, y: center.y + step * 0.4))
            glints.addLine(to: CGPoint(x: center.x - step * 0.12, y: center.y + step * 0.4))
            glints.move(to: CGPoint(x: center.x + step * 0.04, y: center.y + step * 0.46))
            glints.addLine(to: CGPoint(x: center.x + step * 0.32, y: center.y + step * 0.46))
        }
        context.stroke(glints, with: .color(Theme.corona.opacity(0.3)), lineWidth: 1)
        var glow = context
        glow.addFilter(.shadow(color: Theme.corona.opacity(0.7), radius: 5))
        glow.stroke(border, with: .color(Theme.corona), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
    }

    /// Ember breaks the floor open.
    private func drawCracks(
        _ ground: Path, centers: [CGPoint], border: Path, in context: GraphicsContext, step: CGFloat
    ) {
        context.fill(ground, with: .color(Color(red: 0.2, green: 0.05, blue: 0.025)))
        var cracks = Path()
        for center in centers {
            func spot(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
                CGPoint(x: center.x + x * step / 2, y: center.y + y * step / 2)
            }
            cracks.addLines([spot(-1, -0.3), spot(-0.25, -0.1), spot(0.1, -1)])
            cracks.addLines([spot(-0.25, -0.1), spot(0.2, 0.3), spot(1, 0.1)])
            cracks.addLines([spot(0.2, 0.3), spot(-0.1, 1)])
        }
        context.stroke(cracks, with: .color(Theme.ember.opacity(0.8)), lineWidth: 1.3)
        var glow = context
        glow.addFilter(.shadow(color: Theme.ember, radius: 6))
        glow.stroke(border, with: .color(Theme.ember), style: StrokeStyle(lineWidth: 3, lineCap: .round))
    }

    /// A black disc inside a ring of light. Its light goes out when it's captured.
    private func drawOnyx(at center: CGPoint, radius: CGFloat, isCaptured: Bool, in context: GraphicsContext) {
        let disc = circle(at: center, radius: radius)
        if isCaptured {
            context.fill(disc, with: .color(Theme.basalt))
            context.stroke(disc, with: .color(Theme.ash.opacity(0.8)), lineWidth: 1.5)
            return
        }
        context.fill(disc, with: .radialGradient(
            Gradient(colors: [Theme.slate, Theme.void]),
            center: CGPoint(x: center.x - radius * 0.3, y: center.y - radius * 0.4),
            startRadius: 0, endRadius: radius * 1.2))
        var glow = context
        glow.addFilter(.shadow(color: Theme.corona.opacity(0.6), radius: 4))
        glow.stroke(disc, with: .color(Theme.corona), lineWidth: radius * 0.18)
    }

    /// A glowing core. It turns to ash when it's captured.
    private func drawEmber(at center: CGPoint, radius: CGFloat, isCaptured: Bool, in context: GraphicsContext) {
        let disc = circle(at: center, radius: radius)
        if isCaptured {
            context.fill(disc, with: .color(Color(red: 0.29, green: 0.275, blue: 0.267)))
            context.fill(
                circle(at: center, radius: radius * 0.4),
                with: .color(Color(red: 0.16, green: 0.15, blue: 0.147)))
            return
        }
        context.fill(circle(at: center, radius: radius * 1.65), with: .radialGradient(
            Gradient(colors: [Theme.ember.opacity(0.45), Theme.ember.opacity(0)]),
            center: center, startRadius: radius * 0.8, endRadius: radius * 1.65))
        context.fill(disc, with: .radialGradient(
            Gradient(stops: [
                .init(color: Theme.corona, location: 0),
                .init(color: Color(red: 1, green: 0.7, blue: 0.35), location: 0.24),
                .init(color: Theme.ember, location: 0.5),
                .init(color: Theme.deepEmber, location: 0.78),
                .init(color: Color(red: 0.15, green: 0.035, blue: 0.024), location: 1)
            ]),
            center: center, startRadius: 0, endRadius: radius))
    }

    private func circle(at center: CGPoint, radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(
            x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}

/// Inlaid lines with a stud at each crossing.
private nonisolated struct MiniGrid: Shape {
    let columns: Int
    let rows: Int

    func path(in rect: CGRect) -> Path {
        Path { path in
            let step = rect.width / CGFloat(columns)
            for column in 0..<columns {
                let x = (CGFloat(column) + 0.5) * step
                path.move(to: CGPoint(x: x, y: rect.minY))
                path.addLine(to: CGPoint(x: x, y: rect.maxY))
            }
            for row in 0..<rows {
                let y = (CGFloat(row) + 0.5) * step
                path.move(to: CGPoint(x: rect.minX, y: y))
                path.addLine(to: CGPoint(x: rect.maxX, y: y))
                for column in 0..<columns {
                    let x = (CGFloat(column) + 0.5) * step
                    path.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                }
            }
        }
    }
}

extension Board {
    /// Builds a still position from dots placed in order: red's, then black's, then any more of red's.
    init(black: [(Int, Int)], red: [(Int, Int)], thenRed: [(Int, Int)] = []) {
        self.init(target: 100)
        for (column, row) in red { place(at: Point(column: column, row: row), by: .red) }
        for (column, row) in black { place(at: Point(column: column, row: row), by: .black) }
        for (column, row) in thenRed { place(at: Point(column: column, row: row), by: .red) }
    }
}
