import Foundation

/// A texture as `tools/forge` writes it: ASTC, or four plain bytes a texel, in a KTX 1 file. Checks every
/// size, so a damaged file is refused.
nonisolated struct TextureFile: Sendable {
    struct Format: Equatable, Sendable {
        /// Texels each way in one block.
        let block: Int
        let isColor: Bool

        /// Bytes in one block.
        var size: Int { block == 1 ? 4 : 16 }
    }

    struct Level: Sendable {
        let width: Int
        let height: Int
        let bytesPerRow: Int
        let data: Data
    }

    enum Problem: Error { case notATexture, truncated }

    let format: Format
    /// Each half as wide and as high as the one before.
    let levels: [Level]

    private static let mark = Data([0xAB, 0x4B, 0x54, 0x58, 0x20, 0x31, 0x31, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A])
    /// The names OpenGL has for the formats.
    private static let formats: [Int: Format] = [
        0x8058: Format(block: 1, isColor: false),
        0x93B0: Format(block: 4, isColor: false), 0x93B2: Format(block: 5, isColor: false),
        0x93B4: Format(block: 6, isColor: false), 0x93B7: Format(block: 8, isColor: false),
        0x93D0: Format(block: 4, isColor: true), 0x93D2: Format(block: 5, isColor: true),
        0x93D4: Format(block: 6, isColor: true), 0x93D7: Format(block: 8, isColor: true),
    ]

    init(_ file: Data) throws {
        let file = Data(file)
        guard file.count >= 64, file.prefix(12) == Self.mark else { throw Problem.notATexture }
        func number(_ offset: Int) -> Int { (0..<4).reduce(0) { $0 | Int(file[offset + $1]) << (8 * $1) } }

        let (width, height, count) = (number(36), number(40), number(56))
        guard number(12) == 0x0403_0201, let format = Self.formats[number(28)], number(44) <= 1, number(48) <= 1,
              number(52) == 1, (1...16_384).contains(width), (1...16_384).contains(height), (1...15).contains(count),
              max(width, height) >> (count - 1) >= 1
        else { throw Problem.notATexture }

        var offset = 64 + number(60)
        var levels: [Level] = []
        for index in 0..<count {
            let (width, height) = (max(1, width >> index), max(1, height >> index))
            let bytesPerRow = (width + format.block - 1) / format.block * format.size
            let size = (height + format.block - 1) / format.block * bytesPerRow
            guard offset + 4 <= file.count, number(offset) == size, offset + 4 + size <= file.count else {
                throw Problem.truncated
            }
            let data = Data(file[offset + 4..<offset + 4 + size])
            levels.append(Level(width: width, height: height, bytesPerRow: bytesPerRow, data: data))
            offset += 4 + size
        }
        self.format = format
        self.levels = levels
    }
}
