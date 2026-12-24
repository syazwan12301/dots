import SwiftUI

/// The time a player has left in Frenzy, burning down round their mark.
struct TurnTimerView: View {
    /// Nil while nobody is on the clock.
    let clock: TurnClock?
    let limit: Duration
    let color: Color
    let diameter: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: clock?.end == nil)) { _ in
            let left = clock?.timeLeft ?? limit
            // In the last second it burns white, and shakes harder and harder.
            let hurry = clock?.end == nil ? 0 : max(0, min(1, 1 - left / .seconds(1)))
            let shake = reduceMotion ? 0 : 1.6 * hurry * hurry
            let seconds = left / .seconds(1)
            TurnFlame(share: left / limit, color: color.mix(with: Heat.lit(color), by: hurry), diameter: diameter, heat: hurry)
                .offset(x: shake * sin(seconds * 71), y: shake * cos(seconds * 53))
        }
        .opacity(clock == nil ? 0.4 : 1)
        .accessibilityHidden(true)
    }
}

/// A ring of light that burns from its end back to the top.
struct TurnFlame: View {
    /// How much is left, from 0 to 1.
    let share: Double
    let color: Color
    let diameter: CGFloat
    /// How close the end is, from 0 to 1.
    var heat = 0.0

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.18), lineWidth: 1.5)
            Circle()
                .trim(from: 0, to: share)
                .stroke(color, style: StrokeStyle(lineWidth: 3 + 1.5 * heat, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color, radius: 4 + 5 * heat)
            Circle()
                .fill(Theme.corona)
                .frame(width: 7 + 3 * heat, height: 7 + 3 * heat)
                .shadow(color: color, radius: 5)
                .offset(y: -diameter / 2)
                .rotationEffect(.degrees(360 * share))
                .opacity(share > 0 ? 1 : 0)
        }
        .frame(width: diameter, height: diameter)
        // It burns clockwise on both sides.
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// Time has run out: the ring breaks where it stood, and its pieces fall as ash.
struct TurnBreak: View {
    let start: Date?
    let color: Color
    let diameter: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Performed(start: start, length: Beat.breakFall.end) { time in
            if let time {
                let light = Beat.breakLight(time)
                ZStack {
                    ForEach(0..<9, id: \.self) { index in
                        let share = Double(index) / 9
                        let angle = (share + 0.05) * 2 * .pi
                        // Uneven pieces, and some let go later than others.
                        let late = max(0, time - 0.05 * abs(sin(Double(index) * 2.3)))
                        let spread = reduceMotion ? 0 : Beat.breakSpread(late)
                        Circle()
                            .trim(from: share, to: share + 0.075 + 0.025 * abs(sin(Double(index) * 3.7)))
                            .stroke(Theme.ash.mix(with: color, by: light), style: StrokeStyle(lineWidth: 3))
                            .rotationEffect(.degrees(reduceMotion ? 0 : 55 * late * sin(Double(index) * 4.1)))
                            .offset(
                                x: cos(angle) * spread,
                                y: sin(angle) * spread + (reduceMotion ? 0 : Beat.breakFall(late)))
                    }
                }
                .opacity(light)
            }
        }
        .frame(width: diameter, height: diameter)
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The edges of the screen heat up in the last second, to be felt without looking away
/// from the board.
struct TurnHeat: View {
    let clock: TurnClock?
    let color: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDimFlashingLights) private var dimsFlashes

    var body: some View {
        TimelineView(.animation(paused: clock?.end == nil)) { _ in
            let secondsLeft = (clock?.timeLeft ?? .seconds(1)) / .seconds(1)
            let passed = max(0, min(1, 1 - secondsLeft))
            // Two beats in the last second, like a heart.
            let beat = passed == 0 || reduceMotion || dimsFlashes ? passed : Beat.hurryBeat(passed)
            ZStack {
                edge(from: .leading, to: .trailing).frame(maxWidth: .infinity, alignment: .leading)
                edge(from: .trailing, to: .leading).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .opacity(beat)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func edge(from start: UnitPoint, to end: UnitPoint) -> some View {
        LinearGradient(
            stops: [
                .init(color: color.opacity(0.42), location: 0),
                .init(color: color.opacity(0.14), location: 0.35),
                .init(color: color.opacity(0), location: 1)
            ],
            startPoint: start, endPoint: end)
            .frame(width: 96)
    }
}
