import Observation

/// Leads the player through a night: dusk, the roads, the battles, the gifts, and dawn. It
/// turns the answers given on the screens into moves of the `NightRun`, and saves each one.
@Observable
final class NightFlow {
    let store: NightStore
    /// The road chosen on the map, by its place in the list.
    var road = 0
    /// The level picked at dusk.
    var level = 1

    init(store: NightStore = NightStore()) {
        self.store = store
    }

    var run: NightRun? { store.run }

    /// Whether there is a night to go on with.
    var isUnderway: Bool { run.map { !$0.isOver } ?? false }

    /// Everything the menus offer beyond the seven usual fields waits for the ninth lord to fall.
    var hasMetGiant: Bool { store.record.lordsBeaten.count == Trial.all.count }

    /// The roads to choose from, or the one already taken if its battle hasn't been fought.
    var roads: [Road] {
        switch run?.phase {
        case .roads(let roads): roads
        case .battle(let options): [Road(to: options)]
        default: []
        }
    }

    /// Who stands behind the words.
    enum Scene: Equatable {
        /// The islands ahead.
        case road
        case lord(Trial)
        /// The last lord of the night, in stone against the first light.
        case dawn(Trial)
        /// The soldier before the giant, in some light.
        case title(StageMood)
    }

    var scene: Scene {
        switch run?.phase {
        case .roads, .battle:
            if let id = roads.first?.trial, let lord = Trial.all.first(where: { $0.id == id }) { return .lord(lord) }
            return roads.first?.encounter == .giant ? .title(.lastLight) : .road
        // The light of the giant's scene is his own fire, so there is no dawn in it.
        case .won: return run?.lordsBehind.last.map(Scene.dawn) ?? .title(.standard)
        case .lost: return .title(.lastLight)
        case .firstSkill, .gifts, nil: return .title(.standard)
        }
    }

    /// The night as the stage draws it: what is behind, the roads, and what lies ahead. The
    /// roads are numbered by their place in the list, like `road`.
    var islands: RoadScene? {
        guard let run, !roads.isEmpty else { return nil }
        var islands = roads.enumerated().map { index, road in
            RoadIsland(
                id: index, field: road.field, step: run.step, lane: roads.count < 2 ? 0 : index * 2 - 1, state: .open,
                trial: road.trial, isGiant: road.encounter == .giant)
        }
        // A lord who had to be fought again stands on one island only, as he was left.
        let fought = Dictionary(run.history.map { ($0.step, $0) }) { $1 }
        for battle in fought.values.sorted(by: { $0.step < $1.step }) where battle.step < run.step {
            islands.append(RoadIsland(
                id: 100 + battle.step, field: battle.field, step: battle.step, lane: 0,
                state: battle.step == run.step - 1 ? .here : battle.isWon ? .passed : .lost,
                trial: battle.trial, isGiant: false))
        }
        // Dusk: the army stands on the hill it set out from.
        if run.step == 0 {
            islands.append(RoadIsland(
                id: 99, field: .hill, step: -1, lane: 0, state: .here, trial: nil, isGiant: false))
        }
        for step in (run.step + 1)..<max(run.step + 2, NightRun.giantStep) {
            let lord = step % 3 == 2 ? Trial.all.first { $0.id == run.lords[step / 3] } : nil
            islands.append(RoadIsland(
                id: 200 + step, field: lord?.field ?? .span, step: step, lane: 0, state: .ahead, trial: lord?.id, isGiant: false))
        }
        return RoadScene(islands: islands, focus: road)
    }

    // MARK: - Answers

    func begin(trials: TrialProgress) {
        road = 0
        store.begin(level: min(level, store.record.openLevel), trials: trials)
    }

    func take(firstSkill skill: Skill) { change { $0.choose(firstSkill: skill) } }

    func take(gift index: Int, leaving skill: Skill?) { change { $0.choose(gift: index, replacing: skill) } }

    func skipGift() { change { $0.skipGift() } }

    /// Goes down the chosen road, or back into the battle left there.
    func battle() -> GameModel? {
        if case .roads(let roads) = run?.phase { change { $0.choose(road: min(road, roads.count - 1)) } }
        guard case .battle(let options) = run?.phase else { return nil }
        return store.battle.flatMap(GameModel.init(record:)) ?? GameModel(options: options)
    }

    func end() {
        store.abandon()
        level = store.record.openLevel
    }

    private func change(_ answer: (inout NightRun) -> Bool) {
        guard var run, answer(&run) else { return }
        road = 0
        store.update(run)
    }
}

extension StageMood {
    /// Before the giant climbs, and after the last banner fell: hardly any light at all.
    static let lastLight = StageMood(
        sky: SIMD3(0.30, 0.36, 0.48), sun: SIMD3(0.9, 0.5, 0.3), sunDirection: SIMD3(-0.4, 0.26, -0.88),
        sunStrength: 0.6, fog: 1.4, embers: 0.35)
    /// The night is over: a low, pale sun and clean air.
    static let dawn = StageMood(
        sky: SIMD3(0.56, 0.62, 0.72), sun: SIMD3(1, 0.88, 0.70), sunDirection: SIMD3(0.5, 0.42, -0.76),
        sunStrength: 1.3, fog: 0.8, embers: 0)
}

nonisolated extension Road {
    /// The road behind a battle that has begun. Its gifts aren't known any more, so it promises none.
    init(to battle: MatchOptions) {
        self.init(
            field: battle.field, encounter: battle.encounter, trial: battle.trial?.id, gift: .skill, giftCount: 0,
            target: battle.target, level: battle.level, skills: battle.redSkills ?? [], oath: battle.redOaths.first,
            opening: battle.opening)
    }
}

nonisolated extension NightRun {
    /// The lords beaten this night, in order.
    var lordsBehind: [Trial] { trials(history.filter(\.isWon).compactMap(\.trial)) }

    /// The lords still to come, in order.
    var lordsAhead: [Trial] { trials(Array(lords.dropFirst(lordsBehind.count))) }

    private func trials(_ ids: [Int]) -> [Trial] { ids.compactMap { id in Trial.all.first { $0.id == id } } }
}
