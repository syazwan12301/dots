import SwiftUI

/// One of the fallen: his sword, planted upright where he fell.
struct FallenMark: Shape {
    nonisolated func path(in rect: CGRect) -> Path {
        let (width, height) = (rect.width, rect.height)
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: rect.minX + x * width, y: rect.minY + y * height)
        }
        return Path { path in
            // Pommel and grip.
            path.addEllipse(in: CGRect(
                x: rect.midX - 0.16 * width, y: rect.minY, width: 0.32 * width, height: 0.32 * width))
            path.addRect(CGRect(x: rect.midX - 0.09 * width, y: rect.minY + 0.08 * height, width: 0.18 * width, height: 0.2 * height))
            // The guard, bent a little to the blade.
            path.addLines([
                point(0, 0.33), point(0.12, 0.26), point(0.88, 0.26), point(1, 0.33), point(0.6, 0.32), point(0.4, 0.32)
            ])
            path.closeSubpath()
            // The blade.
            path.addLines([
                point(0.32, 0.32), point(0.68, 0.32), point(0.64, 0.88), point(0.5, 1), point(0.36, 0.88)
            ])
            path.closeSubpath()
        }
    }
}

/// A banner on its pole: whole while it stands, and a broken pole once it has fallen.
struct BannerMark: Shape {
    let isStanding: Bool

    nonisolated func path(in rect: CGRect) -> Path {
        let (width, height) = (rect.width, rect.height)
        func point(_ x: Double, _ y: Double) -> CGPoint {
            CGPoint(x: rect.minX + x * width, y: rect.minY + y * height)
        }
        return Path { path in
            path.addRect(CGRect(
                x: rect.minX, y: rect.minY + (isStanding ? 0 : 0.6) * height, width: 0.13 * width,
                height: (isStanding ? 1 : 0.4) * height))
            if isStanding {
                // Two torn tails.
                path.addLines([
                    point(0.2, 0.06), point(1, 0.12), point(0.94, 0.68), point(0.72, 0.56), point(0.56, 0.78),
                    point(0.36, 0.58), point(0.2, 0.7)
                ])
                path.closeSubpath()
            } else {
                // The upper half lies beside it.
                path.addLines([
                    point(0.2, 0.92), point(0.95, 0.84), point(0.97, 0.9), point(0.22, 1)
                ])
                path.closeSubpath()
            }
        }
    }
}

/// The banners of a night, standing and fallen.
struct BannerRow: View {
    let standing: Int
    /// How many there were at the start.
    var count = 3
    var height: CGFloat = 18

    var body: some View {
        HStack(alignment: .bottom, spacing: height * 0.28) {
            ForEach(0..<max(count, standing), id: \.self) { index in
                BannerMark(isStanding: index < standing)
                    .fill(index < standing ? Theme.corona : Theme.ash)
                    .frame(width: height * 0.6, height: height)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("^[\(standing) banner](inflect: true) standing"))
    }
}
