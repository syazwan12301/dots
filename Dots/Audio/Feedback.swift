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
    /// New with the edge and the fallen, so that those who learned the first rules are shown these too.
    static let seenRules = "seenRules2"
    static let showThreats = "showThreats"
    static let battleSpeed = "battleSpeed"
    static let field = "field"
    static let opponent = "opponent"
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
        // Voices. `Voice` says who speaks with which.
        case roarBlack = "roar-black"
        case roarRavener = "roar-ravener"
        case roarBrute = "roar-brute"
        case roarMaw = "roar-maw"
        case roarGiant = "roar-giant"
        case roarLord = "roar-lord"
        case deathBlack = "death-black"
        case deathRed = "death-red"
        case hurtBlack = "hurt-black"
        case hurtRed = "hurt-red"
        case wakeBlack = "wake-black"
        case wakeRed = "wake-red"
        case growlBlack = "growl-black"
        case growlRed = "growl-red"
        case effortBlack = "effort-black"
        /// Two blows of steel on a shield, 0.13 s and 0.27 s in.
        case shieldBeat = "shield-beat"
        /// A pole spun from 0.15 s and grounded on stone at 0.4 s.
        case poleGround = "pole-ground"
        /// A dead body and all it wears hitting the ground.
        case fallBlack = "fall-black"
        case fallRed = "fall-red"
        /// A whole side at once, when it closes a ring.
        case rallyBlack = "rally-black"
        case rallyRed = "rally-red"
        /// Stone climbing one body.
        case petrify
        // The field and its edge.
        /// The finger moving on to another square.
        case aim
        /// The light of a closing ring that leans on the edge. It runs along the rim, and seats at 0.6 s.
        case rim
        /// One of the fallen held by a ring: a breath, a low bell at 0.15 s, armour waking at 0.7 s.
        case fallenHeld = "fallen-held"
        /// His ring opened, and the stone has him back by 0.6 s.
        case fallenLost = "fallen-lost"
        /// The winning ring's ground: it cracks at once, gives way at 0.45 s, and falls out of hearing.
        case breakOut = "break-out"
        /// Nobody has a square left.
        case fullField = "full-field"
        // The Night.
        case dusk
        /// The road is chosen: a drum, and the column sets off.
        case march
        case gift
        /// A blade drawn, and grounded on stone at 0.5 s.
        case oath
        /// The pole cracks at 0.35 s and lies at 0.9 s.
        case bannerFall = "banner-fall"
        /// Cloth takes the wind, and the pole is planted at 0.45 s.
        case bannerRise = "banner-rise"
        case broughtHome = "brought-home"
        /// The watchman's bell, twice: at once, and at 1.2 s.
        case watchPassed = "watch-passed"
        /// The light breaks at 1.5 s.
        case dawn
        case nightLost = "night-lost"
        // The giant.
        // Their beats are those of his clips.
        /// Under the ice. His eyes are open at 0.6 s, and a palm meets the ice at 1.7 s.
        case giantEyes = "giant-eyes"
        /// His fists hit the ice from below at 0.8 s, and he comes through at 1.6 s.
        case giantBreak = "giant-break"
        /// Claws on the edge, a look over the field, and his palms land at 2.72 s and 3.12 s.
        case giantClimb = "giant-climb"
        /// He rears, stone climbs him, and at 2.4 s the last of him is stone.
        case giantFall = "giant-fall"

        /// Sounds heard often have several takes, so they don't grow tiresome.
        var files: [String] {
            let takes = switch self {
            case .roarBlack: 6
            case .placeBlack, .placeRed, .deathBlack, .deathRed, .growlRed, .effortBlack, .aim: 4
            case .lock, .snarl, .hurtBlack, .hurtRed, .roarLord, .petrify: 3
            case .stirBlack, .stirRed, .roarRavener, .roarBrute, .roarMaw: 2
            case .wakeBlack, .wakeRed, .growlBlack, .rallyBlack, .rallyRed: 2
            case .shieldBeat, .fallBlack, .fallRed: 2
            default: 1
            }
            return takes == 1 ? [rawValue] : (1...takes).map { "\(rawValue)-\($0)" }
        }

        /// Buttons sound close to the ear. Everything else happens out on the field.
        var isInterface: Bool {
            switch self {
            case .tap, .confirm, .back, .denied, .aim: true
            default: false
            }
        }

        /// When and how far the music steps back, in seconds from the start of the sound and decibels.
        var ducks: [Duck] {
            switch self {
            case .captureBlack, .captureRed: [Duck(to: -7, from: 0, until: 1.3)]
            // The silence after the stone has closed is the point.
            case .captured: [Duck(to: -16, from: 0, until: 2.2)]
            // Everything is drawn in, and for one beat there is nothing at all.
            case .bomb:
                [Duck(to: -30, from: 0.05, until: BoardTiming.cast), Duck(to: -9, from: BoardTiming.cast, until: 1.5)]
            case .devour, .twist, .suicide, .ghost: [Duck(to: -4, from: 0.1, until: 1)]
            case .matchPoint: [Duck(to: -6, from: 0, until: 1.6)]
            case .timeout: [Duck(to: -4, from: 0, until: 0.5)]
            case .win: [Duck(to: -10, from: 0, until: 3.2)]
            case .lose: [Duck(to: -14, from: 0, until: 3.6)]
            case .keeper: [Duck(to: -6, from: 0, until: 2.4)]
            case .fallenHeld: [Duck(to: -6, from: 0, until: 1.6)]
            case .breakOut: [Duck(to: -9, from: 0, until: 1.6)]
            case .fullField: [Duck(to: -12, from: 0, until: 3)]
            case .dusk, .watchPassed: [Duck(to: -8, from: 0, until: 3)]
            case .oath, .bannerFall, .bannerRise, .broughtHome: [Duck(to: -6, from: 0, until: 1.6)]
            // The reward stands alone, and the music comes back under its end.
            case .dawn: [Duck(to: -18, from: 0, until: 6)]
            case .nightLost: [Duck(to: -18, from: 0, until: 4)]
            case .giantEyes: [Duck(to: -12, from: 0, until: 2.8)]
            case .giantBreak: [Duck(to: -12, from: 0.6, until: 3)]
            case .giantClimb: [Duck(to: -10, from: 0, until: 4)]
            case .giantFall: [Duck(to: -14, from: 0, until: 4)]
            case .roarGiant, .roarLord: [Duck(to: -8, from: 0.3, until: 1.8)]
            case .roarBlack, .roarRavener, .roarBrute, .roarMaw: [Duck(to: -4, from: 0.35, until: 1)]
            default: []
            }
        }

        /// Whether the hand feels the sound's own shape: every surge of a roar or a blast.
        var rumbles: Bool {
            switch self {
            case .roarBlack, .roarRavener, .roarBrute, .roarMaw, .roarGiant, .roarLord, .bomb, .lose: true
            case .breakOut, .giantBreak, .giantClimb, .giantFall: true
            default: false
            }
        }

        /// No two fighters sound quite alike. Sounds with a pitch of their own stay in tune.
        var varies: Bool {
            switch self {
            case .tap, .aim, .stirBlack, .stirRed, .placeBlack, .placeRed, .lock, .snarl, .petrify, .fallBlack, .fallRed: true
            default: voiceRank != nil
            }
        }

        /// How many of it may be heard at once. When play is swift, the end of the last one makes way for
        /// the next. Nil if they belong together, like the blows of a closing ring.
        var mostAtOnce: Int? {
            switch self {
            case .lock, .snarl, .petrify: nil
            case .stirBlack, .stirRed, .placeBlack, .placeRed: 2
            default: voiceRank == nil ? 1 : nil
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

    /// The music making room, in seconds and decibels.
    nonisolated struct Duck {
        let level: Float
        let start: TimeInterval
        let end: TimeInterval

        init(to level: Float, from start: TimeInterval, until end: TimeInterval) {
            self.level = level
            self.start = start
            self.end = end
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

    /// The field fought on, which picks what is heard around it. Set it before `place`.
    var field = Field.Place.span {
        didSet { sounds?.bed = field.ambience }
    }

    /// Ends once every sound can be played. For tests.
    private(set) var loading: Task<Void, Never>?

    private var sounds: SoundEngine?
    private let haptics = Haptics()
    private var lastCast: ContinuousClock.Instant?
    private var lastAim: ContinuousClock.Instant?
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

    /// - Parameter delay: For what belongs to something that happens later on the board.
    func play(_ sound: Sound, after delay: TimeInterval = 0) {
        switch sound {
        case .aim:
            // A quick finger crosses many squares, and shouldn't sound like a ratchet.
            guard lastAim.map({ .now - $0 > .milliseconds(55) }) ?? true else { return }
            lastAim = .now
            start(sound, after: delay)
        case .placeBlack, .placeRed:
            start(sound == .placeBlack ? .stirBlack : .stirRed, after: delay)
            start(sound, after: delay + BoardTiming.fall)
        case .freed:
            // A skill that frees someone has to strike first.
            let isBySkill = lastCast.map { .now - $0 < .milliseconds(100) } ?? false
            start(sound, after: delay + (isBySkill ? BoardTiming.cast : 0))
        default: start(sound, after: delay)
        }
    }

    /// Lets a fighter be heard. Call it as the clip starts, as often as clips do: only the few that
    /// matter most are played, and never the same take twice in a row.
    /// - Parameters:
    ///   - pan: Where on screen, from -1 on the left to 1 on the right.
    ///   - distance: 0 right in front of the camera, 1 at the edge of hearing.
    func voice(_ voice: Voice, of model: UnitModel?, pan: Float = 0, distance: Float = 0) {
        guard let (sound, rate) = model.flatMap(voice.sound),
              voice.chance == 1 || .random(in: 0..<1) < voice.chance
        else { return }
        let distance = min(max(distance, 0), 1)
        // A smaller body's roar runs faster and would break out too early.
        let delay = voice == .roar ? max(0, BoardTiming.cast * Double(1 - 1 / rate)) : 0
        guard start(sound, after: delay, rate: rate, pan: pan, distance: distance) else { return }
        if let (sound, delay) = model.flatMap(voice.body) {
            start(sound, after: delay, pan: pan, distance: distance)
        }
    }

    /// Returns false for a voice that greater ones left no room for. Then the hand doesn't feel it either.
    @discardableResult
    private func start(
        _ sound: Sound, after delay: TimeInterval, rate: Float = 1, pan: Float = 0, distance: Float = 0
    ) -> Bool {
        if sound.endsTurnClock { stop(.hurry) }
        let take = nextTake(of: sound)
        if UserDefaults.standard.isOn(StorageKey.sounds), let take {
            let isHeard = sounds?.play(take, of: sound, after: delay, rate: rate, pan: pan, distance: distance)
            if isHeard == false, sound.voiceRank != nil { return false }
        }
        // What is far away is heard, not felt.
        if UserDefaults.standard.isOn(StorageKey.haptics), distance < 0.5 {
            haptics.play(sound, after: delay)
            if sound.rumbles, let take { haptics.rumble(Envelope(of: take, rate: rate), like: sound, after: delay) }
        }
        return true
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
        lastCast = .now
        play(sound)
    }

    /// The closing fighter lands and the ring tightens as the captured turn to stone one by one. Then
    /// the ground changes hands: it mends for the Vigil, splits and burns for the Brood, and the whole
    /// side is heard.
    /// Announces a match point too.
    /// - Parameter isPlaced: Whether a placed fighter closed the ring. A skill has its own sound.
    func play(_ impact: Impact, isLoss: Bool, isPlaced: Bool) {
        let hit = playCapture(impact, isLoss: isLoss, isPlaced: isPlaced)
        if impact.isMatchPoint { play(.matchPoint, after: hit + 0.8) }
    }

    /// The winning capture, and then the result.
    /// - Parameter isFullField: Nobody has a square left. The horn says so before the result does.
    func playEnd(_ impact: Impact?, isLoss: Bool, isPlaced: Bool, isFullField: Bool = false) {
        let hit = impact.map { playCapture($0, isLoss: false, isPlaced: isPlaced) }
        let result = hit.map { $0 + 0.9 } ?? 0
        if isFullField { play(.fullField, after: result) }
        play(isLoss ? .lose : .win, after: result + (isFullField ? 2.5 : 0))
    }

    /// Returns when the ground changes hands.
    @discardableResult
    private func playCapture(_ impact: Impact, isLoss: Bool, isPlaced: Bool) -> TimeInterval {
        stop(.hurry)
        let isVigil = impact.player == .black
        if isPlaced { play(isVigil ? .placeBlack : .placeRed) }
        let timing = BoardTiming.capture(stones: impact.stones, isPlaced: isPlaced)
        if UserDefaults.standard.isOn(StorageKey.sounds) {
            for (index, time) in timing.dims.enumerated() {
                // Each a little higher than the last, so the ring is heard to tighten.
                sounds?.play(isVigil ? .lock : .snarl, after: time, rate: 1 + 0.03 * Float(index))
                // Three bodies turning to stone are as much as anyone can tell apart.
                if index < 3 { sounds?.play(.petrify, after: time) }
            }
            sounds?.play(isVigil ? .captureBlack : .captureRed, after: timing.hit)
            sounds?.play(isVigil ? .rallyBlack : .rallyRed, after: timing.hit)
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
        guard let sounds = SoundEngine(place: place, bed: field.ambience) else { return }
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

extension Field.Place {
    /// What is heard around the field when nobody moves.
    nonisolated var ambience: String {
        switch self {
        case .span: "ambience-fog"
        case .lake: "ambience-lake"
        case .nave: "ambience-nave"
        case .crown: "ambience-storm"
        case .causeway: "ambience-sea"
        case .pyre: "ambience-match"
        case .hill: "ambience-menu"
        }
    }
}

extension Logger {
    nonisolated static let audio = Logger(subsystem: "com.syazwan12301.dots", category: "audio")
}
