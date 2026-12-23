import AVFoundation
import Combine
import OSLog

/// Names of values kept between launches.
enum StorageKey {
    static let sounds = "sounds"
    static let music = "music"
    static let ambience = "ambience"
    static let silentMode = "silentMode"
    static let haptics = "haptics"
    static let target = "target"
    static let level = "level"
    static let frenzy = "frenzy"
    static let skills = "skills"
    static let redSkills = "redSkills"
    static let matches = "matches"
    static let wins = "wins"
    static let trials = "trials"
    static let seenRules = "seenRules"
}

extension UserDefaults {
    /// Settings are on until the player turns them off.
    func isOn(_ key: String) -> Bool {
        object(forKey: key) as? Bool ?? true
    }
}

/// Plays sounds, music, ambience and haptics, following the player's settings.
final class Feedback {
    nonisolated enum Sound: String, CaseIterable {
        // Interface: leather and parchment for small things, bronze for the ones that matter.
        case tap, confirm, back, denied
        // The match.
        /// A fighter on the way in, heard at once. The landing follows when their feet hit the ground.
        case stirBlack = "stir-black"
        case stirRed = "stir-red"
        case placeBlack = "place-black"
        case placeRed = "place-red"
        /// A ring closing: the Vigil's shields lock one after another, or the Brood's growls rise.
        case lock, snarl
        case captureBlack = "capture-black"
        case captureRed = "capture-red"
        /// Stone creeping over the fallen, added when the capture goes against the person playing.
        case captured
        case matchPoint = "match-point"
        case freed, undo
        case hurry, timeout, win, lose
        case clone, devour, ghost, double, bomb, wall, twist, bounty, suicide
        // Between places.
        case enter, leave, keeper

        /// Sounds heard every turn have several takes, so they don't grow tiresome.
        var files: [String] {
            switch self {
            case .placeBlack, .placeRed: (1...4).map { "\(rawValue)-\($0)" }
            case .lock, .snarl: (1...3).map { "\(rawValue)-\($0)" }
            case .stirBlack, .stirRed: (1...2).map { "\(rawValue)-\($0)" }
            default: [rawValue]
            }
        }

        /// Buttons sound close to the ear. Everything else happens out on the field.
        var isInterface: Bool {
            switch self {
            case .tap, .confirm, .back, .denied: true
            default: false
            }
        }

        /// How far the music steps back, in decibels, and for how long.
        var duck: (level: Float, duration: Duration)? {
            switch self {
            case .captureBlack, .captureRed: (-7, .seconds(1.3))
            // The silence after the stone has closed is the point.
            case .captured: (-16, .seconds(2.2))
            case .bomb: (-8, .seconds(0.9))
            case .matchPoint: (-6, .seconds(1.6))
            case .timeout: (-4, .seconds(0.5))
            case .win: (-10, .seconds(3.2))
            case .lose: (-14, .seconds(3.6))
            case .keeper: (-6, .seconds(2.4))
            default: nil
            }
        }

        /// The clock stops when one of these happens, so its ticking must too.
        var endsTurnClock: Bool {
            switch self {
            case .placeBlack, .placeRed, .timeout, .win, .lose: true
            case .clone, .devour, .ghost, .double, .bomb, .wall, .twist, .bounty, .suicide: true
            default: false
            }
        }
    }

    /// Where the player is. Menus are heard from outside: the music is low and far away.
    nonisolated enum Place {
        case menu, match
    }

    static let shared = Feedback()

    /// Setting this also plays the way in or out.
    var place = Place.menu {
        didSet {
            guard place != oldValue else { return }
            sounds?.cancelUpcoming()
            haptics.cancelUpcoming()
            play(place == .match ? .enter : .leave)
            sounds?.place = place
        }
    }

    /// Ends once every sound can be played. For tests.
    private(set) var loading: Task<Void, Never>?

    private var sounds: SoundEngine?
    private let haptics = Haptics()
    private var isActive = false
    private var observers: Set<AnyCancellable> = []

    private init() {
        updateSession()
        observeSession()
        build()
    }

    var isMusicPlaying: Bool { sounds?.isMusicPlaying ?? false }

    /// Follows the silent switch unless the player chose otherwise.
    /// Either way, audio from other apps keeps playing.
    func updateSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            if UserDefaults.standard.bool(forKey: StorageKey.silentMode) {
                try session.setCategory(.playback, options: .mixWithOthers)
            } else {
                try session.setCategory(.ambient)
            }
        } catch {
            Logger.audio.error("Couldn't set up audio: \(error)")
        }
    }

    func play(_ sound: Sound) {
        switch sound {
        case .placeBlack, .placeRed:
            play(sound == .placeBlack ? .stirBlack : .stirRed, after: 0)
            play(sound, after: BoardTiming.fall)
        default: play(sound, after: 0)
        }
    }

    private func play(_ sound: Sound, after delay: TimeInterval) {
        if sound.endsTurnClock { stop(.hurry) }
        if UserDefaults.standard.isOn(StorageKey.sounds) { sounds?.play(sound, after: delay) }
        if UserDefaults.standard.isOn(StorageKey.haptics) { haptics.play(sound, after: delay) }
    }

    func play(_ skill: Skill) {
        let sound: Sound = switch skill {
        case .clone: .clone
        case .devour: .devour
        case .ghost: .ghost
        case .double: .double
        case .bomb: .bomb
        case .wall: .wall
        case .twist: .twist
        case .bounty: .bounty
        case .suicide: .suicide
        }
        play(sound)
    }

    /// The closing fighter lands and the ring tightens as the captured turn to stone one by one. Then
    /// the ground changes hands: it mends for the Vigil, and splits and burns for the Brood.
    /// Announces a match point too.
    /// - Parameter isPlaced: Whether a placed fighter closed the ring. A skill has its own sound.
    func play(_ impact: Impact, isLoss: Bool, isPlaced: Bool) {
        let hit = playCapture(impact, isLoss: isLoss, isPlaced: isPlaced)
        if impact.isMatchPoint { play(.matchPoint, after: hit + 0.8) }
    }

    /// The winning capture, and then the result.
    func playEnd(_ impact: Impact?, isLoss: Bool, isPlaced: Bool) {
        let hit = impact.map { playCapture($0, isLoss: false, isPlaced: isPlaced) }
        play(isLoss ? .lose : .win, after: hit.map { $0 + 0.9 } ?? 0)
    }

    /// Returns when the ground changes hands.
    @discardableResult
    private func playCapture(_ impact: Impact, isLoss: Bool, isPlaced: Bool) -> TimeInterval {
        stop(.hurry)
        let isVigil = impact.player == .black
        if isPlaced { play(isVigil ? .placeBlack : .placeRed) }
        let timing = BoardTiming.capture(stones: impact.stones)
        if UserDefaults.standard.isOn(StorageKey.sounds) {
            for (index, time) in timing.dims.enumerated() {
                // Each a little higher than the last, so the ring is heard to tighten.
                sounds?.play(isVigil ? .lock : .snarl, after: time, rate: 1 + 0.03 * Float(index))
            }
            sounds?.play(isVigil ? .captureBlack : .captureRed, after: timing.hit)
            if isLoss { sounds?.play(.captured, after: timing.hit) }
        }
        if UserDefaults.standard.isOn(StorageKey.haptics) {
            haptics.playCapture(dims: timing.dims, hit: timing.hit, by: impact.player)
        }
        return timing.hit
    }

    /// Cuts a sound short. Only the turn clock needs it.
    func stop(_ sound: Sound) {
        sounds?.stop(sound)
        haptics.stop(sound)
    }

    /// Starts all audio, with music and ambience to match the settings. Leaves other apps' audio
    /// alone: when someone is listening to something else, only the sounds play.
    func updateMusic() {
        isActive = true
        let hasRoom = !AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint
        sounds?.resume(
            music: hasRoom && UserDefaults.standard.isOn(StorageKey.music),
            ambience: hasRoom && UserDefaults.standard.isOn(StorageKey.ambience)
        )
    }

    /// Silences everything, for when the app leaves the foreground.
    func pauseMusic() {
        isActive = false
        sounds?.pause()
        haptics.pause()
    }

    func nextTake(of sound: Sound) -> AVAudioPCMBuffer? {
        sounds?.nextTake(of: sound)
    }

    private func build() {
        guard let sounds = SoundEngine(place: place) else { return }
        self.sounds = sounds
        loading?.cancel()
        loading = Task {
            await sounds.load()
            // The music may have been asked for before it was ready.
            if isActive { updateMusic() }
        }
    }

    private func observeSession() {
        let center = NotificationCenter.default
        // The system posts these from its own threads.
        func on(_ name: Notification.Name, perform action: @escaping (Notification) -> Void) {
            center.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink(receiveValue: action)
                .store(in: &observers)
        }
        // A phone call or alarm takes the speaker, then gives it back.
        on(AVAudioSession.interruptionNotification) { [weak self] notification in
            guard let self,
                  let value = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: value)
            else { return }
            switch type {
            case .began: sounds?.wasInterrupted()
            case .ended: if isActive { updateMusic() }
            @unknown default: break
            }
        }
        // Headphones or a speaker came or went, and the engine stopped itself.
        on(.AVAudioEngineConfigurationChange) { [weak self] notification in
            guard let self, sounds?.owns(notification.object) == true else { return }
            sounds?.wasInterrupted()
            if isActive { updateMusic() }
        }
        // Another app started or stopped its own music.
        on(AVAudioSession.silenceSecondaryAudioHintNotification) { [weak self] _ in
            guard let self, isActive else { return }
            updateMusic()
        }
        // The system's audio restarted, which breaks every audio object there is.
        on(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in
            guard let self else { return }
            updateSession()
            build()
        }
    }
}

extension Logger {
    nonisolated static let audio = Logger(subsystem: "com.syazwan12301.dots", category: "audio")
}
