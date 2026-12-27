import Foundation

/// Everything that stands on the field and has a model.
nonisolated enum UnitModel: Hashable, Sendable {
    // The Vigil
    case shieldbearer, halberdier, veteran
    // The Brood
    case ravener, brute, maw
    /// Behind the title, under the ice of the lake, and on the Last Hill.
    case giant
    /// A lord with a model of his own, by the number of his Trial. Never fights either.
    case lord(Int)
    /// What stands beyond the edges. None of it has bones.
    case ruin(Ruin)
    /// Models of which there can be several, counted from 0.
    case wall(Int)
    case prop(Int)
    /// One square of the field that has broken loose.
    case slab(Int)
    /// A small piece that an effect throws about. There can be several of each.
    case debris(EffectFile.Debris.Model, Int)

    enum Ruin: String, CaseIterable, Sendable {
        case gate, columns, standard, tree, pier, stump, stair, post
    }

    static let vigil: [UnitModel] = [.shieldbearer, .halberdier, .veteran]
    static let brood: [UnitModel] = [.ravener, .brute, .maw]
    static let fighters = vigil + brood
    /// Everything with bones and files of its own name.
    static let figures = fighters + [giant]

    static func fighters(of player: Player) -> [UnitModel] { player == .black ? vigil : brood }

    /// Who takes the place of each fighter that couldn't be loaded: another one of its
    /// side. A fighter that can't be seen would make the game unfair.
    static func standIns(among loaded: Set<UnitModel>) -> [UnitModel: UnitModel] {
        var standIns: [UnitModel: UnitModel] = [:]
        for side in [vigil, brood] {
            guard let standIn = side.first(where: loaded.contains) else { continue }
            for model in side where !loaded.contains(model) { standIns[model] = standIn }
        }
        if !loaded.contains(.giant) { standIns[.giant] = brood.first(where: loaded.contains) }
        return standIns
    }

    /// Everyone alive has bones and clips. The rest stands still.
    var isFighter: Bool {
        switch self {
        case .ruin, .wall, .prop, .slab, .debris: false
        default: true
        }
    }

    /// The name of its files, or nil for those that are numbered.
    var fileName: String? {
        switch self {
        case .shieldbearer: "shieldbearer"
        case .halberdier: "halberdier"
        case .veteran: "veteran"
        case .ravener: "ravener"
        case .brute: "brute"
        case .maw: "maw"
        case .giant: "giant"
        case .lord(let id): Trial.all.first { $0.id == id }.map { "lord-\($0.keeper.lowercased())" }
        case .ruin(let ruin): "arch-\(ruin.rawValue)"
        case .wall, .prop, .slab, .debris: nil
        }
    }
}

/// What the shader needs to draw one fighter, wall or prop. The same memory layout as
/// `UnitInstance` in Shaders.metal. docs/DESIGN.md says what each number means.
nonisolated struct UnitInstance: Equatable, Sendable {
    /// x, height above the ground, z, and the turn in radians.
    var place = SIMD4<Float>.zero
    /// Frame now, frame it blends from, weight of the frame now, and scale.
    var pose = SIMD4<Float>(0, 0, 1, 1)
    /// Turned to stone, spectre, bounty, and presence.
    var state = SIMD4<Float>(0, 0, 0, 1)
    /// Force, seed, flash, and part of a ring.
    var look = SIMD4<Float>.zero
}

nonisolated struct PlacedUnit: Equatable, Sendable {
    let model: UnitModel
    var instance: UnitInstance

    /// What falls into the abyss, lies under the ice or shows in the water leaves the field
    /// as bright as it is.
    var castsShadow: Bool { instance.look.x < 3 && instance.pose.w > 0 }
}

// MARK: - Clips

/// Where one animation lies in a model's skin texture.
nonisolated struct UnitClip: Equatable, Sendable {
    enum Name: String, CaseIterable, Sendable {
        case idle, arrive, brace, strike, cheer, roar, cast, strike2, flinch, petrify, wake, die, fidget
        // The giant's own: on the Last Hill, and on his back under the ice.
        case climb, hill, hillRoar, hillFlinch, hillFlinchRight, hillFall, iceSleep, iceWake, iceWatch, iceBreak

        /// Loops repeat their first frame at the end, so they join without a jump.
        var loops: Bool {
            switch self {
            case .idle, .cheer, .hill, .iceSleep, .iceWatch: true
            default: false
            }
        }

        /// Whether it leads back to resting by itself.
        var isAction: Bool {
            switch self {
            case .arrive, .strike, .roar, .cast, .strike2, .flinch, .wake, .fidget, .climb, .hillRoar, .hillFlinch,
                 .hillFlinchRight, .iceWake: true
            case .idle, .brace, .cheer, .petrify, .die, .hill, .hillFall, .iceSleep, .iceWatch, .iceBreak: false
            }
        }
    }

    var first: Int
    var count: Int
    var fps: Double

    /// Seconds from the first frame to the last.
    var length: Double { Double(max(0, count - 1)) / fps }

    /// The row to show some time after the start. Never past the last one.
    func row(at time: Double, loops: Bool) -> Double {
        guard length > 0 else { return Double(first) }
        let time = loops ? time - (time / length).rounded(.down) * length : min(max(time, 0), length)
        return Double(first) + min(time * fps, Double(count - 1))
    }
}

/// The clips of one model.
nonisolated struct UnitClips: Equatable, Sendable {
    private var clips: [UnitClip.Name: UnitClip]

    init(_ clips: [UnitClip.Name: UnitClip]) { self.clips = clips }

    /// Used until the model's own are known.
    static let standard = UnitClips([
        .idle: UnitClip(first: 0, count: 106, fps: 30), .arrive: UnitClip(first: 106, count: 22, fps: 30),
        .brace: UnitClip(first: 128, count: 13, fps: 30), .strike: UnitClip(first: 141, count: 19, fps: 30),
        .cheer: UnitClip(first: 160, count: 61, fps: 30),
    ])

    func has(_ name: UnitClip.Name) -> Bool { clips[name] != nil }

    /// A model without a clip holds the start of its idle.
    subscript(name: UnitClip.Name) -> UnitClip {
        clips[name] ?? UnitClip(first: clips[.idle]?.first ?? 0, count: 1, fps: 30)
    }
}

/// What the loaded models offer.
nonisolated struct UnitCatalog: Equatable, Sendable {
    var clips: [UnitModel: UnitClips] = [:]
    /// How many models of walls, slabs and props there are.
    var walls = 0
    var slabs = 0
    /// What there is to stand beyond the edges.
    var ruins: Set<UnitModel.Ruin> = []
    /// Lords with a model of their own, by the number of their Trial. Only the one on stage
    /// is loaded, and has clips.
    var lords: Set<Int> = []
    var props = 0
    var debris: [EffectFile.Debris.Model: Int] = [:]
}

/// Which clip a fighter plays, and how it passes from one to the next.
nonisolated struct Motion: Equatable, Sendable {
    private struct Cue: Equatable, Sendable {
        let name: UnitClip.Name
        let start: Double
        let blend: Double
    }

    private var cue: Cue
    private var queue: [Cue] = []
    private var fromRow = 0.0
    /// When it turned to stone.
    private var frozenAt: Double?
    /// Part of a ring: it braces when it has nothing else to do.
    private(set) var isLinked = false
    /// What it does when it has nothing else to do.
    private(set) var home: UnitClip.Name
    /// How it turns to stone.
    private let stone: UnitClip.Name
    private let seed: Double
    /// The clip that began since the last time someone asked, for its voice.
    private var begun: UnitClip.Name?

    init(seed: Double, home: UnitClip.Name = .idle, stone: UnitClip.Name = .petrify) {
        self.seed = seed
        self.home = home
        self.stone = stone
        cue = Cue(name: home, start: 0, blend: 0)
    }

    var clip: UnitClip.Name { cue.name }
    var isFrozen: Bool { frozenAt != nil }

    private var rest: UnitClip.Name { isLinked ? .brace : home }

    /// Starts a clip at a time to come, blending from whatever shows by then.
    mutating func play(_ name: UnitClip.Name, at start: Double, blend: Double = 0.2) {
        queue.removeAll { $0.start >= start }
        queue.append(Cue(name: name, start: start, blend: blend))
    }

    mutating func setLinked(_ isLinked: Bool, at time: Double) {
        guard isLinked != self.isLinked else { return }
        self.isLinked = isLinked
        // Arriving and striking lead to the right pose by themselves.
        if queue.isEmpty, cue.name == home || cue.name == .brace { play(rest, at: time, blend: 0.3) }
    }

    /// Fights the stone that climbs up, and holds the last pose for good.
    mutating func petrify(at time: Double, clips: UnitClips) {
        guard frozenAt == nil else { return }
        guard clips.has(stone) else {
            frozenAt = time + 0.12
            return
        }
        play(stone, at: time, blend: 0.12)
        frozenAt = time + clips[stone].length
    }

    /// Rests in another way from now on, after a clip that leads there.
    mutating func settleDown(to home: UnitClip.Name, after clip: UnitClip.Name? = nil, at time: Double) {
        guard home != self.home else { return }
        self.home = home
        if let clip { play(clip, at: time, blend: 0.3) } else { play(home, at: time, blend: 1.5) }
    }

    /// Whether it does nothing that something else could interrupt.
    var isAtRest: Bool { queue.isEmpty && frozenAt == nil && (cue.name == home || cue.name == .brace) }

    /// The clip that has just begun, once.
    mutating func takeBegun() -> UnitClip.Name? {
        defer { begun = nil }
        return begun
    }

    mutating func thaw(at time: Double, clips: UnitClips) {
        guard let frozenAt else { return }
        fromRow = row(at: min(frozenAt, time), clips: clips, isStill: false)
        self.frozenAt = nil
        queue = []
        if clips.has(.wake) {
            cue = Cue(name: .wake, start: time, blend: 0.1)
            begun = .wake
        } else {
            cue = Cue(name: rest, start: time, blend: 0.5)
        }
    }

    mutating func rest(at time: Double) { play(rest, at: time, blend: 0.3) }

    func isMoving(at time: Double) -> Bool {
        if let frozenAt, time >= frozenAt { return false }
        return !queue.isEmpty || cue.name.isAction || time < cue.start + cue.blend
    }

    /// The same, but fidgeting is no reason to draw more often.
    func isBusy(at time: Double) -> Bool { cue.name == .fidget && queue.isEmpty ? false : isMoving(at: time) }

    /// Goes back to resting, without a movement.
    mutating func settle() {
        queue = []
        cue = Cue(name: isFrozen ? stone : rest, start: -10, blend: 0)
        begun = nil
    }

    mutating func update(at time: Double, clips: UnitClips) {
        let time = min(time, frozenAt ?? time)
        while true {
            if let next = queue.first, next.start <= time {
                queue.removeFirst()
                change(to: next, clips: clips)
            } else if cue.name.isAction {
                // Pass over to resting just before the end.
                let end = cue.start + max(0, clips[cue.name].length - 0.12)
                guard time >= end else { return }
                change(to: Cue(name: rest, start: end, blend: 0.25), clips: clips)
            } else {
                return
            }
        }
    }

    private mutating func change(to next: Cue, clips: UnitClips) {
        var next = next
        switch next.name {
        case .strike2 where !clips.has(.strike2):
            // Its blow comes a little later.
            next = Cue(name: .strike, start: next.start + BoardTiming.secondBlow - BoardTiming.blow, blend: next.blend)
        case .roar, .cast, .flinch, .fidget, .petrify, .die:
            // Goes on with what it was doing.
            guard clips.has(next.name) else { return }
        default: break
        }
        fromRow = row(at: next.start, clips: clips, isStill: false)
        cue = next
        begun = next.name
    }

    /// The row of the clip itself. Everyone breathes at a pace and phase of their own.
    private func row(at time: Double, clips: UnitClips, isStill: Bool) -> Double {
        // Stone without a pose of its own stands as it was.
        let name = cue.name == stone && !clips.has(stone) ? home : cue.name
        let clip = clips[name]
        if name.loops {
            let time = isStill ? 0 : time * (0.92 + 0.16 * seed)
            return clip.row(at: time + seed * clip.length, loops: true)
        }
        return clip.row(at: isStill ? clip.length : time - cue.start, loops: false)
    }

    /// Row now, row it blends from, and the weight of the first. `isStill` holds the
    /// loops, for Reduce Motion.
    func pose(at time: Double, clips: UnitClips, isStill: Bool) -> SIMD3<Float> {
        let time = min(time, frozenAt ?? time)
        let now = row(at: time, clips: clips, isStill: isStill)
        let weight = cue.blend > 0 && !isStill ? Easing.smooth((time - cue.start) / cue.blend) : 1
        return SIMD3(Float(now), Float(weight < 1 ? fromRow : now), Float(weight))
    }
}

// MARK: - Variety

nonisolated extension Point {
    /// A number from 0 up to 1 that is always the same for this square.
    func chance(_ salt: UInt64) -> Double {
        var x = UInt64(bitPattern: Int64(column)) &* 0x9E37_79B9_7F4A_7C15
        x ^= UInt64(bitPattern: Int64(row)) &* 0xC2B2_AE3D_27D4_EB4F
        x = x &+ salt &* 0x1656_67B1_9E37_79F9
        x = (x ^ (x >> 30)) &* 0xBF58_476D_1CE4_E5B9
        x = (x ^ (x >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double((x ^ (x >> 31)) >> 11) / Double(1 << 53)
    }

    /// Which look a fighter sent here gets.
    func look(for player: Player) -> UnitModel {
        let looks = UnitModel.fighters(of: player)
        return looks[min(Int(chance(1) * Double(looks.count)), looks.count - 1)]
    }
}

/// Broken blades, bones and rubble where the corners of squares meet, so that every
/// empty square looks empty. Always the same in one place.
nonisolated enum Dressing {
    /// What lies along the edges of a field: at the corners where the ground ends, but never on
    /// the near side, where it would stand in the way of fingers and eyes.
    static func props(of field: Field, kinds: Int) -> [PlacedUnit] {
        guard kinds > 0 else { return [] }
        let box = FieldBox(field.ground)
        return props(around: Point(nearest: box.middle), reach: 6, kinds: kinds, chance: 0.42).filter { prop in
            let corner = Point(column: Int((prop.instance.place.x - 0.5).rounded()), row: Int((prop.instance.place.z - 0.5).rounded()))
            let around = [corner, Point(column: corner.column + 1, row: corner.row), Point(column: corner.column, row: corner.row + 1),
                Point(column: corner.column + 1, row: corner.row + 1)]
            let ground = around.count(where: field.contains)
            // On the ground, but at its very end.
            return ground > 0 && ground < 4 && Double(corner.row) + 0.5 < box.high.y - 1
        }.map { prop in
            var prop = prop
            // A little inwards, so that nothing floats over the abyss.
            let inwards = box.middle - SIMD2(Double(prop.instance.place.x), Double(prop.instance.place.z))
            let length = max(0.1, (inwards * inwards).sum().squareRoot())
            prop.instance.place.x += Float(inwards.x / length * 0.2)
            prop.instance.place.z += Float(inwards.y / length * 0.2)
            return prop
        }
    }

    /// Props at the corners around a point. `kinds` is how many models there are.
    static func props(around center: Point, reach: Int, kinds: Int, chance: Double = 0.12) -> [PlacedUnit] {
        guard kinds > 0 else { return [] }
        var props: [PlacedUnit] = []
        for row in center.row - reach..<center.row + reach {
            for column in center.column - reach..<center.column + reach {
                // The corner at the lower right of this square.
                let corner = Point(column: column, row: row)
                guard corner.chance(10) < chance else { continue }
                let x = Double(column) + 0.5 + (corner.chance(11) - 0.5) * 0.24
                let z = Double(row) + 0.5 + (corner.chance(12) - 0.5) * 0.24
                var instance = UnitInstance()
                instance.place = SIMD4(Float(x), 0, Float(z), Float(corner.chance(13) * 2 * .pi))
                instance.pose.w = Float(0.8 + 0.35 * corner.chance(14))
                instance.look.y = Float(corner.chance(15))
                props.append(PlacedUnit(model: .prop(min(Int(corner.chance(16) * Double(kinds)), kinds - 1)), instance: instance))
            }
        }
        return props
    }
}
