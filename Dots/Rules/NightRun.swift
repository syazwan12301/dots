/// What waits at the end of a road.
nonisolated enum Encounter: String, CaseIterable, Codable, Sendable {
    /// The standard battle.
    case clash
    /// Two monsters already stand on the field.
    case outnumbered
    /// Two seconds a move, as in Frenzy.
    case storm
    /// A lord of the Brood on his own field.
    case lord
    /// The giant on the Last Hill.
    case giant
}

/// What a won battle can give.
nonisolated enum Gift: Hashable, Sendable {
    case skill(Skill)
    case oath(Oath)

    enum Kind: String, Sendable {
        case skill, oath
    }

    var kind: Kind {
        switch self {
        case .skill: .skill
        case .oath: .oath
        }
    }
}

/// A battle the player can march to.
nonisolated struct Road: Equatable, Sendable {
    let field: Field.Place
    let encounter: Encounter
    /// The lord who waits there: the number of his Trial.
    let trial: Int?
    /// What most of the gifts will be.
    let gift: Gift.Kind
    /// How many gifts the player chooses one from. 0 if this battle ends the night.
    let giftCount: Int
    /// The points that win it. The giant falls to a ring round him instead.
    let target: Int
    let level: ComputerPlayer.Level
    /// What the Brood brings.
    let skills: [Skill]
    /// The oath the Brood fights with.
    let oath: Oath?
    /// Who stands there already.
    let opening: [Point: Player]
}

/// One night, from dusk to dawn: nine battles in three watches, each two roads and then
/// a lord.
///
/// The run asks one thing at a time, in `phase`. Answer with the method that fits, and
/// read `phase` again:
///
///     var run = NightRun(seed: seed)
///     run.choose(firstSkill: .clone)      // .firstSkill -> .roads
///     run.choose(road: 0)                 // .roads -> .battle
///     run.finish(board: board)            // .battle -> .gifts, .roads, .won or .lost
///     run.choose(gift: 1)                 // .gifts -> .roads
///
/// Each method returns false, and changes nothing, if the answer doesn't fit the phase.
/// There is no other chance than the seed: the same seed and the same answers always
/// make the same offers.
nonisolated struct NightRun: Equatable, Sendable {
    enum Phase: Equatable, Sendable {
        /// Dusk: one of these three skills comes along.
        case firstSkill([Skill])
        /// Two roads, or only one if it leads to a lord or to the giant.
        case roads([Road])
        case battle(MatchOptions)
        /// One of these may be taken. All of them can be used.
        case gifts([Gift])
        /// Dawn.
        case won
        /// No banner stands any more.
        case lost
    }

    /// A battle that was fought to its end.
    struct Battle: Codable, Equatable, Sendable {
        let step: Int
        let field: Field.Place
        let encounter: Encounter
        /// The lord who was fought there: the number of his Trial.
        let trial: Int?
        let isWon: Bool
        /// How many of the fallen were held when it was won.
        let broughtHome: Int
    }

    static let levels = 1...5
    /// The step of the giant's battle, after the nine others.
    static let giantStep = 9

    let seed: UInt64
    /// How hard the night is, from 1 to 5.
    let level: Int
    /// The lords of the three watches, known from the start: the numbers of their Trials.
    let lords: [Int]
    /// The battle being fought or coming next: 0 to 8, and 9 for the giant.
    private(set) var step = 0
    /// Banners still standing.
    private(set) var banners: Int
    /// The skills the player brings, one to three of them.
    private(set) var skills: [Skill] = []
    /// The oaths the player has sworn, oldest first. See `isAwake(_:)`.
    private(set) var oaths: [Oath] = []
    /// Moves left until each skill is ready. They carry over from battle to battle.
    private(set) var cooldowns: [Skill: Int] = [:]
    /// Every battle fought so far. A lord who wasn't beaten at once has several.
    private(set) var history: [Battle] = []

    /// Oaths that can be a gift: the open ones, and those of lords beaten once.
    private var knownOaths: Set<Oath>
    /// Lords who have fallen in this night or an earlier one.
    private var fallenLords: Set<Int>
    private var stage = Stage.firstSkill

    private enum Stage: Equatable {
        case firstSkill, roads, battle(road: Int), gifts(road: Int), won, lost
    }

    /// - Parameters:
    ///   - fallenLords: The lords beaten in earlier nights. Once all nine have fallen, the
    ///     giant comes before dawn.
    ///   - knownOaths: Oaths of lords beaten elsewhere, such as in the Trials.
    init(seed: UInt64, level: Int = 1, fallenLords: Set<Int> = [], knownOaths: Set<Oath> = []) {
        self.seed = seed
        self.level = min(max(level, Self.levels.lowerBound), Self.levels.upperBound)
        self.fallenLords = fallenLords
        self.knownOaths = knownOaths.union(Self.openOaths).union(fallenLords.compactMap(Self.oath(of:)))
        banners = self.level >= 4 ? 2 : Self.mostBanners

        // Someone new each night, until all have been met.
        var chance = SeededRandom(seed: seed)
        lords = [1...3, 4...6, 7...9].map { watch in
            let strangers = watch.filter { !fallenLords.contains($0) }
            return (strangers.isEmpty ? Array(watch) : strangers).randomElement(using: &chance) ?? watch.lowerBound
        }
    }

    // MARK: - What to show

    var phase: Phase {
        switch stage {
        case .firstSkill: .firstSkill(firstSkills)
        case .roads: .roads(roads)
        case .battle(let road): .battle(options(for: roads[road]))
        case .gifts(let road): .gifts(gifts(after: roads[road]))
        case .won: .won
        case .lost: .lost
        }
    }

    var isOver: Bool { stage == .won || stage == .lost }

    /// The part of the night, from 0 to 2. The giant comes at the end of the last one.
    var watch: Int { min(step / 3, 2) }

    /// The lord at the end of this watch.
    var lord: Trial? { Trial.all.first { $0.id == lords[watch] } }

    /// The most banners that can stand.
    var mostBanners: Int { Self.mostBanners }

    /// Fallen soldiers brought home this night.
    var broughtHome: Int { history.reduce(0) { $0 + $1.broughtHome } }

    /// Whether the fallen on the next field are the player's own, from the battle just lost.
    var ownFallen: Bool { history.last?.isWon == false }

    /// Whether the giant waits after the last lord.
    var endsWithGiant: Bool { fallenLords.union(lords).count == Trial.all.count }

    /// Whether the next skill taken must replace one.
    var isLoadoutFull: Bool { skills.count >= Loadout.slotCount }

    /// An oath sleeps while the player doesn't carry its skill, and wakes when it returns.
    func isAwake(_ oath: Oath) -> Bool { oath.skill.map(skills.contains) ?? true }

    // MARK: - Answers

    @discardableResult
    mutating func choose(firstSkill skill: Skill) -> Bool {
        guard stage == .firstSkill, firstSkills.contains(skill) else { return false }
        take(skill)
        stage = .roads
        return true
    }

    /// Marches down one of the roads, by its place in the list.
    @discardableResult
    mutating func choose(road: Int) -> Bool {
        guard stage == .roads, roads.indices.contains(road) else { return false }
        stage = .battle(road: road)
        return true
    }

    /// Takes one of the gifts, by its place in the list. A fourth skill needs `replacing`:
    /// the one to leave behind. It is ignored for any other gift.
    @discardableResult
    mutating func choose(gift index: Int, replacing old: Skill? = nil) -> Bool {
        guard case .gifts(let road) = stage else { return false }
        let gifts = gifts(after: roads[road])
        guard gifts.indices.contains(index) else { return false }
        switch gifts[index] {
        case .oath(let oath): oaths.append(oath)
        case .skill(let skill):
            if isLoadoutFull {
                guard let old, skills.contains(old) else { return false }
                skills.removeAll { $0 == old }
                cooldowns[old] = nil
            }
            take(skill)
        }
        march()
        return true
    }

    /// Goes on without a gift.
    @discardableResult
    mutating func skipGift() -> Bool {
        guard case .gifts = stage else { return false }
        march()
        return true
    }

    /// Ends the battle. Returns false if the board isn't finished.
    @discardableResult
    mutating func finish(board: Board) -> Bool {
        guard case .battle(let index) = stage, let winner = board.winner else { return false }
        let road = roads[index]
        let isWon = winner == .black
        let held = isWon ? board.heldFallen(by: .black).count : 0
        history.append(Battle(
            step: step, field: road.field, encounter: road.encounter, trial: road.trial,
            isWon: isWon, broughtHome: held))
        for skill in skills { cooldowns[skill] = board.cooldown(of: skill, for: .black) }

        guard isWon else {
            banners -= 1
            if banners == 0 {
                stage = .lost
            } else {
                // A road is behind the player either way, but a lord bars it.
                if road.encounter != .lord, road.encounter != .giant { step += 1 }
                stage = .roads
            }
            return true
        }

        if held > 0, held == board.fallen.count { banners = min(banners + 1, mostBanners) }
        if let trial = road.trial {
            fallenLords.insert(trial)
            if let oath = Self.oath(of: trial) { knownOaths.insert(oath) }
        }
        if road.giftCount > 0 {
            stage = .gifts(road: index)
        } else {
            stage = .won
        }
        return true
    }

    private mutating func take(_ skill: Skill) {
        skills.append(skill)
        cooldowns[skill] = skill.cooldown / 2
    }

    private mutating func march() {
        step += 1
        stage = .roads
    }
}

// MARK: - Offers

nonisolated extension NightRun {
    /// Oaths no lord had to teach.
    private static let openOaths: Set<Oath> = [.greatCircle, .answeringBell, .lastStand, .lordsEve]

    /// The oath a lord fights with, by the number of his Trial.
    static func oath(of trial: Int) -> Oath? {
        Trial.all.first { $0.id == trial }?.oath
    }

    private static let mostBanners = 3

    /// Chance for one question. It depends only on the seed, the step and the question, so
    /// what the player answered before never changes it.
    private func chance(_ question: UInt64) -> SeededRandom {
        var mix = SeededRandom(seed: seed ^ (UInt64(step) << 8 | question) &* 0x9E37_79B9_7F4A_7C15)
        return SeededRandom(seed: mix.next())
    }

    /// Ghost and Suicide need a prisoner, so they would be a poor start.
    private var firstSkills: [Skill] {
        var chance = chance(1)
        return Array(Skill.allCases.filter { $0 != .ghost && $0 != .suicide }.shuffled(using: &chance).prefix(3))
    }

    /// The roads of the present step. A lost lord's stays the same.
    private var roads: [Road] {
        if step >= Self.giantStep { return [giantRoad] }
        if step % 3 == 2 { return lord.map { [lordRoad($0)] } ?? [] }

        var chance = chance(2)
        // Neither where the last battle was, nor where this watch's lord waits. The Last Hill
        // is kept for the end.
        let before = history.last { $0.step < step }
        let taken = Set([before?.field, lord?.field].compactMap(\.self))
        let fields = Field.Place.allCases.filter { $0 != .hill && !taken.contains($0) }.shuffled(using: &chance)
        let encounters: [Encounter] = if step == 0 {
            // The first battle is a plain one.
            [.clash, .clash]
        } else {
            [.clash, [.clash, .outnumbered, .outnumbered, .storm, .storm].randomElement(using: &chance) ?? .clash]
                .shuffled(using: &chance)
        }
        let counts = encounters.map { $0 == .clash ? 3 : 5 }
        // One road leads to oaths, if there are enough for it.
        let usable = usableOaths.count
        let oathRoad = [0, 1].shuffled(using: &chance).first { Self.canPromiseOaths(counts[$0], of: usable) }
        return (0..<2).map { index in
            let encounter = encounters[index]
            return Road(
                field: fields[index], encounter: encounter, trial: nil,
                gift: index == oathRoad ? .oath : .skill, giftCount: counts[index],
                target: 5, level: broodLevel,
                skills: Array(Skill.allCases.shuffled(using: &chance).prefix(watch)), oath: nil,
                opening: encounter == .outnumbered ? Self.monsters(on: fields[index], using: &chance) : [:])
        }
    }

    private func lordRoad(_ trial: Trial) -> Road {
        var skills = trial.keeperSkills
        if level >= 3 {
            var chance = chance(3)
            skills += Skill.allCases.filter { !skills.contains($0) }.shuffled(using: &chance).prefix(1)
        }
        let oath = Self.oath(of: trial.id)
        // His own counts as known, so that the promise stays the same once he has fallen.
        let usable = usableOaths.union([oath].compactMap(\.self).filter(isUsable)).count
        let giftCount = step == Self.giantStep - 1 && !endsWithGiant ? 0 : 3
        return Road(
            field: trial.field, encounter: .lord, trial: trial.id,
            gift: Self.canPromiseOaths(giftCount, of: usable) ? .oath : .skill, giftCount: giftCount,
            target: trial.target, level: broodLevel, skills: skills, oath: oath, opening: [:])
    }

    /// Whether the player could carry this oath, awake, from now on.
    private func isUsable(_ oath: Oath) -> Bool { !oaths.contains(oath) && isAwake(oath) }

    private var usableOaths: Set<Oath> { knownOaths.filter(isUsable) }

    /// Whether most of the gifts can be oaths.
    private static func canPromiseOaths(_ giftCount: Int, of usable: Int) -> Bool { usable * 2 > giftCount }

    private var giantRoad: Road {
        Road(
            field: .hill, encounter: .giant, trial: nil, gift: .skill, giftCount: 0,
            target: 5, level: .master, skills: [], oath: nil, opening: [:])
    }

    /// How well the Brood fights now. Only the first two nights begin gently, and on the
    /// second their first lord is no longer gentle.
    private var broodLevel: ComputerPlayer.Level {
        switch watch {
        case 0: level >= 3 || (level == 2 && step == 2) ? .hard : .easy
        case 1: .hard
        default: level >= 5 || step == Self.giantStep - 1 ? .master : .hard
        }
    }

    /// Two monsters near the middle, a square apart, where nobody else stands.
    private static func monsters(on place: Field.Place, using chance: inout SeededRandom) -> [Point: Player] {
        let field = Field.named(place)
        let free = field.squares.subtracting(field.fallen).filter { abs($0.column) <= 1 && abs($0.row) <= 2 }.sorted()
        let pairs = free.flatMap { one in
            free.filter { one < $0 && max(abs(one.column - $0.column), abs(one.row - $0.row)) == 2 }.map { [one, $0] }
        }
        let pair = pairs.randomElement(using: &chance) ?? Array(free.prefix(2))
        return Dictionary(uniqueKeysWithValues: pair.map { ($0, Player.red) })
    }

    private func options(for road: Road) -> MatchOptions {
        let trial = Trial.all.first { $0.id == road.trial }
        let isLordly = road.encounter == .lord || road.encounter == .giant
        var options = MatchOptions(opponent: .computer, level: road.level, target: road.target)
        options.first = trial?.first ?? (level >= 5 && !isLordly ? .red : .black)
        options.skills = skills
        options.redSkills = road.skills
        options.turnLimit = road.encounter == .storm ? MatchOptions.frenzyLimit : trial?.turnLimit
        options.trial = trial
        options.field = road.field
        options.oaths = Set(oaths.filter(isAwake))
        options.redOaths = Set([road.oath].compactMap(\.self))
        options.cooldowns = isLordly && oaths.contains(.lordsEve) ? cooldowns.mapValues { _ in 0 } : cooldowns
        options.opening = road.opening
        options.encounter = road.encounter
        options.night = true
        options.banners = banners
        options.mostBanners = mostBanners
        options.ownFallen = ownFallen
        return options
    }

    /// Only what can be used: no skill or oath the player has, and no oath whose skill is
    /// missing. There is always a skill among them. A beaten lord leaves his own oath if it
    /// can be used.
    private func gifts(after road: Road) -> [Gift] {
        var chance = chance(4)
        let newSkills = Skill.allCases.filter { !skills.contains($0) }.shuffled(using: &chance).map(Gift.skill)
        var known = Oath.allCases.filter(usableOaths.contains).shuffled(using: &chance)
        if let own = road.oath, let index = known.firstIndex(of: own) { known.swapAt(0, index) }
        let newOaths = known.map(Gift.oath)

        // Two in three are of the promised kind, as far as there are enough.
        let promised = (road.giftCount * 2 + 2) / 3
        let oathCount = min(newOaths.count, road.gift == .oath ? promised : road.giftCount - promised)
        let skillCount = min(newSkills.count, road.giftCount - oathCount)
        return Array(newSkills.prefix(skillCount) + newOaths.prefix(road.giftCount - skillCount)).shuffled(using: &chance)
    }
}

// MARK: - Saving

/// Only the answers are saved. The offers follow from them and the seed.
nonisolated extension NightRun: Codable {
    /// Raise this when the same seed would make other offers.
    static let version = 2

    private enum CodingKeys: String, CodingKey {
        case version, seed, level, step, banners, skills, oaths, cooldowns, history, lords, knownOaths, fallenLords
        case stage, road
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)

        func check(_ isValid: Bool, _ key: CodingKeys) throws {
            guard isValid else {
                throw DecodingError.dataCorruptedError(
                    forKey: key, in: values, debugDescription: "Not a value this version knows")
            }
        }
        func skill(_ name: String) throws -> Skill {
            let skill = Skill(rawValue: name)
            try check(skill != nil, .skills)
            return skill ?? .clone
        }

        try check(try values.decode(Int.self, forKey: .version) == Self.version, .version)
        seed = try values.decode(UInt64.self, forKey: .seed)
        level = try values.decode(Int.self, forKey: .level)
        try check(Self.levels.contains(level), .level)
        lords = try values.decode([Int].self, forKey: .lords)
        try check(lords.count == 3 && zip(lords, [1...3, 4...6, 7...9]).allSatisfy { $1.contains($0) }, .lords)
        step = try values.decode(Int.self, forKey: .step)
        try check((0...Self.giantStep).contains(step), .step)
        banners = try values.decode(Int.self, forKey: .banners)
        try check((0...Self.mostBanners).contains(banners), .banners)
        skills = try values.decode([String].self, forKey: .skills).map(skill)
        try check(Set(skills).count == skills.count && skills.count <= Loadout.slotCount, .skills)
        oaths = try values.decode([Oath].self, forKey: .oaths)
        try check(Set(oaths).count == oaths.count, .oaths)
        for (name, left) in try values.decode([String: Int].self, forKey: .cooldowns) {
            let skill = try skill(name)
            try check(skills.contains(skill) && (0...skill.cooldown).contains(left), .cooldowns)
            cooldowns[skill] = left
        }
        history = try values.decode([Battle].self, forKey: .history)
        try check(history.allSatisfy { (0...2).contains($0.broughtHome) }, .history)
        knownOaths = try values.decode(Set<Oath>.self, forKey: .knownOaths)
        fallenLords = try values.decode(Set<Int>.self, forKey: .fallenLords)
        try check(fallenLords.isSubset(of: Trial.all.map(\.id)), .fallenLords)

        let road = try values.decodeIfPresent(Int.self, forKey: .road) ?? 0
        switch try values.decode(String.self, forKey: .stage) {
        case "firstSkill": stage = .firstSkill
        case "roads": stage = .roads
        case "battle": stage = .battle(road: road)
        case "gifts": stage = .gifts(road: road)
        case "won": stage = .won
        case "lost": stage = .lost
        default: try check(false, .stage)
        }
        try check(roads.indices.contains(road), .road)
        try check(skills.isEmpty == (stage == .firstSkill), .skills)
        try check((banners == 0) == (stage == .lost), .banners)
    }

    func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(Self.version, forKey: .version)
        try values.encode(seed, forKey: .seed)
        try values.encode(level, forKey: .level)
        try values.encode(lords, forKey: .lords)
        try values.encode(step, forKey: .step)
        try values.encode(banners, forKey: .banners)
        try values.encode(skills.map(\.rawValue), forKey: .skills)
        try values.encode(oaths, forKey: .oaths)
        try values.encode(
            Dictionary(uniqueKeysWithValues: cooldowns.map { ($0.key.rawValue, $0.value) }), forKey: .cooldowns)
        try values.encode(history, forKey: .history)
        try values.encode(knownOaths, forKey: .knownOaths)
        try values.encode(fallenLords, forKey: .fallenLords)
        switch stage {
        case .firstSkill: try values.encode("firstSkill", forKey: .stage)
        case .roads: try values.encode("roads", forKey: .stage)
        case .battle(let road):
            try values.encode("battle", forKey: .stage)
            try values.encode(road, forKey: .road)
        case .gifts(let road):
            try values.encode("gifts", forKey: .stage)
            try values.encode(road, forKey: .road)
        case .won: try values.encode("won", forKey: .stage)
        case .lost: try values.encode("lost", forKey: .stage)
        }
    }
}
