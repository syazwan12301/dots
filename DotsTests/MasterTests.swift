import Testing
@testable import Dots

/// The strongest computer player and the compact board it reads ahead on.
struct MasterTests {
    /// The search is only right if its board follows the same rules as the real one.
    @Test(arguments: 0..<8)
    @concurrent func compactBoardFollowsTheRules(match: Int) async throws {
        var random = SeededRandom(seed: UInt64(match))
        let spread = 3 + match % 4
        var board = Board(target: 1_000, skills: Skill.allCases)
        board.place(at: Point(column: 0, row: 0))
        var compact = try #require(SearchBoard(board))
        for move in 0..<50 {
            if move % 6 == 0, let skill = Skill.allCases.filter({ $0 != .double }).randomElement(using: &random) {
                let target = skill.needsTarget
                    ? board.targets(for: skill).sorted().randomElement(using: &random) : nil
                if board.use(skill, at: target) {
                    guard let next = SearchBoard(board) else { return }
                    compact = next
                }
            }
            let range = -spread...spread
            let free = range.flatMap { row in range.map { Point(column: $0, row: row) } }.filter(board.isLegal)
            guard let point = free.randomElement(using: &random) else { return }
            board.place(at: point)
            compact.place(at: try #require(compact.cell(point)))

            #expect(compact.scores == [board.score(for: .black), board.score(for: .red)])
            #expect(compact.current == (board.current == .black ? 0 : 1))
            for row in -8...8 {
                for column in -8...8 {
                    let point = Point(column: column, row: row)
                    #expect(compact.isOpen(try #require(compact.cell(point))) == board.isLegal(point))
                }
            }
            // What it keeps up to date step by step is what it would find from scratch.
            let fresh = try #require(SearchBoard(board))
            let distances = Dictionary(uniqueKeysWithValues: compact.prey.map { (compact.point($0.cell), $0.distance) })
            #expect(distances == Dictionary(uniqueKeysWithValues: fresh.prey.map { (fresh.point($0.cell), $0.distance) }))
        }
    }

    /// The same on every field, up to the end of the match, with the oaths and the giant.
    @Test(arguments: 0..<14)
    @concurrent func compactBoardFollowsTheRulesOfAField(match: Int) async throws {
        var random = SeededRandom(seed: UInt64(match))
        var options = MatchOptions(target: 1_000, skills: Skill.allCases, cooldowns: [:])
        options.field = Field.Place.allCases[match % 7]
        let oaths: [Oath] = [.ivaun, .obrem, .ostrel, .cavorn, .greatCircle, .ulvenne]
        options.oaths = Set(oaths.filter { _ in Bool.random(using: &random) })
        options.redOaths = Set(oaths.filter { _ in Bool.random(using: &random) })
        if match % 7 == 6 { options.encounter = .giant }
        var board = options.board
        var compact = try #require(SearchBoard(board))
        while !board.isFinished {
            if Int.random(in: 0..<6, using: &random) == 0,
               let skill = Skill.allCases.filter({ $0 != .double }).randomElement(using: &random) {
                let target = board.needsTarget(skill)
                    ? board.targets(for: skill).sorted().randomElement(using: &random) : nil
                if board.use(skill, at: target) { compact = try #require(SearchBoard(board)) }
                if board.isFinished { break }
            }
            let free = (board.field?.squares ?? []).filter(board.isLegal).sorted()
            let point = try #require(free.randomElement(using: &random))
            board.place(at: point)
            compact.place(at: try #require(compact.cell(point)))

            #expect(compact.scores == [board.score(for: .black), board.score(for: .red)])
            #expect(compact.winner == board.winner.map { $0 == .black ? 0 : 1 })
            for row in -7...7 {
                for column in -5...5 where !board.isFinished {
                    let point = Point(column: column, row: row)
                    #expect(compact.isOpen(try #require(compact.cell(point))) == board.isLegal(point))
                }
            }
            #expect(distances(on: compact) == distances(on: try #require(SearchBoard(board))))
            // A ring it believes to be one dot away really is, also along the edge.
            for prey in compact.prey where prey.distance == 1 && !board.isFinished {
                prey.forEachMissing { #expect(compact.closesLoop(at: $0, for: 1 - prey.owner)) }
            }
        }
        #expect(board.ending != nil)
    }

    /// The distance of each dot, fallen and giant, by who owns it.
    private nonisolated func distances(on board: SearchBoard) -> [[Int]: Int] {
        Dictionary(uniqueKeysWithValues: board.prey.map { ([$0.cell, $0.owner], $0.distance) })
    }

    /// Whatever the oaths, every level plays legal moves until somebody has won.
    @Test(arguments: zip(Field.Place.allCases, [ComputerPlayer.Level.easy, .hard, .master, .easy, .hard, .hard, .master]))
    @concurrent func everyLevelPlaysAFieldToTheEnd(place: Field.Place, level: ComputerPlayer.Level) async throws {
        var random = SeededRandom(seed: 5)
        var options = MatchOptions(
            target: 12, first: .red, skills: [.clone, .wall, .suicide], redSkills: [.double, .bounty, .ghost])
        options.field = place
        options.oaths = [.ivaun, .obrem, .maurn, .answeringBell]
        options.redOaths = [.kesht, .ostrel, .ulvenne, .lastStand]
        if place == .hill { options.encounter = .giant }
        var board = options.board
        while !board.isFinished {
            let player = board.current
            if !board.placedThisTurn,
               let use = ComputerPlayer.bestSkill(on: board, level: level, patience: .milliseconds(20)) {
                let used = board.use(use.skill, at: use.target)
                #expect(used)
                if board.isFinished { break }
            }
            let choice = try #require(ComputerPlayer.choose(
                on: board, level: level, seed: random.next(), patience: .milliseconds(20)))
            let placed = board.place(at: choice.point, by: player)
            try #require(placed)
        }
    }

    @Test func sameSeedSameMove() throws {
        var board = Board(target: 20)
        for (column, row) in [(0, 0), (1, 0), (1, 1), (0, 1), (2, 1), (-1, 0), (0, -1), (2, 0)] {
            board.place(at: Point(column: column, row: row))
        }
        for level in ComputerPlayer.Level.allCases {
            let choice = try #require(ComputerPlayer.choose(
                on: board, level: level, seed: 7, patience: .seconds(60)))
            #expect(choice == ComputerPlayer.choose(
                on: board, level: level, seed: 7, patience: .seconds(60)))
            #expect((0...1).contains(choice.doubt))
        }
    }

    /// Black is close to a move that threatens both red dots at once, and no single dot
    /// can answer that. So red has to act before it happens.
    @Test func stopsAForkBeforeItExists() throws {
        let board = position(
            """
            .......
            .XX.XX.
            X.O.O.X
            .......
            """, target: 1)
        let move = try #require(ComputerPlayer.bestMove(on: board, level: .master, seed: 1))
        var after = board
        after.place(at: move)
        // Black plays its best for two moves and still has nothing.
        for _ in 0..<2 {
            after.place(at: try #require(ComputerPlayer.bestMove(on: after, level: .master, seed: 1)))
            after.place(at: try #require(ComputerPlayer.bestMove(on: after, level: .master, seed: 1)))
        }
        #expect(after.winner != .black)
    }

    @Test func seesALoopTooWideForItsWindow() throws {
        // A ring 15 across with one gap, and a single red dot in the middle.
        var board = Board(target: 1, first: .red)
        let radius = 7
        board.place(at: Point(column: 0, row: 0), by: .red)
        for step in -radius...radius {
            for point in [
                Point(column: step, row: abs(step) - radius), Point(column: step, row: radius - abs(step)),
            ] where point != Point(column: 0, row: radius) {
                board.place(at: point, by: .black)
            }
        }
        #expect(board.winner == nil)
        if board.current == .red { board.pass() }
        board.place(at: try #require(ComputerPlayer.bestMove(on: board, level: .master, seed: 1)))
        #expect(board.winner == .black)
    }

    @Test func copesWithABoardWiderThanItsWindow() throws {
        var board = Board(target: 5)
        // Red is one dot from losing (0, 0), and the last dots are far away.
        for (column, row, player) in [
            (0, 0, Player.red), (0, -1, .black), (-1, 0, .black), (1, 0, .black),
            (400, 3, .red), (-300, 250, .black),
        ] {
            board.place(at: Point(column: column, row: row), by: player)
        }
        #expect(board.current == .red)
        let move = try #require(ComputerPlayer.bestMove(on: board, level: .master, seed: 1))
        #expect(board.isLegal(move))
        #expect(abs(move.column) < 5 && abs(move.row) < 5)
    }

    @Test func stopsWhenCancelledOrOutOfTime() async throws {
        var board = Board(target: 30)
        var random = SeededRandom(seed: 3)
        for _ in 0..<60 {
            board.place(at: Point(column: .random(in: -6...6, using: &random), row: .random(in: -6...6, using: &random)))
        }
        let crowded = board
        #expect(ComputerPlayer.choose(on: crowded, level: .master, patience: .zero) != nil)
        let task = Task.detached {
            let start = ContinuousClock.now
            let choice = ComputerPlayer.choose(on: crowded, level: .master, patience: .seconds(600))
            return (choice, ContinuousClock.now - start)
        }
        task.cancel()
        let (choice, time) = await task.value
        #expect(choice != nil, "it still has a move, only a less considered one")
        #expect(time < .seconds(5))
    }

    /// Hard is the real rival, but a fair number of those matches takes minutes in a debug
    /// build, so this only guards against a collapse.
    @Test @concurrent func beatsEasyWithLittleTime() async throws {
        var random = SeededRandom(seed: 40)
        var board = Board(target: 3)
        var moves = 0
        while !board.isFinished, moves < 80 {
            let level: ComputerPlayer.Level = board.current == .red ? .master : .easy
            let choice = try #require(ComputerPlayer.choose(
                on: board, level: level, seed: random.next(), patience: .milliseconds(100)))
            let placed = board.place(at: choice.point)
            try #require(placed)
            moves += 1
        }
        #expect(board.winner == .red, "after \(moves) moves")
    }

    /// X is black and O is red. It is red's turn.
    private func position(_ rows: String, target: Int) -> Board {
        var board = Board(target: target)
        for (row, line) in rows.split(separator: "\n").enumerated() {
            for (column, character) in line.enumerated() where character != "." {
                board.place(at: Point(column: column, row: row), by: character == "X" ? .black : .red)
            }
        }
        if board.current == .black { board.pass() }
        return board
    }
}
