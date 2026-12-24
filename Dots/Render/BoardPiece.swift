import Foundation

/// A number on its way from one value to another.
nonisolated struct Track: Equatable, Sendable {
    private var from: Double
    private(set) var target: Double
    private var start = 0.0
    private var duration = 0.0

    init(_ value: Double) {
        from = value
        target = value
    }

    func value(at time: Double) -> Double {
        guard duration > 0 else { return target }
        return from + (target - from) * Easing.smooth((time - start) / duration)
    }

    func isMoving(at time: Double) -> Bool { duration > 0 && time < start + duration }

    /// Does nothing if it is already on its way there.
    mutating func go(to target: Double, at start: Double, over duration: Double) {
        guard target != self.target else { return }
        from = value(at: start)
        self.target = target
        self.start = start
        self.duration = duration
    }

    /// Moves both ends by the same amount.
    mutating func shift(by offset: Double) {
        from += offset
        target += offset
    }

    mutating func settle() { duration = 0 }
}

/// A fighter or a wall as it is drawn.
nonisolated struct Piece: Equatable, Sendable {
    enum Kind: Equatable, Sendable {
        case fighter(Player)
        case wall

        /// What the maps call it.
        var code: Float {
            switch self {
            case .fighter(.black): 1
            case .fighter(.red): 2
            case .wall: 3
            }
        }
    }

    private(set) var kind: Kind
    private(set) var model: UnitModel
    /// Sets it apart from the others: pace, size and phase.
    let seed: Double
    private(set) var isLeaving = false
    private(set) var motion: Motion

    private(set) var presence = Track(1)
    private(set) var turn: Track
    private var linked = Track(0)
    private var captured = Track(0)
    private var ghost = Track(0)
    private var bounty = Track(0)
    /// How far it has sunk into the dark, for whoever has no part in the end of a match.
    private var sunk = Track(0)
    /// How much of it has crumbled to embers, though it is still on the board.
    private var crumbled = Track(0)
    /// Whether a wall is pushing up through the ground, rather than fading in.
    private var rises = false
    /// When its weight last hit the ground.
    private var impact: Double?
    /// What it is turning into, and when.
    private var next: (kind: Kind, model: UnitModel, time: Double)?
    /// Where it looks after a glance, and from when.
    private var nextTurn: (angle: Double, time: Double)?

    /// How deep a wall starts, and how far the Brood is dragged down.
    private static let wallDepth = 1.45
    private static let sinkDepth = 0.35

    static func == (a: Piece, b: Piece) -> Bool {
        a.kind == b.kind && a.model == b.model && a.seed == b.seed && a.isLeaving == b.isLeaving && a.motion == b.motion
            && a.presence == b.presence && a.turn == b.turn && a.linked == b.linked && a.captured == b.captured
            && a.ghost == b.ghost && a.bounty == b.bounty && a.sunk == b.sunk && a.crumbled == b.crumbled && a.impact == b.impact && a.next?.time == b.next?.time
            && a.nextTurn?.angle == b.nextTurn?.angle && a.nextTurn?.time == b.nextTurn?.time
    }

    init(kind: Kind, model: UnitModel, seed: Double, turn: Double) {
        self.kind = kind
        self.model = model
        self.seed = seed
        self.turn = Track(turn)
        motion = Motion(seed: seed)
    }

    var finalKind: Kind { next?.kind ?? kind }
    var isGhost: Bool { ghost.target == 1 }
    var hasBounty: Bool { bounty.target == 1 }
    var isCaptured: Bool { captured.target == 1 }

    // MARK: Coming and going

    /// Leaps in and lands `BoardTiming.fall` later.
    mutating func arrive(at time: Double) {
        presence = Track(0)
        presence.go(to: 1, at: time, over: 0.12)
        motion.play(.arrive, at: time, blend: 0)
        impact = time + BoardTiming.fall
    }

    mutating func appear(at time: Double) {
        presence = Track(0)
        presence.go(to: 1, at: time, over: 0.25)
    }

    mutating func rise(at time: Double) {
        rises = true
        presence = Track(0)
        presence.go(to: 1, at: time, over: BoardTiming.rise)
        impact = time + BoardTiming.rise
    }

    mutating func leave(at time: Double, quickly: Bool) {
        isLeaving = true
        presence.go(to: 0, at: time, over: quickly ? 0.18 : 0.45)
        if quickly { impact = time }
    }

    /// Goes out, and comes back as the other player's.
    mutating func change(to kind: Kind, model: UnitModel, at time: Double) {
        next = (kind, model, time + 0.22)
        presence.go(to: 0, at: time, over: 0.22)
    }

    // MARK: States

    mutating func setGhost(_ isGhost: Bool, at time: Double) { ghost.go(to: isGhost ? 1 : 0, at: time, over: 0.5) }
    mutating func setBounty(_ hasBounty: Bool, at time: Double) { bounty.go(to: hasBounty ? 1 : 0, at: time, over: 0.5) }

    mutating func setSunk(_ isSunk: Bool, at time: Double) { sunk.go(to: isSunk ? 1 : 0, at: time, over: 0.8) }
    mutating func setCrumbled(_ isCrumbled: Bool, at time: Double) {
        crumbled.go(to: isCrumbled ? 1 : 0, at: time, over: 0.8)
    }

    /// Turns to stone from the feet up, or comes back to life.
    mutating func setCaptured(_ isCaptured: Bool, at time: Double, clips: UnitClips) {
        guard isCaptured != self.isCaptured else { return }
        captured.go(to: isCaptured ? 1 : 0, at: time, over: 0.4)
        if isCaptured { motion.freeze(at: time + 0.12) } else { motion.thaw(at: time, clips: clips) }
    }

    /// Part of a ring from some time on.
    mutating func setLinked(_ isLinked: Bool, at time: Double) {
        linked.go(to: isLinked ? 1 : 0, at: time, over: 0.3)
        motion.setLinked(isLinked, at: time)
    }

    mutating func play(_ clip: UnitClip.Name, at time: Double) { motion.play(clip, at: time) }
    mutating func stopCheering(at time: Double) {
        if motion.clip == .cheer { motion.rest(at: time) }
    }

    /// Turns the short way round.
    mutating func face(_ angle: Double, at time: Double) {
        nextTurn = nil
        let offset = (angle - turn.target).remainder(dividingBy: 2 * .pi)
        guard abs(offset) > 0.001 else { return }
        turn.go(to: turn.target + offset, at: time, over: 0.35)
    }

    /// Looks one way for a moment, and then another.
    mutating func glance(at angle: Double, from start: Double, until end: Double, then rest: Double) {
        face(angle, at: start)
        nextTurn = (rest, end)
    }

    /// Turns along with its 3×3 box, a quarter clockwise.
    mutating func turnWithBox() { turn.shift(by: -.pi / 2) }

    // MARK: Time

    mutating func update(at time: Double, isStill: Bool, clips: (UnitModel) -> UnitClips) {
        if let next, time >= next.time {
            kind = next.kind
            model = next.model
            self.next = nil
            if isStill { appear(at: next.time) } else { arrive(at: next.time) }
        }
        if let nextTurn, time >= nextTurn.time { face(nextTurn.angle, at: nextTurn.time) }
        motion.update(at: time, clips: clips(model))
    }

    /// Ends every movement at once. `keepingClip` leaves a cheer alone.
    mutating func settle(keepingClip: Bool = false) {
        if let next {
            kind = next.kind
            model = next.model
            self.next = nil
            presence = Track(1)
        }
        if let nextTurn { face(nextTurn.angle, at: nextTurn.time) }
        presence.settle()
        turn.settle()
        linked.settle()
        captured.settle()
        ghost.settle()
        bounty.settle()
        sunk.settle()
        crumbled.settle()
        if !keepingClip { motion.settle() }
        impact = nil
    }

    func isMoving(at time: Double) -> Bool {
        next != nil || nextTurn != nil || [presence, turn, linked, captured, ghost, bounty, sunk, crumbled].contains { $0.isMoving(at: time) }
            || motion.isMoving(at: time) || flash(at: time) > 0 || impact.map { time < $0 } ?? false
    }

    private func flash(at time: Double) -> Double {
        guard let impact, time >= impact else { return 0 }
        let flash = exp((impact - time) / 0.2)
        return flash > 0.01 ? flash : 0
    }

    // MARK: Drawing

    func cellA(at time: Double) -> SIMD4<Float> {
        SIMD4(
            kind.code, Float(shown(at: time)), Float(captured.value(at: time)),
            Float(ghost.value(at: time)))
    }

    func cellB(at time: Double) -> SIMD4<Float> {
        SIMD4(Float(bounty.value(at: time)), Float(flash(at: time)), -Float(sunk.value(at: time)), 0)
    }

    private func shown(at time: Double) -> Double { presence.value(at: time) * (1 - crumbled.value(at: time)) }

    func unit(at spot: SIMD2<Double>, time: Double, isStill: Bool, clips: UnitClips) -> PlacedUnit {
        let shown = shown(at: time)
        var height = 0.0
        var opacity = shown
        var instance = UnitInstance()
        instance.pose.w = Float(1.05 + 0.08 * seed)
        instance.look = SIMD4(0, Float(seed), Float(flash(at: time)), 0)
        switch kind {
        case .fighter(let player):
            let pose = motion.pose(at: time, clips: clips, isStill: isStill)
            instance.pose = SIMD4(pose, instance.pose.w)
            instance.look.x = kind.code
            let sunk = sunk.value(at: time)
            instance.look.w = Float(linked.value(at: time) * (1 - sunk) - sunk)
            if isLeaving, player == .red { height = -Self.sinkDepth * (1 - shown) }
        case .wall:
            instance.pose.w = 1
            if rises, !isLeaving {
                height = -Self.wallDepth * (1 - shown)
                opacity = 1
            }
        }
        instance.place = SIMD4(Float(spot.x), Float(height), Float(spot.y), Float(turn.value(at: time)))
        instance.state = SIMD4(
            Float(captured.value(at: time)), Float(ghost.value(at: time)), Float(bounty.value(at: time)), Float(opacity))
        return PlacedUnit(model: model, instance: instance)
    }
}
