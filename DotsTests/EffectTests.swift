import Foundation
import Testing
@testable import Dots

/// Reading effects, playing them, and starting them from what happens on the board.
struct EffectTests {
    private static let palette = #"{"white": [1, 1, 1], "corona": [1, 0.8, 0.5], "ember": [1, 0.2, 0]}"#
    private static let atlas = #"{"cells": {"glow": {"cell": 0}, "spark": {"cell": 1}, "smoke": {"cell": 16, "frames": 16}}}"#

    /// A library with one text for every effect, except for those given.
    private func library(_ files: [String: String], others: String? = nil) -> EffectLibrary {
        EffectLibrary { name in
            switch name {
            case "palette": Data(Self.palette.utf8)
            case "atlas": Data(Self.atlas.utf8)
            default: (files[name] ?? (name.hasSuffix("-heavy") || name == "shatter" ? nil : others)).map { Data($0.utf8) }
            }
        }
    }

    private func decode(_ text: String) throws -> EffectFile {
        try JSONDecoder().decode(EffectFile.self, from: Data(text.utf8))
    }

    private static let plain = #"{"length": 1.5, "reads": 0.8, "layers": [{}]}"#

    // MARK: Files

    @Test func theExampleInTheDocumentationIsRead() throws {
        let file = try decode("""
            {
              "length": 2.4,
              "reads": 1.0,
              "layers": [
                { "shape": "decal", "texture": "crack", "start": 0.3, "life": [1.6, 1.6], "size": [1.4, 1.4],
                  "grow": [[0, 0.2], [0.1, 1]], "color": [[0, "white", 6], [0.2, "corona", 3], [1, "corona", 0]], "erode": [[0, 0], [0.5, 0], [1, 1]] },
                { "shape": "sprite", "texture": "spark", "count": 40, "start": 0.3, "spread": 0.05, "life": [0.3, 0.9],
                  "from": "ring", "radius": 0.3, "speed": [1, 4], "up": 0.6, "gravity": 6, "drag": 2, "stretch": 1.5, "size": [0.012, 0.03],
                  "color": [[0, "white", 8], [0.4, "ember", 5], [1, "deepEmber", 0]] }
              ],
              "lights": [ { "start": 0.3, "life": 0.6, "height": 0.4, "radius": 3, "color": "corona", "power": [[0, 0], [0.05, 8], [1, 0]] } ],
              "camera": [ { "kind": "shake", "start": 0.3, "life": 0.35, "amount": 0.05 } ],
              "debris": [ { "model": "chunk", "count": 7, "start": 0.3, "speed": [1, 3], "up": 1.2, "size": [0.06, 0.14] } ]
            }
            """)
        #expect(file.layers.count == 2 && file.layers[1].count == 40 && file.layers[1].from == .ring)
        #expect(abs(file.layers[0].grow.value(at: 0.05) - 0.6) < 1e-9)
        #expect(file.layers[0].grow.value(at: 0.9) == 1)
        #expect(file.layers[0].toward == 0.3 && file.layers[0].edge == 1 && file.layers[0].arc == 180)
    }

    @Test(arguments: [
        #"{"length": 1, "layer": []}"#,
        #"{"length": 1, "layers": [{"colour": "white"}]}"#,
        #"{"length": 1, "layers": [{"color": [[0, "orange", 1]]}]}"#,
        #"{"length": 1, "debris": [{"height": 1}]}"#,
        #"{"length": 1, "layers": [{"color": [[0.5, "white", 1], [0.2, "white", 1]]}]}"#,
        #"{"length": 1, "layers": [{"grow": [[0, 1], [0.1, 1], [0.2, 1], [0.3, 1], [1, 0]]}]}"#,
        #"{"length": 1, "layers": [{"size": [1]}]}"#,
        #"{"length": 1, "layers": [{"life": [0, 1]}]}"#,
        #"{"length": 1, "layers": [{"count": 0}]}"#,
        #"{"length": 1, "layers": [{"shape": "star"}]}"#,
        #"{"length": 1, "camera": [{"kind": "hold", "life": 0.2}]}"#,
        #"{"length": 2, "reads": 1.5}"#,
        #"{"length": 1, "lights": [{}, {}, {}]}"#,
        #"{"layers": []}"#,
    ])
    func mistakesInAFileAreFound(text: String) {
        #expect(throws: (any Error).self) { try decode(text) }
    }

    @Test func aBadFileOnlyCostsItsOwnEffect() {
        let library = library([
            "land-vigil": Self.plain, "land-brood": "{", "ghost": #"{"length": 1, "layers": [{"texture": "unicorn"}]}"#,
        ])
        #expect(library.effect(.land(.black)) != nil)
        #expect(library.effect(.land(.red)) == nil && library.effect(.ghost) == nil)
        #expect(Set(library.problems.keys) == ["land-brood", "ghost"])
        // Nothing for the rest, and the pieces that need no file.
        #expect(library.effect(.skill(.bomb)) == nil && library.effect(.shatter) != nil)
        #expect(EffectLibrary { _ in nil }.problems.isEmpty)
    }

    @Test func everyFileInTheAppIsSound() throws {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Dots/Effects")
        let library = EffectLibrary { name in
            let url = folder.appending(path: name + ".json")
            return FileManager.default.fileExists(atPath: url.path()) ? try Data(contentsOf: url) : nil
        }
        // On a device the sources aren't there, so it is only checked where they are.
        #expect(library.problems.isEmpty)
        let known = Set(EffectName.all.flatMap { [$0.text, $0.heavy.text] } + ["atlas", "palette"])
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path())) ?? []
        for file in files where file.hasSuffix(".json") { #expect(known.contains(String(file.dropLast(5))), "\(file)") }
    }

    @Test func rampsHoldColorsAndCurves() {
        let library = library([
            "land-vigil": #"""
                {"length": 1, "layers": [{"color": [[0, "force", 4], [1, "white", 0]], "alpha": [[0, 1], [1, 0]],
                  "erode": [[0, 0], [1, 1]], "heat": 0.5}, {"color": [[0, "#FF0000", 2]]}]}
                """#,
        ])
        // Two rows for each side that does it, and two for the one that looks the same for both.
        #expect(library.rampRows == 6)
        #expect(library.ramps[0] == SIMD4(4, 3.2, 2, 1))
        #expect(library.ramps[31] == .zero)
        #expect(library.ramps[32 + 31].x == 1 && library.ramps[32].y == 0.5)
        #expect(library.ramps[64].y < 1)
        #expect(library.ramps[4 * 32] == SIMD4(2, 0, 0, 1))
    }

    @Test func theLayoutIsTheShaders() {
        #expect(MemoryLayout<FxLayer>.stride == 256)
        #expect(MemoryLayout<BoardUniforms>.stride == 688)
        #expect(MemoryLayout<BoardUniforms>.offset(of: \.dim) == 384)
        #expect(MemoryLayout<Lamps>.stride == 192)
        let library = library([
            "bounty": #"""
                {"length": 1, "layers": [{"shape": "slash", "texture": "smoke", "blend": "over", "loop": true, "frames": true,
                  "inward": true, "from": "path", "angle": [90, 180], "grow": [[0, 2], [0.5, 3]], "count": 7}]}
                """#,
        ])
        let layer = library.effect(.bounty)?.layers.first
        #expect(layer?.numbers.kind == SIMD4(4, 0, 7, 15))
        #expect(layer?.numbers.birth.x == 6 && layer?.numbers.strip.w == 16 && layer?.numbers.sheet.z == 16)
        #expect(layer?.numbers.grow == SIMD4(2, 3, 3, 3) && layer?.numbers.times == SIMD4(0, 0.5, 0.5, 0.5))
        #expect(abs((layer?.numbers.turn.y ?? 0) - .pi) < 1e-5 && layer?.vertices == 144)
    }

    // MARK: Playing

    private let sight: Sight = {
        var camera = BoardCamera()
        camera.size = SIMD2(402, 874)
        return camera.steadySight
    }()

    private func player(_ files: [String: String]) -> EffectPlayer {
        var player = EffectPlayer()
        player.library = library(files)
        return player
    }

    private func frame(of player: EffectPlayer, at time: Double, quality: Int = 2) -> EffectPlayer.Frame {
        var frame = EffectPlayer.Frame()
        player.fill(&frame, at: time, quality: quality, sight: sight) { _ in SIMD3(1, 5, 2) }
        return frame
    }

    @Test func anEffectBeginsAndEnds() {
        var player = player(["land-vigil": Self.plain])
        player.start(EffectPlayer.Cue(.land(.black), at: 1, on: SIMD2(3, 4), side: .black))
        #expect(frame(of: player, at: 0.9).draws.isEmpty)
        let numbers = frame(of: player, at: 1.25).numbers
        #expect(numbers.first?.place == SIMD4(3, 0, 4, 1) && numbers.first?.clock.x == 0.25)
        #expect(frame(of: player, at: 2.1).draws.isEmpty, "its only layer lasts a second")
        player.update(at: 2.4)
        #expect(!player.isEmpty)
        player.update(at: 2.6)
        #expect(player.isEmpty)
    }

    @Test func aNewMoveCutsOldEffectsShort() throws {
        var player = player(["land-vigil": Self.plain])
        player.start(EffectPlayer.Cue(.land(.black), at: 0, on: .zero, side: .black))
        player.start(EffectPlayer.Cue(.land(.black), at: 0.4, on: SIMD2(1, 0), side: .black))
        player.cut(at: 0.2)
        let ages = frame(of: player, at: 0.45).numbers.map(\.clock.x).sorted()
        try #require(ages.count == 2)
        // The first is well past 0.8 s, and the one still to come isn't touched.
        #expect(abs(ages[0] - 0.05) < 1e-5 && ages[1] > 0.8)
    }

    @Test func loopsLastUntilTheyAreStopped() {
        var player = player(["bounty": #"{"length": 2, "layers": [{"loop": true}]}"#])
        let point = Point(column: 1, row: 1)
        var cue = EffectPlayer.Cue(.bounty, at: 0, on: point.spot, side: .red)
        cue.loop = .bounty(point)
        player.start(cue)
        player.start(cue)
        player.update(at: 60)
        #expect(player.names.count == 1 && !player.isBusy)
        player.stopLoops(at: 60) { _ in false }
        #expect(frame(of: player, at: 60.2).numbers.first.map { $0.sheet.w > 0 && $0.sheet.w < 1 } == true)
        player.update(at: 61)
        #expect(player.isEmpty)
    }

    @Test func darkThingsAreDrawnFirstAndFromBackToFront() {
        let two = #"{"length": 1, "layers": [{"texture": "glow"}, {"texture": "smoke", "blend": "over"}]}"#
        var player = player(["land-vigil": two])
        for row in [2.0, -3, 0] {
            player.start(EffectPlayer.Cue(.land(.black), at: 0, on: SIMD2(0, row), side: .black))
        }
        let frame = frame(of: player, at: 0.1)
        let order = frame.draws.map { frame.numbers[$0.index] }
        #expect(order.map(\.kind.w) == [2, 2, 2, 0, 0, 0])
        #expect(order.map(\.place.z) == [-3, 0, 2, -3, 0, 2])
    }

    @Test func thereIsNeverTooMuch() {
        let much = #"{"length": 3, "layers": [\#(Array(repeating: #"{"count": 200}"#, count: 10).joined(separator: ","))]}"#
        var player = player(["land-vigil": much])
        for index in 0..<40 {
            player.start(EffectPlayer.Cue(.land(.black), at: 0, on: SIMD2(Double(index), 0), side: .black))
        }
        #expect(player.names.count == EffectPlayer.mostEffects)
        for (quality, most) in [(2, 6_000), (1, 3_000), (0, 1_500)] {
            let draws = frame(of: player, at: 0.1, quality: quality).draws
            #expect(draws.count <= EffectPlayer.mostLayers && draws.reduce(0) { $0 + $1.instances } <= most)
        }
    }

    @Test func atMostThreeFlashesASecond() {
        let flash = #"{"length": 1, "lights": [{"color": "white", "power": [[0, 10], [1, 0]]}]}"#
        var player = player(["land-vigil": flash])
        for index in 0..<6 {
            player.start(EffectPlayer.Cue(.land(.black), at: Double(index) * 0.1, on: .zero, side: .black))
        }
        let powers = player.lamps(at: 0.55, quality: 2).map(\.color.x)
        #expect(powers.count == 6 && powers == powers.sorted(by: >))
        #expect(powers.count { $0 > 4 } == 3)
        player.dimsFlashes = true
        #expect(player.lamps(at: 0.55, quality: 2).allSatisfy { $0.color.x <= 2 })
        #expect(player.lamps(at: 0.55, quality: 0).count == 3)
    }

    @Test func whatFlashesIsWorkedOutFromTheFile() {
        func flashes(_ layers: String) -> [Double] {
            library(["land-vigil": #"{"length": 9, "layers": ["# + layers + "]}"]).effect(.land(.black))?.flashes.map(\.time) ?? [-1]
        }
        let core = #""life": [0.2, 0.2], "alpha": [[0, 1], [1, 0]]"#
        #expect(flashes("{\(core)}") == [0])
        #expect(flashes("{\(core), \"start\": 0.3}, {\(core), \"start\": 0.34}, {\(core), \"start\": 0.8}") == [0.3, 0.8])
        // Something small is a flash too, if there is nothing larger beside it.
        #expect(flashes("{\(core), \"size\": [0.4, 0.5]}") == [0])
        #expect(flashes("{\(core), \"size\": [0.4, 0.5]}, {\(core), \"start\": 0.4}") == [0.4])
        // Too small, too dark, smoke, a shower of sparks, too slow, and what stays.
        for calm in [
            #""size": [0.1, 0.3]"#, #""color": [[0, "bronze", 0.5]]"#, #""blend": "over""#, #""count": 40"#,
            #""alpha": [[0, 0], [1, 1]], "life": [2, 2]"#, #""alpha": 1, "life": [3, 3]"#, #""loop": true"#,
        ] {
            let base = calm.contains("life") ? "" : core + ", "
            #expect(flashes("{" + (calm.contains("alpha") ? calm : base + calm) + "}") == [], "\(calm)")
        }
    }

    @Test func tooManyFlashesDimTheLandingsFirst() {
        let core = #"{"length": 1, "layers": [{"life": [0.1, 0.1], "alpha": [[0, 1], [1, 0]]}, {"shape": "decal"}]}"#
        var player = player(["land-vigil": core, "roar-vigil": core, "ring-vigil": core])
        func start(_ name: EffectName, at time: Double) {
            player.start(EffectPlayer.Cue(name, at: time, on: SIMD2(time, 0), side: .black))
        }
        /// The strength of the cores that burn at a time.
        func cores(at time: Double) -> [Float] {
            player.update(at: time)
            return frame(of: player, at: time).numbers.filter { $0.kind.x == 0 }.map(\.sheet.w)
        }
        for time in [0.2, 0.4, 0.6] { start(.land(.black), at: time) }
        #expect(cores(at: 0.21) == [1])
        // The first has been seen, so of the other two the last one gives way.
        start(.roar(.black), at: 0.8)
        #expect(cores(at: 0.41) == [1])
        #expect(cores(at: 0.61) == [0.35] && cores(at: 0.81) == [1])
        // Three within a second already, but a ring always shines. Its decals do anyway.
        start(.ring(.black), at: 0.9)
        #expect(cores(at: 0.91) == [1])
        start(.roar(.black), at: 1.0)
        #expect(cores(at: 1.01) == [0.35])
        #expect(frame(of: player, at: 1.01).numbers.filter { $0.kind.x == 1 }.allSatisfy { $0.sheet.w == 1 })
        // A second later there is room again.
        start(.land(.black), at: 1.95)
        #expect(cores(at: 1.96) == [1])
    }

    @Test func aBombRatherLosesItsBuildUpThanItsBlow() {
        func flash(_ time: Double, _ size: Double) -> (FlashLimit.Flash, FlashLimit.Rank) {
            (FlashLimit.Flash(time: time, amount: size), .other)
        }
        var limit = FlashLimit()
        #expect(limit.allowed([flash(0.1, 1), flash(0.2, 2), flash(0.4, 9), flash(0.6, 3)]) == [false, true, true, true])
        limit.show(at: 0)
        limit.show(at: 0.05)
        limit.show(at: 0.09)
        #expect(limit.allowed([flash(0.2, 2), flash(0.4, 9)]) == [false, true])
    }

    @Test func flashesThatStrikeTogetherAreOne() {
        let core = #"{"length": 1, "layers": [{"life": [0.1, 0.1], "alpha": [[0, 1], [1, 0]]}]}"#
        var player = player(["land-vigil": core])
        for index in 0..<6 {
            player.start(EffectPlayer.Cue(.land(.black), at: 0.5 + 0.01 * Double(index), on: .zero, side: .black))
        }
        #expect(frame(of: player, at: 0.56).numbers.allSatisfy { $0.sheet.w == 1 })
    }

    @Test func reduceMotionKeepsOnlyWhatIsCalm() {
        var player = player([
            "land-vigil": #"""
                {"length": 1, "layers": [{"shape": "decal"}, {"count": 30, "speed": [1, 2]}, {}],
                 "camera": [{"kind": "shake"}, {"kind": "hold", "start": 0.1}, {"kind": "dim"}], "debris": [{"count": 5}]}
                """#,
        ])
        player.isCalm = true
        player.start(EffectPlayer.Cue(.land(.black), at: 0, on: .zero, side: .black))
        #expect(frame(of: player, at: 0.1).draws.count == 2)
        #expect(player.jolt(at: 0.1) == EffectPlayer.Jolt() && player.dim(at: 0.1) == .zero)
        #expect(player.hold(from: 0, to: 0.2) == nil)
        var units: [PlacedUnit] = []
        player.addDebris(to: &units, at: 0.1)
        #expect(units.isEmpty)
        player.isCalm = false
        #expect(player.jolt(at: 0.1).shake > 0 && player.dim(at: 0.1).w > 0)
        #expect(player.hold(from: 0, to: 0.2) == 0.08)
        #expect(player.hold(from: 0.05, to: 0.25) == nil, "never twice in a row")
    }

    @Test func debrisFliesFallsAndSinks() {
        var player = EffectPlayer()
        player.start(EffectPlayer.Cue(.shatter, at: 0, on: SIMD2(5, 5), side: .black))
        var before: [PlacedUnit] = []
        for step in 1..<240 {
            var units: [PlacedUnit] = []
            player.addDebris(to: &units, at: Double(step) / 100)
            for unit in units {
                #expect(unit.instance.place.y > -0.25 && unit.instance.place.y < 3)
                #expect(abs(unit.instance.place.x - 5) < 3 && abs(unit.instance.place.z - 5) < 3)
            }
            if units.count == before.count {
                // Nothing jumps from one frame to the next.
                for (a, b) in zip(before, units) {
                    #expect(abs(a.instance.place.x - b.instance.place.x) < 0.08 && abs(a.instance.place.y - b.instance.place.y) < 0.09)
                }
            }
            before = units
        }
        #expect(before.isEmpty)
    }

    // MARK: On the board

    private let capture = [(0, -1), (0, 0), (-1, 0), (-1, 1), (1, 0), (1, 1), (0, 1)]

    private func stage() -> BoardStage {
        let stage = BoardStage()
        stage.size = SIMD2(402, 874)
        stage.effects = library([:], others: Self.plain)
        stage.advance(by: 0.01)
        return stage
    }

    private func play(_ moves: [(Int, Int)], on board: inout Board, _ stage: BoardStage) {
        for (column, row) in moves {
            board.place(at: Point(column: column, row: row))
            stage.show(board, acceptsMoves: true)
            stage.advance(by: 0.02)
        }
    }

    private func use(_ skill: Skill, at target: Point? = nil, on board: inout Board, _ stage: BoardStage) {
        let player = board.current
        let isUsed = board.use(skill, at: target)
        #expect(isUsed)
        stage.use(skill, by: player, at: target)
        stage.show(board, acceptsMoves: true)
    }

    @Test func aRingStartsEverythingThatGoesWithIt() {
        let stage = stage()
        var board = Board(target: 50)
        play(Array(capture.dropLast()), on: &board, stage)
        stage.finishMovements()
        #expect(stage.playing.isEmpty)
        play([(0, 1)], on: &board, stage)
        #expect(stage.playing.map(\.text).sorted() == ["land-vigil", "ring-vigil", "soul-brood", "stone-brood"])
    }

    @Test func theFiresOfARingMeetAtWhoeverClosedIt() {
        let stage = stage()
        var board = Board(target: 50)
        play(capture, on: &board, stage)
        for _ in 0..<6 { stage.advance(by: 0.05) }
        let path = stage.effects(quality: 2).path
        #expect(path.count == 4 && path.first == SIMD4(0, 0, 1, 0))
        for (a, b) in zip(path, path.dropFirst()) { #expect(max(abs(a.x - b.x), abs(a.z - b.z)) == 1) }
    }

    @Test func theTitleShakesWithTheRoar() {
        let stage = stage()
        stage.catalog = UnitCatalog(clips: [.giant: Self.clips])
        stage.isHero = true
        var (time, heard): (Double, [Double]) = (0, [])
        stage.onRoar = { heard.append(time) }
        while time < 5 {
            stage.advance(by: 0.05)
            time += 0.05
        }
        #expect(heard.count == 1 && abs((heard.first ?? 0) - 1.9) < 0.3, "\(heard)")
    }

    @Test func theBombPullsItsTargetOffTheGround() {
        let stage = stage()
        var board = Board(target: 50, skills: [.bomb])
        play(capture + [(3, 0)], on: &board, stage)
        stage.finishMovements()
        func heights() -> [Float] {
            stage.units().filter { $0.model.isFighter }.map(\.instance.place.y).sorted()
        }
        use(.bomb, at: Point(column: 1, row: 1), on: &board, stage)
        for _ in 0..<7 { stage.advance(by: 0.05) }
        let now = heights()
        #expect((now.last ?? 0) > 0.15 && now.dropLast().allSatisfy { $0 < 0.05 }, "\(now)")
    }

    @Test func aFinishedMatchEndsWithItsOwnEffect() {
        let stage = stage()
        var board = Board(target: 1)
        play(capture, on: &board, stage)
        #expect(stage.playing.contains(.win(.black)))
    }

    @Test func theLastPointIsAnnounced() {
        let stage = stage()
        var board = Board(target: 2)
        play(capture, on: &board, stage)
        #expect(stage.playing.contains(.matchPoint))
    }

    @Test func aSkillShowsWithItsBlowButCountsAtOnce() {
        let stage = stage()
        var board = Board(target: 50, skills: [.devour])
        play([(0, 0), (1, 0)], on: &board, stage)
        stage.finishMovements()
        let victim = Point(column: 1, row: 0)
        use(.devour, at: victim, on: &board, stage)
        #expect(stage.board.dot(at: victim) == .black, "the rules don't wait")
        #expect(stage.playing.map(\.text).sorted() == ["cast-vigil", "skill-devour"])
        func force() -> Float? { stage.units().first { $0.instance.place.x == 1 && $0.model.isFighter }?.instance.look.x }
        for _ in 0..<7 { stage.advance(by: 0.05) }
        #expect(force() == 2)
        for _ in 0..<8 { stage.advance(by: 0.05) }
        #expect(force() == 1)
    }

    @Test func theNextMoveDoesNotWaitForASkill() {
        let stage = stage()
        var board = Board(target: 50, skills: [.wall])
        play([(0, 0), (1, 0)], on: &board, stage)
        stage.finishMovements()
        use(.wall, at: Point(column: 2, row: 2), on: &board, stage)
        #expect(!stage.units().contains { $0.model == .wall(0) })
        board.place(at: Point(column: 3, row: 3))
        stage.show(board, acceptsMoves: true)
        #expect(stage.units().contains { $0.model == .wall(0) })
        #expect(stage.playing.contains(.land(.black)))
    }

    @Test func aBombKillsAndShatters() {
        let stage = stage()
        var board = Board(target: 50, skills: [.bomb])
        play(capture + [(5, 5)], on: &board, stage)
        stage.finishMovements()
        use(.bomb, at: Point(column: 0, row: 0), on: &board, stage)
        for _ in 0..<9 { stage.advance(by: 0.05) }
        let names = stage.playing.map(\.text)
        #expect(names.contains("skill-bomb") && names.contains("shatter"))
        #expect(names.count { $0 == "death-vigil" } == 4)
        #expect(stage.units().contains { if case .debris = $0.model { true } else { false } })
        stage.finishMovements()
        #expect(!stage.units().contains { $0.model.isFighter && abs($0.instance.place.x) < 1 })
    }

    @Test func bountiesAndGhostsGlowAsLongAsTheyLast() {
        let stage = stage()
        var board = Board(target: 50, skills: [.bounty, .bomb])
        play([(0, 0), (1, 0)], on: &board, stage)
        use(.bounty, at: Point(column: 1, row: 0), on: &board, stage)
        for _ in 0..<60 { stage.advance(by: 0.05) }
        #expect(stage.playing == [.bounty])
        play([(4, 4), (5, 5)], on: &board, stage)
        use(.bomb, at: Point(column: 1, row: 0), on: &board, stage)
        for _ in 0..<60 { stage.advance(by: 0.05) }
        #expect(stage.playing.isEmpty)
    }

    @Test func takingAMoveBackHasNoEffects() {
        let stage = stage()
        var board = Board(target: 50)
        play(Array(capture.dropLast()), on: &board, stage)
        let before = board
        play([(0, 1)], on: &board, stage)
        stage.finishMovements()
        stage.show(before, acceptsMoves: true)
        #expect(stage.playing.isEmpty)
    }

    @Test func aHeldBeatSlowsTheFieldAndNothingElse() {
        let stage = stage()
        stage.effects = library(["land-vigil": #"{"length": 1, "camera": [{"kind": "hold", "start": 0.1, "life": 0.1}]}"#])
        var board = Board()
        play([(0, 0)], on: &board, stage)
        func time() -> Float { stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).time.x }
        while time() < 0.115 { stage.advance(by: 0.01) }
        let start = time()
        for _ in 0..<5 { stage.advance(by: 0.01) }
        #expect(time() - start < 0.01)
        #expect(stage.choice(at: SIMD2(260, 437)) != nil)
        for _ in 0..<20 { stage.advance(by: 0.01) }
        #expect(time() - start > 0.13)
    }

    // MARK: Clips

    private static let clips: UnitClips = {
        var first = 0
        var clips: [UnitClip.Name: UnitClip] = [:]
        for name in UnitClip.Name.allCases {
            clips[name] = UnitClip(first: first, count: 31, fps: 30)
            first += 31
        }
        return UnitClips(clips)
    }()

    private func rows(_ name: UnitClip.Name) -> ClosedRange<Float> {
        let clip = Self.clips[name]
        return Float(clip.first)...Float(clip.first + clip.count - 1)
    }

    @Test func aPrisonerFightsTheStoneAndHoldsItsLastPose() {
        var motion = Motion(seed: 0.3)
        motion.play(.arrive, at: 0)
        motion.petrify(at: 1, clips: Self.clips)
        for step in 0...100 { motion.update(at: Double(step) / 25, clips: Self.clips) }
        #expect(motion.pose(at: 9, clips: Self.clips, isStill: false).x == rows(.petrify).upperBound)
        #expect(!motion.isMoving(at: 9))
        motion.thaw(at: 9, clips: Self.clips)
        #expect(motion.takeBegun() == .wake)
        #expect(rows(.wake).contains(motion.pose(at: 9.3, clips: Self.clips, isStill: false).x))
        for step in 0...50 { motion.update(at: 9 + Double(step) / 25, clips: Self.clips) }
        #expect(motion.clip == .idle)
    }

    @Test func modelsWithoutAClipDoSomethingElse() {
        let old = UnitClips([
            .idle: UnitClip(first: 0, count: 31, fps: 30), .strike: UnitClip(first: 31, count: 31, fps: 30),
        ])
        var motion = Motion(seed: 0)
        motion.play(.strike2, at: 0)
        motion.update(at: 0.2, clips: old)
        #expect(motion.clip == .strike)
        var other = Motion(seed: 0)
        for name in [UnitClip.Name.roar, .cast, .flinch, .fidget] {
            other.play(name, at: 1)
            other.update(at: 1.2, clips: old)
            #expect(other.clip == .idle)
        }
    }

    @Test func voicesComeWithTheirClips() {
        let stage = stage()
        var spoken: [Utterance] = []
        stage.onVoice = { spoken.append($0) }
        stage.catalog = UnitCatalog(clips: Dictionary(uniqueKeysWithValues: UnitModel.fighters.map { ($0, Self.clips) }))
        var board = Board(target: 50, skills: [.bomb])
        play(capture + [(3, 0)], on: &board, stage)
        #expect(spoken.contains { $0.clip == .arrive })
        for _ in 0..<60 { stage.advance(by: 0.05) }
        #expect(spoken.count { $0.clip == .roar } >= 1, "some of the ring roar")
        use(.bomb, at: Point(column: 1, row: 1), on: &board, stage)
        for _ in 0..<12 { stage.advance(by: 0.05) }
        #expect(spoken.contains { $0.clip == .cast } && spoken.contains { $0.clip == .die })
        #expect(spoken.allSatisfy { (-1...1).contains($0.pan) && (0...1).contains($0.distance) })
    }
}
