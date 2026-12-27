import Foundation

/// A model as `tools/forge/export.py` writes it. docs/DESIGN.md describes the format.
/// Checks every size, so a damaged file is refused and never read past its end.
nonisolated struct UnitFile: Sendable {
    struct Level: Decodable, Equatable, Sendable {
        let first: Int
        let count: Int
        let maxHeightInPixels: Double
    }

    /// How much room a model takes up, in any pose and turned any way.
    struct Extent: Equatable, Sendable {
        /// How tall it stands at rest.
        let height: Double
        /// A ball around it: the height of its middle, and its radius.
        let middle: Double
        let radius: Double
    }

    private struct Bounds: Decodable {
        let min: SIMD3<Double>
        let max: SIMD3<Double>
        let restMax: SIMD3<Double>?

        var extent: Extent? {
            let far = SIMD2(Swift.max(abs(min.x), abs(max.x)), Swift.max(abs(min.z), abs(max.z)))
            let half = (max.y - min.y) / 2
            let radius = ((far * far).sum() + half * half).squareRoot()
            // A slab reaches down from the ground, and not up.
            let top = restMax?.y ?? max.y
            let height = top > 0 ? top : max.y - min.y
            guard half > 0, height > 0, radius.isFinite, height.isFinite else { return nil }
            return Extent(height: height, middle: (min.y + max.y) / 2, radius: radius)
        }
    }

    private struct Header: Decodable {
        struct Clip: Decodable {
            let first: Int
            let count: Int
            let fps: Double
        }

        let vertexCount: Int
        let vertexOffset: Int
        let indexOffset: Int
        let indexSize: Int
        let lods: [Level]
        let bones: BoneCount?
        let skinOffset: Int?
        let clips: [String: Clip]?
        let bounds: Bounds
    }

    /// Either a number or a list of names.
    private struct BoneCount: Decodable {
        let count: Int

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let count = try? container.decode(Int.self) {
                self.count = count
            } else {
                count = try container.decode([String].self).count
            }
        }
    }

    enum Problem: Error { case notAUnit, truncated, badLevels, badSkin, badBounds }

    static let vertexSize = 32
    static let maxBones = 40

    let vertexCount: Int
    let vertices: Data
    let indices: Data
    let hasWideIndices: Bool
    /// From detailed to coarse.
    let levels: [Level]
    let extent: Extent
    /// 0 for walls and props.
    let boneCount: Int
    let rowCount: Int
    /// `rowCount` rows of three `float16x4` a bone.
    let skin: Data
    let clips: UnitClips

    init(_ data: Data) throws {
        let data = Data(data)
        guard data.count >= 8, data.prefix(4) == Data("UNT1".utf8) else { throw Problem.notAUnit }
        let length = (0..<4).reduce(0) { $0 | Int(data[4 + $1]) << (8 * $1) }
        guard length <= data.count - 8 else { throw Problem.truncated }
        let header = try JSONDecoder().decode(Header.self, from: data[8..<8 + length])
        let start = (8 + length + 15) / 16 * 16

        func slice(_ offset: Int, _ size: Int) throws -> Data {
            let limit = data.count
            guard offset >= 0, size >= 0, offset <= limit, size <= limit, start + offset + size <= limit else {
                throw Problem.truncated
            }
            return Data(data[start + offset..<start + offset + size])
        }

        guard header.vertexCount > 0, header.vertexCount <= data.count, header.indexSize == 2 || header.indexSize == 4
        else { throw Problem.truncated }
        let largest = data.count / header.indexSize
        let areLevelsSound = header.lods.allSatisfy {
            $0.first >= 0 && $0.count > 0 && $0.first <= largest && $0.count <= largest
        }
        guard areLevelsSound, let indexCount = header.lods.map({ $0.first + $0.count }).max() else {
            throw Problem.badLevels
        }
        guard let extent = header.bounds.extent else { throw Problem.badBounds }
        self.extent = extent
        vertexCount = header.vertexCount
        vertices = try slice(header.vertexOffset, header.vertexCount * Self.vertexSize)
        indices = try slice(header.indexOffset, indexCount * header.indexSize)
        hasWideIndices = header.indexSize == 4
        levels = header.lods

        var known: [UnitClip.Name: UnitClip] = [:]
        for (name, clip) in header.clips ?? [:] {
            guard clip.first >= 0, clip.count > 0, clip.first <= data.count, clip.count <= data.count, clip.fps > 0
            else { throw Problem.badSkin }
            if let name = UnitClip.Name(rawValue: name) {
                known[name] = UnitClip(first: clip.first, count: clip.count, fps: clip.fps)
            }
        }
        clips = UnitClips(known)
        boneCount = header.bones?.count ?? 0
        guard boneCount <= Self.maxBones else { throw Problem.badSkin }
        rowCount = (header.clips ?? [:]).values.map { $0.first + $0.count }.max() ?? 0
        if boneCount > 0 {
            guard let offset = header.skinOffset, rowCount > 0 else { throw Problem.badSkin }
            skin = try slice(offset, rowCount * boneCount * 3 * 8)
        } else {
            skin = Data()
        }
    }

    /// The coarsest level still good enough at a height on screen.
    static func level(of levels: [Level], height: Double) -> Int {
        levels.lastIndex { $0.maxHeightInPixels >= height } ?? 0
    }
}
