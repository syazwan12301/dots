import Foundation

/// A value that changes over time: pairs of a time in seconds and the value then. It passes
/// smoothly through its keys and never swings beyond them, so an overshoot has to be a key.
nonisolated struct Curve: Sendable {
    private let times: [Double]
    private let values: [Double]
    private let slopes: [Double]

    init(_ keys: [Double]) {
        times = stride(from: 0, to: keys.count - 1, by: 2).map { keys[$0] }
        values = stride(from: 1, to: keys.count, by: 2).map { keys[$0] }
        let (times, values) = (times, values)
        let steps = times.indices.dropLast().map {
            (values[$0 + 1] - values[$0]) / max(0.0001, times[$0 + 1] - times[$0])
        }
        // Level at the ends and wherever it turns round.
        slopes = times.indices.map { index in
            guard index > 0, index < steps.count, steps[index - 1] * steps[index] > 0 else { return 0 }
            return 2 * steps[index - 1] * steps[index] / (steps[index - 1] + steps[index])
        }
    }

    /// When the last key is reached.
    var end: Double { times.last ?? 0 }

    func callAsFunction(_ time: Double) -> Double {
        guard let next = times.firstIndex(where: { $0 > time }) else { return values.last ?? 0 }
        guard next > 0 else { return values.first ?? 0 }
        let width = times[next] - times[next - 1]
        let x = (time - times[next - 1]) / width
        let (square, cube) = (x * x, x * x * x)
        return values[next - 1] * (2 * cube - 3 * square + 1)
            + slopes[next - 1] * width * (cube - 2 * square + x)
            + values[next] * (3 * square - 2 * cube)
            + slopes[next] * width * (cube - square)
    }
}

/// Everything the interface performs, in seconds from its beginning. A skill's blow is at
/// `BoardTiming.cast`, as on the board.
nonisolated enum Beat {
    // A seal is used: it draws in, strikes at 0.40, and cools to dark iron.
    static let strikeSize = Curve([0, 1, 0.1, 0.94, 0.34, 0.86, 0.40, 1.13, 0.47, 0.98, 0.58, 1])
    static let strikeHeat = Curve([0, 0.15, 0.3, 0.45, 0.38, 0.72, 0.40, 1, 0.45, 0.72, 0.75, 0.42, 1.5, 0])
    static let strikeFlash = Curve([0.36, 0, 0.40, 1, 0.44, 0.7, 0.62, 0])
    static let shockSize = Curve([0.40, 0.9, 0.46, 1.3, 0.58, 1.62, 0.85, 1.85])
    static let shockLight = Curve([0.39, 0, 0.40, 1, 0.5, 0.75, 0.85, 0])
    static let crackReach = Curve([0.40, 0, 0.45, 0.75, 0.6, 1])
    static let crackLight = Curve([0.39, 0, 0.40, 1, 0.46, 0.68, 0.75, 0.45, 1.15, 0])
    static let numberCut = Curve([0.62, 0, 0.9, 1])

    // A move goes by while a seal cools: its next notch is struck.
    static let tickSize = Curve([0, 1, 0.05, 1.16, 0.12, 0.97, 0.22, 1])
    static let tickHeat = Curve([0, 0, 0.04, 1, 0.2, 0.7, 0.7, 0])

    // A seal is ready again: heat fills it from below, then light runs once round the rim.
    static let fill = Curve([0, 0, 0.12, 0.25, 0.42, 1])
    static let fillHeat = Curve([0, 0.3, 0.42, 0.72, 0.55, 0.6, 1.1, 0])
    static let signCut = Curve([0.3, 0, 0.5, 1])
    static let glint = Curve([0.42, 0, 0.92, 1])
    static let glintLight = Curve([0.40, 0, 0.5, 1, 0.8, 1, 0.92, 0])

    // Chosen: the ring closes on the seal.
    static let chosenRing = Curve([0, 1.42, 0.13, 1.14, 0.19, 1.2, 0.26, 1.18])
    static let chosenHeat = Curve([0, 0, 0.14, 1])

    // The name of a skill, cut in metal and lit from within by the blow.
    static let plateShown = Curve([0, 0, 0.14, 1, 0.84, 1, 1.1, 0])
    static let plateLight = Curve([0, 0.1, 0.34, 0.3, 0.40, 1, 0.55, 0.85, 1.0, 0.1])
    static let plateSpread = Curve([0, 0.94, 0.34, 0.97, 0.40, 1.05, 0.5, 1.02, 1.1, 1.05])
    static let plateLine = Curve([0.02, 0, 0.3, 0.6, 0.40, 1, 0.9, 1, 1.1, 0.4])

    // A soul hits the score. Several strike 0.06 apart, and the last one hardest.
    static let hitSize = Curve([0, 1, 0.03, 1.15, 0.11, 0.98, 0.22, 1])
    static let lastHitSize = Curve([0, 1, 0.035, 1.3, 0.13, 0.96, 0.24, 1.02, 0.34, 1])
    static let hitLight = Curve([0, 0, 0.03, 1, 0.16, 0.65, 0.9, 0])
    static let crestSize = Curve([0, 1, 0.05, 1.18, 0.16, 0.99, 0.3, 1])
    // Points are lost: the number cracks loose, sinks, and the smaller one comes up cold.
    static let lossDrop = Curve([0, 0, 0.2, 9, 0.21, -7, 0.42, 0])
    static let lossShown = Curve([0, 1, 0.18, 0, 0.23, 0, 0.42, 1])

    // "+3" is struck into the ground, and leaves with the souls.
    static let gainSize = Curve([0, 1.55, 0.09, 0.95, 0.17, 1])
    static let gainShown = Curve([0, 0, 0.05, 1, 0.55, 1, 0.95, 0])
    static let gainRise = Curve([0, 0, 0.45, 2, 0.95, 30])

    // The turn passes: a spark runs along the line, and the other crest catches.
    static let passing = Curve([0, 0, 0.1, 0.3, 0.26, 1])
    static let passingLight = Curve([0, 0, 0.05, 1, 0.24, 1, 0.36, 0])

    // One point from winning: light tears along the top edge, then stays, quieter.
    static let edgeReach = Curve([0, 0, 0.12, 0.55, 0.45, 1])
    static let edgeLight = Curve([0, 0, 0.05, 1, 0.3, 0.6, 1.2, 0.4])

    // How the edges heat up in the last second of a turn, by the share of it that has passed. It only ever
    // rises: red that pulses can set off a seizure. The heartbeat is for the ear and the hand.
    static let hurryHeat = Curve([0, 0, 0.1, 0.35, 0.6, 0.6, 1, 1])
    // Time has run out: the ring breaks, and its pieces fall.
    static let breakFall = Curve([0, 0, 0.1, 2, 0.35, 12, 0.7, 40])
    static let breakSpread = Curve([0, 0, 0.08, 7, 0.3, 14, 0.7, 17])
    static let breakLight = Curve([0, 1, 0.12, 0.9, 0.7, 0])

    // A word is cut, as by a blade from the left.
    static let cut = Curve([0, 0, 0.03, 0.12, 0.16, 1])
    static let cutEdge = Curve([0, 0, 0.02, 1, 0.13, 1, 0.2, 0])
    static let cutHeat = Curve([0, 1, 0.24, 0.8, 0.95, 0])
    /// Between two words.
    static let cutGap = 0.17

    // A number counts up to its share of 1.
    static let count = Curve([0, 0, 0.15, 0.55, 0.5, 1])

    // Two names meet like blades.
    static let clash = Curve([0, 1, 0.16, 0.82, 0.38, 0, 0.44, 0.09, 0.62, 0])
    static let clashShown = Curve([0, 0, 0.2, 1])
    static let clashLight = Curve([0.37, 0, 0.38, 1, 0.46, 0.6, 0.85, 0])
    static let clashLine = Curve([0.37, 0, 0.42, 1.5, 0.6, 1])
    static let clashTime = 0.38
}

/// How fast a battle goes on between two moves. The player sets it.
nonisolated enum BattleSpeed: String, CaseIterable, Identifiable, Sendable {
    case full, swift

    var id: Self { self }
}

/// The result comes in while the ground still breaks: the words, the scores and the buttons,
/// all within 1.2 s of the ring closing.
nonisolated enum ResultBeat {
    /// From the blow until the result begins.
    static let pause = 0.3
    /// The same when nothing was captured, from the last move.
    static let quietPause = 0.7
    static let scores = 0.1
    static let line = 0.25
    static let buttons = 0.35
    /// How long a new button ignores fingers that were still busy with the board.
    static let guarded = 0.25
}

/// How long the interface holds back so that it answers the board.
nonisolated enum SoulFlight {
    /// From the moment a ring closes until its first soul leaves, as in `BoardStage`.
    static let start = 0.15
    static let gap = 0.06
    /// How long the effects `soul-vigil` and `soul-brood` fly.
    static let time = 0.7

    /// After the ring closes, when each of the souls hits the score. At most eight fly.
    static func hits(souls: Int) -> [Double] {
        (0..<min(max(souls, 1), 8)).map { start + time + gap * Double($0) }
    }

    /// What the score says after each hit, so that the last one completes it.
    static func steps(from old: Int, to new: Int, hits: Int) -> [Int] {
        (1...max(1, hits)).map { old + (new - old) * $0 / max(1, hits) }
    }
}

/// One change of a score, from the first soul's hit to the last light.
nonisolated struct ScoreRun: Equatable {
    let from: Int
    let to: Int
    /// Nil when nothing has changed yet.
    let start: Date?
    /// Seconds from the start.
    let hits: [Double]

    init(score: Int) {
        self.init(from: score, to: score, start: nil, hits: [0])
    }

    init(from: Int, to: Int, start: Date?, hits: [Double]) {
        self.from = from
        self.to = to
        self.start = start
        self.hits = hits
    }

    var length: Double { (hits.last ?? 0) + 0.9 }

    /// The latest hit, and the seconds since then.
    func hit(at time: Double?) -> (index: Int, since: Double)? {
        guard let time, let index = hits.lastIndex(where: { $0 <= time }) else { return nil }
        return (index, time - hits[index])
    }

    /// What the score says at a time, counted up by the hits.
    func score(at time: Double?) -> Int {
        guard let time else { return to }
        guard let hit = hit(at: time) else { return from }
        if to < from { return hit.since < 0.205 ? from : to }
        return SoulFlight.steps(from: from, to: to, hits: hits.count)[hit.index]
    }

    /// The same without steps, for the line.
    func light(at time: Double?) -> Double {
        guard let time else { return Double(to) }
        guard let hit = hit(at: time) else { return Double(from) }
        let steps = SoulFlight.steps(from: from, to: to, hits: hits.count)
        let old = Double(hit.index == 0 ? from : steps[hit.index - 1])
        let share = min(1, hit.since / (to < from ? 0.42 : 0.16))
        return old + (Double(steps[hit.index]) - old) * (1 - (1 - share) * (1 - share) * (1 - share))
    }
}
