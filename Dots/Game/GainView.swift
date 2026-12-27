import SwiftUI

/// Points somebody has just won, and where.
struct Gain: Identifiable {
    let id = UUID()
    let points: Int
    /// The square nearest the middle of the captured ground.
    let spot: Point
    /// How long the board takes until the ground gives way, in seconds.
    let delay: Double

    init?(_ impact: Impact, delay: Double) {
        let region = impact.region
        guard !region.isEmpty else { return nil }
        let column = Double(region.reduce(0) { $0 + $1.column }) / Double(region.count)
        let row = Double(region.reduce(0) { $0 + $1.row }) / Double(region.count)
        func distance(_ point: Point) -> Double {
            let (x, y) = (Double(point.column) - column, Double(point.row) - row)
            return x * x + y * y
        }
        guard let spot = region.min(by: { distance($0) < distance($1) }) else { return nil }
        self.spot = spot
        self.delay = delay
        points = impact.points
    }
}

/// "+3" struck into the ground that was just captured. It leaves with the souls.
struct GainView: View {
    let gain: Gain
    let stage: BoardStage
    let onEnd: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now

    var body: some View {
        // The camera moves during a capture, so the number follows its spot.
        Performed(start: start, length: gain.delay + Beat.gainShown.end) { time in
            if let time, time > gain.delay, let spot = stage.screenPoint(of: gain.spot) {
                let time = time - gain.delay
                Text("+\(gain.points)")
                    .font(.display(48, relativeTo: .largeTitle))
                    .foregroundStyle(Theme.bone.mix(with: Theme.corona, by: Beat.hitLight(time)))
                    .shadow(color: Theme.void, radius: 8)
                    .shadow(color: Theme.void.opacity(0.6), radius: 2)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .scaleEffect(reduceMotion ? 1 : Beat.gainSize(time))
                    .offset(y: -10 - (reduceMotion ? 0 : Beat.gainRise(time)))
                    .opacity(Beat.gainShown(time))
                    .position(spot)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(for: .seconds(gain.delay + Beat.gainShown.end))
            if !Task.isCancelled { onEnd() }
        }
    }
}

/// What the square under the finger would win, above the finger.
struct PressPreview: View {
    let model: GameModel
    let stage: BoardStage

    var body: some View {
        ZStack {
            if let square = stage.pressedSquare, model.selectedSkill == nil, !model.isComputerTurn,
                let points = model.board.preview(at: square)?.points, points > 0,
                let spot = stage.screenPoint(of: square) {
                Text("+\(points)")
                    .font(.display(40, relativeTo: .largeTitle))
                    .foregroundStyle(Heat.lit(Theme.color(for: model.board.current)))
                    .shadow(color: Theme.void, radius: 8)
                    .shadow(color: Theme.void.opacity(0.6), radius: 2)
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .position(x: spot.x, y: max(90, spot.y - 92))
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.1), value: stage.pressedSquare)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
