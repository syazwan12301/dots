/// A compact copy of the board for reading ahead, many times faster than `Board`.
///
/// It covers 64 × 64 crossings, one bit each, and follows the same rules for placing
/// dots. Skills are left out: apply those to a `Board` first.
nonisolated struct SearchBoard: Sendable {
    static var size: Int { 64 }
    /// Dots closer to the edge than this could need crossings that aren't there.
    static var margin: Int { Window.reach + 1 }

    typealias Rows = [UInt64]

    /// What is known about one free dot: the loop its opponent could finish soonest.
    struct Prey: Sendable {
        let cell: Int
        let owner: Int
        let worth: Int
        /// Dots still missing from that loop, or `Window.limit + 1` if it takes more.
        var distance: Int
        /// The empty crossings that would finish it, as bits of the window around `cell`.
        var missing: UInt128
        /// Whether a second crossing would finish a loop at once, so that one block won't do.
        var hasSpare = false

        /// Calls `body` with each missing crossing.
        func forEachMissing(_ body: (Int) -> Void) {
            var rest = missing
            while rest != 0 {
                body(Window.cell(rest.trailingZeroBitCount, around: cell))
                rest &= rest - 1
            }
        }
    }

    /// The crossing at the top left.
    let origin: Point
    let target: Int
    /// Players are 0 for black and 1 for red.
    private(set) var current: Int
    private(set) var dotsLeft: Int
    private(set) var scores: [Int]
    /// Points held outside the window, which stay as they are.
    private let outside: [Int]
    private(set) var winner: Int?
    private(set) var prey: [Prey] = []
    private(set) var lastMove: Int?

    /// Rows of dots, land and dots that can form loops, for each player.
    private var dots: [Rows]
    private var land: [Rows]
    private(set) var active: [Rows]
    private var walls: Rows
    /// Empty crossings that are in play.
    private(set) var open: Rows
    private var ghosts: Rows
    private var bounties: Rows
    private var areas: [Area] = []
    /// The rows and columns that hold dots. A region that leaves them isn't closed.
    private var rows: ClosedRange<Int>
    private var columns: UInt64

    private struct Area: Sendable {
        let player: Int
        let region: Rows
    }

    /// Returns nil if the dots don't fit. Then `focus` says what to keep in the middle.
    init?(_ board: Board, focus: Point? = nil) {
        guard let bounds = board.bounds else { return nil }
        let room = Self.size - 2 * Self.margin
        let middle: Point
        if let focus {
            middle = focus
        } else {
            guard bounds.columns.count <= room, bounds.rows.count <= room else { return nil }
            middle = Point(
                column: bounds.columns.lowerBound + bounds.columns.count / 2,
                row: bounds.rows.lowerBound + bounds.rows.count / 2)
        }
        let origin = Point(column: middle.column - Self.size / 2, row: middle.row - Self.size / 2)
        self.origin = origin
        target = board.target
        current = board.current == .black ? 0 : 1
        dotsLeft = board.dotsLeft

        /// The place of a point here, unless it is too close to the edge.
        func cell(_ point: Point, margin: Int = Self.margin) -> Int? {
            let (column, row) = (point.column - origin.column, point.row - origin.row)
            let inside = margin..<(Self.size - margin)
            return inside.contains(column) && inside.contains(row) ? row * Self.size + column : nil
        }
        let empty = Rows(repeating: 0, count: Self.size)
        var (dots, land, active) = ([empty, empty], [empty, empty], [empty, empty])
        var (open, ghosts, bounties) = (Rows(repeating: .max, count: Self.size), empty, empty)
        var columns: UInt64 = 0
        var (top, bottom) = (Self.size, -1)
        for (point, owner) in board.dots {
            guard let cell = cell(point) else { continue }
            let player = owner == .black ? 0 : 1
            dots[player].insert(cell)
            open.remove(cell)
            if board.isActive(point, for: owner) { active[player].insert(cell) }
            if board.ghosts.contains(point) { ghosts.insert(cell) }
            if board.bounties.contains(point) { bounties.insert(cell) }
            columns |= 1 << UInt64(cell % Self.size)
            (top, bottom) = (min(top, cell / Self.size), max(bottom, cell / Self.size))
        }
        guard top <= bottom else { return nil }
        var walls = empty
        for wall in board.walls {
            guard let cell = cell(wall, margin: 0) else { continue }
            walls.insert(cell)
            open.remove(cell)
        }
        for capture in board.captures {
            var region = empty
            for point in capture.region {
                guard let cell = cell(point, margin: 0) else { continue }
                region.insert(cell)
                open.remove(cell)
            }
            let player = capture.player == .black ? 0 : 1
            land[player].formUnion(region)
            areas.append(Area(player: player, region: region))
        }
        (self.dots, self.land, self.active) = (dots, land, active)
        (self.open, self.ghosts, self.bounties, self.walls) = (open, ghosts, bounties, walls)
        (rows, self.columns) = (top...bottom, columns.filled)
        let scores = [board.score(for: .black), board.score(for: .red)]
        self.scores = scores
        outside = (0..<2).map { scores[$0] - Self.points(of: $0, dots: dots, land: land, bounties: bounties) }
        winner = board.winner.map { $0 == .black ? 0 : 1 }
        findPrey()
    }

    func point(_ cell: Int) -> Point {
        Point(column: origin.column + cell % Self.size, row: origin.row + cell / Self.size)
    }

    func cell(_ point: Point) -> Int? {
        let (column, row) = (point.column - origin.column, point.row - origin.row)
        let inside = Self.margin..<(Self.size - Self.margin)
        return inside.contains(column) && inside.contains(row) ? row * Self.size + column : nil
    }

    func isOpen(_ cell: Int) -> Bool {
        let inside = Self.margin..<(Self.size - Self.margin)
        return inside.contains(cell / Self.size) && inside.contains(cell % Self.size) && open.contains(cell)
    }

    // MARK: - Placing

    /// The same steps as `Board.place(at:)`. The crossing must be open.
    mutating func place(at cell: Int) {
        let (player, rival) = (current, 1 - current)
        dots[player].insert(cell)
        active[player].insert(cell)
        open.remove(cell)
        lastMove = cell
        rows = min(rows.lowerBound, cell / Self.size)...max(rows.upperBound, cell / Self.size)
        columns = (columns | 1 << UInt64(cell % Self.size)).filled

        var captured = false
        if Self.runs[active[player].ring(around: cell)] >= 2 {
            for step in [-Self.size, Self.size, -1, 1] where capture(from: cell + step, by: player) {
                captured = true
            }
        }
        if capture(from: cell, by: rival) { captured = true }

        if captured {
            if releaseBrokenAreas() { settle(favoring: player) }
            countScores()
            findPrey()
        } else {
            update(after: cell, by: player)
        }
        winner = scores[player] >= target ? player : scores[rival] >= target ? rival : nil
        if dotsLeft > 1 { dotsLeft -= 1 } else { current = rival }
    }

    /// Whether a dot here would capture something for the player.
    func closesLoop(at cell: Int, for player: Int) -> Bool {
        guard Self.runs[active[player].ring(around: cell)] >= 2 else { return false }
        var after = self
        after.current = player
        after.dots[player].insert(cell)
        after.active[player].insert(cell)
        return [-Self.size, Self.size, -1, 1].contains { after.capture(from: cell + $0, by: player) }
    }

    /// How many separate runs a ring of neighbors holds, for each of its 256 patterns.
    /// See `Board.links(at:for:)`.
    private static let runs: [Int] = (0..<256).map { pattern in
        (0..<8).count { i in
            func has(_ index: Int) -> Bool { pattern & 1 << (index % 8) != 0 }
            return has(i) && !has(i + 7) && !(i % 2 == 0 && has(i + 6))
        }
    }

    private mutating func capture(from start: Int, by player: Int) -> Bool {
        guard let enclosed = enclosedRegion(from: start, by: player) else { return false }
        let rival = 1 - player
        var region = enclosed
        guard Self.rowRange.contains(where: { region[$0] & dots[rival][$0] & ~land[player][$0] != 0 })
        else { return false }

        var kept: [Area] = []
        for area in areas {
            if !area.region.intersects(enclosed) {
                kept.append(area)
            } else if area.player == player {
                region.formUnion(area.region)
            } else {
                release(area, except: enclosed)
            }
        }
        for row in Self.rowRange where region[row] != 0 {
            land[player][row] |= region[row]
            land[rival][row] &= ~region[row]
            ghosts[row] &= ~(region[row] & dots[player][row])
            refresh(row)
        }
        areas = kept + [Area(player: player, region: region)]
        return true
    }

    private mutating func release(_ area: Area, except kept: Rows? = nil) {
        for row in Self.rowRange {
            let freed = area.region[row] & ~(kept?[row] ?? 0) & land[area.player][row]
            guard freed != 0 else { continue }
            land[area.player][row] &= ~freed
            ghosts[row] &= ~freed
            refresh(row)
        }
    }

    private static var rowRange: Range<Int> { 0..<size }

    /// Works out a row's active dots and open crossings again after its land has changed.
    private mutating func refresh(_ row: Int) {
        for player in 0..<2 {
            active[player][row] = dots[player][row] & (~land[1 - player][row] | ghosts[row])
        }
        // Walls never sit in `land` alone, so what was closed by land may open again.
        let taken = dots[0][row] | dots[1][row] | land[0][row] | land[1][row] | walls[row]
        open[row] = ~taken
    }

    private mutating func releaseBrokenAreas() -> Bool {
        let broken = areas.indices.filter { index in
            let (player, region) = (areas[index].player, areas[index].region)
            var hasPrisoner = false
            for row in 1..<(Self.size - 1) {
                let edge = (region[row - 1] | region[row + 1] | region[row] << 1 | region[row] >> 1) & ~region[row]
                if edge & ~active[player][row] != 0 { return true }
                if region[row] & dots[1 - player][row] != 0 { hasPrisoner = true }
            }
            return !hasPrisoner
        }
        for index in broken.reversed() { release(areas.remove(at: index)) }
        return !broken.isEmpty
    }

    private mutating func settle(favoring player: Int) {
        for _ in 0..<8 {
            _ = releaseBrokenAreas()
            var changed = false
            for captor in [player, 1 - player] {
                for row in rows {
                    var rest = dots[1 - captor][row] & ~land[captor][row]
                    while rest != 0 {
                        let cell = row * Self.size + rest.trailingZeroBitCount
                        if capture(from: cell, by: captor) { changed = true }
                        rest &= rest - 1
                        rest &= ~land[captor][row]
                    }
                }
            }
            if !changed { return }
        }
    }

    private mutating func countScores() {
        for player in 0..<2 {
            scores[player] = outside[player]
                + Self.points(of: player, dots: dots, land: land, bounties: bounties)
        }
    }

    private static func points(of player: Int, dots: [Rows], land: [Rows], bounties: Rows) -> Int {
        rowRange.reduce(0) { score, row in
            let held = dots[1 - player][row] & land[player][row]
            return score + held.nonzeroBitCount
                + (held & bounties[row]).nonzeroBitCount * (Board.bountyValue - 1)
        }
    }

    /// Spreads out sideways from `start` until the player's dots stop it, or returns nil
    /// if it gets past every dot.
    private func enclosedRegion(from start: Int, by player: Int) -> Rows? {
        let (startRow, startBit) = (start / Self.size, UInt64(1) << UInt64(start % Self.size))
        guard rows.contains(startRow), columns & startBit != 0, active[player][startRow] & startBit == 0
        else { return nil }
        return active[player].withUnsafeBufferPointer { blocked in
            var region = Rows(repeating: 0, count: Self.size)
            region[startRow] = startBit
            var span = startRow...startRow
            var isDone = false
            while !isDone {
                isDone = true
                for goesDown in [true, false] {
                    var row = goesDown ? span.lowerBound : span.upperBound
                    while true {
                        let before = region[row]
                        var filled = before | (region[row - 1] | region[row + 1]) & ~blocked[row]
                        if filled != 0 {
                            while true {
                                let wider = filled | (filled << 1 | filled >> 1) & ~blocked[row]
                                if wider == filled { break }
                                filled = wider
                            }
                            // Out past the last dot on any side.
                            if filled & ~columns != 0 || !rows.contains(row) { return nil }
                            if filled != before {
                                region[row] = filled
                                isDone = false
                                span = min(span.lowerBound, row)...max(span.upperBound, row)
                            }
                        }
                        row += goesDown ? 1 : -1
                        // One row beyond the region, so that it can grow into it.
                        if row > span.upperBound + 1 || row < span.lowerBound - 1 { break }
                    }
                }
            }
            return region
        }
    }

    // MARK: - Prey

    private mutating func findPrey() {
        prey.removeAll(keepingCapacity: true)
        for row in rows {
            for player in 0..<2 {
                var rest = dots[player][row] & ~land[1 - player][row]
                while rest != 0 {
                    prey.append(study(row * Self.size + rest.trailingZeroBitCount, owner: player))
                    rest &= rest - 1
                }
            }
        }
    }

    private func study(_ cell: Int, owner: Int) -> Prey {
        var window = Window(around: cell, own: active[1 - owner], open: open)
        let loop = window.shortestLoop()
        var prey = Prey(
            cell: cell, owner: owner, worth: bounties.contains(cell) ? Board.bountyValue : 1,
            distance: loop?.nonzeroBitCount ?? Window.limit + 1, missing: loop ?? 0)
        if prey.distance == 1 {
            window.close(prey.missing)
            prey.hasSpare = window.shortestLoop(limit: 1) != nil
        }
        return prey
    }

    /// Brings the loops around nearby dots up to date after a dot that captured nothing.
    private mutating func update(after cell: Int, by player: Int) {
        for index in prey.indices {
            let old = prey[index]
            guard let bit = Window.bit(of: cell, around: old.cell) else { continue }
            if old.owner == player {
                // The dot can only be in the way of the loop around this one.
                if old.hasSpare || old.missing & bit != 0 {
                    prey[index] = study(old.cell, owner: old.owner)
                }
            } else if old.missing & bit != 0 {
                if old.distance <= 2 {
                    prey[index] = study(old.cell, owner: old.owner)
                } else {
                    prey[index].missing ^= bit
                    prey[index].distance -= 1
                }
            } else if !old.hasSpare {
                // Only a loop through the new dot can be shorter than before.
                let window = Window(around: old.cell, own: active[player], open: open)
                guard let loop = window.loop(through: bit, limit: max(1, old.distance - 1)) else { continue }
                let distance = loop.nonzeroBitCount
                if distance == 1, old.distance > 1 {
                    prey[index] = study(old.cell, owner: old.owner)
                } else if distance < old.distance {
                    prey[index].distance = distance
                    prey[index].missing = loop
                } else if loop != old.missing {
                    prey[index].hasSpare = true
                }
            }
        }
        prey.append(study(cell, owner: player))
    }
}

// MARK: - Bits

nonisolated extension SearchBoard.Rows {
    func contains(_ cell: Int) -> Bool {
        self[cell / SearchBoard.size] & 1 << UInt64(cell % SearchBoard.size) != 0
    }

    mutating func insert(_ cell: Int) {
        self[cell / SearchBoard.size] |= 1 << UInt64(cell % SearchBoard.size)
    }

    mutating func remove(_ cell: Int) {
        self[cell / SearchBoard.size] &= ~(1 << UInt64(cell % SearchBoard.size))
    }

    mutating func formUnion(_ other: Self) {
        for row in indices { self[row] |= other[row] }
    }

    func intersects(_ other: Self) -> Bool {
        indices.contains { self[$0] & other[$0] != 0 }
    }

    /// The eight neighbors as bits, in the order of `Point.ring`.
    func ring(around cell: Int) -> Int {
        let (row, column) = (cell / SearchBoard.size, UInt64(cell % SearchBoard.size))
        let above = Int(truncatingIfNeeded: self[row - 1] >> (column - 1) & 7)
        let beside = Int(truncatingIfNeeded: self[row] >> (column - 1) & 7)
        let below = Int(truncatingIfNeeded: self[row + 1] >> (column - 1) & 7)
        return above >> 1 & 1 | (above >> 2 & 1) << 1 | (beside >> 2 & 1) << 2 | (below >> 2 & 1) << 3
            | (below >> 1 & 1) << 4 | (below & 1) << 5 | (beside & 1) << 6 | (above & 1) << 7
    }
}

nonisolated extension UInt64 {
    /// Every bit from the lowest one set to the highest.
    fileprivate var filled: UInt64 {
        self == 0 ? 0 : (.max << UInt64(trailingZeroBitCount)) & (.max >> UInt64(leadingZeroBitCount))
    }
}

/// The crossings around one dot, for finding the loop its opponent could finish soonest.
///
/// The idea is the same as in `LoopFinder`: a path goes around the dot exactly when it
/// crosses a line drawn from it an odd number of times. Here a whole set of crossings
/// moves one step at a time, as the bits of one number.
nonisolated struct Window: Sendable {
    /// How far from the dot a loop may reach.
    static var reach: Int { 5 }
    static var width: Int { 11 }
    /// Loops missing more dots than this aren't worth knowing about yet.
    static var limit: Int { 4 }

    /// Crossings the player holds, and ones they could still take.
    private let own: UInt128
    private var open: UInt128

    init(around cell: Int, own: SearchBoard.Rows, open: SearchBoard.Rows) {
        let first = (cell / SearchBoard.size) - Self.reach
        let shift = UInt64(cell % SearchBoard.size - Self.reach)
        var (mine, free): (UInt128, UInt128) = (0, 0)
        for row in 0..<Self.width {
            let place = UInt128(row * Self.width)
            mine |= UInt128(own[first + row] >> shift & 0x7FF) << place
            free |= UInt128(open[first + row] >> shift & 0x7FF) << place
        }
        self.own = mine
        self.open = free
    }

    mutating func close(_ bits: UInt128) { open &= ~bits }

    static func cell(_ bit: Int, around cell: Int) -> Int {
        cell + (bit / width - reach) * SearchBoard.size + bit % width - reach
    }

    /// The bit for `other` in the window around `cell`, or nil if it is outside.
    static func bit(of other: Int, around cell: Int) -> UInt128? {
        let row = other / SearchBoard.size - cell / SearchBoard.size + reach
        let column = other % SearchBoard.size - cell % SearchBoard.size + reach
        guard row >= 0, row < width, column >= 0, column < width else { return nil }
        return 1 << UInt128(row * width + column)
    }

    /// The crossings missing from the shortest loop, or nil if it takes more than `limit`.
    func shortestLoop(limit: Int = Self.limit) -> UInt128? {
        var best: UInt128?
        var limit = limit
        // Every loop crosses the line, which runs right from the dot just below its row.
        for column in (Self.reach + 1)..<Self.width {
            let start: UInt128 = 1 << UInt128(Self.reach * Self.width + column)
            guard limit >= 0, let loop = loop(through: start, limit: limit) else { continue }
            best = loop
            limit = loop.nonzeroBitCount - 1
        }
        return best
    }

    /// The crossings missing from the shortest loop through one crossing.
    func loop(through start: UInt128, limit: Int) -> UInt128? {
        guard (own | open) & start != 0 else { return nil }
        let toll = open & start != 0 ? 1 : 0
        guard toll <= limit else { return nil }
        // Crossings reached after crossing the line an even and an odd number of times.
        var reached = Sides(even: start, odd: 0)
        var entries = Entries()
        while true {
            // The player's own dots are free to walk along.
            while true {
                let next = reached.stepped
                if next.odd & start != 0 { return missing(from: start, entries: entries) }
                let wider = Sides(even: reached.even | next.even & own, odd: reached.odd | next.odd & own)
                if wider == reached { break }
                reached = wider
            }
            guard entries.count + toll < limit else { return nil }
            let next = reached.stepped
            let entry = Sides(even: next.even & open & ~reached.even, odd: next.odd & open & ~reached.odd)
            guard entry.even | entry.odd != 0 else { return nil }
            entries.append(entry)
            reached = Sides(even: reached.even | entry.even, odd: reached.odd | entry.odd)
        }
    }

    /// Walks back from the end of a loop, noting the empty crossing taken at each step.
    private func missing(from start: UInt128, entries: Entries) -> UInt128 {
        var missing = open & start
        var here = Sides(even: 0, odd: start)
        for index in (0..<entries.count).reversed() {
            let entry = entries[index]
            while true {
                let next = here.stepped
                let (even, odd) = (next.even & entry.even, next.odd & entry.odd)
                if even != 0 {
                    here = Sides(even: even & (~even + 1), odd: 0)
                    break
                }
                if odd != 0 {
                    here = Sides(even: 0, odd: odd & (~odd + 1))
                    break
                }
                let wider = Sides(even: here.even | next.even & own, odd: here.odd | next.odd & own)
                if wider == here { return missing }
                here = wider
            }
            missing |= here.even | here.odd
        }
        return missing
    }

    /// The crossings first reached at each cost. A plain array would need memory of its
    /// own thousands of times a move.
    private struct Entries {
        private var storage = (Sides.none, Sides.none, Sides.none, Sides.none)
        private(set) var count = 0

        mutating func append(_ entry: Sides) {
            switch count {
            case 0: storage.0 = entry
            case 1: storage.1 = entry
            case 2: storage.2 = entry
            default: storage.3 = entry
            }
            count += 1
        }

        subscript(index: Int) -> Sides {
            switch index {
            case 0: storage.0
            case 1: storage.1
            case 2: storage.2
            default: storage.3
            }
        }
    }

    private struct Sides: Equatable {
        static var none: Sides { Sides(even: 0, odd: 0) }

        var even: UInt128
        var odd: UInt128

        /// Everything one step away in any of the eight directions.
        var stepped: Sides {
            Sides(even: Self.along(even) | Self.across(odd), odd: Self.along(odd) | Self.across(even))
        }

        /// Steps that don't cross the line.
        private static func along(_ bits: UInt128) -> UInt128 {
            spread(bits & ~(upper | lower)) | spread(bits & upper) & ~lower | spread(bits & lower) & ~upper
        }

        /// Steps that cross it.
        private static func across(_ bits: UInt128) -> UInt128 {
            if bits & (upper | lower) == 0 { return 0 }
            return spread(bits & upper) & lower | spread(bits & lower) & upper
        }

        private static func spread(_ bits: UInt128) -> UInt128 {
            if bits == 0 { return 0 }
            let row = bits | (bits & ~lastColumn) << 1 | (bits & ~firstColumn) >> 1
            return (row | row << UInt128(width) | row >> UInt128(width)) & all
        }

        // Written out, because working them out on first use costs a check at every step.
        private static var all: UInt128 { 0x1ffffffffffffffffffffffffffffff }
        private static var firstColumn: UInt128 { 0x4008010020040080100200400801 }
        private static var lastColumn: UInt128 { 0x1002004008010020040080100200400 }
        /// The crossings just above and just below the line.
        private static var upper: UInt128 { 0x3e000000000000000 }
        private static var lower: UInt128 { 0x1f800000000000000000 }
    }
}
