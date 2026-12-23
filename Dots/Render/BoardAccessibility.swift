/// How the players are called aloud, and which side the listener is on.
nonisolated struct BoardNames: Equatable, Sendable {
    var black = "Onyx"
    var red = "Ember"
    /// The listener's side against the computer, or nil when two people share the device.
    var viewer: Player?
}

/// Puts the board into words. It knows nothing about the screen.
///
/// Positions are counted from the last move, because the board has no edges to count
/// from. Before the first move they are counted from the center.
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

    /// The last move while its stone still stands.
    var lastMove: Point? {
        guard let last = board.lastMove, board.dot(at: last) != nil else { return nil }
        return last
    }

    var origin: Point { lastMove ?? Self.center }
}

// MARK: - One crossing

nonisolated extension BoardSpeech {
    /// What is on a crossing, then where it is: "Ember stone, 2 right, 1 up".
    func label(for point: Point) -> String {
        "\(thing(at: point).capitalizedFirst), \(place(of: point))"
    }

    /// What could happen at a crossing, or nil if there's nothing to say.
    func value(for point: Point) -> String? {
        var parts: [String] = []
        if let selectedSkill, targets.contains(point) {
            parts.append(selectedSkill.affectsBox
                ? boxSummary(for: selectedSkill, around: point)
                : "\(selectedSkill.spokenName) can be used here")
        } else if selectedSkill == nil, board.isLegal(point) {
            for captor in [listener, listener.opponent] {
                if let closing = closing(at: point, by: captor) {
                    parts.append("\(subject(captor)) can capture \(closing.spokenGain) here")
                }
            }
            if isDoomed(point, for: listener) { parts.append("A stone here would be captured") }
        } else if let warning = danger(at: point) {
            parts.append(warning)
        }
        return parts.isEmpty ? nil : parts.joined(separator: ". ")
    }

    func hint(for point: Point) -> String? {
        guard refusal(at: point) == nil else { return nil }
        if let selectedSkill { return "Uses \(selectedSkill.spokenName) here" }
        return "Places \(owner(board.current)) stone"
    }

    /// Why choosing this crossing would do nothing, or nil if it would do something.
    func refusal(at point: Point) -> String? {
        if board.isFinished { return "The match is over" }
        guard acceptsMoves else { return "\(subject(board.current)) \(names.viewer == nil ? "is" : "is still") playing" }
        if let selectedSkill {
            return targets.contains(point) ? nil : "\(selectedSkill.spokenName) can't be used here"
        }
        if board.isLegal(point) { return nil }
        if board.dot(at: point) != nil { return "There is already a stone here" }
        return board.walls.contains(point) ? "A wall closes this crossing" : "Captured ground is out of play"
    }

    /// The skills the player could use on this crossing right now.
    func usableSkills(at point: Point) -> [Skill] {
        guard acceptsMoves, !board.isFinished else { return [] }
        return board.skills(of: board.current).filter {
            $0.needsTarget && board.status(of: $0) == .ready && board.targets(for: $0).contains(point)
        }
    }

    /// The eight neighbors, then the first thing in each direction where the next crossing is empty.
    func surroundings(of point: Point) -> String {
        var near: [(thing: String, count: Int, directions: [String])] = []
        var far: [String] = []
        for direction in Direction.allCases {
            let neighbor = point.moved(direction)
            if isOccupied(neighbor) {
                let kind = thing(at: neighbor)
                if let index = near.firstIndex(where: { $0.thing == kind }) {
                    near[index].count += 1
                    near[index].directions.append(direction.name)
                } else {
                    near.append((kind, 1, [direction.name]))
                }
            } else if let steps = (2...6).first(where: { isOccupied(point.moved(direction, by: $0)) }) {
                far.append("\(thing(at: point.moved(direction, by: steps))) \(steps) \(direction.name)")
            }
        }
        var sentences = near.map { group in
            let isStone = group.thing.hasSuffix("stone") || group.thing == "wall"
            let plural = group.count > 1 && isStone ? "s" : ""
            return "\((group.thing + plural).capitalizedFirst) \(group.directions.spokenList)"
        }
        if near.isEmpty { sentences.append("Nothing next to it") }
        if !far.isEmpty { sentences.append("Further out, \(far.joined(separator: ", "))") }
        return sentences.joined(separator: ". ") + "."
    }

    /// "your captured stone", "wall", "empty".
    private func thing(at point: Point) -> String {
        if let player = board.dot(at: point) {
            var words = [names.viewer == player ? "your" : name(player)]
            if board.isCaptured(point) { words.append("captured") }
            if board.ghosts.contains(point) { words.append("ghost") }
            if board.bounties.contains(point) { words.append("bounty") }
            return (words + ["stone"]).joined(separator: " ")
        }
        if board.walls.contains(point) { return "wall" }
        if let captor = holder(of: point) { return "ground held by \(object(captor))" }
        return "empty"
    }

    private func isOccupied(_ point: Point) -> Bool {
        board.dot(at: point) != nil || board.walls.contains(point) || holder(of: point) != nil
    }

    private func holder(of point: Point) -> Player? {
        board.captures.first { $0.region.contains(point) }?.player
    }

    private func boxSummary(for skill: Skill, around point: Point) -> String {
        let owners = point.box.compactMap(board.dot)
        let mine = owners.filter { $0 == listener }.count
        let theirs = owners.count - mine
        return "\(skill.spokenName) box holds \(mine) \(owner(listener)), \(theirs) \(name(listener.opponent))"
    }
}

// MARK: - Positions

nonisolated extension BoardSpeech {
    /// Where a crossing is from the last move or the center: "2 right, 1 up".
    func place(of point: Point) -> String {
        if point == lastMove { return "last move" }
        return point == origin ? "center" : Self.steps(from: origin, to: point)
    }

    static func steps(from start: Point, to end: Point) -> String {
        let columns = end.column - start.column
        let rows = end.row - start.row
        var parts: [String] = []
        if columns != 0 { parts.append("\(abs(columns)) \(columns > 0 ? "right" : "left")") }
        if rows != 0 { parts.append("\(abs(rows)) \(rows > 0 ? "down" : "up")") }
        return parts.isEmpty ? "same crossing" : parts.joined(separator: ", ")
    }

    /// A position that makes sense on its own: "2 right, 1 up from the last move".
    private func fullPlace(of point: Point) -> String {
        if point == lastMove { return "the last move" }
        if point == origin { return "the center" }
        return "\(Self.steps(from: origin, to: point)) from \(lastMove == nil ? "the center" : "the last move")"
    }
}

// MARK: - Threats

nonisolated extension BoardSpeech {
    /// A crossing where one more stone would capture something.
    struct Closing: Equatable, Sendable {
        let captor: Player
        let point: Point
        let stones: Int
        let points: Int

        var spokenGain: String {
            let gain = "\(stones) \(stones == 1 ? "stone" : "stones")"
            return points == stones ? gain : "\(gain) for \(points) points"
        }
    }

    /// Every crossing where either player could capture with one stone, in reading order.
    func closings() -> [Closing] {
        [Player.black, .red].flatMap { captor in
            let near = Set(board.dots.filter { $0.value == captor }.keys.flatMap(\.ring))
            return near.compactMap { closing(at: $0, by: captor) }
        }
        .sorted { ($0.point.row, $0.point.column) < ($1.point.row, $1.point.column) }
    }

    func closing(at point: Point, by captor: Player) -> Closing? {
        // A stone can only close a loop by joining two runs.
        guard board.isLegal(point), board.links(at: point, for: captor).count >= 2 else { return nil }
        var after = board
        after.place(at: point, by: captor)
        let stones = capturedCount(of: captor.opponent, on: after) - capturedCount(of: captor.opponent, on: board)
        guard stones > 0 else { return nil }
        return Closing(
            captor: captor, point: point, stones: stones,
            points: after.score(for: captor) - board.score(for: captor))
    }

    /// Whether a stone placed here would be captured at once.
    private func isDoomed(_ point: Point, for player: Player) -> Bool {
        var after = board
        return after.place(at: point, by: player) && after.isCaptured(point)
    }

    /// How close a free stone is to being surrounded.
    private func danger(at point: Point) -> String? {
        guard !board.isFinished, let player = board.dot(at: point), !board.isCaptured(point),
              let missing = LoopFinder.missingPoints(around: point, by: player.opponent, on: board)
        else { return nil }
        let captor = subject(player.opponent)
        let needs = player.opponent == names.viewer ? "need" : "needs"
        if missing.count == 1, closing(at: missing[0], by: player.opponent) != nil {
            return "\(captor) \(needs) 1 more to surround it, \(Self.steps(from: point, to: missing[0])) from it"
        }
        return missing.count == 2 ? "\(captor) \(needs) 2 more to surround it" : nil
    }

    private func capturedCount(of player: Player, on board: Board) -> Int {
        board.dots.count { $0.value == player && board.isCaptured($0.key) }
    }
}

// MARK: - Summaries

nonisolated extension BoardSpeech {
    /// "You 2, Ember 1, first to 5".
    var scoreSummary: String {
        "\(scores), first to \(board.target)"
    }

    func boardSummary(closings: [Closing]) -> String {
        guard let bounds = board.bounds else {
            return "The board is empty. \(scoreSummary). \(turn)."
        }
        var sentences = [scoreSummary]
        let count = board.dots.count
        let (columns, rows) = (bounds.columns.count, bounds.rows.count)
        sentences.append(
            "\(count) \(count == 1 ? "stone" : "stones") across \(columns) \(columns == 1 ? "column" : "columns")"
                + " and \(rows) \(rows == 1 ? "row" : "rows")")
        for captor in [listener, listener.opponent] {
            let places = closings.filter { $0.captor == captor }.map(\.point).nearest(to: origin)
            guard let first = places.first else { continue }
            let more = places.count > 1 ? ", and at \(places.count - 1) more" : ""
            sentences.append("\(subject(captor)) can capture at \(fullPlace(of: first))\(more)")
        }
        sentences.append(turn)
        return sentences.joined(separator: ". ") + "."
    }

    private var scores: String {
        [listener, listener.opponent]
            .map { "\(subject($0)) \(board.score(for: $0))" }
            .joined(separator: ", ")
    }

    private var turn: String {
        if let winner = board.winner {
            let verb = winner == names.viewer ? "win" : "wins"
            return "\(subject(winner)) \(verb), \(board.score(for: winner)) to \(board.score(for: winner.opponent))"
        }
        return "\(owner(board.current).capitalizedFirst) turn"
    }

    /// What to say after a change on the board, or nil if there's nothing to say.
    func announcement(from old: BoardSpeech) -> String? {
        guard board != old.board else {
            guard let selectedSkill, selectedSkill != old.selectedSkill else { return nil }
            let places = "\(targets.count) \(targets.count == 1 ? "place" : "places")"
            return "\(selectedSkill.spokenName), \(places) to use it."
        }
        if board.dots.isEmpty, board.lastMove == nil { return "New match. \(turn)." }
        // A saved match, back on the board all at once.
        if old.board.dots.isEmpty, board.dots.count > 1 { return boardSummary(closings: []) }

        let actor = old.board.current
        let skill = board.skills(of: actor).first {
            board.cooldown(of: $0, for: actor) > old.board.cooldown(of: $0, for: actor)
        }
        var sentences: [String] = []
        var isNewTurn = board.current != actor
        if let skill {
            sentences.append("\(subject(actor)) used \(skill.spokenName)\(effect(of: skill, from: old))")
        } else if let last = board.lastMove, old.board.dot(at: last) == nil, board.dot(at: last) == actor {
            if actor == names.viewer {
                sentences.append("Placed")
            } else {
                sentences.append("\(subject(actor)) placed at \(old.fullPlace(of: last))")
                // Against the computer its move already says whose turn is next.
                if names.viewer != nil { isNewTurn = false }
            }
        } else {
            var passed = old.board
            passed.pass()
            sentences.append(board == passed ? "Time ran out" : "Move taken back")
        }

        for captor in [actor, actor.opponent] {
            let prisoner = captor.opponent
            let taken = board.dots.count {
                $0.value == prisoner && board.isCaptured($0.key) && !old.board.isCaptured($0.key)
            }
            let freed = board.dots.count {
                $0.value == prisoner && !board.isCaptured($0.key)
                    && old.board.dot(at: $0.key) == prisoner && old.board.isCaptured($0.key)
            }
            if taken > 0 {
                sentences.append("\(subject(captor)) captured \(taken) \(taken == 1 ? "stone" : "stones")")
            }
            if freed > 0 {
                sentences.append(
                    "\(freed) \(owner(prisoner)) \(freed == 1 ? "stone is" : "stones are") free again")
            }
        }
        let scoresChanged = [Player.black, .red].contains { board.score(for: $0) != old.board.score(for: $0) }
        if board.isFinished {
            sentences.append(turn)
        } else {
            if scoresChanged { sentences.append(scores) }
            if isNewTurn {
                // The computer answers at once, so its turn needs no announcement.
                if names.viewer == nil || board.current == names.viewer { sentences.append(turn) }
            } else if board.current == actor, acceptsMoves {
                sentences.append(board.placedThisTurn ? "1 more stone to place" : "Now place your stone")
            }
        }
        return sentences.isEmpty ? nil : sentences.joined(separator: ". ") + "."
    }

    /// What a skill did, read from the difference between two boards.
    private func effect(of skill: Skill, from old: BoardSpeech) -> String {
        func at(_ points: Set<Point>) -> String {
            points.first.map { ", at \(old.fullPlace(of: $0))" } ?? ""
        }
        let kept = Set(board.dots.filter { old.board.dots[$0.key] == $0.value }.keys)
        let changed = Set(board.dots.keys).union(old.board.dots.keys).subtracting(kept)
        switch skill {
        case .clone: return ", \(changed.count) new \(changed.count == 1 ? "stone" : "stones")"
        case .double: return ", 2 stones this turn"
        case .bomb: return ", \(changed.count) \(changed.count == 1 ? "stone" : "stones") cleared"
        case .twist: return ", a box of stones turned"
        case .devour, .suicide: return at(changed)
        // Closing a loop with a ghost can turn it back into an ordinary stone.
        case .ghost: return at(board.ghosts.subtracting(old.board.ghosts))
        case .bounty: return at(board.bounties.subtracting(old.board.bounties))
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
        case ownStones, enemyStones, threats, targets

        var name: String {
            switch self {
            case .ownStones: "My stones"
            case .enemyStones: "Enemy stones"
            case .threats: "Threats"
            case .targets: "Skill targets"
            }
        }
    }

    /// The crossings of one kind, in reading order.
    func points(of landmark: Landmark, closings: [Closing]) -> [Point] {
        let points: Set<Point> = switch landmark {
        case .ownStones: Set(board.dots.filter { $0.value == listener }.keys)
        case .enemyStones: Set(board.dots.filter { $0.value != listener }.keys)
        case .threats: Set(closings.map(\.point))
        case .targets: targets
        }
        return points.inReadingOrder
    }

    /// The next point after `current`, or nil at the end.
    static func next(in points: [Point], after current: Point, forward: Bool) -> Point? {
        forward
            ? points.first { Point.reads(current, before: $0) }
            : points.last { Point.reads($0, before: current) }
    }

    /// The few crossings worth stopping at when each stop costs time, nearest first.
    func keyPoints(around cursor: Point, closings: [Closing], limit: Int = 20) -> [Point] {
        let useful = selectedSkill == nil ? closings.map(\.point) : Array(targets)
        let others = Set(useful + [lastMove].compactMap(\.self)).subtracting([cursor])
        return [cursor] + Array(others).nearest(to: cursor).prefix(limit - 1)
    }

    /// At most `limit` crossings of a rectangle, around `middle` if they don't all fit.
    static func window(
        columns: ClosedRange<Int>, rows: ClosedRange<Int>, around middle: Point, limit: Int = 300
    ) -> [Point] {
        func fit(_ range: ClosedRange<Int>, _ count: Int, around value: Int) -> ClosedRange<Int> {
            guard range.count > count else { return range }
            let start = min(max(value - count / 2, range.lowerBound), range.upperBound - count + 1)
            return start...(start + count - 1)
        }
        // Shorten the longer side first, so that the window stays useful in both directions.
        let side = max(1, Int(Double(limit).squareRoot()))
        let columnCount = min(columns.count, max(side, limit / rows.count))
        let rowCount = min(rows.count, limit / columnCount)
        let shownRows = fit(rows, rowCount, around: middle.row)
        let shownColumns = fit(columns, columnCount, around: middle.column)
        return shownRows.flatMap { row in shownColumns.map { Point(column: $0, row: row) } }
    }
}

// MARK: - Words

nonisolated extension BoardSpeech {
    private func name(_ player: Player) -> String {
        player == .black ? names.black : names.red
    }

    private func subject(_ player: Player) -> String {
        player == names.viewer ? "You" : name(player)
    }

    private func object(_ player: Player) -> String {
        player == names.viewer ? "you" : name(player)
    }

    private func owner(_ player: Player) -> String {
        player == names.viewer ? "your" : "\(name(player))'s"
    }
}

nonisolated extension Skill {
    var spokenName: String {
        self == .ghost ? "Ghost Dot" : rawValue.capitalizedFirst
    }
}

nonisolated extension Point {
    func moved(_ direction: BoardSpeech.Direction, by steps: Int = 1) -> Point {
        let step = ring[direction.rawValue]
        return Point(
            column: column + (step.column - column) * steps,
            row: row + (step.row - row) * steps)
    }

    fileprivate static func reads(_ a: Point, before b: Point) -> Bool {
        (a.row, a.column) < (b.row, b.column)
    }
}

private nonisolated extension Collection<Point> {
    var inReadingOrder: [Point] { sorted(by: Point.reads) }

    /// Nearest first. Ties go in reading order, so that the result never varies.
    func nearest(to origin: Point) -> [Point] {
        func distance(_ point: Point) -> Int {
            let (x, y) = (point.column - origin.column, point.row - origin.row)
            return x * x + y * y
        }
        return inReadingOrder.sorted { distance($0) < distance($1) }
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
/// Every crossing on screen is an element, so VoiceOver can explore by touch and Voice
/// Control can number them. Switch Control steps through elements one by one, so it gets
/// only the cursor and the crossings that matter now.
final class BoardAccessibility {
    /// The point in the view where a crossing is, or nil if it is off screen.
    var locate: (Point) -> CGPoint? = { _ in nil }
    /// The crossing nearest to a point in the view.
    var pick: (CGPoint) -> Point? = { _ in nil }
    /// Brings a crossing on screen if it isn't there.
    var reveal: (Point) -> Void = { _ in }
    /// Does what a tap on the crossing does.
    var tap: (Point) -> Void = { _ in }
    var useSkill: (Skill, Point) -> Void = { _, _ in }
    /// False while the board is only a backdrop behind a menu.
    var isActive = true {
        didSet { if isActive != oldValue { refresh() } }
    }

    private weak var view: UIView?
    private var speech = BoardSpeech(board: Board())
    private var cursor = BoardSpeech.center
    /// Kept by crossing, so that focus stays put when the list is made again.
    private var cache: [Point: CrossingElement] = [:]
    private var listed: [CrossingElement]?
    private var closingsOfBoard: [BoardSpeech.Closing]?

    init(view: UIView) {
        self.view = view
    }

    /// Call on every change of the board, the turn or the selected skill.
    func show(_ new: BoardSpeech) {
        let old = speech
        guard new != old else { return }
        speech = new
        if new.board != old.board { closingsOfBoard = nil }
        guard isActive else { return }
        if UIAccessibility.isSwitchControlRunning { refresh() }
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
            let current = (predicate.currentItem.targetElement as? CrossingElement)?.point ?? self.cursor
            let points = self.speech.points(of: landmark, closings: self.closings)
            guard let next = BoardSpeech.next(
                in: points, after: current, forward: predicate.searchDirection == .next)
            else { return nil }
            return UIAccessibilityCustomRotorItemResult(targetElement: self.bring(next), targetRange: nil)
        }
    }

    private var closings: [BoardSpeech.Closing] {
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
        // The camera is tilted, so the four corners don't make a rectangle on the board.
        let bounds = view.bounds.insetBy(dx: 1, dy: 1)
        let corners = [
            CGPoint(x: bounds.minX, y: bounds.minY), CGPoint(x: bounds.maxX, y: bounds.minY),
            CGPoint(x: bounds.minX, y: bounds.maxY), CGPoint(x: bounds.maxX, y: bounds.maxY),
        ].compactMap(pick)
        guard let first = corners.first else { return [cursor] }
        let columns = corners.reduce(first.column...first.column) {
            min($0.lowerBound, $1.column)...max($0.upperBound, $1.column)
        }
        let rows = corners.reduce(first.row...first.row) {
            min($0.lowerBound, $1.row)...max($0.upperBound, $1.row)
        }
        let middle = locate(cursor) != nil
            ? cursor : pick(CGPoint(x: bounds.midX, y: bounds.midY)) ?? cursor
        let points = BoardSpeech.window(columns: columns, rows: rows, around: middle)
            .filter { $0 != cursor && locate($0) != nil }
        let index = points.firstIndex { ($0.row, $0.column) > (cursor.row, cursor.column) } ?? points.endIndex
        return Array(points[..<index]) + [cursor] + Array(points[index...])
    }

    private func element(for point: Point) -> CrossingElement {
        if let known = cache[point] { return known }
        let new = CrossingElement(point: point, board: self, container: view ?? UIView())
        cache[point] = new
        return new
    }

    private func refresh() {
        listed = nil
        UIAccessibility.post(notification: .layoutChanged, argument: nil)
    }

    /// Moves the cursor to a crossing, on screen or not, and gives its element.
    private func bring(_ point: Point) -> CrossingElement {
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

    fileprivate func value(for point: Point) -> String? { speech.value(for: point) }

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

    /// Moves half a screen or so, for a three-finger swipe.
    fileprivate func scroll(_ direction: UIAccessibilityScrollDirection, from point: Point) -> Bool {
        let step: BoardSpeech.Direction
        switch direction {
        case .left: step = .right
        case .right: step = .left
        case .up: step = .down
        case .down: step = .up
        default: return false
        }
        move(to: point.moved(step, by: 5))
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
        actions.append(action("Describe board") {
            $0.announce($0.speech.boardSummary(closings: $0.closings))
        })
        if let last = speech.lastMove, last != point {
            actions.append(action("Go to last move") { $0.move(to: last) })
        }
        for direction in BoardSpeech.Direction.allCases {
            actions.append(action("Move \(direction.name)") { $0.move(to: point.moved(direction)) })
        }
        return actions
    }
}

/// One crossing. It works out its words only when they are asked for.
private final class CrossingElement: UIAccessibilityElement {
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

    /// What to say to Voice Control: "Tap 2 right, 1 up".
    override var accessibilityUserInputLabels: [String]! {
        get { board.map { [$0.spokenPlace(of: point)] } ?? [] }
        set {}
    }

    /// Instead of the button trait, which VoiceOver would read out at every crossing.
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
