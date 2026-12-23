/// Decides how sharp and how often to draw, from how long the GPU takes. Sharpness gives
/// way first, so that frames don't drop. Knows nothing about Metal.
nonisolated struct RenderGovernor: Sendable {
    struct Level: Equatable, Sendable {
        /// Share of the screen's own resolution, along each side.
        let scale: Double
        /// Passed on to the shader: 2 is the best and 0 the cheapest.
        let quality: Int
    }

    /// Best first. Each step costs about a fifth less than the one before.
    static let levels = [
        Level(scale: 1, quality: 2), Level(scale: 0.87, quality: 2), Level(scale: 0.77, quality: 2),
        Level(scale: 0.67, quality: 2), Level(scale: 0.6, quality: 2), Level(scale: 0.6, quality: 1),
        Level(scale: 0.5, quality: 1), Level(scale: 0.5, quality: 0), Level(scale: 0.42, quality: 0),
    ]
    private static let start = 3
    /// The least that is worth having for 120 frames per second. Below it, 60 look better.
    private static let lastFast = 6
    private static let firstSaving = 5

    private(set) var index = Self.start
    /// Whether the GPU can keep up with more than 60 frames per second.
    private(set) var allowsFastFrames = true
    /// Set in Low Power Mode and when the device is hot.
    var isSavingPower = false {
        didSet {
            guard isSavingPower != oldValue else { return }
            move(to: isSavingPower ? max(index, Self.firstSaving) : Self.start)
        }
    }

    private var average: Double?
    private var frames = 0
    /// Frames before a level that proved too much may be tried again.
    private var blocked: [Int: Int] = [:]

    var level: Level { Self.levels[index] }

    /// Frames per second to ask for. `quietTime` is how long nothing has moved.
    func frameRate(quietTime: Double, display: Int) -> Int {
        if isSavingPower { return quietTime > 1 ? 30 : 60 }
        if quietTime > 3 { return 30 }
        if quietTime > 0.5 || !allowsFastFrames { return min(60, display) }
        return display
    }

    /// Takes in one frame's GPU time, in seconds.
    mutating func record(gpuTime: Double, frameRate: Int, display: Int) {
        guard gpuTime > 0, frameRate > 0 else { return }
        frames += 1
        let average = average.map { $0 + (gpuTime - $0) * 0.1 } ?? gpuTime
        self.average = average
        blocked = blocked.compactMapValues { $0 > 1 ? $0 - 1 : nil }
        let load = average * Double(frameRate)

        if load > 0.85, frames > 20 {
            if frameRate > 60, index >= Self.lastFast {
                allowsFastFrames = false
                move(to: Self.start)
            } else if index < Self.levels.count - 1 {
                blocked[index] = 3_600
                move(to: min(index + (load > 1.4 ? 2 : 1), Self.levels.count - 1))
            }
        } else if load < 0.5, frames > 300 {
            // The GPU slows its clock when there is little to do, so only a busy screen
            // says whether there is room for more.
            let best = isSavingPower ? Self.firstSaving : 0
            let isFullRate = frameRate >= (isSavingPower || !allowsFastFrames ? min(60, display) : display)
            if isFullRate, index > best, blocked[index - 1] == nil { move(to: index - 1) }
        }
    }

    /// Call when the frame rate changes, since it changes how long the GPU takes.
    mutating func forget() {
        average = nil
        frames = 0
    }

    private mutating func move(to index: Int) {
        self.index = index
        forget()
    }
}
