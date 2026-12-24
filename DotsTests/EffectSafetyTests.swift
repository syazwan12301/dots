import Foundation
import Testing
@testable import Dots

/// Checks every shipped effect against docs/ACCESSIBILITY.md: how much is drawn, and that nothing flashes too
/// often, too large or in pulsing red. The light is estimated from the numbers the shader gets, and rather too
/// high than too low: everything counts as if it were in one place.
struct EffectSafetyTests {
    private nonisolated static let library: EffectLibrary = {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Dots/Effects")
        // On a device the sources aren't there, but the app is.
        guard FileManager.default.fileExists(atPath: folder.path()) else { return EffectLibrary(bundle: .main) }
        return EffectLibrary { name in
            let url = folder.appending(path: name + ".json")
            return FileManager.default.fileExists(atPath: url.path()) ? try Data(contentsOf: url) : nil
        }
    }()

    private nonisolated static let names = library.effects.keys.filter { $0 != .shatter }.sorted { $0.text < $1.text }

    private func file(_ name: EffectName) throws -> EffectFile { try #require(Self.library.effect(name)).file }

    // MARK: How much

    @Test func everyFileIsValid() {
        #expect(Self.library.problems.isEmpty, "\(Self.library.problems)")
        #expect(Self.names.count > 25, "the files weren't found, so nothing here was checked")
    }

    @Test(arguments: names)
    func noEffectIsTooMuch(name: EffectName) throws {
        let file = try file(name)
        #expect(file.reads <= 1.2)
        // So that four of the largest still fit into `EffectPlayer.mostLayers`.
        #expect(file.layers.count <= 24)
        #expect(file.layers.reduce(0) { $0 + $1.count } <= EffectFile.mostSprites)
        #expect(file.lights.count <= 2)
    }

    // MARK: Red

    /// Saturated red must never pulse: it comes once and goes.
    @Test(arguments: names)
    func emberRisesOnce(name: EffectName) throws {
        let effect = try #require(Self.library.effect(name))
        for (number, layer) in effect.layers.enumerated() where !layer.isOver {
            for row in Set([layer.rows.vigil, layer.rows.brood]) {
                let lights = (0..<EffectLibrary.rampWidth).map { Self.light(row, $0) }
                guard lights.contains(where: { Self.redness($0) > 0.05 }) else { continue }
                let power = lights.map { $0.max() }
                let most = power.max() ?? 1
                var (low, high, peaks) = (0.0, 0.0, 0)
                for value in power.map({ $0 / most }) + [0] {
                    if value > high { high = value }
                    if value < high - 0.2 {
                        if high - low > 0.2 { peaks += 1 }
                        (low, high) = (value, value)
                    }
                    low = min(low, value)
                }
                #expect(peaks <= 1, "\(name.text) layer \(number) glows red \(peaks) times")
            }
        }
        for light in effect.file.lights where light.color == .named("ember") || light.color == .named("deepEmber") {
            let values = light.power.keys.map(\.value)
            if light.loop {
                #expect((values.min() ?? 0) >= 0.8 * (values.max() ?? 0), "\(name.text) has a pulsing red light")
            } else {
                let top = values.firstIndex(of: values.max() ?? 0) ?? 0
                #expect(values[...top] == values[...top].sorted()[...] && values[top...] == values[top...].sorted(by: >)[...])
            }
        }
    }

    // MARK: Flashes

    @Test(arguments: names)
    func noEffectFlashesTooOften(name: EffectName) throws {
        // Loops repeat, and the slowest part of the rest is still before 3 seconds.
        let light = Self.film(3) { player, _ in player.start(Self.cue(name)) }
        #expect(light.flashes <= 3, "\(name.text): \(light.report)")
        #expect(light.redFlashes <= 3, "\(name.text): \(light.report)")
        #expect(light.white <= 2, "\(name.text) is white over \(light.white) squares")
    }

    @Test(arguments: names)
    func dimFlashingLightsIsDarker(name: EffectName) {
        let full = Self.film(3) { player, _ in player.start(Self.cue(name)) }
        let light = Self.film(3, dimmed: true) { player, _ in player.start(Self.cue(name)) }
        #expect(light.flashes <= 3 && light.redFlashes <= 3, "\(name.text): \(light.report)")
        #expect(light.brightest <= 0.7 * full.brightest && light.white <= 1, "\(name.text): \(light.brightest) of \(full.brightest)")
    }

    /// What two quick players can set off on neighboring squares: a skill, its fighter, a second one after Double,
    /// and the answer. A bounty burns there already.
    @Test(arguments: Skill.allCases, [0.35, 0.5])
    func aSkillAndTheNextLandings(skill: Skill, pause: Double) {
        let needsPrisoner = skill == .ghost || skill == .suicide
        var board = needsPrisoner
            ? Self.board(Self.ring, skill: skill, first: .red)
            : Self.board([(0, 0), (2, 0), (4, 1), (1, 3), (-2, 1), (3, 4)], skill: skill)
        if !needsPrisoner, skill != .bounty {
            board.use(.bounty, at: Point(column: 2, row: 0))
            for (column, row) in [(-9, -9), (-7, -5)] { board.place(at: Point(column: column, row: row)) }
        }
        let light = Self.match(board) { board, stage, wait in
            let target = board.targets(for: skill).min { ($0.row, $0.column) < ($1.row, $1.column) }
            let player = board.current
            let isUsed = board.use(skill, at: target)
            #expect(isUsed)
            stage.use(skill, by: player, at: target)
            stage.show(board, acceptsMoves: true)
            wait(pause)
            let middle = target ?? Point(column: 0, row: 0)
            for _ in 0..<3 {
                let near = (0..<49).map { Point(column: middle.column + $0 % 7 - 3, row: middle.row + $0 / 7 - 3) }
                // Beside the ring, not in it.
                let free = near.filter { board.isLegal($0) && (!needsPrisoner || Self.distance($0, middle) > 8) }.min { Self.distance($0, middle) < Self.distance($1, middle) }
                guard let free else { break }
                board.place(at: free)
                stage.show(board, acceptsMoves: true)
                // The other player has to see it first.
                wait(board.current == player ? pause : max(pause, 0.6))
            }
        }
        #expect(light.flashes <= 3 && light.redFlashes <= 3, "\(skill) \(pause): \(light.report)")
    }

    /// A ring with one prisoner or many, its stones, its souls, and the end of the match.
    @Test(arguments: [1, 3, 6], [false, true])
    func aRingItsSoulsAndTheWin(prisoners: Int, isWon: Bool) {
        for side in [Player.black, .red] {
            var board = Board(target: isWon ? prisoners : 50, first: side)
            for column in 0..<prisoners { board.place(at: Point(column: column, row: 0), by: side.opponent) }
            var ring = [Point(column: -1, row: 0), Point(column: prisoners, row: 0)]
            for column in 0..<prisoners { ring += [-1, 1].map { Point(column: column, row: $0) } }
            for point in ring.dropLast() { board.place(at: point, by: side) }
            if board.current != side { board.pass() }
            let light = Self.match(board) { board, stage, wait in
                board.place(at: ring[ring.count - 1])
                stage.show(board, acceptsMoves: true)
                wait(0.6)
                if !isWon {
                    board.place(at: Point(column: 9, row: 5))
                    stage.show(board, acceptsMoves: true)
                }
            }
            #expect(light.flashes <= 3 && light.redFlashes <= 3, "\(side) \(prisoners) \(isWon): \(light.report)")
        }
    }

    @Test func theMeterSeesWhatFlashes() {
        // Five large white bursts in a second, then the same in ember.
        var white = Meter(), red = Meter()
        for frame in 0..<60 {
            let on = frame % 12 < 6 ? 5.0 : 0
            white.add(light: on * 0.2, red: 0, white: on, at: Double(frame) / 60)
            red.add(light: 0, red: on * 0.05, white: 0, at: Double(frame) / 60)
        }
        #expect(white.flashes == 5 && white.redFlashes == 0 && white.white == 5)
        #expect(red.redFlashes == 5 && red.flashes == 0)
    }

    // MARK: - Boards

    private static let ring = [(0, -1), (0, 0), (-1, 0), (-1, 5), (1, 0), (1, 5), (0, 1)]

    /// The moves, and then others far away until it is the turn of someone who can use the skill.
    private static func board(_ moves: [(Int, Int)], skill: Skill, first: Player = .black) -> Board {
        var board = Board(target: 50, first: first, skills: [skill, .bounty])
        for (column, row) in moves { board.place(at: Point(column: column, row: row)) }
        while board.status(of: skill) != .ready, board.dots.count < 40 {
            board.place(at: Point(column: 12 + board.dots.count * 2, row: 20))
        }
        return board
    }

    private static func distance(_ a: Point, _ b: Point) -> Int {
        (a.column - b.column) * (a.column - b.column) + (a.row - b.row) * (a.row - b.row)
    }

    /// Plays on a stage that already shows `board`, and measures the light until 3 seconds after.
    private static func match(
        _ board: Board, _ play: (inout Board, BoardStage, (Double) -> Void) -> Void
    ) -> Meter {
        let stage = BoardStage()
        stage.size = SIMD2(402, 874)
        stage.effects = library
        var first = 0
        var clips: [UnitClip.Name: UnitClip] = [:]
        for name in UnitClip.Name.allCases {
            clips[name] = UnitClip(first: first, count: 31, fps: 30)
            first += 31
        }
        stage.catalog = UnitCatalog(clips: Dictionary(uniqueKeysWithValues: UnitModel.fighters.map { ($0, UnitClips(clips)) }))
        var board = board
        stage.show(board, acceptsMoves: true)
        stage.advance(by: 0.01)
        stage.finishMovements()
        var meter = Meter()
        var time = 0.0
        func wait(_ seconds: Double) {
            let end = time + seconds
            while time < end {
                stage.advance(by: 1 / 60)
                time += 1 / 60
                measure(stage.effects(quality: 2), lamps: lamps(of: stage), at: time, into: &meter)
            }
        }
        play(&board, stage, wait)
        wait(3)
        return meter
    }

    private static func lamps(of stage: BoardStage) -> [EffectPlayer.Lamp] {
        let lamps = stage.uniforms(width: 804, height: 1748, quality: 2, seed: 0).lamps
        let (places, colors) = (lamps.places, lamps.colors)
        return [
            (places.0, colors.0), (places.1, colors.1), (places.2, colors.2), (places.3, colors.3),
            (places.4, colors.4), (places.5, colors.5),
        ].filter { $0.0.w > 0 }.map { EffectPlayer.Lamp(place: $0.0, color: $0.1) }
    }

    private static func cue(_ name: EffectName) -> EffectPlayer.Cue {
        let side: Player = name.text.contains("brood") ? .red : .black
        var cue = EffectPlayer.Cue(name, at: 0, on: .zero, side: side)
        cue.aim = .spot(SIMD3(0, 0, 2))
        if name.text.hasPrefix("ring") || name.text.hasPrefix("win") {
            cue.scale = 1.5
            cue.path = (0..<8).map { 1.5 * SIMD2(cos(Double($0) * .pi / 4), sin(Double($0) * .pi / 4)) }
        }
        if name == .skill(.clone) { cue.path = Point(column: 0, row: 0).diagonalNeighbors.map { SIMD2(Double($0.column), Double($0.row)) } }
        if [.bounty, .ghost, .title, .lord].contains(name) { cue.loop = .scene }
        return cue
    }

    private static func film(_ length: Double, dimmed: Bool = false, _ start: (inout EffectPlayer, Double) -> Void) -> Meter {
        var player = EffectPlayer()
        player.library = library
        player.dimsFlashes = dimmed
        start(&player, 0)
        var camera = BoardCamera()
        camera.size = SIMD2(402, 874)
        var frame = EffectPlayer.Frame()
        var meter = Meter()
        for step in 0..<Int(length * 60) {
            let time = Double(step) / 60
            player.fill(&frame, at: time, quality: 2, sight: camera.sight) { _ in SIMD3(0, 3, -3) }
            measure(frame, lamps: player.lamps(at: time, quality: 2), at: time, into: &meter)
        }
        return meter
    }

    // MARK: - Light

    /// Squares in a quarter of the middle of what the eye sees, 21,800 square points by the web's guideline
    /// (WCAG 2.3.1), when the board is as close as it gets: 78 points a square.
    private static let field = 21_800.0 / (78 * 78)
    /// How much light the paving gives back.
    private static let ground = 0.077
    /// How much of its cell each shape fills, from `assets/textures/fx_shapes.png`.
    private static let cover = [
        "glow": 0.08, "spark": 0.04, "dust": 0.08, "ember": 0.17, "flare": 0.03, "streak": 0.06, "ring": 0.17,
        "ringThin": 0.06, "crack": 0.06, "crackWide": 0.11, "scorch": 0.19, "rune": 0.16, "wheel": 0.23, "seal": 0.18,
        "husk": 0.25, "fang": 0.27, "smoke": 0.14, "flame": 0.1, "burst": 0.14, "slash": 0.26, "slashThin": 0.14,
        "petal": 0.14, "shard": 0.14, "feather": 0.06, "veil": 0.6, "chain": 0.2, "wisp": 0.08,
    ]
    private static let coverOfCell: [Int: Double] = {
        let folder = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        guard let data = try? Data(contentsOf: folder.appending(path: "Dots/Effects/atlas.json")),
              let atlas = try? JSONDecoder().decode(EffectAtlas.self, from: data) else { return [:] }
        return Dictionary(atlas.cells.map { ($0.value.cell, cover[$0.key] ?? 0.3) }) { $1 }
    }()

    /// The game's exposure and tone curve, as in `finishFrame`.
    private static func shown(_ light: SIMD3<Double>) -> SIMD3<Double> {
        let x = light * 1.55
        func dot(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { (a * b).sum() }
        func roll(_ value: Double) -> Double {
            let top = value * (value + 0.0245786) - 0.000090537
            let bottom = value * (0.983729 * value + 0.4329510) + 0.238081
            return top / bottom
        }
        let red = roll(dot(x, SIMD3(0.59719, 0.35458, 0.04823)))
        let green = roll(dot(x, SIMD3(0.07600, 0.90834, 0.01566)))
        let blue = roll(dot(x, SIMD3(0.02840, 0.13383, 0.83777)))
        let rolled = SIMD3(red, green, blue)
        let color = SIMD3(
            dot(rolled, SIMD3(1.60475, -0.53108, -0.07367)), dot(rolled, SIMD3(-0.10208, 1.10813, -0.00605)),
            dot(rolled, SIMD3(-0.00327, -0.07276, 1.07602)))
        return color.clamped(lowerBound: .zero, upperBound: .one)
    }

    private static func brightness(_ color: SIMD3<Double>) -> Double {
        0.2126 * color.x + 0.7152 * color.y + 0.0722 * color.z
    }

    /// The guideline's measure of a red flash. It asks for saturated red as well; without that a little gold
    /// counts too, but nothing jumps when an ember cools from yellow to red.
    private static func redGlow(_ color: SIMD3<Double>) -> Double { max(0, color.x - color.y - color.z) }

    /// How much red is seen of a light, or 0 if it isn't saturated. The screen turns hot embers yellow, but
    /// they came from red and go back to it, so what counts is the light itself.
    private static func redness(_ light: SIMD3<Double>) -> Double {
        let sum = light.x + light.y + light.z
        return sum > 0.001 && light.x / sum >= 0.8 ? shown(light).x : 0
    }

    private static func texel(_ row: Int, _ index: Int) -> SIMD4<Double> {
        SIMD4<Double>(SIMD4<Float>(library.ramps[row * EffectLibrary.rampWidth + index]))
    }

    private static func light(_ row: Int, _ index: Int) -> SIMD3<Double> {
        let (color, worn) = (texel(row, index), texel(row + 1, index))
        return SIMD3(color.x, color.y, color.z) * color.w * max(0, 1 - worn.x)
    }

    private static func measure(
        _ frame: EffectPlayer.Frame, lamps: [EffectPlayer.Lamp], at time: Double, into meter: inout Meter
    ) {
        var (light, red, white) = (0.0, 0.0, 0.0)
        for draw in frame.draws {
            let layer = frame.numbers[draw.index]
            guard Int(layer.kind.w) & 2 == 0 else { continue }
            // Many stand for all of a layer, enough that they don't beat against the frames.
            let sample = min(draw.instances, 128)
            for index in 0..<sample {
                guard let patch = patch(layer, index: index, of: sample) else { continue }
                let many = Double(draw.instances) / Double(sample)
                let color = shown(patch.light)
                // A soft shape gets wider as it gets brighter.
                let strongest = max(patch.light.max() * 1.55, 0.001)
                let filled = min(0.9, patch.cover * (1 + max(0, log(strongest))))
                light += many * patch.area * filled * brightness(color)
                red += many * patch.area * filled * redGlow(color)
                let least = patch.light.min() * 1.55
                if least > 3 { white += many * patch.area * min(0.9, patch.cover * log(least / 3)) }
            }
        }
        for lamp in lamps {
            let color = SIMD3(Double(lamp.color.x), Double(lamp.color.y), Double(lamp.color.z))
            let height = Double(lamp.place.y)
            let reach = Double(lamp.place.w)
            // The mean over the field right below it.
            let spread = [0.1, 0.35, 0.65, 0.9].reduce(0.0) { sum, share in
                let squared = share * field / .pi + height * height
                let window = max(0, 1 - squared / (reach * reach))
                return sum + window * window / (squared + 0.3) / 4
            }
            let lit = color * ground * spread
            light += brightness(shown(lit)) * field
            red += redGlow(shown(lit)) * field
        }
        meter.add(light: light / field, red: red / field, white: white, at: time)
    }

    /// One piece of a layer now: its light, its size in squares, and how much of that it fills.
    private static func patch(
        _ layer: FxLayer, index: Int, of count: Int
    ) -> (light: SIMD3<Double>, area: Double, cover: Double)? {
        func chance(_ step: Double) -> Double {
            ((Double(index) + 0.5) * step + Double(layer.kind.y)).truncatingRemainder(dividingBy: 1)
        }
        let flags = Int(layer.kind.w)
        var wait = count > 1 ? chance(0.618034) : 0
        if flags & 16 != 0 { wait = abs(2 * (Double(index) + 0.5) / Double(count) - 1) }
        var age = Double(layer.clock.x) - Double(layer.clock.y) * wait
        let life = Double(layer.clock.z) + Double(layer.clock.w - layer.clock.z) * chance(0.754878)
        guard age >= 0 else { return nil }
        if flags & 1 != 0 { age = age.truncatingRemainder(dividingBy: life) } else if age >= life { return nil }
        let share = age / life

        var grow = Double(layer.grow[3])
        if share < Double(layer.times[3]) {
            grow = Double(layer.grow[0])
            for key in 0..<3 where share >= Double(layer.times[key]) {
                let gap = Double(layer.times[key + 1] - layer.times[key])
                let part = gap > 0 ? min(1, (share - Double(layer.times[key])) / gap) : 1
                grow = Double(layer.grow[key]) + Double(layer.grow[key + 1] - layer.grow[key]) * part
            }
        }
        let scale = Double(layer.place.w)
        let size = Double(layer.body.x + layer.body.y) / 2 * scale * max(0, grow)
        let (aspect, tall) = (Double(layer.body.z), Double(layer.body.w))
        let speed = Double(layer.motion.x + layer.motion.y) / 2 * exp(-Double(layer.drift.x) * age)
        var area: Double
        switch Int(layer.kind.x) {
        case 0: area = size * size * aspect * (1 + Double(layer.drift.w) * speed)
        case 1: area = size * size * aspect
        // Half of an open wall is seen from the side.
        case 2: area = size * tall * scale
        case 3: area = .pi / 4 * size * size
        case 4: area = Double(layer.strip.x) / 2 * size * size / 4 * min(1, aspect) * 0.6
        case 5:
            let way = layer.aim - layer.place
            area = size * Double((way.x * way.x + way.y * way.y + way.z * way.z).squareRoot())
        default: area = size * (size + Double(layer.drift.w) * 3)
        }
        area = min(area, 60)
        let row = Int(layer.path.z)
        let color = Self.light(row, min(EffectLibrary.rampWidth - 1, Int(share * Double(EffectLibrary.rampWidth))))
        return (color * Double(layer.sheet.w), area, coverOfCell[Int(layer.strip.w)] ?? 0.3)
    }
}

/// Counts flashes: light that rises by a tenth of full brightness and falls back.
private struct Meter {
    /// Follows one kind of light up and down.
    private struct Track {
        let step: Double
        var low = 0.0
        var high = 0.0
        var top = 0.0
        var flashes: [Double] = []

        mutating func add(_ value: Double, at time: Double) {
            // More than the whole field in full light is still only white.
            let value = min(value, 1)
            if value > high { (high, top) = (value, time) }
            if high - low >= step, value <= high - step {
                flashes.append(top)
                (low, high) = (value, value)
            } else if value < low {
                (low, high) = (value, value)
            }
        }

        /// The most in any one second.
        var most: Int { flashes.map { first in flashes.count { $0 >= first && $0 < first + 1 } }.max() ?? 0 }
    }

    private var light = Track(step: 0.1)
    /// 20 of 320, as the guideline says for saturated red.
    private var red = Track(step: 0.0625)
    private(set) var white = 0.0
    private(set) var brightest = 0.0

    var flashes: Int { light.most }
    var redFlashes: Int { red.most }
    var report: String {
        func list(_ times: [Double]) -> String { times.map { ($0 * 100).rounded() / 100 }.description }
        return "flashes at \(list(light.flashes)), red ones at \(list(red.flashes))"
    }

    mutating func add(light value: Double, red redness: Double, white area: Double, at time: Double) {
        light.add(value, at: time)
        red.add(redness, at: time)
        white = max(white, area)
        brightest = max(brightest, value)
    }
}
