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
    /// How many prisoners' souls bring the points. They hit the score one by one.
    var souls = 1
    /// Who has just run out of time.
    var missed: Player?

    @State private var runs: [Player: ScoreRun] = [:]
    @State private var passing: Passing?
    @State private var breaking: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.interfaceScale) private var scale
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityDifferentiateWithoutColor) private var needsMoreThanColor

    private var isShort: Bool { verticalSizeClass == .compact }

    /// The turn on its way to the other side.
    private struct Passing: Equatable {
        let player: Player
        let start: Date
    }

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
                    ScoreLine(player: .black, run: run(of: .black), target: target)
                    Text(target, format: .number)
                        .font(.display(25, relativeTo: .title2))
                        .foregroundStyle(Theme.bone)
                        .shade()
                        .accessibilityLabel("First to \(target)")
                    ScoreLine(player: .red, run: run(of: .red), target: target)
                }
                .overlay { passingLight }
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
        .onChange(of: scores, initial: true) { old, new in
            for player in [Player.black, .red] { change(player, from: old[player, default: 0], to: new[player, default: 0]) }
        }
        .onChange(of: current) { old, new in
            if let old, let new, old != new { passing = Passing(player: new, start: .now) }
        }
        .onChange(of: missed) { breaking = missed == nil ? nil : .now }
    }

    private func run(of player: Player) -> ScoreRun { runs[player] ?? ScoreRun(score: scores[player, default: 0]) }

    private func change(_ player: Player, from old: Int, to new: Int) {
        guard runs[player] != nil, old != new else {
            runs[player] = runs[player] ?? ScoreRun(score: new)
            return
        }
        // Without souls the points come with the floor.
        let hits = new < old || reduceMotion ? [delay] : SoulFlight.hits(souls: souls).map { $0 + delay }
        runs[player] = ScoreRun(from: old, to: new, start: .now, hits: hits)
    }

    /// Hands the light over along the line between the crests.
    private var passingLight: some View {
        Performed(start: reduceMotion ? nil : passing?.start, length: Beat.passingLight.end) { time in
            if let time, let passing {
                GeometryReader { proxy in
                    let share = Beat.passing(time)
                    let color = Theme.color(for: passing.player)
                    Capsule()
                        .fill(LinearGradient(
                            colors: [color.opacity(0), .white],
                            startPoint: passing.player == .red ? .leading : .trailing,
                            endPoint: passing.player == .red ? .trailing : .leading))
                        .frame(width: 54, height: 2.5)
                        .shadow(color: color, radius: 5)
                        .position(
                            x: proxy.size.width * (passing.player == .red ? share : 1 - share), y: proxy.size.height / 2)
                        .opacity(Beat.passingLight(time))
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func side(_ player: Player) -> some View {
        let isLit = current == player
        let score = scores[player, default: 0]
        let mark = (isShort ? 32 : 44) * scale

        return HStack(spacing: limit == nil ? 13 : 20) {
            crest(of: player, size: mark, isLit: isLit)
                .environment(\.layoutDirection, .leftToRight)
                .background {
                    if isLit, let limit {
                        TurnTimerView(
                            clock: clock, limit: limit, color: Theme.color(for: player), diameter: mark + 14)
                    } else if missed == player {
                        TurnBreak(start: breaking, color: Theme.color(for: player), diameter: mark + 14)
                    }
                }
                .padding(.horizontal, limit == nil ? 0 : 5)
            ScoreNumber(run: run(of: player), size: (isShort ? 40 : 58) * scale, light: Theme.color(for: player))
                .opacity(isLit ? 1 : contrast == .increased ? 0.9 : 0.75)
                .scaleEffect(isLit ? 1 : 0.8, anchor: player == .black ? .leading : .trailing)
        }
        // Red's side is black's in a mirror.
        .environment(\.layoutDirection, player == .black ? .leftToRight : .rightToLeft)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(names[player] ?? "")
        .accessibilityValue(isLit ? Text("\(score), to move") : Text("\(score)"))
    }

    /// Every soul that arrives makes it flare.
    private func crest(of player: Player, size: CGFloat, isLit: Bool) -> some View {
        let run = run(of: player)
        return Performed(start: run.start, length: run.length) { time in
            let since = run.to > run.from ? run.hit(at: time)?.since : nil
            let heat = since.map(Beat.hitLight.callAsFunction) ?? 0
            ForceMark(player: player, size: size, isLit: isLit || heat > 0.25)
                .scaleEffect(reduceMotion ? 1 : since.map(Beat.crestSize.callAsFunction) ?? 1)
                .brightness(0.22 * heat)
                .shadow(color: Theme.color(for: player).opacity(0.9 * heat), radius: 14)
        }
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

/// A score. Each soul strikes it like a stamp, the last one hardest. When points are lost,
/// the number sinks away and a smaller one comes up cold.
private struct ScoreNumber: View {
    let run: ScoreRun
    let size: CGFloat
    let light: Color

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDimFlashingLights) private var dimsFlashes

    var body: some View {
        Performed(start: run.start, length: run.length) { time in
            let hit = run.hit(at: time)
            let isGain = run.to > run.from
            let since = isGain ? hit?.since : nil
            let isLast = hit?.index == run.hits.count - 1
            let heat = (since.map(Beat.hitLight.callAsFunction) ?? 0) * (dimsFlashes ? 0.3 : 1)
            let loss = isGain ? nil : hit?.since
            Text(run.score(at: time), format: .number)
                .font(.display(size, relativeTo: .largeTitle))
                .monospacedDigit()
                .foregroundStyle(Theme.bone.mix(with: Heat.lit(light), by: heat))
                .shadow(color: Theme.void.opacity(0.8), radius: 6)
                .shadow(color: light.opacity(heat), radius: 14)
                .scaleEffect(reduceMotion ? 1 : since.map { isLast ? Beat.lastHitSize($0) : Beat.hitSize($0) } ?? 1)
                .offset(y: reduceMotion ? 0 : loss.map(Beat.lossDrop.callAsFunction) ?? 0)
                .opacity(loss.map(Beat.lossShown.callAsFunction) ?? 1)
                .overlay {
                    if let since, !reduceMotion {
                        Sparks(time: since, count: isLast ? 14 : 5, color: light, angles: 0...360, reach: isLast ? 62 : 40)
                    }
                }
        }
    }
}

/// One force's half of the line: a notch for each point, and its light so far.
private struct ScoreLine: View {
    let player: Player
    let run: ScoreRun
    let target: Int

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
            Performed(start: run.start, length: run.length) { time in
                let share = min(1, run.light(at: time) / Double(max(1, target)))
                let heat = run.to > run.from ? run.hit(at: time).map { Beat.hitLight($0.since) } ?? 0 : 0
                ZStack {
                    Rectangle()
                        .fill(color)
                        .frame(height: 2 + heat)
                    notches.fill(color)
                }
                .mask {
                    Rectangle().scaleEffect(x: share, anchor: isBlack ? .leading : .trailing)
                }
                .shadow(color: color.opacity(0.7), radius: 4 + 4 * heat)
                .overlay {
                    // Its end is white-hot where a soul has just gone in.
                    GeometryReader { proxy in
                        Circle()
                            .fill(.white)
                            .frame(width: 6, height: 6)
                            .shadow(color: color, radius: 6)
                            .position(
                                x: proxy.size.width * (isBlack ? share : 1 - share), y: proxy.size.height / 2)
                            .opacity(heat)
                    }
                }
            }
        }
        .frame(height: 5)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// One more point wins: light tears along the top edge of the screen from that side, and stays.
struct MatchPointEdge: View {
    /// Who needs one more point.
    let players: Set<Player>
    /// How long until their last point has arrived.
    let delay: Double

    @State private var starts: [Player: Date] = [:]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            ForEach([Player.black, .red], id: \.self) { player in
                if let start = starts[player] { edge(of: player, since: start) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .environment(\.layoutDirection, .leftToRight)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .animation(.easeOut(duration: 0.5), value: starts)
        .onChange(of: players, initial: true) { old, new in
            for player in [Player.black, .red] {
                if !new.contains(player) {
                    starts[player] = nil
                } else if starts[player] == nil {
                    // Already so when the match is opened, there is nothing to wait for.
                    starts[player] = old == new ? .distantPast : .now + delay
                }
            }
        }
    }

    private func edge(of player: Player, since start: Date) -> some View {
        Performed(start: start, length: Beat.edgeLight.end) { time in
            let reach = reduceMotion ? 1 : time.map(Beat.edgeReach.callAsFunction) ?? 1
            let light = time.map(Beat.edgeLight.callAsFunction) ?? 0.5
            // Both sides at once meet in the middle.
            let width = starts.count > 1 ? 0.5 : 1
            GeometryReader { proxy in
                ZStack(alignment: .top) {
                    LinearGradient(
                        colors: [Theme.color(for: player).opacity(0.34 * light), Theme.color(for: player).opacity(0)],
                        startPoint: .top, endPoint: .bottom)
                        .frame(height: 48)
                    Rectangle()
                        .fill(Theme.color(for: player).mix(with: Heat.lit(Theme.color(for: player)), by: light))
                        .frame(height: 2.5)
                        .shadow(color: Theme.color(for: player), radius: 8)
                        .opacity(min(1, 1.6 * light))
                }
                .mask(alignment: player == .black ? .leading : .trailing) {
                    LinearGradient(
                        stops: [.init(color: .black, location: 0.72), .init(color: .clear, location: 1)],
                        startPoint: player == .black ? .leading : .trailing,
                        endPoint: player == .black ? .trailing : .leading)
                        .frame(width: proxy.size.width * width * reach * 1.25)
                }
            }
        }
        .transition(.opacity)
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
