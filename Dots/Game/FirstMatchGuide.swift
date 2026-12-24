import SwiftUI

/// Light on the ground that shows the way: a slab that glows where a soldier should go.
struct FirstMatchGuide: View {
    let stage: BoardStage
    let match: FirstMatch
    let isPaused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The camera can move at any time, so the light follows the board every frame.
        TimelineView(.animation(paused: isPaused || slabs.isEmpty)) { timeline in
            Canvas { context, _ in
                for slab in slabs { drawSlab(slab, at: timeline.date, in: context) }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The board marks targets itself, and this makes them breathe. Eight breathing at once
    /// would only be noise, unless the player is stuck.
    private var slabs: Set<Point> {
        let marks = match.marks
        return marks.count <= 2 || match.needsLight ? marks : []
    }

    private func drawSlab(_ point: Point, at date: Date, in context: GraphicsContext) {
        guard let center = stage.screenPoint(of: point), let slab = outline(of: point) else { return }
        let isBright = match.needsLight
        let period = isBright ? 1.6 : 2.8
        // Halfway through a breath, for good, when nothing should move.
        let breath = reduceMotion
            ? 0.5 : 0.5 - 0.5 * cos(date.timeIntervalSinceReferenceDate / period * 2 * .pi)
        // The board's own marks are bright already, and need no more than a breath.
        let strength = isBright ? 0.3 + 0.3 * breath : (match.step == .first ? 0.18 : 0.04) + 0.2 * breath
        let reach = slab.boundingRect.width * 0.75
        // Brightest in the middle, like light falling from above.
        context.fill(slab, with: .radialGradient(
            Gradient(colors: [
                Theme.corona.opacity(strength), Theme.corona.opacity(strength * 0.25)
            ]),
            center: center, startRadius: 0, endRadius: reach))

        // The board draws the other edges, behind anyone who stands in front of them. The
        // first square is only a suggestion, so the board knows nothing of it.
        guard match.step == .first else { return }
        var glow = context
        glow.addFilter(.shadow(color: Theme.corona.opacity(0.8), radius: isBright ? 10 : 6))
        glow.stroke(
            slab, with: .color(Theme.corona.opacity(0.55 + 0.35 * breath)), lineWidth: isBright ? 2 : 1.5)
    }

    /// The four joints round a square, as they look from here.
    private func outline(of point: Point) -> Path? {
        let corners = [(-1, -1), (0, -1), (0, 0), (-1, 0)].compactMap {
            joint(after: Point(column: point.column + $0.0, row: point.row + $0.1))
        }
        guard corners.count == 4 else { return nil }
        var path = Path()
        path.addLines(corners)
        path.closeSubpath()
        return path
    }

    /// The joint half a step right of and below the middle of a square. Straight lines stay
    /// straight in perspective, so it's where the diagonals between four middles cross.
    private func joint(after point: Point) -> CGPoint? {
        let (column, row) = (point.column, point.row)
        guard let a = stage.screenPoint(of: point),
              let b = stage.screenPoint(of: Point(column: column + 1, row: row + 1)),
              let c = stage.screenPoint(of: Point(column: column + 1, row: row)),
              let d = stage.screenPoint(of: Point(column: column, row: row + 1))
        else { return nil }
        let (u, v) = (CGPoint(x: b.x - a.x, y: b.y - a.y), CGPoint(x: d.x - c.x, y: d.y - c.y))
        let cross = u.x * v.y - u.y * v.x
        guard abs(cross) > 0.001 else { return nil }
        let share = ((c.x - a.x) * v.y - (c.y - a.y) * v.x) / cross
        return CGPoint(x: a.x + u.x * share, y: a.y + u.y * share)
    }
}
