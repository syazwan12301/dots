import Testing
@testable import Dots

private nonisolated func at(_ column: Int, _ row: Int) -> Point { Point(column: column, row: row) }

private nonisolated let solo = BoardNames(black: "You", red: "Brood", viewer: .black)

/// Five columns and rows around the center: `B` and `R` are fighters, `f` one of the fallen, `o` a pit.
private nonisolated func makeBoard(
    _ rows: [String], skills: [Skill] = [], target: Int = 5, first: Player = .black,
    oaths: [Player: Set<Oath>] = [:], colossus: Set<Point> = []
) -> Board {
    let field = Field(id: .span, plan: rows.map { String($0.map { "BR".contains($0) ? "." : $0 }) })
    var board = Board(
        target: target, first: first, skills: skills, field: field, oaths: oaths, cooldowns: [:], colossus: colossus)
    let left = -((rows.map(\.count).max() ?? 1) / 2)
    for (y, line) in rows.enumerated() {
        for (x, mark) in line.enumerated() where "BR".contains(mark) {
            board.place(at: at(left + x, y - rows.count / 2), by: mark == "B" ? .black : .red)
        }
    }
    if board.current != first { board.pass() }
    return board
}

struct BoardAccessibilityTests {
    // MARK: - One square

    @Test func aSquareSaysWhereItIsAndWhichEdgeItLiesOn() {
        let speech = BoardSpeech(board: makeBoard([".....", ".....", ".....", ".....", "....."]))
        #expect(speech.label(for: at(0, 0)) == "Empty, row 3, column 3")
        #expect(speech.label(for: at(-2, 0)) == "Empty, row 3, column 1, left edge")
        #expect(speech.label(for: at(2, -2)) == "Empty, row 1, column 5, top right corner")
        #expect(speech.label(for: at(0, 2)) == "Empty, row 5, column 3, bottom edge")
    }

    @Test(arguments: Field.all)
    func everyPlaceOnAFieldHasItsOwnName(field: Field) {
        let speech = BoardSpeech(board: Board(field: field))
        let names = speech.places.map { speech.place(of: $0) }
        #expect(Set(names).count == field.ground.count)
        #expect(names.allSatisfy { $0.hasPrefix("row ") && !$0.contains("-") && !$0.contains("row 0") && !$0.contains("column 0") })
    }

    @Test func fightersAreNamedForTheListener() {
        let board = makeBoard([".....", ".....", ".B.R.", ".....", "....."])
        #expect(BoardSpeech(board: board, names: solo).label(for: at(-1, 0)) == "Your fighter, row 3, column 2")
        #expect(BoardSpeech(board: board, names: solo).label(for: at(1, 0)) == "Brood fighter, last move, row 3, column 4")
        #expect(BoardSpeech(board: board).label(for: at(-1, 0)) == "Vigil fighter, row 3, column 2")
        var lord = solo
        lord.red = "Obrem"
        #expect(BoardSpeech(board: board, names: lord).label(for: at(1, 0)) == "Obrem's fighter, last move, row 3, column 4")
    }

    @Test func pitsWallsAndTheFallenAreNamed() {
        var board = makeBoard([".....", ".f...", "..o..", ".....", "....."], skills: [.wall])
        board.place(at: at(1, 1))
        board.place(at: at(2, 2))
        board.use(.wall, at: at(1, 0))
        let speech = BoardSpeech(board: board, names: solo)
        #expect(speech.label(for: at(0, 0)) == "Pit, row 3, column 3")
        #expect(speech.refusal(at: at(0, 0)) == "There is no ground here")
        #expect(speech.label(for: at(1, 0)) == "Wall, row 3, column 4")
        #expect(speech.refusal(at: at(1, 0)) == "A wall stands here")
        #expect(speech.label(for: at(-1, -1)) == "Fallen soldier, row 2, column 2")
        #expect(speech.value(for: at(-1, -1)) == "Whoever holds him in a ring has 2 points")
        #expect(speech.refusal(at: at(-1, -1)) == "One of the fallen stands there")
        #expect(speech.refusal(at: at(9, 9)) == "Off the field")
        var own = solo
        own.ownFallen = true
        #expect(BoardSpeech(board: board, names: own).label(for: at(-1, -1)).hasPrefix("Your fallen soldier"))
    }

    @Test func capturedAndGhostFightersAreNamed() {
        var board = makeBoard([".....", ".RRR.", ".RB.R", ".RRR.", "....."], skills: [.ghost])
        let speech = BoardSpeech(board: board, names: solo)
        #expect(speech.label(for: at(0, 0)) == "Your captured fighter, row 3, column 3")
        #expect(speech.label(for: at(1, 0)) == "Ground held by the Brood, row 3, column 4")
        #expect(speech.refusal(at: at(1, 0)) == "Captured ground is out of play")
        board.use(.ghost, at: at(0, 0))
        #expect(BoardSpeech(board: board).label(for: at(0, 0)).hasPrefix("Vigil captured ghost fighter"))
    }

    // MARK: - Threats

    @Test func aSquareSaysWhatItCaptures() {
        let board = makeBoard([".....", "..B..", ".BR..", "..B..", "....."])
        let speech = BoardSpeech(board: board, names: solo)
        #expect(speech.value(for: at(1, 0)) == "You can capture 1 fighter here")
        #expect(speech.value(for: at(2, 2)) == nil)
        #expect(speech.value(for: at(0, 0)) == "You can capture it from row 3, column 4")
        #expect(speech.closings().map(\.point) == [at(1, 0)])
    }

    @Test func aRingThatLeansOnTheEdgeSaysSo() {
        let side = BoardSpeech(board: makeBoard(["B....", "R....", ".....", ".....", "....."].reversed()), names: solo)
        #expect(side.value(for: at(-1, 1)) == nil)
        let ready = makeBoard([".....", "B....", "R....", "B....", "....."])
        #expect(BoardSpeech(board: ready, names: solo).value(for: at(-1, 0)) == "You can capture 1 fighter here, against the left edge")
        let corner = makeBoard(["RB...", ".....", ".....", ".....", "....."])
        #expect(BoardSpeech(board: corner, names: solo).value(for: at(-2, -1)) == "You can capture 1 fighter here, in the top left corner")
    }

    @Test func theFallenAndTheWinCountInAThreat() {
        let board = makeBoard([".....", "..B..", ".Bf..", "..B..", "....."], target: 2)
        let speech = BoardSpeech(board: board, names: solo)
        #expect(speech.value(for: at(1, 0)) == "You can capture one of the fallen here for 2 points, and win")
        #expect(speech.value(for: at(0, 0))?.hasSuffix("You can capture him from row 3, column 4") == true)
        var after = board
        after.place(at: at(1, 0))
        #expect(BoardSpeech(board: after, names: solo).label(for: at(0, 0)) == "Fallen soldier held by you, row 3, column 3")
    }

    @Test func theInsideOfAnEnemyRingIsATrap() {
        let board = makeBoard([".....", "..R..", ".R.R.", "..R..", "....."])
        #expect(BoardSpeech(board: board, names: solo).value(for: at(0, 0)) == "A fighter here would be captured")
    }

    @Test func theGiantSaysWhatHisRingStillNeeds() {
        let giant = Set(at(0, 0).box)
        let open = makeBoard([".......", ".......", ".......", ".......", ".......", ".......", "......."], colossus: giant)
        let speech = BoardSpeech(board: open, names: solo)
        #expect(speech.label(for: at(1, 1)) == "The giant, row 5, column 5")
        #expect(speech.value(for: at(0, 0)) == "12 more fighters close the ring round him and win")
        #expect(speech.scoreSummary == "Ring the giant to win. The Brood 0 of 5")

        let near = makeBoard([".......", "..BBB..", ".B...B.", ".B...B.", ".B...B.", "..BB...", "......."], colossus: giant)
        let last = BoardSpeech(board: near, names: solo)
        #expect(last.value(for: at(0, 0)) == "1 more fighter closes the ring round him and wins")
        #expect(last.value(for: at(1, 2)) == "You can close the ring round the giant here and win")
        #expect(last.closings().map(\.point) == [at(1, 2)])
        var won = near
        won.place(at: at(1, 2))
        #expect(change(near, won, solo) == "Fighter sent. The giant is ringed. You win.")
    }

    // MARK: - Surroundings and summaries

    @Test func surroundingsAreGroupedAndEndAtTheEdge() {
        let board = makeBoard([".....", "..B..", ".B..R", "..oR.", "....."])
        #expect(
            BoardSpeech(board: board, names: solo).surroundings(of: at(0, 0))
                == "Your fighters up and left. Brood fighter down right. Pit down. Further out, Brood fighter 2 right.")
        #expect(
            BoardSpeech(board: makeBoard([".....", ".....", ".....", ".....", "....."])).surroundings(of: at(2, 0))
                == "The edge up right, right and down right.")
    }

    @Test func aBattleIntroducesItsField() {
        let field = [".....", ".f...", "..o..", "...f.", "....."]
        #expect(
            BoardSpeech(board: makeBoard(field), names: solo).arrival
                == "The battle begins. The field has 5 columns and 5 rows. 1 pit. "
                + "The fallen stand at row 2, column 2 and row 4, column 4. You 0, the Brood 0, first to 5. Your turn.")
        var options = MatchOptions()
        options.opponent = .computer
        options.opening = [at(0, -3): .red, at(1, -3): .red]
        #expect(BoardSpeech(board: options.board, names: solo).arrival.contains("2 Brood fighters stand there already, at row"))
        options.encounter = .giant
        options.field = .hill
        #expect(BoardSpeech(board: options.board, names: solo).arrival.contains("The giant fills 3 rows and 3 columns around row 2, column 4"))
    }

    @Test func theFieldIsSummed() {
        let speech = BoardSpeech(board: makeBoard([".....", "..B..", ".BR..", "..B..", "....."]), names: solo)
        #expect(
            speech.boardSummary(closings: speech.closings())
                == "You 0, the Brood 0, first to 5. The field has 5 columns and 5 rows. 4 fighters on it. "
                + "You can close a ring at row 3, column 4. Your turn.")
    }

    // MARK: - Changes

    @Test func movesAreAnnounced() {
        let empty = makeBoard([".....", ".....", ".....", ".....", "....."])
        var one = empty
        one.place(at: at(0, 0))
        var two = one
        two.place(at: at(2, -1))
        #expect(change(empty, one, solo) == "Fighter sent.")
        #expect(change(one, two, solo) == "The Brood sent a fighter to row 2, column 5, right edge.")
        #expect(change(empty, one) == "The Vigil sent a fighter to row 3, column 3. The Brood's turn.")
        #expect(change(one, one) == nil)
        #expect(change(two, one) == "Taken back. The Brood's turn.")
        #expect(change(one, empty, solo) == "Taken back. Your turn.")
        #expect(change(two, Board(field: .named(.lake)), solo)?.hasPrefix("The battle begins.") == true)
    }

    @Test func capturesAndEndingsAreAnnounced() {
        let before = makeBoard([".....", "B....", "R....", "B....", "....."], target: 2)
        var after = before
        after.place(at: at(-1, 0))
        #expect(
            change(before, after, solo)
                == "Fighter sent. You captured 1 fighter, against the left edge. You 1, the Brood 0. You need 1 more point to win.")

        let last = makeBoard([".....", "B....", "R....", "B....", "....."], target: 1)
        var won = last
        won.place(at: at(-1, 0))
        #expect(change(last, won, solo) == "Fighter sent. You captured 1 fighter, against the left edge. You win, 1 to 0.")
    }

    @Test func aFullFieldSaysWhyItEnded() {
        var board = makeBoard(["...", "...", "..."])
        let squares = [at(0, 0), at(-1, -1), at(1, 1), at(1, -1), at(-1, 1), at(0, -1), at(-1, 0), at(0, 1)]
        for point in squares where !board.isFinished { board.place(at: point) }
        let before = board
        if let point = board.field?.squares.first(where: board.isLegal) { board.place(at: point) }
        #expect(board.ending == .fullField || before.isFinished)
        if board.ending == .fullField {
            #expect(change(before, board, solo)?.contains("No square is left") == true)
        }
    }

    @Test func freedPrisonersAreAnnounced() {
        let before = makeBoard([".....", ".RRR.", ".RBfR", ".RRR.", "....."], skills: [.bomb], target: 9)
        #expect(before.score(for: .red) == 3)
        var after = before
        after.use(.bomb, at: at(1, -1))
        let text = change(before, after, solo) ?? ""
        #expect(text.hasPrefix("You used Bomb, "), "\(text)")
        #expect(text.contains("The Brood no longer holds one of the fallen"), "\(text)")
    }

    @Test func aMissedTurnIsAnnounced() {
        let before = makeBoard([".....", ".....", "..B..", ".....", "....."], first: .red)
        var after = before
        after.pass()
        #expect(change(before, after, solo) == "Time ran out. Your turn.")
    }

    @Test func aNewThreatIsAnnounced() {
        var before = makeBoard([".....", "..R..", ".RB..", ".....", "....."])
        before.pass()
        var after = before
        after.place(at: at(0, 1))
        #expect(
            change(before, after, solo)
                == "The Brood sent a fighter to row 4, column 3. The Brood could capture 1 fighter next.")
    }

    @Test(arguments: Skill.allCases)
    func everySkillIsAnnounced(skill: Skill) {
        let before = makeBoard(
            [".......", ".RRR...", "RB..R..", ".RRR...", ".......", ".......", "BR....."], skills: [skill], target: 100)
        #expect(before.status(of: skill) == .ready)
        var board = before
        let used = board.use(skill, at: skill.needsTarget ? board.targets(for: skill).min() : nil)
        #expect(used)
        let text = change(before, board, solo) ?? ""
        #expect(text.hasPrefix("You used \(skill.spokenName), "), "\(text)")
        #expect(text.contains(skill == .double ? "Now send 2 fighters" : "Now send your fighter"), "\(text)")
        #expect(change(board, before, solo)?.hasPrefix("Taken back") == true)
    }

    @Test func oathsAtWorkAreAnnounced() {
        // Devour closes a ring, and is ready again.
        let before = makeBoard([".....", "..B..", ".BRR.", "..B..", "....."], skills: [.devour], oaths: [.black: [.skaiv]])
        var after = before
        after.use(.devour, at: at(1, 0))
        #expect(change(before, after, solo)?.hasPrefix("You used Devour, at row 3, column 4. It is ready again") == true)

        // The bell answers a ring of the enemy.
        var used = makeBoard([".....", "..R..", ".RB..", "..R..", "...R."], skills: [.bomb], oaths: [.black: [.answeringBell]])
        used.use(.bomb, at: at(2, 2))
        used.place(at: at(-2, -2))
        var rung = used
        rung.place(at: at(1, 0))
        #expect(change(used, rung, solo)?.contains("The answering bell: all your skills are ready") == true)
    }

    @Test func selectingASkillSaysHowManyPlacesItHas() {
        let board = makeBoard([".....", ".....", ".BR.R", ".....", "....."], skills: [.devour])
        let idle = BoardSpeech(board: board, names: solo)
        let choosing = BoardSpeech(board: board, names: solo, selectedSkill: .devour)
        #expect(choosing.announcement(from: idle) == "Devour, 2 places to use it.")
        #expect(idle.announcement(from: choosing) == nil)
        #expect(choosing.value(for: at(0, 0)) == "Devour can be used here")
        #expect(choosing.refusal(at: at(1, 0)) == "Devour can't be used here")
        #expect(choosing.hint(for: at(0, 0)) == "Uses Devour here")
        #expect(idle.usableSkills(at: at(0, 0)) == [.devour])
        #expect(idle.usableSkills(at: at(-1, 0)).isEmpty)
    }

    @Test func cloneAsksForAFighterUnderIvaunsOath() {
        let rows = [".....", ".B...", ".....", "...B.", "....."]
        let sworn = makeBoard(rows, skills: [.clone], oaths: [.black: [.ivaun]])
        let speech = BoardSpeech(board: sworn, names: solo)
        #expect(speech.usableSkills(at: at(-1, -1)) == [.clone])
        #expect(speech.usableSkills(at: at(1, 1)) == [.clone])
        #expect(speech.usableSkills(at: at(0, 0)).isEmpty)
        let choosing = BoardSpeech(board: sworn, names: solo, selectedSkill: .clone)
        #expect(choosing.announcement(from: speech) == "Clone, 2 places to use it.")
        #expect(choosing.value(for: at(-1, -1)) == "Clone can be used here")
        var after = sworn
        let isUsed = after.use(.clone, at: at(-1, -1))
        #expect(isUsed)
        #expect(change(sworn, after, solo) == "You used Clone, 4 new fighters. Now send your fighter.")

        // Without the oath it works around the last fighter, from its seal alone.
        let plain = makeBoard(rows, skills: [.clone])
        #expect(BoardSpeech(board: plain, names: solo).usableSkills(at: at(-1, -1)).isEmpty)
    }

    @Test func waitingAndTakenSquaresAreRefused() {
        let board = makeBoard([".....", ".....", "..B..", ".....", "....."], first: .red)
        let waiting = BoardSpeech(board: board, names: solo, acceptsMoves: false)
        #expect(waiting.refusal(at: at(1, 1)) == "The Brood is still playing")
        #expect(waiting.hint(for: at(1, 1)) == nil)
        let ready = BoardSpeech(board: board)
        #expect(ready.refusal(at: at(0, 0)) == "There is already a fighter here")
        #expect(ready.hint(for: at(1, 1)) == "Sends a Brood fighter here")
    }

    // MARK: - Finding a way around

    @Test(arguments: Field.all, BoardSpeech.Direction.allCases)
    func walkingNeverLeavesTheField(field: Field, direction: BoardSpeech.Direction) {
        let speech = BoardSpeech(board: Board(field: field))
        for point in field.ground {
            for steps in [1, 5] {
                if let end = speech.walk(from: point, direction, by: steps) { #expect(field.ground.contains(end) && end != point) }
            }
            #expect((speech.walk(from: point, direction) == nil) == !field.ground.contains(point.moved(direction)))
        }
        #expect(field.ground.contains(speech.onField(at(40, -40))))
        #expect(speech.onField(at(0, 0)) == at(0, 0))
    }

    @Test func rotorsStepThroughOneKindInReadingOrder() {
        let speech = BoardSpeech(board: makeBoard([".....", ".B.R.", "..B..", ".f...", "....."]), names: solo)
        let mine = speech.points(of: .ownFighters, closings: [])
        #expect(mine == [at(-1, -1), at(0, 0)])
        #expect(speech.points(of: .enemyFighters, closings: []) == [at(1, -1)])
        #expect(speech.points(of: .fallen, closings: []) == [at(-1, 1)])
        #expect(BoardSpeech.next(in: mine, after: at(-1, -1), forward: true) == at(0, 0))
        #expect(BoardSpeech.next(in: mine, after: at(0, 0), forward: true) == nil)
        #expect(BoardSpeech.next(in: mine, after: at(1, -1), forward: false) == at(-1, -1))
    }

    @Test func switchControlGetsAFewUsefulStops() {
        let speech = BoardSpeech(board: makeBoard([".....", "..B..", ".BR..", "..B..", "....."]))
        #expect(speech.keyPoints(around: at(2, 2), closings: speech.closings()) == [at(2, 2), at(1, 0), at(0, 1)])
        #expect(speech.keyPoints(around: at(1, 0), closings: speech.closings(), limit: 1) == [at(1, 0)])
    }

    // MARK: - Words

    /// Plays quick matches on every field and listens to all of it.
    @Test(arguments: Field.Place.allCases, [Encounter.clash, .giant])
    func nothingSpeaksInTheWordsOfTheCode(place: Field.Place, encounter: Encounter) {
        var options = MatchOptions()
        options.field = place
        options.encounter = encounter
        options.skills = Skill.allCases
        options.cooldowns = [:]
        options.oaths = Set(Oath.allCases)
        options.redOaths = [.obrem, .answeringBell]
        var board = options.board
        var heard: [String] = [BoardSpeech(board: board).arrival]
        var step = 0
        while !board.isFinished, step < 60 {
            let before = board
            let skill = Skill.allCases[step % Skill.allCases.count]
            if board.status(of: skill) == .ready {
                let targets = board.targets(for: skill).sorted()
                board.use(skill, at: board.needsTarget(skill) ? targets.first : nil)
                heard.append(change(before, board, solo) ?? "")
            }
            let after = board
            let free = Field.named(place).squares.sorted().filter(board.isLegal)
            guard !free.isEmpty else { break }
            board.place(at: free[(step * 7) % free.count])
            heard.append(change(after, board, step % 2 == 0 ? solo : BoardNames()) ?? "")
            step += 1
            guard step % 12 == 0 else { continue }
            for selected in [nil, Skill.bomb] {
                let speech = BoardSpeech(board: board, names: solo, selectedSkill: selected)
                let closings = speech.closings()
                heard.append(speech.boardSummary(closings: closings))
                for point in speech.places {
                    heard += [speech.label(for: point), speech.surroundings(of: point)]
                    heard += [speech.value(for: point, closings: closings), speech.hint(for: point), speech.refusal(at: point)]
                        .compactMap(\.self)
                }
            }
        }
        heard += BoardSpeech.Landmark.allCases.map(\.name) + Skill.allCases.map(\.spokenName)
        #expect(step > 5)
        let banned: Set = ["stone", "stones", "crossing", "crossings", "dot", "dots", "loop", "loops", "onyx", "ember", "optional"]
        for text in heard {
            let words = Set(text.lowercased().split { !$0.isLetter }.map(String.init))
            #expect(words.isDisjoint(with: banned), "\(text)")
            #expect(!text.contains("..") && !text.contains(" ,") && !text.contains("  "), "\(text)")
        }
    }

    private func change(_ old: Board, _ new: Board, _ names: BoardNames = BoardNames()) -> String? {
        BoardSpeech(board: new, names: names).announcement(from: BoardSpeech(board: old, names: names))
    }
}
