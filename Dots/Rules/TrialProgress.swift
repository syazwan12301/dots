/// The Trials won so far. Saved as text.
nonisolated struct TrialProgress: RawRepresentable, Equatable, Sendable {
    private(set) var beaten: Set<Int> = []

    init() {}

    /// Ignores anything that isn't a Trial, so damaged text loses as little as possible.
    init(rawValue: String) {
        let ids = rawValue.split(separator: ",").compactMap { Int($0) }
        beaten = Set(ids).intersection(Trial.all.map(\.id))
    }

    var rawValue: String { beaten.sorted().map(String.init).joined(separator: ",") }

    /// The first Trial still to win, or nil once all are won.
    var next: Trial? { Trial.all.first { !beaten.contains($0.id) } }

    /// Each Trial opens when the one before it is won. Won Trials stay open.
    func isOpen(_ id: Int) -> Bool {
        beaten.contains(id) || id == Trial.all.first?.id
            || beaten.contains(id - 1) && Trial.all.contains { $0.id == id }
    }

    mutating func beat(_ id: Int) {
        if isOpen(id) { beaten.insert(id) }
    }
}
