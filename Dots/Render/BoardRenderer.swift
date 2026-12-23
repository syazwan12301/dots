import CoreGraphics
import Metal
import MetalKit
import OSLog
import Synchronization

#if canImport(MetalFX) && !targetEnvironment(simulator)
import MetalFX
#endif

/// Draws a `BoardStage` with Metal: one pass that traces the board, then bloom and finish.
final class BoardRenderer: NSObject, MTKViewDelegate {
    /// How the screen stores colors. Ten bits keep dark gradients free of bands, but the
    /// simulator can't show them.
    #if targetEnvironment(simulator)
    static let screenFormat = MTLPixelFormat.bgra8Unorm
    #else
    static let screenFormat = MTLPixelFormat.bgr10a2Unorm
    #endif
    /// One more than the frames in flight, so a set of maps is never written while read.
    private static let mapSets = 3

    private let device: any MTLDevice
    private let queue: any MTLCommandQueue
    private let stage: BoardStage
    private var pipelines: BoardPipelines?
    private var textures: FrameTextures?
    /// One set of maps for each frame the GPU may still be reading.
    private var maps: [MapTextures] = []
    private var frame = 0
    private let log = FrameLog()
    private var governor = RenderGovernor()

    /// Frames handed to the GPU so far.
    var frameCount: Int { frame }

    /// Nil when the device can't draw the board. The view then stays dark.
    init?(stage: BoardStage, device: any MTLDevice) {
        guard let queue = device.makeCommandQueue() else { return nil }
        self.stage = stage
        self.device = device
        self.queue = queue
        super.init()
        for _ in 0..<Self.mapSets {
            guard let textures = MapTextures(device: device) else { return nil }
            maps.append(textures)
        }
        if let ready = BoardPipelines.shared {
            pipelines = ready
        } else {
            // Building them takes a while the first time, so the interface doesn't wait.
            Task { [weak self] in
                do {
                    let built = try await BoardPipelines.build()
                    BoardPipelines.shared = built
                    self?.pipelines = built
                } catch {
                    Self.logger.error("The board can't be drawn: \(error)")
                }
            }
        }
    }

    private static let logger = Logger(subsystem: "com.syazwan12301.dots", category: "render")

    // MARK: - Pace

    /// Frames per second worth asking for right now.
    func frameRate(quietTime: Double, display: Int) -> Int {
        governor.frameRate(quietTime: quietTime, display: display)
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
    var isReady: Bool { pipelines != nil }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        let width = Int(view.drawableSize.width)
        let height = Int(view.drawableSize.height)
        guard let pipelines, width > 0, height > 0 else { return }
        let scale = governor.level.scale
        if textures?.fits(width: width, height: height, scale: scale) != true {
            textures = FrameTextures(device: device, width: width, height: height, scale: scale, upscales: true)
        }
        // Skip a frame rather than hold up the interface when the GPU is behind.
        guard let textures, log.begin() else { return }
        guard let commands = queue.makeCommandBuffer() else { return log.cancel() }
        let log = log
        commands.addCompletedHandler { @Sendable commands in
            log.end(time: commands.gpuEndTime - commands.gpuStartTime)
        }

        let slot = maps[frame % maps.count]
        frame += 1
        slot.update(from: stage.maps)
        let work = FrameWork(
            pipelines: pipelines, textures: textures, maps: slot,
            uniforms: stage.uniforms(
                width: textures.sceneWidth, height: textures.sceneHeight,
                quality: governor.level.quality, seed: Float(frame % 1_024) / 1_024),
            darkness: Float(stage.darkness))
        work.encodeScene(into: commands)

        // The drawable comes last, so it is held only for the short final pass.
        if let target = view.currentRenderPassDescriptor, let drawable = view.currentDrawable {
            work.encodeFinish(into: commands, target: target, pipeline: pipelines.finish)
            commands.present(drawable)
        }
        commands.commit()
    }

    // MARK: - Pictures

    /// Draws the stage as it is now into a picture. For sharing, and for tests, which
    /// can't take a snapshot of a Metal view. Waits for the GPU.
    static func image(of stage: BoardStage, width: Int, height: Int, quality: Int = 2) -> CGImage? {
        guard width > 0, height > 0, let device = MTLCreateSystemDefaultDevice(),
              let pipelines = try? BoardPipelines.shared ?? BoardPipelines(device: device),
              let queue = device.makeCommandQueue(), let commands = queue.makeCommandBuffer(),
              let maps = MapTextures(device: device),
              let textures = FrameTextures(device: device, width: width, height: height, scale: 1, upscales: false),
              let picture = device.makeTexture(descriptor: .target(.bgra8Unorm, width: width, height: height))
        else { return nil }
        BoardPipelines.shared = pipelines
        maps.update(from: stage.maps)

        let work = FrameWork(
            pipelines: pipelines, textures: textures, maps: maps,
            uniforms: stage.uniforms(width: width, height: height, quality: quality, seed: 0.5),
            darkness: Float(stage.darkness))
        work.encodeScene(into: commands)
        let target = MTLRenderPassDescriptor()
        target.colorAttachments[0].texture = picture
        target.colorAttachments[0].loadAction = .dontCare
        target.colorAttachments[0].storeAction = .store
        work.encodeFinish(into: commands, target: target, pipeline: pipelines.finishPicture)

        // Private textures can't be read directly on every device, but buffers can.
        let rowBytes = (width * 4 + 255) / 256 * 256
        guard let buffer = device.makeBuffer(length: rowBytes * height, options: .storageModeShared),
              let copy = commands.makeBlitCommandEncoder() else { return nil }
        copy.copy(
            from: picture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0),
            sourceSize: MTLSize(width: width, height: height, depth: 1), to: buffer,
            destinationOffset: 0, destinationBytesPerRow: rowBytes, destinationBytesPerImage: rowBytes * height)
        copy.endEncoding()
        commands.commit()
        commands.waitUntilCompleted()
        guard commands.status == .completed else {
            logger.error("The picture failed: \(String(describing: commands.error))")
            return nil
        }

        let data = Data(bytes: buffer.contents(), count: rowBytes * height)
        guard let provider = CGDataProvider(data: data as CFData),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let info = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.noneSkipFirst.rawValue
        return CGImage(
            width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes,
            space: space, bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider, decode: nil,
            shouldInterpolate: true, intent: .defaultIntent)
    }
}

/// Counts the frames the GPU is working on and how long they took. The GPU reports from
/// its own thread.
private nonisolated final class FrameLog: Sendable {
    private struct State {
        var inFlight = 0
        var times: [Double] = []
    }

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

    func end(time: Double) {
        state.withLock { state in
            state.inFlight -= 1
            if state.times.count < 16 { state.times.append(time) }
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

nonisolated struct BoardPipelines {
    let scene: any MTLRenderPipelineState
    let prefilter: any MTLRenderPipelineState
    let down: any MTLRenderPipelineState
    let up: any MTLRenderPipelineState
    let finish: any MTLRenderPipelineState
    let finishPicture: any MTLRenderPipelineState

    /// Kept, because every renderer uses the same ones.
    @MainActor static var shared: BoardPipelines?

    struct MissingShaders: Error {}

    static let sceneFormat = MTLPixelFormat.rgba16Float
    static let bloomFormat = MTLPixelFormat.rg11b10Float

    init(device: any MTLDevice) throws {
        guard let library = device.makeDefaultLibrary() else { throw MissingShaders() }

        func pipeline(_ name: String, _ format: MTLPixelFormat, adds: Bool = false) throws -> any MTLRenderPipelineState {
            let descriptor = MTLRenderPipelineDescriptor()
            descriptor.label = name
            descriptor.vertexFunction = library.makeFunction(name: "frameVertex")
            descriptor.fragmentFunction = library.makeFunction(name: name)
            guard descriptor.vertexFunction != nil, descriptor.fragmentFunction != nil else { throw MissingShaders() }
            guard let color = descriptor.colorAttachments[0] else { throw MissingShaders() }
            color.pixelFormat = format
            if adds {
                color.isBlendingEnabled = true
                color.sourceRGBBlendFactor = .one
                color.destinationRGBBlendFactor = .one
            }
            return try device.makeRenderPipelineState(descriptor: descriptor)
        }

        scene = try pipeline("sceneFragment", Self.sceneFormat)
        prefilter = try pipeline("prefilterFragment", Self.bloomFormat)
        down = try pipeline("downFragment", Self.bloomFormat)
        up = try pipeline("upFragment", Self.bloomFormat, adds: true)
        finish = try pipeline("finishFragment", BoardRenderer.screenFormat)
        finishPicture = try pipeline("finishFragment", .bgra8Unorm)
    }

    /// Builds them off the main thread.
    @concurrent static func build() async throws -> sending BoardPipelines {
        guard let device = MTLCreateSystemDefaultDevice() else { throw MissingShaders() }
        return try BoardPipelines(device: device)
    }
}

// MARK: - Textures

private extension MTLTextureDescriptor {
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

/// The GPU's copy of `BoardMaps`.
private final class MapTextures {
    let cellA: any MTLTexture
    let cellB: any MTLTexture
    let ground: any MTLTexture
    /// The state of the maps this holds.
    private var revision = 0

    init?(device: any MTLDevice) {
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(
            pixelFormat: .rgba16Float, width: BoardMaps.side, height: BoardMaps.side, mipmapped: false)
        descriptor.usage = .shaderRead
        descriptor.storageMode = .shared
        guard let cellA = device.makeTexture(descriptor: descriptor),
              let cellB = device.makeTexture(descriptor: descriptor),
              let ground = device.makeTexture(descriptor: descriptor) else { return nil }
        self.cellA = cellA
        self.cellB = cellB
        self.ground = ground
    }

    /// Copies the rows that changed since this was last updated.
    func update(from maps: BoardMaps) {
        guard maps.revision != revision else { return }
        copy(maps.cellA, to: cellA, rows: maps.cellRows)
        copy(maps.cellB, to: cellB, rows: maps.cellRows)
        copy(maps.ground, to: ground, rows: maps.groundRows)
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

/// What a frame is drawn into on its way to the screen.
private final class FrameTextures {
    let width: Int
    let height: Int
    let scale: Double
    let sceneWidth: Int
    let sceneHeight: Int
    let scene: any MTLTexture
    /// From half the screen's size down to a thirty-second.
    let bloom: [any MTLTexture]
    let upscaler: Upscaler?

    /// The scene at the best size there is.
    var sharpest: any MTLTexture { upscaler?.output ?? scene }

    init?(device: any MTLDevice, width: Int, height: Int, scale: Double, upscales: Bool) {
        self.width = width
        self.height = height
        self.scale = scale
        sceneWidth = max(1, Int((Double(width) * scale).rounded()))
        sceneHeight = max(1, Int((Double(height) * scale).rounded()))
        upscaler = upscales && scale < 1
            ? Upscaler(device: device, from: (sceneWidth, sceneHeight), to: (width, height)) : nil
        guard let scene = device.makeTexture(descriptor: .target(
            BoardPipelines.sceneFormat, width: sceneWidth, height: sceneHeight,
            usage: upscaler?.inputUsage ?? [])) else { return nil }
        self.scene = scene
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
    let pipelines: BoardPipelines
    let textures: FrameTextures
    let maps: MapTextures
    let uniforms: BoardUniforms
    let darkness: Float

    /// The board and its glow.
    func encodeScene(into commands: any MTLCommandBuffer) {
        var uniforms = uniforms
        draw(pipelines.scene, reading: [maps.cellA, maps.cellB, maps.ground], into: textures.scene, commands) {
            $0.setFragmentBytes(&uniforms, length: MemoryLayout<BoardUniforms>.stride, index: 0)
        }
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

    /// The final colors.
    func encodeFinish(
        into commands: any MTLCommandBuffer, target: MTLRenderPassDescriptor, pipeline: any MTLRenderPipelineState
    ) {
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: target) else { return }
        var lens = uniforms.lens
        lens.z = Float(textures.width)
        lens.w = Float(textures.height)
        var finish = FinishUniforms(lens: lens, time: uniforms.time, access: uniforms.access, fade: SIMD4(darkness, 0, 0, 0))
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&finish, length: MemoryLayout<FinishUniforms>.stride, index: 0)
        encoder.setFragmentTexture(textures.sharpest, index: 0)
        encoder.setFragmentTexture(textures.bloom[0], index: 1)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }

    private func draw(
        _ pipeline: any MTLRenderPipelineState, reading images: [any MTLTexture], into target: any MTLTexture,
        adds: Bool = false, _ commands: any MTLCommandBuffer,
        prepare: (any MTLRenderCommandEncoder) -> Void = { _ in }
    ) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = target
        pass.colorAttachments[0].loadAction = adds ? .load : .dontCare
        pass.colorAttachments[0].storeAction = .store
        guard let encoder = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        for (index, image) in images.enumerated() { encoder.setFragmentTexture(image, index: index) }
        prepare(encoder)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
    }
}
