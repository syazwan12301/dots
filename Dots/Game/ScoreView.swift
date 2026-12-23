import SwiftUI

/// Both scores, and between them the target: a light runs from each force along one line,
/// and the first to reach the number in the middle wins.
struct ScoreView: View {
    /// Nil hides the line and the number on it.
    let target: Int?
    let scores: [Player: Int]
    let names: [Player: String]
    /// The side to move, or nil when nobody is.
    let current: Player?
    var clock: TurnClock?
    /// How long a turn lasts in Frenzy.
    var limit: Duration?
    /// How long after a capture its points arrive, so they land with the floor.
    var delay = 0.0

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.interfaceScale) private var scale
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var needsMoreThanColor

    private var isShort: Bool { verticalSizeClass == .compact }

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                side(.black)
                Spacer(minLength: 8)
                side(.red)
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            if let target {
                HStack(spacing: 18) {
                    ScoreLine(player: .black, score: scores[.black, default: 0], target: target, delay: delay)
                    Text(target, format: .number)
                        .font(.display(25, relativeTo: .title2))
                        .foregroundStyle(Theme.bone)
                        .shadow(color: Theme.void, radius: 4)
                        .accessibilityLabel("First to \(target)")
                    ScoreLine(player: .red, score: scores[.red, default: 0], target: target, delay: delay)
                }
                .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            }
            HStack {
                name(of: .black)
                Spacer(minLength: 8)
                name(of: .red)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .accessibilityHidden(true)
        }
        .animation(.easeOut(duration: 0.3), value: current)
    }

    private func side(_ player: Player) -> some View {
        let isLit = current == player
        let score = scores[player, default: 0]
        let mark = (isShort ? 32 : 44) * scale

        return HStack(spacing: limit == nil ? 13 : 20) {
            ForceMark(player: player, size: mark, isLit: isLit)
                .environment(\.layoutDirection, .leftToRight)
                .background {
                    if isLit, let limit {
                        TurnTimerView(
                            clock: clock, limit: limit, color: Theme.color(for: player), diameter: mark + 14)
                    }
                }
                .padding(.horizontal, limit == nil ? 0 : 5)
            ScoreNumber(score: score, size: (isShort ? 40 : 58) * scale, light: Theme.color(for: player), delay: delay)
                .opacity(isLit ? 1 : contrast == .increased ? 0.9 : 0.75)
                .scaleEffect(isLit ? 1 : 0.8, anchor: player == .black ? .leading : .trailing)
        }
        // Red's side is black's in a mirror.
        .environment(\.layoutDirection, player == .black ? .leftToRight : .rightToLeft)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(names[player] ?? "")
        .accessibilityValue(isLit ? Text("\(score), to move") : Text("\(score)"))
    }

    private func name(of player: Player) -> some View {
        let isLit = current == player
        return HStack(spacing: 8) {
            Text(names[player] ?? "")
                .lineLimit(1)
            if isLit, limit != nil, let clock {
                TimelineView(.animation(paused: clock.end == nil)) { _ in
                    Text(
                        clock.timeLeft / .seconds(1),
                        format: .number.precision(.fractionLength(1)))
                        .monospacedDigit()
                }
            }
        }
        .font(.ui(.footnote, weight: .medium))
        .boneText(isLit ? 1 : 0.85)
        .shade()
        .overlay(alignment: .bottomLeading) {
            if isLit, needsMoreThanColor {
                Rectangle()
                    .fill(Theme.bone)
                    .frame(width: 24, height: 3)
                    .offset(y: 6)
            }
        }
        .environment(\.layoutDirection, player == .black ? .leftToRight : .rightToLeft)
    }
}

/// A score that lands with weight when it grows: it falls onto its place, and the force's
/// light flares and dies away.
private struct ScoreNumber: View {
    let score: Int
    let size: CGFloat
    let light: Color
    let delay: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDimFlashingLights) private var dimsFlashes
    @State private var shown: Int
    @State private var landings = 0

    init(score: Int, size: CGFloat, light: Color, delay: Double) {
        self.score = score
        self.size = size
        self.light = light
        self.delay = delay
        _shown = State(initialValue: score)
    }

    private nonisolated struct Landing: Sendable {
        var scale = 1.0
        var blur = 0.0
        var glow = 0.0
    }

    var body: some View {
        Text(shown, format: .number)
            .font(.display(size, relativeTo: .largeTitle))
            .monospacedDigit()
            .foregroundStyle(Theme.bone)
            .shadow(color: Theme.void.opacity(0.8), radius: 6)
            .keyframeAnimator(initialValue: Landing(), trigger: landings) { [light, reduceMotion, dimsFlashes] number, landing in
                number
                    .scaleEffect(reduceMotion ? 1 : landing.scale)
                    .blur(radius: reduceMotion ? 0 : landing.blur)
                    .shadow(color: light.opacity(dimsFlashes ? 0 : landing.glow), radius: 12)
            } keyframes: { _ in
                KeyframeTrack(\.scale) {
                    MoveKeyframe(1.6)
                    LinearKeyframe(1, duration: 0.2, timingCurve: .easeIn)
                }
                KeyframeTrack(\.blur) {
                    MoveKeyframe(5)
                    LinearKeyframe(0, duration: 0.2)
                }
                KeyframeTrack(\.glow) {
                    LinearKeyframe(0, duration: 0.18)
                    LinearKeyframe(1, duration: 0.03)
                    LinearKeyframe(0, duration: 1.1, timingCurve: .easeOut)
                }
            }
            .task(id: score) {
                guard score != shown else { return }
                if score > shown {
                    try? await Task.sleep(for: .seconds(delay))
                    guard !Task.isCancelled else { return }
                    landings += 1
                }
                shown = score
            }
    }
}

/// One force's half of the line: a notch for each point, and its light so far.
private struct ScoreLine: View {
    let player: Player
    let score: Int
    let target: Int
    let delay: Double

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let isBlack = player == .black
        let color = Theme.color(for: player)
        // Any closer together, the notches would blur into a bar.
        let notches = ScoreNotches(count: target <= 25 ? target : 1)

        ZStack {
            Rectangle()
                .fill(Theme.bronze.opacity(contrast == .increased ? 1 : 0.75))
                .frame(height: contrast == .increased ? 2 : 1)
            notches.fill(Theme.bronze)
            ZStack {
                Rectangle()
                    .fill(color)
                    .frame(height: 2)
                notches.fill(color)
            }
            .mask {
                Rectangle()
                    .scaleEffect(x: min(1, CGFloat(score) / CGFloat(max(1, target))), anchor: isBlack ? .leading : .trailing)
            }
            .shadow(color: color.opacity(0.7), radius: 4)
            .animation(.easeOut(duration: 0.6).delay(delay), value: score)
        }
        .frame(height: 5)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// Upright cuts that divide a line into equal parts.
private nonisolated struct ScoreNotches: Shape {
    let count: Int

    func path(in rect: CGRect) -> Path {
        Path { path in
            for notch in 1..<max(2, count) where count > 1 {
                let x = rect.minX + rect.width * CGFloat(notch) / CGFloat(count)
                path.addRect(CGRect(x: x - 0.5, y: rect.minY, width: 1, height: rect.height))
            }
        }
    }
}
