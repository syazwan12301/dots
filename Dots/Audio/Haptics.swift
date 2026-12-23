import CoreHaptics
import OSLog
import UIKit

/// What each moment feels like. Devices without the hardware for it get a plain tap or nothing.
final class Haptics {
    private var engine: CHHapticEngine?
    private var ticking: (any CHHapticPatternPlayer)?
    private var upcoming: [(start: ContinuousClock.Instant, player: any CHHapticPatternPlayer)] = []
    private let canPlayPatterns = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)

    func play(_ sound: Feedback.Sound, after delay: TimeInterval = 0) {
        let player = play(Self.score(for: sound), after: delay)
        if sound == .hurry { ticking = player }
    }

    /// A light tap as each of the captured turns to stone, then one heavy hit as the ground changes hands.
    func playCapture(dims: [TimeInterval], hit: TimeInterval, by player: Player) {
        var score = Score()
        for time in dims { score.tap(at: time, 0.45, sharpness: 0.75) }
        score.tap(at: hit, 1, sharpness: 0.25)
        if player == .black {
            // Stone climbs, then settles.
            score.hum(at: hit + 0.02, for: 0.9, 0.55, sharpness: 0.3, fades: true)
            score.tap(at: hit + 1.02, 0.5, sharpness: 0.2)
        } else {
            // The ground splits after the blow.
            for (time, strength) in [(0.09, 0.7), (0.16, 0.5), (0.27, 0.35)] {
                score.tap(at: hit + time, Float(strength), sharpness: 0.9)
            }
            score.hum(at: hit + 0.02, for: 0.35, 0.45, sharpness: 0.4, fades: true)
        }
        play(score, after: 0)
    }

    func stop(_ sound: Feedback.Sound) {
        guard sound == .hurry else { return }
        try? ticking?.stop(atTime: CHHapticTimeImmediate)
        ticking = nil
    }

    func cancelUpcoming() {
        for (start, player) in upcoming where start > .now {
            try? player.stop(atTime: CHHapticTimeImmediate)
        }
        upcoming = []
    }

    func pause() {
        cancelUpcoming()
        engine?.stop()
    }

    @discardableResult
    private func play(_ score: Score, after delay: TimeInterval) -> (any CHHapticPatternPlayer)? {
        guard canPlayPatterns else {
            // iPads have no motor and ignore this.
            (score.isHeavy ? heavy : light).impactOccurred()
            return nil
        }
        do {
            let engine = try engine ?? makeEngine()
            self.engine = engine
            // Does nothing if it is running. The system stops it now and then.
            try engine.start()
            let player = try engine.makePlayer(with: score.pattern())
            try player.start(atTime: delay > 0 ? engine.currentTime + delay : CHHapticTimeImmediate)
            if delay > 0 {
                upcoming.removeAll { $0.start < .now }
                upcoming.append((.now + .seconds(delay), player))
            }
            return player
        } catch {
            Logger.audio.error("Couldn't play a haptic: \(error)")
            // Start afresh next time.
            engine = nil
            return nil
        }
    }

    private func makeEngine() throws -> CHHapticEngine {
        let engine = try CHHapticEngine()
        engine.playsHapticsOnly = true
        return engine
    }

    // MARK: Scores

    /// Taps and hums on a timeline.
    private struct Score {
        private var events: [CHHapticEvent] = []
        private var swell: [CHHapticParameterCurve] = []
        private(set) var isHeavy = false

        mutating func tap(at time: TimeInterval, _ strength: Float, sharpness: Float) {
            isHeavy = isHeavy || strength > 0.75
            events.append(CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: strength),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
                ],
                relativeTime: time
            ))
        }

        mutating func hum(
            at time: TimeInterval, for duration: TimeInterval, _ strength: Float, sharpness: Float, fades: Bool = false
        ) {
            var parameters = [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: strength),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ]
            if fades {
                parameters.append(CHHapticEventParameter(parameterID: .sustained, value: 0))
                parameters.append(CHHapticEventParameter(parameterID: .decayTime, value: Float(duration)))
            }
            events.append(CHHapticEvent(
                eventType: .hapticContinuous, parameters: parameters, relativeTime: time, duration: duration
            ))
        }

        /// Grows from almost nothing to full strength by the given time.
        mutating func swell(until time: TimeInterval) {
            swell.append(CHHapticParameterCurve(
                parameterID: .hapticIntensityControl,
                controlPoints: [
                    .init(relativeTime: 0, value: 0.1),
                    .init(relativeTime: time * 0.7, value: 0.5),
                    .init(relativeTime: time, value: 1),
                ],
                relativeTime: 0
            ))
        }

        func pattern() throws -> CHHapticPattern {
            try CHHapticPattern(events: events, parameterCurves: swell)
        }
    }

    /// Times follow the sounds: a tap falls where its sound does.
    private static func score(for sound: Feedback.Sound) -> Score {
        var score = Score()
        switch sound {
        case .tap, .back: score.tap(at: 0, 0.4, sharpness: 0.7)
        case .confirm: score.tap(at: 0, 0.7, sharpness: 0.45)
        case .denied:
            score.tap(at: 0, 0.5, sharpness: 0.2)
            score.tap(at: 0.09, 0.35, sharpness: 0.2)
        case .stirBlack, .stirRed: score.tap(at: 0, 0.25, sharpness: 0.5)
        case .placeBlack:
            // Boots, then the shield set down.
            score.tap(at: 0, 0.8, sharpness: 0.45)
            score.tap(at: 0.09, 0.4, sharpness: 0.75)
        case .placeRed:
            score.tap(at: 0, 0.95, sharpness: 0.15)
            score.hum(at: 0.03, for: 0.22, 0.35, sharpness: 0.05, fades: true)
        case .lock, .snarl: score.tap(at: 0, 0.45, sharpness: 0.75)
        case .captureBlack, .captureRed, .captured: score.tap(at: 0, 1, sharpness: 0.25)
        case .freed:
            // Rock cracks open and falls away.
            score.tap(at: 0, 0.85, sharpness: 0.6)
            for (time, strength) in [(0.21, 0.5), (0.49, 0.35), (0.66, 0.25)] {
                score.tap(at: time, Float(strength), sharpness: 0.8)
            }
        case .undo: score.hum(at: 0, for: 0.18, 0.35, sharpness: 0.3, fades: true)
        case .matchPoint: score.hum(at: 0, for: 1.8, 0.35, sharpness: 0, fades: true)
        case .hurry:
            // A war drum at the pace of a heart.
            for (time, strength) in [(0.0, 0.5), (0.17, 0.3), (0.5, 0.75), (0.67, 0.45)] {
                score.tap(at: time, Float(strength), sharpness: 0.1)
            }
        case .timeout:
            score.tap(at: 0, 0.9, sharpness: 0.15)
            score.hum(at: 0.02, for: 0.3, 0.5, sharpness: 0.05, fades: true)
        case .win:
            // Every shield at once, then the horn.
            score.hum(at: 0, for: 0.5, 0.4, sharpness: 0.3)
            score.swell(until: 0.5)
            score.tap(at: 0.5, 1, sharpness: 0.6)
            score.tap(at: 0.52, 1, sharpness: 0.15)
            score.hum(at: 1.25, for: 1.6, 0.35, sharpness: 0.05, fades: true)
        case .lose:
            score.hum(at: 0, for: 2.2, 0.7, sharpness: 0.05, fades: true)
        case .clone:
            for index in 0..<4 {
                score.tap(at: Double(index) * BoardTiming.summonGap, 0.6, sharpness: 0.45)
            }
        case .devour:
            score.tap(at: 0, 0.8, sharpness: 0.8)
            score.hum(at: 0.1, for: 0.35, 0.6, sharpness: 0.1, fades: true)
        case .ghost: score.hum(at: 0, for: 0.9, 0.3, sharpness: 0.6, fades: true)
        case .double:
            score.tap(at: 0, 0.7, sharpness: 0.5)
            score.tap(at: 0.15, 0.7, sharpness: 0.5)
        case .bomb:
            score.tap(at: 0, 1, sharpness: 0.6)
            score.tap(at: 0.04, 1, sharpness: 0.1)
            score.hum(at: 0.05, for: 0.8, 0.9, sharpness: 0.05, fades: true)
        case .wall:
            score.hum(at: 0, for: BoardTiming.rise - 0.02, 0.4, sharpness: 0.35)
            score.tap(at: BoardTiming.rise, 1, sharpness: 0.2)
            score.tap(at: BoardTiming.rise + 0.1, 0.4, sharpness: 0.6)
        case .twist:
            // Stone drags on stone, then seats.
            score.hum(at: 0, for: BoardTiming.twist - 0.02, 0.5, sharpness: 0.6)
            score.tap(at: BoardTiming.twist, 0.9, sharpness: 0.3)
        case .bounty:
            score.tap(at: 0, 0.4, sharpness: 1)
            // The brand comes down.
            score.tap(at: 0.34, 0.85, sharpness: 0.35)
            score.hum(at: 0.36, for: 0.4, 0.3, sharpness: 0.8, fades: true)
        case .suicide:
            score.tap(at: 0, 0.65, sharpness: 0.5)
            score.hum(at: 0.03, for: 0.8, 0.4, sharpness: 0.7, fades: true)
        case .enter:
            // Three steps of an army, the last one a halt.
            for (time, strength) in [(0.0, 0.4), (0.333, 0.6), (0.666, 1)] {
                score.tap(at: time, Float(strength), sharpness: 0.3)
            }
        case .leave: score.hum(at: 0, for: 0.5, 0.35, sharpness: 0.1, fades: true)
        case .keeper:
            score.tap(at: 0, 0.8, sharpness: 0.05)
            score.hum(at: 0.02, for: 1.2, 0.4, sharpness: 0.05, fades: true)
        }
        return score
    }
}
