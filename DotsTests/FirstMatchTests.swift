import Testing
@testable import Dots

struct FirstMatchTests {
    private nonisolated static let firstSquares = FirstMatch.scenes.keys.sorted()

    /// Lets the Brood play until it's the player's move, or the end.
    @discardableResult
    private func wait(_ match: inout FirstMatch) -> [FirstMatch.Event] {
        var events: [FirstMatch.Event] = []
        for _ in 0..<20 where match.pause != nil {
            if let event = match.advance() { events.append(event) }
        }
        #expect(match.pause == nil, "The story should reach the player or the end, not stay at \(match.step)")
        return events
    }

    /// Does the next thing in the story, always with the first mark in reading order.
    @discardableResult
    private func act(_ match: inout FirstMatch, first: Point = Point(column: 0, row: 0)) throws -> FirstMatch.Event? {
        switch match.step {
        case .first: return match.place(at: first)
        case .join, .around, .close, .edge: return match.place(at: try #require(match.marks.min()))
        case .skill:
            match.toggleSkill()
            return nil
        case .target: return match.useSkill(at: try #require(match.marks.min()))
        default: return match.advance()
        }
    }

    private func match(at step: FirstMatch.Step, first: Point = Point(column: 0, row: 0)) throws -> FirstMatch {
        var match = FirstMatch()
        for _ in 0..<60 where match.step != step { try act(&match, first: first) }
        try #require(match.step == step)
        return match
    }

    /// How many fighters a capture took, or nil if the event is something else.
    private func taken(by event: FirstMatch.Event?) -> Int? {
        if case .captured(let impact, _) = event { impact.stones } else { nil }
    }

    @Test(arguments: FirstMatch.Step.allCases)
    func everyStepIsReached(_ step: FirstMatch.Step) throws {
        _ = try match(at: step)
    }

    // MARK: The field

    @Test func theFirstFighterHasTheMiddleToChooseFrom() {
        #expect(Self.firstSquares.count >= 9)
        #expect(FirstMatch().marks.isSubset(of: FirstMatch.scenes.keys))
        for column in -1...1 {
            for row in -1...0 { #expect(FirstMatch.scenes[Point(column: column, row: row)] != nil) }
        }
    }

    @Test func aFirstFighterElsewhereIsShownWhereToGo() {
        #expect(Self.firstSquares.contains(FirstMatch.suggestion))
        for square in FirstMatch.field.squares.subtracting(Self.firstSquares) {
            var match = FirstMatch()
            #expect(match.place(at: square) == nil)
            #expect(match.board == FirstMatch().board)
            #expect(match.marks == Set(Self.firstSquares))
        }
    }

    @Test(arguments: firstSquares)
    func theLoneMonsterHasItsBackToTheAbyss(first: Point) throws {
        let brink = try #require(FirstMatch.scenes[first]).brink
        #expect(brink.sideNeighbors.count(where: FirstMatch.field.contains) == 3)
        #expect(!FirstMatch.field.ground.isSuperset(of: brink.sideNeighbors))
    }

    // MARK: The story

    @Test func dawnShowsFiveMonstersAndThenOneLandsBesideThePlayer() throws {
        var match = FirstMatch()
        #expect(match.place(at: Point(column: 0, row: 0)) == .placed(.black))
        #expect(match.board.dots.count == 1)
        #expect(wait(&match) == Array(repeating: .placed(.red), count: 6))
        #expect(match.step == .join)
        let center = try #require(match.scene).center
        #expect(match.board.dot(at: center) == .red)
        #expect(match.board.current == .black)
        #expect(match.marks.count == 2, "Both touch by a corner")
    }

    /// Every order of play, and every monster Devour can turn, leads to the same story.
    @Test(arguments: firstSquares)
    func everyPathTellsTheSameStory(first: Point) throws {
        var ends = 0
        // Different orders lead to the same board, and one of them is enough to go on from.
        var seen: [FirstMatch.Step: [[Point: Player]]] = [:]

        func play(_ before: FirstMatch) throws {
            var match = before
            wait(&match)
            #expect(match.board.winner == nil)
            guard seen[match.step]?.contains(match.board.dots) != true else { return }
            seen[match.step, default: []].append(match.board.dots)
            let scene = try #require(match.scene)

            switch match.step {
            case .join, .around, .close, .edge:
                #expect(match.board.current == .black)
                #expect(!match.marks.isEmpty)
                for square in match.marks {
                    var next = match
                    let event = next.place(at: square)
                    #expect(event != nil)
                    switch next.step {
                    case .captured:
                        #expect(taken(by: event) == 1)
                        #expect(next.board.captures == [Capture(player: .black, region: [scene.center])])
                    case .held:
                        #expect(taken(by: event) == 1)
                        #expect(next.board.captures.contains(Capture(player: .black, region: [scene.brink])))
                    default: #expect(event == .placed(.black))
                    }
                    try play(next)
                }
            case .skill:
                #expect(match.board.score(for: .black) == 0)
                #expect(match.board.score(for: .red) == match.board.target - 1, "It has to matter")
                #expect(!match.board.isCaptured(scene.center), "The monster goes free")
                match.toggleSkill()
                #expect(match.marks.count == 8, "Any monster in the ring will do")
                for monster in match.marks {
                    var answer = match
                    guard case .captured(let impact, by: .devour) = answer.useSkill(at: monster) else {
                        Issue.record("Devour should close the ring again")
                        continue
                    }
                    #expect(impact.stones == 1 && impact.freed == 4)
                    #expect(answer.board.score(for: .red) == 0)
                    #expect(answer.board.current == .black, "A skill doesn't use up the turn")
                    try play(answer)
                }
            case .finished:
                #expect(match.board.score(for: .black) == 2)
                #expect(match.board.score(for: .red) == 0)
                ends += 1
            default: Issue.record("Stopped at \(match.step)")
            }
        }

        var match = FirstMatch()
        #expect(match.place(at: first) == .placed(.black))
        try play(match)
        #expect(ends >= 8, "One for each monster at least")
    }

    // MARK: Slips

    /// Taps all over the board while the player has a choice, and checks the way on stays open.
    @Test(arguments: [FirstMatch.Step.join, .around, .close, .skill, .target, .edge])
    func aWrongTapChangesNothingButTheLight(_ step: FirstMatch.Step) throws {
        let before = try match(at: step)
        var match = before
        for point in FirstMatch.field.ground where !before.marks.contains(point) {
            #expect(match.place(at: point) == nil)
            #expect(match.useSkill(at: point) == nil)
        }
        #expect(match.needsLight)
        #expect(match.board == before.board)
        #expect(match.marks == before.marks)
        #expect(match.step == step)

        try act(&match)
        #expect(match.step != step)
        #expect(!match.needsLight, "The light settles once the player moves on")
    }

    @Test func movesWhileTheBroodActsDoNothing() throws {
        for step in FirstMatch.Step.allCases {
            let before = try match(at: step)
            guard !before.isPlayersMove else { continue }
            var match = before
            for square in FirstMatch.field.squares {
                #expect(match.place(at: square) == nil)
                #expect(match.useSkill(at: square) == nil)
            }
            match.toggleSkill()
            match.askForLight()
            #expect(match == before)
        }
    }

    @Test func theSkillCanBePutBack() throws {
        var match = try match(at: .skill)
        match.toggleSkill()
        #expect(match.step == .target)
        match.toggleSkill()
        #expect(match.step == .skill)
        #expect(match.marks.isEmpty)
    }

    // MARK: Time and light

    @Test func theLightRisesWithTheFirstMonsters() {
        var match = FirstMatch()
        #expect(match.daylight == 0)
        _ = match.place(at: Point(column: 0, row: 0))
        var light = [match.daylight]
        while match.step == .standing {
            _ = match.advance()
            light.append(match.daylight)
        }
        #expect(light.first == 0 && light.last == 1)
        #expect(light == light.sorted())
    }

    /// Nobody likes to sit with idle hands. A tap ends any of these waits, too.
    @Test func theWaitsAreShort() throws {
        var match = FirstMatch()
        var (total, fromRingToSkill) = (Duration.zero, Duration.zero)
        var hasClosed = false
        var moves = 0
        for _ in 0..<60 where match.step != .finished {
            if let pause = match.pause {
                total += pause
                if hasClosed, match.board.score(for: .black) < 2, match.step != .freed { fromRingToSkill += pause }
            } else {
                moves += 1
            }
            if match.step == .skill { hasClosed = false }
            try act(&match)
            if match.step == .captured { hasClosed = true }
        }
        #expect(match.step == .finished)
        #expect(fromRingToSkill > .seconds(3) && fromRingToSkill <= .seconds(6))
        #expect(moves == 9)
        // With the opening and four seconds for each move, all of it stays under 75 seconds.
        #expect(total + .seconds(4 + 4 * moves) < .seconds(75))
        #expect(total < .seconds(20))
    }
}
