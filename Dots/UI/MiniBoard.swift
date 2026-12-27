import SwiftUI

/// A small plan of the field, seen from straight above, for the rules. The crests stand for fighters.
/// Draws the board's own field, or a floor that fades out if the board has none.
struct MiniBoard: View {
    let board: Board
    let columns: Int
    let rows: Int
    /// An empty square to point out.
    var mark: Point?
    /// A closed ring that hasn't captured anything, in order.
    var emptyRing: [Point] = []

    var body: some View {
        GeometryReader { geometry in
            let step = geometry.size.width / CGFloat(columns)
            ZStack {
                if board.field == nil { floor }
                Canvas { context, _ in draw(in: context, step: step) }
                ForEach(fighters, id: \.point) { fighter in
                    crest(of: fighter, step: step)
                        .position(center(of: fighter.point, step: step))
                }
            }
        }
        .aspectRatio(CGFloat(columns) / CGFloat(rows), contentMode: .fit)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    /// Lit in the middle.
    @ViewBuilder private var floor: some View {
        EllipticalGradient(
            stops: [
                .init(color: Theme.slate.opacity(0.9), location: 0),
                .init(color: Theme.basalt.opacity(0.7), location: 0.55),
                .init(color: Theme.basalt.opacity(0), location: 1)
            ])
            .padding(.vertical, -20)
        MiniGrid(columns: columns, rows: rows)
            .stroke(Theme.bronze.opacity(0.5), lineWidth: 1)
            .mask { fade(from: .leading, to: .trailing) }
            .mask { fade(from: .top, to: .bottom) }
    }

    private struct Fighter {
        let point: Point
        let player: Player
        let isCaptured: Bool
    }

    private var fighters: [Fighter] {
        board.dots.map { Fighter(point: $0.key, player: $0.value, isCaptured: board.isCaptured($0.key)) }
    }

    /// Captured fighters are stone: both forces the same grey, and smaller.
    private func crest(of fighter: Fighter, step: CGFloat) -> some View {
        let grey = fighter.player == .black ? -0.32 : 0.2
        return ForceMark(player: fighter.player, size: step * (fighter.isCaptured ? 0.5 : 0.6))
            .grayscale(fighter.isCaptured ? 1 : 0)
            .brightness(fighter.isCaptured ? grey : 0)
    }

    private func center(of point: Point, step: CGFloat) -> CGPoint {
        CGPoint(
            x: (CGFloat(point.column - origin.column) + 0.5) * step,
            y: (CGFloat(point.row - origin.row) + 0.5) * step)
    }

    /// The square in the upper left corner. A field has its (0, 0) in the middle.
    private var origin: Point {
        let ground = board.field?.ground ?? []
        return Point(column: ground.map(\.column).min() ?? 0, row: ground.map(\.row).min() ?? 0)
    }

    private func square(_ point: Point, step: CGFloat) -> CGRect {
        let middle = center(of: point, step: step)
        return CGRect(x: middle.x - step / 2, y: middle.y - step / 2, width: step, height: step)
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

    private func draw(in context: GraphicsContext, step: CGFloat) {
        // Nothing of a ring goes on past the edge but half its line.
        var onGround = context
        if let field = board.field {
            draw(field, in: context, step: step)
            onGround.clip(to: Path { path in
                for point in field.ground { path.addRect(square(point, step: step).insetBy(dx: -1.5, dy: -1.5)) }
            })
        }

        for capture in board.captures {
            let outline = CaptureOutline(capture, on: board.field)
            var ground = Path()
            for piece in outline.pieces {
                ground.addLines(piece.map { center(of: $0, step: step) })
                ground.closeSubpath()
            }
            var ring = Path()
            for line in outline.lines {
                ring.move(to: center(of: line.start, step: step))
                ring.addLine(to: center(of: line.end, step: step))
            }
            for rim in outline.rim { addEdge(rim, to: &ring, step: step) }
            if capture.player == .black {
                drawLight(on: ground, ring: ring, in: onGround, step: step)
            } else {
                drawCracks(
                    in: ground, centers: capture.region.map { center(of: $0, step: step) },
                    ring: ring, in: onGround, step: step)
            }
        }
        for point in board.fallen { drawFallen(at: center(of: point, step: step), in: context, step: step) }

        if !emptyRing.isEmpty {
            var ring = Path()
            ring.addLines(emptyRing.map { center(of: $0, step: step) })
            ring.closeSubpath()
            context.stroke(
                ring, with: .color(Theme.corona.opacity(0.8)),
                style: StrokeStyle(lineWidth: 1.5, dash: [4, 5]))
        }

        if let mark { drawMark(at: center(of: mark, step: step), in: context, step: step) }

        // Keeps the ring and the marks on the ground from running through the crests.
        for point in board.dots.keys {
            let middle = center(of: point, step: step)
            let radius = step * (board.isCaptured(point) ? 0.32 : 0.37)
            let disc = Path(ellipseIn: CGRect(
                x: middle.x - radius, y: middle.y - radius, width: radius * 2, height: radius * 2))
            context.fill(disc, with: .color(Theme.basalt))
        }
    }

    /// The squares with their joints, the pits as holes, and a clear edge round it all.
    private func draw(_ field: Field, in context: GraphicsContext, step: CGFloat) {
        var squares = Path()
        for point in field.squares { squares.addRect(square(point, step: step)) }
        context.fill(squares, with: .color(Theme.basalt))
        context.stroke(squares, with: .color(Theme.bronze.opacity(0.35)), lineWidth: 1)

        var pits = Path()
        for point in field.pits { pits.addRect(square(point, step: step)) }
        context.fill(pits, with: .color(.black))
        context.stroke(pits, with: .color(Theme.bronze.opacity(0.8)), lineWidth: 1.5)

        var edge = Path()
        for point in field.ground {
            for (neighbor, side) in zip(point.sideNeighbors, [Field.Sides.top, .bottom, .left, .right])
            where !field.ground.contains(neighbor) {
                let line = ends(of: side, of: square(point, step: step))
                edge.move(to: line.start)
                edge.addLine(to: line.end)
            }
        }
        context.stroke(edge, with: .color(Theme.ash), style: StrokeStyle(lineWidth: 2, lineCap: .square))
    }

    /// The edge closes the ring here, so it is lit too, as far as the fighters on both ends.
    private func addEdge(_ rim: CaptureOutline.Rim, to ring: inout Path, step: CGFloat) {
        let isLevel = rim.side == .top || rim.side == .bottom
        let line = ends(of: rim.side, of: square(rim.square, step: step))
        let (x, y) = isLevel ? (step / 2, 0) : (0, step / 2)
        ring.move(to: CGPoint(x: line.start.x - x, y: line.start.y - y))
        ring.addLine(to: CGPoint(x: line.end.x + x, y: line.end.y + y))
    }

    private func ends(of side: Field.Sides, of square: CGRect) -> (start: CGPoint, end: CGPoint) {
        let x = side == .right ? square.maxX : square.minX
        let y = side == .bottom ? square.maxY : square.minY
        return side == .top || side == .bottom
            ? (CGPoint(x: square.minX, y: y), CGPoint(x: square.maxX, y: y))
            : (CGPoint(x: x, y: square.minY), CGPoint(x: x, y: square.maxY))
    }

    /// A soldier of stone on a plinth, with his spear at his side.
    private func drawFallen(at center: CGPoint, in context: GraphicsContext, step: CGFloat) {
        func spot(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + x * step, y: center.y + y * step) }
        let stone = Color(white: 0.62)
        var body = Path()
        body.addLines([
            spot(-0.13, -0.14), spot(0.09, -0.14), spot(0.13, 0.03), spot(0.08, 0.05), spot(0.08, 0.26),
            spot(0.01, 0.26), spot(-0.02, 0.09), spot(-0.05, 0.26), spot(-0.12, 0.26), spot(-0.12, 0.05), spot(-0.17, 0.03)
        ])
        body.closeSubpath()
        body.addEllipse(in: CGRect(origin: spot(-0.09, -0.34), size: CGSize(width: step * 0.14, height: step * 0.17)))
        body.addRect(CGRect(origin: spot(-0.24, 0.28), size: CGSize(width: step * 0.48, height: step * 0.07)))
        body.addLines([spot(0.19, -0.4), spot(0.23, -0.26), spot(0.15, -0.26)])
        body.closeSubpath()
        context.fill(body, with: .color(stone))
        var spear = Path()
        spear.move(to: spot(0.19, -0.28))
        spear.addLine(to: spot(0.19, 0.28))
        spear.move(to: spot(0.1, -0.09))
        spear.addLine(to: spot(0.19, -0.03))
        context.stroke(spear, with: .color(stone), lineWidth: max(1, step * 0.04))
    }

    /// The Vigil's captured ground lies under pale light, hatched like an engraving.
    private func drawLight(on ground: Path, ring: Path, in context: GraphicsContext, step: CGFloat) {
        context.fill(ground, with: .color(Theme.corona.opacity(0.1)))
        var hatching = Path()
        let bounds = ground.boundingRect
        var x = bounds.minX - bounds.height
        while x < bounds.maxX {
            hatching.move(to: CGPoint(x: x, y: bounds.maxY))
            hatching.addLine(to: CGPoint(x: x + bounds.height, y: bounds.minY))
            x += step / 7
        }
        var inside = context
        inside.clip(to: ground)
        inside.stroke(hatching, with: .color(Theme.corona.opacity(0.2)), lineWidth: 0.7)
        var glow = context
        glow.addFilter(.shadow(color: Theme.corona.opacity(0.7), radius: 5))
        glow.stroke(ring, with: .color(Theme.corona), style: StrokeStyle(lineWidth: 2, lineCap: .round))
    }

    /// The Brood breaks the ground open.
    private func drawCracks(
        in ground: Path, centers: [CGPoint], ring: Path, in context: GraphicsContext, step: CGFloat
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
        var inside = context
        inside.clip(to: ground)
        inside.stroke(cracks, with: .color(Theme.ember.opacity(0.6)), lineWidth: 1.2)
        var glow = context
        glow.addFilter(.shadow(color: Theme.ember, radius: 6))
        glow.stroke(ring, with: .color(Theme.ember), style: StrokeStyle(lineWidth: 3, lineCap: .round))
    }

    /// Lights the whole square, held in its corners as on the field.
    private func drawMark(at center: CGPoint, in context: GraphicsContext, step: CGFloat) {
        let half = step / 2 - 2
        let arm = step * 0.2
        let square = CGRect(x: center.x - half, y: center.y - half, width: half * 2, height: half * 2)
        context.fill(Path(square), with: .color(Theme.corona.opacity(0.16)))
        var corners = Path()
        for (x, y) in [(-1.0, -1.0), (1, -1), (1, 1), (-1, 1)] {
            let corner = CGPoint(x: center.x + x * half, y: center.y + y * half)
            corners.addLines([
                CGPoint(x: corner.x - x * arm, y: corner.y),
                corner,
                CGPoint(x: corner.x, y: corner.y - y * arm)
            ])
        }
        context.stroke(corners, with: .color(Theme.bone), lineWidth: 2)
    }
}

/// The joints between the slabs, with a stud wherever two meet.
private nonisolated struct MiniGrid: Shape {
    let columns: Int
    let rows: Int

    func path(in rect: CGRect) -> Path {
        Path { path in
            let step = rect.width / CGFloat(columns)
            for column in 0...columns {
                let x = CGFloat(column) * step
                path.move(to: CGPoint(x: x, y: rect.minY))
                path.addLine(to: CGPoint(x: x, y: rect.maxY))
            }
            for row in 0...rows {
                let y = CGFloat(row) * step
                path.move(to: CGPoint(x: rect.minX, y: y))
                path.addLine(to: CGPoint(x: rect.maxX, y: y))
                for column in 0...columns {
                    let x = CGFloat(column) * step
                    path.addEllipse(in: CGRect(x: x - 1, y: y - 1, width: 2, height: 2))
                }
            }
        }
    }
}

extension Board {
    /// Builds a still position from fighters placed in order: red's, then black's, then any more of red's.
    init(black: [(Int, Int)], red: [(Int, Int)], thenRed: [(Int, Int)] = []) {
        self.init(target: 100)
        for (column, row) in red { place(at: Point(column: column, row: row), by: .red) }
        for (column, row) in black { place(at: Point(column: column, row: row), by: .black) }
        for (column, row) in thenRed { place(at: Point(column: column, row: row), by: .red) }
    }
}
