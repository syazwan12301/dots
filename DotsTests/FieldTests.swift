import Testing
@testable import Dots

/// Builds a field and a position on it from text: `B` and `R` are dots, `.` is empty, `o` a pit,
/// `f` one of the fallen, and a space lies beyond the edge.
private nonisolated func makeBoard(
    _ rows: String..., target: Int = 100, first: Player = .black, skills: [Skill] = [], redSkills: [Skill]? = nil,
    oaths: Set<Oath> = [], redOaths: Set<Oath> = [], cooldowns: [Skill: Int]? = [:], colossus: Set<Point> = []
) -> Board {
    var opening: [Point: Player] = [:]
    let origin = origin(of: rows)
    for (row, line) in rows.enumerated() {
        for (column, mark) in line.enumerated() where mark == "B" || mark == "R" {
            opening[Point(column: origin.column + column, row: origin.row + row)] = mark == "B" ? .black : .red
        }
    }
    let plan = rows.map { String($0.map { $0 == "B" || $0 == "R" ? "." : $0 }) }
    return Board(
        target: target, first: first, skills: skills, redSkills: redSkills, field: Field(id: .span, plan: plan),
        oaths: [.black: oaths, .red: redOaths], cooldowns: cooldowns, opening: opening, colossus: colossus)
}

private nonisolated func origin(of rows: [String]) -> Point {
    Point(column: -((rows.map(\.count).max() ?? 1) / 2), row: -(rows.count / 2))
}

nonisolated extension Board {
    /// The square in this column and row of the text, both from 0.
    fileprivate func at(_ column: Int, _ row: Int) -> Point {
        let ground = field?.ground ?? []
        return Point(column: (ground.map(\.column).min() ?? 0) + column, row: (ground.map(\.row).min() ?? 0) + row)
    }
}

struct FieldTests {
    @Test(arguments: Field.all)
    func everyFieldIsFairAndSmallEnough(field: Field) {
        let (columns, rows) = (field.ground.map(\.column), field.ground.map(\.row))
        #expect((columns.max() ?? 0) - (columns.min() ?? 0) < 7)
        #expect((rows.max() ?? 0) - (rows.min() ?? 0) < 10)
        #expect(field.fallen.count == 2)
        #expect(field.pits.count <= 4)
        for point in field.fallen.union(field.pits) {
            #expect(field.sides(of: point).isEmpty)
        }
        // Every square can be reached from every other.
        var reached = Set(field.squares.prefix(1))
        var pending = Array(reached)
        while let point = pending.popLast() {
            for neighbor in point.sideNeighbors where field.contains(neighbor) && reached.insert(neighbor).inserted {
                pending.append(neighbor)
            }
        }
        #expect(reached == field.squares)
        // Each side has squares, and no square is on two opposite ones.
        let sides = field.ground.map(field.sides)
        for side in [Field.Sides.left, .right, .top, .bottom] { #expect(sides.contains { $0.contains(side) }) }
        #expect(!sides.contains { $0.isAcross })
    }

    @Test func nobodyStandsBeyondTheEdgeInAPitOrWhereTheFallenAre() {
        var board = makeBoard("....", ".of.", "... ")
        let placed1 = board.place(at: board.at(3, 2))
        #expect(!placed1)
        let placed2 = board.place(at: board.at(4, 0))
        #expect(!placed2)
        let placed3 = board.place(at: board.at(1, 1))
        #expect(!placed3)
        let placed4 = board.place(at: board.at(2, 1))
        #expect(!placed4)
        let placed5 = board.place(at: board.at(0, 0))
        #expect(placed5)
    }

    // MARK: - Rings on the edge

    @Test func aRingLeansOnOneSide() {
        var board = makeBoard(
            "R.....",
            "RB....",
            ".B....",
            "......",
            "......",
            "......")
        board.place(at: board.at(1, 0))
        #expect(board.score(for: .black) == 0)
        board.place(at: board.at(0, 2), by: .black)
        #expect(board.score(for: .black) == 2)
        #expect(board.captures[0].region == [board.at(0, 0), board.at(0, 1)])
        #expect(board.ring(of: board.captures[0]) == [board.at(1, 0), board.at(1, 1), board.at(0, 2)])
    }

    @Test func aRingCannotReachTwoOppositeSides() {
        var board = makeBoard(
            "......",
            "R.....",
            "......",
            "BBB.BB",
            "......",
            "......")
        board.place(at: board.at(3, 3))
        #expect(board.score(for: .black) == 0)
        #expect(board.captures.isEmpty)
    }

    @Test func aCornerMayBeHeldWhereItIsBrokenOff() {
        var board = makeBoard(
            "  ....",
            " R....",
            "..B...",
            "BB....",
            "......",
            "......")
        board.place(at: board.at(2, 1))
        #expect(board.score(for: .black) == 1)
    }

    /// The last fighter meets the edge only at a corner.
    @Test func aRingEndsAtTheCornerOfTheEdge() {
        var board = makeBoard(
            " R....",
            "......",
            "......",
            "......",
            "......",
            "......")
        board.place(at: board.at(2, 0))
        #expect(board.score(for: .black) == 0)
        let gap = board.at(1, 1)
        #expect(LoopFinder.missingPoints(around: board.at(1, 0), by: .black, on: board) == [gap])
        board.place(at: gap, by: .black)
        #expect(board.score(for: .black) == 1)
    }

    /// A ring goes round a pit, but doesn't end at one.
    @Test func aPitHoldsNoRing() {
        var board = makeBoard(
            ".......",
            "..BB...",
            ".BRo...",
            "..B....",
            ".......",
            ".......",
            ".......")
        board.place(at: board.at(3, 3))
        #expect(board.score(for: .black) == 0)
        board.place(at: board.at(4, 2), by: .black)
        #expect(board.score(for: .black) == 1)
        #expect(board.captures[0].region.count == 2)
    }

    @Test func aRingOnTheEdgeOpensWhenItLosesADot() {
        var board = makeBoard(
            "BR....", "......", "......", "......", "......", first: .red, skills: [.devour])
        board.place(at: board.at(0, 1))
        #expect(board.score(for: .red) == 1)
        let used = board.use(.devour, at: board.at(1, 0))
        #expect(used)
        #expect(board.score(for: .red) == 0)
        #expect(board.captures.isEmpty)
    }

    @Test func aDotSentIntoARingOnTheEdgeIsCaptured() {
        var board = makeBoard(
            "..B...",
            "..B...",
            "BB....",
            "......",
            "......",
            "......",
            first: .red)
        #expect(board.captures.isEmpty)
        #expect(board.preview(at: board.at(0, 0))?.isDoomed == true)
        board.place(at: board.at(0, 0))
        #expect(board.score(for: .black) == 1)
    }

    @Test func theOutlineFollowsTheEdge() {
        var board = makeBoard("R....", ".....", ".....", ".....", ".....")
        board.place(at: board.at(1, 0))
        board.place(at: board.at(0, 1), by: .black)
        let outline = CaptureOutline(board.captures[0], on: board.field)
        #expect(outline.rim == [
            .init(square: board.at(0, 0), side: .left), .init(square: board.at(0, 0), side: .top),
        ])
        // The one line on the field, and one end each to the edge.
        let ground = board.field?.ground ?? []
        #expect(outline.lines.count { ground.contains($0.start) && ground.contains($0.end) } == 1)
        #expect(outline.lines.count { ground.contains($0.start) != ground.contains($0.end) } == 2)
        let ends = Set(outline.lines.flatMap { [$0.start, $0.end] })
        #expect(ends.isSuperset(of: [board.at(1, 0), board.at(0, 1)]))
    }

    // MARK: - The fallen

    @Test func aRingRoundTheFallenHoldsThem() {
        var board = makeBoard(
            ".....", "..R..", ".RfR.", ".....", ".....", first: .red, skills: [.devour])
        #expect(board.heldFallen(by: .red).isEmpty)
        board.place(at: board.at(2, 3))
        #expect(board.heldFallen(by: .red) == [board.at(2, 2)])
        #expect(board.score(for: .red) == 2)
        let used = board.use(.devour, at: board.at(2, 3))
        #expect(used)
        #expect(board.heldFallen(by: .red).isEmpty)
        #expect(board.score(for: .red) == 0)
    }

    @Test func noSkillTouchesTheFallen() {
        let board = makeBoard(
            "......",
            "......",
            "..fB..",
            "......",
            "......",
            "......",
            skills: [.bomb, .twist, .wall, .clone])
        #expect(!board.targets(for: .wall).contains(board.at(2, 2)))
        #expect(!board.targets(for: .twist).contains(board.at(3, 2)))
        #expect(board.targets(for: .twist).contains(board.at(4, 3)))
        // The box has to be on the field.
        #expect(!board.targets(for: .twist).contains(board.at(4, 0)))
        var after = board
        let used8 = after.use(.bomb, at: board.at(2, 2))
        #expect(used8)
        #expect(after.dots.isEmpty)
        #expect(after.fallen == [board.at(2, 2)])
    }

    // MARK: - The end

    @Test func aFullFieldGoesToTheHigherScore() {
        var board = makeBoard("BBR", "BB.", "BBB", target: 5, first: .red)
        #expect(!board.isFinished)
        board.place(at: board.at(2, 1), by: .black)
        #expect(board.score(for: .black) == 1)
        #expect(board.winner == .black)
        #expect(board.ending == .fullField)
    }

    @Test(arguments: [Player.black, .red])
    func aTieOnAFullFieldGoesToWhoMovedSecond(first: Player) {
        var board = makeBoard("BB", "B.", first: first)
        board.place(at: board.at(1, 1), by: .black)
        #expect(board.ending == .fullField)
        #expect(board.winner == first.opponent)
    }

    @Test func reachingTheTargetEndsTheMatch() {
        var board = makeBoard("R....", ".....", ".....", ".....", ".....", target: 1)
        board.place(at: board.at(1, 0))
        board.place(at: board.at(0, 1), by: .black)
        #expect(board.winner == .black)
        #expect(board.ending == .target)
    }

    // MARK: - Skills

    /// The second player's wait two turns less, as moving first is worth something.
    @Test func skillsStartHalfCooled() {
        for first in [Player.black, .red] {
            let board = Board(first: first, skills: [.clone, .devour, .wall], field: .named(.span))
            #expect(board.cooldown(of: .clone, for: first) == 4)
            #expect(board.cooldown(of: .devour, for: first) == 6)
            #expect(board.cooldown(of: .clone, for: first.opponent) == 2)
            #expect(board.cooldown(of: .devour, for: first.opponent) == 4)
            #expect(board.cooldown(of: .wall, for: first.opponent) == 0)
        }
    }

    /// What is carried over from the battle before counts as it is.
    @Test func carriedCooldownsGetNoHeadStart() {
        for first in [Player.black, .red] {
            var options = MatchOptions(opponent: .computer, first: first, skills: [.clone, .bomb], cooldowns: [.clone: 3])
            options.night = true
            #expect(options.board.cooldown(of: .clone, for: .black) == 3)
            #expect(options.board.cooldown(of: .bomb, for: .black) == 0)
            #expect(options.board.cooldown(of: .clone, for: .red) == (first == .red ? 4 : 2))
        }
    }

    @Test func noSkillBeforeTheFirstFighter() {
        var board = Board(skills: Skill.allCases, field: .named(.span), cooldowns: [:])
        for skill in Skill.allCases {
            let used = board.use(skill, at: skill.needsTarget ? Point(column: 0, row: 0) : nil)
            #expect(!used && board.status(of: skill) == .noTarget)
        }
        #expect(ComputerPlayer.bestSkill(on: board, level: .master) == nil)
        board.place(at: Point(column: 0, row: 0))
        board.place(at: Point(column: 1, row: 0))
        #expect(board.status(of: .double) == .ready)
        // A field a bomb has emptied is another matter.
        let bombed = board.use(.bomb, at: Point(column: 0, row: 0))
        #expect(bombed && board.dots.isEmpty)
        board.place(at: Point(column: 3, row: 2))
        board = Board(skills: [.double], field: .named(.span), cooldowns: [:], opening: [Point(column: 0, row: 0): .red])
        #expect(board.status(of: .double) == .ready, "a monster already stands")
    }

    @Test func suicideTakesTheEnemiesOnItsFourSidesAlong() {
        var board = makeBoard(
            "......",
            "..RRR.",
            ".R..R.",
            "..RRR.",
            "......",
            "......",
            skills: [.suicide])
        board.place(at: board.at(2, 2))
        #expect(board.score(for: .red) == 1)
        board.place(at: board.at(5, 5), by: .red)
        let used9 = board.use(.suicide, at: board.at(2, 2))
        #expect(used9)
        #expect(board.score(for: .red) == 0)
        for (column, row) in [(2, 1), (1, 2), (2, 3)] { #expect(board.dot(at: board.at(column, row)) == nil) }
        #expect(board.dot(at: board.at(3, 1)) == .red)
    }

    @Test func ghostWakesTheWholeRing() {
        var board = makeBoard(
            "......",
            "..RR..",
            ".RBBR.",
            "..R...",
            "......",
            "......",
            first: .red, skills: [.ghost])
        board.place(at: board.at(3, 3))
        #expect(board.score(for: .red) == 2)
        let used10 = board.use(.ghost, at: board.at(2, 2))
        #expect(used10)
        #expect(board.ghosts == [board.at(2, 2), board.at(3, 2)])
        #expect(board.score(for: .red) == 2)
    }

    // MARK: - Hints

    /// Black's ghost holds a ring that closes again, so red's capture comes to nothing.
    @Test func hintsLeaveOutACaptureThatIsUndoneAtOnce() throws {
        var board = Board(target: 1_000, field: .named(.nave), oaths: [.black: [.ulvenne]])
        let moves: [(Int, Int)?] = [nil, (1, 4), nil, (2, 3), nil, (3, 4), nil, (3, 2), (3, 3), nil]
        #expect(moves.count == 10)
        for move in moves {
            if let move { board.place(at: Point(column: move.0, row: move.1)) } else { board.pass() }
        }
        let point = Point(column: 2, row: 4)
        for player in [Player.black, .red] {
            var turn = board
            if turn.current != player { turn.pass() }
            let preview = try #require(turn.preview(at: point))
            var after = turn
            after.place(at: point)
            let gained = after.land(of: player).subtracting(turn.land(of: player))
            #expect(preview.captured.isSubset(of: gained))
            #expect(preview.captured.isEmpty == (preview.points == 0))
            #expect(turn.closing(at: point, by: player)?.captured ?? [] == preview.captured)
        }
    }

    @Test func hintsKnowTheEdge() {
        var board = makeBoard("R....", ".....", ".....", ".....", ".....", first: .red)
        board.place(at: board.at(4, 4))
        #expect(LoopFinder.missingPoints(around: board.at(0, 0), by: .black, on: board)?.count == 2)
        board.place(at: board.at(1, 0))
        #expect(board.threatened(for: .red) == [board.at(0, 0)])
        #expect(board.threatened(for: .black).isEmpty)
        let closing = board.closing(at: board.at(0, 1), by: .black)
        #expect(closing?.captured == [board.at(0, 0)])
        #expect(closing?.points == 1)
        #expect(board.closings().map(\.point) == [board.at(0, 1)])
        board.pass()
        let preview = board.preview(at: board.at(0, 1))
        #expect(preview?.points == 1)
        #expect(preview?.links == [board.at(1, 0)])
        #expect(preview?.isDoomed == false)
        #expect(board.preview(at: board.at(0, 0)) == nil)
    }
}

// MARK: - Oaths

struct OathTests {
    @Test func ivaunClonesAroundAnyFreeFighter() {
        var board = makeBoard(
            ".......", ".......", ".......", "...B...", ".......", ".......", ".......",
            skills: [.clone], oaths: [.ivaun])
        #expect(board.needsTarget(.clone))
        #expect(board.targets(for: .clone) == [board.at(3, 3)])
        let used11 = board.use(.clone)
        #expect(!used11)
        let used12 = board.use(.clone, at: board.at(3, 3))
        #expect(used12)
        #expect(board.dots.count == 5)
    }

    @Test func obremsWallsHoldARing() {
        for oaths in [Set<Oath>(), [.obrem]] {
            var board = makeBoard(
                ".....", "..B..", ".BRB.", ".....", ".....", skills: [.wall], oaths: oaths)
            let used13 = board.use(.wall, at: board.at(2, 3))
            #expect(used13)
            #expect(board.score(for: .black) == (oaths.isEmpty ? 0 : 1))
        }
    }

    @Test func skaivsDevourIsReadyAgainIfItClosesARing() {
        var board = makeBoard(
            "......", "..B...", ".BRB..", "..R...", "......", ".....R", skills: [.devour], oaths: [.skaiv])
        let used14 = board.use(.devour, at: board.at(2, 3))
        #expect(used14)
        #expect(board.score(for: .black) == 1)
        #expect(board.cooldown(of: .devour, for: .black) == 0)
        // Still only one skill a turn.
        #expect(board.status(of: .devour) == .usedThisTurn)
    }

    @Test func ostrelMarksTheNeighborsToo() {
        var board = makeBoard(
            "......", ".RR...", "..R...", "......", "....R.", "......", skills: [.bounty], oaths: [.ostrel])
        let used15 = board.use(.bounty, at: board.at(1, 1))
        #expect(used15)
        #expect(board.bounties == [board.at(1, 1), board.at(2, 1), board.at(2, 2)])
    }

    @Test func keshtSendsThree() {
        var board = makeBoard("......", "......", "......", "......", skills: [.double], oaths: [.kesht])
        board.place(at: board.at(0, 3))
        board.place(at: board.at(5, 3))
        let used16 = board.use(.double)
        #expect(used16)
        for column in 0..<3 {
            #expect(board.current == .black)
            board.place(at: board.at(column, 0))
        }
        #expect(board.current == .red)
    }

    @Test func maurnSendsOneMoreAfterSuicide() {
        var board = makeBoard(
            "......", "..R...", ".RBR..", "......", "......", "......",
            first: .red, skills: [.suicide], oaths: [.maurn])
        board.place(at: board.at(2, 3))
        let used17 = board.use(.suicide, at: board.at(2, 2))
        #expect(used17)
        #expect(board.dotsLeft == 2)
    }

    @Test func cavornsBombSparesHisOwn() {
        var board = makeBoard(
            "......", ".BR...", "..R...", "......", "......", "......", skills: [.bomb], oaths: [.cavorn])
        let used18 = board.use(.bomb, at: board.at(1, 1))
        #expect(used18)
        #expect(board.dots == [board.at(1, 1): .black])
    }

    @Test func veshrinsTwistCoolsInHalfTheTime() {
        var board = makeBoard("......", ".B....", "......", "......", "......", skills: [.twist], oaths: [.veshrin])
        let used19 = board.use(.twist, at: board.at(2, 2))
        #expect(used19)
        #expect(board.cooldown(of: .twist, for: .black) == Skill.twist.cooldown / 2)
    }

    @Test func ulvennesFirstPrisonerIsAGhostAtOnce() {
        var board = makeBoard(
            "RB....", "......", "......", "......", ".....B", "......", redOaths: [.ulvenne])
        board.place(at: board.at(0, 1))
        #expect(board.ghosts == [board.at(0, 0)])
        #expect(board.score(for: .black) == 1)
    }

    @Test func ulvenneWakesOnlyOneOfSeveralTakenAtOnce() {
        var board = Board(target: 1_000, field: .named(.crown), oaths: [.black: [.ulvenne]])
        let red = [(2, 0), (1, 1), (2, 2), (1, -1), (-1, -2), (-2, -3), (0, -2)]
        let black = [2: (-1, 0), 4: (3, 0)]
        for (turn, move) in red.enumerated() {
            if let move = black[turn] { board.place(at: Point(column: move.0, row: move.1)) } else { board.pass() }
            board.place(at: Point(column: move.0, row: move.1))
        }
        // The first in reading order.
        #expect(board.ghosts == [Point(column: -1, row: 0)])
        #expect(board.isActive(Point(column: -1, row: 0), for: .black))
        #expect(board.isCaptured(Point(column: 3, row: 0)))
    }

    @Test func greatCircleScoresOneExtraForThree() {
        var board = makeBoard(
            "RRRB..", "BB....", "......", "......", "......", "......", oaths: [.greatCircle])
        board.place(at: board.at(2, 1))
        #expect(board.score(for: .black) == 4)
    }

    @Test func answeringBellReadiesEverySkill() {
        var board = makeBoard(
            "RB....", "......", "......", "......", "......", redSkills: [.clone], redOaths: [.answeringBell],
            cooldowns: nil)
        #expect(board.cooldown(of: .clone, for: .red) > 0)
        board.place(at: board.at(0, 1))
        #expect(board.cooldown(of: .clone, for: .red) == 0)
    }

    @Test(arguments: [(2, 2), (3, 2), (4, 1)])
    func lastStandWaitsForTheEnemyToBeTwoPointsShort(target: Int, dots: Int) {
        var board = makeBoard("RB....", "......", "......", "......", "......", target: target, redOaths: [.lastStand])
        board.place(at: board.at(0, 1))
        #expect(board.score(for: .black) == 1)
        #expect(board.current == .red && board.dotsLeft == dots)
    }

    @Test func lastStandSendsTwoOnce() {
        var board = makeBoard(
            "RB....", "......", "......", "......", "......", target: 2, redSkills: [.bomb], redOaths: [.lastStand, .answeringBell])
        board.place(at: board.at(0, 1))
        #expect(board.current == .red)
        #expect(board.dotsLeft == 2)
        board.place(at: board.at(2, 3))
        #expect(board.status(of: .bomb) == .usedThisTurn, "a skill comes before the first fighter")
        board.place(at: board.at(3, 3))
        #expect(board.current == .black)
        board.place(at: board.at(5, 4))
        #expect(board.dotsLeft == 1)
    }

    /// Two monsters on the shoulders of the hill once made a ring round the giant impossible.
    @Test func monstersOnBothShouldersDontSaveTheGiant() throws {
        var options = MatchOptions(opponent: .computer, target: 5)
        options.field = .hill
        options.encounter = .giant
        options.opening = [Point(column: -2, row: -4): .red, Point(column: 2, row: -4): .red]
        var board = options.board
        let giant = try #require(board.giant)
        #expect(giant == Point(column: 0, row: -4))
        let ring = [(-2, -3), (-1, -2), (0, -2), (1, -2), (2, -3)].map { Point(column: $0.0, row: $0.1) }
        #expect(LoopFinder.missingPoints(around: giant, by: .black, on: board)?.count == ring.count)
        for point in ring.dropLast() { board.place(at: point, by: .black) }
        #expect(!board.isFinished)
        // The computer sees the last gap from both sides.
        for player in [Player.black, .red] {
            var turn = board
            if turn.current != player { turn.pass() }
            let move = ComputerPlayer.bestMove(on: turn, level: .master, seed: 1)
            #expect(move == ring.last)
        }
        board.place(at: ring[4], by: .black)
        #expect(board.winner == .black && board.ending == .target)
        #expect(board.land(of: .black).isSuperset(of: board.colossus.union(options.opening.keys)))
    }

    @Test func theGiantFallsOnlyToARingRoundAllOfHim() {
        var options = MatchOptions(opponent: .computer, target: 5)
        options.field = .hill
        options.encounter = .giant
        var board = options.board
        #expect(board.colossus.count == 9)
        #expect(board.colossus.isDisjoint(with: board.fallen))
        #expect(board.colossus.allSatisfy { !board.isLegal($0) })
        let around = Set(board.colossus.flatMap(\.ring)).subtracting(board.colossus).filter(board.isLegal).sorted()
        for point in around where !board.isFinished {
            // The hints see the winning move coming, and only that one.
            let closing = board.closing(at: point, by: .black)
            let preview = board.current == .black ? board.preview(at: point) : nil
            board.place(at: point, by: .black)
            let hasFallen = closing?.captured.isSuperset(of: board.colossus) ?? false
            #expect(hasFallen == (board.winner == .black))
            if let preview { #expect(preview.captured == closing?.captured ?? []) }
            #expect(board.closing(at: point, by: .red) == nil)
        }
        #expect(board.land(of: .black).isSuperset(of: board.colossus))
        #expect(board.winner == .black)
        #expect(board.ending == .target)
    }
}
