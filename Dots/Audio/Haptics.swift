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

    /// A light tap as each stone goes dark, then the floor gives way under one heavy hit.
    func playCapture(dims: [TimeInterval], hit: TimeInterval, by player: Player) {
        var score = Score()
        for time in dims { score.tap(at: time, 0.45, sharpness: 0.75) }
        score.tap(at: hit, 1, sharpness: 0.25)
        if player == .black {
            // Water closes over it.
            score.hum(at: hit + 0.02, for: 0.5, 0.6, sharpness: 0.05, fades: true)
        } else {
            // The plates crack after the blow.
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
        case .placeBlack: score.tap(at: 0, 0.75, sharpness: 0.55)
        case .placeRed:
            score.tap(at: 0, 0.65, sharpness: 0.3)
            score.hum(at: 0.02, for: 0.12, 0.25, sharpness: 0.1, fades: true)
        case .dim: score.tap(at: 0, 0.45, sharpness: 0.75)
        case .captureBlack, .captureRed, .captured: score.tap(at: 0, 1, sharpness: 0.25)
        case .freed:
            for (index, strength) in [Float(0.3), 0.45, 0.6].enumerated() {
                score.tap(at: Double(index) * 0.09, strength, sharpness: 0.6)
            }
        case .undo: score.hum(at: 0, for: 0.18, 0.35, sharpness: 0.3, fades: true)
        case .matchPoint:
            for time in [0.0, 0.16, 0.9, 1.06] { score.tap(at: time, 0.6, sharpness: 0.1) }
        case .hurry:
            for (time, strength) in [(0.0, 0.35), (0.34, 0.45), (0.6, 0.55), (0.8, 0.7)] {
                score.tap(at: time, Float(strength), sharpness: 0.5)
            }
        case .timeout:
            score.tap(at: 0, 0.9, sharpness: 0.15)
            score.hum(at: 0.02, for: 0.3, 0.5, sharpness: 0.05, fades: true)
        case .win:
            score.hum(at: 0, for: 0.8, 0.6, sharpness: 0.15)
            score.swell(until: 0.8)
            score.tap(at: 0.8, 1, sharpness: 0.4)
            score.hum(at: 0.82, for: 0.9, 0.5, sharpness: 0.1, fades: true)
        case .lose:
            score.tap(at: 0, 0.9, sharpness: 0.1)
            score.hum(at: 0.02, for: 1.1, 0.5, sharpness: 0, fades: true)
        case .clone:
            for index in 0..<4 { score.tap(at: Double(index) * 0.09, 0.55, sharpness: 0.6) }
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
            score.hum(at: 0, for: 0.32, 0.4, sharpness: 0.35)
            score.tap(at: 0.34, 1, sharpness: 0.2)
        case .twist:
            for index in 0..<7 { score.tap(at: Double(index) * 0.055, 0.35, sharpness: 0.8) }
            score.tap(at: 0.45, 0.85, sharpness: 0.35)
        case .bounty:
            score.tap(at: 0, 0.7, sharpness: 0.9)
            score.tap(at: 0.12, 0.4, sharpness: 1)
        case .suicide:
            score.tap(at: 0, 0.6, sharpness: 1)
            score.hum(at: 0.03, for: 0.4, 0.4, sharpness: 0.2, fades: true)
        case .enter:
            score.hum(at: 0, for: 0.9, 0.4, sharpness: 0.1)
            score.swell(until: 0.9)
            score.tap(at: 0.9, 0.85, sharpness: 0.15)
        case .leave: score.hum(at: 0, for: 0.5, 0.35, sharpness: 0.1, fades: true)
        case .keeper:
            score.tap(at: 0, 0.8, sharpness: 0.05)
            score.hum(at: 0.02, for: 1.2, 0.4, sharpness: 0.05, fades: true)
        }
        return score
    }
}
