import SwiftUI

/// Light on the ground that shows the way: a slab that glows where a soldier should go,
/// and a line between soldiers who have linked.
struct FirstMatchGuide: View {
    struct Landing: Equatable {
        let point: Point
        let date: Date
    }

    let stage: BoardStage
    let match: FirstMatch
    /// The player's newest soldier. Lines grow towards them once they have landed.
    let newest: Landing?
    let isPaused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The camera can move at any time, so the light follows the board every frame.
        TimelineView(.animation(paused: isPaused || slabs.isEmpty && match.links.isEmpty)) { timeline in
            Canvas { context, _ in
                for slab in slabs { drawSlab(slab, at: timeline.date, in: context) }
                for link in match.links { draw(link, at: timeline.date, in: context) }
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
        let strength = (isBright ? 0.34 : 0.18) + (isBright ? 0.3 : 0.2) * breath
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

    private func draw(_ link: FirstMatch.Link, at date: Date, in context: GraphicsContext) {
        guard var start = stage.screenPoint(of: link.from), var end = stage.screenPoint(of: link.to) else { return }
        var growth = 1.0
        var opacity = 0.85
        if let newest {
            let age = date.timeIntervalSince(newest.date) - BoardTiming.fall
            if newest.point == link.from || newest.point == link.to {
                growth = reduceMotion ? (age > 0 ? 1 : 0) : min(max(age / 0.45, 0), 1)
                if newest.point == link.from { swap(&start, &end) }
            }
            // The captured ground gets a border of its own, so this one leaves as that arrives.
            if match.step == .captured { opacity *= 1 - min(max((age - 0.45) / 0.5, 0), 1) }
        }
        guard growth > 0, opacity > 0 else { return }
        // From the light round one soldier's feet to the light round the other's. The one lower
        // on the screen stands in front of the line, so it stops a little earlier there.
        let first = start.y > end.y ? 0.36 : 0.3
        let last = 1 - (start.y > end.y ? 0.3 : 0.36)
        let reach = first + (last - first) * (1 - pow(1 - growth, 3))
        func spot(_ share: Double) -> CGPoint {
            CGPoint(x: start.x + (end.x - start.x) * share, y: start.y + (end.y - start.y) * share)
        }
        var line = Path()
        line.move(to: spot(first))
        line.addLine(to: spot(reach))
        var glow = context
        glow.addFilter(.shadow(color: Theme.corona.opacity(0.9 * opacity), radius: 5))
        glow.stroke(
            line, with: .color(Theme.corona.opacity(opacity)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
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
