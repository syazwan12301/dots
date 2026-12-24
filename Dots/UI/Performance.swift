import SwiftUI

/// Lets something in a list arrive a moment after what stands above it. It can be touched
/// from the start.
private struct Arrival: ViewModifier {
    let order: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHere = false

    func body(content: Content) -> some View {
        content
            .opacity(isHere ? 1 : 0)
            .offset(y: isHere || reduceMotion ? 0 : 12)
            .onAppear {
                withAnimation(.timingCurve(0.05, 0.7, 0.1, 1, duration: 0.3).delay(0.04 * Double(min(order, 6)))) {
                    isHere = true
                }
            }
    }
}

extension View {
    func arrives(_ order: Int) -> some View { modifier(Arrival(order: order)) }
}

/// Draws something for as long as it moves. It gets the seconds since `start`, or nil when
/// there is nothing to perform, and then costs nothing.
struct Performed<Content: View>: View {
    let start: Date?
    let length: Double
    @ViewBuilder let content: (Double?) -> Content

    @State private var finished: Date?

    var body: some View {
        let isOver = start == nil || finished == start
        TimelineView(.animation(paused: isOver)) { timeline in
            content(isOver ? nil : start.map { min(max(0, timeline.date.timeIntervalSince($0)), length) })
        }
        .task(id: start) {
            guard let start, finished != start else { return }
            try? await Task.sleep(for: .seconds(max(0, length - Date.now.timeIntervalSince(start)) + 0.05))
            if !Task.isCancelled { finished = start }
        }
    }
}

/// How metal looks while it cools from white through corona and ember to its own colour.
enum Heat {
    private static let gold = Color(red: 1, green: 0.667, blue: 0.333)

    /// A force's light at its brightest. White alone would turn ember pink.
    static func lit(_ force: Color) -> Color {
        force.mix(with: Color(red: 1, green: 0.93, blue: 0.72), by: 0.65)
    }

    static func color(_ heat: Double, cold: Color) -> Color {
        let heat = min(max(heat, 0), 1)
        if heat > 0.7 { return Theme.corona.mix(with: .white, by: (heat - 0.7) / 0.3) }
        // By way of gold: ember mixed straight into corona would be pink.
        if heat > 0.55 { return gold.mix(with: Theme.corona, by: (heat - 0.55) / 0.15) }
        if heat > 0.35 { return Theme.ember.mix(with: gold, by: (heat - 0.35) / 0.2) }
        return cold.mix(with: Theme.ember, by: heat / 0.35)
    }
}

/// Jagged cracks that run outwards from a circle, the same ones every time.
nonisolated struct Cracks: Shape {
    let count: Int
    /// Where they begin, in shares of half the width, and how far they get beyond it.
    let from: Double
    let to: Double
    /// How far they have run, from 0 to 1.
    var reach: Double

    func path(in rect: CGRect) -> Path {
        Path { path in
            guard reach > 0 else { return }
            let radius = min(rect.width, rect.height) / 2
            for index in 0..<count {
                // Uneven, or it would look like a sun.
                let angle = (Double(index) + 0.34 * sin(Double(index) * 5.1 + 1)) / Double(count) * 2 * .pi - 0.6
                let length = (to - from) * (0.62 + 0.38 * abs(sin(Double(index) * 2.7 + 0.4))) * reach
                for step in 0...3 {
                    let share = Double(step) / 3
                    let side = step == 0 ? 0 : 0.1 * sin(Double(index * 7 + step * 4))
                    let point = CGPoint(
                        x: rect.midX + cos(angle + side) * radius * (from + length * share),
                        y: rect.midY + sin(angle + side) * radius * (from + length * share))
                    if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                }
            }
        }
    }
}

/// Sparks struck off metal: they leave fast, brake and fall. The same ones every time.
struct Sparks: View {
    /// Seconds since the blow.
    let time: Double
    let count: Int
    let color: Color
    /// Where they fly, in degrees, clockwise from the right.
    let angles: ClosedRange<Double>
    /// How far the fastest ones get, in points.
    let reach: Double

    static let life = 0.5

    var body: some View {
        Canvas { context, size in
            guard time > 0, time < Self.life else { return }
            for index in 0..<count {
                let chance = { (salt: Double) in abs(sin(Double(index) * 12.9 + salt) * 43_758.5).truncatingRemainder(dividingBy: 1) }
                let life = Self.life * (0.5 + 0.5 * chance(1))
                guard time < life else { continue }
                let angle = (angles.lowerBound + (angles.upperBound - angles.lowerBound) * chance(2)) * .pi / 180
                // Most stay close, and a few get far.
                let far = reach * (0.18 + 0.82 * chance(3) * chance(5))
                let place = { (time: Double) in
                    let way = far * (1 - exp(-8 * max(0, time)))
                    return CGPoint(
                        x: size.width / 2 + cos(angle) * way,
                        y: size.height / 2 + sin(angle) * way + 190 * time * time)
                }
                var streak = Path()
                streak.move(to: place(time - 0.012 - 0.03 * chance(6)))
                streak.addLine(to: place(time))
                let rest = 1 - time / life
                context.stroke(
                    streak, with: .color((rest > 0.7 ? Color.white : color).opacity(min(1, rest * 1.6))),
                    style: StrokeStyle(lineWidth: 0.8 + 1.1 * chance(4), lineCap: .round))
            }
        }
        // Room to fly in, whatever it is laid over.
        .frame(width: reach * 2.2, height: reach * 2.2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Words cut into the dark one after another. The edge of the cut glows, and the letters
/// cool from corona to bone.
struct CutText: View {
    let words: [String]
    let font: Font
    let start: Date?
    /// How long to wait before the first word.
    var delay = 0.0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static func length(words: Int) -> Double { Beat.cutGap * Double(max(0, words - 1)) + Beat.cutHeat.end }

    var body: some View {
        Performed(start: start, length: delay + Self.length(words: words.count)) { time in
            CutLine(spacing: 0.27) {
                ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                    cut(word, at: time.map { $0 - delay - Beat.cutGap * Double(index) })
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words.joined(separator: " "))
    }

    private func cut(_ word: String, at time: Double?) -> some View {
        let reach = time.map(Beat.cut.callAsFunction) ?? 1
        let isWiped = !reduceMotion && time != nil
        return Text(word)
            .font(font)
            .foregroundStyle(Theme.bone.mix(with: Theme.corona, by: time.map(Beat.cutHeat.callAsFunction) ?? 0))
            .lineLimit(1)
            .opacity(reduceMotion ? reach : 1)
            .mask {
                GeometryReader { proxy in
                    // Room for shadows and for letters that lean out of their box.
                    Rectangle()
                        .frame(width: isWiped ? (proxy.size.width + 24) * reach : proxy.size.width + 24)
                        .offset(x: -12)
                        .padding(.vertical, -12)
                }
            }
            .overlay {
                if isWiped, let time {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(.white)
                            .frame(width: 1.5, height: proxy.size.height * 0.78)
                            .shadow(color: Theme.corona, radius: 5)
                            .rotationEffect(.degrees(12))
                            .position(x: (proxy.size.width + 12) * reach, y: proxy.size.height / 2)
                            .opacity(Beat.cutEdge(time))
                    }
                    .accessibilityHidden(true)
                }
            }
    }
}

/// Sets words on centred lines with a word space between them, as `Text` would.
struct CutLine: Layout {
    /// In shares of a line's height.
    let spacing: CGFloat

    /// Which words stand on each line. The space given back can be a hair narrower than what was
    /// asked for, once rounded to pixels, and that must not push a word to the next line.
    func lines(for width: CGFloat, of sizes: [CGSize]) -> [[Int]] {
        var lines: [[Int]] = []
        var x: CGFloat = 0
        for (index, size) in sizes.enumerated() {
            let gap = size.height * spacing
            if let last = lines.indices.last, x + gap + size.width <= width + 1 {
                lines[last].append(index)
                x += gap + size.width
            } else {
                lines.append([index])
                x = size.width
            }
        }
        return lines
    }

    private func width(of line: [Int], sizes: [CGSize]) -> CGFloat {
        line.reduce(0) { $0 + sizes[$1].width } + CGFloat(line.count - 1) * (sizes.first?.height ?? 0) * spacing
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let lines = lines(for: proposal.width ?? .infinity, of: sizes)
        return CGSize(
            width: lines.map { width(of: $0, sizes: sizes) }.max() ?? 0,
            height: CGFloat(lines.count) * (sizes.map(\.height).max() ?? 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let height = sizes.map(\.height).max() ?? 0
        // One word wider than the space shrinks with it.
        for (row, line) in lines(for: bounds.width, of: sizes).enumerated() {
            var x = bounds.midX - width(of: line, sizes: sizes) / 2
            for index in line {
                subviews[index].place(
                    at: CGPoint(x: max(bounds.minX, x), y: bounds.minY + CGFloat(row) * height + height / 2), anchor: .leading,
                    proposal: ProposedViewSize(width: min(sizes[index].width, bounds.width), height: height))
                x += sizes[index].width + height * spacing
            }
        }
    }
}
