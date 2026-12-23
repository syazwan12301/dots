import SwiftUI

/// The crest of a force. The Vigil's is an open ring broken by a spear point, the Brood's a
/// horned jaw closed round a burning core. Their shapes differ, so colour is never the only clue.
struct ForceMark: View {
    let player: Player
    let size: CGFloat
    /// False dims the crest, for the side that isn't moving or didn't win.
    var isLit = true

    var body: some View {
        ZStack {
            if player == .black { vigil } else { brood }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var vigil: some View {
        CrestShape(outline: CrestShape.vigil)
            .fill(relief(LinearGradient(
                colors: [Color(red: 1, green: 0.97, blue: 0.90), Theme.corona, Color(red: 0.80, green: 0.69, blue: 0.51)],
                startPoint: .topLeading, endPoint: .bottomTrailing)))
            .shadow(color: Theme.corona.opacity(isLit ? 0.45 : 0), radius: size * 0.09)
            .opacity(isLit ? 1 : 0.42)
    }

    private var brood: some View {
        ZStack {
            CrestShape(outline: CrestShape.brood)
                .fill(relief(LinearGradient(
                    colors: [Theme.ember, Color(red: 0.86, green: 0.24, blue: 0.07), Theme.deepEmber],
                    startPoint: .top, endPoint: .bottom)))
                .opacity(isLit ? 1 : 0.5)
            CrestShape(outline: CrestShape.core)
                .fill(RadialGradient(
                    colors: [Color(red: 1, green: 0.93, blue: 0.76), Color(red: 1, green: 0.66, blue: 0.32)],
                    center: UnitPoint(x: 0.5, y: 0.38), startRadius: 0, endRadius: size * 0.15))
                .shadow(color: Theme.ember.opacity(isLit ? 0.9 : 0), radius: size * 0.1)
                .opacity(isLit ? 1 : 0.5)
        }
    }

    /// Raised metal under a light from the upper left. Too fine to show on small crests.
    private func relief(_ fill: LinearGradient) -> some ShapeStyle {
        let strength = size < 20 ? 0 : 0.4
        return fill
            .shadow(.inner(
                color: .black.opacity(strength), radius: size * 0.025, x: -size * 0.02, y: -size * 0.03))
            .shadow(.inner(
                color: .white.opacity(strength), radius: size * 0.004, x: size * 0.012, y: size * 0.016))
    }
}

private nonisolated struct CrestShape: Shape {
    let outline: Path

    func path(in rect: CGRect) -> Path { outline.fitted(in: rect) }

    // Written by tools/icon/build.py from tools/icon/marks.py. Change it there.
    static let vigil = Path(outline: "M 69.73 11.55 C 88.56 20.74 98.56 41.71 93.85 62.12 C 89.13 82.54 70.95 97 50 97 C 29.05 97 10.87 82.54 6.15 62.12 C 1.44 41.71 11.44 20.74 30.27 11.55 L 34.44 20.09 C 19.58 27.34 11.69 43.88 15.41 59.99 C 19.13 76.09 33.47 87.5 50 87.5 C 66.53 87.5 80.87 76.09 84.59 59.99 C 88.31 43.88 80.42 27.34 65.56 20.09 Z M 50 1 L 66 40 L 50 80 L 34 40 Z")
    static let brood = Path(outline: "M 50 63 C 63 63 72 53 72 41 C 82 36 86.5 21 83 2 C 103 18 104 48 87 63 C 85 77 79 89 70 98 L 65 78 L 50 83 L 35 78 L 30 98 C 21 89 15 77 13 63 C -4 48 -3 18 17 2 C 13.5 21 18 36 28 41 C 28 53 37 63 50 63 Z")
    static let core = Path(outline: "M 64.5 38 C 64.5 46.01 58.01 52.5 50 52.5 C 41.99 52.5 35.5 46.01 35.5 38 C 35.5 29.99 41.99 23.5 50 23.5 C 58.01 23.5 64.5 29.99 64.5 38 Z")
    // End of the written part.
}
