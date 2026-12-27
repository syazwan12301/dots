/// How the players are called aloud, and which side the listener is on.
nonisolated struct BoardNames: Equatable, Sendable {
    var black = "Vigil"
    var red = "Brood"
    /// The listener's side against the computer, or nil when two people share the device.
    var viewer: Player?
    /// Whether the fallen are the listener's own, lost in the battle before.
    var ownFallen = false
}

/// Puts the board into words. It knows nothing about the screen.
///
/// Rows count from the far edge of the field and columns from its left, both from 1. An endless
/// board has no edge, so there positions are steps from the center.
nonisolated struct BoardSpeech: Equatable, Sendable {
    let board: Board
    let names: BoardNames
    /// Whether the listener can play now.
    let acceptsMoves: Bool
    let selectedSkill: Skill?
    /// Where the selected skill can be used.
    let targets: Set<Point>

    static let center = Point(column: 0, row: 0)

    init(
        board: Board, names: BoardNames = BoardNames(), acceptsMoves: Bool = true,
        selectedSkill: Skill? = nil
    ) {
        self.board = board
        self.names = names
        self.acceptsMoves = acceptsMoves
        self.selectedSkill = selectedSkill
        targets = selectedSkill.map(board.targets) ?? []
    }

    /// Whose point of view the words take.
    var listener: Player { names.viewer ?? board.current }

    /// The last move while its fighter still stands.
    var lastMove: Point? {
        guard let last = board.lastMove, board.dot(at: last) != nil else { return nil }
        return last
    }
}

// MARK: - One square

nonisolated extension BoardSpeech {
    /// What is on a square, then where it is: "Brood fighter, row 3, column 7, right edge".
    func label(for point: Point) -> String {
        let last = point == lastMove ? ", last move" : ""
        return "\(thing(at: point).capitalizedFirst)\(last), \(place(of: point))"
    }

    /// What could happen on a square, or nil if there's nothing to say. Pass `closings` if they
    /// are known already.
    func value(for point: Point, closings: [Closing]? = nil) -> String? {
        var parts: [String] = []
        if let selectedSkill {
            guard targets.contains(point) else { return nil }
            parts.append(selectedSkill.affectsBox
                ? boxSummary(for: selectedSkill, around: point)
                : "\(selectedSkill.spokenName) can be used here")
        } else if board.isLegal(point) {
            if ringsGiant(at: point) {
                parts.append("\(subject(.black).capitalizedFirst) can close the ring round the giant here and win")
            }
            for captor in [listener, listener.opponent] {
                guard let closing = board.closing(at: point, by: captor), !closing.captured.isDisjoint(with: spoils) else { continue }
                parts.append("\(subject(captor).capitalizedFirst) can capture \(gain(of: closing))")
            }
            if listener == board.current, board.preview(at: point)?.isDoomed == true {
                parts.append("A fighter here would be captured")
            }
        } else if board.colossus.contains(point) {
            parts.append(giantProgress)
        } else if !board.isFinished {
            let known = closings ?? self.closings()
            if board.fallen.contains(point) {
                parts.append("Whoever holds him in a ring has \(Board.fallenValue) points")
                parts += [listener, listener.opponent].compactMap { danger(at: point, from: $0, closings: known) }
            } else if let player = board.dot(at: point), !board.isCaptured(point) {
                parts += [danger(at: point, from: player.opponent, closings: known)].compactMap(\.self)
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: ". ")
    }

    func hint(for point: Point) -> String? {
        guard refusal(at: point) == nil else { return nil }
        if let selectedSkill { return "Uses \(selectedSkill.spokenName) here" }
        return names.viewer == nil ? "Sends a \(adjective(board.current)) fighter here" : "Sends your fighter here"
    }

    /// Why choosing this square would do nothing, or nil if it would do something.
    func refusal(at point: Point) -> String? {
        if board.isFinished { return "The match is over" }
        guard acceptsMoves else {
            return "\(subject(board.current).capitalizedFirst) \(names.viewer == nil ? "is" : "is still") playing"
        }
        if let selectedSkill {
            return targets.contains(point) ? nil : "\(selectedSkill.spokenName) can't be used here"
        }
        if board.isLegal(point) { return nil }
        if isBeyondEdge(point) { return "Off the field" }
        if isPit(point) { return "There is no ground here" }
        if board.fallen.contains(point) { return "One of the fallen stands there" }
        if board.colossus.contains(point) { return "The giant stands here" }
        if board.dot(at: point) != nil { return "There is already a fighter here" }
        return board.walls.contains(point) ? "A wall stands here" : "Captured ground is out of play"
    }

    /// The skills the player could use on this square right now.
    func usableSkills(at point: Point) -> [Skill] {
        guard acceptsMoves, !board.isFinished else { return [] }
        return board.skills(of: board.current).filter {
            board.needsTarget($0) && board.status(of: $0) == .ready && board.targets(for: $0).contains(point)
        }
    }

    /// The eight neighbors, then the first thing in each direction where the next square is empty.
    func surroundings(of point: Point) -> String {
        var near: [(thing: String, directions: [String])] = []
        var far: [String] = []
        for direction in Direction.allCases {
            let neighbor = point.moved(direction)
            if isOccupied(neighbor) {
                let kind = thing(at: neighbor)
                if let index = near.firstIndex(where: { $0.thing == kind }) {
                    near[index].directions.append(direction.name)
                } else {
                    near.append((kind, [direction.name]))
                }
            } else if let steps = (2...6).first(where: { isOccupied(point.moved(direction, by: $0)) }),
                      !isBeyondEdge(point.moved(direction, by: steps)) {
                far.append("\(thing(at: point.moved(direction, by: steps))) \(steps) \(direction.name)")
            }
        }
        var sentences = near.map { group in
            let isCounted = ["fighter", "soldier", "wall", "pit"].contains { group.thing.hasSuffix($0) }
            let plural = group.directions.count > 1 && isCounted ? "s" : ""
            return "\((group.thing + plural).capitalizedFirst) \(group.directions.spokenList)"
        }
        if near.isEmpty { sentences.append("Nothing next to it") }
        if !far.isEmpty { sentences.append("Further out, \(far.joined(separator: ", "))") }
        return sentences.joined(separator: ". ") + "."
    }

    /// "your captured fighter", "wall", "empty".
    private func thing(at point: Point) -> String {
        if isBeyondEdge(point) { return "the edge" }
        if isPit(point) { return "pit" }
        if board.colossus.contains(point) { return "the giant" }
        if board.fallen.contains(point) {
            let soldier = names.ownFallen ? "your fallen soldier" : "fallen soldier"
            return holder(of: point).map { "\(soldier) held by \(object($0))" } ?? soldier
        }
        if let player = board.dot(at: point) {
            var words = [adjective(player)]
            if board.isCaptured(point) { words.append("captured") }
            if board.ghosts.contains(point) { words.append("ghost") }
            if board.bounties.contains(point) { words.append("bounty") }
            return (words + ["fighter"]).joined(separator: " ")
        }
        if board.walls.contains(point) { return "wall" }
        if let captor = holder(of: point) { return "ground held by \(object(captor))" }
        return "empty"
    }

    private func isOccupied(_ point: Point) -> Bool { thing(at: point) != "empty" }

    private func isPit(_ point: Point) -> Bool { board.field?.pits.contains(point) ?? false }

    private func isBeyondEdge(_ point: Point) -> Bool { !(board.field?.ground.contains(point) ?? true) }

    private func holder(of point: Point) -> Player? {
        board.captures.first { $0.region.contains(point) }?.player
    }

    private func boxSummary(for skill: Skill, around point: Point) -> String {
        let owners = point.box.compactMap(board.dot)
        let mine = owners.filter { $0 == listener }.count
        let their = adjective(listener.opponent)
        return "\(skill.spokenName) box holds \(mine) \(names.viewer == nil ? adjective(listener) : "of yours")"
            + ", \(owners.count - mine) \(names.viewer == nil ? their : "of theirs")"
    }
}

// MARK: - Positions

nonisolated extension BoardSpeech {
    /// "row 3, column 5", and which edge the square lies on.
    func place(of point: Point) -> String { Self.place(of: point, on: board.field) }

    static func place(of point: Point, on field: Field?) -> String {
        guard let field else { return point == center ? "center" : steps(from: center, to: point) }
        let place = "row \(point.row - field.top + 1), column \(point.column - field.left + 1)"
        return field.sides(of: point).spoken.map { "\(place), \($0)" } ?? place
    }

    static func steps(from start: Point, to end: Point) -> String {
        let columns = end.column - start.column
        let rows = end.row - start.row
        var parts: [String] = []
        if columns != 0 { parts.append("\(abs(columns)) \(columns > 0 ? "right" : "left")") }
        if rows != 0 { parts.append("\(abs(rows)) \(rows > 0 ? "down" : "up")") }
        return parts.isEmpty ? "same square" : parts.joined(separator: ", ")
    }

    /// Without the edge, for the middle of a sentence.
    private func shortPlace(of point: Point) -> String {
        guard board.field != nil else { return place(of: point) }
        return place(of: point).split(separator: ", ").prefix(2).joined(separator: ", ")
    }
}

// MARK: - Threats

nonisolated extension BoardSpeech {
    /// Every square where either player could capture, or ring the giant, with one fighter, in
    /// reading order.
    func closings() -> [Closing] {
        let known = board.closings()
        guard !board.colossus.isEmpty, let field = board.field else { return known }
        let onGiant = field.squares.filter { point in
            ringsGiant(at: point) && !known.contains { $0.point == point && $0.captor == .black }
        }
        return (known + onGiant.map { Closing(captor: .black, point: $0, captured: [], points: 0) })
            .sorted { $0.point < $1.point }
    }

    private func ringsGiant(at point: Point) -> Bool {
        !board.colossus.isEmpty && board.colossus.isSubset(of: board.ground(closedAt: point, by: .black))
    }

    /// What can be captured, besides the giant.
    private var spoils: Set<Point> { Set(board.dots.keys).union(board.fallen) }

    /// "2 fighters and one of the fallen here for 4 points, against the left edge".
    private func gain(of closing: Closing) -> String {
        let taken = taken(closing.captured)
        let fighters = closing.captured.count { board.dot(at: $0) != nil }
        let worth = closing.points == fighters
            ? "" : " for \(closing.points) \(closing.points == 1 ? "point" : "points")"
        let score = board.score(for: closing.captor) + closing.points
        let wins = score >= board.target && (closing.captor == .red || board.colossus.isEmpty)
        return "\(taken) here" + worth + lean(of: board.ground(closedAt: closing.point, by: closing.captor)) + (wins ? ", and win" : "")
    }

    /// "2 fighters and one of the fallen".
    private func taken(_ points: Set<Point>) -> String {
        let fighters = points.count { board.dot(at: $0) != nil }
        let soldiers = points.count(where: board.fallen.contains)
        var parts: [String] = []
        if fighters > 0 { parts.append("\(fighters) \(fighters == 1 ? "fighter" : "fighters")") }
        if soldiers > 0 { parts.append(soldiers == 1 ? "one of the fallen" : "\(soldiers) of the fallen") }
        return parts.joined(separator: " and ")
    }

    /// Where the edge closes a ring round this ground: ", against the left edge".
    private func lean(of ground: Set<Point>) -> String {
        guard let field = board.field else { return "" }
        let sides = ground.reduce(into: Field.Sides()) { $0.formUnion(field.sides(of: $1)) }
        return sides.spoken.map { sides.isCorner ? ", in the \($0)" : ", against the \($0)" } ?? ""
    }

    /// How close the enemy is to capturing what stands here.
    private func danger(at point: Point, from captor: Player, closings: [Closing]) -> String? {
        guard holder(of: point) != captor else { return nil }
        let pronoun = board.fallen.contains(point) ? "him" : "it"
        if let closing = closings.first(where: { $0.captor == captor && $0.captured.contains(point) }) {
            return "\(subject(captor).capitalizedFirst) can capture \(pronoun) from \(shortPlace(of: closing.point))"
        }
        guard LoopFinder.missingPoints(around: point, by: captor, on: board)?.count == 2 else { return nil }
        return "\(subject(captor).capitalizedFirst) \(captor == names.viewer ? "need" : "needs") 2 more to ring \(pronoun)"
    }

    /// Fighters still missing from the ring round the giant, or nil if there is no way round him.
    private var missingRoundGiant: Int? {
        board.giant.flatMap { LoopFinder.missingPoints(around: $0, by: .black, on: board)?.count }
    }

    private var giantProgress: String {
        if board.isFinished { return board.winner == .black ? "He is ringed" : "He still stands" }
        guard let missing = missingRoundGiant else { return "There is no way round him now" }
        return "\(missing) more \(missing == 1 ? "fighter closes" : "fighters close") the ring round him and \(missing == 1 ? "wins" : "win")"
    }
}

// MARK: - Summaries

nonisolated extension BoardSpeech {
    /// "You 2, the Brood 1, first to 5".
    var scoreSummary: String {
        guard board.colossus.isEmpty else {
            return "Ring the giant to win. \(subject(.red).capitalizedFirst) \(board.score(for: .red)) of \(board.target)"
        }
        return "\(scores), first to \(board.target)"
    }

    /// The field, and what stands on it before the first move.
    private func fieldSummary(inFull: Bool) -> [String] {
        guard let field = board.field else { return [] }
        var sentences = ["The field has \(field.columnCount) columns and \(field.rowCount) rows"]
        func list(_ points: Set<Point>) -> String { points.sorted().map(shortPlace).spokenList }
        if !field.pits.isEmpty {
            let pits = "\(field.pits.count) \(field.pits.count == 1 ? "pit" : "pits")"
            sentences.append(inFull ? "\(pits), at \(list(field.pits))" : pits)
        }
        if !board.fallen.isEmpty {
            let whose = names.ownFallen ? "The fallen are your own. They stand" : "The fallen stand"
            sentences.append("\(whose) at \(list(board.fallen))")
        }
        if let giant = board.giant { sentences.append("The giant fills 3 rows and 3 columns around \(shortPlace(of: giant))") }
        return sentences
    }

    /// What to say when a battle comes on screen: all of it, or what a match underway has come to.
    var arrival: String {
        guard board.lastMove == nil, board.captures.isEmpty else { return boardSummary(closings: []) }
        var sentences = ["The battle begins"] + fieldSummary(inFull: false)
        for player in [listener, listener.opponent] {
            let there = Set(board.dots.keys.filter { board.dots[$0] == player })
            guard !there.isEmpty else { continue }
            sentences.append(
                "\(there.count) \(adjective(player)) \(there.count == 1 ? "fighter stands" : "fighters stand") there already, at "
                    + there.sorted().map(shortPlace).spokenList)
        }
        return (sentences + [scoreSummary, turn]).joined(separator: ". ") + "."
    }

    func boardSummary(closings: [Closing]) -> String {
        var sentences = [scoreSummary] + fieldSummary(inFull: true)
        let count = board.dots.count
        sentences.append(count == 0 ? "Nobody has been sent yet" : "\(count) \(count == 1 ? "fighter" : "fighters") on it")
        for player in [listener, listener.opponent] {
            let held = board.heldFallen(by: player).count
            if held > 0 { sentences.append("\(subject(player).capitalizedFirst) \(verb("hold", player)) \(held) of the fallen") }
        }
        if !board.colossus.isEmpty { sentences.append(giantProgress) }
        for captor in [listener, listener.opponent] {
            let places = closings.filter { $0.captor == captor }.map(\.point).nearest(to: lastMove ?? Self.center)
            guard let first = places.first else { continue }
            let more = places.count > 1 ? ", and at \(places.count - 1) more" : ""
            sentences.append("\(subject(captor).capitalizedFirst) can close a ring at \(shortPlace(of: first))\(more)")
        }
        sentences.append(turn)
        return sentences.joined(separator: ". ") + "."
    }

    private var scores: String {
        [listener, listener.opponent]
            .map { "\(subject($0)) \(board.score(for: $0))" }
            .joined(separator: ", ").capitalizedFirst
    }

    private var turn: String {
        guard let winner = board.winner else { return "\(owner(board.current).capitalizedFirst) turn" }
        let wins = "\(subject(winner).capitalizedFirst) \(verb("win", winner))"
        let (high, low) = (board.score(for: winner), board.score(for: winner.opponent))
        guard board.colossus.isEmpty else {
            if board.ending == .fullField { return "No square is left, and the giant still stands. \(wins)" }
            return winner == .black ? "The giant is ringed. \(wins)" : "\(wins), with \(high) of \(board.target)"
        }
        guard board.ending == .fullField else { return "\(wins), \(high) to \(low)" }
        return high == low
            ? "No square is left. Level at \(high), and whoever moved second wins. \(wins)"
            : "No square is left. \(wins), \(high) to \(low)"
    }
}

// MARK: - Changes

nonisolated extension BoardSpeech {
    /// What to say after a change on the board, or nil if there's nothing to say.
    func announcement(from old: BoardSpeech) -> String? {
        guard board != old.board else {
            guard let selectedSkill, selectedSkill != old.selectedSkill else { return nil }
            let places = "\(targets.count) \(targets.count == 1 ? "place" : "places")"
            return "\(selectedSkill.spokenName), \(places) to use it."
        }
        guard continues(old.board) else { return arrival }

        let actor = old.board.current
        var sentences: [String] = []
        var isNewTurn = board.current != actor
        if let use = skillUse(since: old) {
            sentences.append(use)
        } else if let last = board.lastMove, old.board.dot(at: last) == nil, board.dot(at: last) == actor {
            if actor == names.viewer {
                sentences.append("Fighter sent")
            } else {
                sentences.append("\(subject(actor).capitalizedFirst) sent a fighter to \(place(of: last))")
                // Against the computer its move already says whose turn is next.
                if names.viewer != nil { isNewTurn = false }
            }
        } else {
            var passed = old.board
            passed.pass()
            sentences.append(board == passed ? "Time ran out" : "Taken back")
        }

        for captor in [actor, actor.opponent] { sentences += captures(by: captor, since: old) }
        sentences += news(since: old)

        let scoresChanged = [Player.black, .red].contains { board.score(for: $0) != old.board.score(for: $0) }
        if board.isFinished {
            sentences.append(turn)
            return sentences.joined(separator: ". ") + "."
        }
        if scoresChanged { sentences.append(board.colossus.isEmpty ? scores : scoreSummary) }
        for player in [listener, listener.opponent] where board.isMatchPoint(for: player) && !old.board.isMatchPoint(for: player) {
            sentences.append("\(subject(player).capitalizedFirst) \(verb("need", player)) 1 more point to win")
        }
        if isNewTurn {
            // The computer answers at once, so its turn needs no announcement.
            if names.viewer == nil || board.current == names.viewer { sentences.append(turn) }
        } else if board.current == actor, acceptsMoves {
            sentences.append(
                board.placedThisTurn ? "\(board.dotsLeft) more to send"
                    : board.dotsLeft > 1 ? "Now send \(board.dotsLeft) fighters" : "Now send your fighter")
        }
        return sentences.joined(separator: ". ") + "."
    }

    /// Whether this board can be one move, skill, missed turn or undo away from another.
    private func continues(_ other: Board) -> Bool {
        board.field == other.field && board.target == other.target && board.first == other.first
            && board.colossus == other.colossus && board.oaths == other.oaths
            && (board.lastMove != nil || Set(board.dots.keys).isSubset(of: other.dots.keys) && other.dots.count - board.dots.count <= 3)
            && Set(board.dots.keys).symmetricDifference(other.dots.keys).count <= 16
    }

    /// What was taken and what was lost since another board.
    private func captures(by captor: Player, since old: BoardSpeech) -> [String] {
        var sentences: [String] = []
        let prisoner = captor.opponent
        let fighters = board.dots.keys.filter {
            board.dots[$0] == prisoner && board.isCaptured($0) && !old.board.isCaptured($0)
        }
        let soldiers = board.heldFallen(by: captor).subtracting(old.board.heldFallen(by: captor))
        let taken = Set(fighters).union(soldiers)
        if !taken.isEmpty {
            let ground = board.captures
                .filter { $0.player == captor && !$0.region.isDisjoint(with: taken) }
                .reduce(into: Set<Point>()) { $0.formUnion($1.region) }
            sentences.append("\(subject(captor).capitalizedFirst) captured \(self.taken(taken))\(lean(of: ground))")
        }
        let freed = board.freedDots(of: prisoner, since: old.board)
        if freed > 0 {
            sentences.append("\(freed) \(adjective(prisoner)) \(freed == 1 ? "fighter is" : "fighters are") free again")
        }
        let lost = old.board.heldFallen(by: captor).subtracting(board.heldFallen(by: captor))
        // Taken by the other side has been said.
        if lost.contains(where: { holder(of: $0) == nil }) {
            sentences.append("\(subject(captor).capitalizedFirst) no longer \(verb("hold", captor)) \(self.taken(lost))")
        }
        return sentences
    }

    /// What the eye sees for itself: an oath at work, a new threat, the ring round the giant.
    private func news(since old: BoardSpeech) -> [String] {
        guard !board.isFinished else { return [] }
        var sentences: [String] = []
        for player in [listener, listener.opponent] {
            let rang = old.board.skills(of: player).contains { old.board.cooldown(of: $0, for: player) > 1 }
                && board.skills(of: player).allSatisfy { board.cooldown(of: $0, for: player) == 0 }
            if board.hasOath(.answeringBell, player), rang {
                sentences.append("The answering bell: all \(owner(player)) skills are ready")
            }
            if old.board.isSworn(player), !board.isSworn(player) {
                sentences.append("Ulvenne's oath: \(owner(player)) captured fighter can still hold rings")
            }
        }
        if board.current != old.board.current, board.dotsLeft > 1 {
            sentences.append("The last stand: \(subject(board.current)) \(verb("send", board.current)) \(board.dotsLeft) fighters")
        }
        if let missing = missingRoundGiant, missing != old.missingRoundGiant {
            sentences.append("\(missing) more to ring the giant")
        }
        if board.current == listener, board.current != old.board.current {
            let threatened = board.threatened(for: listener)
            if !threatened.isSubset(of: old.board.threatened(for: listener)) {
                let count = threatened.count
                sentences.append(
                    "\(subject(listener.opponent).capitalizedFirst) could capture \(count) \(count == 1 ? "fighter" : "fighters") next")
            }
        }
        return sentences
    }

    /// Which skill was used and what it did, read from the difference between two boards.
    private func skillUse(since old: BoardSpeech) -> String? {
        let actor = old.board.current
        guard board.current == actor, board.dotsLeft >= old.board.dotsLeft, !old.board.placedThisTurn else { return nil }
        let used = board.skills(of: actor).first {
            let isHalved = $0 == .twist && board.hasOath(.veshrin, actor)
            return old.board.cooldown(of: $0, for: actor) == 0
                && board.cooldown(of: $0, for: actor) == (isHalved ? $0.cooldown / 2 : $0.cooldown)
        }
        if let used { return "\(subject(actor).capitalizedFirst) used \(used.spokenName)\(effect(of: used, from: old))" }
        // An oath or the answering bell can make a skill ready again at once.
        guard board.skills(of: actor).contains(where: {
            board.status(of: $0) == .usedThisTurn && old.board.status(of: $0) != .usedThisTurn
        }) else { return nil }
        if board.hasOath(.skaiv, actor), board.dots.contains(where: { old.board.dots[$0.key] == actor.opponent && $0.value == actor }) {
            return "\(subject(actor).capitalizedFirst) used Devour\(effect(of: .devour, from: old)). It is ready again"
        }
        return "\(subject(actor).capitalizedFirst) used a skill"
    }

    private func effect(of skill: Skill, from old: BoardSpeech) -> String {
        func at(_ points: Set<Point>) -> String { points.min().map { ", at \(shortPlace(of: $0))" } ?? "" }
        func count(_ number: Int) -> String { "\(number) \(number == 1 ? "fighter" : "fighters")" }
        let actor = old.board.current
        let kept = Set(board.dots.filter { old.board.dots[$0.key] == $0.value }.keys)
        let changed = Set(board.dots.keys).union(old.board.dots.keys).subtracting(kept)
        switch skill {
        case .clone: return ", \(changed.count) new \(changed.count == 1 ? "fighter" : "fighters")"
        case .double: return ", \(board.dotsLeft) fighters this turn"
        case .bomb: return ", \(count(changed.count)) cleared"
        case .twist: return ", 9 squares turned"
        case .devour: return at(changed)
        case .suicide:
            let own = changed.filter { old.board.dots[$0] == actor }
            let others = changed.count - own.count
            return at(own) + (others > 0 ? ", and \(count(others)) of the enemy fell with it" : "")
        // Closing a ring with a ghost can turn it back into an ordinary fighter.
        case .ghost:
            let woken = board.ghosts.subtracting(old.board.ghosts)
            return woken.count > 1 ? ", \(count(woken.count)) can hold rings again" : at(woken)
        case .bounty:
            let marked = board.bounties.subtracting(old.board.bounties)
            return marked.count > 1 ? ", on \(count(marked.count))" : at(marked)
        case .wall: return at(board.walls.subtracting(old.board.walls))
        }
    }
}

// MARK: - Finding a way around

nonisolated extension BoardSpeech {
    enum Direction: Int, CaseIterable, Sendable {
        case up, upRight, right, downRight, down, downLeft, left, upLeft

        var name: String {
            switch self {
            case .up: "up"
            case .upRight: "up right"
            case .right: "right"
            case .downRight: "down right"
            case .down: "down"
            case .downLeft: "down left"
            case .left: "left"
            case .upLeft: "up left"
            }
        }
    }

    /// The things a listener can jump between.
    enum Landmark: CaseIterable, Sendable {
        case ownFighters, enemyFighters, fallen, closings, targets

        var name: String {
            switch self {
            case .ownFighters: "My fighters"
            case .enemyFighters: "Enemy fighters"
            case .fallen: "The fallen"
            case .closings: "Rings to close"
            case .targets: "Skill targets"
            }
        }
    }

    /// The squares of one kind, in reading order.
    func points(of landmark: Landmark, closings: [Closing]) -> [Point] {
        let points: Set<Point> = switch landmark {
        case .ownFighters: Set(board.dots.filter { $0.value == listener }.keys)
        case .enemyFighters: Set(board.dots.filter { $0.value != listener }.keys).union([board.giant].compactMap(\.self))
        case .fallen: board.fallen
        case .closings: Set(closings.map(\.point))
        case .targets: targets
        }
        return points.sorted()
    }

    /// The next point after `current`, or nil at the end.
    static func next(in points: [Point], after current: Point, forward: Bool) -> Point? {
        forward ? points.first { current < $0 } : points.last { $0 < current }
    }

    /// Every place on the field, the pits too, so that a finger never finds silence on it.
    var places: [Point] { board.field?.ground.sorted() ?? [] }

    /// Where a step or a longer one in a direction ends. It stops at the edge, and is nil if
    /// it can't even begin.
    func walk(from point: Point, _ direction: Direction, by steps: Int = 1) -> Point? {
        (1...steps).map { point.moved(direction, by: $0) }.prefix { !isBeyondEdge($0) }.last
    }

    /// The point itself, or the place on the field closest to it.
    func onField(_ point: Point) -> Point {
        isBeyondEdge(point) ? places.nearest(to: point).first ?? point : point
    }

    /// The few squares worth stopping at when each stop costs time, nearest first.
    func keyPoints(around cursor: Point, closings: [Closing], limit: Int = 20) -> [Point] {
        let useful = selectedSkill == nil ? closings.map(\.point) : Array(targets)
        let others = Set(useful + [lastMove].compactMap(\.self)).subtracting([cursor])
        return [cursor] + Array(others).nearest(to: cursor).prefix(limit - 1)
    }
}

// MARK: - Words

nonisolated extension BoardSpeech {
    private func name(_ player: Player) -> String {
        player == .black ? names.black : names.red
    }

    /// A lord has a name of his own. The others are a force: "the Brood".
    private func hasArticle(_ player: Player) -> Bool { ["Vigil", "Brood", "Computer"].contains(name(player)) }

    /// "you", "the Brood", "Obrem".
    private func subject(_ player: Player) -> String {
        if player == names.viewer { return "you" }
        guard hasArticle(player) else { return name(player) }
        return "the \(name(player) == "Computer" ? "computer" : name(player))"
    }

    private func object(_ player: Player) -> String { subject(player) }

    /// "your", "the Brood's", "Obrem's".
    private func owner(_ player: Player) -> String {
        player == names.viewer ? "your" : "\(subject(player))'s"
    }

    /// In front of a fighter: "your", "Brood", "Obrem's".
    private func adjective(_ player: Player) -> String {
        if player == names.viewer { return "your" }
        guard hasArticle(player) else { return "\(name(player))'s" }
        return name(player) == "Computer" ? "enemy" : name(player)
    }

    private func verb(_ verb: String, _ player: Player) -> String {
        player == names.viewer ? verb : "\(verb)s"
    }
}

nonisolated extension Skill {
    var spokenName: String { rawValue.capitalizedFirst }
}

nonisolated extension Point {
    func moved(_ direction: BoardSpeech.Direction, by steps: Int = 1) -> Point {
        let step = ring[direction.rawValue]
        return Point(
            column: column + (step.column - column) * steps,
            row: row + (step.row - row) * steps)
    }
}

private nonisolated extension Field {
    var top: Int { ground.map(\.row).min() ?? 0 }
    var left: Int { ground.map(\.column).min() ?? 0 }
    var rowCount: Int { Set(ground.map(\.row)).count }
    var columnCount: Int { Set(ground.map(\.column)).count }
}

private nonisolated extension Field.Sides {
    var isCorner: Bool { Self.corners.contains(self) }

    /// "left edge", "top right corner", or nil away from the edge.
    var spoken: String? {
        let row = contains(.top) ? "top" : contains(.bottom) ? "bottom" : nil
        let column = contains(.left) ? "left" : contains(.right) ? "right" : nil
        guard let row else { return column.map { "\($0) edge" } }
        return column.map { "\(row) \($0) corner" } ?? "\(row) edge"
    }
}

private nonisolated extension Collection<Point> {
    /// Nearest first. Ties go in reading order, so that the result never varies.
    func nearest(to origin: Point) -> [Point] {
        func distance(_ point: Point) -> Int {
            let (x, y) = (point.column - origin.column, point.row - origin.row)
            return x * x + y * y
        }
        return sorted().sorted { distance($0) < distance($1) }
    }
}

private nonisolated extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

private nonisolated extension [String] {
    var spokenList: String {
        guard count > 1, let last else { return first ?? "" }
        return "\(dropLast().joined(separator: ", ")) and \(last)"
    }
}

#if canImport(UIKit)
import UIKit

/// Lets VoiceOver, Switch Control and Voice Control play on the Metal board, which has no
/// views of its own to focus.
///
/// Every place on the field is an element, so VoiceOver can explore by touch and Voice
/// Control can number them. Switch Control steps through elements one by one, so it gets
/// only the cursor and the squares that matter now.
final class BoardAccessibility {
    /// The point in the view where a square is, or nil if it is off screen.
    var locate: (Point) -> CGPoint? = { _ in nil }
    /// The square nearest to a point in the view.
    var pick: (CGPoint) -> Point? = { _ in nil }
    /// Brings a square on screen if it isn't there.
    var reveal: (Point) -> Void = { _ in }
    /// Does what a tap on the square does.
    var tap: (Point) -> Void = { _ in }
    var useSkill: (Skill, Point) -> Void = { _, _ in }
    /// False while the board is only a backdrop behind a menu.
    var isActive = true {
        didSet {
            guard isActive != oldValue else { return }
            refresh()
            // The board changed while nobody could hear of it, as before a match.
            if isActive, speech.board != heard.board {
                heard = speech
                announce(speech.arrival, waits: true)
            }
        }
    }

    private weak var view: UIView?
    private var speech = BoardSpeech(board: Board())
    /// What the listener last heard of.
    private var heard = BoardSpeech(board: Board())
    private var cursor = BoardSpeech.center
    /// Kept by square, so that focus stays put when the list is made again.
    private var cache: [Point: SquareElement] = [:]
    private var listed: [SquareElement]?
    private var closingsOfBoard: [Closing]?

    init(view: UIView) {
        self.view = view
    }

    /// Call on every change of the board, the turn or the selected skill.
    func show(_ new: BoardSpeech) {
        guard new != speech else { return }
        if new.board != speech.board { closingsOfBoard = nil }
        let isNewField = new.board.field != speech.board.field
        speech = new
        cursor = new.onField(cursor)
        guard isActive else { return }
        if isNewField || UIAccessibility.isSwitchControlRunning { refresh() }
        let old = heard
        heard = new
        if let text = new.announcement(from: old) { announce(text, waits: true) }
    }

    /// Call when the camera comes to rest after a drag, a pinch or a glide.
    func cameraDidSettle() {
        if isActive { refresh() }
    }

    var elements: [Any] {
        guard isActive else { return [] }
        if let listed { return listed }
        let new = shownPoints().map(element)
        cache = Dictionary(uniqueKeysWithValues: new.map { ($0.point, $0) })
        listed = new
        return new
    }

    private(set) lazy var rotors: [UIAccessibilityCustomRotor] = BoardSpeech.Landmark.allCases.map { landmark in
        UIAccessibilityCustomRotor(name: landmark.name) { [weak self] predicate in
            guard let self, self.isActive else { return nil }
            let current = (predicate.currentItem.targetElement as? SquareElement)?.point ?? self.cursor
            let points = self.speech.points(of: landmark, closings: self.closings)
            guard let next = BoardSpeech.next(
                in: points, after: current, forward: predicate.searchDirection == .next)
            else { return nil }
            return UIAccessibilityCustomRotorItemResult(targetElement: self.bring(next), targetRange: nil)
        }
    }

    private var closings: [Closing] {
        if let closingsOfBoard { return closingsOfBoard }
        let new = speech.closings()
        closingsOfBoard = new
        return new
    }

    private func shownPoints() -> [Point] {
        guard let view, !view.bounds.isEmpty else { return [cursor] }
        if UIAccessibility.isSwitchControlRunning {
            let points = speech.keyPoints(around: cursor, closings: closings)
            return points.filter { $0 == cursor || locate($0) != nil }
        }
        // Two fingers can bring the camera closer than the whole field.
        return speech.places.filter { $0 == cursor || locate($0) != nil }
    }

    private func element(for point: Point) -> SquareElement {
        if let known = cache[point] { return known }
        let new = SquareElement(point: point, board: self, container: view ?? UIView())
        cache[point] = new
        return new
    }

    private func refresh() {
        listed = nil
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    /// Moves the cursor to a square, on screen or not, and gives its element.
    private func bring(_ point: Point) -> SquareElement {
        cursor = point
        if locate(point) == nil { reveal(point) }
        listed = nil
        _ = elements
        return element(for: point)
    }

    private func move(to point: Point) {
        UIAccessibility.post(notification: .layoutChanged, argument: bring(point))
    }

    /// `waits` lets VoiceOver finish what it is saying first.
    private func announce(_ text: String, waits: Bool = false) {
        let speech = NSAttributedString(
            string: text, attributes: [.accessibilitySpeechQueueAnnouncement: NSNumber(value: waits)])
        UIAccessibility.post(notification: .announcement, argument: speech)
    }

    // MARK: - Called by the elements

    fileprivate func label(for point: Point) -> String { speech.label(for: point) }

    fileprivate func value(for point: Point) -> String? { speech.value(for: point, closings: closings) }

    fileprivate func hint(for point: Point) -> String? { speech.hint(for: point) }

    fileprivate func spokenPlace(of point: Point) -> String { speech.place(of: point) }

    fileprivate func canPlay(at point: Point) -> Bool { speech.refusal(at: point) == nil }

    fileprivate func frame(of point: Point) -> CGRect {
        guard let view, let middle = locate(point) else { return .zero }
        func distance(to neighbor: Point) -> CGFloat? {
            locate(neighbor).map { hypot($0.x - middle.x, $0.y - middle.y) }
        }
        let width = distance(to: point.moved(.right)) ?? distance(to: point.moved(.left)) ?? 44
        let height = distance(to: point.moved(.down)) ?? distance(to: point.moved(.up)) ?? 44
        let frame = CGRect(x: middle.x - width / 2, y: middle.y - height / 2, width: width, height: height)
        return UIAccessibility.convertToScreenCoordinates(frame, in: view)
    }

    fileprivate func didFocus(_ point: Point) {
        cursor = point
    }

    fileprivate func activate(_ point: Point) {
        cursor = point
        if let refusal = speech.refusal(at: point) {
            announce(refusal)
        } else {
            tap(point)
        }
    }

    /// Moves half the field, for a three-finger swipe.
    fileprivate func scroll(_ direction: UIAccessibilityScrollDirection, from point: Point) -> Bool {
        let step: BoardSpeech.Direction
        switch direction {
        case .left: step = .right
        case .right: step = .left
        case .up: step = .down
        case .down: step = .up
        default: return false
        }
        if let end = speech.walk(from: point, step, by: 5) { move(to: end) } else { announce("The edge") }
        return true
    }

    fileprivate func actions(at point: Point) -> [UIAccessibilityCustomAction] {
        func action(_ name: String, _ perform: @escaping (BoardAccessibility) -> Void) -> UIAccessibilityCustomAction {
            UIAccessibilityCustomAction(name: name) { [weak self] _ in
                guard let self else { return false }
                perform(self)
                return true
            }
        }
        var actions = speech.usableSkills(at: point).map { skill in
            action("Use \(skill.spokenName) here") { $0.useSkill(skill, point) }
        }
        actions.append(action("Describe surroundings") { $0.announce($0.speech.surroundings(of: point)) })
        actions.append(action("Describe field") {
            $0.announce($0.speech.boardSummary(closings: $0.closings))
        })
        if let last = speech.lastMove, last != point {
            actions.append(action("Go to last move") { $0.move(to: last) })
        }
        for direction in BoardSpeech.Direction.allCases {
            guard let end = speech.walk(from: point, direction) else { continue }
            actions.append(action("Move \(direction.name)") { $0.move(to: end) })
        }
        return actions
    }
}

/// One square. It works out its words only when they are asked for.
private final class SquareElement: UIAccessibilityElement {
    let point: Point
    private weak var board: BoardAccessibility?

    init(point: Point, board: BoardAccessibility, container: UIView) {
        self.point = point
        self.board = board
        super.init(accessibilityContainer: container)
        isAccessibilityElement = true
    }

    override var accessibilityLabel: String? {
        get { board?.label(for: point) }
        set {}
    }

    override var accessibilityValue: String? {
        get { board?.value(for: point) }
        set {}
    }

    override var accessibilityHint: String? {
        get { board?.hint(for: point) }
        set {}
    }

    /// What to say to Voice Control: "Tap row 3, column 5".
    override var accessibilityUserInputLabels: [String]! {
        get { board.map { [$0.spokenPlace(of: point)] } ?? [] }
        set {}
    }

    /// Instead of the button trait, which VoiceOver would read out at every square.
    override var accessibilityRespondsToUserInteraction: Bool {
        get { board?.canPlay(at: point) ?? false }
        set {}
    }

    override var accessibilityFrame: CGRect {
        get { board?.frame(of: point) ?? .zero }
        set {}
    }

    override var accessibilityCustomActions: [UIAccessibilityCustomAction]? {
        get { board?.actions(at: point) }
        set {}
    }

    override func accessibilityActivate() -> Bool {
        board?.activate(point)
        return board != nil
    }

    override func accessibilityScroll(_ direction: UIAccessibilityScrollDirection) -> Bool {
        board?.scroll(direction, from: point) ?? false
    }

    override func accessibilityElementDidBecomeFocused() {
        super.accessibilityElementDidBecomeFocused()
        board?.didFocus(point)
    }
}
#endif
