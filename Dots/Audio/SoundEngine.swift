import AVFoundation
import OSLog

/// Everything that reaches the speaker:
///
///     sounds on the field ─┬───────────────┐
///                           └ send ─ hall ──┤
///     sounds in the interface ─────────────┼ limiter ─ output
///     music ─ filter ──────────────────────┤
///     ambience in menus, in a match ───────┘
final class SoundEngine {
    var place: Feedback.Place {
        didSet { retarget() }
    }

    /// The file heard around a match.
    var bed: String {
        didSet {
            if bed != oldValue { changeBed() }
        }
    }

    private let engine = AVAudioEngine()
    private let master = AVAudioMixerNode()
    private let filter = AVAudioUnitEQ(numberOfBands: 1)
    private let music: SoundLoop
    private let menuBed: SoundLoop
    private let matchBed: SoundLoop
    private var field: [Channel]
    private var interface: [Channel]

    private var takes: [Feedback.Sound: [AVAudioPCMBuffer]] = [:]
    private var lastTakes: [Feedback.Sound: AVAudioPCMBuffer] = [:]

    private var isRunning = false
    private var wantsMusic = false
    private var wantsAmbience = false
    /// The old field's ambience is fading, and the next one waits for it.
    private var isBedLeaving = false
    private var changing: Task<Void, Never>?

    /// The filter's cutoff, in octaves, because that is how a sweep is heard.
    private var cutoff: Glide
    private var duck = Glide(value: 0)
    private var ducks: [(level: Float, start: ContinuousClock.Instant, end: ContinuousClock.Instant)] = []
    private var mixing: Task<Void, Never>?

    private static let silence: Float = -60
    private static let mostVoices = 3
    private static let open = log2(Float(20_000))
    private static let muffled = log2(Float(900))

    init?(place: Feedback.Place, bed: String) {
        // The rate of every file, so nothing is converted on the way.
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2) else {
            return nil
        }
        self.place = place
        self.bed = bed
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
        let fieldBus = AVAudioMixerNode()
        for node in [hall, send, fieldBus, filter] { engine.attach(node) }
        engine.connect(
            fieldBus,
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
        field = (0..<20).map { [engine] _ in Channel(in: engine, to: fieldBus, format: format) }
        interface = (0..<3).map { [engine, master] _ in Channel(in: engine, to: master, format: format) }
        applyMix()
    }

    var isMusicPlaying: Bool { engine.isRunning && music.isPlaying }

    func owns(_ object: Any?) -> Bool { object as? AVAudioEngine === engine }

    // MARK: Loading

    func load() async {
        for sound in Feedback.Sound.allCases {
            for name in sound.files {
                guard !Task.isCancelled else { return }
                if let take = await Self.buffer(named: name) {
                    takes[sound, default: []].append(take)
                }
            }
        }
        menuBed.buffer = await Self.buffer(named: "ambience-menu")
        changeBed()
        await changing?.value
        // Held whole in memory, so that it repeats on the exact sample.
        music.buffer = await Self.buffer(named: "music")
    }

    /// Only one field's ambience is held at a time, since each takes 10 MB of memory.
    private func changeBed() {
        changing?.cancel()
        changing = Task {
            let next = await Self.buffer(named: bed)
            guard !Task.isCancelled else { return }
            isBedLeaving = true
            retarget()
            while matchBed.isPlaying {
                try? await Task.sleep(for: .milliseconds(50))
                guard !Task.isCancelled else { return }
            }
            matchBed.change(to: next)
            isBedLeaving = false
            retarget()
        }
    }

    private static func buffer(named name: String) async -> AVAudioPCMBuffer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "m4a") else { return nil }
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
        guard let take = nextTake(of: sound) else { return }
        play(take, of: sound, after: delay, rate: rate)
    }

    /// Returns false if it isn't heard, because the engine rests or greater voices have the field.
    @discardableResult
    func play(
        _ take: AVAudioPCMBuffer, of sound: Feedback.Sound, after delay: TimeInterval = 0, rate: Float = 1,
        pan: Float = 0, distance: Float = 0
    ) -> Bool {
        guard engine.isRunning, makeRoom(for: sound) else { return false }
        clearTails(of: sound, after: delay)
        let speed = sound.varies ? rate * .random(in: 0.97...1.03) : rate
        // Menus are quiet, and what roars there does so again and again.
        let calm: Float = place == .menu && sound.voiceRank != nil ? -8 : 0
        let level: Float = (sound.varies ? .random(in: -2...0) : 0) + calm - 14 * distance
        // Uses the channel whose sound ended first, or is nearest its end.
        func play(on channels: inout [Channel]) {
            guard let index = channels.indices.min(by: { channels[$0].end < channels[$1].end }) else { return }
            channels[index].play(take, for: sound, after: delay, rate: speed, level: level, pan: pan)
        }
        if sound.isInterface { play(on: &interface) } else { play(on: &field) }
        let start = ContinuousClock.now + .seconds(delay)
        for duck in sound.ducks where distance < 0.5 {
            ducks.append((duck.level, start + .seconds(duck.start), start + .seconds(duck.end)))
        }
        if !ducks.isEmpty { mix() }
        return true
    }

    /// A few voices at once are an army. More are noise, so the least of them gives way.
    private func makeRoom(for sound: Feedback.Sound) -> Bool {
        guard let rank = sound.voiceRank else { return true }
        let speaking = field.indices.compactMap { index in
            field[index].end > .now ? field[index].sound?.voiceRank.map { (index: index, rank: $0) } : nil
        }
        guard speaking.count >= Self.mostVoices else { return true }
        guard let least = speaking.min(by: { $0.rank < $1.rank }), least.rank < rank else { return false }
        field[least.index].fadeOut()
        return true
    }

    /// Fades the oldest of what is still ringing, at the moment the next one starts.
    private func clearTails(of sound: Feedback.Sound, after delay: TimeInterval) {
        guard let most = sound.mostAtOnce else { return }
        let start = ContinuousClock.now + .seconds(delay)
        let ringing = (field + interface).filter { $0.sound == sound && $0.end > start }.sorted { $0.start < $1.start }
        for channel in ringing.dropLast(most - 1) { fade(channel, after: delay) }
    }

    private func fade(_ channel: Channel, after delay: TimeInterval) {
        Task {
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            fade(channel, in: &field)
            fade(channel, in: &interface)
        }
    }

    /// Does nothing if the channel has gone on to another sound by now.
    private func fade(_ channel: Channel, in channels: inout [Channel]) {
        guard let index = channels.firstIndex(where: { $0.player === channel.player }),
              channels[index].start == channel.start
        else { return }
        channels[index].fadeOut()
    }

    func stop(_ sound: Feedback.Sound) {
        for index in field.indices where field[index].sound == sound { field[index].fadeOut() }
    }

    /// Drops what was going to play later, such as a result after leaving the match.
    func cancelUpcoming() {
        for channel in field where channel.start > .now { channel.player.stop() }
        ducks = []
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
        for channel in field + interface { channel.player.stop() }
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
        matchBed.level.target = wantsAmbience && isMatch && !isBedLeaving ? 0 : Self.silence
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
                ducks.removeAll { $0.end <= now }
                duck.target = ducks.filter { $0.start <= now }.map(\.level).min() ?? 0
                // Out of the way at once, and back without being noticed.
                duck.speed = duck.target < duck.value ? 14 : ducks.isEmpty ? 1.8 : 14
                for loop in [music, menuBed, matchBed] {
                    loop.level.advance(by: step)
                    if loop.level.isSettled, loop.level.target == Self.silence { loop.pause() }
                }
                duck.advance(by: step)
                cutoff.advance(by: step)
                applyMix()
                isMoving = !ducks.isEmpty || !duck.isSettled || !cutoff.isSettled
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
private struct Channel {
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
        _ take: AVAudioPCMBuffer, for sound: Feedback.Sound, after delay: TimeInterval, rate: Float, level: Float,
        pan: Float
    ) {
        self.sound = sound
        start = .now + .seconds(delay)
        end = start + .seconds(Double(take.frameLength) / take.format.sampleRate / Double(rate))
        speed.rate = rate
        volume.outputVolume = pow(10, level / 20)
        // Never all the way to one ear.
        volume.pan = 0.7 * min(max(pan, -1), 1)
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

    /// Starts afresh with another recording. It must be paused.
    func change(to buffer: AVAudioPCMBuffer?) {
        unschedule()
        played = .zero
        self.buffer = buffer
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
