import SwiftUI

/// The banners of a night: those that stand, and the bare poles of those that fell.
struct Banners: View {
    let standing: Int
    let most: Int
    var height: CGFloat = 26

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(alignment: .bottom, spacing: height * 0.3) {
            ForEach(0..<most, id: \.self) { index in
                let stands = index < standing
                ZStack(alignment: .bottomLeading) {
                    Rectangle()
                        .fill(Theme.bronze)
                        .frame(width: 1.5, height: height)
                        .rotationEffect(.degrees(stands ? 0 : 62), anchor: .bottom)
                    BannerShape()
                        .fill(LinearGradient(
                            colors: [Theme.corona, Theme.bone.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                        .frame(width: height * 0.46, height: height * 0.62)
                        .offset(x: 1.5, y: -height * 0.36)
                        .opacity(stands ? 1 : 0)
                }
                .frame(width: height * 0.5, height: height, alignment: .bottomLeading)
                .opacity(stands ? 1 : 0.55)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.5), value: standing)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Banners")
        .accessibilityValue("\(standing) of \(most) stand")
    }
}

/// A cloth with a notch cut from its lower edge.
private nonisolated struct BannerShape: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: rect.origin)
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - rect.width * 0.4))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}
