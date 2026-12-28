import Testing
@testable import Dots

struct TrialTests {
    @Test func everySkillHasItsKeeper() {
        #expect(Trial.all.map(\.id) == Array(1...9))
        #expect(Set(Trial.all.map(\.skill)) == Set(Skill.allCases))
        #expect(Set(Trial.all.map(\.keeper)).count == 9)
        #expect(Set(Trial.all.map(\.epithet)).count == 9)
    }

    @Test(arguments: Trial.all)
    func isSound(trial: Trial) {
        #expect(!trial.keeper.isEmpty && !trial.epithet.isEmpty)
        #expect((10..<60).contains(trial.line.count))
        #expect(trial.keeperSkills.first == trial.skill)
        #expect(trial.keeperSkills.count <= Loadout.slotCount)
        #expect(Set(trial.keeperSkills).count == trial.keeperSkills.count)
        #expect((3...8).contains(trial.target))
        #expect(trial.oath?.skill == trial.skill)
        #expect(!trial.line.contains(/\b(dots?|stones|loops?|crossings?|Onyx|Ember)\b/))

        let mood = trial.mood
        #expect(abs((mood.sunDirection * mood.sunDirection).sum() - 1) < 0.001)
        #expect(mood.sunDirection.y > 0.2, "the sun is up")
        #expect((0.6...1.4).contains(mood.sunStrength))
        #expect((0.5...2).contains(mood.fog))
        #expect((0...1).contains(mood.embers))
        for color in [mood.sky, mood.sun] { #expect(color.min() > 0 && color.max() <= 1) }
    }

    @Test func theyGetHarder() {
        let levels = Trial.all.map { ComputerPlayer.Level.allCases.firstIndex(of: $0.level) ?? -1 }
        #expect(levels == levels.sorted())
        #expect(Set(levels).count == 3)
        #expect(Trial.all.count { $0.turnLimit != nil } <= 2)
        #expect(Set(Trial.all.map(\.mood.sunStrength)).count > 4, "each has its own weather")
        for (trial, next) in zip(Trial.all, Trial.all.dropFirst()) { #expect(trial.mood != next.mood && trial.field != next.field) }
    }

    /// Easy never walls by itself, but a Trial is there to teach its skill.
    @Test func aKeeperKnowsItsOwnSkillAtAnyLevel() throws {
        let trial = try #require(Trial.all.first { $0.skill == .wall })
        var board = Board(target: 9, skills: [.wall])
        for (column, row, player) in [
            (0, 0, Player.red), (0, -1, .black), (-1, 0, .black), (7, 7, .red), (1, 0, .black),
        ] {
            board.place(at: Point(column: column, row: row), by: player)
        }
        #expect(board.current == .red)
        let style = MatchOptions(trial: trial, skills: []).style
        #expect(style.favorite == .wall)
        let choice = try #require(ComputerPlayer.bestSkill(on: board, level: .easy, style: style))
        #expect(choice.skill == .wall && choice.target == Point(column: 0, row: 1))
        #expect(ComputerPlayer.bestSkill(on: board, level: .easy) == nil)
    }

    @Test func startsAMatchAgainstTheKeeper() {
        let trial = Trial.all[5]
        let model = GameModel(options: MatchOptions(trial: trial, skills: [.clone]))
        #expect(model.name(of: .red) == trial.keeper)
        #expect(model.name(of: .black) == "You")
        #expect(model.board.target == trial.target)
        #expect(model.board.current == trial.first)
        #expect(model.board.skills(of: .black) == [.clone])
        #expect(model.board.skills(of: .red) == trial.keeperSkills)
        // On his field, with his oath, and his own skill ready from the start.
        #expect(model.board.field == .named(trial.field))
        #expect(model.board.oaths[.red] == Set([trial.oath].compactMap(\.self)))
        #expect(model.board.oaths[.black]?.isEmpty == true)
        #expect(model.board.cooldown(of: trial.skill, for: .red) == 0)
        // The lord moves first here, so the player's skills wait two turns less.
        #expect(trial.first == .red)
        #expect(model.board.cooldown(of: .clone, for: .black) == Skill.clone.startCooldown - Board.secondPlayerLead)
        #expect(model.options.mood.surface == Field.named(trial.field).mood.surface)
        #expect(model.options.mood.sun == trial.mood.sun)
        #expect(!model.hasBeatenTrial)
    }
}

struct TrialProgressTests {
    @Test func opensOneAfterAnother() {
        var progress = TrialProgress()
        #expect(progress.next?.id == 1)
        #expect(progress.isOpen(1))
        #expect(!progress.isOpen(2))
        progress.beat(2)
        #expect(progress.beaten.isEmpty, "a closed Trial can't be won")
        for id in 1...9 {
            #expect(progress.next?.id == id)
            progress.beat(id)
        }
        #expect(progress.next == nil)
        #expect((1...9).allSatisfy(progress.isOpen))
        #expect(!progress.isOpen(0))
        #expect(!progress.isOpen(10))
    }

    @Test func savesAsText() {
        var progress = TrialProgress()
        #expect(progress.rawValue == "")
        for id in 1...4 { progress.beat(id) }
        #expect(progress.rawValue == "1,2,3,4")
        #expect(TrialProgress(rawValue: progress.rawValue) == progress)
        #expect(TrialProgress(rawValue: "") == TrialProgress())
    }

    @Test(arguments: [
        ("nonsense", []), ("1,x,2", [1, 2]), ("0,10,-3,99999999999999999999", []),
        (",,1,,1,", [1]), ("1, 2", [1]), ("{\"beaten\":[1]}", []),
    ])
    func survivesDamage(text: String, beaten: [Int]) {
        #expect(TrialProgress(rawValue: text).beaten == Set(beaten))
    }
}
