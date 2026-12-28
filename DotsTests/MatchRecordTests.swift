import Foundation
import Testing
@testable import Dots

struct MatchRecordTests {
    // MARK: - Replaying

    @Test(arguments: 0..<25)
    func randomMatchesReplayExactly(seed: UInt64) throws {
        var random = SeededRandom(seed: seed)
        let (record, boards) = playRandomMatch(actions: 140, using: &random)
        #expect(record.actions.count == boards.count)

        let copy = try JSONDecoder().decode(MatchRecord.self, from: JSONEncoder().encode(record))
        #expect(copy == record)
        #expect(copy.board() == boards.last)

        let replay = try #require(MatchReplay(copy))
        #expect(replay.map(\.board) == boards)
    }

    @Test func everyActionIsCoveredByRandomMatches() {
        var used: Set<Skill> = []
        var missed = 0
        var finished = 0
        for seed in 0..<25 as Range<UInt64> {
            var random = SeededRandom(seed: seed)
            let (record, boards) = playRandomMatch(actions: 140, using: &random)
            if boards.last?.isFinished == true { finished += 1 }
            for action in record.actions {
                switch action {
                case .use(let skill, _): used.insert(skill)
                case .missTurn: missed += 1
                case .place: break
                }
            }
        }
        #expect(used == Set(Skill.allCases))
        #expect(missed > 0)
        #expect(finished > 0)
    }

    @Test func savesEveryOption() throws {
        let trial = try #require(Trial.all.first { $0.turnLimit != nil })
        let all = [
            MatchOptions(),
            MatchOptions(opponent: .friend, target: 12, first: .red, skills: Skill.allCases, redSkills: []),
            MatchOptions(opponent: .computer, level: .master, skills: [.wall], turnLimit: MatchOptions.frenzyLimit),
            MatchOptions(trial: trial, skills: [.clone, .bomb]),
            MatchOptions(
                opponent: .computer, skills: [.wall, .twist], redSkills: [.ghost], field: .lake,
                oaths: [.obrem, .greatCircle], redOaths: [.ulvenne], cooldowns: [.wall: 0, .twist: 7],
                opening: [Point(column: 1, row: 1): .red, Point(column: -1, row: 1): .black],
                encounter: .outnumbered, night: true, banners: 2, mostBanners: 3, ownFallen: true),
        ]
        for options in all {
            let record = MatchRecord(options: options)
            let copy = try JSONDecoder().decode(MatchRecord.self, from: JSONEncoder().encode(record))
            #expect(copy.options == options)
        }
    }

    @Test func aLongMatchIsSmall() throws {
        var random = SeededRandom(seed: 7)
        let (record, boards) = playRandomMatch(actions: 300, target: .max, using: &random)
        #expect(boards.last?.ending == .fullField)
        #expect(try JSONEncoder().encode(record).count < 4_000)
    }

    // MARK: - Damaged and unknown data

    @Test(arguments: [
        ("\"version\":2", "\"version\":3"),
        ("\"version\":2", "\"version\":1"),
        ("\"target\":3", "\"target\":0"),
        ("\"first\":\"black\"", "\"first\":\"green\""),
        ("\"skills\":\"devour\"", "\"skills\":\"devour,laser\""),
        ("\"field\":\"span\"", "\"field\":\"moon\""),
        ("\"encounter\":\"clash\"", "\"encounter\":\"feast\""),
        ("{\"devour\":3}", "{\"devour\":99}"),
        ("{\"devour\":3}", "{\"laser\":3}"),
        ("red@1,1", "red@9,9"),
        ("red@1,1", "red@-2,-2"),
        ("red@1,1", "green@1,1"),
        ("red@1,1", "red"),
        ("0,0 5,5", "0,0 5,"),
        ("0,0 5,5", "0,0 9223372036854775807,0"),
        ("0,0 5,5", "0,0 -200000,0"),
        ("0,0 5,5", "0,0 5,5 devour"),
        ("0,0 5,5", "0,0 5,5 double@1,1"),
        ("0,0 5,5", "0,0 5,5 devour@"),
        ("0,0 5,5", "0,0 5,5 @1,1"),
        ("0,0 5,5", "0,0 5,5 laser@1,1"),
    ])
    func rejectsUnknownValues(good: String, bad: String) throws {
        let text = """
            {"version":2,"opponent":"friend","level":"hard","target":3,"first":"black",\
            "skills":"devour","field":"span","encounter":"clash","cooldowns":{"devour":3},\
            "opening":"red@1,1","actions":"0,0 5,5"}
            """
        #expect(throws: Never.self) { try JSONDecoder().decode(MatchRecord.self, from: Data(text.utf8)) }
        let damaged = text.replacingOccurrences(of: good, with: bad)
        #expect(damaged != text)
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(MatchRecord.self, from: Data(damaged.utf8))
        }
    }

    @Test func illegalActionsDontReplay() {
        var record = MatchRecord(options: MatchOptions())
        record.actions = [.place(Point(column: 0, row: 0)), .place(Point(column: 0, row: 0))]
        #expect(record.board() == nil)
        #expect(MatchReplay(record) == nil)
        record.actions = [.use(.clone, at: nil)]
        #expect(record.board() == nil, "nobody brought it")
    }

    @Test func damagedBytesNeverCrash() throws {
        var random = SeededRandom(seed: 3)
        let (record, _) = playRandomMatch(actions: 60, using: &random)
        let data = try JSONEncoder().encode(record)
        for _ in 0..<400 {
            var copy = data
            for _ in 0..<Int.random(in: 1...3, using: &random) {
                copy[Int.random(in: 0..<copy.count, using: &random)] = UInt8.random(in: 32...126, using: &random)
            }
            if Bool.random(using: &random) { copy = copy.prefix(Int.random(in: 0...copy.count, using: &random)) }
            _ = try? JSONDecoder().decode(MatchRecord.self, from: copy).board()
        }
    }

    // MARK: - The winning ring

    @Test func replaysTheWinningRingFromItsFirstFighter() throws {
        let record = quickWin()
        let replay = try #require(MatchReplay(winningLoopOf: record))
        let steps = Array(replay)
        #expect(replay.start.dots.count == 2, "two fighters came before the ring")
        #expect(steps.count == 7)
        #expect(steps.map(\.isKey) == [true, false, true, false, true, false, true])
        #expect(steps.last?.board == record.board())
        #expect(steps.first?.before == replay.start)
    }

    @Test func aFullFieldEndsWithoutAWinningRing() throws {
        var random = SeededRandom(seed: 7)
        let (record, boards) = playRandomMatch(actions: 300, target: .max, using: &random)
        let end = try #require(boards.last)
        #expect(end.winner != nil)
        #expect(MatchReplay(winningLoopOf: record) == nil)
        #expect(MatchReplay(record) != nil)
        let match = try #require(FinishedMatch(record, board: end))
        #expect(match.endedOnFullField)
    }

    @Test func thereIsNoWinningRingBeforeAWin() {
        var record = quickWin()
        record.actions.removeLast()
        #expect(MatchReplay(winningLoopOf: record) == nil)
    }

    @Test func replaysOfWonMatchesEndOnTheFinalBoardInGoodTime() throws {
        var wins = 0
        for seed in 0..<25 as Range<UInt64> {
            var random = SeededRandom(seed: seed)
            let (record, boards) = playRandomMatch(actions: 200, using: &random)
            guard boards.last?.ending == .target else { continue }
            wins += 1
            let steps = Array(try #require(MatchReplay(winningLoopOf: record)))
            #expect(steps.last?.board == boards.last)
            #expect(steps.first?.isKey == true)
            #expect(steps.last?.isKey == true)
            #expect(steps.map(\.pause).reduce(.zero, +) <= .seconds(10))
        }
        #expect(wins > 0)
    }

    // MARK: - Through the model

    @Test func theModelRecordsWhatItPlaysAndGoesOnFromThere() throws {
        let options = MatchOptions(opponent: .friend, target: 9, skills: [.clone, .devour], cooldowns: [:])
        let model = GameModel(options: options)
        model.place(at: Point(column: 0, row: 0))
        model.place(at: Point(column: 3, row: 2))
        model.use(.clone)
        #expect(model.record.actions.count == 3)
        #expect(model.record.board() == model.board)

        let next = try #require(GameModel(record: model.record))
        #expect(next.board == model.board)
        #expect(next.recentSkill == .clone)
        #expect(!next.isWaitingToResume)
        next.place(at: Point(column: 0, row: 4))
        #expect(next.record.actions.count == 4)
        #expect(next.record.board() == next.board)
    }

    @Test func undoAlsoGoesBackInTheRecord() throws {
        var record = MatchRecord(options: MatchOptions(opponent: .computer))
        record.actions = [(0, 0), (1, 0), (0, 1), (1, 1)].map { .place(Point(column: $0.0, row: $0.1)) }
        let model = try #require(GameModel(record: record))
        model.undo()
        #expect(model.record.actions == Array(record.actions.prefix(2)))
        #expect(model.record.board() == model.board)
    }

    /// Takes back whole matches, turn by turn, with every skill and missed turns among them.
    @Test func undoKeepsTheRecordExactWithEverySkill() throws {
        var undoneSkills: Set<Skill> = []
        for seed in 100..<108 as Range<UInt64> {
            var random = SeededRandom(seed: seed)
            var (record, boards) = playRandomMatch(actions: 90, target: .max, against: .computer, using: &random)
            // A finished match can't be taken back.
            if boards.last?.isFinished == true { record.actions.removeLast() }
            let model = try #require(GameModel(record: record))
            #expect(model.board == record.board())
            while model.canUndo {
                let actions = model.record.actions
                model.undo()
                let left = model.record.actions
                #expect(left.count < actions.count)
                #expect(left == Array(actions.prefix(left.count)))
                let copy = try JSONDecoder().decode(MatchRecord.self, from: JSONEncoder().encode(model.record))
                #expect(copy.board() == model.board)
                for case .use(let skill, _) in actions.dropFirst(left.count) { undoneSkills.insert(skill) }
            }
            #expect(model.record.actions.count <= 3, "only the computer's opening is left")
        }
        #expect(undoneSkills == Set(Skill.allCases))
    }

    @Test func frenzyWaitsToBeResumed() throws {
        var record = MatchRecord(options: MatchOptions(turnLimit: MatchOptions.frenzyLimit))
        record.actions = [.place(Point(column: 0, row: 0)), .missTurn]
        let model = try #require(GameModel(record: record))
        model.start()
        #expect(model.isWaitingToResume)
        #expect(model.clock == nil)
        model.place(at: Point(column: 2, row: 3))
        #expect(model.board.dots.count == 1, "it ignores taps until then")
        model.resume()
        #expect(model.clock?.end != nil)
        #expect(model.clock?.remaining == MatchOptions.frenzyLimit)
        model.stop()
    }

    // MARK: - Storing

    @Test func continuesAfterARelaunch() async throws {
        try await withFolder { folder in
            var record = quickWin()
            record.actions.removeLast()
            let board = try #require(record.board())
            let store = MatchStore(folder: folder)
            store.update(record, board: board)
            #expect(store.saved == record)
            await store.finishWriting()

            let next = MatchStore(folder: folder)
            await next.load()
            #expect(next.saved == record)
            next.discard()
            await next.finishWriting()
            #expect(!FileManager.default.fileExists(atPath: MatchFiles(folder: folder).match.path()))
        }
    }

    @Test func aFinishedMatchMovesToTheHistoryOnce() async throws {
        try await withFolder { folder in
            let record = quickWin(against: .computer)
            let board = try #require(record.board())
            var before = record
            before.actions.removeLast()
            let store = MatchStore(folder: folder)
            store.update(before, board: try #require(before.board()))
            store.update(record, board: board)
            store.update(record, board: board)
            #expect(store.saved == nil)
            await store.finishWriting()

            let next = MatchStore(folder: folder)
            await next.load()
            #expect(next.saved == nil)
            #expect(next.history == store.history)
            let match = try #require(next.history.recent.first)
            #expect(next.history.recent.count == 1)
            #expect(match.winner == .black)
            #expect(match.blackScore == 1 && match.redScore == 0)
            #expect(match.length == 9)
            #expect(match.record == record)
            #expect(next.history.summary.streak == 1)
            #expect(next.history.summary.shortestWin == 9)
        }
    }

    @Test func aMatchPlayedBeforeLoadingWins() async throws {
        try await withFolder { folder in
            var old = quickWin()
            old.actions.removeLast()
            let first = MatchStore(folder: folder)
            first.update(quickWin(), board: try #require(quickWin().board()))
            first.update(old, board: try #require(old.board()))
            await first.finishWriting()

            var new = old
            new.actions.removeLast()
            let store = MatchStore(folder: folder)
            store.update(quickWin(against: .computer), board: try #require(quickWin().board()))
            store.update(new, board: try #require(new.board()))
            await store.finishWriting()
            #expect(store.saved == new)
            #expect(store.history.recent.map(\.opponent) == [.computer, .friend])
            #expect(store.history.summary.played == 2)
        }
    }

    @Test func anUntouchedMatchDoesntReplaceTheSavedOne() throws {
        let store = MatchStore(folder: FileManager.default.temporaryDirectory)
        store.update(MatchRecord(options: MatchOptions()), board: MatchOptions().board)
        #expect(store.saved == nil)
    }

    /// The fighter must not be back after the player has taken it back and left.
    @Test func takingBackTheFirstMoveIsSaved() async throws {
        try await withFolder { folder in
            let model = GameModel(options: MatchOptions(opponent: .computer, level: .easy))
            let store = MatchStore(folder: folder)
            model.place(at: Point(column: 0, row: 0))
            store.update(model.record, board: model.board)
            #expect(store.saved?.actions.count == 1)
            model.undo()
            store.update(model.record, board: model.board)
            #expect(store.saved == model.record)
            await store.finishWriting()

            let next = MatchStore(folder: folder)
            await next.load()
            let saved = try #require(next.saved)
            #expect(saved.actions.isEmpty)
            #expect(GameModel(record: saved)?.board == saved.start)
        }
    }

    /// Taking back a skill costs no undo, so the record is empty again.
    @Test func takingBackTheFirstSkillIsSaved() async throws {
        try await withFolder { folder in
            let options = MatchOptions(
                opponent: .friend, skills: [.wall], cooldowns: [.wall: 0], opening: [Point(column: 2, row: 2): .red])
            let model = GameModel(options: options)
            let store = MatchStore(folder: folder)
            model.use(.wall, at: Point(column: 1, row: 1))
            store.update(model.record, board: model.board)
            #expect(store.saved?.actions == [.use(.wall, at: Point(column: 1, row: 1))])
            model.undo()
            #expect(model.record == MatchRecord(options: options))
            store.update(model.record, board: model.board)
            await store.finishWriting()

            let next = MatchStore(folder: folder)
            await next.load()
            let saved = try #require(next.saved)
            #expect(saved.board()?.walls.isEmpty == true)
        }
    }

    /// Opening another duel, even one with the same choices, must not cost the player the first.
    @Test func aNewMatchLeavesTheSavedOneAlone() {
        let options = MatchOptions(opponent: .friend, skills: [.wall], cooldowns: [.wall: 0])
        var played = MatchRecord(options: options)
        played.actions = [.use(.wall, at: Point(column: 1, row: 1)), .place(Point(column: 1, row: 0))]
        let store = MatchStore(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        store.update(played, board: options.board)
        for new in [options, MatchOptions(opponent: .computer)] {
            store.update(MatchRecord(options: new), board: new.board)
            #expect(store.saved == played)
        }
    }

    @Test(arguments: ["", "{", "[]", "null", "\u{0}\u{1}", #"{"version":99}"#])
    func damagedFilesReadAsEmpty(text: String) async throws {
        try await withFolder { folder in
            let files = MatchFiles(folder: folder)
            try Data(text.utf8).write(to: files.match)
            try Data(text.utf8).write(to: files.history)
            let store = MatchStore(folder: folder)
            await store.load()
            #expect(store.saved == nil)
            #expect(store.history == MatchHistory())
        }
    }

    @Test func historyKeepsTheLastFiftyAndAllTotals() throws {
        var history = MatchHistory()
        let record = quickWin(against: .computer)
        let board = try #require(record.board())
        for day in 0..<60 {
            let match = FinishedMatch(record, board: board, date: Date(timeIntervalSince1970: Double(day)))
            history.add(try #require(match))
        }
        #expect(history.recent.count == 50)
        #expect(history.recent.first?.date == Date(timeIntervalSince1970: 59))
        #expect(history.summary.played == 60)
        #expect(history.summary.bestStreak == 60)
    }

    @Test func aRecordFromOtherRulesKeepsItsResult() throws {
        var history = MatchHistory()
        let record = quickWin()
        let board = try #require(record.board())
        history.add(try #require(FinishedMatch(record, board: board)))
        let text = String(decoding: try JSONEncoder().encode(history), as: UTF8.self)
            .replacingOccurrences(of: #""version":2"#, with: #""version":9"#)
        let copy = try JSONDecoder().decode(MatchHistory.self, from: Data(text.utf8))
        #expect(copy.recent.count == 1)
        #expect(copy.recent.first?.record == nil)
        #expect(copy.recent.first?.field == .span)
        #expect(copy.recent.first?.winner == .black)
        #expect(copy.summary == history.summary)
    }

    // MARK: - Helpers

    /// Black closes a ring round the red fighter at (0, 0) with its fifth fighter.
    private func quickWin(against opponent: MatchOptions.Opponent = .friend) -> MatchRecord {
        var record = MatchRecord(options: MatchOptions(opponent: opponent, target: 1))
        record.actions = [
            (-3, 2), (0, 0), (0, -1), (3, -4), (1, 0), (3, -3), (0, 1), (3, -1), (-1, 0),
        ].map { .place(Point(column: $0.0, row: $0.1)) }
        return record
    }

    private func withFolder(_ body: (URL) async throws -> Void) async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try await body(folder)
    }

    /// Plays legal actions by chance.
    private func playRandomMatch(
        actions count: Int, target: Int? = nil, against opponent: MatchOptions.Opponent = .friend,
        using random: inout SeededRandom
    ) -> (record: MatchRecord, boards: [Board]) {
        var options = MatchOptions(opponent: opponent, target: target ?? Int.random(in: 4...20, using: &random))
        options.first = Bool.random(using: &random) ? .black : .red
        options.skills = Skill.allCases
        options.oaths = Set(Oath.allCases.filter { _ in Bool.random(using: &random) })
        options.redOaths = Set(Oath.allCases.filter { _ in Bool.random(using: &random) })
        var record = MatchRecord(options: options)
        var board = record.start
        var boards: [Board] = []
        while record.actions.count < count, !board.isFinished {
            var action = MatchRecord.Action.missTurn
            let ready = Skill.allCases.filter { board.status(of: $0) == .ready }
            if let skill = ready.randomElement(using: &random), Int.random(in: 0..<3, using: &random) == 0 {
                // Sorted, because the order of a set changes from launch to launch.
                let targets = board.targets(for: skill).sorted { ($0.row, $0.column) < ($1.row, $1.column) }
                action = .use(skill, at: board.needsTarget(skill) ? targets.randomElement(using: &random) : nil)
            } else if Int.random(in: 0..<25, using: &random) > 0 {
                let free = Field.named(options.field).squares.sorted().filter(board.isLegal)
                if let point = free.randomElement(using: &random) { action = .place(point) }
            }
            guard board.apply(action) else {
                Issue.record("\(action) should be legal")
                break
            }
            record.actions.append(action)
            boards.append(board)
        }
        return (record, boards)
    }
}
