import Foundation

/// An effect as it is written in `Dots/Effects`. docs/EFFECTS.md describes every field. Unknown
/// fields and impossible numbers are errors, so that typing mistakes don't go unseen.
nonisolated struct EffectFile: Decodable, Equatable, Sendable {
    /// Seconds until nothing of it is left.
    let length: Double
    /// When the board has to be clear again.
    let reads: Double
    let layers: [Layer]
    let lights: [Light]
    let camera: [Move]
    let debris: [Debris]

    /// Least and most of something.
    struct Range: Decodable, Equatable, Sendable {
        let least: Double
        let most: Double

        init(_ least: Double, _ most: Double) {
            self.least = least
            self.most = most
        }

        init(from decoder: any Decoder) throws {
            let values = try decoder.singleValueContainer().decode([Double].self)
            guard values.count == 2 else { throw decoder.problem("needs two numbers, least and most") }
            self.init(values[0], values[1])
        }

        func value(at share: Double) -> Double { least + (most - least) * share }
    }

    /// Up to four keys of a share of life and a value, or one number for all of it. Linear
    /// between the keys.
    struct Curve: Decodable, Equatable, Sendable {
        struct Key: Equatable, Sendable {
            let share: Double
            let value: Double
        }

        let keys: [Key]

        init(_ value: Double) { keys = [Key(share: 0, value: value)] }

        init(from start: Double, to end: Double) { keys = [Key(share: 0, value: start), Key(share: 1, value: end)] }

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let value = try? container.decode(Double.self) {
                keys = [Key(share: 0, value: value)]
                return
            }
            keys = try container.decode([[Double]].self).map { pair in
                guard pair.count == 2 else { throw decoder.problem("needs keys of a share and a value") }
                return Key(share: pair[0], value: pair[1])
            }
            try decoder.checkShares(keys.map(\.share))
        }

        func value(at share: Double) -> Double {
            guard let last = keys.last(where: { $0.share <= share }) else { return keys[0].value }
            guard let next = keys.first(where: { $0.share > share }) else { return last.value }
            return last.value + (next.value - last.value) * (share - last.share) / (next.share - last.share)
        }
    }

    enum Color: Decodable, Equatable, Sendable {
        /// A name in `palette.json`.
        case named(String)
        /// The light of whoever did it.
        case force
        /// sRGB, from 0 to 1.
        case custom(SIMD3<Double>)

        static let names = [
            "white", "bone", "corona", "bronze", "gold", "ember", "deepEmber", "ash", "slate", "void", "moon", "storm",
            "earth",
        ]

        init(from decoder: any Decoder) throws {
            let text = try decoder.singleValueContainer().decode(String.self)
            if text == "force" {
                self = .force
            } else if Self.names.contains(text) {
                self = .named(text)
            } else if text.count == 7, text.hasPrefix("#"), let number = UInt32(text.dropFirst(), radix: 16) {
                self = .custom(SIMD3(Double(number >> 16 & 255), Double(number >> 8 & 255), Double(number & 255)) / 255)
            } else {
                throw decoder.problem("“\(text)” isn't a color")
            }
        }
    }

    /// Up to four keys of a share of life, a color and a strength.
    struct Ramp: Decodable, Equatable, Sendable {
        struct Key: Decodable, Equatable, Sendable {
            let share: Double
            let color: Color
            let strength: Double

            init(share: Double, color: Color, strength: Double) {
                self.share = share
                self.color = color
                self.strength = strength
            }

            init(from decoder: any Decoder) throws {
                var parts = try decoder.unkeyedContainer()
                share = try parts.decode(Double.self)
                color = try parts.decode(Color.self)
                strength = try parts.decode(Double.self)
                guard parts.isAtEnd, strength >= 0 else {
                    throw decoder.problem("needs keys of a share, a color and a strength")
                }
            }
        }

        let keys: [Key]
        var usesForce: Bool { keys.contains { $0.color == .force } }

        init(_ color: Color) { keys = [Key(share: 0, color: color, strength: 1)] }

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let color = try? container.decode(Color.self) {
                keys = [Key(share: 0, color: color, strength: 1)]
                return
            }
            keys = try container.decode([Key].self)
            try decoder.checkShares(keys.map(\.share))
        }
    }

    enum Birth: String, Decodable, CaseIterable, Sendable { case point, disc, ring, box, sphere, line, path }

    struct Layer: Decodable, Equatable, Sendable {
        /// In the order of the numbers the shader knows them by.
        enum Shape: String, Decodable, CaseIterable, Sendable {
            case sprite, decal, column, dome, slash, beam, soul

            /// Corners of its triangles.
            var vertices: Int {
                switch self {
                case .sprite, .decal: 6
                case .beam, .soul: 48
                case .column, .slash: 144
                case .dome: 1152
                }
            }
        }

        enum Blend: String, Decodable, Sendable { case add, over }

        private enum Field: String, CodingKey {
            case shape, texture, blend, count, start, spread, loop, life, size, aspect, grow, alpha, erode, heat, color
            case from, radius, height, speed, up, inward, gravity, drag, swirl, wobble, stretch, angle, spin, arc, sweep
            case scroll, frames, tall, flare, lift, edge, `repeat`, toward, bounce, lean, open, tilt, snap, fall, run, note
        }

        let shape: Shape
        let texture: String
        let blend: Blend
        let count: Int
        let start, spread: Double
        let loop: Bool
        let life, size: Range
        let aspect: Double
        let grow, alpha, erode, heat: Curve
        let color: Ramp
        let from: Birth
        let radius, height: Double
        let speed: Range
        let up: Double
        let inward: Bool
        /// Fire that runs round the ring.
        let run: Bool
        let gravity, drag, swirl, wobble, stretch: Double
        let angle, spin: Range
        let arc, sweep: Double
        let scroll: Range
        let frames: Bool
        let tall, flare, lift, edge, `repeat`, toward, bounce, lean, open, snap, fall: Double
        let tilt: Range

        init(from decoder: any Decoder) throws {
            let fields = try decoder.fields(Field.self)
            shape = try fields.value(.shape, .sprite)
            texture = try fields.value(.texture, "glow")
            blend = try fields.value(.blend, .add)
            count = try fields.value(.count, 1)
            start = try fields.value(.start, 0)
            spread = try fields.value(.spread, 0)
            loop = try fields.value(.loop, false)
            life = try fields.value(.life, Range(1, 1))
            size = try fields.value(.size, Range(1, 1))
            aspect = try fields.value(.aspect, 1)
            grow = try fields.value(.grow, Curve(1))
            alpha = try fields.value(.alpha, Curve(1))
            erode = try fields.value(.erode, Curve(0))
            heat = try fields.value(.heat, Curve(0))
            color = try fields.value(.color, Ramp(.named("white")))
            from = try fields.value(.from, .point)
            radius = try fields.value(.radius, 0)
            height = try fields.value(.height, 0)
            speed = try fields.value(.speed, Range(0, 0))
            up = try fields.value(.up, 0)
            inward = try fields.value(.inward, false)
            run = try fields.value(.run, false)
            gravity = try fields.value(.gravity, 0)
            drag = try fields.value(.drag, 0)
            swirl = try fields.value(.swirl, 0)
            wobble = try fields.value(.wobble, 0)
            stretch = try fields.value(.stretch, 0)
            angle = try fields.value(.angle, Range(0, 0))
            spin = try fields.value(.spin, Range(0, 0))
            arc = try fields.value(.arc, 180)
            sweep = try fields.value(.sweep, shape == .slash ? 0.15 : 0)
            scroll = try fields.value(.scroll, Range(0, 0))
            frames = try fields.value(.frames, false)
            tall = try fields.value(.tall, 1)
            flare = try fields.value(.flare, 0)
            lift = try fields.value(.lift, 0)
            edge = try fields.value(.edge, 1)
            `repeat` = try fields.value(.repeat, 1)
            toward = try fields.value(.toward, 0.3)
            bounce = try fields.value(.bounce, 0)
            lean = try fields.value(.lean, 0)
            open = try fields.value(.open, 0.5)
            snap = try fields.value(.snap, 0)
            fall = try fields.value(.fall, 0.06)
            tilt = try fields.value(.tilt, Range(0, 0))
            guard (1...EffectFile.mostSprites).contains(count) else {
                throw decoder.problem("count has to be from 1 to \(EffectFile.mostSprites)")
            }
            guard start >= 0, spread >= 0, life.least > 0, life.most >= life.least else {
                throw decoder.problem("start, spread and life can't be below 0")
            }
            guard !run || from == .path else { throw decoder.problem("run only works with from path") }
        }

        /// When the last of it is gone, unless it loops.
        var end: Double { start + spread + life.most }

        /// What is left with Reduce Motion: marks on the ground and slow glows.
        var isCalm: Bool {
            shape == .decal
                || shape == .sprite && blend == .add && count <= 3 && speed == Range(0, 0) && gravity == 0 && swirl == 0
                && wobble == 0 && life.least >= 0.5
        }
    }

    struct Light: Decodable, Equatable, Sendable {
        private enum Field: String, CodingKey { case start, life, height, radius, color, power, loop, note }

        let start, life, height, radius: Double
        let color: Color
        let power: Curve
        let loop: Bool

        init(from decoder: any Decoder) throws {
            let fields = try decoder.fields(Field.self)
            start = try fields.value(.start, 0)
            life = try fields.value(.life, 1)
            height = try fields.value(.height, 0.4)
            radius = try fields.value(.radius, 3)
            color = try fields.value(.color, .force)
            power = try fields.value(.power, Curve(from: 1, to: 0))
            loop = try fields.value(.loop, false)
            guard start >= 0, life > 0, radius > 0 else { throw decoder.problem("life and radius have to be above 0") }
        }
    }

    /// Something the camera, the clock or the light around does.
    struct Move: Decodable, Equatable, Sendable {
        enum Kind: String, Decodable, Sendable { case shake, push, hold, dim }

        private enum Field: String, CodingKey { case kind, start, life, amount, radius, note }

        let kind: Kind
        let start, life, amount: Double
        /// What stays clear while the rest dims.
        let radius: Double

        init(from decoder: any Decoder) throws {
            let fields = try decoder.fields(Field.self)
            kind = try fields.decode(Kind.self, forKey: .kind)
            start = try fields.value(.start, 0)
            life = try fields.value(.life, kind == .hold ? 0.08 : 0.3)
            amount = try fields.value(.amount, 1)
            radius = try fields.value(.radius, 1.5)
            guard start >= 0, life > 0, amount >= 0 else { throw decoder.problem("life has to be above 0") }
            guard kind != .hold || life <= EffectFile.longestHold else {
                throw decoder.problem("a hold is at most \(EffectFile.longestHold) s")
            }
        }
    }

    /// Small solid pieces that fly, fall, bounce once, lie and sink.
    struct Debris: Decodable, Equatable, Sendable {
        enum Model: String, Decodable, CaseIterable, Sendable { case chunk, plate, shard, splinter }

        private enum Field: String, CodingKey {
            case model, count, start, life, speed, up, size, from, radius, spin, glow, inward, lean, note
        }

        let model: Model
        let count: Int
        let start: Double
        let life, speed: Range
        let up: Double
        let size: Range
        let from: Birth
        let radius: Double
        let spin: Range
        let glow: Double
        let inward: Bool
        let lean: Double

        init(from decoder: any Decoder) throws {
            let fields = try decoder.fields(Field.self)
            model = try fields.value(.model, .chunk)
            count = try fields.value(.count, 1)
            start = try fields.value(.start, 0)
            life = try fields.value(.life, Range(1.4, 2))
            speed = try fields.value(.speed, Range(1, 2))
            up = try fields.value(.up, 0.5)
            size = try fields.value(.size, Range(0.06, 0.12))
            from = try fields.value(.from, .point)
            radius = try fields.value(.radius, 0)
            spin = try fields.value(.spin, Range(200, 700))
            glow = try fields.value(.glow, 0)
            inward = try fields.value(.inward, false)
            lean = try fields.value(.lean, 0)
            guard (1...60).contains(count), start >= 0, life.least > 0, size.least > 0 else {
                throw decoder.problem("count has to be from 1 to 60, and life and size above 0")
            }
        }
    }

    static let mostSprites = 1_200
    static let longestHold = 0.12
    /// The board has to be readable again by then.
    static let latestReads = 1.2

    private enum Field: String, CodingKey { case length, reads, layers, lights, camera, debris, note }

    init(from decoder: any Decoder) throws {
        let fields = try decoder.fields(Field.self)
        length = try fields.decode(Double.self, forKey: .length)
        reads = try fields.value(.reads, min(Self.latestReads, length))
        layers = try fields.value(.layers, [])
        lights = try fields.value(.lights, [])
        camera = try fields.value(.camera, [])
        debris = try fields.value(.debris, [])
        guard length > 0 else { throw decoder.problem("length has to be above 0") }
        guard reads > 0, reads <= Self.latestReads else {
            throw decoder.problem("reads has to be above 0 and at most \(Self.latestReads)")
        }
        guard lights.count <= 2 else { throw decoder.problem("has more than 2 lights") }
    }
}

/// Where the pictures of shapes lie in `fx_shapes.ktx`.
nonisolated struct EffectAtlas: Decodable, Equatable, Sendable {
    struct Cell: Decodable, Equatable, Sendable {
        private enum Field: String, CodingKey { case cell, frames }

        let cell: Int
        let frames: Int

        init(cell: Int, frames: Int = 1) {
            self.cell = cell
            self.frames = frames
        }

        /// The atlas also says things that only its tools need, so unknown fields are fine here.
        init(from decoder: any Decoder) throws {
            let fields = try decoder.container(keyedBy: Field.self)
            cell = try fields.decode(Int.self, forKey: .cell)
            frames = try fields.value(.frames, 1)
            guard cell >= 0, frames >= 1, cell + frames <= 64 else { throw decoder.problem("there are 64 cells") }
        }
    }

    let cells: [String: Cell]
}

// MARK: - Strict reading

private nonisolated struct AnyKey: CodingKey {
    let stringValue: String
    var intValue: Int? { nil }

    init?(stringValue: String) { self.stringValue = stringValue }
    init?(intValue: Int) { nil }
}

private nonisolated extension Decoder {
    func problem(_ text: String) -> DecodingError {
        .dataCorrupted(DecodingError.Context(codingPath: codingPath, debugDescription: text))
    }

    /// Refuses names that aren't among the fields.
    func fields<Field: CodingKey>(_ type: Field.Type) throws -> KeyedDecodingContainer<Field> {
        for key in try container(keyedBy: AnyKey.self).allKeys where Field(stringValue: key.stringValue) == nil {
            throw problem("“\(key.stringValue)” isn't a field")
        }
        return try container(keyedBy: Field.self)
    }

    func checkShares(_ shares: [Double]) throws {
        guard (1...4).contains(shares.count), shares.allSatisfy({ (0...1).contains($0) }),
              zip(shares, shares.dropFirst()).allSatisfy({ $0 <= $1 }) else {
            throw problem("needs 1 to 4 keys that rise from 0 to 1")
        }
    }
}

private nonisolated extension KeyedDecodingContainer {
    func value<Value: Decodable>(_ key: Key, _ standard: Value) throws -> Value {
        try decodeIfPresent(Value.self, forKey: key) ?? standard
    }
}
