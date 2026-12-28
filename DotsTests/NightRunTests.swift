import Foundation
import Testing
@testable import Dots

struct NightRunTests {
    // MARK: - From dusk to the end

    /// Plays whole nights by chance and checks every offer on the way.
    @Test(arguments: 0..<24)
    func nightsAreFairAndAlwaysEnd(batch: Int) throws {
        for number in 0..<4 {
            let seed = UInt64(batch * 4 + number)
            var chance = SeededRandom(seed: seed)
            var run = NightRun(
                seed: seed, level: 1 + Int(seed % 5), fallenLords: seed % 3 == 0 ? Set(1...9) : [],
                knownOaths: seed % 4 == 1 ? Set(Oath.allCases) : [])
            var answers = 0
            while !run.isOver, answers < 200 {
                answers += 1
                try checkOffers(of: run)
                let copy = try JSONDecoder().decode(NightRun.self, from: JSONEncoder().encode(run))
                #expect(copy == run)
                #expect(copy.phase == run.phase)
                try answer(&run, using: &chance)
            }
            #expect(run.isOver, "seed \(seed) got stuck at step \(run.step)")
            #expect((run.phase == .lost) == (run.banners == 0))
        }
    }

    private func checkOffers(of run: NightRun) throws {
        #expect((0...run.mostBanners).contains(run.banners))
        switch run.phase {
        case .firstSkill(let skills):
            #expect(Set(skills).count == 3)
            #expect(!skills.contains(.ghost) && !skills.contains(.suicide), "they need a prisoner")
        case .roads(let roads):
            #expect((1...3).contains(run.skills.count))
            if run.step == NightRun.giantStep {
                #expect(roads.map(\.encounter) == [.giant])
            } else if run.step % 3 == 2 {
                #expect(roads.map(\.trial) == [run.lords[run.watch]])
            } else {
                #expect(roads.count == 2)
                #expect(roads.contains { $0.encounter == .clash }, "a storm is never the only way")
                #expect(Set(roads.map(\.field)).count == 2)
                #expect(roads.contains { $0.gift == .skill })
                let before = run.history.last { $0.step < run.step }?.field
                #expect(!roads.contains { $0.field == before || $0.field == run.lord?.field || $0.field == .hill })
            }
            for road in roads {
                let field = Field.named(road.field)
                #expect(road.opening.keys.allSatisfy { field.contains($0) && !field.fallen.contains($0) })
                #expect(road.opening.count == (road.encounter == .outnumbered ? 2 : 0))
                #expect(road.opening.values.allSatisfy { $0 == .red })
                #expect(Set(road.skills).count == road.skills.count)
            }
        case .battle(let options):
            #expect(options.night && options.opponent == .computer)
            #expect(!options.skills.isEmpty)
            #expect(options.oaths.allSatisfy { $0.skill.map(options.skills.contains) ?? true })
            #expect(Set(try #require(options.cooldowns).keys) == Set(options.skills))
            #expect(options.skills.count == run.skills.count)
        case .gifts(let gifts):
            #expect(gifts.count == 3 || gifts.count == 5)
            #expect(Set(gifts).count == gifts.count)
            #expect(gifts.contains { $0.kind == .skill })
            for gift in gifts {
                switch gift {
                case .skill(let skill): #expect(!run.skills.contains(skill))
                case .oath(let oath):
                    #expect(!run.oaths.contains(oath))
                    #expect(run.isAwake(oath), "it could be used at once")
                }
            }
        case .won, .lost: Issue.record("the night is over")
        }
    }

    private func answer(_ run: inout NightRun, using chance: inout SeededRandom) throws {
        switch run.phase {
        case .firstSkill(let skills):
            let skill = try #require(skills.randomElement(using: &chance))
            let isTaken = run.choose(firstSkill: skill)
            #expect(isTaken)
        case .roads(let roads):
            let isTaken = run.choose(road: Int.random(in: roads.indices, using: &chance))
            #expect(isTaken)
        case .battle(let options):
            // A real match now and then. The others are quick, and won often enough to see dawn.
            let board = switch Int.random(in: 0..<8, using: &chance) {
            case 0: playOut(options.board, using: &chance)
            case 1: try board(wonBy: .red)
            default: try board(wonBy: .black, holding: Int.random(in: 1...2, using: &chance))
            }
            let isDone = run.finish(board: board)
            #expect(isDone)
        case .gifts(let gifts):
            let old = run.skills.randomElement(using: &chance)
            let isTaken = Int.random(in: 0..<6, using: &chance) == 0
                ? run.skipGift()
                : run.choose(gift: Int.random(in: gifts.indices, using: &chance), replacing: old)
            #expect(isTaken)
        case .won, .lost: break
        }
    }

    // MARK: - Chance

    @Test func theSameSeedMakesTheSameOffers() throws {
        for seed in 0..<15 as Range<UInt64> {
            var (one, two) = (NightRun(seed: seed), NightRun(seed: seed))
            for run in 0..<40 where !one.isOver {
                #expect(one.phase == two.phase, "answer \(run)")
                var chance = SeededRandom(seed: seed + 5)
                try answer(&one, using: &chance)
                chance = SeededRandom(seed: seed + 5)
                try answer(&two, using: &chance)
            }
            #expect(one == two)
        }
        #expect(Set((0..<40).map { NightRun(seed: $0).lords }).count > 10)
    }

    @Test func newLordsComeFirst() {
        for seed in 0..<30 as Range<UInt64> {
            #expect(NightRun(seed: seed, fallenLords: [1, 2, 4, 6, 7, 8]).lords == [3, 5, 9])
        }
    }

    // MARK: - Winning and losing

    @Test func aLostRoadLiesBehindButALordBarsTheWay() throws {
        var run = try nightAtTheRoads()
        run.choose(road: 0)
        run.finish(board: try board(wonBy: .red))
        #expect(run.step == 1 && run.banners == 2 && run.ownFallen)
        guard case .roads(let roads) = run.phase else { Issue.record("no gift for a defeat"); return }
        #expect(roads.count == 2)

        try win(&run)
        #expect(run.step == 2 && !run.ownFallen)
        guard case .roads(let lord) = run.phase else { Issue.record(); return }
        run.choose(road: 0)
        run.finish(board: try board(wonBy: .red))
        #expect(run.step == 2 && run.banners == 1)
        #expect(run.phase == .roads(lord), "he waits where he was")
        run.choose(road: 0)
        run.finish(board: try board(wonBy: .red))
        #expect(run.phase == .lost && run.isOver && run.history.count == 4)
    }

    @Test func aBannerRisesWithBothFallen() throws {
        let both = try board(holding: 2)
        var run = try nightAtTheRoads()
        run.choose(road: 0)
        run.finish(board: both)
        #expect(run.banners == 3, "there is no fourth")
        #expect(run.broughtHome == 2)
        run.skipGift()
        run.choose(road: 0)
        run.finish(board: try board(wonBy: .red))
        #expect(run.banners == 2)
        run.choose(road: 0)
        run.finish(board: try board(holding: 1))
        #expect(run.banners == 2 && run.broughtHome == 3)
        run.skipGift()
        run.choose(road: 0)
        run.finish(board: both)
        #expect(run.banners == 3 && run.broughtHome == 5)
    }

    @Test func dawnComesAfterTheThirdLordOrTheGiant() throws {
        var run = try nightAtTheRoads()
        while !run.isOver { try win(&run) }
        #expect(run.phase == .won && run.history.count == 9)
        #expect(!run.endsWithGiant)

        run = try nightAtTheRoads(fallenLords: Set(1...9))
        #expect(run.endsWithGiant)
        while run.step < NightRun.giantStep { try win(&run) }
        run.choose(road: 0)
        guard case .battle(let options) = run.phase else { Issue.record(); return }
        #expect(options.encounter == .giant && options.level == .master && options.field == .hill && options.target == 5)
        #expect(options.board.colossus.count == 9)
        run.finish(board: try board(wonBy: .black))
        #expect(run.phase == .won && run.history.count == 10)
    }

    @Test func answersThatDontFitChangeNothing() throws {
        var run = NightRun(seed: 4)
        let dusk = run
        var answers = [run.choose(firstSkill: .ghost), run.choose(road: 0), run.choose(gift: 0), run.skipGift()]
        answers.append(run.finish(board: try board(wonBy: .black)))
        #expect(!answers.contains(true))
        #expect(run == dusk)

        run = try nightAtTheRoads()
        answers = [run.choose(road: 2), run.choose(road: -1)]
        run.choose(road: 1)
        let battle = run
        answers.append(run.finish(board: Board(field: .named(.span))))
        #expect(!answers.contains(true))
        #expect(run == battle)
    }

    // MARK: - Skills and oaths

    @Test func aFourthSkillReplacesOne() throws {
        var run = try nightAtTheRoads()
        while !run.isLoadoutFull {
            run.choose(road: 0)
            run.finish(board: try board(wonBy: .black))
            guard case .gifts(let gifts) = run.phase else { Issue.record(); return }
            run.choose(gift: try #require(gifts.firstIndex { $0.kind == .skill }))
        }
        run.choose(road: 0)
        run.finish(board: try board(wonBy: .black))
        guard case .gifts(let gifts) = run.phase else { Issue.record(); return }
        let index = try #require(gifts.firstIndex { $0.kind == .skill })
        let old = run.skills[1]
        let answers = [run.choose(gift: index), run.choose(gift: index, replacing: old)]
        #expect(answers == [false, true], "it must say which one goes")
        #expect(run.skills.count == 3 && !run.skills.contains(old))
        #expect(Set(run.cooldowns.keys) == Set(run.skills))
    }

    @Test func cooldownsCarryOver() throws {
        var run = try nightAtTheRoads()
        let skill = run.skills[0]
        #expect(run.cooldowns == [skill: skill.cooldown / 2], "a new skill is half cooled")
        run.choose(road: 0)
        guard case .battle(let options) = run.phase else { Issue.record(); return }
        var chance = SeededRandom(seed: 1)
        let board = playOut(options.board, using: &chance)
        run.finish(board: board)
        #expect(run.cooldowns[skill] == board.cooldown(of: skill, for: .black))
    }

    @Test func aBeatenLordLeavesHisOath() throws {
        var met = 0
        for seed in 0..<60 as Range<UInt64> {
            var run = NightRun(seed: seed)
            guard case .firstSkill(let skills) = run.phase, let lord = run.lord, skills.contains(lord.skill) else { continue }
            run.choose(firstSkill: lord.skill)
            for _ in 0..<2 {
                run.choose(road: 0)
                run.finish(board: try board(wonBy: .black))
                run.skipGift()
            }
            run.choose(road: 0)
            run.finish(board: try board(wonBy: .black))
            guard case .gifts(let gifts) = run.phase else { Issue.record(); return }
            let oath = try #require(NightRun.oath(of: lord.id))
            #expect(gifts.contains(.oath(oath)))
            met += 1
        }
        #expect(met > 5)
    }

    /// "Mostly oaths" and "mostly skills" are true whenever a road says so.
    @Test(arguments: 0..<4)
    func roadsKeepTheirPromise(batch: Int) throws {
        let won = try board(wonBy: .black)
        var oathRoads = 0
        for seed in UInt64(batch * 1_000)..<UInt64(batch * 1_000 + 1_000) {
            var chance = SeededRandom(seed: seed)
            var run = NightRun(
                seed: seed, fallenLords: seed % 4 == 0 ? Set(1...9) : [],
                knownOaths: seed % 3 == 0 ? Set(Oath.allCases) : [])
            while !run.isOver {
                guard case .roads(let roads) = run.phase else {
                    try answer(&run, using: &chance)
                    continue
                }
                let index = Int.random(in: roads.indices, using: &chance)
                run.choose(road: index)
                run.finish(board: won)
                guard case .gifts(let gifts) = run.phase else { continue }
                let road = roads[index]
                let kept = gifts.count { $0.kind == road.gift }
                #expect(gifts.count == road.giftCount && kept * 2 > gifts.count, "seed \(seed), step \(run.step)")
                if road.gift == .oath { oathRoads += 1 }
            }
        }
        #expect(oathRoads > 1_000, "oaths are still offered")
    }

    @Test func aLordsEveFindsAllSkillsReady() throws {
        var met = 0
        for seed in 0..<60 as Range<UInt64> {
            var run = try nightAtTheRoads(seed: seed)
            run.choose(road: 0)
            run.finish(board: try board(wonBy: .black))
            guard case .gifts(let gifts) = run.phase, let index = gifts.firstIndex(of: .oath(.lordsEve)) else { continue }
            run.choose(gift: index)
            run.choose(road: 0)
            guard case .battle(let road) = run.phase else { Issue.record(); return }
            #expect(road.cooldowns == run.cooldowns)
            run.finish(board: try board(wonBy: .black, skills: run.skills))
            run.skipGift()
            run.choose(road: 0)
            guard case .battle(let lord) = run.phase else { Issue.record(); return }
            #expect(lord.cooldowns?.values.allSatisfy { $0 == 0 } == true)
            if run.cooldowns.values.contains(where: { $0 > 0 }) { met += 1 }
        }
        #expect(met > 2)
    }

    // MARK: - Harder nights

    @Test func eachLevelAddsSomething() throws {
        var lords: [Int: [MatchOptions]] = [:]
        for level in NightRun.levels {
            var run = try nightAtTheRoads(level: level)
            #expect(run.banners == (level >= 4 ? 2 : 3) && run.mostBanners == 3)
            for step in 0..<9 {
                run.choose(road: 0)
                guard case .battle(let options) = run.phase else { Issue.record(); return }
                if options.encounter == .lord {
                    #expect(options.first == options.trial?.first)
                    lords[level, default: []].append(options)
                } else {
                    #expect((options.first == .red) == (level == 5))
                    #expect(options.level == (step < 3 && level < 3 ? .easy : step >= 6 && level == 5 ? .master : .hard))
                }
                run.finish(board: try board(wonBy: .black))
                run.skipGift()
            }
        }
        let skills = lords.mapValues { $0.map { $0.redSkills?.count ?? 0 } }
        let first = try #require(skills[1])
        try #require(first.count == 3)
        for level in 2...5 { #expect(skills[level] == first.map { level >= 3 ? $0 + 1 : $0 }) }
        #expect(lords[1]?.map(\.level) == [.easy, .hard, .master])
        for level in 2...5 { #expect(lords[level]?.map(\.level) == [.hard, .hard, .master]) }
        #expect(NightRun(seed: 1, level: 99).level == 5 && NightRun(seed: 1, level: 0).level == 1)
    }

    // MARK: - Damage

    @Test func damagedRunsNeverCrash() throws {
        var chance = SeededRandom(seed: 9)
        for seed in 0..<30 as Range<UInt64> {
            var run = NightRun(seed: seed, fallenLords: Set(1...9))
            for _ in 0..<Int(seed % 20) where !run.isOver { try answer(&run, using: &chance) }
            let data = try JSONEncoder().encode(run)
            for _ in 0..<60 {
                var copy = data
                for _ in 0..<Int.random(in: 1...3, using: &chance) {
                    copy[Int.random(in: copy.indices, using: &chance)] = UInt8.random(in: 32...126, using: &chance)
                }
                guard var read = try? JSONDecoder().decode(NightRun.self, from: copy), !read.isOver else { continue }
                try answer(&read, using: &chance)
            }
        }
    }

    @Test(arguments: [
        (#""version":2"#, #""version":1"#), (#""level":1"#, #""level":6"#), (#""step":0"#, #""step":10"#),
        (#""step":0"#, #""step":-1"#), (#""banners":3"#, #""banners":4"#), (#""banners":3"#, #""banners":0"#),
        (#""stage":"roads""#, #""stage":"camp""#), (#""stage":"roads""#, #""stage":"battle","road":2"#),
        (#""stage":"roads""#, #""stage":"firstSkill""#),
    ])
    func rejectsUnknownValues(good: String, bad: String) throws {
        let text = String(decoding: try JSONEncoder().encode(try nightAtTheRoads()), as: UTF8.self)
        let damaged = text.replacingOccurrences(of: good, with: bad)
        #expect(damaged != text)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(NightRun.self, from: Data(damaged.utf8)) }
    }

    // MARK: - Storing

    @Test func aNightGoesOnAfterARelaunch() async throws {
        try await withFolder { folder in
            let store = NightStore(folder: folder)
            #expect(!store.begin(level: 1), "the record isn't known yet")
            await store.load()
            #expect(!store.begin(level: 2), "nobody has won a night")
            #expect(store.begin(level: 1, seed: 7))
            var run = try #require(store.run)
            guard case .firstSkill(let skills) = run.phase else { Issue.record(); return }
            run.choose(firstSkill: skills[0])
            run.choose(road: 0)
            store.update(run)
            guard case .battle(let options) = run.phase else { Issue.record(); return }
            var match = MatchRecord(options: options)
            store.update(battle: match, board: match.start)
            #expect(store.battle == nil, "nobody has moved")
            let move = try #require(Field.named(options.field).squares.sorted().first(where: match.start.isLegal))
            match.actions = [.place(move)]
            store.update(battle: match, board: try #require(match.board()))
            #expect(store.battle == match)
            await store.finishWriting()

            let next = NightStore(folder: folder)
            await next.load()
            #expect(next.run == run && next.battle == match)
            next.abandon()
            await next.finishWriting()
            let last = NightStore(folder: folder)
            await last.load()
            #expect(last.run == nil && last.battle == nil)
        }
    }

    @Test func theEndOfABattleIsCountedOnce() async throws {
        try await withFolder { folder in
            let (store, match, board) = try await storeBeforeTheLastMove(in: folder)
            store.update(battle: match, board: board)
            let run = try #require(store.run)
            #expect(run.history.count == 1 && store.battle == nil)
            #expect(store.record.souls == run.broughtHome)
            store.update(battle: match, board: board)
            #expect(store.run == run)
            await store.finishWriting()
            let next = NightStore(folder: folder)
            await next.load()
            #expect(next.run == run && next.record == store.record)
        }
    }

    /// The app may die with the last move saved but the battle not counted.
    @Test func aFinishedBattleIsNeverOffered() async throws {
        try await withFolder { folder in
            let (store, match, _) = try await storeBeforeTheLastMove(in: folder)
            await store.finishWriting()
            let file = MatchFiles(folder: folder).night
            let read = try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any]
            var saved = try #require(read)
            saved["battle"] = try JSONSerialization.jsonObject(with: JSONEncoder().encode(match))
            try JSONSerialization.data(withJSONObject: saved).write(to: file)

            let next = NightStore(folder: folder)
            await next.load()
            #expect(next.battle == nil)
            #expect(next.run?.history.count == 1)
        }
    }

    /// The app may be closed on the last page. It is still there, until the player leaves it.
    @Test(arguments: [Player.black, .red])
    func theEndOfTheNightWaitsForThePlayer(winner: Player) async throws {
        try await withFolder { folder in
            let store = NightStore(folder: folder)
            await store.load()
            store.begin(level: 1, seed: 7)
            var run = try #require(store.run)
            guard case .firstSkill(let skills) = run.phase else { throw CancellationError() }
            run.choose(firstSkill: skills[0])
            while !run.isOver {
                run.choose(road: 0)
                run.finish(board: try board(wonBy: winner))
                run.skipGift()
            }
            store.update(run)
            await store.finishWriting()

            let next = NightStore(folder: folder)
            await next.load()
            #expect(next.run == run && next.battle == nil)
            #expect(next.run?.phase == (winner == .black ? .won : .lost))
            next.abandon()
            await next.finishWriting()

            let last = NightStore(folder: folder)
            await last.load()
            #expect(last.run == nil)
        }
    }

    /// Cooldowns carry over, so a battle can open with a skill. Taken back, it must not return.
    @Test func takingBackTheFirstSkillOfABattleIsSaved() async throws {
        try await withFolder { folder in
            let store = NightStore(folder: folder)
            await store.load()
            store.begin(level: 1, seed: 3)
            var chance = SeededRandom(seed: 5)
            var opening: (model: GameModel, skill: Skill, target: Point)?
            for seed in 0..<4_000 where opening == nil {
                guard var run = store.run, !run.isOver else {
                    store.begin(level: 1, seed: UInt64(seed))
                    continue
                }
                if case .battle(let options) = run.phase {
                    let board = options.board
                    if options.encounter == .outnumbered, board.current == .black,
                       let skill = options.skills.first(where: { board.needsTarget($0) && board.status(of: $0) == .ready }),
                       let target = board.targets(for: skill).min() {
                        opening = (GameModel(options: options), skill, target)
                    } else {
                        let match = playOutRecord(options, using: &chance)
                        store.update(battle: match, board: try #require(match.board()))
                    }
                } else {
                    try answer(&run, using: &chance)
                    store.update(run)
                }
            }
            let (model, skill, target) = try #require(opening)
            store.update(battle: model.record, board: model.board)
            #expect(store.battle == nil, "nobody has moved")
            model.use(skill, at: target)
            store.update(battle: model.record, board: model.board)
            #expect(store.battle?.actions.count == 1)
            model.undo()
            store.update(battle: model.record, board: model.board)
            await store.finishWriting()

            let next = NightStore(folder: folder)
            await next.load()
            #expect(next.battle == MatchRecord(options: model.options))
        }
    }

    @Test func winningANightOpensTheNext() async throws {
        try await withFolder { folder in
            let store = NightStore(folder: folder)
            await store.load()
            store.begin(level: 1, seed: 3)
            var chance = SeededRandom(seed: 5)
            var nights = 0
            while store.record.nightsWon == 0, nights < 4_000 {
                guard var run = store.run, !run.isOver else {
                    nights += 1
                    store.begin(level: 1, seed: UInt64(nights))
                    continue
                }
                if case .battle(let options) = run.phase {
                    let match = playOutRecord(options, using: &chance)
                    store.update(battle: match, board: try #require(match.board()))
                } else {
                    try answer(&run, using: &chance)
                    store.update(run)
                }
            }
            #expect(store.record.nightsWon == 1 && store.record.openLevel == 2)
            #expect(store.record.lordsBeaten.count >= 3)
            #expect(store.begin(level: 2))
            await store.finishWriting()
        }
    }

    @Test(arguments: ["", "{", "[]", "null", "\u{0}\u{1}", #"{"record":3,"run":{},"battle":[]}"#])
    func damagedFilesReadAsEmpty(text: String) async throws {
        try await withFolder { folder in
            try Data(text.utf8).write(to: MatchFiles(folder: folder).night)
            let store = NightStore(folder: folder)
            await store.load()
            #expect(store.run == nil && store.battle == nil && store.record == NightRecord())
            #expect(store.begin(level: 1))
            await store.finishWriting()
        }
    }

    @Test func aDamagedRunLeavesTheRecord() async throws {
        try await withFolder { folder in
            let (store, match, board) = try await storeBeforeTheLastMove(in: folder)
            store.update(battle: match, board: board)
            await store.finishWriting()
            let file = MatchFiles(folder: folder).night
            let text = String(decoding: try Data(contentsOf: file), as: UTF8.self)
            try Data(text.replacingOccurrences(of: #""stage""#, with: #""stgae""#).utf8).write(to: file)
            let next = NightStore(folder: folder)
            await next.load()
            #expect(next.run == nil && next.record == store.record)
        }
    }

    @Test func aBattleOfTheNightLeavesTheDuelAlone() async throws {
        try await withFolder { folder in
            var duel = MatchRecord(options: MatchOptions())
            duel.actions = [.place(Point(column: 0, row: 0))]
            let store = MatchStore(folder: folder)
            store.update(duel, board: try #require(duel.board()))

            let (_, match, board) = try await storeBeforeTheLastMove(in: folder)
            var before = match
            before.actions.removeLast()
            store.update(before, board: try #require(before.board()))
            #expect(store.saved == duel)
            store.update(match, board: board)
            #expect(store.saved == duel)
            #expect(store.history.recent.map(\.isNight) == [true])
            await store.finishWriting()
        }
    }

    // MARK: - Helpers

    private func nightAtTheRoads(seed: UInt64 = 11, level: Int = 1, fallenLords: Set<Int> = []) throws -> NightRun {
        var run = NightRun(seed: seed, level: level, fallenLords: fallenLords)
        guard case .firstSkill(let skills) = run.phase else { throw CancellationError() }
        run.choose(firstSkill: try #require(skills.first))
        return run
    }

    private func win(_ run: inout NightRun) throws {
        run.choose(road: 0)
        run.finish(board: try board(wonBy: .black))
        run.skipGift()
    }

    /// Black or red closes rings round the fallen, while the other wastes time.
    private func board(wonBy winner: Player, holding count: Int = 1, skills: [Skill] = []) throws -> Board {
        let field = Field.named(.span)
        var board = Board(target: count * Board.fallenValue, first: winner, skills: skills, field: field)
        let work = field.fallen.sorted().prefix(count).flatMap(\.sideNeighbors)
        let kept = Set(field.fallen.flatMap(\.sideNeighbors))
        let idle = field.squares.filter { !kept.contains($0) && ($0.row + $0.column) % 2 == 0 && abs($0.row) % 2 == 0 }.sorted()
        for (index, point) in work.enumerated() where !board.isFinished {
            board.place(at: point)
            if !board.isFinished { board.place(at: try #require(idle.filter(board.isLegal).dropFirst(index % 2).first)) }
        }
        #expect(board.winner == winner)
        #expect(board.heldFallen(by: winner).count == count)
        return board
    }

    private func board(holding count: Int) throws -> Board { try board(wonBy: .black, holding: count) }

    private func playOut(_ board: Board, using chance: inout SeededRandom) -> Board {
        var board = board
        while !board.isFinished {
            guard let action = nextAction(on: board, using: &chance), board.apply(action) else { break }
        }
        #expect(board.isFinished)
        return board
    }

    private func playOutRecord(_ options: MatchOptions, using chance: inout SeededRandom) -> MatchRecord {
        var match = MatchRecord(options: options)
        var board = match.start
        while !board.isFinished {
            guard let action = nextAction(on: board, using: &chance), board.apply(action) else { break }
            match.actions.append(action)
        }
        return match
    }

    /// A skill now and then, and otherwise any free square.
    private func nextAction(on board: Board, using chance: inout SeededRandom) -> MatchRecord.Action? {
        let ready = board.skills(of: board.current).filter { board.status(of: $0) == .ready }
        if let skill = ready.randomElement(using: &chance), Int.random(in: 0..<4, using: &chance) == 0 {
            return .use(skill, at: board.needsTarget(skill) ? board.targets(for: skill).sorted().randomElement(using: &chance) : nil)
        }
        let free = (board.field?.squares ?? []).filter(board.isLegal).sorted()
        // Black takes a ring when it happens to see one, so that nights are won too.
        if board.current == .black, let good = free.shuffled(using: &chance).prefix(12).first(where: {
            var next = board
            next.place(at: $0)
            return next.score(for: .black) > board.score(for: .black)
        }) { return .place(good) }
        return free.randomElement(using: &chance).map(MatchRecord.Action.place)
    }

    /// A night in its first battle, with one move left to play, and that battle's end.
    private func storeBeforeTheLastMove(in folder: URL) async throws -> (NightStore, MatchRecord, Board) {
        let store = NightStore(folder: folder)
        await store.load()
        store.begin(level: 1, seed: 21)
        var run = try #require(store.run)
        guard case .firstSkill(let skills) = run.phase else { throw CancellationError() }
        run.choose(firstSkill: skills[0])
        run.choose(road: 0)
        store.update(run)
        guard case .battle(let options) = run.phase else { throw CancellationError() }
        var chance = SeededRandom(seed: 2)
        let match = playOutRecord(options, using: &chance)
        var before = match
        before.actions.removeLast()
        store.update(battle: before, board: try #require(before.board()))
        #expect(store.battle == before)
        return (store, match, try #require(match.board()))
    }

    private func withFolder(_ body: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(folder)
    }
}
