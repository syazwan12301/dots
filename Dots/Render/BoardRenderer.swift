import CoreGraphics
import Metal
import MetalKit
import OSLog
import Synchronization

#if canImport(MetalFX) && !targetEnvironment(simulator)
import MetalFX
#endif

/// Draws a `BoardStage` with Metal: shadows, then the field in one pass, bloom and finish.
final class BoardRenderer: NSObject, MTKViewDelegate {
    /// One more than the frames in flight, so nothing is written while the GPU reads it.
    private static let slotCount = 3

    private let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let stage: BoardStage
    private var resources: BoardResources?
    /// The lords being loaded.
    private var lordsOnTheWay: Set<Int> = []
    /// Those that couldn't be loaded. No use trying in every frame.
    private var damagedLords: Set<Int> = []
    /// For the last few resolutions, the current one last. Making them takes long enough
    /// to drop a frame.
    private var textures: [FrameTextures] = []
    private let shadows: ShadowMaps
    /// What each frame brings along, one for each the GPU may still be reading.
    private var slots: [FrameSlot] = []
    /// Saves a lot of memory, but fails when a frame has too much geometry.
    private var usesTileMemory = true
    private var frame = 0
    private var frameRate = 60
    private let log = FrameLog()
    private var governor = RenderGovernor()

    /// Frames handed to the GPU so far.
    var frameCount: Int { frame }

    /// Nil when the device can't draw the board. The view then stays dark.
    init?(stage: BoardStage, device: any MTLDevice) {
        guard let queue = device.makeCommandQueue(), let shadows = ShadowMaps(device: device) else { return nil }
        self.shadows = shadows
        self.stage = stage
        self.device = device
        self.queue = queue
        super.init()
        for _ in 0..<Self.slotCount {
            guard let slot = FrameSlot(device: device) else { return nil }
            slots.append(slot)
        }
        if let ready = BoardResources.shared {
            use(ready)
        } else {
            // This takes a while, so the interface doesn't wait.
            Task { [weak self] in
                do {
                    let built = try await BoardResources.build()
                    BoardResources.shared = built
                    self?.use(built)
                } catch {
                    Self.logger.error("The board can't be drawn: \(error)")
                }
            }
        }
    }

    private func use(_ resources: BoardResources) {
        self.resources = resources
        stage.catalog = resources.library.catalog
        stage.effects = resources.effects.library
    }

    /// Keeps the models of the lords on stage, and of nobody else.
    private func prepareLords() {
        let wanted = stage.lordsToLoad
        guard let library = resources?.library else { return }
        if !library.lords.isSubset(of: wanted) {
            resources?.library.keepLords(wanted)
            catalogChanged()
        }
        for id in wanted.subtracting(library.lords).subtracting(lordsOnTheWay).subtracting(damagedLords) {
            lordsOnTheWay.insert(id)
            Task { [weak self] in
                do {
                    let model = try await UnitLibrary.LordModel.load(id)
                    // By now it may be someone else's turn.
                    if let self, stage.lordsToLoad.contains(id) {
                        resources?.library.add(model)
                        catalogChanged()
                    }
                } catch {
                    Self.logger.error("Lord \(id) can't be drawn: \(error)")
                    self?.damagedLords.insert(id)
                }
                self?.lordsOnTheWay.remove(id)
            }
        }
    }

    private func catalogChanged() {
        if let resources { stage.catalog = resources.library.catalog }
    }

    private static let logger = Logger(subsystem: "com.syazwan12301.dots", category: "render")

    // MARK: - Pace

    /// Frames per second worth asking for right now.
    func frameRate(quietTime: Double, display: Int) -> Int {
        frameRate = governor.frameRate(quietTime: quietTime, display: display)
        return frameRate
    }

    func setSavingPower(_ isSavingPower: Bool) {
        governor.isSavingPower = isSavingPower
    }

    /// Takes in how the last frames went.
    func adapt(frameRate: Int, display: Int) {
        for time in log.takeTimes() {
            governor.record(gpuTime: time, frameRate: frameRate, display: display)
        }
    }

    func frameRateChanged() {
        governor.forget()
    }

    // MARK: - Drawing

    /// Whether everything needed for the first frame is there.
    var isReady: Bool { resources != nil }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let width = Int(view.drawableSize.width)
        let height = Int(view.drawableSize.height)
        if log.takeOverflow() {
            usesTileMemory = false
            textures = []
        }
        prepareLords()
        guard let resources, width > 0, height > 0,
              let textures = textures(width: width, height: height, scale: governor.level.scale),
              // Skip a frame rather than hold up the interface when the GPU is behind.
              log.begin() else { return }
        let slot = slots[frame % slots.count]
        guard let commands = queue.makeCommandBuffer(),
              let work = FrameWork(
                  stage: stage, resources: resources, textures: textures, shadows: shadows, slot: slot,
                  quality: governor.level.quality, seed: Float(frame % 1_024) / 1_024)
        else { return log.cancel() }
        frame += 1
        let log = log
        commands.addCompletedHandler { @Sendable commands in
            log.end(commands)
        }
        work.encodeScene(into: commands)

        // The drawable comes last, so it is held only for the short final pass.
        if let target = view.currentRenderPassDescriptor, let drawable = view.currentDrawable {
            work.encodeFinish(into: commands, target: target, pipeline: resources.pipelines.finish)
            #if targetEnvironment(simulator)
            commands.present(drawable)
            #else
            if frameRate == 60 {
                // Keeps the gaps even on a display that could show frames sooner.
                commands.present(drawable, afterMinimumDuration: 1 / 60)
            } else {
                commands.present(drawable)
            }
            #endif
        }
        commands.commit()
    }

    private func textures(width: Int, height: Int, scale: Double) -> FrameTextures? {
        textures.removeAll { $0.width != width || $0.height != height }
        if let index = textures.firstIndex(where: { $0.scale == scale }) {
            textures.append(textures.remove(at: index))
        } else if let new = FrameTextures(device: device, width: width, height: height, scale: scale, upscales: true, usesTileMemory: usesTileMemory) {
            if textures.count == 3 { textures.removeFirst() }
            textures.append(new)
        } else {
            return nil
        }
        return textures.last
    }

    // MARK: - Pictures

    /// Draws the stage as it is now into a picture. For sharing, and for tests, which
    /// can't take a snapshot of a Metal view. Waits for the GPU. Throws what went wrong.
    static func image(of stage: BoardStage, width: Int, height: Int, quality: Int = 2) throws -> CGImage {
        /// Says what is missing, or a failure would be hard to find on another computer.
        func need<Value>(_ value: Value?, _ name: String) throws -> Value {
            guard let value else { throw PictureProblem.missing(name) }
            return value
        }
        guard width > 0, height > 0 else { throw PictureProblem.missing("a size") }
        let device = try need(MTLCreateSystemDefaultDevice(), "a Metal device")
        var resources = try BoardResources.shared ?? BoardResources(device: device)
        stage.catalog = resources.library.catalog
        let lords = stage.lordsToLoad
        resources.library.keepLords(lords)
        for lord in lords.subtracting(resources.library.lords) {
            resources.library.add(try UnitLibrary.LordModel(lord, device: device))
        }
        stage.catalog = resources.library.catalog
        BoardResources.shared = resources
        stage.effects = resources.effects.library
        let commands = try need(device.makeCommandQueue()?.makeCommandBuffer(), "a command buffer")
        let slot = try need(FrameSlot(device: device), "the maps")
        let shadows = try need(ShadowMaps(device: device), "a shadow map")
        let textures = try need(
            FrameTextures(
                device: device, width: width, height: height, scale: 1, upscales: false, usesTileMemory: false),
            "the textures to draw into")
        let picture = try need(
            device.makeTexture(descriptor: .target(.bgra8Unorm, width: width, height: height)), "the picture")
        let work = try need(
            FrameWork(
                stage: stage, resources: resources, textures: textures, shadows: shadows, slot: slot,
                quality: quality, seed: 0.5),
            "the frame's buffers")
        work.encodeScene(into: commands)
        let target = MTLRenderPassDescriptor()
        target.colorAttachments[0].texture = picture
        target.colorAttachments[0].loadAction = .dontCare
        target.colorAttachments[0].storeAction = .store
        work.encodeFinish(into: commands, target: target, pipeline: resources.pipelines.finishPicture)

        // Private textures can't be read directly on every device, but buffers can.
        let rowBytes = (width * 4 + 255) / 256 * 256
        let buffer = try need(
            device.makeBuffer(length: rowBytes * height, options: .storageModeShared), "a buffer to read from")
        let copy = try need(commands.makeBlitCommandEncoder(), "a blit encoder")
        copy.copy(
            from: picture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: width, height: height, depth: 1), to: buffer,
            destinationOffset: 0, destinationBytesPerRow: rowBytes, destinationBytesPerImage: rowBytes * height)
        copy.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        guard commands.status == .completed else {
            throw PictureProblem.failed(String(describing: commands.error))
        }

        let data = Data(bytes: buffer.contents(), count: rowBytes * height)
        let provider = try need(CGDataProvider(data: data as CFData), "a data provider")
        let space = try need(CGColorSpace(name: CGColorSpace.sRGB), "a color space")
        let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        let image = CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider, decode: nil,
            shouldInterpolate: true, intent: .defaultIntent)
        return try need(image, "an image")
    }

    enum PictureProblem: Error {
        case missing(String)
        case failed(String)
    }
}

/// Counts the frames the GPU is working on and how long they took. The GPU reports from
/// its own thread.
private nonisolated final class FrameLog: Sendable {
    private struct State {
        var inFlight = 0
        var times: [Double] = []
        var hasOverflowed = false
    }

    private static let logger = Logger(subsystem: "com.syazwan12301.dots", category: "render")

    private let state = Mutex(State())

    /// Whether there is room for one more frame. If so, it counts as started.
    func begin() -> Bool {
        state.withLock { state in
            // With three, waiting for the next drawable could hold up the interface.
            guard state.inFlight < 2 else { return false }
            state.inFlight += 1
            return true
        }
    }

    func cancel() {
        state.withLock { $0.inFlight -= 1 }
    }

    func end(_ commands: any MTLCommandBuffer) {
        let time = commands.gpuEndTime - commands.gpuStartTime
        let error = commands.error
        if let error { Self.logger.error("A frame failed: \(error)") }
        let hasOverflowed = (error as? MTLCommandBufferError)?.code == .memoryless
        state.withLock { state in
            state.inFlight -= 1
            if hasOverflowed { state.hasOverflowed = true }
            // A failed frame says nothing about how fast the GPU is.
            if error == nil, state.times.count < 16 { state.times.append(time) }
        }
    }

    /// Whether a frame needed more than tile memory can hold since the last time asked.
    func takeOverflow() -> Bool {
        state.withLock { state in
            defer { state.hasOverflowed = false }
            return state.hasOverflowed
        }
    }

    func takeTimes() -> [Double] {
        state.withLock { state in
            let times = state.times
            state.times = []
            return times
        }
    }
}

// MARK: - Pipelines

/// Everything that stays the same from frame to frame.
nonisolated struct BoardResources {
    let pipelines: BoardPipelines
    var library: UnitLibrary
    let effects: EffectTextures

    /// Kept, because every renderer uses the same ones.
    @MainActor static var shared: BoardResources?

    init(device: any MTLDevice) throws {
        pipelines = try BoardPipelines(device: device)
        library = try UnitLibrary(device: device)
        effects = try EffectTextures(device: device)
    }

    /// Loads them off the main thread.
    @concurrent static func build() async throws -> sending BoardResources {
        guard let device = MTLCreateSystemDefaultDevice() else { throw BoardPipelines.Unavailable(what: "a Metal device") }
        return try BoardResources(device: device)
    }
}

nonisolated struct BoardPipelines {
    /// A pipeline for fighters, and one for walls and props, which have no bones.
    struct Pair {
        let fighter: any MTLRenderPipelineState
        let prop: any MTLRenderPipelineState

        func pipeline(for model: UnitModel) -> any MTLRenderPipelineState { model.isFighter ? fighter : prop }
    }

    let whole: Pair
    let fading: Pair
    let wholeShadow: Pair
    let fadingShadow: Pair
    let ground: any MTLRenderPipelineState
    let slab: any MTLRenderPipelineState
    let sky: any MTLRenderPipelineState
    let spectre: any MTLRenderPipelineState
    let spark: any MTLRenderPipelineState
    /// Covers and adds light at once.
    let effect: any MTLRenderPipelineState
    let prefilter: any MTLRenderPipelineState
    let down: any MTLRenderPipelineState
    let up: any MTLRenderPipelineState
    let finish: any MTLRenderPipelineState
    let finishPicture: any MTLRenderPipelineState
    /// Hides what is behind, and what is only drawn if nothing is in front.
    let solid: any MTLDepthStencilState
    let seeThrough: any MTLDepthStencilState

    struct Unavailable: Error {
        let what: String
    }

    static let sceneFormat = MTLPixelFormat.rgba16Float
    static let depthFormat = MTLPixelFormat.depth32Float
    /// Can be read smoothly on every device, unlike 32 bits.
    static let shadowFormat = MTLPixelFormat.depth16Unorm
    static let bloomFormat = MTLPixelFormat.rg11b10Float
    static let samples = 4
    /// How the screen stores colors. Ten bits keep dark gradients free of bands, but the
    /// simulator can't show them.
    #if targetEnvironment(simulator)
    static let screenFormat = MTLPixelFormat.bgra8Unorm
    #else
    static let screenFormat = MTLPixelFormat.bgr10a2Unorm
    #endif

    private enum Blending { case none, add, over }

    init(device: any MTLDevice) throws {
        guard let library = device.makeDefaultLibrary() else { throw Unavailable(what: "the shaders") }

        func function(_ name: String) throws -> any MTLFunction {
            guard let function = library.makeFunction(name: name) else { throw Unavailable(what: name) }
            return function
        }

        func pipeline(
            _ vertex: String, _ fragment: String?, color format: MTLPixelFormat?, depth: MTLPixelFormat? = nil,
            samples: Int = 1, blending: Blending = .none, vertices: MTLVertexDescriptor? = nil
        ) throws -> any MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = fragment ?? vertex
            descriptor.vertexFunction = try function(vertex)
            if let fragment { descriptor.fragmentFunction = try function(fragment) }
            descriptor.vertexDescriptor = vertices
            descriptor.rasterSampleCount = samples
            if let depth { descriptor.depthAttachmentPixelFormat = depth }
            if let format, let color = descriptor.colorAttachments[0] {
                color.pixelFormat = format
                if blending != .none {
                    color.isBlendingEnabled = true
                    color.sourceRGBBlendFactor = .one
                    color.sourceAlphaBlendFactor = .one
                    color.destinationRGBBlendFactor = blending == .add ? .one : .oneMinusSourceAlpha
                    color.destinationAlphaBlendFactor = blending == .add ? .one : .oneMinusSourceAlpha
                }
            }
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }

        /// Draws in the pass that holds the whole field.
        func scene(
            _ vertex: String, _ fragment: String, blending: Blending = .none, vertices: MTLVertexDescriptor? = nil
        ) throws -> any MTLRenderPipelineState {
            try pipeline(
                vertex, fragment, color: Self.sceneFormat, depth: Self.depthFormat, samples: Self.samples,
                blending: blending, vertices: vertices)
        }

        func picture(_ name: String, _ format: MTLPixelFormat, adds: Bool = false) throws -> any MTLRenderPipelineState {
            try pipeline("frameVertex", name, color: format, blending: adds ? .add : .none)
        }

        func shadow(_ vertex: String, _ fragment: String? = nil) throws -> any MTLRenderPipelineState {
            try pipeline(vertex, fragment, color: nil, depth: Self.shadowFormat, vertices: Self.vertices)
        }

        whole = Pair(
            fighter: try scene("unitVertex", "unitFragment", vertices: Self.vertices),
            prop: try scene("propVertex", "propFragment", vertices: Self.vertices))
        fading = Pair(
            fighter: try scene("unitVertex", "fadingUnitFragment", vertices: Self.vertices),
            prop: try scene("propVertex", "fadingPropFragment", vertices: Self.vertices))
        wholeShadow = Pair(fighter: try shadow("unitShadowVertex"), prop: try shadow("propShadowVertex"))
        fadingShadow = Pair(
            fighter: try shadow("fadingUnitShadowVertex", "fadingShadowFragment"),
            prop: try shadow("fadingPropShadowVertex", "fadingShadowFragment"))
        // Ice and chipped edges let through what is below.
        ground = try scene("groundVertex", "groundFragment", blending: .over)
        slab = try scene("slabVertex", "slabFragment", vertices: Self.vertices)
        sky = try scene("frameVertex", "skyFragment")
        spectre = try scene("unitVertex", "spectreFragment", blending: .over, vertices: Self.vertices)
        spark = try scene("sparkVertex", "sparkFragment", blending: .over)
        effect = try scene("fxVertex", "fxFragment", blending: .over)
        prefilter = try picture("prefilterFragment", Self.bloomFormat)
        down = try picture("downFragment", Self.bloomFormat)
        up = try picture("upFragment", Self.bloomFormat, adds: true)
        finish = try picture("finishFragment", Self.screenFormat)
        finishPicture = try picture("finishFragment", .bgra8Unorm)

        let depth = MTLDepthStencilDescriptor()
        depth.depthCompareFunction = .lessEqual
        depth.isDepthWriteEnabled = true
        guard let solid = device.makeDepthStencilState(descriptor: depth) else { throw Unavailable(what: "a depth state") }
        depth.isDepthWriteEnabled = false
        guard let seeThrough = device.makeDepthStencilState(descriptor: depth) else { throw Unavailable(what: "a depth state") }
        self.solid = solid
        self.seeThrough = seeThrough
    }

    /// How `UnitVertex` lies in a `.unit` file.
    private static var vertices: MTLVertexDescriptor {
        let descriptor = MTLVertexDescriptor()
        let attributes: [(format: MTLVertexFormat, offset: Int)] = [
            (.float3, 0), (.short2Normalized, 12), (.short2Normalized, 16), (.half2, 20), (.uchar4, 24),
            (.uchar4Normalized, 28),
        ]
        for (index, attribute) in attributes.enumerated() {
            descriptor.attributes[index].format = attribute.format
            descriptor.attributes[index].offset = attribute.offset
            descriptor.attributes[index].bufferIndex = 0
        }
        descriptor.layouts[0].stride = UnitFile.vertexSize
        return descriptor
    }
}

// MARK: - Textures

private extension MTLTextureDescriptor {
    /// Four samples a pixel that only live while a pass runs, so tile memory can do.
    static func samples(
        _ format: MTLPixelFormat, width: Int, height: Int, usesTileMemory: Bool
    ) -> MTLTextureDescriptor {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: format, width: width, height: height, mipmapped: false)
        descriptor.textureType = .type2DMultisample
        descriptor.sampleCount = BoardPipelines.samples
        descriptor.usage = .renderTarget
        #if targetEnvironment(simulator)
        descriptor.storageMode = .private
        #else
        descriptor.storageMode = usesTileMemory ? .memoryless : .private
        #endif
        return descriptor
    }

    /// A texture the GPU draws into and then reads.
    static func target(
        _ format: MTLPixelFormat, width: Int, height: Int, usage: MTLTextureUsage = []
    ) -> MTLTextureDescriptor {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: format, width: max(1, width), height: max(1, height), mipmapped: false)
        descriptor.usage = usage.union([.renderTarget, .shaderRead])
        descriptor.storageMode = .private
        return descriptor
    }
}

/// What the interface writes for one frame and the GPU reads.
private final class FrameSlot {
    let maps: MapTextures
    /// The numbers of every layer of the effects, and the points some of them follow.
    let layers: any MTLBuffer
    let paths: any MTLTexture
    private let device: any MTLDevice
    private var instances: (any MTLBuffer)?

    init?(device: any MTLDevice) {
        let points = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba32Float, width: Self.pathWidth, height: EffectPlayer.mostPathPoints / Self.pathWidth,
            mipmapped: false)
        points.usage = .shaderRead
        points.storageMode = .shared
        guard let maps = MapTextures(device: device), let paths = device.makeTexture(descriptor: points),
              let layers = device.makeBuffer(
                  length: EffectPlayer.mostLayers * MemoryLayout<FxLayer>.stride, options: .storageModeShared)
        else { return nil }
        self.maps = maps
        self.paths = paths
        self.layers = layers
        self.device = device
    }

    private static let pathWidth = 256

    /// Copies what the effects need for one frame.
    func update(from frame: EffectPlayer.Frame) {
        frame.numbers.withUnsafeBytes { bytes in
            if let start = bytes.baseAddress, bytes.count <= layers.length {
                layers.contents().copyMemory(from: start, byteCount: bytes.count)
            }
        }
        frame.path.withUnsafeBytes { bytes in
            guard let start = bytes.baseAddress else { return }
            let texel = MemoryLayout<SIMD4<Float>>.stride
            let rowBytes = Self.pathWidth * texel
            var offset = 0
            while offset < bytes.count {
                let count = min(rowBytes, bytes.count - offset)
                paths.replace(
                    region: MTLRegionMake2D(0, offset / rowBytes, count / texel, 1), mipmapLevel: 0,
                    withBytes: start + offset, bytesPerRow: rowBytes)
                offset += count
            }
        }
    }

    /// Copies the instances into a buffer that is big enough.
    func buffer(for list: DrawList) -> (any MTLBuffer)? {
        let size = max(1, list.instances.count) * MemoryLayout<UnitInstance>.stride
        if instances.map({ $0.length < size }) ?? true {
            instances = device.makeBuffer(length: max(size * 2, 65_536), options: .storageModeShared)
        }
        guard let instances else { return nil }
        list.instances.withUnsafeBytes { bytes in
            if let start = bytes.baseAddress {
                instances.contents().copyMemory(from: start, byteCount: bytes.count)
            }
        }
        return instances
    }
}

/// The GPU's copy of `BoardMaps`.
private final class MapTextures {
    let cellA: any MTLTexture
    let cellB: any MTLTexture
    let ground: any MTLTexture
    let links: any MTLTexture
    let marks: any MTLTexture
    /// The state of the maps this holds.
    private var revision = 0

    init?(device: any MTLDevice) {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float, width: BoardMaps.side, height: BoardMaps.side, mipmapped: false)
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        guard let cellA = device.makeTexture(descriptor: descriptor),
              let cellB = device.makeTexture(descriptor: descriptor),
              let ground = device.makeTexture(descriptor: descriptor),
              let links = device.makeTexture(descriptor: descriptor),
              let marks = device.makeTexture(descriptor: descriptor) else { return nil }
        self.cellA = cellA
        self.cellB = cellB
        self.ground = ground
        self.links = links
        self.marks = marks
    }

    /// Copies the rows that changed since this was last updated.
    func update(from maps: BoardMaps) {
        guard maps.revision != revision else { return }
        copy(maps.cellA, to: cellA, rows: maps.cellRows)
        copy(maps.cellB, to: cellB, rows: maps.cellRows)
        copy(maps.ground, to: ground, rows: maps.groundRows)
        copy(maps.links, to: links, rows: maps.linkRows)
        copy(maps.marks, to: marks, rows: maps.markRows)
        revision = maps.revision
    }

    private func copy(_ texels: [BoardMaps.Texel], to texture: any MTLTexture, rows: [Int]) {
        let side = BoardMaps.side
        let rowBytes = side * MemoryLayout<BoardMaps.Texel>.stride
        texels.withUnsafeBytes { bytes in
            guard let start = bytes.baseAddress else { return }
            var row = 0
            while row < side {
                guard rows[row] > revision else {
                    row += 1
                    continue
                }
                var end = row + 1
                while end < side, rows[end] > revision { end += 1 }
                texture.replace(
                    region: MTLRegionMake2D(0, row, side, end - row), mipmapLevel: 0,
                    withBytes: start + row * rowBytes, bytesPerRow: rowBytes)
                row = end
            }
        }
    }
}

/// What the sun sees, coarse for low quality and fine for the rest.
private final class ShadowMaps {
    /// Bound while the shadows themselves are drawn, when none can be read yet.
    let none: any MTLTexture
    private let device: any MTLDevice
    private var maps: [Int: any MTLTexture] = [:]

    init?(device: any MTLDevice) {
        guard let none = device.makeTexture(descriptor: .target(BoardPipelines.shadowFormat, width: 1, height: 1))
        else { return nil }
        self.none = none
        self.device = device
    }

    func map(quality: Int) -> (any MTLTexture)? {
        let side = quality == 0 ? 1_024 : 2_048
        if maps[side] == nil {
            maps[side] = device.makeTexture(descriptor: .target(BoardPipelines.shadowFormat, width: side, height: side))
        }
        return maps[side]
    }
}

/// What a frame is drawn into on its way to the screen.
private final class FrameTextures {
    let width: Int
    let height: Int
    let scale: Double
    let sceneWidth: Int
    let sceneHeight: Int
    let scene: any MTLTexture
    let samples: any MTLTexture
    let depth: any MTLTexture
    /// From half the screen's size down to a thirty-second.
    let bloom: [any MTLTexture]
    let upscaler: Upscaler?

    /// The scene at the best size there is.
    var sharpest: any MTLTexture { upscaler?.output ?? scene }

    init?(device: any MTLDevice, width: Int, height: Int, scale: Double, upscales: Bool, usesTileMemory: Bool) {
        self.width = width
        self.height = height
        self.scale = scale
        sceneWidth = max(1, Int((Double(width) * scale).rounded()))
        sceneHeight = max(1, Int((Double(height) * scale).rounded()))
        upscaler = upscales && scale < 1
            ? Upscaler(device: device, from: (sceneWidth, sceneHeight), to: (width, height)) : nil
        guard let scene = device.makeTexture(descriptor: .target(
            BoardPipelines.sceneFormat, width: sceneWidth, height: sceneHeight,
            usage: upscaler?.inputUsage ?? [])),
              let samples = device.makeTexture(descriptor: .samples(
                  BoardPipelines.sceneFormat, width: sceneWidth, height: sceneHeight, usesTileMemory: usesTileMemory)),
              let depth = device.makeTexture(descriptor: .samples(
                  BoardPipelines.depthFormat, width: sceneWidth, height: sceneHeight, usesTileMemory: usesTileMemory))
        else { return nil }
        self.scene = scene
        self.samples = samples
        self.depth = depth
        // Sized by the screen and not by the scene, so the glow stays as wide when the
        // resolution changes.
        let bloom = (1...5).compactMap { level in
            device.makeTexture(descriptor: .target(
                BoardPipelines.bloomFormat, width: width >> level, height: height >> level))
        }
        guard bloom.count == 5 else { return nil }
        self.bloom = bloom
    }

    func fits(width: Int, height: Int, scale: Double) -> Bool {
        width == self.width && height == self.height && scale == self.scale
    }
}

/// Enlarges the scene to the screen's size with MetalFX, where there is one.
private struct Upscaler {
    let output: any MTLTexture
    let inputUsage: MTLTextureUsage

    #if canImport(MetalFX) && !targetEnvironment(simulator)
    private let scaler: any MTLFXSpatialScaler

    init?(device: any MTLDevice, from input: (width: Int, height: Int), to size: (width: Int, height: Int)) {
        guard MTLFXSpatialScalerDescriptor.supportsDevice(device) else { return nil }
        let descriptor = MTLFXSpatialScalerDescriptor()
        descriptor.inputWidth = input.width
        descriptor.inputHeight = input.height
        descriptor.outputWidth = size.width
        descriptor.outputHeight = size.height
        descriptor.colorTextureFormat = BoardPipelines.sceneFormat
        descriptor.outputTextureFormat = BoardPipelines.sceneFormat
        descriptor.colorProcessingMode = .hdr
        guard let scaler = descriptor.makeSpatialScaler(device: device),
              let output = device.makeTexture(descriptor: .target(
                  BoardPipelines.sceneFormat, width: size.width, height: size.height,
                  usage: scaler.outputTextureUsage)) else { return nil }
        self.scaler = scaler
        self.output = output
        inputUsage = scaler.colorTextureUsage
    }

    func encode(_ scene: any MTLTexture, into commands: any MTLCommandBuffer) {
        scaler.colorTexture = scene
        scaler.outputTexture = output
        scaler.encode(commandBuffer: commands)
    }
    #else
    init?(device: any MTLDevice, from input: (width: Int, height: Int), to size: (width: Int, height: Int)) {
        return nil
    }

    func encode(_ scene: any MTLTexture, into commands: any MTLCommandBuffer) {}
    #endif
}

// MARK: - Passes

/// The same memory layout as `FinishUniforms` in Shaders.metal.
private struct FinishUniforms {
    var lens: SIMD4<Float>
    var time: SIMD4<Float>
    var access: SIMD4<Float>
    var fade: SIMD4<Float>
}

/// Puts one frame's passes into a command buffer.
private struct FrameWork {
    private let pipelines: BoardPipelines
    private let library: UnitLibrary
    private let textures: FrameTextures
    private let shadow: any MTLTexture
    private let noShadow: any MTLTexture
    private let maps: MapTextures
    private let effects: EffectTextures
    private let slot: FrameSlot
    private let draws: [EffectPlayer.Frame.Draw]
    private let list: DrawList
    private let instances: any MTLBuffer
    private let uniforms: BoardUniforms
    private let darkness: Float
    private let rest: Float
    private let sparks: Int

    /// Takes in the stage as it is now. Nil when memory runs out.
    init?(
        stage: BoardStage, resources: BoardResources, textures: FrameTextures, shadows: ShadowMaps, slot: FrameSlot,
        quality: Int, seed: Float
    ) {
        guard let shadow = shadows.map(quality: quality) else { return nil }
        let list = DrawList(
            stage.units(), sight: stage.sight, steadySight: stage.steadySight, shadow: stage.shadow(texels: shadow.width),
            renderHeight: Double(textures.sceneHeight)
        ) { resources.library.assets[$0]?.shape }
        guard let instances = slot.buffer(for: list) else { return nil }
        slot.maps.update(from: stage.maps)
        let frame = stage.effects(quality: quality)
        slot.update(from: frame)
        effects = resources.effects
        self.slot = slot
        draws = frame.draws
        pipelines = resources.pipelines
        library = resources.library
        self.textures = textures
        self.shadow = shadow
        noShadow = shadows.none
        maps = slot.maps
        self.list = list
        self.instances = instances
        uniforms = stage.uniforms(
            width: textures.sceneWidth, height: textures.sceneHeight, quality: quality, seed: seed,
            shadowTexels: shadow.width)
        darkness = Float(stage.darkness)
        rest = Float(stage.rest)
        sparks = [400, 900, 1_400][min(max(quality, 0), 2)]
    }

    /// Everything up to the glow.
    func encodeScene(into commands: any MTLCommandBuffer) {
        encodeShadows(into: commands)
        encodeField(into: commands)
        textures.upscaler?.encode(textures.scene, into: commands)

        let bloom = textures.bloom
        draw(pipelines.prefilter, reading: [textures.sharpest], into: bloom[0], commands)
        for level in 1..<bloom.count {
            draw(pipelines.down, reading: [bloom[level - 1]], into: bloom[level], commands)
        }
        for level in (1..<bloom.count).reversed() {
            draw(pipelines.up, reading: [bloom[level]], into: bloom[level - 1], adds: true, commands)
        }
    }

    private func encodeShadows(into commands: any MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = shadow
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .store
        pass.depthAttachment.clearDepth = 1
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.label = "Shadows"
        encoder.setDepthStencilState(pipelines.solid)
        bindWorld(to: encoder, shadow: noShadow)
        draw(list.wholeShadows, with: pipelines.wholeShadow, encoder)
        draw(list.fadingShadows, with: pipelines.fadingShadow, encoder)
        encoder.endEncoding()
    }

    private func encodeField(into commands: any MTLCommandBuffer) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = textures.samples
        pass.colorAttachments[0].resolveTexture = textures.scene
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        pass.depthAttachment.texture = textures.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.label = "Field"
        bindWorld(to: encoder, shadow: shadow)

        // Near things first. The sky comes before the ground, which is blended over it at its
        // edges, and wherever it is ice.
        encoder.setDepthStencilState(pipelines.solid)
        encoder.setFrontFacing(.counterClockwise)
        encoder.setCullMode(.back)
        draw(list.whole, with: pipelines.whole, encoder, showsSurface: true)
        draw(list.fading, with: pipelines.fading, encoder, showsSurface: true)
        if !list.mirrored.isEmpty {
            encoder.setFrontFacing(.clockwise)
            draw(list.mirrored, with: pipelines.whole, encoder, showsSurface: true)
            encoder.setFrontFacing(.counterClockwise)
        }
        // Everything made of ground reads the same pictures.
        bind(library.ground, to: encoder, at: 4)
        bind(library.mud, to: encoder, at: 7)
        encoder.setFragmentTexture(maps.links, index: 11)
        encoder.setFragmentTexture(maps.marks, index: 12)
        draw(list.slabs, with: BoardPipelines.Pair(fighter: pipelines.slab, prop: pipelines.slab), encoder)
        encoder.setCullMode(.none)
        encoder.setDepthStencilState(pipelines.seeThrough)
        encoder.setRenderPipelineState(pipelines.sky)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.setDepthStencilState(pipelines.solid)
        encoder.setRenderPipelineState(pipelines.ground)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6)
        encoder.setDepthStencilState(pipelines.seeThrough)

        // Light on top of it all. Spectres are as deep as the stone they stand in.
        encoder.setDepthBias(-1, slopeScale: -1, clamp: 0)
        draw(list.spectres, with: BoardPipelines.Pair(fighter: pipelines.spectre, prop: pipelines.spectre), encoder)
        encoder.setDepthBias(0, slopeScale: 0, clamp: 0)
        encoder.setRenderPipelineState(pipelines.spark)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 6, instanceCount: sparks)
        drawEffects(encoder)
        encoder.endEncoding()
    }

    /// Smoke and other dark things first, then all that shines.
    private func drawEffects(_ encoder: any MTLRenderCommandEncoder) {
        guard !draws.isEmpty else { return }
        encoder.setRenderPipelineState(pipelines.effect)
        for (index, texture) in [effects.shapes, effects.noise, effects.ramps, slot.paths].enumerated() {
            encoder.setVertexTexture(texture, index: 12 + index)
            encoder.setFragmentTexture(texture, index: 12 + index)
        }
        encoder.setVertexBuffer(slot.layers, offset: 0, index: 2)
        encoder.setFragmentBuffer(slot.layers, offset: 0, index: 2)
        for draw in draws {
            let offset = draw.index * MemoryLayout<FxLayer>.stride
            encoder.setVertexBufferOffset(offset, index: 2)
            encoder.setFragmentBufferOffset(offset, index: 2)
            encoder.drawPrimitives(
                type: .triangle, vertexStart: 0, vertexCount: draw.vertices, instanceCount: draw.instances)
        }
    }

    /// The uniforms and maps that every shader of the field reads.
    private func bindWorld(to encoder: any MTLRenderCommandEncoder, shadow: any MTLTexture) {
        var uniforms = uniforms
        let size = MemoryLayout<BoardUniforms>.stride
        encoder.setVertexBytes(&uniforms, length: size, index: 1)
        encoder.setFragmentBytes(&uniforms, length: size, index: 1)
        for (index, texture) in [maps.cellA, maps.cellB, maps.ground, shadow].enumerated() {
            encoder.setVertexTexture(texture, index: index)
            encoder.setFragmentTexture(texture, index: index)
        }
        encoder.setVertexTexture(library.sky, index: 10)
        encoder.setFragmentTexture(library.sky, index: 10)
    }

    private func bind(_ surface: Surface, to encoder: any MTLRenderCommandEncoder, at index: Int) {
        encoder.setFragmentTexture(surface.color, index: index)
        encoder.setFragmentTexture(surface.normal, index: index + 1)
        encoder.setFragmentTexture(surface.orm, index: index + 2)
    }

    private func draw(
        _ batches: [DrawList.Batch], with pair: BoardPipelines.Pair, _ encoder: any MTLRenderCommandEncoder,
        showsSurface: Bool = false
    ) {
        for batch in batches {
            guard let asset = library.assets[batch.model] else { continue }
            let level = asset.shape.levels[batch.level]
            encoder.setRenderPipelineState(pair.pipeline(for: batch.model))
            encoder.setVertexBuffer(asset.vertices, offset: 0, index: 0)
            encoder.setVertexBuffer(instances, offset: batch.first * MemoryLayout<UnitInstance>.stride, index: 2)
            if let skin = asset.skin { encoder.setVertexTexture(skin, index: 4) }
            if showsSurface { bind(asset.surface, to: encoder, at: 4) }
            encoder.drawIndexedPrimitives(
                type: .triangle, indexCount: level.count, indexType: asset.indexType, indexBuffer: asset.indices,
                indexBufferOffset: level.first * asset.indexSize, instanceCount: batch.count)
        }
    }

    /// The final colors.
    func encodeFinish(
        into commands: any MTLCommandBuffer, target: MTLRenderPassDescriptor, pipeline: any MTLRenderPipelineState
    ) {
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: target) else { return }
        var lens = uniforms.lens
        lens.z = Float(textures.width)
        lens.w = Float(textures.height)
        var finish = FinishUniforms(lens: lens, time: uniforms.time, access: uniforms.access, fade: SIMD4(darkness, rest, 0, 0))
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&finish, length: MemoryLayout<FinishUniforms>.stride, index: 0)
        encoder.setFragmentTexture(textures.sharpest, index: 0)
        encoder.setFragmentTexture(textures.bloom[0], index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func draw(
        _ pipeline: any MTLRenderPipelineState, reading images: [any MTLTexture], into target: any MTLTexture,
        adds: Bool = false, _ commands: any MTLCommandBuffer
    ) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = adds ? .load : .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        for (index, image) in images.enumerated() { encoder.setFragmentTexture(image, index: index) }
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }
}
