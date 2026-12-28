/// What a dot would do if the player to move placed it.
nonisolated struct MovePreview: Equatable, Sendable {
    /// The player's dots it would connect to.
    let links: [Point]
    /// What it would newly take: enemy dots, fallen, and the giant's squares.
    let captured: Set<Point>
    /// Everything inside the loops it would close.
    let ground: Set<Point>
    /// How much the player's score would rise.
    let points: Int
    /// Whether the dot would be captured at once.
    let isDoomed: Bool
}

/// A square where a player could capture something with one more dot.
nonisolated struct Closing: Equatable, Sendable {
    let captor: Player
    let point: Point
    /// What it would newly take: enemy dots, fallen, and the giant's squares.
    let captured: Set<Point>
    let points: Int
}

nonisolated extension Board {
    /// Whether one more point wins the match for the player. Points don't beat the giant.
    func isMatchPoint(for player: Player) -> Bool {
        !isFinished && score(for: player) == target - 1 && (player == .red || colossus.isEmpty)
    }

    /// Returns nil if the move isn't legal.
    func preview(at point: Point) -> MovePreview? {
        var after = self
        guard after.place(at: point) else { return nil }
        let ground = ground(closedAt: point, by: current, in: after)
        return MovePreview(
            links: point.ring.filter { isActive($0, for: current) },
            captured: prey(in: ground, of: current), ground: ground,
            points: after.score(for: current) - score(for: current),
            isDoomed: after.isCaptured(point))
    }

    /// The player's free dots that the enemy could capture with one more dot, without a skill.
    func threatened(for player: Player) -> Set<Point> {
        possibleMoves(by: player.opponent).reduce(into: []) { threatened, point in
            let captured = closing(at: point, by: player.opponent)?.captured ?? []
            threatened.formUnion(captured.filter { dots[$0] == player })
        }
    }

    /// Every square where either player could capture with one dot, in reading order.
    func closings() -> [Closing] {
        [Player.black, .red]
            .flatMap { captor in possibleMoves(by: captor).compactMap { closing(at: $0, by: captor) } }
            .sorted { $0.point < $1.point }
    }

    func closing(at point: Point, by captor: Player) -> Closing? {
        guard !ground(closedAt: point, by: captor).isEmpty else { return nil }
        var after = self
        after.place(at: point, by: captor)
        let captured = prey(in: ground(closedAt: point, by: captor, in: after), of: captor)
        guard !captured.isEmpty else { return nil }
        return Closing(
            captor: captor, point: point, captured: captured,
            points: after.score(for: captor) - score(for: captor))
    }

    /// What the player closes with a dot here and still holds in `after`, the board once it is
    /// placed. A ghost's loop can close again in the same move and undo a capture.
    private func ground(closedAt point: Point, by player: Player, in after: Board) -> Set<Point> {
        ground(closedAt: point, by: player).intersection(after.land(of: player))
    }

    /// Squares where a dot could close one of the player's loops: next to their dots, or
    /// anywhere on a field, where the edge can do the rest.
    private func possibleMoves(by player: Player) -> Set<Point> {
        field?.squares ?? Set(dots.keys.filter { dots[$0] == player }.flatMap(\.ring))
    }

    private func prey(in ground: Set<Point>, of player: Player) -> Set<Point> {
        ground.filter {
            fallen.contains($0) && !heldFallen(by: player).contains($0)
                || dots[$0] == player.opponent && !isCaptured($0)
                || player == .black && colossus.contains($0)
        }
    }
}
