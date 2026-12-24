#if canImport(UIKit)
import Metal
import SwiftUI
import Testing
import UIKit
@testable import Dots

/// Puts whole screens in a window. Set SNAPSHOT_DIR to save what they look like.
@Suite(.serialized)
struct GameViewTests {
    // MARK: Menus

    @Test func homeAppears() async throws {
        try await showMenu([], named: "1 home")
    }

    @Test func trialsAppear() async throws {
        try await showMenu([.trials], named: "2 trials")
    }

    @Test(arguments: [MatchOptions.Opponent.friend, .computer])
    func setupAppears(opponent: MatchOptions.Opponent) async throws {
        try await showMenu([.setup(opponent)], named: "2 setup \(opponent)")
    }

    @Test func skillsAppear() async throws {
        try await showMenu([.skills(.black)], named: "9 skills")
    }

    @Test func settingsAppear() async throws {
        try await showMenu([.settings], named: "6 settings")
    }

    @Test func rulesAppear() async throws {
        try await showMenu([.rules], named: "7 rules")
    }

    // MARK: Matches

    @Test func newMatchAppears() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend))
        try await showMatch(model, named: "3 new match", wait: 3)
    }

    @Test func introsAppear() async throws {
        try await showMatch(GameModel(options: MatchOptions(opponent: .friend)), named: "3 intro duel", wait: 0.8)
        let trial = try #require(Trial.all.first)
        let model = GameModel(options: MatchOptions(trial: trial, skills: Loadout.standard.skills))
        defer { model.stop() }
        try await showMatch(model, named: "3 intro trial", wait: 0.8)
    }

    @Test func matchShowsACapture() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 5))
        play(capture, on: model)
        #expect(model.board.score(for: .black) == 1)
        try await showMatch(model, named: "4 match")
    }

    @Test func frenzyMatchShowsTheTimer() async throws {
        let model = GameModel(options: MatchOptions(
            opponent: .friend, skills: Loadout.standard.skills, turnLimit: .seconds(4)))
        defer { model.stop() }
        play(capture, on: model)
        try await showMatch(model, named: "4 match frenzy")
    }

    @Test func missedTurnIsShown() async throws {
        let model = GameModel(options: MatchOptions(
            opponent: .friend, skills: Loadout.standard.skills, turnLimit: .milliseconds(900)))
        defer { model.stop() }
        // No capture yet, because the clock waits while one sinks in.
        play(Array(capture.prefix(6)), on: model)
        try await showMatch(model, named: "4 match missed")
        #expect(
            model.lastTurnWasMissed,
            "clock \(String(describing: model.clock)), paused \(model.isPaused), current \(model.board.current)")
    }

    @Test func resultAppears() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 1))
        play(capture, on: model)
        #expect(model.board.winner == .black)
        try await showMatch(model, named: "5 result", wait: 3)
    }

    @Test func pauseAppears() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend))
        play(capture, on: model)
        let stage = BoardStage()
        stage.show(model.board, acceptsMoves: false)
        stage.isResting = true
        try await show(
            ZStack {
                BoardView(stage: stage).ignoresSafeArea()
                InterfaceFrame { _ in
                    PauseView(isUnderway: true, onResume: {}, onRules: {}, onSettings: {}, onLeave: {})
                }
            }, named: "6 pause")
    }

    /// Plays First Light from the first word to the last, as a finger would.
    @Test func firstLightCanBePlayed() async throws {
        let defaults = UserDefaults.standard
        let stored = defaults.object(forKey: StorageKey.seenRules)
        defer { defaults.set(stored, forKey: StorageKey.seenRules) }
        BoardView.showsStills = true
        defer { BoardView.showsStills = false }
        let stage = BoardStage()
        stage.isHero = true
        stage.cast = .duel
        stage.hero = MenuLayout(size: UIScreen.main.bounds.size).hero(for: .trials, phase: 0)
        let window = try window(showing: UIHostingController(rootView: ZStack {
            BoardView(stage: stage).ignoresSafeArea()
            InterfaceFrame { _ in FirstMatchView(stage: stage) { _ in } }
        }))

        func wait(for moment: Comment, until isReached: () -> Bool) async throws {
            for _ in 0..<200 where !isReached() { try await Task.sleep(for: .milliseconds(100)) }
            try #require(isReached(), moment)
        }
        /// Waits for words and light to settle, then takes a picture.
        func keep(_ name: String, after seconds: Double) async throws {
            try await Task.sleep(for: .seconds(seconds))
            try save(picture(of: window), named: "3 first light \(name)")
        }

        try await wait(for: "the board") { !stage.isHero }
        try await keep("1 first sentence", after: 3)
        stage.onPlace?(Point(column: 0, row: 0))
        try await wait(for: "a square on either side of the monster") { stage.targets.count == 2 }
        try await keep("2 guided square", after: 1.5)
        for soldiers in 1...3 {
            try await wait(for: "the turn after \(soldiers) soldiers") { !stage.targets.isEmpty }
            let square = try #require(stage.targets.min { ($0.row, $0.column) < ($1.row, $1.column) })
            stage.onTarget?(square)
            try await wait(for: "soldier \(soldiers + 1)") { stage.board.dot(at: square) == .black }
        }
        #expect(stage.board.score(for: .black) == 1)
        try await keep("3 first ring", after: 1.2)
        try await wait(for: "the ring of the Brood") { stage.board.score(for: .red) == 4 }
        let monster = try #require(stage.board.targets(for: .devour).min { ($0.row, $0.column) < ($1.row, $1.column) })
        // Does nothing before the player's turn.
        try await wait(for: "the skill to work") {
            stage.onSkill?(.devour, monster)
            return stage.board.score(for: .black) == 1
        }
        try await wait(for: "the last soldier") { stage.acceptsMoves }
        stage.onPlace?(Point(column: 3, row: 3))
        try await wait(for: "the end") { !stage.acceptsMoves }
        try await keep("4 end", after: 3)
    }

    // MARK: Skills on the board

    /// Red has a ghost, and black has just used Clone.
    @Test func matchShowsSkills() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, skills: Skill.allCases))
        play(Array(capture.prefix(7)), on: model)
        model.use(.ghost, at: Point(column: 0, row: 0))
        #expect(model.board.ghosts.count == 1)
        play([(3, 3), (-3, 3), (0, -4)], on: model)
        model.use(.clone)
        #expect(model.recentSkill == .clone)
        try await showMatch(model, named: "9 skills match")
    }

    /// Shows a wall, a bounty and the marks for picking a box.
    @Test func newSkillsAreDrawn() async throws {
        var board = Board(target: 50, skills: [.wall, .bounty, .twist])
        for (column, row) in capture { board.place(at: Point(column: column, row: row)) }
        board.use(.wall, at: Point(column: 2, row: -1))
        board.place(at: Point(column: 3, row: 1))
        board.use(.bounty, at: Point(column: 3, row: 1))
        board.place(at: Point(column: 3, row: 2))
        let stage = BoardStage()
        stage.show(board, acceptsMoves: true)
        stage.showTargets(board.targets(for: .twist), small: true)
        try await showStage(stage, named: "9 skills new")
    }

    /// Dots that turn or disappear must not leave anything behind on screen.
    @Test func boardMatchesAfterTwistAndBomb() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 50, skills: [.twist, .bomb, .wall]))
        play([(0, -1), (1, -1), (0, 1), (4, 4)], on: model)
        model.use(.wall, at: Point(column: -1, row: 0))
        play([(5, 0)], on: model)
        try await showMatch(model, named: "9 skills after twist") {
            model.use(.twist, at: Point(column: 0, row: 0))
        }
        #expect(model.board.dot(at: Point(column: 1, row: 0)) == .black)
        #expect(model.board.walls == [Point(column: 0, row: -1)])
        play([(5, 1)], on: model)
        try await showMatch(model, named: "9 skills after bomb") {
            model.use(.bomb, at: Point(column: 1, row: 1))
        }
        #expect(model.board.dots.count == 4)
    }

    @Test func targetsAreMarked() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, skills: Skill.allCases))
        play(capture, on: model)
        try await showMatch(model, named: "9 skills targets") { model.select(.devour) }
        #expect(model.selectedSkill == .devour)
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
        let stage = BoardStage()
        stage.show(board, acceptsMoves: true)
        stage.showAllDots()
        try await showStage(stage, named: "8 long match")
    }

    // MARK: The renderer

    /// A fighter must show up where a tap would hit it, and nowhere else.
    @Test func fightersAreDrawnWhereTapsHitThem() throws {
        /// The same moment from the same place, so that only the fighter makes a difference.
        func stage(showing board: Board) -> BoardStage {
            let stage = BoardStage()
            stage.size = SIMD2(200, 400)
            stage.reducesMotion = true
            // Even light: otherwise it gathers round the fighter and changes the other squares too.
            stage.increasesContrast = true
            stage.advance(by: 0.1)
            stage.show(board, acceptsMoves: true)
            // The camera goes to a new fighter near the edge by itself.
            stage.focus(on: Point(column: 0, row: 1))
            for _ in 0..<30 { stage.advance(by: 0.1) }
            return stage
        }

        let point = Point(column: 1, row: 2)
        var board = Board()
        let emptyStage = stage(showing: board)
        board.place(at: point, by: .black)
        let fullStage = stage(showing: board)
        try #require(emptyStage.screenPoint(of: point) == fullStage.screenPoint(of: point), "the camera moved")

        let empty = try BoardRenderer.image(of: emptyStage, width: 200, height: 400)
        let full = try BoardRenderer.image(of: fullStage, width: 200, height: 400)
        try save(UIImage(cgImage: empty), named: "9 renderer empty")
        try save(UIImage(cgImage: full), named: "9 renderer fighter")
        let before = try #require(brightness(of: empty), "the picture has no pixels")
        let after = try #require(brightness(of: full), "the picture has no pixels")
        try #require(before.count == 200 * 400 && after.count == 200 * 400)
        let average = before.reduce(0, +) / Double(before.count)
        #expect(average > 40, "the empty field is \(average) of 765")

        /// How much changed on the lower half of whoever stands there, for each pixel.
        func change(at point: Point) throws -> Double {
            let place = try #require(fullStage.screenPoint(of: point), "\(point) is off screen")
            let columns = (Int(place.x) - 8...Int(place.x) + 8).clamped(to: 0...199)
            let rows = (Int(place.y) - 20...Int(place.y) + 4).clamped(to: 0...399)
            let changes = rows.flatMap { y in columns.map { x in abs(after[y * 200 + x] - before[y * 200 + x]) } }
            return changes.reduce(0, +) / Double(changes.count)
        }
        let model = point.look(for: .black)
        let isLoaded = fullStage.catalog.clips[model] != nil
        let fighter = try change(at: point)
        #expect(fighter > 40, "changed by \(fighter) of 765, \(model) loaded: \(isLoaded)")
        // Every other square in view, neighbors too. Its shadow falls to the right, out of view.
        for column in -1...1 {
            for row in -1...4 where Point(column: column, row: row) != point {
                let other = try change(at: Point(column: column, row: row))
                #expect(other < fighter / 10, "\(column), \(row) changed by \(other), the fighter by \(fighter)")
            }
        }
    }

    /// The moments that pass too quickly for a picture of the live screen: a ring closing on
    /// three prisoners, as fire runs round it and just after its lines meet.
    @Test(arguments: [Player.black, .red])
    func aRingCloses(winner: Player) throws {
        let stage = try stageClosingARing(for: winner, target: 50)
        let hit = BoardTiming.capture(stones: 3).hit
        var time = 0.02
        for (part, moment) in [("closing", hit - 0.08), ("closed", hit + EffectName.ringBeat / 2)] {
            run(stage, from: &time, to: moment)
            let image = try picture(of: stage)
            try save(UIImage(cgImage: image), named: "4 ring \(winner == .black ? "vigil" : "brood") \(part)")
            #expect(try #require(brightness(of: image)).max() ?? 0 > 200)
        }
    }

    /// The ring that ends the match, with the effect that only the winner gets.
    @Test(arguments: [Player.black, .red])
    func theLastRingCloses(winner: Player) throws {
        let stage = try stageClosingARing(for: winner, target: 3)
        let hit = BoardTiming.capture(stones: 3).hit
        var time = 0.02
        for (part, moment) in [("won", hit + 0.25), ("victory", hit + 0.9)] {
            run(stage, from: &time, to: moment)
            let image = try picture(of: stage)
            try save(UIImage(cgImage: image), named: "4 win \(winner == .black ? "vigil" : "brood") \(part)")
            #expect(try #require(brightness(of: image)).max() ?? 0 > 200)
        }
    }

    /// 0.02 s after the move that closes a ring around three.
    private func stageClosingARing(for winner: Player, target: Int) throws -> BoardStage {
        // Whoever goes second closes the ring on the last move.
        let moves = [
            (0, 0), (0, -1), (1, 0), (1, -1), (2, 0), (2, -1), (1, 3), (3, 0), (-2, 2), (2, 1), (4, 2), (1, 1), (-3, 0),
            (0, 1), (4, -1), (-1, 0),
        ]
        let stage = pictureStage()
        // Loads the models and effects, whose times the stage goes by.
        _ = try picture(of: stage)
        var board = Board(target: target, first: winner.opponent)
        for (index, move) in moves.enumerated() {
            if index == moves.count - 1 { stage.finishMovements() }
            board.place(at: Point(column: move.0, row: move.1))
            stage.show(board, acceptsMoves: true)
            stage.advance(by: 0.02)
        }
        #expect(board.score(for: winner) == 3)
        return stage
    }

    /// Goes on in steps as short as those on a phone.
    private func run(_ stage: BoardStage, from time: inout Double, to moment: Double) {
        while time < moment - 0.001 {
            let step = min(1.0 / 60, moment - time)
            stage.advance(by: step)
            time += step
        }
    }

    /// Just before a skill strikes, as it does, and as it dies away.
    @Test(arguments: [Skill.bomb, .devour, .wall])
    func aSkillStrikes(skill: Skill) throws {
        let stage = pictureStage()
        // Loads the models and the effects.
        _ = try picture(of: stage)
        var board = Board(target: 50, skills: [skill])
        for move in [(0, 0), (1, 1), (2, 0), (0, 2), (-1, 1), (2, 2), (-1, 3), (1, 3)] {
            board.place(at: Point(column: move.0, row: move.1))
        }
        stage.show(board, acceptsMoves: true)
        stage.finishMovements()
        let target = skill == .wall ? Point(column: 1, row: 2) : Point(column: 1, row: 1)
        let user = board.current
        let isUsed = board.use(skill, at: target)
        try #require(isUsed, "\(skill) can't be used there")
        stage.use(skill, by: user, at: target)
        stage.show(board, acceptsMoves: true)
        var time = 0.0
        for moment in [0.35, 0.55, 0.90] {
            run(stage, from: &time, to: moment)
            let image = try picture(of: stage)
            try save(UIImage(cgImage: image), named: "7 \(skill.rawValue) \(Int(moment * 100))")
            #expect(try #require(brightness(of: image)).max() ?? 0 > 200)
        }
    }

    @Test func theCameraComesDownToANewMatch() throws {
        let stage = pictureStage()
        stage.isHero = true
        stage.cast = .duel
        stage.hero = MenuLayout(size: CGSize(width: stage.size.x, height: stage.size.y)).hero(for: .trials, phase: 0)
        _ = try picture(of: stage)
        stage.finishMovements()
        try save(UIImage(cgImage: picture(of: stage)), named: "3 opening 0")
        let time = stage.open()
        for part in 1...4 {
            for _ in 0..<24 { stage.advance(by: time / 96) }
            let image = try picture(of: stage)
            try save(UIImage(cgImage: image), named: "3 opening \(part * 25)")
            #expect(try #require(brightness(of: image)).max() ?? 0 > 200)
        }
    }

    private func pictureStage() -> BoardStage {
        let stage = BoardStage()
        let size = UIScreen.main.bounds.size
        stage.size = SIMD2(size.width, size.height)
        return stage
    }

    private func picture(of stage: BoardStage) throws -> CGImage {
        try BoardRenderer.image(of: stage, width: Int(stage.size.x) * 2, height: Int(stage.size.y) * 2)
    }

    /// All nine lords on one picture, lit and dark.
    @Test func everyLordIsDrawn() throws {
        let size = CGSize(width: 240, height: 300)
        var pictures: [CGImage] = []
        for isBeaten in [true, false] {
            for trial in Trial.all {
                let stage = BoardStage()
                stage.size = SIMD2(size.width, size.height)
                stage.isHero = true
                stage.hero = HeroFrame(center: SIMD2(0.5, 0.6), radius: 0.2, phase: 0)
                stage.mood = trial.mood
                stage.cast = .lord(Lord(id: trial.id, isBeaten: isBeaten))
                stage.finishMovements()
                pictures.append(try BoardRenderer.image(of: stage, width: Int(size.width), height: Int(size.height)))
            }
        }
        let sheet = UIGraphicsImageRenderer(size: CGSize(width: size.width * 6, height: size.height * 3)).image { _ in
            for (index, picture) in pictures.enumerated() {
                let column = index % 9 % 3 + index / 9 * 3
                let corner = CGPoint(x: size.width * CGFloat(column), y: size.height * CGFloat(index % 9 / 3))
                UIImage(cgImage: picture).draw(in: CGRect(origin: corner, size: size))
            }
        }
        try save(sheet, named: "2 lords")
        for (index, picture) in pictures.enumerated() {
            let light = try #require(brightness(of: picture)).reduce(0, +) / (size.width * size.height)
            #expect(light > 3, "lord \(index % 9 + 1): \(light) of 765")
        }
    }

    /// Without this, a file left out of the app would only show as a gap on the field.
    @Test(.enabled(if: Bundle.main.url(forResource: "Models", withExtension: nil) != nil))
    func everyModelAndTextureIsInTheApp() throws {
        let device = try #require(MTLCreateSystemDefaultDevice())
        let library = try UnitLibrary(device: device)
        #expect(library.catalog.walls > 0, "no walls")
        #expect(library.catalog.props > 0, "no props")
        #expect(library.sky.width > 1, "no sky")
        var surfaces = ["ground": library.ground, "mud": library.mud]
        surfaces["wall"] = library.assets[.wall(0)]?.surface
        surfaces["prop"] = library.assets[.prop(0)]?.surface
        for model in UnitModel.figures {
            let asset = library.assets[model]
            #expect(asset?.skin != nil && library.standIns[model] == nil, "no \(model)")
            surfaces["\(model)"] = asset?.surface
        }
        // What stands in for a missing picture is a single texel.
        for (name, surface) in surfaces {
            for (kind, texture) in [("color", surface.color), ("normal", surface.normal), ("orm", surface.orm)] {
                #expect(texture.width > 1, "\(name) has no \(kind)")
            }
        }
    }

    /// The live view has to find its shaders and hand frames to the GPU.
    @Test func liveBoardDrawsFrames() async throws {
        let stage = BoardStage()
        let view = BoardMetalView(stage: stage)
        let window = try window(showing: UIViewController())
        view.frame = window.bounds
        window.rootViewController?.view.addSubview(view)
        view.isRunning = true
        defer { view.isRunning = false }
        for _ in 0..<100 where (view.renderer?.frameCount ?? 0) < 3 {
            try await Task.sleep(for: .milliseconds(100))
        }
        #expect((view.renderer?.frameCount ?? 0) >= 3)
        #expect(stage.size.x == Double(window.bounds.width))
    }

    // MARK: - Helpers

    /// Black closes a loop on its fourth dot.
    private let capture = [(0, -1), (0, 0), (-1, 0), (-1, 1), (1, 0), (1, 1), (0, 1), (0, 2)]

    private func play(_ moves: [(Int, Int)], on model: GameModel) {
        for (column, row) in moves { model.place(at: Point(column: column, row: row)) }
    }

    /// The whole app, open on a menu, for someone who has played for a while.
    private func showMenu(_ path: [ContentView.Screen], named name: String) async throws {
        let defaults = UserDefaults.standard
        let stored: [String: Any] = [
            StorageKey.trials: "1,2,3", StorageKey.seenRules: true, StorageKey.skills: Loadout.standard.rawValue,
            StorageKey.matches: 42, StorageKey.wins: 19,
        ]
        for (key, value) in stored { defaults.set(value, forKey: key) }
        defer { for key in stored.keys { defaults.removeObject(forKey: key) } }
        // Drawing the scene keeps a simulator busy.
        try await show(ContentView(path: path), named: name, wait: 4)
    }

    private func showMatch(
        _ model: GameModel, named name: String, wait: Double = 1.5, change: (() -> Void)? = nil
    ) async throws {
        let stage = BoardStage()
        stage.cast = model.options.trial.map { .lord(Lord(id: $0.id, isBeaten: false)) } ?? .duel
        stage.hero = MenuLayout(size: UIScreen.main.bounds.size).hero(for: .trials, phase: 0)
        try await show(
            ZStack {
                BoardView(stage: stage).ignoresSafeArea()
                InterfaceFrame { _ in GameView(model: model, stage: stage, onSettings: {}, onExit: {}) }
            }, named: name, wait: wait, change: change)
    }

    private func showStage(_ stage: BoardStage, named name: String) async throws {
        try await show(BoardView(stage: stage).ignoresSafeArea(), named: name)
    }

    private func window(showing controller: UIViewController) throws -> UIWindow {
        let scene = try #require(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.overrideUserInterfaceStyle = .dark
        window.rootViewController = controller
        window.makeKeyAndVisible()
        return window
    }

    private func show(
        _ view: some View, named name: String, wait: Double = 1.5, change: (() -> Void)? = nil
    ) async throws {
        BoardView.showsStills = true
        defer { BoardView.showsStills = false }
        let window = try window(showing: UIHostingController(rootView: view))
        if let change {
            // Let the view settle, so the change is animated.
            try await Task.sleep(for: .milliseconds(700))
            change()
        }
        try await Task.sleep(for: .seconds(wait))

        try save(picture(of: window), named: name)
    }

    private func picture(of window: UIWindow) -> UIImage {
        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        #expect(image.size == window.bounds.size)
        return image
    }

    private func save(_ image: UIImage, named name: String) throws {
        let environment = ProcessInfo.processInfo.environment
        guard let directory = environment["SNAPSHOT_DIR"] else { return }
        let device = environment["SIMULATOR_DEVICE_NAME"] ?? "device"
        try image.pngData()?.write(to: URL(filePath: directory).appending(path: "\(device) \(name).png"))
    }

    /// Red, green and blue of every pixel, added up.
    private func brightness(of image: CGImage?) -> [Double]? {
        guard let image, let data = image.dataProvider?.data else { return nil }
        let bytes = [UInt8](data as Data)
        return (0..<image.height).flatMap { y in
            (0..<image.width).map { x in
                let start = y * image.bytesPerRow + x * 4
                return Double(bytes[start]) + Double(bytes[start + 1]) + Double(bytes[start + 2])
            }
        }
    }
}
#endif
