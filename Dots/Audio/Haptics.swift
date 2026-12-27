import AVFoundation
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

    /// Lets the hand feel every surge of a recording, on top of the sound's own score.
    func rumble(_ envelope: Envelope, like sound: Feedback.Sound, after delay: TimeInterval) {
        // A plain tap can't follow anything.
        guard canPlayPatterns, !envelope.levels.isEmpty else { return }
        let (strength, sharpness): (Float, Float) = switch sound {
        case .roarGiant, .roarLord, .bomb, .giantBreak, .giantClimb, .giantFall: (1, 0.05)
        case .roarBrute, .roarMaw: (0.75, 0.1)
        case .roarRavener: (0.6, 0.35)
        case .roarBlack: (0.4, 0.45)
        default: (0.7, 0.05)
        }
        var score = Score()
        score.follow(envelope, strength, sharpness: sharpness)
        play(score, after: delay)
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
        guard !score.isEmpty else { return nil }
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
        var isEmpty: Bool { events.isEmpty }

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

        /// One long hum whose strength moves with the envelope.
        mutating func follow(_ envelope: Envelope, _ strength: Float, sharpness: Float) {
            hum(at: 0, for: envelope.duration, strength, sharpness: sharpness)
            // A curve holds 16 points at most, so a long sound takes several, each starting where the last ended.
            for start in stride(from: 0, to: envelope.levels.count - 1, by: 15) {
                let part = envelope.levels[start...].prefix(16)
                swell.append(CHHapticParameterCurve(
                    parameterID: .hapticIntensityControl,
                    controlPoints: part.enumerated().map {
                        .init(relativeTime: Double($0.offset) * envelope.step, value: $0.element)
                    },
                    relativeTime: Double(start) * envelope.step
                ))
            }
        }

        func pattern() throws -> CHHapticPattern {
            try CHHapticPattern(events: events, parameterCurves: swell)
        }
    }

    /// Times follow the sounds: a tap falls where its sound does.
    private static func score(for sound: Feedback.Sound) -> Score {
        var score = Score()
        let cast = BoardTiming.cast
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
            // It strains, bursts at a quarter of a second, and falls away.
            score.tap(at: 0, 0.3, sharpness: 0.8)
            score.tap(at: 0.14, 0.4, sharpness: 0.8)
            score.tap(at: 0.25, 0.95, sharpness: 0.6)
            for (time, strength) in [(0.42, 0.45), (0.62, 0.35), (0.8, 0.2)] {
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
        // Follows the roar in it.
        case .lose: break
        // Skills gather from the tap, and strike together with the board.
        case .clone:
            score.hum(at: 0, for: cast, 0.3, sharpness: 0.3)
            for index in 0..<4 {
                score.tap(at: cast + Double(index) * BoardTiming.summonGap, 0.75, sharpness: 0.45)
            }
        case .devour:
            score.hum(at: 0, for: cast, 0.5, sharpness: 0.2)
            score.tap(at: cast, 1, sharpness: 0.7)
            score.tap(at: cast + 0.04, 0.8, sharpness: 0.1)
            // It goes down.
            score.hum(at: cast + 0.26, for: 0.3, 0.55, sharpness: 0, fades: true)
        case .ghost:
            score.hum(at: 0, for: cast, 0.25, sharpness: 0.7)
            score.hum(at: cast, for: 1, 0.45, sharpness: 0.5, fades: true)
        case .double:
            score.hum(at: 0.1, for: cast - 0.1, 0.25, sharpness: 0.6)
            score.tap(at: cast, 0.9, sharpness: 0.65)
            score.tap(at: cast + 0.15, 1, sharpness: 0.5)
        case .bomb:
            // The pull and the blast follow the recording. This is the first instant.
            score.tap(at: cast, 1, sharpness: 0.6)
            score.tap(at: cast + 0.04, 1, sharpness: 0.1)
        case .wall:
            score.hum(at: 0, for: cast, 0.45, sharpness: 0.3)
            score.tap(at: cast, 1, sharpness: 0.2)
            for (time, strength) in [(0.12, 0.5), (0.24, 0.35), (0.38, 0.2)] {
                score.tap(at: cast + time, Float(strength), sharpness: 0.7)
            }
        case .twist:
            score.hum(at: 0, for: cast, 0.3, sharpness: 0.5)
            score.tap(at: cast, 0.7, sharpness: 0.4)
            // Stone drags on stone, then seats.
            score.hum(at: cast, for: BoardTiming.twist - 0.02, 0.55, sharpness: 0.6)
            score.tap(at: cast + BoardTiming.twist, 0.95, sharpness: 0.25)
        case .bounty:
            score.tap(at: 0.05, 0.35, sharpness: 1)
            // The brand comes down, and burns.
            score.tap(at: cast, 0.95, sharpness: 0.35)
            score.hum(at: cast + 0.02, for: 0.7, 0.4, sharpness: 0.9, fades: true)
        case .suicide:
            for (time, strength) in [(0.0, 0.3), (0.13, 0.4), (0.24, 0.5), (0.33, 0.6)] {
                score.tap(at: time, Float(strength), sharpness: 0.8)
            }
            score.tap(at: cast, 1, sharpness: 0.4)
            score.hum(at: cast + 0.03, for: 0.9, 0.45, sharpness: 0.3, fades: true)
        case .enter:
            // Three steps of an army, the last one a halt.
            for (time, strength) in [(0.0, 0.4), (0.333, 0.6), (0.666, 1)] {
                score.tap(at: time, Float(strength), sharpness: 0.3)
            }
        case .leave: score.hum(at: 0, for: 0.5, 0.35, sharpness: 0.1, fades: true)
        // Roars are felt through `rumble`, and the breath of an idle fighter not at all.
        case .roarBlack, .roarRavener, .roarBrute, .roarMaw, .roarGiant, .roarLord: break
        case .growlBlack, .growlRed, .effortBlack, .rallyBlack, .rallyRed, .deathBlack, .deathRed: break
        case .shieldBeat:
            score.tap(at: 0.13, 0.55, sharpness: 0.7)
            score.tap(at: 0.27, 0.7, sharpness: 0.7)
        case .hurtBlack, .hurtRed: score.tap(at: 0, 0.5, sharpness: 0.3)
        case .poleGround: score.tap(at: BoardTiming.cast, 0.7, sharpness: 0.6)
        case .fallBlack: score.tap(at: 0, 0.6, sharpness: 0.5)
        case .fallRed: score.tap(at: 0, 0.8, sharpness: 0.1)
        case .wakeBlack, .wakeRed: score.tap(at: 0.25, 0.6, sharpness: 0.7)
        case .petrify: score.tap(at: 0, 0.4, sharpness: 0.75)
        // As light as can be told apart, since it comes with every square.
        case .aim: score.tap(at: 0, 0.22, sharpness: 0.8)
        case .rim:
            for step in 0..<5 { score.tap(at: Double(step) * 0.12, 0.2 + 0.06 * Float(step), sharpness: 0.8) }
            score.tap(at: 0.6, 0.7, sharpness: 0.4)
        case .fallenHeld:
            // The bell, then two beats of a heart.
            score.tap(at: 0.15, 0.6, sharpness: 0.05)
            score.hum(at: 0.17, for: 0.5, 0.3, sharpness: 0.05, fades: true)
            score.tap(at: 0.7, 0.5, sharpness: 0.3)
            score.tap(at: 0.88, 0.3, sharpness: 0.3)
        case .fallenLost:
            score.hum(at: 0, for: 0.55, 0.3, sharpness: 0.6)
            score.tap(at: 0.6, 0.7, sharpness: 0.2)
        case .breakOut:
            // The fall follows the recording.
            score.tap(at: 0, 0.8, sharpness: 0.8)
            score.tap(at: 0.2, 0.5, sharpness: 0.8)
            score.tap(at: 0.45, 1, sharpness: 0.1)
        case .fullField, .dusk, .march:
            score.tap(at: 0, 0.8, sharpness: 0.1)
            score.hum(at: 0.05, for: 1.2, 0.3, sharpness: 0.05, fades: true)
        case .gift: score.tap(at: 0, 0.6, sharpness: 0.4)
        case .oath:
            score.tap(at: 0.5, 0.95, sharpness: 0.45)
            score.hum(at: 0.52, for: 0.8, 0.35, sharpness: 0.4, fades: true)
        case .bannerFall:
            score.tap(at: 0.35, 0.6, sharpness: 0.9)
            score.tap(at: 0.9, 0.9, sharpness: 0.15)
        case .bannerRise:
            score.tap(at: 0.45, 0.95, sharpness: 0.4)
            score.hum(at: 0.5, for: 0.9, 0.3, sharpness: 0.2, fades: true)
        case .broughtHome:
            for step in 0..<3 { score.tap(at: Double(step) * 0.5, 0.45 - 0.1 * Float(step), sharpness: 0.3) }
        case .watchPassed:
            for time in [0, 1.2] {
                score.tap(at: time, 0.7, sharpness: 0.1)
                score.hum(at: time + 0.02, for: 0.9, 0.3, sharpness: 0.05, fades: true)
            }
        case .dawn:
            score.hum(at: 0, for: 1.5, 0.35, sharpness: 0.05)
            score.swell(until: 1.5)
            score.tap(at: 1.5, 0.9, sharpness: 0.1)
            score.hum(at: 1.52, for: 2.5, 0.4, sharpness: 0.05, fades: true)
        case .nightLost:
            score.tap(at: 0, 0.9, sharpness: 0.05)
            score.hum(at: 0.02, for: 2, 0.4, sharpness: 0, fades: true)
        case .giantEyes:
            for time in [0.6, 1.7] {
                score.tap(at: time, 0.9, sharpness: 0)
                score.hum(at: time + 0.02, for: 0.4, 0.5, sharpness: 0, fades: true)
            }
        case .giantBreak:
            score.tap(at: 0.8, 0.8, sharpness: 0.1)
            score.tap(at: 1.6, 1, sharpness: 0.6)
        case .giantClimb:
            for (time, strength) in [(0.34, 0.5), (0.66, 0.5), (2.28, 0.7), (2.72, 0.9), (3.12, 1)] {
                score.tap(at: time, Float(strength), sharpness: 0.1)
            }
        case .giantFall:
            score.tap(at: 2.05, 0.8, sharpness: 0.05)
            score.tap(at: 2.4, 1, sharpness: 0.2)
        case .keeper:
            score.tap(at: 0, 0.8, sharpness: 0.05)
            score.hum(at: 0.02, for: 1.2, 0.4, sharpness: 0.05, fades: true)
        }
        return score
    }
}

/// How loud a recording is from moment to moment, from 0 to 1.
nonisolated struct Envelope {
    let levels: [Float]
    /// Seconds between two levels.
    let step: TimeInterval

    var duration: TimeInterval { step * Double(max(levels.count - 1, 1)) }

    /// - Parameter rate: How fast the recording is played.
    init(of buffer: AVAudioPCMBuffer, rate: Float = 1) {
        let width = 0.04
        step = width / Double(rate)
        let count = Int(width * buffer.format.sampleRate)
        guard let samples = buffer.floatChannelData?[0], count > 0 else {
            levels = []
            return
        }
        // Every 16th sample is plenty for a hand.
        let power = stride(from: 0, to: Int(buffer.frameLength), by: count).map { start in
            stride(from: start, to: min(start + count, Int(buffer.frameLength)), by: 16)
                .reduce(Float(0)) { $0 + samples[$1] * samples[$1] }
        }
        let most = max(power.max() ?? 0, .leastNormalMagnitude)
        levels = power.map { sqrt($0 / most) }
    }
}
