import Foundation
import Testing
@testable import Dots

struct BoardCameraTests {
    private func camera(_ width: Double = 390, _ height: Double = 844) -> BoardCamera {
        var camera = BoardCamera()
        camera.size = SIMD2(width, height)
        return camera
    }

    private func length(_ vector: SIMD2<Double>) -> Double { (vector * vector).sum().squareRoot() }

    @Test func screenAndFloorAreInverse() {
        var camera = camera()
        camera.advance(by: 3)
        let sight = camera.sight
        for spot in [SIMD2(0.0, 0.0), SIMD2(390, 844), SIMD2(12, 500), SIMD2(200, 422)] {
            #expect(length(sight.screen(sight.floor(at: spot)) - spot) < 1e-6)
        }
    }

    @Test func columnsRunRightAndRowsRunDown() {
        let sight = camera().sight
        let middle = sight.screen(.zero)
        #expect(length(middle - SIMD2(195, 422)) < 3)
        #expect(sight.screen(SIMD2(1, 0)).x > middle.x + 40)
        #expect(sight.screen(SIMD2(0, 1)).y > middle.y + 35)
        // Height moves things up the screen.
        #expect(sight.screen(.zero, height: 0.5).y < middle.y)
    }

    @Test func neighborsStayFarEnoughApartToTap() {
        for size in [SIMD2(390.0, 844.0), SIMD2(834, 1194), SIMD2(1194, 834)] {
            let sight = camera(size.x, size.y).sight
            let step = sight.screen(SIMD2(1, 0)).x - sight.screen(.zero).x
            #expect(step >= 44)
        }
    }

    @Test func draggingTakesTheFloorAlong() {
        var camera = camera()
        for start in [SIMD2(100.0, 200.0), SIMD2(300, 700)] {
            let grabbed = camera.sight.floor(at: start)
            let end = start + SIMD2(-40, 90)
            camera.drag(by: SIMD2(-40, 90), to: end)
            #expect(length(camera.sight.floor(at: end) - grabbed) < 1e-6)
        }
    }

    @Test func pinchingKeepsTheSpotBetweenTheFingers() {
        var camera = camera()
        let spot = SIMD2(120.0, 250.0)
        let before = camera.sight.floor(at: spot)
        camera.pinch(by: 0.8, about: spot)
        #expect(abs(camera.pose.zoom - 1.25) < 1e-9)
        #expect(length(camera.sight.floor(at: spot) - before) < 1e-6)
        camera.pinch(by: 0.01, about: spot)
        #expect(camera.pose.zoom == BoardCamera.zoomRange.upperBound)
        #expect(length(camera.sight.floor(at: spot) - before) < 1e-6)
    }

    @Test func aFlickGlidesTheSameAtAnyFrameRate() {
        func glide(frames: Int) -> SIMD2<Double> {
            var camera = camera()
            camera.release(at: SIMD2(195, 422), velocity: SIMD2(-900, 0))
            for _ in 0..<frames { camera.advance(by: 1.0 / Double(frames)) }
            return camera.pose.focus
        }
        #expect(glide(frames: 60).x > 1)
        #expect(length(glide(frames: 60) - glide(frames: 120)) < 0.03)
    }

    @Test(arguments: [SIMD2(390.0, 844.0), SIMD2(834, 1194), SIMD2(1194, 834)])
    func framingKeepsEverythingClearOfTheInterface(size: SIMD2<Double>) {
        var camera = camera(size.x, size.y)
        let corners = [SIMD2(-5.0, -6.0), SIMD2(6, -6), SIMD2(6, 4), SIMD2(-5, 4)]
        camera.frame(corners, margin: 150)
        camera.settle()
        let sight = camera.settledSight(at: camera.pose)
        for corner in corners {
            let place = sight.screen(corner)
            #expect(place.x > 0 && place.x < size.x)
            #expect(place.y > 150 && place.y < size.y - 150)
        }
    }

    @Test func framingASmallMatchDoesNotZoomIn() {
        var camera = camera()
        camera.frame([.zero], margin: 190)
        camera.settle()
        #expect(camera.pose.zoom == 1)
        #expect(length(camera.pose.focus) < 0.1)
    }

    @Test func winningCirclesTheLoopInTheUpperPart() {
        var camera = camera()
        camera.orbit([SIMD2(10, 3), SIMD2(12, 5)], margin: 190)
        for _ in 0..<60 { camera.advance(by: 0.05) }
        let yaw = camera.pose.yaw
        camera.advance(by: 1)
        #expect(camera.pose.yaw > yaw)
        #expect(camera.settledSight(at: camera.destination).screen(SIMD2(11, 4)).y < 844 / 2)
        #expect(camera.pose.tilt == BoardCamera.Pose.orbitTilt)
        // The next match starts from above again.
        for _ in 0..<200 { camera.advance(by: 1) }
        camera.look(at: .zero, zoom: 1)
        #expect(abs(camera.pose.yaw) <= .pi)
        camera.settle()
        #expect(camera.pose == BoardCamera.Pose())
    }

    @Test func reduceMotionCutsInsteadOfMoving() {
        var camera = camera()
        camera.reducesMotion = true
        camera.look(at: SIMD2(9, 9))
        #expect(!camera.isMoving)
        #expect(camera.pose.focus == SIMD2(9, 9))
        camera.lean(towards: .zero)
        camera.shake()
        camera.release(at: SIMD2(195, 422), velocity: SIMD2(2_000, 0))
        let still = camera.sight
        camera.advance(by: 0.3)
        #expect(camera.sight == still)
        camera.orbit([.zero], margin: 190)
        let yaw = camera.pose.yaw
        camera.advance(by: 1)
        #expect(camera.pose.yaw == yaw)
    }
}

struct BoardStageTests {
    /// Black closes a loop on its fourth dot.
    private let capture = [(0, -1), (0, 0), (-1, 0), (-1, 1), (1, 0), (1, 1), (0, 1), (0, 2)]

    private func makeStage(width: Double = 390, height: Double = 844) -> BoardStage {
        let stage = BoardStage()
        stage.size = SIMD2(width, height)
        stage.advance(by: 0.01)
        return stage
    }

    /// Places dots one by one, showing each.
    private func play(_ moves: [(Int, Int)], on board: inout Board, stage: BoardStage) {
        for (column, row) in moves {
            board.place(at: Point(column: column, row: row))
            stage.show(board, acceptsMoves: true)
            stage.advance(by: 0.02)
        }
    }

    private func cell(_ column: Int, _ row: Int, on stage: BoardStage) -> (a: SIMD4<Float>, b: SIMD4<Float>) {
        let index = stage.maps.index(of: Point(column: column, row: row)) ?? 0
        return (SIMD4<Float>(stage.maps.cellA[index]), SIMD4<Float>(stage.maps.cellB[index]))
    }

    private func ground(_ column: Int, _ row: Int, on stage: BoardStage) -> SIMD4<Float> {
        SIMD4<Float>(stage.maps.ground[stage.maps.index(of: Point(column: column, row: row)) ?? 0])
    }

    private func spot(_ column: Int, _ row: Int, on stage: BoardStage) -> SIMD2<Double> {
        stage.camera.sight.screen(SIMD2(Double(column), Double(row)))
    }

    // MARK: Fingers

    @Test func tapsMeanTheCrossingUnderTheFinger() {
        for size in [SIMD2(390.0, 844.0), SIMD2(1194, 834)] {
            let stage = makeStage(width: size.x, height: size.y)
            stage.advance(by: 0.1)
            for column in -3...3 {
                for row in -4...4 {
                    #expect(stage.choice(at: spot(column, row, on: stage)) == Point(column: column, row: row))
                    #expect(stage.choice(at: spot(column, row, on: stage) + SIMD2(12, -10)) == Point(column: column, row: row))
                }
            }
        }
    }

    @Test func tapsFarFromTheStartStillHit() {
        let stage = makeStage()
        var board = Board()
        for center in [Point(column: 900, row: -350), Point(column: -7, row: 4)] {
            play([(center.column, center.row)], on: &board, stage: stage)
            stage.finishMovements()
            let next = Point(column: center.column + 1, row: center.row + 1)
            #expect(stage.choice(at: spot(next.column, next.row, on: stage)) == next)
        }
    }

    @Test func tappingTheTopOfAStoneDoesNotPlaceBehindIt() {
        let stage = makeStage()
        var board = Board()
        play([(0, -3)], on: &board, stage: stage)
        stage.finishMovements()
        let sight = stage.camera.sight
        #expect(stage.choice(at: sight.screen(SIMD2(0, -3), height: 0.22)) == nil)
        // As a target it counts wherever it is touched.
        stage.showTargets([Point(column: 0, row: -3)])
        #expect(stage.choice(at: sight.screen(SIMD2(0, -3), height: 0.22)) == Point(column: 0, row: -3))
    }

    @Test func tapPlacesOrPicksATarget() {
        let stage = makeStage()
        var placed: [Point] = []
        var picked: [Point] = []
        stage.onPlace = { placed.append($0) }
        stage.onTarget = { picked.append($0) }
        stage.tap(at: spot(1, 1, on: stage))
        #expect(placed == [Point(column: 1, row: 1)])

        stage.showTargets([Point(column: 2, row: 2)])
        stage.tap(at: spot(1, 1, on: stage))
        #expect(picked.isEmpty)
        stage.tap(at: spot(2, 2, on: stage))
        #expect(picked == [Point(column: 2, row: 2)])
        #expect(placed.count == 1)

        stage.showTargets([])
        stage.show(stage.board, acceptsMoves: false)
        stage.tap(at: spot(1, 1, on: stage))
        #expect(placed.count == 1)
    }

    @Test func pressingShowsAFaintStoneUntilADrag() {
        let stage = makeStage()
        stage.pressBegan(at: spot(1, 1, on: stage))
        stage.advance(by: 0.1)
        stage.advance(by: 0.1)
        #expect(cell(1, 1, on: stage).a == SIMD4(1, 0.5, 0, 0))
        // Sliding onto another crossing moves it.
        stage.pressBegan(at: spot(2, 1, on: stage))
        #expect(cell(1, 1, on: stage).a == .zero)
        stage.advance(by: 0.1)
        #expect(cell(2, 1, on: stage).a.x == 1)
        stage.pressEnded()
        stage.advance(by: 0.1)
        stage.advance(by: 0.1)
        #expect(cell(2, 1, on: stage).a == .zero)
        #expect(!stage.isBusy)
    }

    // MARK: Stones

    @Test func aStoneFallsLandsAndRests() {
        let stage = makeStage()
        var board = Board()
        board.place(at: Point(column: 0, row: 0))
        stage.show(board, acceptsMoves: true)
        stage.advance(by: 0.04)
        #expect(cell(0, 0, on: stage).b.w > 0.3)
        #expect(cell(0, 0, on: stage).b.y == 0)
        stage.advance(by: 0.06)
        #expect(cell(0, 0, on: stage).b.w == 0)
        #expect(cell(0, 0, on: stage).b.y > 0.8)
        #expect(stage.isBusy)
        stage.finishMovements()
        #expect(cell(0, 0, on: stage).a == SIMD4(1, 1, 0, 0))
        #expect(cell(0, 0, on: stage).b == .zero)
        #expect(!stage.isBusy)
    }

    @Test func captureGoesDarkThenTheFloorGivesWay() {
        let stage = makeStage()
        var board = Board()
        play(Array(capture.dropLast()), on: &board, stage: stage)
        #expect(board.captures.count == 1)
        for _ in 0..<3 { stage.advance(by: 0.1) }
        #expect(cell(0, 0, on: stage).a.z > 0)
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).pulse.z < 0)
        for _ in 0..<4 { stage.advance(by: 0.02) }
        let pulse = stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).pulse
        #expect(pulse.z >= 0 && pulse.w == 0)
        #expect(SIMD2(pulse.x, pulse.y) == SIMD2(0, 1))
        let closest = ground(0, 0, on: stage).w
        stage.finishMovements()
        #expect(closest < 1)
        // A diamond: four triangles, each with its right angle at the prisoner.
        #expect(ground(-1, -1, on: stage).x == 4)
        #expect(ground(0, -1, on: stage).x == 5)
        #expect(ground(0, 0, on: stage).x == 2)
        #expect(ground(-1, 0, on: stage).x == 3)
        // From the top stone down to both sides, and from the sides to the bottom.
        #expect(ground(0, -1, on: stage).z == 12)
        #expect(ground(-1, 0, on: stage).z == 4)
        #expect(ground(1, 0, on: stage).z == 8)
        for point in [(-1, -1), (0, -1), (0, 0), (-1, 0), (1, 0)] {
            #expect(ground(point.0, point.1, on: stage).w == 1)
        }
        #expect(cell(0, 0, on: stage).a == SIMD4(2, 1, 1, 0))
    }

    @Test func openingAnAreaClearsTheGround() {
        let stage = makeStage()
        var board = Board(target: 50, skills: [.bomb])
        play(capture, on: &board, stage: stage)
        stage.finishMovements()
        board.use(.bomb, at: Point(column: 1, row: -1))
        stage.showBox(around: Point(column: 1, row: -1), turning: false)
        stage.show(board, acceptsMoves: true)
        #expect(board.captures.isEmpty)
        #expect(ground(-1, 0, on: stage).x == 3, "it fades before it goes")
        stage.advance(by: 0.05)
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).pulse.w == 2)
        stage.finishMovements()
        #expect(stage.maps.ground.allSatisfy { $0 == .zero })
        #expect(cell(0, -1, on: stage).a == .zero)
    }

    @Test func devourChangesTheStoneOnTheWay() {
        let stage = makeStage()
        var board = Board(target: 50, skills: Skill.allCases)
        play([(0, 0), (3, 3)], on: &board, stage: stage)
        stage.finishMovements()
        board.use(.devour, at: Point(column: 3, row: 3))
        stage.show(board, acceptsMoves: true)
        stage.advance(by: 0.1)
        #expect(cell(3, 3, on: stage).a.x == 2)
        stage.advance(by: 0.1)
        stage.advance(by: 0.1)
        #expect(cell(3, 3, on: stage).a.x == 1)
        stage.finishMovements()
        #expect(cell(3, 3, on: stage).a == SIMD4(1, 1, 0, 0))
    }

    @Test func twistTurnsThePictureIntoTheNewPlaces() {
        let stage = makeStage()
        var board = Board(target: 50, skills: [.twist])
        play([(0, -1), (4, 4)], on: &board, stage: stage)
        stage.finishMovements()
        board.use(.twist, at: Point(column: 0, row: 0))
        stage.showBox(around: Point(column: 0, row: 0), turning: true)
        stage.show(board, acceptsMoves: true)
        // The maps already hold the end, so no stone falls or fades.
        #expect(cell(0, -1, on: stage).a == .zero)
        #expect(cell(1, 0, on: stage).a == SIMD4(1, 1, 0, 0))
        let start = stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).twist
        #expect(abs(start.z - .pi / 2) < 0.001 && start.w == 1)
        stage.advance(by: 0.1)
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).twist.z < start.z)
        stage.finishMovements()
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).twist == .zero)
    }

    @Test func wallsGhostsAndBountiesAreMarked() {
        let stage = makeStage()
        var board = Board(target: 50, skills: Skill.allCases)
        play(Array(capture.dropLast()), on: &board, stage: stage)
        board.use(.ghost, at: Point(column: 0, row: 0))
        board.place(at: Point(column: 4, row: -5))
        board.use(.bounty, at: Point(column: 4, row: -5))
        board.place(at: Point(column: 5, row: 5))
        board.use(.wall, at: Point(column: 1, row: 2))
        stage.show(board, acceptsMoves: true)
        stage.finishMovements()
        #expect(cell(0, 0, on: stage).a == SIMD4(2, 1, 1, 1))
        #expect(cell(4, -5, on: stage).b.x == 1)
        #expect(cell(1, 2, on: stage).a == SIMD4(3, 1, 0, 0))
    }

    @Test func targetsAreMarkedAndCleared() {
        let stage = makeStage()
        let points: Set = [Point(column: 0, row: 0), Point(column: -2, row: 1)]
        stage.showTargets(points)
        #expect(points.allSatisfy { cell($0.column, $0.row, on: stage).b.z == 1 })
        stage.showTargets(points, small: true)
        #expect(points.allSatisfy { cell($0.column, $0.row, on: stage).b.z == 0.5 })
        stage.showTargets([])
        #expect(stage.maps.cellB.allSatisfy { $0 == .zero })
    }

    @Test func undoTakesStonesAwayWithoutACelebration() {
        let stage = makeStage()
        var board = Board()
        play(Array(capture.prefix(6)), on: &board, stage: stage)
        let before = board
        play([(0, 1)], on: &board, stage: stage)
        stage.finishMovements()
        stage.show(before, acceptsMoves: true)
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).pulse.z < 0)
        stage.finishMovements()
        #expect(stage.maps.ground.allSatisfy { $0 == .zero })
        #expect(stage.maps.cellA.filter { $0 != .zero }.count == 6)
        #expect(cell(0, 0, on: stage).a == SIMD4(2, 1, 0, 0))
    }

    /// After any mix of moves, skills and frames, the maps show exactly the board.
    @Test func mapsAlwaysEndUpMatchingTheBoard() {
        for seed in 0..<12 {
            let stage = makeStage()
            var board = Board(target: 500, skills: Skill.allCases)
            var random = UInt64(seed * 7 + 1)
            func pick(_ count: Int) -> Int {
                random = random &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Int(random >> 33) % count
            }
            for _ in 0..<70 {
                let skill = Skill.allCases[pick(9)]
                let targets = board.targets(for: skill).sorted { ($0.row, $0.column) < ($1.row, $1.column) }
                if pick(2) == 0, board.status(of: skill) == .ready {
                    let target = targets.isEmpty ? nil : targets[pick(targets.count)]
                    board.use(skill, at: target)
                    if let target, skill.affectsBox { stage.showBox(around: target, turning: skill == .twist) }
                    stage.show(board, acceptsMoves: true)
                    for _ in 0..<pick(4) { stage.advance(by: 0.03) }
                }
                board.place(at: Point(column: pick(9) - 4, row: pick(9) - 4))
                stage.show(board, acceptsMoves: true)
                for _ in 0..<pick(12) { stage.advance(by: 0.03) }
            }
            stage.finishMovements()
            for row in -6...6 {
                for column in -6...6 {
                    let point = Point(column: column, row: row)
                    let stone: Float = board.dot(at: point).map { $0 == .black ? 1 : 2 } ?? 0
                    let kind = board.walls.contains(point) ? 3 : stone
                    let (a, b) = cell(column, row, on: stage)
                    let isGhost = board.ghosts.contains(point)
                    #expect(a == SIMD4(kind, kind > 0 ? 1 : 0, board.isCaptured(point) ? 1 : 0, isGhost ? 1 : 0))
                    #expect(b == SIMD4(board.bounties.contains(point) ? 1 : 0, 0, 0, 0))
                }
            }
            let fresh = makeStage()
            fresh.show(board, acceptsMoves: true)
            #expect(fresh.maps.cellA == stage.maps.cellA)
            #expect(fresh.maps.ground == stage.maps.ground)
        }
    }

    // MARK: Camera

    @Test func playingAgainRecentersTheCamera() {
        let stage = makeStage()
        var board = Board()
        board.place(at: Point(column: 30, row: 0))
        stage.show(board, acceptsMoves: true)
        stage.finishMovements()
        #expect(stage.camera.pose.focus != .zero)
        stage.show(Board(), acceptsMoves: true)
        stage.finishMovements()
        #expect(stage.camera.pose.focus == .zero)
        #expect(stage.maps.cellA.allSatisfy { $0 == .zero })
    }

    @Test func cameraFollowsSkillsUsedOutOfView() {
        let stage = makeStage()
        var board = Board(skills: Skill.allCases)
        let far = Point(column: 30, row: 0)
        board.place(at: far)
        board.place(at: Point(column: 0, row: 0))
        board.place(at: Point(column: 1, row: 5))
        stage.show(board, acceptsMoves: true)
        stage.finishMovements()
        #expect(stage.camera.pose.focus != far.spot)
        board.use(.devour, at: far)
        stage.show(board, acceptsMoves: true)
        stage.finishMovements()
        #expect(stage.camera.pose.focus == far.spot)
    }

    @Test func targetsOutOfViewBringTheCamera() {
        let stage = makeStage()
        var board = Board()
        play([(0, 0), (20, 0)], on: &board, stage: stage)
        stage.focus(on: Point(column: 20, row: 0))
        stage.finishMovements()
        #expect(stage.screenPoint(of: Point(column: 0, row: 0)) == nil)
        stage.showTargets([Point(column: 0, row: 0)])
        stage.finishMovements()
        #expect(abs(stage.camera.pose.focus.x - 10) < 0.5)
    }

    @Test func farStonesDoNotShowUpTwice() {
        let stage = makeStage()
        var board = Board()
        play([(0, 0), (128, 0)], on: &board, stage: stage)
        stage.finishMovements()
        #expect(stage.maps.index(of: Point(column: 0, row: 0)) == nil)
        #expect(cell(128, 0, on: stage).a.x == 2)
        stage.focus(on: Point(column: 0, row: 0))
        stage.finishMovements()
        #expect(cell(0, 0, on: stage).a.x == 1)
    }

    @Test func onlyTouchedRowsChange() {
        let stage = makeStage()
        var board = Board()
        play([(0, 0)], on: &board, stage: stage)
        stage.finishMovements()
        let revision = stage.maps.revision
        stage.advance(by: 0.1)
        #expect(stage.maps.revision == revision, "a still board uploads nothing")
        play([(2, 3)], on: &board, stage: stage)
        #expect(stage.maps.cellRows.enumerated().filter { $0.element > revision }.map(\.offset) == [3])
        #expect(stage.maps.groundRows.allSatisfy { $0 <= revision })
    }

    @Test func aReplayStopsTheOrbitAndTheEndStartsItAgain() {
        let stage = makeStage()
        var board = Board(target: 1)
        play(Array(capture.prefix(6)), on: &board, stage: stage)
        let before = board
        play([(0, 1)], on: &board, stage: stage)
        #expect(board.isFinished)
        for _ in 0..<50 { stage.advance(by: 0.1) }
        #expect(stage.camera.pose.tilt == BoardCamera.Pose.orbitTilt)
        stage.show(before, acceptsMoves: false)
        stage.finishMovements()
        #expect(stage.camera.pose.tilt == BoardCamera.Pose.playTilt)
        #expect(stage.camera.pose.yaw == 0)
        stage.show(board, acceptsMoves: false)
        for _ in 0..<50 { stage.advance(by: 0.1) }
        #expect(stage.camera.pose.tilt == BoardCamera.Pose.orbitTilt)
    }

    @Test func everyChangeIsReportedInOrder() {
        let stage = makeStage()
        var seen: [Int] = []
        stage.onChange = { seen.append(stage.board.dots.count) }
        var board = Board()
        play([(0, 0), (1, 0), (2, 0)], on: &board, stage: stage)
        #expect(seen == [1, 2, 3])
        stage.show(board, acceptsMoves: true)
        #expect(seen.count == 3)
        stage.show(board, acceptsMoves: false)
        #expect(seen.count == 4)
    }

    // MARK: Menus and light

    @Test func menusDipThroughBlackIntoTheMatch() {
        let stage = BoardStage()
        stage.isHero = true
        stage.hero = HeroFrame(center: SIMD2(0.5, 0.3), radius: 0.2, phase: 0.4)
        stage.advance(by: 0.1)
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).hero == SIMD4(0.2, 0.4, 0.5, 0.3))
        stage.finishMovements()
        #expect(stage.darkness == 0)
        #expect(stage.screenPoint(of: Point(column: 0, row: 0)) == nil)
        stage.isHero = false
        stage.advance(by: 0.1)
        #expect(stage.darkness == 0.5)
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).hero.x == 0.2)
        stage.advance(by: 0.1)
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).hero == .zero)
        stage.finishMovements()
        #expect(stage.darkness == 0)
    }

    @Test func heroAndMoodGlide() {
        let stage = BoardStage()
        stage.isHero = true
        stage.advance(by: 0.1)
        stage.finishMovements()
        let target = HeroFrame(center: SIMD2(0.5, 0.1), radius: 0.1, phase: 1)
        stage.hero = target
        stage.advance(by: 0.1)
        let between = stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).hero
        #expect(between.x < HeroFrame.standard.radius && between.x > target.radius)
        stage.mood = StageMood(sky: .zero, sun: SIMD3(1, 0, 0), sunDirection: SIMD3(0, 1, 0), sunStrength: 2, fog: 0, embers: 1)
        stage.finishMovements()
        let end = stage.uniforms(width: 1, height: 1, quality: 2, seed: 0)
        #expect(end.hero == SIMD4(0.1, 1, 0.5, 0.1))
        #expect(end.mood == SIMD4(1, 0, 0, 0))
        #expect(end.sun == SIMD4(0, 1, 0, 6))
    }

    @Test func accessibilitySettingsReachTheShader() {
        let stage = makeStage()
        stage.increasesContrast = true
        stage.dimsFlashes = true
        stage.reducesMotion = true
        let uniforms = stage.uniforms(width: 1, height: 1, quality: 2, seed: 0)
        #expect(uniforms.access == SIMD4(1, 0, 1, 0))
        #expect(uniforms.time.z == 1)
    }

    @Test func reduceMotionFadesStonesInAtRest() {
        let stage = makeStage()
        stage.reducesMotion = true
        var board = Board(target: 50, skills: [.twist])
        play([(0, -1), (3, 3)], on: &board, stage: stage)
        #expect(cell(3, 3, on: stage).b.w == 0)
        stage.finishMovements()
        #expect(cell(3, 3, on: stage).a == SIMD4(2, 1, 0, 0))
        board.use(.twist, at: Point(column: 0, row: 0))
        stage.showBox(around: Point(column: 0, row: 0), turning: true)
        stage.show(board, acceptsMoves: true)
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).twist == .zero)
        #expect(cell(1, 0, on: stage).a == SIMD4(1, 0, 0, 0))
        stage.finishMovements()
        #expect(cell(1, 0, on: stage).a == SIMD4(1, 1, 0, 0))
    }

    @Test func voiceOverKeepsTheBoardStill() {
        let stage = makeStage()
        stage.holdsStill = true
        let before = stage.screenPoint(of: Point(column: 2, row: 2))
        for _ in 0..<20 { stage.advance(by: 0.1) }
        #expect(stage.screenPoint(of: Point(column: 2, row: 2)) == before)
    }

    @Test func uniformsMatchTheLayoutOfTheShader() {
        #expect(MemoryLayout<BoardUniforms>.stride == 14 * 16)
        #expect(MemoryLayout<BoardUniforms>.offset(of: \.lens) == 64)
        #expect(MemoryLayout<BoardUniforms>.offset(of: \.hero) == 12 * 16)
        #expect(MemoryLayout<BoardMaps.Texel>.stride == 8)
    }
}

struct RenderGovernorTests {
    private func run(_ governor: inout RenderGovernor, gpuTime: Double, frames: Int, rate: Int = 120) {
        for _ in 0..<frames { governor.record(gpuTime: gpuTime, frameRate: rate, display: 120) }
    }

    @Test func overloadLowersTheResolutionBeforeQuality() {
        var governor = RenderGovernor()
        let start = governor.level
        run(&governor, gpuTime: 0.0075, frames: 25)
        #expect(governor.level.scale < start.scale)
        #expect(governor.level.quality == start.quality)
    }

    @Test func anIdleGPUEarnsMoreDetailButNotAtOnce() {
        var governor = RenderGovernor()
        run(&governor, gpuTime: 0.002, frames: 100)
        #expect(governor.index == 3)
        run(&governor, gpuTime: 0.002, frames: 300)
        #expect(governor.index == 2)
        // While nothing moves the GPU runs slower, which says nothing.
        run(&governor, gpuTime: 0.002, frames: 1_000, rate: 60)
        #expect(governor.index == 2)
    }

    @Test func aLevelThatWasTooMuchIsNotTriedAgainSoon() {
        var governor = RenderGovernor()
        run(&governor, gpuTime: 0.0075, frames: 21)
        let index = governor.index
        run(&governor, gpuTime: 0.002, frames: 2_000)
        #expect(governor.index == index)
        run(&governor, gpuTime: 0.002, frames: 1_750)
        #expect(governor.index == index - 1)
    }

    @Test func aSlowGPUGetsSixtyGoodFramesInsteadOfPoorFastOnes() {
        var governor = RenderGovernor()
        run(&governor, gpuTime: 0.014, frames: 200)
        #expect(!governor.allowsFastFrames)
        #expect(governor.frameRate(quietTime: 0, display: 120) == 60)
    }

    @Test func framesSlowDownWhileNothingMoves() {
        var governor = RenderGovernor()
        #expect(governor.frameRate(quietTime: 0, display: 120) == 120)
        #expect(governor.frameRate(quietTime: 0, display: 60) == 60)
        #expect(governor.frameRate(quietTime: 2, display: 120) == 60)
        #expect(governor.frameRate(quietTime: 20, display: 120) == 30)
        governor.isSavingPower = true
        #expect(governor.frameRate(quietTime: 0, display: 120) == 60)
        #expect(governor.level.quality < 2)
        run(&governor, gpuTime: 0.001, frames: 2_000, rate: 60)
        #expect(governor.level.quality < 2)
    }
}
