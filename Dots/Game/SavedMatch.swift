import Foundation
import Observation

/// A match that was played to the end.
nonisolated struct FinishedMatch: Codable, Equatable, Sendable {
    let date: Date
    let opponent: MatchOptions.Opponent
    let level: ComputerPlayer.Level
    /// The number of the Trial, if it was one.
    let trial: Int?
    let isFrenzy: Bool
    let winner: Player
    let blackScore: Int
    let redScore: Int
    /// Fighters placed by hand, not counting those a skill added.
    let length: Int
    /// For playing it again, or nil if it comes from a version with other rules.
    let record: MatchRecord?

    /// Nil if nobody has won yet.
    init?(_ record: MatchRecord, board: Board, date: Date = .now) {
        guard let winner = board.winner else { return nil }
        self.date = date
        self.winner = winner
        self.record = record
        opponent = record.options.opponent
        level = record.options.level
        trial = record.options.trial?.id
        isFrenzy = record.options.turnLimit != nil
        blackScore = board.score(for: .black)
        redScore = board.score(for: .red)
        length = record.actions.count { if case .place = $0 { true } else { false } }
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        date = try values.decode(Date.self, forKey: .date)
        opponent = try values.decode(MatchOptions.Opponent.self, forKey: .opponent)
        level = try values.decode(ComputerPlayer.Level.self, forKey: .level)
        trial = try values.decodeIfPresent(Int.self, forKey: .trial)
        isFrenzy = try values.decode(Bool.self, forKey: .isFrenzy)
        winner = try values.decode(Player.self, forKey: .winner)
        blackScore = try values.decode(Int.self, forKey: .blackScore)
        redScore = try values.decode(Int.self, forKey: .redScore)
        length = try values.decode(Int.self, forKey: .length)
        record = try? values.decode(MatchRecord.self, forKey: .record)
    }
}

nonisolated extension MatchOptions.Opponent: Codable {}
nonisolated extension ComputerPlayer.Level: Codable {}

/// Totals and bests over every finished match, including those no longer in the history.
/// `StorageKey.matches` and `wins` go on counting matches against the computer.
nonisolated struct MatchSummary: Codable, Equatable, Sendable {
    /// Matches finished, against anyone.
    private(set) var played = 0
    /// Wins against the computer or a Keeper since the last loss to one.
    private(set) var streak = 0
    private(set) var bestStreak = 0
    /// The fewest fighters, from both sides, in such a win.
    private(set) var shortestWin: Int?

    fileprivate mutating func add(_ match: FinishedMatch) {
        played += 1
        guard match.opponent == .computer else { return }
        guard match.winner == .black else {
            streak = 0
            return
        }
        streak += 1
        bestStreak = max(bestStreak, streak)
        shortestWin = min(shortestWin ?? match.length, match.length)
    }
}

/// The last matches played, newest first, and the totals over all of them.
nonisolated struct MatchHistory: Codable, Equatable, Sendable {
    static let limit = 50

    private(set) var recent: [FinishedMatch] = []
    private(set) var summary = MatchSummary()

    init() {}

    mutating func add(_ match: FinishedMatch) {
        summary.add(match)
        recent.insert(match, at: 0)
        recent = Array(recent.prefix(Self.limit))
    }

    /// A match that can't be read is left out, and the others stay.
    private struct Entry: Decodable {
        let match: FinishedMatch?

        init(from decoder: any Decoder) throws {
            match = try? FinishedMatch(from: decoder)
        }
    }

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        summary = try values.decode(MatchSummary.self, forKey: .summary)
        recent = try values.decode([Entry].self, forKey: .recent).compactMap(\.match)
    }
}

/// Keeps the match under way and the history, on this device only.
///
/// The screen reads and changes the values here at once. Files are read and written in
/// the background, one after the other, and a slow write skips straight to the newest
/// state.
@Observable
final class MatchStore {
    /// The match under way, or nil if there is none that can be continued.
    private(set) var saved: MatchRecord?
    private(set) var history = MatchHistory()
    @ObservationIgnored private let files: MatchFiles
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var writing: Task<Void, Never>?
    /// Whether `saved` has changed since launch, so loading must leave it alone.
    @ObservationIgnored private var hasNewMatch = false
    @ObservationIgnored private var matchNeedsSaving = false
    @ObservationIgnored private var historyNeedsSaving = false

    init(folder: URL = MatchFiles.standardFolder) {
        files = MatchFiles(folder: folder)
    }

    /// Reads the files. Only the first call does anything.
    func load() async {
        if loading == nil {
            loading = Task {
                let (match, history) = await files.read()
                if !hasNewMatch { saved = match }
                // A match may have ended before the older ones were read.
                self.history = self.history.recent.reversed().reduce(into: history) { $0.add($1) }
            }
        }
        await loading?.value
    }

    /// Call after every change to a match. Keeps it until it ends, then adds it to the
    /// history. A match nobody has played in yet doesn't replace the saved one.
    func update(_ record: MatchRecord, board: Board) {
        if let match = FinishedMatch(record, board: board) {
            guard history.recent.first?.record != record else { return }
            history.add(match)
            historyNeedsSaving = true
            saved = nil
        } else {
            guard !record.actions.isEmpty, record != saved else { return }
            saved = record
        }
        hasNewMatch = true
        matchNeedsSaving = true
        write()
    }

    /// Forgets the match under way.
    func discard() {
        saved = nil
        hasNewMatch = true
        matchNeedsSaving = true
        write()
    }

    /// Waits until everything is on disk.
    func finishWriting() async {
        await writing?.value
    }

    private func write() {
        guard writing == nil else { return }
        writing = Task {
            await load()
            while matchNeedsSaving || historyNeedsSaving {
                // The history goes first, so that a finished match is never in neither file.
                if historyNeedsSaving {
                    historyNeedsSaving = false
                    await files.write(history)
                }
                if matchNeedsSaving {
                    matchNeedsSaving = false
                    await files.write(saved)
                }
            }
            writing = nil
        }
    }
}

/// The two files behind `MatchStore`. A file that is missing or damaged reads as empty.
nonisolated struct MatchFiles: Sendable {
    let folder: URL

    static var standardFolder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        return (support ?? FileManager.default.temporaryDirectory).appending(path: "Matches")
    }

    var match: URL { folder.appending(path: "match.json") }
    var history: URL { folder.appending(path: "history.json") }

    @concurrent func read() async -> (match: MatchRecord?, history: MatchHistory) {
        var saved = decode(MatchRecord.self, from: match)
        // It must still play through, and have something left to play.
        if saved?.board()?.isFinished != false { saved = nil }
        return (saved, decode(MatchHistory.self, from: history) ?? MatchHistory())
    }

    @concurrent func write(_ record: MatchRecord?) async {
        if let record {
            save(record, to: match)
        } else {
            try? FileManager.default.removeItem(at: match)
        }
    }

    @concurrent func write(_ history: MatchHistory) async {
        save(history, to: self.history)
    }

    private func decode<Value: Decodable>(_ type: Value.Type, from file: URL) -> Value? {
        guard let data = try? Data(contentsOf: file) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    /// If this fails, for example on a full disk, the older file stays whole and the
    /// next change tries again.
    private func save(_ value: some Encodable, to file: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(value).write(to: file, options: .atomic)
    }
}
