import Foundation
import Testing
@testable import Dots

@MainActor
struct NightFlowTests {
    private func flow() async -> (NightFlow, URL) {
        let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let flow = NightFlow(store: NightStore(folder: folder))
        await flow.store.load()
        return (flow, folder)
    }

    /// From dusk to the first board, answer by answer.
    @Test func leadsFromDuskToTheFirstBattle() async throws {
        let (flow, folder) = await flow()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(flow.run == nil)
        #expect(!flow.isUnderway)
        #expect(flow.battle() == nil)

        flow.begin(trials: TrialProgress())
        guard case .firstSkill(let skills) = try #require(flow.run).phase else {
            Issue.record("A night begins with a skill")
            return
        }
        flow.take(firstSkill: skills[1])
        guard case .roads(let roads) = try #require(flow.run).phase else {
            Issue.record("The roads come next")
            return
        }
        #expect(roads.count == 2)
        #expect(flow.scene == .road)

        // The map: the hill behind, both roads, and the eight battles after this one.
        let islands = try #require(flow.islands).islands
        #expect(Set(islands.map(\.id)).count == islands.count)
        #expect(islands.filter { $0.state == .open }.map(\.id) == [0, 1])
        #expect(islands.count { $0.state == .here } == 1)
        #expect(islands.filter { $0.state == .ahead }.map(\.step) == Array(1...8))
        #expect(islands.compactMap(\.trial) == flow.run?.lords)

        flow.road = 1
        let battle = try #require(flow.battle())
        #expect(battle.options.night)
        #expect(battle.options.field == roads[1].field)
        #expect(battle.options.skills == [skills[1]])
        // The choice of the last fork must not reach the next one.
        #expect(flow.road == 0)
    }

    /// Asking again, as after leaving, must not go down another road.
    @Test func goesBackIntoTheSameBattle() async throws {
        let (flow, folder) = await flow()
        defer { try? FileManager.default.removeItem(at: folder) }
        flow.begin(trials: TrialProgress())
        guard case .firstSkill(let skills) = try #require(flow.run).phase else { return }
        flow.take(firstSkill: skills[0])
        let first = try #require(flow.battle())
        // Its page shows the road that was taken, and no other.
        #expect(flow.scene == .road)
        #expect(flow.roads.map(\.field) == [first.options.field])
        #expect(flow.islands?.islands.filter { $0.state == .open }.map(\.id) == [0])
        let run = flow.run
        flow.road = 1
        #expect(flow.battle()?.options == first.options)
        #expect(flow.run == run)
    }

    @Test func endingForgetsTheRun() async {
        let (flow, folder) = await flow()
        defer { try? FileManager.default.removeItem(at: folder) }
        flow.begin(trials: TrialProgress())
        #expect(flow.isUnderway)
        flow.end()
        #expect(flow.run == nil)
    }

    @Test func onlyOpenLevelsBegin() async {
        let (flow, folder) = await flow()
        defer { try? FileManager.default.removeItem(at: folder) }
        flow.level = 4
        flow.begin(trials: TrialProgress())
        #expect(flow.run?.level == 1)
    }

    /// Every battle won: the lords pass from ahead to behind, and the last one is there at dawn.
    @Test func aWonNightEndsBeforeItsLastLord() async throws {
        let (flow, folder) = await flow()
        defer { try? FileManager.default.removeItem(at: folder) }
        flow.begin(trials: TrialProgress())
        guard case .firstSkill(let skills) = try #require(flow.run).phase else { return }
        flow.take(firstSkill: skills[0])
        let lords = try #require(flow.run).lords

        for step in 0..<NightRun.giantStep {
            let run = try #require(flow.run)
            #expect(run.lordsBehind.map(\.id) == Array(lords.prefix(step / 3)))
            #expect(run.lordsAhead.map(\.id) == Array(lords.dropFirst(step / 3)))
            _ = try #require(flow.battle())
            try win(in: flow)
            flow.skipGift()
        }
        #expect(flow.run?.phase == .won)
        #expect(flow.run?.lordsAhead.isEmpty == true)
        guard case .dawn(let lord) = flow.scene else {
            Issue.record("A won night ends at dawn")
            return
        }
        #expect(lord.id == lords.last)
    }

    /// Ends the battle under way with a ring round one of the fallen.
    private func win(in flow: NightFlow) throws {
        var board = Board(target: Board.fallenValue, field: Field.named(.span))
        let spot = try #require(board.fallen.min())
        for point in spot.sideNeighbors { board.place(at: point, by: .black) }
        try #require(board.winner == .black)
        var run = try #require(flow.run)
        let isFinished = run.finish(board: board)
        #expect(isFinished)
        flow.store.update(run)
    }
}
