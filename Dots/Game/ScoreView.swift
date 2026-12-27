import SwiftUI

/// Both scores in one row, and between them the target. Below, a light runs from each force
/// along one line, and the first to reach the middle wins.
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
    /// How many prisoners' souls bring the points. They hit the score one by one. The fallen
    /// send none: with 0 the points come with the ground.
    var souls = 1
    /// Who has just run out of time.
    var missed: Player?
    /// How many of the fallen each side holds.
    var held: [Player: Int] = [:]
    /// Who wins by points. The giant can only be ringed.
    var racing: Set<Player> = [.black, .red]
    /// Shows one side alone, for the edges of a wide screen. Nil shows both.
    var only: Player?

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
        Group {
            if let only {
                VStack(alignment: only == .black ? .leading : .trailing, spacing: 6) {
                    side(only)
                    if let target {
                        ScoreLine(player: only, run: lineRun(of: only), target: target)
                        goal(target, for: only)
                    }
                }
            } else {
                VStack(spacing: 5) {
                    HStack(spacing: 8) {
                        side(.black)
                        Spacer(minLength: 0)
                        if let target { goal(target, for: nil) }
                        Spacer(minLength: 0)
                        side(.red)
                    }
                    if let target {
                        HStack(spacing: 0) {
                            ScoreLine(player: .black, run: lineRun(of: .black), target: target)
                            ScoreLine(player: .red, run: lineRun(of: .red), target: target)
                        }
                        .overlay { passingLight }
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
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

    /// Points that don't lead to a win don't light the line.
    private func lineRun(of player: Player) -> ScoreRun { racing.contains(player) ? run(of: player) : ScoreRun(score: 0) }

    private func change(_ player: Player, from old: Int, to new: Int) {
        guard runs[player] != nil, old != new else {
            runs[player] = runs[player] ?? ScoreRun(score: new)
            return
        }
        // Without souls the points come with the floor.
        let hits = new < old || reduceMotion || souls == 0 ? [delay] : SoulFlight.hits(souls: souls).map { $0 + delay }
        runs[player] = ScoreRun(from: old, to: new, start: .now, hits: hits)
    }

    /// The score to reach, or whose next point wins. Arrows point to that side.
    private func goal(_ target: Int, for side: Player?) -> some View {
        let near = [Player.black, .red].filter {
            target > 1 && racing.contains($0) && scores[$0] == target - 1 && (side == nil || side == $0)
        }
        // It turns once the last soul has arrived.
        let souls = reduceMotion || souls == 0 ? 0 : SoulFlight.hits(souls: souls).last ?? 0
        return ZStack {
            if near.isEmpty {
                Text("First to \(target)")
                    .font(.ui(.footnote, weight: .medium))
                    .foregroundStyle(Theme.bone)
                    .lineLimit(1)
                    .fixedSize()
                    .transition(.opacity)
            } else {
                HStack(spacing: 5) {
                    if side == nil, near.contains(.black) { Image(systemName: "chevron.left") }
                    Text("1 to win")
                    if side == nil, near.contains(.red) { Image(systemName: "chevron.right") }
                }
                .font(.ui(.footnote, weight: .semibold))
                .foregroundStyle(near.count == 1 ? Heat.lit(Theme.color(for: near[0])) : Theme.bone)
                .lineLimit(1)
                .fixedSize()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    near.count == 1 ? Text("\(names[near[0]] ?? ""), 1 to win") : Text("Both sides, 1 to win"))
                .transition(.opacity)
            }
        }
        .shade()
        .environment(\.layoutDirection, .leftToRight)
        .animation(.easeOut(duration: 0.3).delay(near.isEmpty ? 0 : delay + souls), value: near)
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
        let mark = (isShort ? 28 : 38) * scale
        let fallen = held[player, default: 0]

        return HStack(spacing: limit == nil ? 10 : 16) {
            crest(of: player, size: mark, isLit: isLit)
                .environment(\.layoutDirection, .leftToRight)
                .background {
                    if isLit, let limit {
                        TurnTimerView(
                            clock: clock, limit: limit, color: Theme.color(for: player), diameter: mark + 12)
                    } else if missed == player {
                        TurnBreak(start: breaking, color: Theme.color(for: player), diameter: mark + 12)
                    }
                }
                .overlay(alignment: .bottom) {
                    if isLit, needsMoreThanColor {
                        Rectangle().fill(Theme.color(for: player)).frame(height: 2).offset(y: 5)
                    }
                }
                .padding(.horizontal, limit == nil ? 0 : 5)
            ScoreNumber(run: run(of: player), size: (isShort ? 36 : 48) * scale, light: Theme.color(for: player))
                .frame(height: (isShort ? 34 : 46) * scale)
                .opacity(isLit ? 1 : contrast == .increased ? 0.9 : 0.75)
                .scaleEffect(isLit ? 1 : 0.8, anchor: player == .black ? .leading : .trailing)
            if fallen > 0 {
                HStack(spacing: 3) {
                    ForEach(0..<fallen, id: \.self) { _ in
                        FallenMark()
                            .fill(Theme.color(for: player))
                            .frame(width: 9 * scale, height: 24 * scale)
                    }
                }
                .shadow(color: Theme.void, radius: 4)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.4).delay(delay), value: fallen)
        // Red's side is black's in a mirror.
        .environment(\.layoutDirection, player == .black ? .leftToRight : .rightToLeft)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(names[player] ?? "")
        .accessibilityValue(value(score, isLit: isLit, fallen: fallen))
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

    private func value(_ score: Int, isLit: Bool, fallen: Int) -> Text {
        let points = isLit ? Text("\(score), to move") : Text("\(score)")
        return fallen == 0 ? points : Text("\(points), holds \(fallen) of the fallen")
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
