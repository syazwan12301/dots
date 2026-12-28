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
    let field: Field.Place
    /// Whether it was a battle of the Night.
    let isNight: Bool
    /// Whether the score decided it because no square was left.
    let endedOnFullField: Bool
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
        field = record.options.field
        isNight = record.options.night
        endedOnFullField = board.ending == .fullField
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
        // Missing from matches of the first version.
        field = try values.decodeIfPresent(Field.Place.self, forKey: .field) ?? .span
        isNight = try values.decodeIfPresent(Bool.self, forKey: .isNight) ?? false
        endedOnFullField = try values.decodeIfPresent(Bool.self, forKey: .endedOnFullField) ?? false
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
    /// history. A match nobody has touched yet doesn't replace the saved one, and a battle
    /// of the Night never does: `NightStore` keeps it.
    func update(_ record: MatchRecord, board: Board) {
        if let match = FinishedMatch(record, board: board) {
            guard history.recent.first?.record != record else { return }
            history.add(match)
            historyNeedsSaving = true
            if record.options.night {
                write()
                return
            }
            saved = nil
        } else {
            guard !record.options.night, record != saved else { return }
            // What was taken back must not return, even if nothing is left to see.
            guard !record.actions.isEmpty || record.undos > 0 || takesBackSkill(record) else { return }
            saved = record
        }
        hasNewMatch = true
        matchNeedsSaving = true
        write()
    }

    /// Whether this is the saved match without the skill it was opened with. A new match has no
    /// moves either, but it must not replace one that is waiting.
    private func takesBackSkill(_ record: MatchRecord) -> Bool {
        guard let saved, saved.options == record.options, saved.actions.count == 1 else { return false }
        return if case .use = saved.actions[0] { true } else { false }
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

// MARK: - The Night

/// What the player has done in every night so far.
nonisolated struct NightRecord: Codable, Equatable, Sendable {
    private(set) var nightsWon = 0
    /// The hardest night that can be begun. Each night won opens the next.
    private(set) var openLevel = 1
    /// The lords beaten in the Night, by the numbers of their Trials.
    private(set) var lordsBeaten: Set<Int> = []
    /// The fallen brought home over all nights, also those that were lost.
    private(set) var souls = 0
    private(set) var hasFelledGiant = false

    /// Counts the battle that `run` has just finished.
    fileprivate mutating func add(lastBattleOf run: NightRun) {
        guard let battle = run.history.last, battle.isWon else { return }
        souls += battle.broughtHome
        if let trial = battle.trial { lordsBeaten.insert(trial) }
        if battle.encounter == .giant { hasFelledGiant = true }
        if run.phase == .won {
            nightsWon += 1
            openLevel = max(openLevel, min(run.level + 1, NightRun.levels.upperBound))
        }
    }

    init() {}

    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        nightsWon = max(0, try values.decode(Int.self, forKey: .nightsWon))
        openLevel = min(max(1, try values.decode(Int.self, forKey: .openLevel)), NightRun.levels.upperBound)
        lordsBeaten = try values.decode(Set<Int>.self, forKey: .lordsBeaten).intersection(Trial.all.map(\.id))
        souls = max(0, try values.decode(Int.self, forKey: .souls))
        hasFelledGiant = try values.decode(Bool.self, forKey: .hasFelledGiant)
    }
}

/// Everything about the Night, in one file, so that its parts always fit together.
nonisolated struct SavedNight: Codable, Equatable, Sendable {
    var record = NightRecord()
    /// The night under way, or one whose end the player hasn't left yet.
    var run: NightRun?
    /// Its battle under way, once someone has moved.
    var battle: MatchRecord?

    init() {}

    /// A part that can't be read is left out, and the others stay.
    init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        record = (try? values.decode(NightRecord.self, forKey: .record)) ?? NightRecord()
        run = try? values.decode(NightRun.self, forKey: .run)
        // It must be this run's battle, and still play through.
        guard let run, case .battle(let options) = run.phase,
              let battle = try? values.decode(MatchRecord.self, forKey: .battle), battle.options == options,
              let board = battle.board() else { return }
        self.battle = battle
        if board.isFinished { finishBattle(on: board) }
    }

    /// Moves the run on, and counts what was won.
    fileprivate mutating func finishBattle(on board: Board) {
        guard var run, run.finish(board: board) else { return }
        self.run = run
        battle = nil
        record.add(lastBattleOf: run)
    }
}

/// Keeps the night under way, its battle and the player's record, on this device only.
///
/// A night and a match in `MatchStore` can both wait. Values here change at once, and the
/// file is written in the background.
@Observable
final class NightStore {
    private var night = SavedNight()
    /// Whether the file has been read. Nothing can be begun before.
    private(set) var isLoaded = false
    @ObservationIgnored private let files: MatchFiles
    @ObservationIgnored private var loading: Task<Void, Never>?
    @ObservationIgnored private var writing: Task<Void, Never>?
    @ObservationIgnored private var needsSaving = false

    init(folder: URL = MatchFiles.standardFolder) {
        files = MatchFiles(folder: folder)
    }

    var record: NightRecord { night.record }

    /// The night under way, or the one that has ended, until `abandon()` or `begin`. After a
    /// battle its `phase` says what comes next.
    var run: NightRun? { night.run }

    /// The battle to continue, or nil if nobody has moved yet: then `run.phase` has the
    /// options to begin it with. Never a finished one.
    var battle: MatchRecord? { night.battle }

    /// Reads the file. Only the first call does anything.
    func load() async {
        if loading == nil {
            loading = Task {
                night = await files.readNight()
                isLoaded = true
            }
        }
        await loading?.value
    }

    /// Begins a night, in place of any other. Call it after `load()`.
    /// - Parameter trials: Lords beaten there have taught the player their oaths.
    @discardableResult
    func begin(level: Int, trials: TrialProgress = TrialProgress(), seed: UInt64 = .random(in: 0 ... .max)) -> Bool {
        guard isLoaded, (1...record.openLevel).contains(level) else { return false }
        night.run = NightRun(
            seed: seed, level: level, fallenLords: record.lordsBeaten,
            knownOaths: Set(trials.beaten.compactMap(NightRun.oath(of:))))
        night.battle = nil
        write()
        return true
    }

    /// Call after every answer the player gives.
    func update(_ run: NightRun) {
        guard isLoaded, run != night.run else { return }
        night.run = run
        night.battle = nil
        write()
    }

    /// Call after every change to the battle. When it is over, this also finishes it in the
    /// run and counts it in the record.
    func update(battle: MatchRecord, board: Board) {
        guard case .battle(let options) = run?.phase, options == battle.options else { return }
        if board.isFinished {
            night.finishBattle(on: board)
        } else {
            // An empty one counts once a battle is saved: its first skill or move was taken back.
            guard battle != night.battle, !battle.actions.isEmpty || battle.undos > 0 || night.battle != nil
            else { return }
            night.battle = battle
        }
        write()
    }

    /// Forgets the night under way. What was brought home stays.
    func abandon() {
        guard isLoaded else { return }
        night.run = nil
        night.battle = nil
        write()
    }

    /// Waits until everything is on disk.
    func finishWriting() async {
        await writing?.value
    }

    private func write() {
        needsSaving = true
        guard writing == nil else { return }
        writing = Task {
            while needsSaving {
                needsSaving = false
                await files.write(night)
            }
            writing = nil
        }
    }
}

/// The files behind `MatchStore` and `NightStore`. A file that is missing or damaged reads as empty.
nonisolated struct MatchFiles: Sendable {
    let folder: URL

    static var standardFolder: URL {
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        return (support ?? FileManager.default.temporaryDirectory).appending(path: "Matches")
    }

    var match: URL { folder.appending(path: "match.json") }
    var history: URL { folder.appending(path: "history.json") }
    var night: URL { folder.appending(path: "night.json") }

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

    @concurrent func readNight() async -> SavedNight {
        decode(SavedNight.self, from: night) ?? SavedNight()
    }

    @concurrent func write(_ night: SavedNight) async {
        save(night, to: self.night)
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
