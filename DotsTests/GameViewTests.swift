#if canImport(UIKit)
import AVFoundation
import SpriteKit
import SwiftUI
import Testing
import UIKit
@testable import Dots

@Suite(.serialized)
struct GameViewTests {
    @Test func touchesMapToTheNearestIntersection() {
        let scene = GameScene(size: CGSize(width: 390, height: 800))
        for point in [Point(column: 0, row: 0), Point(column: -7, row: 4), Point(column: 900, row: -350)] {
            var location = scene.position(of: point)
            #expect(scene.point(nearest: location) == point)
            location.x += 20
            location.y -= 20
            #expect(scene.point(nearest: location) == point)
        }
    }

    @Test(arguments: Feedback.Sound.allCases.flatMap(\.files))
    func soundIsInTheApp(name: String) throws {
        let player = try #require(Feedback.player(named: name))
        #expect(player.duration > 0)
    }

    @Test(arguments: [Feedback.Sound.placeBlack, .placeRed])
    func placingNeverRepeatsTheSameTake(sound: Feedback.Sound) throws {
        var last = try #require(Feedback.shared.nextTake(of: sound))
        for _ in 0..<20 {
            let next = try #require(Feedback.shared.nextTake(of: sound))
            #expect(next !== last)
            last = next
        }
    }

    @Test func soundWithOneTakeCanRepeat() {
        #expect(Feedback.shared.nextTake(of: .bomb) != nil)
        #expect(Feedback.shared.nextTake(of: .bomb) != nil)
    }

    /// 40 bars at 90 beats per minute, with no silence or click where it repeats.
    @Test func musicFileLoopsCleanly() throws {
        let url = try #require(Bundle.main.url(forResource: "music", withExtension: "m4a"))
        let file = try AVAudioFile(forReading: url)
        #expect(file.length == 5_120_000)
        #expect(file.processingFormat.sampleRate == 48_000)

        let edge: AVAudioFrameCount = 2_400
        let start = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: edge))
        let end = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: edge))
        try file.read(into: start, frameCount: edge)
        file.framePosition = file.length - AVAudioFramePosition(edge)
        try file.read(into: end, frameCount: edge)
        #expect(end.frameLength == edge)
        for channel in 0..<Int(file.processingFormat.channelCount) {
            let first = try #require(start.floatChannelData)[channel]
            let last = try #require(end.floatChannelData)[channel]
            #expect(abs(first[0] - last[Int(edge) - 1]) < 0.02)
            for samples in [first, last] {
                #expect((0..<Int(edge)).contains { abs(samples[$0]) > 0.01 }, "the edges aren't silent")
            }
        }
    }

    /// The music's clock must keep pace with the device's across the repeat.
    @Test func musicRepeatsWithoutAPause() async throws {
        let player = try #require(Feedback.player(named: "music", type: "m4a"))
        player.numberOfLoops = -1
        player.volume = 0
        player.currentTime = player.duration - 1.5
        #expect(player.play())
        defer { player.stop() }

        func lag() async throws -> TimeInterval {
            var readings: [TimeInterval] = []
            for _ in 0..<20 {
                readings.append(player.deviceCurrentTime - player.currentTime)
                try await Task.sleep(for: .milliseconds(20))
            }
            return readings.sorted()[10]
        }
        try await Task.sleep(for: .milliseconds(400))
        let before = try await lag()
        try await Task.sleep(for: .seconds(1.5))
        #expect(player.currentTime < 5, "it has started over")
        let pause = try await lag() - before - player.duration
        print("Pause where the music repeats: \(pause * 1_000) ms")
        #expect(abs(pause) < 0.03)
    }

    @Test func musicFollowsItsSetting() {
        let defaults = UserDefaults.standard
        defer {
            defaults.removeObject(forKey: StorageKey.music)
            Feedback.shared.updateMusic()
        }
        defaults.set(true, forKey: StorageKey.music)
        Feedback.shared.updateMusic()
        #expect(Feedback.shared.isMusicPlaying)
        defaults.set(false, forKey: StorageKey.music)
        Feedback.shared.updateMusic()
        #expect(!Feedback.shared.isMusicPlaying)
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

    @Test func homeAppears() async throws {
        let defaults = UserDefaults.standard
        defaults.set(12, forKey: StorageKey.matches)
        defaults.set(8, forKey: StorageKey.wins)
        defer {
            defaults.removeObject(forKey: StorageKey.matches)
            defaults.removeObject(forKey: StorageKey.wins)
        }
        try await show(HomeView(onPlay: { _ in }, onSettings: {}), named: "1 home")
    }

    @Test func setupAppears() async throws {
        try await show(SetupView(opponent: .computer) { _ in }, named: "2 setup")
    }

    @Test func frenzySetupAppears() async throws {
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: StorageKey.frenzy)
        defer { defaults.removeObject(forKey: StorageKey.frenzy) }
        try await show(SetupView(opponent: .friend) { _ in }, named: "2 setup frenzy")
    }

    @Test func frenzyMatchShowsTheTimer() async throws {
        let model = GameModel(options: MatchOptions(
            opponent: .friend, skills: Skill.allCases, turnLimit: .seconds(4)))
        defer { model.stop() }
        play(capture, on: model)
        try await show(GameView(model: model, onSettings: {}, onExit: {}), named: "4 match frenzy")
    }

    @Test func missedTurnIsShown() async throws {
        let model = GameModel(options: MatchOptions(
            opponent: .friend, skills: Skill.allCases, turnLimit: .milliseconds(900)))
        defer { model.stop() }
        play(Array(capture.prefix(7)), on: model)
        try await show(GameView(model: model, onSettings: {}, onExit: {}), named: "4 match missed")
        #expect(model.lastTurnWasMissed)
    }

    @Test func newMatchAppears() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend))
        try await show(GameView(model: model, onSettings: {}, onExit: {}), named: "3 new match")
    }

    @Test func matchShowsACapture() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 5))
        play(capture, on: model)
        #expect(model.board.score(for: .black) == 1)
        try await show(GameView(model: model, onSettings: {}, onExit: {}), named: "4 match")
    }

    @Test func resultAppears() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 1))
        play(capture, on: model)
        #expect(model.board.winner == .black)
        try await show(GameView(model: model, onSettings: {}, onExit: {}), named: "5 result")
    }

    @Test func settingsAppear() async throws {
        try await show(SettingsView(), named: "6 settings")
    }

    @Test func rulesAppear() async throws {
        try await show(RulesView(), named: "7 rules")
    }

    @Test func skillsAppear() async throws {
        let defaults = UserDefaults.standard
        defaults.set(Loadout(skills: [.devour, .ghost]).rawValue, forKey: StorageKey.skills)
        defer { defaults.removeObject(forKey: StorageKey.skills) }
        try await show(SkillsView(), named: "9 skills")
    }

    /// Red has a ghost, and black has just used Clone.
    @Test func matchShowsSkills() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, skills: Skill.allCases))
        play(Array(capture.prefix(7)), on: model)
        model.use(.ghost, at: Point(column: 0, row: 0))
        #expect(model.board.ghosts.count == 1)
        play([(3, 3), (-3, 3), (0, -4)], on: model)
        model.use(.clone)
        #expect(model.recentSkill == .clone)
        try await show(GameView(model: model, onSettings: {}, onExit: {}), named: "9 skills match")
    }

    /// Shows a wall, a bounty and the marks for picking a box.
    @Test func newSkillsAreDrawn() async throws {
        var board = Board(target: 50, skills: [.wall, .bounty, .twist])
        for (column, row) in capture { board.place(at: Point(column: column, row: row)) }
        board.use(.wall, at: Point(column: 2, row: -1))
        board.place(at: Point(column: 3, row: 1))
        board.use(.bounty, at: Point(column: 3, row: 1))
        board.place(at: Point(column: 3, row: 2))
        let scene = GameScene(size: CGSize(width: 390, height: 800))
        scene.show(board, acceptsMoves: true)
        try await show(
            SpriteView(scene: scene).ignoresSafeArea()
                .onAppear { scene.showTargets(board.targets(for: .twist), small: true) },
            named: "9 skills new")
    }

    /// Dots that turn or disappear must not leave anything behind on screen.
    @Test func boardMatchesAfterTwistAndBomb() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 50, skills: [.twist, .bomb, .wall]))
        play([(0, -1), (1, -1), (0, 1), (4, 4)], on: model)
        model.use(.wall, at: Point(column: -1, row: 0))
        play([(5, 0)], on: model)
        let match = GameView(model: model, onSettings: {}, onExit: {})
        try await show(match, named: "9 skills after twist") {
            model.use(.twist, at: Point(column: 0, row: 0))
        }
        #expect(model.board.dot(at: Point(column: 1, row: 0)) == .black)
        #expect(model.board.walls == [Point(column: 0, row: -1)])
        play([(5, 1)], on: model)
        try await show(match, named: "9 skills after bomb") {
            model.use(.bomb, at: Point(column: 1, row: 1))
        }
        #expect(model.board.dots.count == 4)
    }

    @Test func playingAgainRecentersTheCamera() {
        let scene = GameScene(size: CGSize(width: 390, height: 800))
        var board = Board()
        board.place(at: Point(column: 30, row: 0))
        scene.show(board, acceptsMoves: true)
        #expect(scene.camera?.position != .zero)
        scene.show(Board(), acceptsMoves: true)
        #expect(scene.camera?.position == .zero)
    }

    @Test func cameraFollowsSkillsUsedOutOfView() {
        let scene = GameScene(size: CGSize(width: 390, height: 800))
        var board = Board(skills: Skill.allCases)
        let far = Point(column: 30, row: 0)
        board.place(at: far)
        board.place(at: Point(column: 0, row: 0))
        board.place(at: Point(column: 1, row: 5))
        scene.show(board, acceptsMoves: true)
        #expect(scene.camera?.position != scene.position(of: far))
        board.use(.devour, at: far)
        scene.show(board, acceptsMoves: true)
        #expect(scene.camera?.position == scene.position(of: far))
    }

    @Test func targetsAreMarked() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, skills: Skill.allCases))
        play(capture, on: model)
        let scene = GameScene(size: CGSize(width: 390, height: 800))
        scene.show(model.board, acceptsMoves: true)
        try await show(
            SpriteView(scene: scene).ignoresSafeArea()
                .onAppear { scene.showTargets(model.board.targets(for: .devour)) },
            named: "9 skills targets")
    }

    @Test(arguments: 1...4)
    func laterRulesAppear(page: Int) async throws {
        try await show(RulesPages(page: page), named: "7 rules \(page + 1)")
    }

    /// A match that has outgrown the screen.
    @Test func longMatchFitsWhenZoomedOut() async throws {
        var board = Board(target: 50)
        for _ in 0..<90 {
            let move = await Task.detached { [board] in
                ComputerPlayer.bestMove(on: board, level: .easy)
            }.value
            board.place(at: try #require(move))
        }
        let scene = GameScene(size: CGSize(width: 390, height: 800))
        scene.show(board, acceptsMoves: true)
        try await show(
            SpriteView(scene: scene).ignoresSafeArea().onAppear { scene.showAllDots() },
            named: "8 long match")
    }

    /// Black closes a loop on its fourth dot.
    private let capture = [(0, -1), (0, 0), (-1, 0), (-1, 1), (1, 0), (1, 1), (0, 1), (0, 2)]

    private func play(_ moves: [(Int, Int)], on model: GameModel) {
        for (column, row) in moves { model.place(at: Point(column: column, row: row)) }
    }

    /// Puts a view on screen. Set SNAPSHOT_DIR to save what it looks like.
    private func show(
        _ view: some View, named name: String, change: (() -> Void)? = nil
    ) async throws {
        let windowScene = try #require(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: windowScene)
        window.overrideUserInterfaceStyle = .light
        window.rootViewController = UIHostingController(rootView: view)
        window.makeKeyAndVisible()
        if let change {
            // Let the view settle, so the change is animated.
            try await Task.sleep(for: .milliseconds(500))
            change()
        }
        try await Task.sleep(for: .seconds(1.5))

        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        #expect(image.size == window.bounds.size)
        let environment = ProcessInfo.processInfo.environment
        if let directory = environment["SNAPSHOT_DIR"] {
            let device = environment["SIMULATOR_DEVICE_NAME"] ?? "device"
            try image.pngData()?.write(
                to: URL(filePath: directory).appending(path: "\(device) \(name).png"))
        }
    }
}
#endif
