import SwiftUI

/// Light on the board that shows the way: a ring closing on each crossing worth a stone,
/// and a line between stones that have joined.
struct FirstMatchGuide: View {
    struct Landing: Equatable {
        let point: Point
        let date: Date
    }

    let stage: BoardStage
    let match: FirstMatch
    /// The player's newest stone. Lines grow towards it once it has landed.
    let newest: Landing?
    let isPaused: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // The camera can move at any time, so the light follows the board every frame.
        TimelineView(.animation(paused: isPaused || pointers.isEmpty && match.links.isEmpty)) { timeline in
            Canvas { context, _ in
                for link in match.links { draw(link, at: timeline.date, in: context) }
                for point in pointers { drawRing(around: point, at: timeline.date, in: context) }
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The board marks targets itself. Rings round all eight of them would only be noise,
    /// unless the player is stuck.
    private var pointers: Set<Point> {
        let marks = match.marks
        return marks.count <= 2 || match.needsLight ? marks : []
    }

    private func drawRing(around point: Point, at date: Date, in context: GraphicsContext) {
        guard let center = stage.screenPoint(of: point), let step = step(at: point) else { return }
        let isBright = match.needsLight
        func ring(radius: CGFloat, opacity: Double) {
            let size = CGSize(width: 2 * radius * step.width, height: 2 * radius * step.height)
            let frame = CGRect(
                x: center.x - size.width / 2, y: center.y - size.height / 2,
                width: size.width, height: size.height)
            var glow = context
            glow.addFilter(.shadow(color: Theme.corona.opacity(0.8 * opacity), radius: isBright ? 9 : 5))
            glow.stroke(
                Path(ellipseIn: frame), with: .color(Theme.corona.opacity(opacity)), lineWidth: isBright ? 2 : 1.25)
        }

        // The board marks the other places itself. The first is only a suggestion.
        if match.step == .first { ring(radius: Self.markRadius, opacity: isBright ? 1 : 0.8) }
        if reduceMotion {
            if isBright { ring(radius: 0.62, opacity: 0.8) }
            return
        }
        let period = isBright ? 1.5 : 2.6
        let share = date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: period) / period
        // Slows down as it closes, like something settling.
        let closing = 1 - pow(1 - share, 2)
        ring(radius: 0.8 - (0.8 - Self.markRadius) * closing, opacity: sin(.pi * share) * (isBright ? 1 : 0.6))
    }

    /// In steps of the grid, the same as the marks the board draws.
    private static let markRadius = 0.45

    private func draw(_ link: FirstMatch.Link, at date: Date, in context: GraphicsContext) {
        guard var start = stage.screenPoint(of: link.from), var end = stage.screenPoint(of: link.to) else { return }
        var growth = 1.0
        var opacity = 0.8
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
        // From rim to rim. Seen from this side, a stone's height hides the floor behind it,
        // so the line stops earlier at the stone lower on the screen.
        let first = start.y > end.y ? 0.4 : 0.27
        let last = 1 - (start.y > end.y ? 0.27 : 0.4)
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
            line, with: .color(Theme.corona.opacity(opacity)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
    }

    /// How wide and how deep one step of the grid looks here. The camera's tilt makes it
    /// less deep than wide, so rings lie on the floor.
    private func step(at point: Point) -> CGSize? {
        guard let center = stage.screenPoint(of: point),
              let side = stage.screenPoint(of: Point(column: point.column + 1, row: point.row))
                ?? stage.screenPoint(of: Point(column: point.column - 1, row: point.row)),
              let below = stage.screenPoint(of: Point(column: point.column, row: point.row + 1))
                ?? stage.screenPoint(of: Point(column: point.column, row: point.row - 1))
        else { return nil }
        return CGSize(
            width: hypot(side.x - center.x, side.y - center.y),
            height: hypot(below.x - center.x, below.y - center.y))
    }
}
