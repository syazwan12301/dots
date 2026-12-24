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
