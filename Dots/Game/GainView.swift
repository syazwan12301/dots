import SwiftUI

/// Points somebody has just won, and where.
struct Gain: Identifiable {
    let id = UUID()
    let points: Int
    /// The crossing nearest the middle of the captured ground.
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

/// "+3" rising from the ground that was just captured.
struct GainView: View {
    let gain: Gain
    let stage: BoardStage
    let onEnd: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShown = false
    @State private var hasRisen = false

    var body: some View {
        // The camera moves during a capture, so the number follows its spot.
        TimelineView(.animation) { _ in
            if let spot = stage.screenPoint(of: gain.spot) {
                Text("+\(gain.points)")
                    .font(.display(48, relativeTo: .largeTitle))
                    .foregroundStyle(Theme.bone)
                    .shadow(color: Theme.void, radius: 8)
                    .shadow(color: Theme.void.opacity(0.6), radius: 2)
                    .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                    .offset(y: hasRisen && !reduceMotion ? -34 : -10)
                    .position(spot)
            }
        }
        .opacity(isShown ? 1 : 0)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task {
            try? await Task.sleep(for: .seconds(gain.delay))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.15)) { isShown = true }
            withAnimation(.easeOut(duration: 1.3)) { hasRisen = true }
            try? await Task.sleep(for: .seconds(0.9))
            guard !Task.isCancelled else { return }
            withAnimation(.easeIn(duration: 0.4)) { isShown = false }
            try? await Task.sleep(for: .seconds(0.4))
            guard !Task.isCancelled else { return }
            onEnd()
        }
    }
}
