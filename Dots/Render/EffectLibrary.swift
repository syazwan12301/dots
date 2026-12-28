import Foundation

/// The name of an event, and of the file with its effect.
nonisolated struct EffectName: Hashable, Sendable {
    let text: String

    private init(_ text: String) { self.text = text }

    private init(_ text: String, _ side: Player) { self.text = text + (side == .black ? "-vigil" : "-brood") }

    /// A fighter lands. Its feet hit the ground at `BoardTiming.fall`.
    static func land(_ side: Player) -> EffectName { EffectName("land", side) }
    /// A ring closes. Its lines meet at `ringBeat`.
    static func ring(_ side: Player) -> EffectName { EffectName("ring", side) }
    /// A prisoner of a side turns to stone, comes back to life, or gives up its soul.
    static func stone(_ side: Player) -> EffectName { EffectName("stone", side) }
    static func freed(_ side: Player) -> EffectName { EffectName("freed", side) }
    static func soul(_ side: Player) -> EffectName { EffectName("soul", side) }
    /// A fighter of a side leaves the board for good.
    static func death(_ side: Player) -> EffectName { EffectName("death", side) }
    static func skill(_ skill: Skill) -> EffectName { EffectName("skill-\(skill.rawValue)") }
    static func cast(_ side: Player) -> EffectName { EffectName("cast", side) }
    static func roar(_ side: Player) -> EffectName { EffectName("roar", side) }
    static func win(_ side: Player) -> EffectName { EffectName("win", side) }
    static let bounty = EffectName("bounty")
    static let ghost = EffectName("ghost")
    static let matchPoint = EffectName("match-point")
    static let turnLost = EffectName("turn-lost")
    static let openMatch = EffectName("open-match")
    static let title = EffectName("title")
    static let lord = EffectName("lord")
    /// Stone or a wall that breaks into pieces. It works without a file too.
    static let shatter = EffectName("shatter")

    static let all: [EffectName] = [Player.black, .red].flatMap { side in
        [land, ring, stone, freed, soul, death, cast, roar, win].map { $0(side) }
    } + Skill.allCases.map(skill) + [bounty, ghost, matchPoint, turnLost, openMatch, title, lord, shatter]

    /// The time of a ring's file at which its lines meet.
    static let ringBeat = 0.5
    /// The time of a skill's file at which it strikes, and of every `cast` clip.
    static let skillBeat = BoardTiming.cast

    /// The time of a roar's file, and of a fighter's clip, at which the voice breaks out.
    static let roarBeat = 0.4

    /// Who keeps its light when there are too many flashes.
    var rank: FlashLimit.Rank {
        switch self {
        case .ring(.black), .ring(.red), .win(.black), .win(.red): .ring
        case .land(.black), .land(.red): .landing
        default: .other
        }
    }

    var heavy: EffectName { EffectName(text + "-heavy") }
}

/// One draw call. The same memory layout as `FxLayer` in FxCore.h; docs/EFFECTS.md says what each
/// number means.
nonisolated struct FxLayer: Equatable, Sendable {
    var place = SIMD4<Float>.zero
    var aim = SIMD4<Float>.zero
    var clock = SIMD4<Float>.zero
    var kind = SIMD4<Float>.zero
    var birth = SIMD4<Float>.zero
    var motion = SIMD4<Float>.zero
    var drift = SIMD4<Float>.zero
    var body = SIMD4<Float>.zero
    var turn = SIMD4<Float>.zero
    var strip = SIMD4<Float>.zero
    var sheet = SIMD4<Float>.zero
    var grow = SIMD4<Float>.zero
    var times = SIMD4<Float>.zero
    var fade = SIMD4<Float>.zero
    var more = SIMD4<Float>.zero
    var path = SIMD4<Float>.zero
}

/// Every effect there is, ready to be played. A missing or damaged file means that its event has no
/// effect, and nothing else.
nonisolated struct EffectLibrary: Sendable {
    struct Effect: Sendable {
        let file: EffectFile
        let layers: [Layer]
        let lights: [Light]
        let flashes: [FlashLimit.Flash]

        init(file: EffectFile, layers: [Layer], lights: [Light]) {
            self.file = file
            var layers = layers
            if layers.allSatisfy({ $0.flash == nil }), lights.allSatisfy({ $0.flash == nil }) {
                for index in layers.indices { layers[index].flash = layers[index].glint }
            }
            var flashes: [FlashLimit.Flash] = []
            for flash in (layers.compactMap(\.flash) + lights.compactMap(\.flash)).sorted(by: { $0.time < $1.time }) {
                // What strikes together is one flash.
                if let last = flashes.last, flash.time - last.time <= FlashLimit.together {
                    flashes[flashes.count - 1].amount = max(last.amount, flash.amount)
                } else {
                    flashes.append(flash)
                }
            }
            self.flashes = flashes
            self.layers = layers
            self.lights = lights
        }

        /// Which of its flashes a layer or a light is part of.
        func number(of flash: FlashLimit.Flash) -> Int? { flashes.lastIndex { $0.time <= flash.time } }
    }

    struct Layer: Sendable {
        /// Everything that is the same whenever it plays.
        let numbers: FxLayer
        let start: Double
        let end: Double
        let loops: Bool
        let isOver: Bool
        let isCalm: Bool
        let count: Int
        let vertices: Int
        /// Set if it lights up large and bright, only to go out again.
        fileprivate(set) var flash: FlashLimit.Flash?
        /// The same for something smaller.
        fileprivate let glint: FlashLimit.Flash?
        /// Its row in the ramp texture for each side.
        let rows: (vigil: Int, brood: Int)
    }

    struct Light: Sendable {
        let file: EffectFile.Light
        let flash: FlashLimit.Flash?
        let colors: (vigil: SIMD3<Float>, brood: SIMD3<Float>)
    }

    static let rampWidth = 32

    private(set) var effects: [EffectName: Effect] = [:]
    /// The ramp texture, `rampWidth` texels a row and two rows a layer.
    private(set) var ramps: [SIMD4<Float16>] = []
    /// What is wrong with files that can't be used, by their name.
    private(set) var problems: [String: String] = [:]
    var rampRows: Int { ramps.count / Self.rampWidth }

    init() { effects[.shatter] = Self.shatter }

    /// `read` gives the contents of a file, without its extension, or nil if there is none.
    init(read: (String) throws -> Data?) {
        self.init()
        let decoder = JSONDecoder()

        func file<File: Decodable>(_ name: String, as type: File.Type) -> File? {
            do {
                return try read(name).map { try decoder.decode(type, from: $0) }
            } catch {
                problems[name] = Self.explanation(of: error)
                return nil
            }
        }

        let palette = (file("palette", as: [String: SIMD3<Float>].self) ?? [:])
        let cells = file("atlas", as: EffectAtlas.self)?.cells ?? [:]
        for name in EffectName.all.flatMap({ [$0, $0.heavy] }) {
            guard let file = file(name.text, as: EffectFile.self) else { continue }
            if let unknown = file.layers.first(where: { cells[$0.texture] == nil }) {
                problems[name.text] = "“\(unknown.texture)” isn't in the atlas"
                continue
            }
            effects[name] = Effect(
                file: file, layers: file.layers.map { layer($0, cell: cells[$0.texture] ?? .init(cell: 0), palette) },
                lights: file.lights.map { light in
                    Light(
                        file: light, flash: FlashLimit.flash(of: light),
                        colors: (light.color.linear(for: .black, palette), light.color.linear(for: .red, palette)))
                })
        }
    }

    init(bundle: Bundle) {
        self.init { name in
            let url = bundle.url(forResource: name, withExtension: "json", subdirectory: "Effects")
                ?? bundle.url(forResource: name, withExtension: "json")
            return try url.map { try Data(contentsOf: $0) }
        }
    }

    func effect(_ name: EffectName, isHeavy: Bool = false) -> Effect? {
        (isHeavy ? effects[name.heavy] : nil) ?? effects[name]
    }

    private static func explanation(of error: any Error) -> String {
        switch error {
        case DecodingError.dataCorrupted(let context), DecodingError.typeMismatch(_, let context),
             DecodingError.keyNotFound(_, let context), DecodingError.valueNotFound(_, let context):
            let place = context.codingPath.map { $0.intValue.map(String.init) ?? $0.stringValue }.joined(separator: ".")
            return place.isEmpty ? context.debugDescription : "\(place): \(context.debugDescription)"
        default: return String(describing: error)
        }
    }

    // MARK: - Making layers

    private mutating func layer(
        _ layer: EffectFile.Layer, cell: EffectAtlas.Cell, _ palette: [String: SIMD3<Float>]
    ) -> Layer {
        func pair(_ range: EffectFile.Range, _ scale: Double = 1) -> SIMD2<Float> {
            SIMD2(Float(range.least * scale), Float(range.most * scale))
        }
        let radians = Double.pi / 180
        let flags = (layer.loop ? 1 : 0) | (layer.blend == .over ? 2 : 0) | (layer.frames ? 4 : 0) | (layer.inward ? 8 : 0)
            | (layer.run ? 16 : 0)
        // Unused keys repeat the last one.
        let keys = (0..<4).map { layer.grow.keys[min($0, layer.grow.keys.count - 1)] }
        let shape = EffectFile.Layer.Shape.allCases.firstIndex(of: layer.shape) ?? 0
        let from = EffectFile.Birth.allCases.firstIndex(of: layer.from) ?? 0
        var numbers = FxLayer()
        numbers.clock = SIMD4(0, Float(layer.spread), Float(layer.life.least), Float(layer.life.most))
        numbers.kind = SIMD4(Float(shape), 0, Float(layer.count), Float(flags))
        numbers.birth = SIMD4(Float(from), Float(layer.radius), Float(layer.height), Float(layer.lift))
        numbers.motion = SIMD4(lowHalf: pair(layer.speed), highHalf: SIMD2(Float(layer.up), Float(layer.gravity)))
        numbers.drift = SIMD4(Float(layer.drag), Float(layer.swirl), Float(layer.wobble), Float(layer.stretch))
        numbers.body = SIMD4(lowHalf: pair(layer.size), highHalf: SIMD2(Float(layer.aspect), Float(layer.tall)))
        numbers.turn = SIMD4(lowHalf: pair(layer.angle, radians), highHalf: pair(layer.spin, radians))
        numbers.strip = SIMD4(
            Float(layer.shape == .sprite ? layer.fall : layer.arc * radians),
            Float(layer.shape == .sprite ? layer.snap : layer.sweep), Float(layer.flare), Float(cell.cell))
        numbers.sheet = SIMD4(lowHalf: pair(layer.scroll), highHalf: SIMD2(layer.frames ? Float(cell.frames) : 0, 1))
        for index in 0..<4 {
            numbers.grow[index] = Float(keys[index].value)
            numbers.times[index] = Float(keys[index].share)
        }
        numbers.fade = SIMD4(Float(layer.edge), Float(layer.repeat), Float(layer.toward), Float(layer.bounce))

        numbers.more = SIMD4(lowHalf: SIMD2(Float(layer.lean), Float(layer.open)), highHalf: pair(layer.tilt, radians))

        /// How bright its brightest color is over its life. That finds saturated red too.
        func light(_ row: Int) -> [Float] {
            ramps[(row * Self.rampWidth)..<((row + 1) * Self.rampWidth)].map { Float(max($0.x, $0.y, $0.z) * $0.w) }
        }

        let vigil = addRows(for: layer, side: .black, palette)
        let brood = layer.color.usesForce ? addRows(for: layer, side: .red, palette) : vigil
        let brightest = zip(light(vigil), light(brood)).map(max)
        return Layer(
            numbers: numbers, start: layer.start, end: layer.end, loops: layer.loop, isOver: layer.blend == .over,
            isCalm: layer.isCalm, count: layer.count, vertices: layer.shape.vertices,
            flash: FlashLimit.flash(of: layer, brightest: brightest),
            glint: FlashLimit.flash(of: layer, brightest: brightest, isSmall: true), rows: (vigil, brood))
    }

    /// Color with opacity in one row, and how much is eaten away and how hot it glows in the next.
    private mutating func addRows(
        for layer: EffectFile.Layer, side: Player, _ palette: [String: SIMD3<Float>]
    ) -> Int {
        let row = rampRows
        let shares = (0..<Self.rampWidth).map { Double($0) / Double(Self.rampWidth - 1) }
        ramps += shares.map { share in
            SIMD4<Float16>(SIMD4(layer.color.linear(at: share, side: side, palette), Float(layer.alpha.value(at: share))))
        }
        ramps += shares.map { share in
            SIMD4<Float16>(SIMD4(Float(layer.erode.value(at: share)), Float(layer.heat.value(at: share)), 0, 0))
        }
        return row
    }

    /// What stone breaks into when no file says otherwise.
    private static var shatter: Effect? {
        let text = """
            {"length": 2.4, "reads": 0.6, "debris": [
              {"model": "chunk", "count": 6, "speed": [2.0, 4.2], "up": 0.8, "size": [0.10, 0.20], "from": "sphere", "radius": 0.25},
              {"model": "shard", "count": 6, "speed": [2.4, 4.8], "up": 0.7, "size": [0.05, 0.12], "from": "sphere", "radius": 0.25}
            ]}
            """
        guard let file = try? JSONDecoder().decode(EffectFile.self, from: Data(text.utf8)) else { return nil }
        return Effect(file: file, layers: [], lights: [])
    }
}

nonisolated extension EffectFile.Color {
    /// Without gamma, as the shader adds light up.
    func linear(for side: Player, _ palette: [String: SIMD3<Float>]) -> SIMD3<Float> {
        switch self {
        case .named(let name): return palette[name] ?? SIMD3(repeating: 1)
        case .force: return palette[side == .black ? "corona" : "ember"] ?? SIMD3(repeating: 1)
        case .custom(let color):
            var linear = SIMD3<Float>.zero
            for index in 0..<3 {
                let value = color[index]
                linear[index] = Float(value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4))
            }
            return linear
        }
    }
}

private nonisolated extension EffectFile.Ramp {
    func linear(at share: Double, side: Player, _ palette: [String: SIMD3<Float>]) -> SIMD3<Float> {
        func color(_ key: Key) -> SIMD3<Float> { key.color.linear(for: side, palette) * Float(key.strength) }
        guard let last = keys.last(where: { $0.share <= share }) else { return color(keys[0]) }
        guard let next = keys.first(where: { $0.share > share }) else { return color(last) }
        let part = Float((share - last.share) / (next.share - last.share))
        return color(last) + (color(next) - color(last)) * part
    }
}
