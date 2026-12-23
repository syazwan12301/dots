import SwiftUI

/// The mark of a force: Onyx is an open ring of light, Ember a solid core with dark
/// smoke round it. Their shapes differ, so colour is never the only clue.
struct ForceMark: View {
    let player: Player
    let size: CGFloat
    /// False dims the mark, for the side that isn't moving or didn't win.
    var isLit = true

    var body: some View {
        ZStack {
            if player == .black { onyx } else { ember }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var onyx: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(
                    colors: [Theme.slate, Theme.void],
                    center: UnitPoint(x: 0.34, y: 0.3), startRadius: 0, endRadius: size * 0.42))
                .padding(size * 0.08)
            // Small marks need a heavier ring to stay clear; large ones look better with a fine one.
            EclipseRing(weight: 0.055 + 0.6 / max(size, 1))
                .fill(
                    LinearGradient(
                        colors: [Color.white, Theme.corona, Theme.corona.opacity(0.72)],
                        startPoint: .topLeading, endPoint: .bottomTrailing),
                    style: FillStyle(eoFill: true))
                .shadow(color: Theme.corona.opacity(isLit ? 0.6 : 0), radius: size * 0.09)
                .opacity(isLit ? 1 : 0.42)
        }
    }

    private var ember: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(
                    colors: [Theme.deepEmber.opacity(isLit ? 0.75 : 0.35), Theme.void],
                    center: .center, startRadius: size * 0.2, endRadius: size * 0.46))
                .padding(size * 0.05)
            Circle()
                .fill(RadialGradient(
                    stops: [
                        .init(color: Color(red: 1, green: 0.88, blue: 0.68), location: 0),
                        .init(color: Color(red: 1, green: 0.55, blue: 0.24), location: 0.38),
                        .init(color: Theme.ember, location: 0.66),
                        .init(color: Color(red: 0.78, green: 0.19, blue: 0.06), location: 0.88),
                        .init(color: Theme.deepEmber, location: 1)
                    ],
                    center: UnitPoint(x: 0.46, y: 0.45), startRadius: 0, endRadius: size * 0.31))
                .padding(size * 0.2)
                .shadow(color: Theme.ember.opacity(isLit ? 0.65 : 0), radius: size * 0.1)
                .opacity(isLit ? 1 : 0.5)
        }
    }
}

/// A ring that is heavier towards the light. Fill it with the even-odd rule.
nonisolated struct EclipseRing: Shape {
    /// Mean width of the ring, as a share of the mark's size.
    var weight: CGFloat = 0.08

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let center = CGPoint(x: rect.midX, y: rect.midY)
        func circle(_ radius: CGFloat, shift: CGFloat) -> CGRect {
            CGRect(
                x: center.x + (shift - radius) * side, y: center.y + (shift - radius) * side,
                width: radius * 2 * side, height: radius * 2 * side)
        }
        var path = Path()
        path.addEllipse(in: circle(0.45, shift: 0))
        path.addEllipse(in: circle(0.45 - weight, shift: weight * 0.16))
        return path
    }
}
