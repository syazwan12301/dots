#if canImport(UIKit)
import AVFoundation
import Testing
@testable import Dots

@Suite(.serialized)
struct FeedbackTests {
    @Test(arguments: Feedback.Sound.allCases.flatMap(\.files))
    func soundIsInTheApp(name: String) throws {
        let url = try #require(Bundle.main.url(forResource: name, withExtension: "m4a"))
        let file = try AVAudioFile(forReading: url)
        #expect(file.length > 0)
        #expect(file.processingFormat.sampleRate == 48_000)
    }

    @Test(arguments: [Feedback.Sound.placeBlack, .placeRed])
    func placingNeverRepeatsTheSameTake(sound: Feedback.Sound) async throws {
        await Feedback.shared.loading?.value
        var last = try #require(Feedback.shared.nextTake(of: sound))
        for _ in 0..<20 {
            let next = try #require(Feedback.shared.nextTake(of: sound))
            #expect(next !== last)
            last = next
        }
    }

    @Test func everySoundLoads() async {
        await Feedback.shared.loading?.value
        for sound in Feedback.Sound.allCases {
            // Twice, since a sound with one take must be able to repeat.
            #expect(Feedback.shared.nextTake(of: sound) != nil)
            #expect(Feedback.shared.nextTake(of: sound) != nil)
        }
    }

    @Test func everyFighterHasAVoice() {
        for model in UnitModel.fighters {
            for voice in Voice.allCases where voice != .effort {
                #expect(voice.sound(of: model)?.sound.voiceRank != nil, "\(model) \(voice)")
            }
        }
        #expect(Voice.roar.sound(of: .giant)?.sound == .roarGiant)
        #expect(Voice.death.sound(of: .giant) == nil)
        #expect(Voice.roar.sound(of: .wall(0)) == nil)
        for trial in Trial.all { #expect(Voice.roar.sound(of: .lord(trial.id))?.sound == .roarLord) }
    }

    /// The board shows the blow at `BoardTiming.cast`, so that is where the loudest moment has to be. A
    /// gather that is louder would be taken for it.
    @Test(arguments: [Feedback.Sound.devour, .bomb, .wall, .suicide, .roarBrute, .roarBlack])
    func soundStrikesWithTheBoard(sound: Feedback.Sound) async throws {
        await Feedback.shared.loading?.value
        let envelope = Envelope(of: try #require(Feedback.shared.nextTake(of: sound)))
        let before = envelope.levels.prefix(Int(BoardTiming.cast / envelope.step) - 1)
        #expect((before.max() ?? 1) < 0.7)
        #expect(envelope.levels.max() == 1)
    }

    /// What the other beats of these are drawn and felt by.
    @Test(arguments: [(Feedback.Sound.breakOut, 0.45), (.oath, 0.5), (.bannerRise, 0.45), (.giantFall, 2)])
    func soundIsLoudestAtItsBeat(sound: Feedback.Sound, beat: TimeInterval) async throws {
        await Feedback.shared.loading?.value
        let envelope = Envelope(of: try #require(Feedback.shared.nextTake(of: sound)))
        let peak = try #require(envelope.levels.firstIndex(of: 1))
        #expect(abs(Double(peak) * envelope.step - beat) < 0.2)
    }

    @Test func onlySoundsThatBelongTogetherPileUp() {
        for sound in [Feedback.Sound.lock, .snarl, .petrify, .roarBlack] { #expect(sound.mostAtOnce == nil) }
        for sound in [Feedback.Sound.aim, .captureBlack, .rim, .dawn] { #expect(sound.mostAtOnce == 1) }
    }

    @Test func envelopeFollowsTheSound() throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 2))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000))
        buffer.frameLength = 48_000
        let samples = try #require(buffer.floatChannelData)
        for index in 0..<48_000 { samples[0][index] = index < 24_000 ? 0.1 : 0.4 }
        let envelope = Envelope(of: buffer, rate: 2)
        #expect(abs(envelope.duration - 0.48) < 0.03)
        #expect(abs((envelope.levels.first ?? 0) - 0.25) < 0.01)
        #expect(envelope.levels.last == 1)
    }

    /// The music is 40 bars at 90 beats per minute. None may click or fall silent where it repeats.
    @Test(arguments: [("music", 5_120_000), ("ambience-menu", 1_248_000)]
        + Set(Field.Place.allCases.map(\.ambience)).subtracting(["ambience-menu"]).sorted().map { ($0, 1_248_000) })
    func loopingFileHasCleanEdges(name: String, length: Int) async throws {
        let url = try #require(Bundle.main.url(forResource: name, withExtension: "m4a"))
        let buffer = try #require(try await SoundEngine.read(url))
        #expect(Int(buffer.frameLength) == length)
        #expect(buffer.format.sampleRate == 48_000)
        let channels = try #require(buffer.floatChannelData)
        for channel in 0..<2 {
            let samples = UnsafeBufferPointer(start: channels[channel], count: Int(buffer.frameLength))
            #expect(abs(samples[0] - samples[samples.count - 1]) < 0.02)
            for edge in [samples.prefix(2_400), samples.suffix(2_400)] {
                #expect(edge.contains { abs($0) > 0.0005 }, "the edges aren't silent")
            }
        }
    }

    /// Plays past the end without a device, and compares what comes out with the file.
    @Test func musicRepeatsOnTheExactSample() async throws {
        let url = try #require(Bundle.main.url(forResource: "music", withExtension: "m4a"))
        let music = try #require(try await SoundEngine.read(url))
        let engine = AVAudioEngine()
        try engine.enableManualRenderingMode(.offline, format: music.format, maximumFrameCount: 4_096)
        let loop = SoundLoop(in: engine, to: engine.mainMixerNode, format: music.format)
        loop.buffer = music
        loop.level.value = 0
        loop.apply(gain: 0)
        try engine.start()
        defer { engine.stop() }
        loop.play()

        let input = try #require(music.floatChannelData)
        let output = try #require(AVAudioPCMBuffer(pcmFormat: music.format, frameCapacity: 4_096))
        let length = Int(music.frameLength)
        var position = 0
        var worst: Float = 0
        while position < length + 48_000 {
            let status = try engine.renderOffline(4_096, to: output)
            try #require(status == .success)
            let samples = try #require(output.floatChannelData)
            // The mixer may ease in at the very start, so only the seam is judged.
            if position > length - 48_000 {
                for index in 0..<Int(output.frameLength) {
                    worst = max(worst, abs(samples[0][index] - input[0][(position + index) % length]))
                }
            }
            position += Int(output.frameLength)
        }
        #expect(worst < 0.001, "off by \(worst) near the seam")
    }

    @Test func levelsArriveAndStay() {
        var glide = Glide(value: -60)
        glide.target = 0
        for _ in 0..<600 { glide.advance(by: 1 / 60) }
        #expect(glide.value == 0)
        #expect(glide.isSettled)
    }

    @Test func musicFollowsItsSetting() async throws {
        let defaults = UserDefaults.standard
        defer {
            defaults.removeObject(forKey: StorageKey.music)
            Feedback.shared.updateMusic()
        }
        await Feedback.shared.loading?.value
        for isOn in [true, false] {
            defaults.set(isOn, forKey: StorageKey.music)
            Feedback.shared.updateMusic()
            // It fades, so give it a moment.
            for _ in 0..<100 where Feedback.shared.isMusicPlaying != isOn {
                try await Task.sleep(for: .milliseconds(50))
            }
            #expect(Feedback.shared.isMusicPlaying == isOn)
        }
    }

    @Test(arguments: [(true, AVAudioSession.Category.playback), (false, .ambient)])
    func silentModeSettingPicksTheAudioCategory(isOn: Bool, category: AVAudioSession.Category) {
        let defaults = UserDefaults.standard
        defer {
            defaults.removeObject(forKey: StorageKey.silentMode)
            Feedback.shared.updateSession()
        }
        defaults.set(isOn, forKey: StorageKey.silentMode)
        Feedback.shared.updateSession()
        #expect(AVAudioSession.sharedInstance().category == category)
    }
}
#endif
