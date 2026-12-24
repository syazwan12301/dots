import Foundation
import Testing
@testable import Dots

struct BeatTests {
    @Test func curvesMeetTheirKeysAndNeverSwingBeyondThem() {
        let curve = Curve([0, 1, 0.1, 0.9, 0.4, 1.2, 0.5, 1])
        #expect(curve(-1) == 1)
        #expect(abs(curve(0.1) - 0.9) < 0.0001)
        #expect(abs(curve(0.4) - 1.2) < 0.0001)
        #expect(curve(9) == 1)
        #expect(curve.end == 0.5)
        for step in 0...500 {
            #expect((0.8999...1.2001).contains(curve(Double(step) / 1_000)))
        }
    }

    /// The seal, its name and the board all strike in the same instant.
    @Test func theSealStrikesWithTheBoard() {
        let times = stride(from: 0, through: 1.5, by: 0.005)
        for curve in [Beat.strikeSize, Beat.strikeFlash, Beat.shockLight, Beat.crackLight, Beat.plateLight] {
            let peak = times.max { curve($0) < curve($1) } ?? 0
            #expect(abs(peak - BoardTiming.cast) < 0.02)
        }
        #expect(Beat.crackReach(BoardTiming.cast - 0.01) == 0)
        #expect(Beat.plateShown.end <= 1.1)
    }

    @Test func theLastSecondNeverPulsesRed() {
        let values = (0...100).map { Beat.hurryHeat(Double($0) / 100) }
        #expect(values.first == 0 && values.last == 1 && values == values.sorted())
    }

    @Test(arguments: [(0, 3, 3), (4, 7, 1), (2, 14, 12), (0, 1, 1), (5, 8, 8)])
    func soulsBringTheWholeScore(old: Int, new: Int, souls: Int) {
        let run = ScoreRun(from: old, to: new, start: .now, hits: SoulFlight.hits(souls: souls))
        #expect(run.hits.count <= 8)
        #expect(run.score(at: 0) == old)
        #expect(run.score(at: run.length) == new)
        #expect(run.score(at: nil) == new)
        #expect(abs(run.light(at: run.length) - Double(new)) < 0.0001)
        var last = old
        for step in 0...200 {
            let score = run.score(at: Double(step) * 0.01)
            #expect(score >= last)
            last = score
        }
    }

    @Test func lostPointsLeaveBeforeTheNewScoreComes() {
        let run = ScoreRun(from: 5, to: 2, start: .now, hits: [0.4])
        #expect(run.score(at: 0.39) == 5)
        #expect(run.score(at: 0.55) == 5)
        #expect(run.score(at: 0.65) == 2)
        #expect(Beat.lossShown(0.205) < 0.05)
    }

    @Test func wordsKeepTheLineTheyWereMeasuredOn() {
        let line = CutLine(spacing: 0.27)
        let sizes = [CGSize(width: 80.3, height: 61), CGSize(width: 96.7, height: 61), CGSize(width: 90.1, height: 61)]
        // 80.3 + 96.7 + 90.1 and two spaces of 0.27 × 61.
        let whole: CGFloat = 300.04
        #expect(line.lines(for: .infinity, of: sizes) == [[0, 1, 2]])
        // Rounded down to whole pixels.
        #expect(line.lines(for: whole - 0.34, of: sizes) == [[0, 1, 2]])
        #expect(line.lines(for: whole - 20, of: sizes) == [[0, 1], [2]])
        #expect(line.lines(for: 60, of: sizes) == [[0], [1], [2]])
    }
}
