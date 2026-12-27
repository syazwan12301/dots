import Foundation
import Metal
import OSLog

/// A model on the GPU.
nonisolated struct UnitAsset {
    let vertices: any MTLBuffer
    let indices: any MTLBuffer
    let indexType: MTLIndexType
    let indexSize: Int
    let shape: DrawList.Shape
    /// Every bone in every frame. Nil for walls and props.
    let skin: (any MTLTexture)?
    let surface: Surface
}

/// The pictures that make up a material.
nonisolated struct Surface {
    let color: any MTLTexture
    let normal: any MTLTexture
    /// Occlusion, roughness and metalness.
    let orm: any MTLTexture
}

/// Every model and texture in the app. Where one is missing or damaged, another fighter of
/// the same side stands in, a wall or prop isn't drawn, and a picture is a plain color.
nonisolated struct UnitLibrary {
    private(set) var assets: [UnitModel: UnitAsset] = [:]
    /// The fighters that couldn't be loaded, and who is drawn in their place.
    private(set) var standIns: [UnitModel: UnitModel] = [:]
    let ground: Surface
    let mud: Surface
    /// Clouds all around, for the sky and for what shines.
    let sky: any MTLTexture
    private(set) var catalog = UnitCatalog()

    /// A lord with a model of his own. A scene has one, the map of a night has several, and
    /// a match has none.
    struct LordModel {
        let id: Int
        fileprivate let asset: UnitAsset
        fileprivate let clips: UnitClips

        init(_ id: Int, device: any MTLDevice, bundle: Bundle = .main) throws {
            guard let name = UnitModel.lord(id).fileName else { throw CocoaError(.fileNoSuchFile) }
            let loader = try Loader(device: device, bundle: bundle)
            (asset, clips) = try loader.asset(name, loader.surface(name))
            guard asset.skin != nil else { throw UnitFile.Problem.badSkin }
            self.id = id
        }

        /// Reads him off the main thread.
        @concurrent static func load(_ id: Int) async throws -> sending LordModel {
            guard let device = MTLCreateSystemDefaultDevice() else { throw NoMemory() }
            return try LordModel(id, device: device)
        }
    }

    /// The lords whose models are loaded.
    private(set) var lords: Set<Int> = []

    mutating func add(_ model: LordModel) {
        lords.insert(model.id)
        assets[.lord(model.id)] = model.asset
        catalog.clips[.lord(model.id)] = model.clips
    }

    /// Lets go of every lord who isn't needed.
    mutating func keepLords(_ kept: Set<Int>) {
        for lord in lords.subtracting(kept) {
            assets[.lord(lord)] = nil
            catalog.clips[.lord(lord)] = nil
        }
        lords.formIntersection(kept)
    }

    struct NoMemory: Error {}

    fileprivate static let logger = Logger(subsystem: "com.syazwan12301.dots", category: "assets")

    init(device: any MTLDevice, bundle: Bundle = .main) throws {
        let loader = try Loader(device: device, bundle: bundle)
        ground = loader.surface("ground")
        mud = loader.surface("mud")
        sky = loader.texture("sky") ?? loader.plainSky

        for model in UnitModel.figures {
            guard let name = model.fileName else { continue }
            add(model, name, loader, loader.surface(name))
        }
        standIns = UnitModel.standIns(among: Set(assets.keys))
        for (model, standIn) in standIns {
            assets[model] = assets[standIn]
            catalog.clips[model] = catalog.clips[standIn]
        }
        let stones = loader.surface("arch")
        let ruins = Set(loader.names(startingWith: "arch-"))
        for ruin in UnitModel.Ruin.allCases {
            guard let name = UnitModel.ruin(ruin).fileName, ruins.contains(name) else { continue }
            if add(.ruin(ruin), name, loader, stones) { catalog.ruins.insert(ruin) }
        }
        for name in loader.names(startingWith: "slab") where add(.slab(catalog.slabs), name, loader, ground) {
            catalog.slabs += 1
        }
        let lords = loader.names(startingWith: "lord-")
        catalog.lords = Set(Trial.all.map(\.id).filter { id in UnitModel.lord(id).fileName.map(lords.contains) == true })
        for name in loader.names(startingWith: "wall") where add(.wall(catalog.walls), name, loader, loader.surface(name)) {
            catalog.walls += 1
        }
        let pieces = loader.surface("debris")
        for name in loader.names(startingWith: "debris-") {
            // Such as `debris-chunk` and `debris-chunk-b`.
            guard let kind = name.split(separator: "-").dropFirst().first.flatMap({ EffectFile.Debris.Model(rawValue: String($0)) })
            else { continue }
            let count = catalog.debris[kind] ?? 0
            if add(.debris(kind, count), name, loader, pieces) { catalog.debris[kind] = count + 1 }
        }
        let props = loader.names(startingWith: "prop-")
        if !props.isEmpty {
            // All props share one set of pictures.
            let surface = loader.surface("props")
            for name in props where add(.prop(catalog.props), name, loader, surface) { catalog.props += 1 }
        }
    }

    @discardableResult
    private mutating func add(_ model: UnitModel, _ name: String, _ loader: Loader, _ surface: Surface) -> Bool {
        do {
            let (asset, clips) = try loader.asset(name, surface)
            // The shader for fighters can't do without bones.
            guard model.isFighter == (asset.skin != nil) else { throw UnitFile.Problem.badSkin }
            assets[model] = asset
            if model.isFighter { catalog.clips[model] = clips }
            return true
        } catch {
            Self.logger.error("\(name, privacy: .public) can't be drawn: \(error)")
            return false
        }
    }

    // MARK: - Reading

    fileprivate struct Loader {
        let device: any MTLDevice
        let bundle: Bundle
        /// Stand in for pictures that are missing.
        let plain: Surface
        let plainSky: any MTLTexture

        init(device: any MTLDevice, bundle: Bundle) throws {
            self.device = device
            self.bundle = bundle
            guard let color = Self.dot(SIMD4(112, 104, 96, 0), .rgba8Unorm_srgb, device),
                  let normal = Self.dot(SIMD4(128, 128, 255, 255), .rgba8Unorm, device),
                  let orm = Self.dot(SIMD4(255, 200, 0, 255), .rgba8Unorm, device),
                  let sky = Self.dot(SIMD4(37, 39, 44, 255), .rgba8Unorm, device) else { throw NoMemory() }
            plainSky = sky
            plain = Surface(color: color, normal: normal, orm: orm)
        }

        private static func dot(
            _ color: SIMD4<UInt8>, _ format: MTLPixelFormat, _ device: any MTLDevice
        ) -> (any MTLTexture)? {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: format, width: 1, height: 1, mipmapped: false)
            descriptor.usage = .shaderRead
            descriptor.storageMode = .shared
            let texture = device.makeTexture(descriptor: descriptor)
            var color = color
            texture?.replace(region: MTLRegionMake2D(0, 0, 1, 1), mipmapLevel: 0, withBytes: &color, bytesPerRow: 4)
            return texture
        }

        private func data(_ name: String, _ type: String) throws -> Data? {
            let url = bundle.url(forResource: name, withExtension: type, subdirectory: "Models")
                ?? bundle.url(forResource: name, withExtension: type)
            return try url.map { try Data(contentsOf: $0, options: .mappedIfSafe) }
        }

        /// The models whose names start like this, in alphabetical order.
        func names(startingWith start: String) -> [String] {
            let folder = bundle.urls(forResourcesWithExtension: "unit", subdirectory: "Models") ?? []
            let files = folder.isEmpty ? bundle.urls(forResourcesWithExtension: "unit", subdirectory: nil) ?? [] : folder
            return files.map { $0.deletingPathExtension().lastPathComponent }.filter { $0.hasPrefix(start) }.sorted()
        }

        func asset(_ name: String, _ surface: Surface) throws -> (UnitAsset, UnitClips) {
            guard let data = try data(name, "unit") else { throw CocoaError(.fileNoSuchFile) }
            let file = try UnitFile(data)
            guard let vertices = buffer(file.vertices), let indices = buffer(file.indices) else { throw NoMemory() }
            let asset = UnitAsset(
                vertices: vertices, indices: indices, indexType: file.hasWideIndices ? .uint32 : .uint16,
                indexSize: file.hasWideIndices ? 4 : 2, shape: DrawList.Shape(extent: file.extent, levels: file.levels), skin: try skin(of: file),
                surface: surface)
            return (asset, file.clips)
        }

        private func buffer(_ data: Data) -> (any MTLBuffer)? {
            data.withUnsafeBytes { bytes in
                guard let start = bytes.baseAddress else { return nil }
                return device.makeBuffer(bytes: start, length: bytes.count, options: .storageModeShared)
            }
        }

        private func skin(of file: UnitFile) throws -> (any MTLTexture)? {
            guard file.boneCount > 0 else { return nil }
            // More frames than fit in a texture.
            guard file.rowCount <= 16_384 else { throw UnitFile.Problem.badSkin }
            let width = file.boneCount * 3
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: .rgba16Float, width: width, height: file.rowCount, mipmapped: false)
            descriptor.usage = .shaderRead
            descriptor.storageMode = .shared
            guard let texture = device.makeTexture(descriptor: descriptor) else { throw NoMemory() }
            file.skin.withUnsafeBytes { bytes in
                guard let start = bytes.baseAddress else { return }
                texture.replace(
                    region: MTLRegionMake2D(0, 0, width, file.rowCount), mipmapLevel: 0, withBytes: start,
                    bytesPerRow: width * 8)
            }
            return texture
        }

        func surface(_ name: String) -> Surface {
            Surface(
                color: texture("\(name)_color") ?? plain.color, normal: texture("\(name)_normal") ?? plain.normal,
                orm: texture("\(name)_orm") ?? plain.orm)
        }

        func texture(_ name: String) -> (any MTLTexture)? {
            do {
                guard let data = try data(name, "ktx") else {
                    logger.error("\(name, privacy: .public) is missing")
                    return nil
                }
                return try texture(TextureFile(data))
            } catch {
                logger.error("\(name, privacy: .public) can't be used: \(error)")
                return nil
            }
        }

        private func texture(_ file: TextureFile) throws -> any MTLTexture {
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: Self.pixelFormat(of: file.format), width: file.levels[0].width,
                height: file.levels[0].height, mipmapped: false)
            descriptor.mipmapLevelCount = file.levels.count
            descriptor.usage = .shaderRead
            descriptor.storageMode = .shared
            guard let texture = device.makeTexture(descriptor: descriptor) else { throw NoMemory() }
            for (index, level) in file.levels.enumerated() {
                level.data.withUnsafeBytes { bytes in
                    guard let start = bytes.baseAddress else { return }
                    texture.replace(
                        region: MTLRegionMake2D(0, 0, level.width, level.height), mipmapLevel: index,
                        withBytes: start, bytesPerRow: level.bytesPerRow)
                }
            }
            return texture
        }

        private static func pixelFormat(of format: TextureFile.Format) -> MTLPixelFormat {
            switch format.block {
            case 1: format.isColor ? .rgba8Unorm_srgb : .rgba8Unorm
            case 4: format.isColor ? .astc_4x4_srgb : .astc_4x4_ldr
            case 5: format.isColor ? .astc_5x5_srgb : .astc_5x5_ldr
            case 6: format.isColor ? .astc_6x6_srgb : .astc_6x6_ldr
            default: format.isColor ? .astc_8x8_srgb : .astc_8x8_ldr
            }
        }
    }
}

/// The pictures and colors that effects are made of.
nonisolated struct EffectTextures {
    let library: EffectLibrary
    let shapes: any MTLTexture
    let noise: any MTLTexture
    /// The colors of every layer over its life.
    let ramps: any MTLTexture

    init(device: any MTLDevice, bundle: Bundle = .main) throws {
        let loader = try UnitLibrary.Loader(device: device, bundle: bundle)
        let (shapes, noise) = (loader.texture("fx_shapes"), loader.texture("fx_noise"))
        // Without its shapes an effect would be a heap of squares.
        let library = shapes == nil || noise == nil ? EffectLibrary() : EffectLibrary(bundle: bundle)
        self.library = library
        self.shapes = shapes ?? loader.plain.orm
        self.noise = noise ?? loader.plain.orm
        for (name, problem) in library.problems {
            UnitLibrary.logger.error("The effect \(name, privacy: .public) can't be used. \(problem, privacy: .public)")
        }
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float, width: EffectLibrary.rampWidth, height: max(1, library.rampRows), mipmapped: false)
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        guard let ramps = device.makeTexture(descriptor: descriptor) else { throw UnitLibrary.NoMemory() }
        library.ramps.withUnsafeBytes { bytes in
            guard let start = bytes.baseAddress, library.rampRows > 0 else { return }
            ramps.replace(
                region: MTLRegionMake2D(0, 0, EffectLibrary.rampWidth, library.rampRows), mipmapLevel: 0, withBytes: start,
                bytesPerRow: EffectLibrary.rampWidth * MemoryLayout<SIMD4<Float16>>.stride)
        }
        self.ramps = ramps
    }
}
