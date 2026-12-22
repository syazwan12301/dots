import AVFoundation
import UIKit

/// Names of values kept between launches.
enum StorageKey {
    static let sounds = "sounds"
    static let music = "music"
    static let haptics = "haptics"
    static let target = "target"
    static let level = "level"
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
    enum Sound: String, CaseIterable {
        case tap
        case placeBlack = "place-black"
        case placeRed = "place-red"
        case capture, captured, win, lose
    }

    static let shared = Feedback()

    private var players: [Sound: AVAudioPlayer] = [:]
    private var music: AVAudioPlayer?
    private let impact = UIImpactFeedbackGenerator(style: .light)
    private let notification = UINotificationFeedbackGenerator()

    private init() {
        // Ambient audio follows the silent switch and mixes with other apps.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        for sound in Sound.allCases {
            players[sound] = Self.player(named: sound.rawValue)
            players[sound]?.prepareToPlay()
        }
        music = Self.player(named: "music")
        music?.numberOfLoops = -1
        music?.volume = 0.35
    }

    static func player(named name: String) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { return nil }
        return try? AVAudioPlayer(contentsOf: url)
    }

    func play(_ sound: Sound) {
        if UserDefaults.standard.isOn(StorageKey.sounds), let player = players[sound] {
            player.currentTime = 0
            player.play()
        }
        guard UserDefaults.standard.isOn(StorageKey.haptics) else { return }
        switch sound {
        case .tap, .placeBlack, .placeRed: impact.impactOccurred()
        case .capture, .win: notification.notificationOccurred(.success)
        case .captured, .lose: notification.notificationOccurred(.warning)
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
