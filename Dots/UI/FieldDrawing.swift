import SwiftUI

/// Draws a field as an island of slabs with the rock below it, hanging in the mist.
nonisolated struct FieldDrawing {
    /// How flat the ground looks from where the camera would stand.
    static let tilt = 0.44

    let field: Field
    /// The middle of the island.
    let center: CGPoint
    /// How wide a square is.
    let square: Double
    /// How much of it is lost in the mist, from 0 to 1.
    var far = 0.0
    /// From 0 in the dark to 1 in full light.
    var light = 0.6
    /// Whether its edge is lit.
    var isChosen = false
    /// Whether the edge can be seen beyond colour alone.
    var isBold = false

    private static let mist = Tone(0.157, 0.184, 0.227)
    private static let void = Tone(0.027, 0.031, 0.039)
    private static let corona = Tone(1, 0.914, 0.769)

    /// Where the edges of the drawing lie, seen from its middle.
    var bounds: CGRect {
        let columns = field.squares.map(\.column)
        let rows = field.squares.map(\.row)
        let topLeft = place(Double(columns.min() ?? 0) - 0.5, Double(rows.min() ?? 0) - 0.5)
        let bottomRight = place(Double(columns.max() ?? 0) + 0.5, Double(rows.max() ?? 0) + 0.5)
        return CGRect(
            x: topLeft.x, y: topLeft.y, width: bottomRight.x - topLeft.x, height: bottomRight.y - topLeft.y)
    }

    func draw(in context: GraphicsContext) {
        let squares = field.squares.sorted { ($0.row, $0.column) < ($1.row, $1.column) }
        let last = squares.map(\.row).max() ?? 0
        for square in squares where !field.contains(Point(column: square.column, row: square.row + 1)) {
            drawRock(below: square, last: last, in: context)
        }
        for square in squares { drawSlab(square, in: context) }
        guard isChosen else { return }
        var glow = context
        glow.addFilter(.shadow(color: Self.corona.color(), radius: max(3, self.square * 0.35)))
        glow.stroke(edge, with: .color(Self.corona.color()), lineWidth: isBold ? 3 : max(1.2, self.square * 0.075))
    }

    // MARK: - Parts

    /// Rows nearer to the camera are a little wider.
    private func place(_ column: Double, _ row: Double) -> CGPoint {
        let near = 1 + row * 0.012
        return CGPoint(x: center.x + column * square * near, y: center.y + row * square * Self.tilt * near)
    }

    /// Hangs from every square with nothing in front of it, longest in the middle.
    private func drawRock(below point: Point, last: Int, in context: GraphicsContext) {
        let (column, row) = (Double(point.column), Double(point.row))
        let (left, right) = (place(column - 0.5, row + 0.5), place(column + 0.5, row + 0.5))
        let depth = square * (1.5 + 1.5 * max(0, 1 - abs(column) / 4) + 0.9 * chance(point, 0) + Double(last - point.row) * 0.45)
        let stone = Tone(0.133, 0.141, 0.165).mixed(with: Tone(0.29, 0.282, 0.275), by: light * 0.5)
        var path = Path()
        path.move(to: left)
        path.addLine(to: CGPoint(x: right.x + 0.4, y: right.y))
        path.addLine(to: CGPoint(x: right.x - square * 0.1 * chance(point, 1), y: right.y + depth * (0.6 + 0.3 * chance(point, 2))))
        path.addLine(to: CGPoint(x: left.x + square * (0.3 + 0.4 * chance(point, 3)), y: left.y + depth))
        path.addLine(to: CGPoint(x: left.x + square * 0.08 * chance(point, 4), y: left.y + depth * (0.55 + 0.35 * chance(point, 5))))
        path.closeSubpath()
        context.fill(path, with: .linearGradient(
            Gradient(stops: [
                .init(color: hazed(stone).color(), location: 0),
                .init(color: hazed(stone.mixed(with: Self.void, by: 0.45)).color(0.95), location: 0.35),
                .init(color: Self.mist.color(0), location: 1)
            ]),
            startPoint: left, endPoint: CGPoint(x: left.x, y: left.y + depth)))
    }

    private func drawSlab(_ point: Point, in context: GraphicsContext) {
        let (column, row) = (Double(point.column), Double(point.row))
        let half = 0.455
        let corners = [
            place(column - half, row - half), place(column + half, row - half),
            place(column + half, row + half), place(column - half, row + half)
        ]
        // Every slab is a little lighter or darker than the next.
        let shade = (1 + chance(point, 7) * 0.34 - 0.17) * (1.06 - 0.03 * row)
        let stone = Tone(0.18, 0.192, 0.216).mixed(with: Tone(0.502, 0.478, 0.443), by: light).scaled(by: shade)
        var slab = Path()
        slab.addLines(corners)
        slab.closeSubpath()
        context.fill(slab, with: .color(hazed(stone).color()))
        // Smaller than this, edges and figures are only noise.
        guard square > 9 else { return }
        var rim = Path()
        rim.addLines([corners[3], corners[0], corners[1]])
        context.stroke(rim, with: .color(hazed(stone.mixed(with: Self.corona, by: 0.35)).color(0.7)), lineWidth: 0.6)
        if field.fallen.contains(point) { drawFallen(at: place(column, row + 0.12), in: context) }
    }

    /// A soldier of stone, no more than his outline.
    private func drawFallen(at foot: CGPoint, in context: GraphicsContext) {
        let height = square * 0.92
        let top = CGPoint(x: foot.x, y: foot.y - height)
        let shoulder = foot.y - height * 0.66
        var body = Path(ellipseIn: CGRect(
            x: foot.x - square * 0.2, y: foot.y - square * 0.09, width: square * 0.4, height: square * 0.18))
        body.addLines([
            CGPoint(x: foot.x - square * 0.17, y: foot.y), CGPoint(x: foot.x - square * 0.13, y: shoulder), top,
            CGPoint(x: foot.x + square * 0.13, y: shoulder), CGPoint(x: foot.x + square * 0.17, y: foot.y)
        ])
        context.fill(body, with: .color(hazed(Tone(0.588, 0.573, 0.541)).color()))
        var shade = Path()
        shade.addLines([
            CGPoint(x: foot.x + square * 0.02, y: foot.y), top, CGPoint(x: foot.x + square * 0.13, y: shoulder),
            CGPoint(x: foot.x + square * 0.17, y: foot.y)
        ])
        context.fill(shade, with: .color(hazed(Tone(0.33, 0.322, 0.314)).color()))
    }

    /// The outer edge, without the pits.
    private var edge: Path {
        let ground = field.squares.union(field.pits)
        return Path { path in
            for point in ground {
                let (column, row) = (Double(point.column), Double(point.row))
                let sides = [
                    (0, -1, (-0.5, -0.5), (0.5, -0.5)), (1, 0, (0.5, -0.5), (0.5, 0.5)),
                    (0, 1, (0.5, 0.5), (-0.5, 0.5)), (-1, 0, (-0.5, 0.5), (-0.5, -0.5))
                ]
                for (across, down, from, to) in sides
                where !ground.contains(Point(column: point.column + across, row: point.row + down)) {
                    path.move(to: place(column + from.0, row + from.1))
                    path.addLine(to: place(column + to.0, row + to.1))
                }
            }
        }
    }

    private func hazed(_ tone: Tone) -> Tone { tone.mixed(with: Self.mist, by: far) }

    /// The same for the same square every time, from 0 to 1.
    private func chance(_ point: Point, _ salt: Double) -> Double {
        let value = sin(Double(point.column) * 12.9898 + Double(point.row) * 78.233 + salt * 37.719) * 43_758.5453
        return value - value.rounded(.down)
    }
}

/// A colour that can be mixed and dimmed before it's drawn.
nonisolated struct Tone {
    var rgb: SIMD3<Double>

    init(_ red: Double, _ green: Double, _ blue: Double) { rgb = SIMD3(red, green, blue) }

    func mixed(with other: Tone, by share: Double) -> Tone {
        var tone = self
        tone.rgb += (other.rgb - rgb) * share
        return tone
    }

    func scaled(by factor: Double) -> Tone {
        var tone = self
        tone.rgb *= factor
        return tone
    }

    func color(_ opacity: Double = 1) -> Color {
        Color(red: rgb.x, green: rgb.y, blue: rgb.z, opacity: opacity)
    }
}

/// A field on its own, as small as a seal or as large as there is room.
struct FieldPicture: View {
    let place: Field.Place
    let square: CGFloat
    var isChosen = false

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        Canvas { context, size in
            FieldDrawing(
                field: Field.named(place), center: CGPoint(x: size.width / 2, y: size.height * 0.42), square: square,
                light: isChosen ? 0.95 : 0.4, isChosen: isChosen, isBold: contrast == .increased
            ).draw(in: context)
        }
        .accessibilityHidden(true)
    }
}
