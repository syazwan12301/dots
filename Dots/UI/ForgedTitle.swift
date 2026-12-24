import SwiftUI

/// The game's name. Once per launch it is forged: light runs round the ring in "Vigil", the
/// letters catch it from there outwards, and the two eyes in "Brood" open last.
struct ForgedTitle: View {
    /// When the forging begins, or nil if the name simply stands there.
    let start: Date?

    var body: some View {
        Performed(start: start, length: MenuBeat.titleLength) { time in
            // The name keeps its place in the layout, whatever is drawn of it.
            Image("Logo")
                .resizable()
                .scaledToFit()
                .mask {
                    if let time { Forging(time: time, part: .metal) } else { Rectangle() }
                }
                .overlay {
                    if let time {
                        // Fresh from the fire: the same letters, glowing.
                        Image("Logo")
                            .renderingMode(.template)
                            .resizable()
                            .scaledToFit()
                            .foregroundStyle(Heat.color(MenuBeat.lettersHeat(time), cold: Theme.ember))
                            .mask { Forging(time: time, part: .metal) }
                            .shadow(color: Theme.ember, radius: 8)
                            .opacity(MenuBeat.lettersHeat(time))
                        Forging(time: time, part: .light)
                            .padding(-Forging.room)
                            .blendMode(.plusLighter)
                    }
                }
        }
        .accessibilityElement()
        .accessibilityLabel("Vigil and Brood")
        .accessibilityAddTraits(.isHeader)
    }
}

/// What is there of the name at one moment, or the light on it.
private struct Forging: View {
    enum Part { case metal, light }

    /// How far the light reaches past the letters.
    static let room: CGFloat = 60

    let time: Double
    let part: Part

    // Measured in `logo.svg`, whose view box starts at (-4, 18).
    private static let width = 1192.68
    private static let ring = CGPoint(x: 228.3, y: 132)
    private static let ringRadius = 48.0
    private static let eyes = [CGPoint(x: 877.2, y: 133), CGPoint(x: 1003.2, y: 133)]
    private static let eyeSize = CGSize(width: 20, height: 54)

    var body: some View {
        Canvas { context, size in
            var context = context
            if part == .light {
                context.translateBy(x: Self.room, y: Self.room)
                context.scaleBy(x: (size.width - 2 * Self.room) / Self.width, y: (size.width - 2 * Self.room) / Self.width)
                drawLight(in: context)
            } else {
                context.scaleBy(x: size.width / Self.width, y: size.width / Self.width)
                drawMetal(in: context)
            }
        }
        .allowsHitTesting(false)
    }

    /// The ring as far as the light has run. It starts and ends at the stem of the g.
    private func run(to share: Double) -> Path {
        Path { path in
            path.addArc(
                center: Self.ring, radius: Self.ringRadius, startAngle: .zero, endAngle: .degrees(360 * share),
                clockwise: false)
        }
    }

    private func drawMetal(in context: GraphicsContext) {
        context.stroke(run(to: MenuBeat.ringRun(time)), with: .color(.black), lineWidth: 22)
        let reach = MenuBeat.lettersReach(time)
        guard reach > 0 else { return }
        let far = 1240 * reach
        context.drawLayer { layer in
            layer.fill(
                Path(CGRect(x: -10, y: -10, width: Self.width + 20, height: 270)),
                with: .radialGradient(
                    Gradient(stops: [.init(color: .black, location: 0.8), .init(color: .clear, location: 1)]),
                    center: Self.ring, startRadius: 0, endRadius: far))
            // Lids over the eyes.
            layer.blendMode = .destinationOut
            let lid = Self.eyeSize.height / 2 * (1 - MenuBeat.eyesOpen(time))
            for eye in Self.eyes {
                let left = eye.x - Self.eyeSize.width / 2
                let (top, bottom) = (eye.y - Self.eyeSize.height / 2, eye.y + Self.eyeSize.height / 2)
                layer.fill(Path(CGRect(x: left, y: top, width: Self.eyeSize.width, height: lid)), with: .color(.black))
                layer.fill(
                    Path(CGRect(x: left, y: bottom - lid, width: Self.eyeSize.width, height: lid)), with: .color(.black))
            }
        }
    }

    private func drawLight(in context: GraphicsContext) {
        let spark = MenuBeat.ringSpark(time)
        if spark > 0 {
            let share = MenuBeat.ringRun(time)
            context.stroke(run(to: share), with: .color(Theme.corona.opacity(0.5 * spark)), lineWidth: 9)
            let head = CGPoint(
                x: Self.ring.x + Self.ringRadius * cos(2 * .pi * share), y: Self.ring.y + Self.ringRadius * sin(2 * .pi * share))
            glow(at: head, radius: 62, color: Theme.corona, light: spark, in: context)
            glow(at: head, radius: 20, color: .white, light: spark, in: context)
        }
        glow(at: Self.ring, radius: 230, color: Theme.corona, light: 0.75 * MenuBeat.ringFlash(time), in: context)
        for eye in Self.eyes {
            glow(at: eye, radius: 130, color: Theme.ember, light: MenuBeat.eyesLight(time), in: context)
        }
    }

    private func glow(at center: CGPoint, radius: Double, color: Color, light: Double, in context: GraphicsContext) {
        guard light > 0 else { return }
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius)),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: color.opacity(light), location: 0), .init(color: color.opacity(0.3 * light), location: 0.35),
                    .init(color: color.opacity(0), location: 1)
                ]),
                center: center, startRadius: 0, endRadius: radius))
    }
}

/// The words below the name wait for it, and then follow one after another.
private struct FollowsTitle: ViewModifier {
    let start: Date?
    let order: Int

    func body(content: Content) -> some View {
        let delay = MenuBeat.wordsStart + MenuBeat.wordGap * Double(order)
        Performed(start: start, length: delay + MenuBeat.word.end) { time in
            let share = time.map { MenuBeat.word($0 - delay) } ?? 1
            content
                .opacity(share)
                .offset(y: 10 * (1 - share))
        }
    }
}

extension View {
    func followsTitle(_ order: Int, from start: Date?) -> some View {
        modifier(FollowsTitle(start: start, order: order))
    }
}
