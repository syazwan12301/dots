import AVFoundation
import OSLog
import UIKit

/// Names of values kept between launches.
enum StorageKey {
    static let sounds = "sounds"
    static let music = "music"
    static let silentMode = "silentMode"
    static let haptics = "haptics"
    static let target = "target"
    static let level = "level"
    static let frenzy = "frenzy"
    static let skills = "skills"
    static let redSkills = "redSkills"
    static let matches = "matches"
    static let wins = "wins"
}

extension UserDefaults {
    /// Settings are on until the player turns them off.
    func isOn(_ key: String) -> Bool {
        object(forKey: key) as? Bool ?? true
    }
}

/// Plays sounds, music and haptics, following the player's settings.
final class Feedback {
    nonisolated enum Sound: String, CaseIterable {
        case tap
        case placeBlack = "place-black"
        case placeRed = "place-red"
        case capture, captured, win, lose
        case clone, devour, ghost, double, bomb, wall, twist, bounty, suicide
        case timeout

        /// Sounds heard every turn have several takes, so they don't grow tiresome.
        var files: [String] {
            switch self {
            case .placeBlack, .placeRed: (1...4).map { "\(rawValue)-\($0)" }
            default: [rawValue]
            }
        }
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

    static let shared = Feedback()

    private var players: [Sound: [AVAudioPlayer]] = [:]
    private var lastPlayers: [Sound: AVAudioPlayer] = [:]
    private var music: AVAudioPlayer?
    private let impact = UIImpactFeedbackGenerator(style: .light)
    private let notification = UINotificationFeedbackGenerator()

    private init() {
        updateSession()
        for sound in Sound.allCases {
            let takes = sound.files.compactMap { Self.player(named: $0) }
            takes.forEach { $0.prepareToPlay() }
            players[sound] = takes
        }
        // The file is cut to whole bars, with its last note ringing over the
        // start, so it repeats without a gap.
        music = Self.player(named: "music", type: "m4a")
        music?.numberOfLoops = -1
        music?.volume = 0.8
    }

    var isMusicPlaying: Bool { music?.isPlaying ?? false }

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
            Logger(subsystem: "com.syazwan12301.dots", category: "audio")
                .error("Couldn't set up audio: \(error)")
        }
    }

    static func player(named name: String, type: String = "wav") -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: type) else { return nil }
        return try? AVAudioPlayer(contentsOf: url)
    }

    /// Any take but the one played last, unless it is the only one.
    func nextTake(of sound: Sound) -> AVAudioPlayer? {
        let takes = players[sound] ?? []
        let player = takes.filter { $0 !== lastPlayers[sound] }.randomElement() ?? takes.first
        lastPlayers[sound] = player
        return player
    }

    func play(_ sound: Sound) {
        if UserDefaults.standard.isOn(StorageKey.sounds), let player = nextTake(of: sound) {
            player.currentTime = 0
            player.play()
        }
        guard UserDefaults.standard.isOn(StorageKey.haptics) else { return }
        switch sound {
        case .capture, .win: notification.notificationOccurred(.success)
        case .captured, .lose, .timeout, .bomb: notification.notificationOccurred(.warning)
        default: impact.impactOccurred()
        }
    }

    /// Starts or stops the music to match the setting. Leaves other apps' audio alone.
    func updateMusic() {
        let session = AVAudioSession.sharedInstance()
        if UserDefaults.standard.isOn(StorageKey.music), !session.secondaryAudioShouldBeSilencedHint {
            music?.play()
        } else {
            music?.pause()
        }
    }

    func pauseMusic() {
        music?.pause()
    }
}
