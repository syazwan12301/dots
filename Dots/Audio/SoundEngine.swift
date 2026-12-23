import AVFoundation
import OSLog

/// Everything that reaches the speaker:
///
///     voices on the floor ─┬───────────────┐
///                          └ send ─ hall ──┤
///     voices in the interface ─────────────┼ limiter ─ output
///     music ─ filter ──────────────────────┤
///     ambience in menus, in a match ───────┘
final class SoundEngine {
    var place: Feedback.Place {
        didSet { retarget() }
    }

    private let engine = AVAudioEngine()
    private let master = AVAudioMixerNode()
    private let filter = AVAudioUnitEQ(numberOfBands: 1)
    private let music: SoundLoop
    private let menuBed: SoundLoop
    private let matchBed: SoundLoop
    private var floor: [Voice]
    private var interface: [Voice]

    private var takes: [Feedback.Sound: [AVAudioPCMBuffer]] = [:]
    private var lastTakes: [Feedback.Sound: AVAudioPCMBuffer] = [:]

    private var isRunning = false
    private var wantsMusic = false
    private var wantsAmbience = false

    /// The filter's cutoff, in octaves, because that is how a sweep is heard.
    private var cutoff: Glide
    private var duck = Glide(value: 0)
    private var duckEnd = ContinuousClock.now
    private var mixing: Task<Void, Never>?

    private static let silence: Float = -60
    private static let open = log2(Float(20_000))
    private static let muffled = log2(Float(900))

    init?(place: Feedback.Place) {
        // The rate of every file, so nothing is converted on the way.
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2) else {
            return nil
        }
        self.place = place
        cutoff = Glide(value: place == .match ? Self.open : Self.muffled)

        let limiter = AVAudioUnitEffect(audioComponentDescription: AudioComponentDescription(
            componentType: kAudioUnitType_Effect,
            componentSubType: kAudioUnitSubType_PeakLimiter,
            componentManufacturer: kAudioUnitManufacturer_Apple,
            componentFlags: 0,
            componentFlagsMask: 0
        ))
        engine.attach(master)
        engine.attach(limiter)
        engine.connect(master, to: limiter, format: format)
        engine.connect(limiter, to: engine.mainMixerNode, format: format)

        let hall = AVAudioUnitReverb()
        hall.loadFactoryPreset(.cathedral)
        hall.wetDryMix = 100
        let send = AVAudioMixerNode()
        send.outputVolume = 0.16
        let floorBus = AVAudioMixerNode()
        for node in [hall, send, floorBus, filter] { engine.attach(node) }
        engine.connect(
            floorBus,
            to: [
                AVAudioConnectionPoint(node: master, bus: master.nextAvailableInputBus),
                AVAudioConnectionPoint(node: send, bus: 0),
            ],
            fromBus: 0,
            format: format
        )
        engine.connect(send, to: hall, format: format)
        engine.connect(hall, to: master, format: format)

        filter.bands[0].filterType = .lowPass
        filter.bands[0].bypass = false
        engine.connect(filter, to: master, format: format)

        music = SoundLoop(in: engine, to: filter, format: format)
        menuBed = SoundLoop(in: engine, to: master, format: format)
        matchBed = SoundLoop(in: engine, to: master, format: format)
        floor = (0..<10).map { [engine] _ in Voice(in: engine, to: floorBus, format: format) }
        interface = (0..<3).map { [engine, master] _ in Voice(in: engine, to: master, format: format) }
        applyMix()
    }

    var isMusicPlaying: Bool { engine.isRunning && music.isPlaying }

    func owns(_ object: Any?) -> Bool { object as? AVAudioEngine === engine }

    // MARK: Loading

    func load() async {
        for sound in Feedback.Sound.allCases {
            for name in sound.files {
                guard !Task.isCancelled else { return }
                if let take = await Self.buffer(named: name, type: "wav") {
                    takes[sound, default: []].append(take)
                }
            }
        }
        menuBed.buffer = await Self.buffer(named: "ambience-menu", type: "m4a")
        matchBed.buffer = await Self.buffer(named: "ambience-match", type: "m4a")
        // Held whole in memory, so that it repeats on the exact sample.
        music.buffer = await Self.buffer(named: "music", type: "m4a")
    }

    private static func buffer(named name: String, type: String) async -> AVAudioPCMBuffer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: type) else { return nil }
        do {
            return try await read(url)
        } catch {
            Logger.audio.error("Couldn't read \(name): \(error)")
            return nil
        }
    }

    /// The whole file as stereo. Off the main actor, since decoding the music takes a while.
    @concurrent nonisolated static func read(_ url: URL) async throws -> sending AVAudioPCMBuffer? {
        let file = try AVAudioFile(forReading: url)
        guard let format = AVAudioFormat(
            standardFormatWithSampleRate: file.processingFormat.sampleRate, channels: 2
        ),
            let whole = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)),
            let part = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 65_536),
            let output = whole.floatChannelData,
            let input = part.floatChannelData
        else { return nil }
        // One read may return less than asked for, so keep going until the end.
        while file.framePosition < file.length {
            try file.read(into: part)
            let start = Int(whole.frameLength)
            let count = min(Int(part.frameLength), Int(whole.frameCapacity) - start)
            guard count > 0 else { break }
            for channel in 0..<2 {
                let source = input[min(channel, Int(part.format.channelCount) - 1)]
                (output[channel] + start).update(from: source, count: count)
            }
            whole.frameLength += AVAudioFrameCount(count)
        }
        return whole
    }

    // MARK: Sounds

    /// Any take but the one played last, unless it is the only one.
    func nextTake(of sound: Feedback.Sound) -> AVAudioPCMBuffer? {
        let all = takes[sound] ?? []
        let take = all.filter { $0 !== lastTakes[sound] }.randomElement() ?? all.first
        lastTakes[sound] = take
        return take
    }

    func play(_ sound: Feedback.Sound, after delay: TimeInterval = 0, rate: Float = 1) {
        guard engine.isRunning, let take = nextTake(of: sound) else { return }
        // No two stones land quite alike. Sounds with a pitch of their own stay in tune.
        let varies = [.placeBlack, .placeRed, .dim, .tap].contains(sound)
        let speed = varies ? rate * .random(in: 0.97...1.03) : rate
        let level: Float = varies ? .random(in: -2...0) : 0
        // Uses the voice whose sound ended first, or is nearest its end.
        func play(on voices: inout [Voice]) {
            guard let index = voices.indices.min(by: { voices[$0].end < voices[$1].end }) else { return }
            voices[index].play(take, for: sound, after: delay, rate: speed, level: level)
        }
        if sound.isInterface { play(on: &interface) } else { play(on: &floor) }
        if let (level, duration) = sound.duck {
            duck.target = level
            duck.speed = 14
            duckEnd = max(duckEnd, .now + .seconds(delay) + duration)
            mix()
        }
    }

    func stop(_ sound: Feedback.Sound) {
        for index in floor.indices where floor[index].sound == sound { floor[index].fadeOut() }
    }

    /// Drops what was going to play later, such as a result after leaving the match.
    func cancelUpcoming() {
        for voice in floor where voice.start > .now { voice.player.stop() }
        duckEnd = .now
    }

    // MARK: Running

    /// Starts the engine if needed and sets which loops should be heard.
    func resume(music wantsMusic: Bool, ambience wantsAmbience: Bool) {
        self.wantsMusic = wantsMusic
        self.wantsAmbience = wantsAmbience
        isRunning = true
        Task {
            // Waking the session can take long enough to be seen as a dropped frame.
            await Self.activateSession()
            guard isRunning else { return }
            do {
                if !engine.isRunning { try engine.start() }
            } catch {
                Logger.audio.error("Couldn't start audio: \(error)")
                return
            }
            retarget()
        }
    }

    func pause() {
        isRunning = false
        // Anything half played would otherwise finish on the way back in.
        for voice in floor + interface { voice.player.stop() }
        for loop in [music, menuBed, matchBed] {
            loop.pause()
            loop.level.value = Self.silence
        }
        engine.pause()
    }

    /// The system stopped the engine, and what was lined up in it is lost.
    func wasInterrupted() {
        for loop in [music, menuBed, matchBed] {
            loop.pause()
            loop.unschedule()
            loop.level.value = Self.silence
        }
    }

    @concurrent nonisolated private static func activateSession() async {
        do {
            try AVAudioSession.sharedInstance().setActive(true)
        } catch {
            Logger.audio.error("Couldn't start the audio session: \(error)")
        }
    }

    // MARK: Mixing

    /// Sets where every level should go for the place and settings, then lets them glide there.
    private func retarget() {
        let isMatch = place == .match
        // The music sits under the sounds. In menus it is behind a wall.
        music.level.target = wantsMusic ? (isMatch ? -2 : -7) : Self.silence
        cutoff.target = isMatch ? Self.open : Self.muffled
        cutoff.speed = isMatch ? 1.4 : 2.5
        menuBed.level.target = wantsAmbience && !isMatch ? 0 : Self.silence
        matchBed.level.target = wantsAmbience && isMatch ? 0 : Self.silence
        guard engine.isRunning else { return }
        for loop in [music, menuBed, matchBed] where loop.level.target > Self.silence { loop.play() }
        mix()
    }

    /// Moves the levels a little at a time until they arrive, then rests.
    private func mix() {
        guard mixing == nil else { return }
        mixing = Task {
            var last = ContinuousClock.now
            var isMoving = true
            while isMoving {
                try? await Task.sleep(for: .milliseconds(16))
                let now = ContinuousClock.now
                let step = min(Float((now - last) / .seconds(1)), 0.1)
                last = now
                if duck.target < 0, now >= duckEnd {
                    duck.target = 0
                    duck.speed = 1.8
                }
                for loop in [music, menuBed, matchBed] {
                    loop.level.advance(by: step)
                    if loop.level.isSettled, loop.level.target == Self.silence { loop.pause() }
                }
                duck.advance(by: step)
                cutoff.advance(by: step)
                applyMix()
                isMoving = duck.target < 0 || !duck.isSettled || !cutoff.isSettled
                    || [music, menuBed, matchBed].contains { !$0.level.isSettled }
            }
            mixing = nil
        }
    }

    private func applyMix() {
        filter.bands[0].frequency = exp2(cutoff.value)
        music.apply(gain: duck.value)
        menuBed.apply(gain: 0)
        matchBed.apply(gain: 0)
    }
}

/// A value on its way to another, fast at first and then ever slower.
nonisolated struct Glide {
    var value: Float
    var target: Float
    /// How much of the distance is covered each second, as a rate of decay.
    var speed: Float = 3

    init(value: Float) {
        self.value = value
        target = value
    }

    var isSettled: Bool { value == target }

    mutating func advance(by seconds: Float) {
        value += (target - value) * (1 - exp(-speed * seconds))
        if abs(target - value) < 0.05 { value = target }
    }
}

/// Plays one sound at a time, at its own speed and level.
private struct Voice {
    let player = AVAudioPlayerNode()
    private(set) var sound: Feedback.Sound?
    private(set) var start = ContinuousClock.now
    private(set) var end = ContinuousClock.now
    private let speed = AVAudioUnitVarispeed()
    private let volume = AVAudioMixerNode()

    init(in engine: AVAudioEngine, to bus: AVAudioNode, format: AVAudioFormat) {
        for node in [player, speed, volume] { engine.attach(node) }
        engine.connect(player, to: speed, format: format)
        engine.connect(speed, to: volume, format: format)
        engine.connect(volume, to: bus, format: format)
    }

    mutating func play(
        _ take: AVAudioPCMBuffer, for sound: Feedback.Sound, after delay: TimeInterval, rate: Float, level: Float
    ) {
        self.sound = sound
        start = .now + .seconds(delay)
        end = start + .seconds(Double(take.frameLength) / take.format.sampleRate / Double(rate))
        speed.rate = rate
        volume.outputVolume = pow(10, level / 20)
        // Stopping first gives the player a fresh timeline to start at the exact moment.
        player.stop()
        player.scheduleBuffer(take, at: nil, options: [], completionHandler: nil)
        if delay > 0 {
            let time = AVAudioTime(hostTime: mach_absolute_time() + AVAudioTime.hostTime(forSeconds: delay))
            player.play(at: time)
        } else {
            player.play()
        }
    }

    /// Falls silent within a twentieth of a second, so that the cut isn't heard as a click.
    mutating func fadeOut() {
        guard end > .now else { return }
        sound = nil
        end = .now + .seconds(0.1)
        Task { [player, volume] in
            for step in stride(from: Float(0.8), through: 0, by: -0.2) {
                volume.outputVolume = step
                try? await Task.sleep(for: .milliseconds(10))
            }
            player.stop()
        }
    }
}

/// A sound that repeats without a gap, and keeps its place when the engine loses it.
final class SoundLoop {
    var buffer: AVAudioPCMBuffer?
    /// In decibels.
    var level = Glide(value: -60)
    private let player = AVAudioPlayerNode()
    private let volume = AVAudioMixerNode()
    private var isScheduled = false
    private var played = Duration.zero
    private var start: ContinuousClock.Instant?

    init(in engine: AVAudioEngine, to bus: AVAudioNode, format: AVAudioFormat) {
        engine.attach(player)
        engine.attach(volume)
        engine.connect(player, to: volume, format: format)
        engine.connect(volume, to: bus, format: format)
    }

    var isPlaying: Bool { start != nil }

    func apply(gain: Float) {
        volume.outputVolume = level.value <= -60 ? 0 : pow(10, (level.value + gain) / 20)
    }

    /// The engine must be running.
    func play() {
        guard start == nil, let buffer else { return }
        if !isScheduled {
            if let rest = rest(of: buffer) {
                player.scheduleBuffer(rest, at: nil, options: [], completionHandler: nil)
            }
            player.scheduleBuffer(buffer, at: nil, options: .loops, completionHandler: nil)
            isScheduled = true
        }
        player.play()
        start = .now
    }

    func pause() {
        guard let start else { return }
        player.pause()
        played += .now - start
        self.start = nil
    }

    func unschedule() {
        player.stop()
        isScheduled = false
    }

    /// What was left of this time round when the schedule was lost.
    private func rest(of buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        let length = Int(buffer.frameLength)
        guard length > 0 else { return nil }
        let first = Int(played / .seconds(1) * buffer.format.sampleRate) % length
        guard first > 0,
              let rest = AVAudioPCMBuffer(pcmFormat: buffer.format, frameCapacity: AVAudioFrameCount(length - first)),
              let input = buffer.floatChannelData,
              let output = rest.floatChannelData
        else { return nil }
        for channel in 0..<Int(buffer.format.channelCount) {
            output[channel].update(from: input[channel] + first, count: length - first)
        }
        rest.frameLength = AVAudioFrameCount(length - first)
        return rest
    }
}
