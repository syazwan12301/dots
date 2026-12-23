import Testing
@testable import Dots

struct FirstMatchTests {
    /// Lets the Brood play until it's the player's move, or the end.
    @discardableResult
    private func wait(_ match: inout FirstMatch) -> [FirstMatch.Event] {
        var events: [FirstMatch.Event] = []
        for _ in 0..<20 where match.pause != nil {
            if let event = match.advance() { events.append(event) }
        }
        #expect(match.pause == nil, "The story should reach the player or the end")
        return events
    }

    /// Plays to the start of a step, always picking the first mark in reading order.
    private func match(at step: FirstMatch.Step, first: Point = Point(column: 0, row: 0)) -> FirstMatch {
        var match = FirstMatch()
        for _ in 0..<60 where match.step != step {
            switch match.step {
            case .first: _ = match.place(at: first)
            case .join, .around, .close: _ = match.place(at: inOrder(match.marks)[0])
            case .skill: match.toggleSkill()
            case .target: _ = match.useSkill(at: inOrder(match.marks)[0])
            case .last: _ = match.place(at: Point(column: first.column + 9, row: first.row))
            default: _ = match.advance()
            }
        }
        #expect(match.step == step)
        return match
    }

    /// How many fighters a capture took, or nil if the event is something else.
    private func taken(by event: FirstMatch.Event?) -> Int? {
        if case .captured(let impact, _) = event { impact.stones } else { nil }
    }

    private func inOrder(_ points: Set<Point>) -> [Point] {
        points.sorted { ($0.row, $0.column) < ($1.row, $1.column) }
    }

    @Test(arguments: FirstMatch.Step.allCases)
    func everyStepIsReached(_ step: FirstMatch.Step) {
        #expect(match(at: step).step == step)
    }

    @Test func theFirstSoldierCanGoAnywhere() {
        for first in [Point(column: 0, row: 0), Point(column: -40, row: 7), Point(column: 3, row: -900)] {
            let end = match(at: .finished, first: first)
            #expect(end.board.dot(at: first) == .black)
            #expect(end.center == Point(column: first.column, row: first.row + 1))
        }
    }

    @Test func dawnShowsFourMonstersAndThenOneLandsBesideThePlayer() {
        var match = FirstMatch()
        #expect(match.place(at: Point(column: 0, row: 0)) == .placed(.black))
        #expect(match.board.dots.count == 1)
        let events = wait(&match)
        #expect(events == Array(repeating: .placed(.red), count: 5))
        #expect(match.step == .join)
        #expect(match.board.dot(at: Point(column: 0, row: 1)) == .red)
        #expect(match.board.current == .black)
        #expect(match.marks == [Point(column: -1, row: 1), Point(column: 1, row: 1)], "Both touch by a corner")
    }

    /// Every order of play, and every monster Devour can turn, leads to the same story.
    @Test func everyPathTellsTheSameStory() throws {
        var paths = 0
        for second in 0..<2 {
            for third in 0..<2 {
                var match = match(at: .join)
                #expect(match.place(at: inOrder(match.marks)[second]) == .placed(.black))
                #expect(wait(&match) == [.placed(.red)])
                #expect(match.step == .around)
                #expect(match.marks.count == 2)
                #expect(match.place(at: inOrder(match.marks)[third]) == .placed(.black))
                #expect(wait(&match) == [.placed(.red)])
                #expect(match.step == .close)
                #expect(match.marks.count == 1)
                #expect(match.board.captures.isEmpty)

                let center = try #require(match.center)
                #expect(taken(by: match.place(at: try #require(match.marks.first))) == 1)
                #expect(match.step == .captured)
                #expect(match.board.isCaptured(center))
                #expect(match.board.score(for: .black) == 1)

                let answers = wait(&match)
                #expect(answers.prefix(2) == [.used(.double), .placed(.red)])
                #expect(taken(by: answers.last) == 4, "All four soldiers of the ring")
                #expect(match.step == .skill)
                #expect(match.board.score(for: .black) == 0)
                #expect(match.board.score(for: .red) == 4)
                #expect(!match.board.isCaptured(center), "The monster goes free")
                #expect(match.board.captures.map(\.player) == [.red])

                match.toggleSkill()
                #expect(match.marks.count == 8, "Any monster in the ring will do")
                for monster in match.marks {
                    var answer = match
                    let event = answer.useSkill(at: monster)
                    guard case .captured(let impact, by: .devour) = event else {
                        Issue.record("Devour should close the ring again, not \(String(describing: event))")
                        continue
                    }
                    #expect(impact.player == .black)
                    #expect(impact.stones == 1)
                    #expect(impact.freed == 4)
                    #expect(answer.board.score(for: .black) == 1)
                    #expect(answer.board.score(for: .red) == 0)
                    #expect(answer.board.captures.map(\.player) == [.black])
                    wait(&answer)
                    #expect(answer.step == .last)
                    #expect(answer.board.current == .black, "A skill doesn't use up the turn")
                    #expect(answer.place(at: Point(column: 6, row: 6)) == .placed(.black))
                    wait(&answer)
                    #expect(answer.step == .finished)
                    #expect(answer.board.winner == nil)
                    paths += 1
                }
            }
        }
        #expect(paths == 32)
    }

    /// Taps all over the board while the player has a choice, and checks the way on stays open.
    @Test(arguments: [FirstMatch.Step.join, .around, .close, .skill, .target])
    func aWrongTapChangesNothingButTheLight(_ step: FirstMatch.Step) {
        let before = match(at: step)
        var match = before
        for column in -5...5 {
            for row in -5...5 {
                let point = Point(column: column, row: row)
                guard !before.marks.contains(point) else { continue }
                #expect(match.place(at: point) == nil)
                #expect(match.useSkill(at: point) == nil)
            }
        }
        #expect(match.needsLight)
        #expect(match.board == before.board)
        #expect(match.marks == before.marks)
        #expect(match.step == step)

        switch step {
        case .skill: match.toggleSkill()
        case .target: _ = match.useSkill(at: inOrder(match.marks)[0])
        default: _ = match.place(at: inOrder(match.marks)[0])
        }
        #expect(match.step != step)
        #expect(!match.needsLight, "The light settles once the player moves on")
    }

    @Test func tapsWhileTheBroodMovesDoNothing() {
        for step in FirstMatch.Step.allCases {
            let before = match(at: step)
            guard !before.isPlayersMove else { continue }
            var match = before
            #expect(match.place(at: Point(column: 4, row: 4)) == nil)
            #expect(match.useSkill(at: Point(column: 0, row: -1)) == nil)
            match.toggleSkill()
            match.askForLight()
            #expect(match == before)
        }
    }

    @Test func theLastSoldierCanGoOnAnyFreeSquare() {
        let before = match(at: .last)
        for column in -4...4 {
            for row in -4...4 {
                let point = Point(column: column, row: row)
                var match = before
                let isLegal = before.board.isLegal(point)
                #expect((match.place(at: point) != nil) == isLegal)
                #expect(match.step == (isLegal ? .settled : .last))
                #expect(match.board.winner == nil)
            }
        }
    }

    @Test func theLightRisesWithTheFirstMonsters() {
        var match = FirstMatch()
        #expect(match.daylight == 0)
        _ = match.place(at: Point(column: 2, row: 2))
        var light = [match.daylight]
        while match.step == .standing {
            _ = match.advance()
            light.append(match.daylight)
        }
        #expect(light == [0, 0.25, 0.5, 0.75, 1])
        wait(&match)
        #expect(match.daylight == 1)
    }

    @Test func neighboringSoldiersAreLinked() {
        #expect(match(at: .join).links.isEmpty)
        #expect(match(at: .around).links.count == 1)
        #expect(match(at: .close).links.count == 2)
        #expect(match(at: .captured).links.count == 4)
        #expect(match(at: .striking).links.isEmpty)
    }

    @Test func theSkillCanBePutBack() {
        var match = match(at: .skill)
        match.toggleSkill()
        #expect(match.step == .target)
        match.toggleSkill()
        #expect(match.step == .skill)
        #expect(match.marks.isEmpty)
    }

    /// Leaves the player about 40 to 65 seconds for seven unhurried moves.
    @Test func theBroodTakesUnderHalfAMinute() {
        var match = match(at: .standing)
        var total = Duration.zero
        for _ in 0..<60 where match.step != .finished {
            if let pause = match.pause {
                total += pause
                _ = match.advance()
            } else if match.step == .skill {
                match.toggleSkill()
            } else if match.step == .target {
                _ = match.useSkill(at: inOrder(match.marks)[0])
            } else {
                _ = match.place(at: inOrder(match.marks).first ?? Point(column: 9, row: 9))
            }
        }
        #expect(match.step == .finished)
        #expect(total > .seconds(15) && total < .seconds(27))
    }
}
