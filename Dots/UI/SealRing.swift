import SwiftUI

/// Nine seals on a ring round the eclipse, with part of the ring alight.
struct SealRing<Content: View>: View {
    let layout: EclipseLayout
    /// The lit share of the ring, clockwise from the top.
    var progress = 0.0
    @ViewBuilder let seal: (Int) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ring(Theme.bronze.opacity(0.4), lineWidth: 1, share: 1)
            ring(Theme.corona.opacity(0.85), lineWidth: 1.5, share: progress)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.6), value: progress)
            ForEach(0..<EclipseLayout.sealCount, id: \.self) { index in
                seal(index).position(layout.position(ofSeal: index))
            }
        }
    }

    private func ring(_ color: Color, lineWidth: CGFloat, share: Double) -> some View {
        Circle()
            .trim(from: 0, to: share)
            .stroke(color, lineWidth: lineWidth)
            .rotationEffect(.degrees(-90))
            .frame(width: layout.orbit * 2, height: layout.orbit * 2)
            .position(layout.center)
            .accessibilityHidden(true)
    }
}
