/// Everything needed to play a match again: what was agreed, then each action in order.
///
/// Replaying the actions on a new `Board` gives exactly the board they came from.
nonisolated struct MatchRecord: Equatable, Sendable {
    enum Action: Equatable, Sendable {
        case place(Point)
        case use(Skill, at: Point?)
        case missTurn
    }

    /// Raise this when the saved form changes, or when a rule change would make old
    /// actions play out differently. Records with another number aren't opened.
    static let version = 2

    let options: MatchOptions
    var actions: [Action] = []
    /// How many turns have been taken back. A battle of the Night allows one.
    var undos = 0

    init(options: MatchOptions) {
        self.options = options
    }

    /// The board before the first action.
    var start: Board { options.board }

    /// The board after the last action, or nil if one of them breaks the rules.
    func board() -> Board? {
        var board = start
        for action in actions where !board.apply(action) { return nil }
        return board
    }
}

nonisolated extension Board {
    /// Returns false if the action is illegal.
    mutating func apply(_ action: MatchRecord.Action) -> Bool {
        switch action {
        case .place(let point): return place(at: point)
        case .use(let skill, let target): return use(skill, at: target)
        case .missTurn:
            guard !isFinished else { return false }
            pass()
            return true
        }
    }
}

// MARK: - Saving

/// The actions are saved as one line of text, which is far smaller than a list of
/// objects: `3,-4` places a fighter, `devour@3,-4` and `clone` use a skill, and `-` is a
/// missed turn.
nonisolated extension MatchRecord: Codable {
    private enum CodingKeys: String, CodingKey {
        case version, opponent, level, target, first, skills, redSkills, turnLimit, trial, actions, undos
        case field, oaths, redOaths, cooldowns, opening, encounter, night, banners, mostBanners, ownFallen
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)

        func check(_ isValid: Bool, _ key: CodingKeys) throws {
            guard isValid else {
                throw DecodingError.dataCorruptedError(
                    forKey: key, in: values, debugDescription: "Not a value this version knows")
            }
        }
        func value<Value>(_ key: CodingKeys, _ parse: (String) -> Value?) throws -> Value {
            guard let value = parse(try values.decode(String.self, forKey: key)) else {
                throw DecodingError.dataCorruptedError(
                    forKey: key, in: values, debugDescription: "Not a value this version knows")
            }
            return value
        }

        try check(try values.decode(Int.self, forKey: .version) == Self.version, .version)

        var options = MatchOptions()
        options.opponent = try value(.opponent, MatchOptions.Opponent.init(rawValue:))
        options.level = try value(.level, ComputerPlayer.Level.init(rawValue:))
        options.target = try values.decode(Int.self, forKey: .target)
        try check(options.target > 0, .target)
        options.first = try value(.first, Player.init(rawValue:))
        options.skills = try value(.skills, Self.skills(from:))
        if values.contains(.redSkills) {
            options.redSkills = try value(.redSkills, Self.skills(from:))
        }
        if let limit = try values.decodeIfPresent(Int.self, forKey: .turnLimit) {
            try check((1...3_600_000).contains(limit), .turnLimit)
            options.turnLimit = .milliseconds(limit)
        }
        if let id = try values.decodeIfPresent(Int.self, forKey: .trial) {
            options.trial = Trial.all.first { $0.id == id }
            try check(options.trial != nil, .trial)
        }
        options.field = try value(.field, Field.Place.init(rawValue:))
        options.oaths = try values.decodeIfPresent(Set<Oath>.self, forKey: .oaths) ?? []
        options.redOaths = try values.decodeIfPresent(Set<Oath>.self, forKey: .redOaths) ?? []
        if let saved = try values.decodeIfPresent([String: Int].self, forKey: .cooldowns) {
            let cooldowns = saved.compactMap { name, left in Skill(rawValue: name).map { ($0, left) } }
            try check(cooldowns.count == saved.count && cooldowns.allSatisfy { (0...$0.cooldown).contains($1) }, .cooldowns)
            options.cooldowns = Dictionary(uniqueKeysWithValues: cooldowns)
        }
        if values.contains(.opening) {
            options.opening = try value(.opening, Self.opening(from:))
            let field = Field.named(options.field)
            let isOnField = options.opening.keys.allSatisfy { field.contains($0) && !field.fallen.contains($0) }
            try check(isOnField, .opening)
        }
        options.encounter = try value(.encounter, Encounter.init(rawValue:))
        options.night = try values.decodeIfPresent(Bool.self, forKey: .night) ?? false
        options.banners = try values.decodeIfPresent(Int.self, forKey: .banners) ?? 0
        options.mostBanners = try values.decodeIfPresent(Int.self, forKey: .mostBanners) ?? 0
        options.ownFallen = try values.decodeIfPresent(Bool.self, forKey: .ownFallen) ?? false
        self.options = options
        undos = try values.decodeIfPresent(Int.self, forKey: .undos) ?? 0
        actions = try value(.actions) { text in
            let words = text.split(separator: " ")
            let actions = words.compactMap(Action.init(code:))
            return actions.count == words.count ? actions : nil
        }
    }

    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(Self.version, forKey: .version)
        try values.encode(options.opponent.rawValue, forKey: .opponent)
        try values.encode(options.level.rawValue, forKey: .level)
        try values.encode(options.target, forKey: .target)
        try values.encode(options.first.rawValue, forKey: .first)
        try values.encode(Self.text(for: options.skills), forKey: .skills)
        try values.encodeIfPresent(options.redSkills.map(Self.text(for:)), forKey: .redSkills)
        try values.encodeIfPresent(options.turnLimit.map { Int($0 / .milliseconds(1)) }, forKey: .turnLimit)
        try values.encodeIfPresent(options.trial?.id, forKey: .trial)
        try values.encode(options.field.rawValue, forKey: .field)
        if !options.oaths.isEmpty { try values.encode(options.oaths, forKey: .oaths) }
        if !options.redOaths.isEmpty { try values.encode(options.redOaths, forKey: .redOaths) }
        if let cooldowns = options.cooldowns {
            let saved = cooldowns.map { ($0.key.rawValue, $0.value) }
            try values.encode(Dictionary(uniqueKeysWithValues: saved), forKey: .cooldowns)
        }
        if !options.opening.isEmpty { try values.encode(Self.text(for: options.opening), forKey: .opening) }
        try values.encode(options.encounter.rawValue, forKey: .encounter)
        if options.night {
            try values.encode(true, forKey: .night)
            try values.encode(options.banners, forKey: .banners)
            try values.encode(options.mostBanners, forKey: .mostBanners)
            try values.encode(options.ownFallen, forKey: .ownFallen)
        }
        if undos > 0 { try values.encode(undos, forKey: .undos) }
        try values.encode(actions.map(\.code).joined(separator: " "), forKey: .actions)
    }

    private static func text(for skills: [Skill]) -> String {
        skills.map(\.rawValue).joined(separator: ",")
    }

    private static func skills(from text: String) -> [Skill]? {
        let words = text.split(separator: ",")
        let skills = words.compactMap { Skill(rawValue: String($0)) }
        return skills.count == words.count ? skills : nil
    }

    /// `red@3,-4 black@0,1`
    private static func text(for opening: [Point: Player]) -> String {
        opening.sorted { $0.key < $1.key }.map { "\($0.value.rawValue)@\($0.key.code)" }.joined(separator: " ")
    }

    private static func opening(from text: String) -> [Point: Player]? {
        var opening: [Point: Player] = [:]
        for word in text.split(separator: " ") {
            let parts = word.split(separator: "@", maxSplits: 1)
            guard parts.count == 2, let player = Player(rawValue: String(parts[0])),
                  let point = Point(code: parts[1]) else { return nil }
            opening[point] = player
        }
        return opening
    }
}

nonisolated extension Player: RawRepresentable, Codable {
    init?(rawValue: String) {
        switch rawValue {
        case "black": self = .black
        case "red": self = .red
        default: return nil
        }
    }

    var rawValue: String {
        switch self {
        case .black: "black"
        case .red: "red"
        }
    }
}

nonisolated extension MatchRecord.Action {
    fileprivate init?(code: Substring) {
        if code == "-" {
            self = .missTurn
        } else if let point = Point(code: code) {
            self = .place(point)
        } else {
            let parts = code.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false)
            guard let name = parts.first, let skill = Skill(rawValue: String(name)) else { return nil }
            let target = parts.count > 1 ? Point(code: parts[1]) : nil
            guard parts.count == (target == nil ? 1 : 2) else { return nil }
            // Ivaun's oath gives Clone a target, which only the board knows.
            guard skill == .clone || skill.needsTarget == (target != nil) else { return nil }
            self = .use(skill, at: target)
        }
    }

    fileprivate var code: String {
        switch self {
        case .place(let point): point.code
        case .use(let skill, let target): skill.rawValue + (target.map { "@" + $0.code } ?? "")
        case .missTurn: "-"
        }
    }
}

nonisolated extension Point {
    /// Farther out than anyone will drag the board. Damaged numbers beyond it could
    /// overflow, or take forever to search for rings.
    private static let reach = -100_000...100_000

    fileprivate init?(code: Substring) {
        let parts = code.split(separator: ",", omittingEmptySubsequences: false)
        guard parts.count == 2, let column = Int(parts[0]), let row = Int(parts[1]),
              Self.reach.contains(column), Self.reach.contains(row) else { return nil }
        self.init(column: column, row: row)
    }

    fileprivate var code: String { "\(column),\(row)" }
}

// MARK: - Replay

/// Steps through a record at a pace that is easy to follow.
///
///     for step in replay {
///         try await Task.sleep(for: step.pause)
///         show(step.board)
///     }
nonisolated struct MatchReplay: Sequence, IteratorProtocol, Sendable {
    struct Step: Sendable {
        let action: MatchRecord.Action
        let before: Board
        let board: Board
        /// Whether this placed one of the winning ring's fighters, or closed it.
        let isKey: Bool
        /// How long to wait before showing this step.
        let pause: Duration
    }

    /// What to show before the first step.
    let start: Board
    private let actions: [MatchRecord.Action]
    private let keys: Set<Int>
    private let keyPause: Duration
    private let otherPause: Duration
    private var board: Board
    private var index: Int

    /// The whole match, or nil if the record breaks the rules.
    init?(_ record: MatchRecord) {
        guard record.board() != nil else { return nil }
        self.init(record, from: 0, keys: [], start: record.start)
    }

    /// From the first fighter of the winning ring to the end, or nil if no ring ended the
    /// match: it isn't over, or the field was full.
    init?(winningLoopOf record: MatchRecord) {
        guard let end = record.board(), let winner = end.winner, end.ending == .target else { return nil }
        var last = record.start
        for action in record.actions.dropLast() { _ = last.apply(action) }

        // The areas the last action took, and the fighters round them.
        let taken = end.captures.filter { $0.player == winner && !last.captures.contains($0) }
        let loop = Set(taken.flatMap { capture in
            capture.region.flatMap(\.sideNeighbors).filter { !capture.region.contains($0) }
        })
        guard !loop.isEmpty else { return nil }

        // When each of those fighters came to stay. One that was lost and placed
        // again counts from the last time.
        var arrivals: [Point: Int] = [:]
        var board = record.start
        for (index, action) in record.actions.enumerated() {
            _ = board.apply(action)
            for point in loop {
                if board.dot(at: point) != winner {
                    arrivals[point] = nil
                } else if arrivals[point] == nil {
                    arrivals[point] = index
                }
            }
        }
        let keys = Set(arrivals.values).union([record.actions.count - 1])
        let first = keys.min() ?? 0

        var start = record.start
        for action in record.actions.prefix(first) { _ = start.apply(action) }
        self.init(record, from: first, keys: keys, start: start)
    }

    private init(_ record: MatchRecord, from index: Int, keys: Set<Int>, start: Board) {
        self.start = start
        self.index = index
        self.keys = keys
        actions = record.actions
        board = start
        // The ring's own fighters get time to land, and the rest pass quickly. A long
        // match speeds up, so that it stays worth watching.
        let others = actions.count - index - keys.count
        if keys.isEmpty {
            otherPause = Swift.min(.milliseconds(450), .seconds(60) / Swift.max(1, others))
        } else {
            otherPause = Swift.min(.milliseconds(160), .seconds(4) / Swift.max(1, others))
        }
        keyPause = Swift.min(.milliseconds(420), .seconds(6) / Swift.max(1, keys.count))
    }

    mutating func next() -> Step? {
        guard index < actions.count else { return nil }
        let before = board
        guard board.apply(actions[index]) else { return nil }
        let isKey = keys.contains(index)
        defer { index += 1 }
        return Step(
            action: actions[index], before: before, board: board,
            isKey: isKey, pause: isKey ? keyPause : otherPause)
    }
}
