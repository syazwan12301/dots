import Foundation

/// Plays effects: which ones run, since when, and what of them there is to draw at a moment.
/// Everything follows from the time alone, so it doesn't matter how often it is asked.
nonisolated struct EffectPlayer: Sendable {
    /// What an effect reaches for.
    enum Aim: Equatable, Sendable {
        case spot(SIMD3<Double>)
        /// A player's score at the top of the view, wherever the camera looks.
        case score(Player)
    }

    /// A state of the board that an effect lasts as long as.
    enum Loop: Hashable, Sendable {
        case bounty(Point), ghost(Point), scene
    }

    /// Everything about one start of an effect.
    struct Cue: Sendable {
        let name: EffectName
        /// May lie in the future.
        var time: Double
        var place: SIMD3<Double>
        var aim: Aim?
        /// The fighters of a ring, or those that Clone sends.
        var path: [SIMD2<Double>] = []
        var scale = 1.0
        var side: Player
        var isHeavy = false
        var loop: Loop?

        init(_ name: EffectName, at time: Double, on spot: SIMD2<Double>, side: Player) {
            self.name = name
            self.time = time
            place = SIMD3(spot.x, 0, spot.y)
            self.side = side
        }
    }

    /// What there is to draw in one frame. Kept from frame to frame, so that its memory is reused.
    struct Frame: Sendable {
        struct Draw: Sendable {
            /// Its place in `numbers`.
            let index: Int
            let vertices: Int
            let instances: Int
            fileprivate let isOver: Bool
            fileprivate let depth: Double
        }

        fileprivate(set) var numbers: [FxLayer] = []
        /// In the order in which they have to be drawn: what hides first, from back to front, then
        /// what shines.
        fileprivate(set) var draws: [Draw] = []
        fileprivate(set) var path: [SIMD4<Float>] = []

        init() {}
    }

    struct Lamp: Equatable, Sendable {
        /// Place, and how far it reaches.
        var place = SIMD4<Float>.zero
        var color = SIMD4<Float>.zero
    }

    /// What effects do to the camera at one moment.
    struct Jolt: Equatable, Sendable {
        /// How far it shakes, in squares.
        var shake = 0.0
        /// The share of the way it leans in, and where to.
        var push = 0.0
        var spot = SIMD2<Double>.zero
    }

    /// What it can take, by quality.
    struct Budget: Sendable {
        let sprites: Int
        let share: Double
        let lamps: Int

        static func of(quality: Int) -> Budget {
            switch quality {
            case ...0: Budget(sprites: 1_500, share: 0.4, lamps: 3)
            case 1: Budget(sprites: 3_000, share: 0.65, lamps: 4)
            default: Budget(sprites: 6_000, share: 1, lamps: mostLamps)
            }
        }
    }

    static let mostEffects = 24
    static let mostLayers = 120
    static let mostLamps = 6
    static let mostDebris = 160
    static let mostPathPoints = 1_024
    /// How long an effect takes to its rest phase when it is cut short, and a loop to go out.
    private static let cutTime = 0.15
    private static let fadeTime = 0.4

    /// One of the moments at which an effect flashes.
    private struct Flash: Sendable {
        /// Its time is an age of the effect.
        let flash: FlashLimit.Flash
        var isDim = false
        var isOver = false
    }

    private struct Run: Sendable {
        let effect: EffectLibrary.Effect
        let cue: Cue
        let seed: Double
        var flashes: [Flash]
        /// Since when it runs ahead to its rest phase, and how old it was then.
        var cut: (time: Double, age: Double)?
        /// When a loop ended.
        var stop: Double?

        func age(at time: Double) -> Double {
            guard let cut, time > cut.time else { return time - cue.time }
            let missing = max(0, effect.file.reads - cut.age)
            let sped = min(time - cut.time, cutTime)
            return cut.age + missing * sped / cutTime + max(0, time - cut.time - cutTime)
        }

        /// When it reaches an age. The opposite of `age(at:)`.
        func time(of age: Double) -> Double {
            guard let cut, age > cut.age else { return cue.time + age }
            let missing = max(0, effect.file.reads - cut.age)
            guard age - cut.age < missing else { return cut.time + cutTime + age - cut.age - missing }
            return cut.time + (age - cut.age) / missing * cutTime
        }

        /// Whether a layer or a light with this flash is one too many. All of a landing's light
        /// gives way at once, but for its marks on the ground: what is left is still bright
        /// among others.
        func isDim(_ flash: FlashLimit.Flash?, isMark: Bool = false) -> Bool {
            if !isMark, cue.name.rank == .landing, flashes.contains(where: \.isDim) { return true }
            return flash.flatMap(effect.number).map { flashes[$0].isDim } ?? false
        }

        func strength(at time: Double) -> Double {
            stop.map { (1 - (time - $0) / fadeTime).clamped(to: 0...1) } ?? 1
        }

        func isOver(at time: Double) -> Bool {
            if let stop { return time > stop + fadeTime }
            return cue.loop == nil && age(at: time) > effect.file.length
        }

        func isResting(at time: Double) -> Bool { cue.loop == nil && age(at: time) >= effect.file.reads }
    }

    var library = EffectLibrary()
    /// Only marks on the ground, lights and slow glows.
    var isCalm = false
    var dimsFlashes = false
    private var runs: [Run] = []
    private var limit = FlashLimit()
    private var now = 0.0
    private var lastHold = -Double.infinity
    private var count = 0

    init() {}

    var isEmpty: Bool { runs.isEmpty }

    /// Whether anything is going on that will come to an end.
    var isBusy: Bool { runs.contains { $0.cue.loop == nil || $0.stop != nil } }

    /// Names of what runs or is about to, oldest first.
    var names: [EffectName] { runs.map(\.cue.name) }

    // MARK: - Starting and ending

    /// Does nothing if there is no such effect.
    mutating func start(_ cue: Cue) {
        guard let effect = library.effect(cue.name, isHeavy: cue.isHeavy) else { return }
        if let loop = cue.loop, runs.contains(where: { $0.cue.loop == loop && $0.stop == nil }) { return }
        if runs.count >= Self.mostEffects {
            // The oldest rest phase goes first, then whatever is oldest.
            let index = runs.firstIndex { $0.isResting(at: cue.time) } ?? runs.firstIndex { $0.cue.loop == nil } ?? 0
            runs.remove(at: index)
        }
        count += 1
        runs.append(Run(
            effect: effect, cue: cue, seed: (Double(count) * 0.618034).truncatingRemainder(dividingBy: 1),
            flashes: effect.flashes.map { Flash(flash: $0) }))
        limitFlashes()
    }

    /// Decides anew which of the flashes still to come are dimmed. What has begun stays as it is.
    private mutating func limitFlashes() {
        limit.forget(before: now - 1)
        var coming: [(run: Int, number: Int, flash: FlashLimit.Flash)] = []
        for (index, run) in runs.enumerated() {
            for number in run.flashes.indices where !run.flashes[number].isOver {
                var flash = run.flashes[number].flash
                flash.time = run.time(of: flash.time)
                guard flash.time <= now else {
                    coming.append((index, number, flash))
                    continue
                }
                runs[index].flashes[number].isOver = true
                if !run.flashes[number].isDim { limit.show(at: flash.time) }
            }
        }
        let allowed = limit.allowed(coming.map { ($0.flash, runs[$0.run].cue.name.rank) })
        for (flash, isAllowed) in zip(coming, allowed) { runs[flash.run].flashes[flash.number].isDim = !isAllowed }
    }

    /// Asks whether something that isn't an effect may flash at these moments, soon. If so, they count.
    mutating func reserve(_ times: [Double]) -> Bool {
        limitFlashes()
        guard limit.allowed(times.map { (FlashLimit.Flash(time: $0, amount: 0), .other) }).allSatisfy(\.self) else { return false }
        for time in times { limit.show(at: time) }
        return true
    }

    /// Lets everything that has begun run ahead to its rest phase.
    mutating func cut(at time: Double) {
        for index in runs.indices where runs[index].cut == nil && runs[index].cue.loop == nil {
            let age = runs[index].age(at: time)
            if age > 0, age < runs[index].effect.file.reads { runs[index].cut = (time, age) }
        }
        limitFlashes()
    }

    /// Takes away what began at a time, and with it whatever it was leading up to.
    mutating func callOff(startedAt time: Double) {
        runs.removeAll { $0.cue.loop == nil && abs($0.cue.time - time) < 1e-6 }
    }

    /// Ends the loops that aren't wanted any more.
    mutating func stopLoops(at time: Double, except isWanted: (Loop) -> Bool) {
        for index in runs.indices where runs[index].stop == nil {
            if let loop = runs[index].cue.loop, !isWanted(loop) { runs[index].stop = time }
        }
    }

    mutating func clear() {
        runs = []
        limit = FlashLimit()
    }

    /// Forgets what has ended.
    mutating func update(at time: Double) {
        now = time
        limitFlashes()
        if runs.contains(where: { $0.isOver(at: time) }) { runs.removeAll { $0.isOver(at: time) } }
    }

    // MARK: - Camera and clock

    /// How long the clock has to hold, if a blow falls between two moments.
    mutating func hold(from start: Double, to end: Double) -> Double? {
        guard !isCalm, end - lastHold > 0.5 else { return nil }
        for run in runs where run.cut == nil {
            let ages = (run.age(at: start), run.age(at: end))
            for move in run.effect.file.camera where move.kind == .hold && ages.0 < move.start && ages.1 >= move.start {
                lastHold = end
                return move.life
            }
        }
        return nil
    }

    func jolt(at time: Double) -> Jolt {
        var jolt = Jolt()
        guard !isCalm else { return jolt }
        for run in runs {
            for move in run.effect.file.camera {
                let share = (run.age(at: time) - move.start) / move.life
                guard share >= 0, share < 1 else { continue }
                switch move.kind {
                case .shake: jolt.shake += move.amount * (1 - share) * (1 - share)
                case .push:
                    let left = 1 - share * 4
                    let amount = move.amount * (left > 0 ? 1 - left * left : 0.5 + 0.5 * cos((share - 0.25) / 0.75 * .pi))
                    if amount > jolt.push { (jolt.push, jolt.spot) = (amount, SIMD2(run.cue.place.x, run.cue.place.z)) }
                case .hold, .dim: break
                }
            }
        }
        jolt.shake = min(jolt.shake, 0.08)
        jolt.push = min(jolt.push, 0.2)
        return jolt
    }

    /// The darkness around an effect: its middle, what stays clear, and how dark the rest is.
    func dim(at time: Double) -> SIMD4<Float> {
        var dim = SIMD4<Float>.zero
        guard !isCalm else { return dim }
        for run in runs {
            for move in run.effect.file.camera where move.kind == .dim {
                let share = (run.age(at: time) - move.start) / move.life
                guard share > 0, share < 1 else { continue }
                let amount = move.amount * min(share / 0.2, 1) * min((1 - share) / 0.4, 1)
                if Float(amount) > dim.w {
                    dim = SIMD4(
                        Float(run.cue.place.x), Float(run.cue.place.z), Float(move.radius * run.cue.scale),
                        Float(min(amount, 1)))
                }
            }
        }
        return dim
    }

    // MARK: - Drawing

    /// Puts everything there is to draw into `frame`.
    func fill(_ frame: inout Frame, at time: Double, quality: Int, sight: Sight, score: (Player) -> SIMD3<Double>) {
        frame.numbers.removeAll(keepingCapacity: true)
        frame.draws.removeAll(keepingCapacity: true)
        frame.path.removeAll(keepingCapacity: true)
        let budget = Budget.of(quality: quality)
        var sprites = 0
        // The newest first, so that it is the oldest that goes without.
        for run in runs.reversed() {
            let age = run.age(at: time)
            let strength = run.strength(at: time) * (dimsFlashes ? FlashLimit.share : 1)
            guard age >= 0, strength > 0 else { continue }
            let depth = sight.depth(of: run.cue.place)
            var path: (first: Int, count: Int)?
            for (number, layer) in run.effect.layers.enumerated() {
                let layerAge = age - layer.start
                guard layerAge >= 0, layer.loops || age < layer.end, layer.isCalm || !isCalm,
                      frame.numbers.count < Self.mostLayers else { continue }
                let instances = layer.count <= 6 ? layer.count : max(6, Int(Double(layer.count) * budget.share))
                guard sprites + instances <= budget.sprites else { continue }
                sprites += instances

                var numbers = layer.numbers
                let place = run.cue.place
                numbers.place = SIMD4(SIMD3<Float>(place), Float(run.cue.scale))
                let aim = switch run.cue.aim {
                case .spot(let spot): spot
                case .score(let player): score(player)
                case nil: place + SIMD3(0, 0, 1)
                }
                numbers.aim = SIMD4(SIMD3<Float>(aim), run.cue.side == .black ? 1 : 2)
                numbers.clock.x = Float(layerAge)
                numbers.kind.y = Float((run.seed + Double(number) * 0.381966).truncatingRemainder(dividingBy: 1))
                numbers.kind.z = Float(instances)
                // Someone who asked for dim lights has them already.
                numbers.sheet.w = Float(strength * (!dimsFlashes && !layer.isOver && run.isDim(layer.flash, isMark: layer.isCalm) ? FlashLimit.share : 1))
                if path == nil {
                    let count = min(run.cue.path.count, Self.mostPathPoints - frame.path.count)
                    path = (frame.path.count, count)
                    for spot in run.cue.path.prefix(count) { frame.path.append(SIMD4(Float(spot.x), 0, Float(spot.y), 0)) }
                }
                numbers.path = SIMD4(
                    Float(path?.first ?? 0), Float(path?.count ?? 0),
                    Float(run.cue.side == .black ? layer.rows.vigil : layer.rows.brood), 1)
                frame.draws.append(Frame.Draw(
                    index: frame.numbers.count, vertices: layer.vertices, instances: instances, isOver: layer.isOver,
                    depth: depth))
                frame.numbers.append(numbers)
            }
        }
        frame.draws.sort { a, b in
            if a.isOver != b.isOver { return a.isOver }
            return a.depth == b.depth ? a.index < b.index : a.depth > b.depth
        }
    }

    /// The strongest lights, strongest first.
    func lamps(at time: Double, quality: Int) -> [Lamp] {
        guard !runs.isEmpty else { return [] }
        var lamps: [(lamp: Lamp, power: Double)] = []
        for run in runs {
            let age = run.age(at: time)
            for light in run.effect.lights {
                var share = (age - light.file.start) / light.file.life
                if light.file.loop, share > 0 { share = share.truncatingRemainder(dividingBy: 1) }
                guard share >= 0, share < 1 else { continue }
                var power = light.file.power.value(at: share) * run.strength(at: time)
                if run.isDim(light.flash) { power *= FlashLimit.lightShare }
                if dimsFlashes { power = min(power * FlashLimit.share, FlashLimit.power / 2) }
                guard power > 0.01 else { continue }
                let color = run.cue.side == .black ? light.colors.vigil : light.colors.brood
                let place = run.cue.place + SIMD3(0, light.file.height * run.cue.scale, 0)
                lamps.append((
                    Lamp(
                        place: SIMD4(SIMD3<Float>(place), Float(light.file.radius * run.cue.scale)),
                        color: SIMD4(color * Float(power), 0)), power))
            }
        }
        lamps.sort { $0.power > $1.power }
        return lamps.prefix(Budget.of(quality: quality).lamps).map(\.lamp)
    }

    /// Adds the solid pieces that fly about.
    /// `kinds` says how many models there are of each.
    func addDebris(
        to units: inout [PlacedUnit], at time: Double, kinds: [EffectFile.Debris.Model: Int] = [:]
    ) {
        guard !isCalm else { return }
        var left = Self.mostDebris
        for run in runs.reversed() {
            let age = run.age(at: time)
            for (number, debris) in run.effect.file.debris.enumerated() where left > 0 {
                guard age > debris.start, age < debris.start + debris.life.most else { continue }
                for index in 0..<min(debris.count, left) {
                    let dice = Dice(seed: run.seed, layer: number, index: index)
                    guard let instance = debris.piece(index, age: age - debris.start, dice, cue: run.cue) else { continue }
                    units.append(PlacedUnit(model: .debris(debris.model, index % max(1, kinds[debris.model] ?? 1)), instance: instance))
                    left -= 1
                }
            }
        }
    }
}

/// Numbers that look random and are the same every time.
private nonisolated struct Dice {
    let seed: Double
    let layer: Int
    let index: Int

    func roll(_ salt: UInt64) -> Double {
        Point(column: index + layer * 97, row: Int(seed * 1_000_003)).chance(salt)
    }
}

private nonisolated extension EffectFile.Debris {
    private static let gravity = 9.8

    /// Where one piece is, some time after it broke off. Nil once it is gone. The same curves as
    /// `fly` in tools/lookdev/effects.js.
    func piece(_ index: Int, age: Double, _ dice: Dice, cue: EffectPlayer.Cue) -> UnitInstance? {
        let life = life.value(at: dice.roll(1))
        guard age < life else { return nil }
        let middle = SIMD2(cue.place.x, cue.place.z)
        let ahead = cue.aim.flatMap { aim -> SIMD2<Double>? in
            guard case .spot(let spot) = aim else { return nil }
            return SIMD2(spot.x, spot.z) - middle
        } ?? .zero
        let angle = 2 * Double.pi * (Double(index) + dice.roll(2)) / Double(count)
        var way = SIMD2(cos(angle), sin(angle))
        let reach = radius * cue.scale
        var spot = middle
        /// How far it can fly inwards.
        var inside = 0.0
        switch from {
        case .point: break
        case .disc, .sphere: inside = dice.roll(3).squareRoot() * reach
        case .ring: inside = reach
        case .box: inside = (0.4 + 0.6 * dice.roll(3)) * reach
        case .line: spot += ahead * dice.roll(3)
        case .path: if !cue.path.isEmpty { spot = cue.path[index % cue.path.count] }
        }
        spot += way * inside
        if lean > 0 {
            let far = (ahead * ahead).sum().squareRoot()
            way += ((far > 0 ? ahead / far : .zero) - way) * lean
        }

        let size = size.value(at: dice.roll(4)) * cue.scale
        let speed = speed.value(at: dice.roll(5)) * cue.scale
        let up = (up * (0.65 + 0.7 * dice.roll(6))).clamped(to: 0...1)
        let along = max((way * way).sum().squareRoot() * (1 - up), 0.0001)
        let whole = (along * along + up * up).squareRoot()
        let (rise, run) = (up / whole * speed, along / whole * speed)

        // Up and down, a small hop, and then it lies.
        let landing = 2 * rise / Self.gravity + 0.04
        let hop = landing * 0.38
        let air = min(age, landing)
        let after = (age - landing).clamped(to: 0...hop)
        var height = 0.0
        if age < landing {
            height = max(0, rise * age - Self.gravity * age * age / 2)
        } else if after < hop {
            height = Self.gravity * after * (hop - after) / 2
        }
        // Sinks into the ground at the end.
        let sinking = ((age - life + 0.45) / 0.45).clamped(to: 0...1)
        height += size * 0.28 - sinking * sinking * size * 1.2
        spot += way * (inward ? -min(run * air, inside) : run * (air + after * 0.45))

        func turn(_ salt: UInt64) -> Double {
            let spin = spin.value(at: dice.roll(salt)) * .pi / 180 * (air + after * 0.5)
            return (dice.roll(salt + 1) < 0.5 ? -spin : spin) + dice.roll(salt + 2) * 6
        }
        var instance = UnitInstance()
        instance.place = SIMD4(
            Float(spot.x), Float(cue.place.y + height), Float(spot.y), Float(dice.roll(7) * 2 * .pi))
        instance.pose = SIMD4(Float(turn(8)), Float(turn(11)), 1, Float(size))
        instance.look = SIMD4(0, Float(dice.roll(14)), 0, Float(glow * exp(-age * 2.2)))
        return instance
    }
}
