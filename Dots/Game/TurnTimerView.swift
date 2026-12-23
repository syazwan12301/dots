import SwiftUI

/// The time a player has left in Frenzy, burning down round their mark.
struct TurnTimerView: View {
    /// Nil while nobody is on the clock.
    let clock: TurnClock?
    let limit: Duration
    let color: Color
    let diameter: CGFloat

    var body: some View {
        TimelineView(.animation(paused: clock?.end == nil)) { _ in
            TurnFlame(share: (clock?.timeLeft ?? limit) / limit, color: color, diameter: diameter)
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

    var body: some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.18), lineWidth: 1.5)
            Circle()
                .trim(from: 0, to: share)
                .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: color, radius: 4)
            Circle()
                .fill(Theme.corona)
                .frame(width: 7, height: 7)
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

/// The edges of the screen heat up in the last second, to be felt without looking away
/// from the board.
struct TurnHeat: View {
    let clock: TurnClock?
    let color: Color

    var body: some View {
        TimelineView(.animation(paused: clock?.end == nil)) { _ in
            let secondsLeft = (clock?.timeLeft ?? .seconds(1)) / .seconds(1)
            ZStack {
                edge(from: .leading, to: .trailing).frame(maxWidth: .infinity, alignment: .leading)
                edge(from: .trailing, to: .leading).frame(maxWidth: .infinity, alignment: .trailing)
            }
            .opacity(max(0, min(1, 1 - secondsLeft)))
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
            .frame(width: 72)
    }
}
