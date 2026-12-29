import Foundation
import Testing
@testable import Dots

/// The devices the game runs on, each with what its interface leaves free.
nonisolated enum Device: CaseIterable, Sendable {
    case phone, proPhone, largePhone, mini, tablet, tabletOnItsSide

    var size: SIMD2<Double> {
        switch self {
        case .phone: SIMD2(393, 852)
        case .proPhone: SIMD2(402, 874)
        case .largePhone: SIMD2(440, 956)
        case .mini: SIMD2(744, 1133)
        case .tablet: SIMD2(834, 1194)
        case .tabletOnItsSide: SIMD2(1194, 834)
        }
    }

    var insets: ScreenInsets {
        self == .tabletOnItsSide ? ScreenInsets(top: 30, left: 170, bottom: 30, right: 170) : ScreenInsets()
    }
}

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
        #expect(sight.screen(SIMD2(1, 0)).x > middle.x + 44)
        #expect(sight.screen(SIMD2(0, 1)).y > middle.y + 40)
        // Height moves things up the screen.
        #expect(sight.screen(.zero, height: 0.5).y < middle.y)
    }

    /// Otherwise the floor ends in a hard edge.
    @Test(arguments: [Float(0.06), 0.1, 0.15, 0.25, 0.4], [Float(0.2), 0.5, 0.8])
    func theFloorReachesTheBottomOfThePicture(radius: Float, height: Float) {
        let hero = HeroFrame(center: SIMD2(0.5, height), radius: radius, phase: 0)
        for size in [SIMD2(375.0, 667.0), SIMD2(402, 874), SIMD2(834, 1194), SIMD2(1194, 834)] {
            let camera = camera(size.x, size.y)
            for sight in [camera.sight, camera.sight(of: hero)] {
                for x in [0, size.x / 2, size.x] {
                    let spot = sight.floor(at: SIMD2(x, size.y))
                    let clip = sight.viewProjection * SIMD4(Float(spot.x), 0, Float(spot.y), 1)
                    #expect(clip.z > 0 && clip.z < clip.w)
                    #expect(abs(clip.y / clip.w + 1) < 0.001)
                }
            }
        }
    }

    private func camera(_ device: Device, _ place: Field.Place) -> BoardCamera {
        var camera = BoardCamera()
        camera.size = device.size
        camera.insets = device.insets
        camera.field = FieldBox(Field.named(place).ground)
        return camera
    }

    @Test(arguments: Device.allCases, Field.Place.allCases)
    func theWholeFieldFitsAndEverySquareIsLargeEnoughToTouch(device: Device, place: Field.Place) {
        let camera = camera(device, place)
        #expect(camera.pose == camera.home)
        let (sight, insets, size) = (camera.settledSight(at: camera.pose), device.insets, device.size)
        for square in Field.named(place).squares {
            let corners = [SIMD2(-0.5, -0.5), SIMD2(0.5, -0.5), SIMD2(0.5, 0.5), SIMD2(-0.5, 0.5)].map { sight.screen(square.spot + $0) }
            #expect(corners.allSatisfy {
                $0.x >= insets.left && $0.x <= size.x - insets.right && $0.y >= insets.top - 1 && $0.y <= size.y - insets.bottom + 1
            }, "\(square)")
            #expect(min(corners[1].x - corners[0].x, corners[2].x - corners[3].x) >= 44)
            #expect(corners[3].y - corners[0].y >= 40)
        }
    }

    @Test func fingersComeCloserButNeverLeaveTheField() {
        var camera = camera(.phone, .span)
        let home = camera.home
        let spot = SIMD2(200.0, 400.0)
        let held = camera.settledSight(at: home).floor(at: spot)
        camera.pinch(by: 1.2, about: spot)
        #expect(abs(camera.pose.zoom - home.zoom / 1.2) < 1e-9)
        #expect(length(camera.settledSight(at: camera.pose).floor(at: spot) - held) < 1e-6)
        // Two fingers that move take the floor along.
        let far = camera.settledSight(at: camera.pose).floor(at: spot)
        camera.pinch(by: 1, about: spot + SIMD2(12, 9), moved: SIMD2(12, 9))
        #expect(length(camera.settledSight(at: camera.pose).floor(at: spot + SIMD2(12, 9)) - far) < 1e-6)
        // No further than the edges, and no closer than fighters are good for.
        camera.pinch(by: 100, about: spot)
        #expect(camera.pose.zoom == camera.zoomRange.lowerBound)
        camera.pinch(by: 1, about: spot, moved: SIMD2(5_000, 5_000))
        #expect(abs(camera.pose.focus.x - camera.field.middle.x) < camera.field.half.x)
        #expect(abs(camera.pose.focus.y - camera.field.middle.y) < camera.field.half.y)
        // All the way out is the whole field again, where it was.
        camera.pinch(by: 0.01, about: spot)
        #expect(camera.pose == home)
    }

    @Test func nearlyTheWholeFieldBecomesTheWholeField() {
        var camera = camera(.phone, .span)
        camera.pinch(by: 1.04, about: SIMD2(200, 400))
        camera.release()
        camera.settle()
        #expect(camera.pose == camera.home)
        camera.pinch(by: 1.4, about: SIMD2(200, 400))
        let pose = camera.pose
        camera.release()
        camera.settle()
        #expect(camera.pose == pose)
    }

    @Test func lookingAtARingIsAVisitAndWaitsForFingers() {
        var camera = camera(.phone, .span)
        let ring = [SIMD2(0.0, -1.0), SIMD2(-1, 0), SIMD2(1, 0), SIMD2(0, 1)]
        camera.visit(ring, over: 0.3, holding: 0.4)
        #expect(camera.destination == camera.home)
        for _ in 0..<5 { camera.advance(by: 0.1) }
        #expect(camera.pose.zoom < camera.home.zoom && camera.pose.tilt == BoardCamera.Pose.ringTilt)
        for _ in 0..<20 { camera.advance(by: 0.1) }
        #expect(camera.pose == camera.home && !camera.isMoving)
        // Never while a finger is down.
        camera.isHeld = true
        camera.visit(ring, over: 0.3, holding: 0.4)
        #expect(!camera.isMoving)
        camera.isHeld = false
        // One that comes down meanwhile stops it where it is.
        camera.visit(ring, over: 0.3, holding: 0.4)
        camera.advance(by: 0.1)
        camera.isHeld = true
        let pose = camera.pose
        for _ in 0..<10 { camera.advance(by: 0.1) }
        #expect(length(camera.pose.focus - pose.focus) < 1e-9 && abs(camera.pose.zoom - pose.zoom) < 1e-9)
    }

    @Test func winningCirclesTheLoopInTheUpperPart() {
        var camera = camera()
        camera.orbit([SIMD2(10, 3), SIMD2(12, 5)])
        for _ in 0..<60 { camera.advance(by: 0.05) }
        let yaw = camera.pose.yaw
        camera.advance(by: 1)
        #expect(camera.pose.yaw > yaw)
        #expect(camera.settledSight(at: camera.destination).screen(SIMD2(11, 4)).y < 844 / 2)
        #expect(camera.pose.tilt == BoardCamera.Pose.orbitTilt)
        // The next match starts from above again.
        for _ in 0..<200 { camera.advance(by: 1) }
        camera.goHome()
        #expect(abs(camera.pose.yaw) <= .pi)
        camera.settle()
        #expect(camera.pose == camera.home)
    }

    /// The fighters themselves, from their feet to their heads, above the words.
    @Test(arguments: [SIMD2(375.0, 667.0), SIMD2(402, 874), SIMD2(626, 911), SIMD2(834, 1194), SIMD2(1194, 834)])
    func theLastRingFillsTheSpaceAboveTheWords(size: SIMD2<Double>) {
        for reach in [1.0, 2, 4, 6] {
            for yaw in [0, Double.pi / 4, 2.2] {
                var camera = camera(size.x, size.y)
                let ring = [SIMD2(5 - reach, -3), SIMD2(5 + reach, -3), SIMD2(5, -3 - reach), SIMD2(5, -3 + reach)]
                camera.orbit(ring, from: yaw)
                camera.settle()
                let sight = camera.settledSight(at: camera.pose)
                let across = SIMD2(sight.right.x, sight.right.z) * 0.42
                let places = ring.flatMap { [sight.screen($0 - across), sight.screen($0 + across), sight.screen($0, height: 1.15)] }
                let least = places.reduce(places[0], pointwiseMin) / size
                let most = places.reduce(places[0], pointwiseMax) / size
                let share = most - least
                #expect(abs((least.x + most.x) / 2 - 0.5) < 0.03 && abs((least.y + most.y) / 2 - 0.32) < 0.03)
                if reach <= 2 {
                    #expect(max(share.x / 0.8, share.y / 0.49) > 0.97, "\(reach): \(share)")
                    #expect(share.x < 0.82 && share.y < 0.51, "\(reach): \(share)")
                } else {
                    // Rather cut off than small.
                    #expect(share.x > 0.7 || share.y > 0.45, "\(reach): \(share)")
                }
                let step = size.y / (2 * sight.lens * sight.distance)
                #expect(step > 0.18 * min(size.x, size.y * 0.75))
            }
        }
    }

    /// Slowly to and fro, with the ring where it is.
    @Test func theOrbitNeverShowsTheOtherSide() {
        var camera = camera()
        camera.orbit([SIMD2(10, 3), SIMD2(12, 3), SIMD2(11, 2), SIMD2(11, 4)], from: 0.5)
        camera.settle()
        let place = camera.settledSight(at: camera.pose).screen(SIMD2(11, 3))
        var turns: [Double] = []
        for _ in 0..<600 {
            camera.advance(by: 0.1)
            turns.append(camera.pose.yaw - 0.5)
            let now = camera.settledSight(at: camera.pose).screen(SIMD2(11, 3))
            #expect(abs(now.x - place.x) < 1 && abs(now.y - place.y) < 1)
        }
        let limit = 30 * Double.pi / 180
        #expect(turns.max() ?? 0 > limit * 0.98 && turns.min() ?? 0 < -limit * 0.98)
        #expect(turns.allSatisfy { abs($0) <= limit + 0.0001 })
    }

    @Test func aBiggerCapturePushesInFurther() {
        func closeness(_ prisoners: Int, at time: Double) -> Double {
            var camera = camera()
            let distance = camera.steadySight.distance
            camera.lean(towards: .zero, prisoners: prisoners)
            camera.advance(by: time)
            return 1 - camera.steadySight.distance / distance
        }
        // It holds for half a second.
        for time in [0.2, 0.5, 0.65] {
            #expect(abs(closeness(1, at: time) - 0.05) < 0.001)
            #expect(abs(closeness(4, at: time) - 0.08) < 0.001)
            #expect(abs(closeness(9, at: time) - 0.08) < 0.001)
        }
        #expect(closeness(4, at: 1.2) < 0.06)
        #expect(closeness(4, at: 2) == 0)
    }

    /// Where a matrix puts a spot, after the division by w.
    private func project(_ matrix: Matrix4, _ spot: SIMD3<Double>) -> SIMD3<Double> {
        let point = matrix * SIMD4(SIMD3<Float>(spot), 1)
        return SIMD3(Double(point.x), Double(point.y), Double(point.z)) / Double(point.w)
    }

    @Test func theMatrixPutsThingsWhereTheRaysGo() {
        var camera = camera()
        camera.orbit([SIMD2(4, 3), SIMD2(6, 5)])
        for _ in 0..<30 { camera.advance(by: 0.1) }
        let sight = camera.sight
        for (spot, height) in [(SIMD2(4.0, 3.0), 0.0), (SIMD2(6, 5), 1.1), (SIMD2(1, -2), 0.5)] {
            let place = project(sight.viewProjection, SIMD3(spot.x, height, spot.y))
            let screen = sight.screen(spot, height: height)
            #expect(abs((place.x + 1) / 2 * 390 - screen.x) < 0.05)
            #expect(abs((1 - place.y) / 2 * 844 - screen.y) < 0.05)
            #expect(place.z > 0 && place.z < 1)
        }
        // Nearer things win the depth test.
        let near = project(sight.viewProjection, sight.position - sight.back * 5)
        #expect(near.z < project(sight.viewProjection, sight.position - sight.back * 9).z)
    }

    @Test(arguments: [SIMD2(390.0, 844.0), SIMD2(1194, 834)])
    func shadowsCoverTheVisibleGround(size: SIMD2<Double>) {
        let sight = camera(size.x, size.y).sight
        let shadow = sight.shadow(towards: SIMD3(-0.66, 0.5, -0.56), height: 1.6, texels: 2_048)
        for corner in [SIMD2(0, 0), SIMD2(size.x, 0), size, SIMD2(0, size.y)] {
            let floor = sight.floor(at: corner)
            for height in [0.0, 1.3] {
                let place = project(shadow.matrix, SIMD3(floor.x, height, floor.y))
                #expect(abs(place.x) < 1 && abs(place.y) < 1 && place.z > 0 && place.z < 1)
            }
        }
        // Closer to the sun is closer to 0.
        #expect(project(shadow.matrix, SIMD3(0, 1, 0)).z < project(shadow.matrix, .zero).z)
    }

    @Test func shadowsMoveInWholeTexels() {
        let sun = SIMD3(-0.66, 0.5, -0.56)
        func texel(_ x: Double) -> Double {
            let view = ShadowView(middle: SIMD3(x, 0, 0), reach: 17.3, height: 1.6, sun: sun, texels: 1_024)
            return project(view.matrix, SIMD3(1, 0, 1)).x * 512
        }
        let offset = texel(0) - texel(0.317)
        #expect(abs(offset - offset.rounded()) < 0.01)
    }

    @Test func swayingDoesNotMoveShadowsOrDetail() {
        var camera = camera()
        let sun = SIMD3(-0.66, 0.5, -0.56)
        let (sight, steady) = (camera.sight, camera.steadySight)
        for _ in 0..<40 {
            camera.advance(by: 0.5)
            #expect(camera.steadySight == steady)
        }
        #expect(camera.sight != sight)
        // The whole picture still has shadows.
        let shadow = steady.shadow(towards: sun, height: 1.6, texels: 2_048)
        for corner in [SIMD2(0.0, 0.0), SIMD2(390, 0), SIMD2(0, 844), SIMD2(390, 844)] {
            let floor = camera.sight.floor(at: corner)
            #expect(shadow.sees(SIMD3(floor.x, 0, floor.y), radius: 0))
        }
        // Leaning in still counts.
        camera.lean(towards: .zero, prisoners: 1)
        camera.advance(by: 0.4)
        #expect(camera.steadySight.distance < steady.distance)
    }

    @Test func onlyThingsInViewAreSeen() {
        let sight = camera().sight
        #expect(sight.sees(SIMD3(0, 0.5, 0), radius: 1))
        #expect(!sight.sees(SIMD3(30, 0.5, 0), radius: 1))
        #expect(!sight.sees(SIMD3(0, 0.5, 60), radius: 1))
        #expect(!sight.sees(sight.position + sight.back * 5, radius: 1))
    }

    @Test func theSoldierStandsWhereTheMenuSays() {
        let hero = HeroFrame(center: SIMD2(0.4, 0.7), radius: 0.12, phase: 0)
        for size in [SIMD2(390.0, 844.0), SIMD2(1194, 834)] {
            let sight = camera(size.x, size.y).sight(of: hero)
            let middle = sight.screen(.zero, height: 0.5)
            #expect(abs(middle.x / size.x - 0.4) < 0.01)
            #expect(abs(middle.y / size.y - 0.7) < 0.01)
            let height = sight.screen(.zero, height: 0).y - sight.screen(.zero, height: 1).y
            #expect(abs(height / size.y - 0.24) < 0.02)
            #expect(sight.position.y > 0.2)
        }
    }

    @Test func reduceMotionCutsInsteadOfMoving() {
        var camera = camera()
        camera.reducesMotion = true
        camera.visit([SIMD2(2, 2)], over: 0.3, holding: 1)
        #expect(!camera.isMoving && camera.pose == camera.home)
        camera.look(at: SIMD2(1, 1), zoom: camera.home.zoom / 2)
        #expect(!camera.isMoving)
        #expect(camera.pose.focus == SIMD2(1, 1))
        camera.lean(towards: .zero, prisoners: 1)
        camera.jolt = EffectPlayer.Jolt(shake: 0.05, push: 0.1, spot: SIMD2(1, 1))
        let still = camera.sight
        camera.advance(by: 0.3)
        #expect(camera.sight == still)
        camera.orbit([.zero])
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

    /// A stage with the field of a real match, on a phone unless told otherwise.
    private func makeStage(on place: Field.Place, _ device: Device = .phone, still: Bool = false) -> (stage: BoardStage, board: Board) {
        let stage = BoardStage()
        stage.reducesMotion = still
        stage.size = device.size
        stage.insets = device.insets
        let board = Board(field: .named(place))
        stage.show(board, acceptsMoves: true)
        stage.advance(by: 0.01)
        return (stage, board)
    }

    /// Places dots one by one, showing each.
    private func play(_ moves: [(Int, Int)], on board: inout Board, stage: BoardStage) {
        for (column, row) in moves {
            board.place(at: Point(column: column, row: row))
            stage.show(board, acceptsMoves: true)
            stage.advance(by: 0.02)
        }
    }

    /// Lets a skill come to its blow, when the board starts to change.
    private func waitForBlow(_ stage: BoardStage) {
        for _ in 0..<8 { stage.advance(by: BoardTiming.cast / 8) }
    }

    private func cell(_ column: Int, _ row: Int, on stage: BoardStage) -> (a: SIMD4<Float>, b: SIMD4<Float>) {
        let index = stage.maps.index(of: Point(column: column, row: row)) ?? 0
        return (SIMD4<Float>(stage.maps.cellA[index]), SIMD4<Float>(stage.maps.cellB[index]))
    }

    private func unit(_ column: Int, _ row: Int, on stage: BoardStage) -> UnitInstance? {
        stage.units().first { $0.instance.place.x == Float(column) && $0.instance.place.z == Float(row) }?.instance
    }

    /// The way a fighter looks, as a step across the board.
    private func way(_ instance: UnitInstance?) -> SIMD2<Float> {
        let turn = instance?.place.w ?? .nan
        return SIMD2(sin(turn), cos(turn))
    }

    private func isClose(_ a: SIMD2<Float>, _ b: SIMD2<Float>) -> Bool { ((a - b) * (a - b)).sum() < 0.0001 }

    private func ground(_ column: Int, _ row: Int, on stage: BoardStage) -> SIMD4<Float> {
        SIMD4<Float>(stage.maps.ground[stage.maps.index(of: Point(column: column, row: row)) ?? 0])
    }

    private func spot(_ column: Int, _ row: Int, on stage: BoardStage) -> SIMD2<Double> {
        stage.camera.sight.screen(SIMD2(Double(column), Double(row)))
    }

    // MARK: Fingers

    @Test func tapsMeanTheSquareUnderTheFinger() {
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

    /// The square at its own resting place, on every field and device.
    @Test(arguments: Device.allCases, Field.Place.allCases)
    func everySquareOfEveryFieldCanBeHit(device: Device, place: Field.Place) throws {
        let (stage, board) = makeStage(on: place, device)
        for square in board.field?.squares.sorted() ?? [] {
            let rest = try #require(stage.restingPoint(of: square))
            let spot = SIMD2(Double(rest.x), Double(rest.y))
            #expect(stage.square(at: spot) == square)
            #expect(stage.choice(at: spot) == (board.isLegal(square) ? square : nil))
            // Fingers aren't exact.
            for off in [SIMD2(17.0, 0.0), SIMD2(-17, 0), SIMD2(0, 15), SIMD2(0, -15)] {
                #expect(stage.square(at: spot + off) == square, "\(square) \(off)")
            }
        }
    }

    @Test func justBesideTheEdgeStillCounts() {
        let (stage, _) = makeStage(on: .causeway)
        #expect(stage.choice(at: spot(2, 0, on: stage) + SIMD2(48, 0)) == Point(column: 2, row: 0))
        #expect(stage.square(at: spot(4, 0, on: stage)) == nil)
        #expect(stage.square(at: SIMD2(5, 5)) == nil)
        // A pit is a hole, not a square that was missed.
        let (lake, _) = makeStage(on: .lake)
        #expect(lake.square(at: spot(0, 0, on: lake)) == nil)
    }

    @Test func aTapThatCannotBeAMoveSaysWhere() {
        var (stage, board) = makeStage(on: .span)
        var (placed, missed): ([Point], [Point?]) = ([], [])
        stage.onPlace = { placed.append($0) }
        stage.onMiss = { missed.append($0) }
        play([(0, 0)], on: &board, stage: stage)
        stage.tap(at: spot(0, 0, on: stage))
        #expect(missed == [Point(column: 0, row: 0)])
        stage.advance(by: 0.1)
        stage.advance(by: 0.05)
        #expect(mark(0, 0, on: stage).w > 0.5)
        for _ in 0..<5 { stage.advance(by: 0.1) }
        #expect(mark(0, 0, on: stage).w == 0)
        stage.tap(at: SIMD2(200, 20))
        #expect(missed == [Point(column: 0, row: 0), nil])
        #expect(placed.isEmpty)
    }

    private func mark(_ column: Int, _ row: Int, on stage: BoardStage) -> SIMD4<Float> {
        SIMD4<Float>(stage.maps.marks[stage.maps.index(of: Point(column: column, row: row)) ?? 0])
    }

    private func link(_ column: Int, _ row: Int, on stage: BoardStage) -> SIMD4<Float> {
        SIMD4<Float>(stage.maps.links[stage.maps.index(of: Point(column: column, row: row)) ?? 0])
    }

    @Test func slidingAimsAndLiftingSends() {
        let (stage, _) = makeStage(on: .span)
        var (placed, missed): ([Point], [Point?]) = ([], [])
        stage.onPlace = { placed.append($0) }
        stage.onMiss = { missed.append($0) }
        let start = spot(-1, 2, on: stage)
        stage.pressBegan(at: start)
        #expect(stage.pressedSquare == Point(column: -1, row: 2))
        // It holds on to its square a little, so that it never flickers between two.
        let border = (start + spot(0, 2, on: stage)) / 2
        stage.pressMoved(to: border + SIMD2(3, 0))
        #expect(stage.pressedSquare == Point(column: -1, row: 2))
        stage.pressMoved(to: border + SIMD2(9, 0))
        #expect(stage.pressedSquare == Point(column: 0, row: 2))
        stage.pressMoved(to: spot(1, 1, on: stage))
        stage.advance(by: 0.1)
        #expect(cell(1, 1, on: stage).a.x == 1 && cell(-1, 2, on: stage).a.x == 0)
        stage.tap(at: spot(1, 1, on: stage))
        #expect(placed == [Point(column: 1, row: 1)] && stage.pressedSquare == nil)

        // Sliding off the field takes the finger back without a word.
        stage.pressBegan(at: spot(1, 1, on: stage))
        stage.pressMoved(to: SIMD2(200, 20))
        #expect(stage.pressedSquare == nil)
        stage.tap(at: SIMD2(200, 20))
        #expect(placed.count == 1 && missed.isEmpty)
    }

    /// In a duel against the clock the other side may be next by the time the finger lifts.
    @Test func aTouchEndsWhenTheBoardChangesUnderIt() {
        let (stage, start) = makeStage(on: .span)
        var board = start
        var (placed, missed): ([Point], Int) = ([], 0)
        stage.onPlace = { placed.append($0) }
        stage.onMiss = { _ in missed += 1 }
        stage.pressBegan(at: spot(1, 1, on: stage))
        board.pass()
        stage.show(board, acceptsMoves: true)
        #expect(stage.pressedSquare == nil)
        stage.pressMoved(to: spot(0, 1, on: stage))
        #expect(stage.pressedSquare == nil)
        stage.tap(at: spot(0, 1, on: stage))
        #expect(placed.isEmpty && missed == 0)
        // The next touch counts again.
        stage.pressBegan(at: spot(0, 1, on: stage))
        stage.tap(at: spot(0, 1, on: stage))
        #expect(placed == [Point(column: 0, row: 1)])
    }

    /// VoiceOver can choose any free square, a touch only one that is marked.
    @Test func anUnmarkedSquareIsRefusedOnce() {
        let (stage, _) = makeStage(on: .span)
        var (chosen, missed): ([Point], [Point?]) = ([], [])
        stage.onTarget = { chosen.append($0) }
        stage.onMiss = { missed.append($0) }
        stage.showTargets([Point(column: 0, row: 0)])
        stage.choose(Point(column: 1, row: 1))
        #expect(missed == [Point(column: 1, row: 1)])
        stage.pressBegan(at: spot(1, 1, on: stage))
        stage.tap(at: spot(1, 1, on: stage))
        #expect(missed.count == 2 && chosen.isEmpty)
        stage.choose(Point(column: 0, row: 0))
        #expect(missed.count == 2 && chosen.count == 1)
    }

    @Test func aSquareStaysUnderTheFingerWhileARingCloses() {
        var (stage, board) = makeStage(on: .span)
        play(Array(capture.dropLast(2)), on: &board, stage: stage)
        stage.finishMovements()
        let place = spot(2, 2, on: stage)
        stage.pressBegan(at: place)
        board.place(at: Point(column: 0, row: 1))
        stage.show(board, acceptsMoves: true)
        for _ in 0..<20 {
            stage.advance(by: 0.05)
            #expect(stage.square(at: place) == Point(column: 2, row: 2))
        }
    }

    /// The camera looks at a ring only while nobody can aim. A player who already knows his square
    /// taps it the moment he may, and must not hit the one beside it.
    @Test(arguments: Device.allCases, [Player.black, .red])
    func squaresStayWhereTheyAreOnAPlayersTurn(device: Device, captor: Player) throws {
        let (stage, start) = makeStage(on: .span, device)
        var board = start
        func show(for seconds: Double, tapping: Bool) throws {
            for _ in 0..<Int((seconds * 60).rounded()) {
                stage.advance(by: 1 / 60.0)
                guard tapping else { continue }
                for square in board.field?.squares.filter(board.isLegal) ?? [] {
                    let rest = try #require(stage.restingPoint(of: square))
                    try #require(stage.choice(at: SIMD2(Double(rest.x), Double(rest.y))) == square)
                }
            }
        }
        // The computer is red. With one more move first, it is the one who closes the ring.
        if captor == .red { board.place(at: Point(column: 3, row: 3)) }
        for (column, row) in capture.dropLast(2) { board.place(at: Point(column: column, row: row)) }
        stage.show(board, acceptsMoves: captor == .black)
        stage.finishMovements()
        board.place(at: Point(column: 0, row: 1))
        #expect(board.captures.count == 1 && !board.isFinished)
        stage.show(board, acceptsMoves: captor == .red)
        guard captor == .black else { return try show(for: 3, tapping: true) }

        try show(for: 0.7, tapping: false)
        #expect(stage.camera.pose.zoom < stage.camera.home.zoom, "the ring is worth a look")
        try show(for: 1.15, tapping: false)
        board.place(at: Point(column: 2, row: 3))
        stage.show(board, acceptsMoves: true)
        try show(for: 2, tapping: true)
    }

    @Test func aimingShowsWhatTheMoveWouldDo() {
        var (stage, board) = makeStage(on: .span)
        // One short of a ring round (0, 0).
        play([(0, -1), (0, 0), (-1, 0), (2, 3), (1, 0), (2, 2)], on: &board, stage: stage)
        stage.finishMovements()
        #expect(link(-1, 0, on: stage).max() <= 1)
        stage.pressBegan(at: spot(0, 1, on: stage))
        stage.advance(by: 0.1)
        stage.advance(by: 0.1)
        let around = [(0, 1), (-1, 0), (1, 0), (0, 0), (-1, 1), (1, 1)].map { link($0.0, $0.1, on: stage) }
        #expect(around.contains { max($0.max(), -$0.min()) > 1.5 }, "\(around)")
        stage.pressMoved(to: spot(3, 0, on: stage))
        stage.advance(by: 0.1)
        #expect(link(-1, 0, on: stage).max() <= 1)
        stage.pressEnded()
    }

    @Test func aFighterDoesNotTakeTheTapMeantForTheSquareBehindIt() {
        let stage = makeStage()
        var board = Board()
        play([(0, -3)], on: &board, stage: stage)
        stage.finishMovements()
        let sight = stage.camera.sight
        let head = sight.screen(SIMD2(0, -3), height: 0.95)
        #expect(stage.choice(at: spot(0, -3, on: stage)) == nil)
        #expect(stage.choice(at: head) == Point(column: 0, row: -4))
        // As a target it counts wherever it is touched, unless there is one behind it.
        stage.showTargets([Point(column: 0, row: -3)])
        #expect(stage.choice(at: head) == Point(column: 0, row: -3))
        stage.showTargets([Point(column: 0, row: -3), Point(column: 0, row: -4)])
        #expect(stage.choice(at: head) == Point(column: 0, row: -4))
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

    @Test func pressingShowsAFaintFighter() {
        let stage = makeStage()
        stage.pressBegan(at: spot(1, 1, on: stage))
        stage.advance(by: 0.1)
        stage.advance(by: 0.1)
        #expect(cell(1, 1, on: stage).a == SIMD4(1, 0.5, 0, 0))
        #expect(cell(1, 1, on: stage).b == SIMD4(0, 0, 0, 1))
        #expect(stage.units().filter { $0.model.isFighter }.map(\.instance.state.w) == [0.5])
        stage.pressEnded()
        stage.advance(by: 0.1)
        stage.advance(by: 0.1)
        #expect(cell(1, 1, on: stage).a == .zero)
        #expect(!stage.isBusy)
    }

    // MARK: Stones

    @Test func aFighterArrivesLandsAndRests() {
        let stage = makeStage()
        var board = Board()
        board.place(at: Point(column: 0, row: 0))
        stage.show(board, acceptsMoves: true)
        for _ in 0..<2 { stage.advance(by: 0.1) }
        #expect(cell(0, 0, on: stage).b.y == 0)
        #expect(cell(0, 0, on: stage).a.y == 1)
        let arrive = UnitClips.standard[.arrive]
        let frame = unit(0, 0, on: stage)?.pose.x ?? 0
        #expect(Int(frame) > arrive.first && Int(frame) < arrive.first + arrive.count)
        stage.advance(by: 0.11)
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
        for _ in 0..<5 { stage.advance(by: 0.1) }
        #expect(cell(0, 0, on: stage).a.z > 0)
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).pulse.z < 0)
        stage.advance(by: 0.1)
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
        stage.use(.bomb, by: board.current, at: Point(column: 1, row: -1))
        stage.show(board, acceptsMoves: true)
        waitForBlow(stage)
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
        stage.use(.twist, by: board.current, at: Point(column: 0, row: 0))
        stage.show(board, acceptsMoves: true)
        waitForBlow(stage)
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

    /// A bomb opens a ring and is taken back, after its blow or before it. The ring is simply there again.
    @Test(arguments: [0.1, 2])
    func takingBackASkillIsNoNewCapture(wait: Double) throws {
        let stage = makeStage()
        var board = Board(target: 5, skills: [.bomb])
        play(capture, on: &board, stage: stage)
        run(stage, for: 6)
        let before = board
        #expect(!before.captures.isEmpty)
        let used = board.use(.bomb, at: Point(column: 2, row: 0))
        try #require(used && board.captures.isEmpty)
        #expect(board.lastMove == before.lastMove)
        stage.use(.bomb, by: before.current, at: Point(column: 2, row: 0))
        stage.show(board, acceptsMoves: true)
        run(stage, for: wait)
        stage.takeBack()
        stage.show(before, acceptsMoves: true)
        run(stage, for: 0.6)
        let light = light(on: stage)
        #expect(light.capture.w < 0, "no new ring")
        #expect(!stage.effects(quality: 2).draws.contains { $0.instances > 0 } || wait > 1, "a skill that never struck")
        stage.finishMovements()
        for (point, player) in before.dots {
            let state = cell(point.column, point.row, on: stage).a
            #expect(state.x == (player == .black ? 1 : 2) && state.z == (before.isCaptured(point) ? 1 : 0))
        }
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
                    stage.use(skill, by: board.current, at: target)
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
            #expect(fresh.maps.links == stage.maps.links)
        }
    }

    // MARK: Links

    private func links(_ column: Int, _ row: Int, on stage: BoardStage) -> SIMD4<Float> {
        SIMD4<Float>(stage.maps.links[stage.maps.index(of: Point(column: column, row: row)) ?? 0])
    }

    private func linkCount(on stage: BoardStage) -> Int {
        stage.maps.links.reduce(0) { sum, texel in sum + (0..<4).count { texel[$0] != 0 } }
    }

    private func show(_ dots: [(Int, Int, Player)], walls: [Point] = [], on stage: BoardStage) -> Board {
        var board = Board()
        for (column, row, player) in dots { board.place(at: Point(column: column, row: row), by: player) }
        stage.show(board, acceptsMoves: true)
        stage.finishMovements()
        return board
    }

    @Test func eachPairOfNeighborsHasOneLink() {
        let stage = makeStage()
        let around = [(-1, -1), (0, -1), (1, -1), (-1, 0), (1, 0), (-1, 1), (0, 1), (1, 1)]
        for (column, row) in around {
            _ = show([(0, 0, .black), (column, row, .black), (7, 7, .red)], on: stage)
            #expect(linkCount(on: stage) == 1, "\(column), \(row)")
        }
        // East, south, south-east and south-west, and the Brood counts down.
        _ = show([(0, 0, .red), (1, 0, .red), (-1, 1, .red)], on: stage)
        #expect(links(0, 0, on: stage) == SIMD4(-1, 0, 0, -1))
        // A block of four has its sides, but no cross.
        _ = show([(0, 0, .black), (1, 0, .black), (0, 1, .black), (1, 1, .black)], on: stage)
        #expect(linkCount(on: stage) == 4)
        // Neither enemies nor anyone two squares away.
        _ = show([(0, 0, .black), (1, 0, .red), (2, 0, .black)], on: stage)
        #expect(linkCount(on: stage) == 0)
    }

    @Test func aLinkGrowsOnceTheFighterHasLanded() {
        let stage = makeStage()
        var board = Board()
        play([(0, 0), (5, 5), (1, 0)], on: &board, stage: stage)
        stage.advance(by: 0.1)
        stage.advance(by: 0.1)
        #expect(links(0, 0, on: stage).x == 0)
        for _ in 0..<3 { stage.advance(by: 0.1) }
        #expect(links(0, 0, on: stage).x > 0 && links(0, 0, on: stage).x < 1)
        #expect(stage.isBusy)
        stage.finishMovements()
        #expect(links(0, 0, on: stage).x == 1)
        // Nothing more to upload once it is there.
        let revision = stage.maps.revision
        for _ in 0..<5 { stage.advance(by: 0.1) }
        #expect(stage.maps.revision == revision)
    }

    @Test func aClosedRingReplacesItsLinks() {
        let stage = makeStage()
        var board = Board()
        play(Array(capture.prefix(6)), on: &board, stage: stage)
        stage.finishMovements()
        #expect(links(0, -1, on: stage) == SIMD4(0, 0, 1, 1))
        play(Array(capture.dropFirst(6)), on: &board, stage: stage)
        stage.finishMovements()
        #expect(ground(0, -1, on: stage).z == 12)
        // Only those of the Brood outside are left. The prisoner has none.
        #expect(linkCount(on: stage) == 2)
        #expect(links(-1, 1, on: stage) == SIMD4(0, 0, -1, 0))
        #expect(links(1, 1, on: stage) == SIMD4(0, 0, 0, -1))
    }

    @Test func ghostsLinkAndPrisonersDoNot() {
        let stage = makeStage()
        var board = Board(redSkills: [.ghost])
        play(Array(capture.prefix(7)), on: &board, stage: stage)
        stage.finishMovements()
        #expect(links(0, 0, on: stage) == .zero)
        // Both play somewhere far away, until Red can wake its prisoner.
        for column in 0..<40 where board.status(of: .ghost) != .ready {
            play([(-20 + column, -20 - column % 2 * 4)], on: &board, stage: stage)
        }
        let isAwake = board.use(.ghost, at: Point(column: 0, row: 0))
        #expect(isAwake)
        stage.show(board, acceptsMoves: true)
        stage.finishMovements()
        // To its two neighbors outside the ring.
        #expect(links(0, 0, on: stage) == SIMD4(0, 0, -1, -1))
    }

    @Test func linksOfAFullFieldAreCheap() {
        let stage = makeStage()
        var board = Board()
        // Four in a row for each side, so that nobody is captured.
        for row in 0..<20 {
            for column in 0..<20 where (column, row) != (10, 10) {
                board.place(at: Point(column: column - 10, row: row - 10), by: column % 8 < 4 ? .black : .red)
            }
        }
        stage.show(board, acceptsMoves: true)
        stage.focus(on: Point(column: 0, row: 0))
        stage.finishMovements()
        #expect(linkCount(on: stage) > 600)
        let revision = stage.maps.revision
        let time = ContinuousClock().measure {
            board.place(at: Point(column: 0, row: 0), by: .black)
            stage.show(board, acceptsMoves: true)
        }
        #expect(time < .milliseconds(100), "\(time)")
        stage.finishMovements()
        // Only the rows next to the new fighter go to the GPU.
        #expect(stage.maps.linkRows.count { $0 > revision } <= 2)
    }

    // MARK: What the shader hears

    @Test func theShaderHearsOfACapture() {
        let stage = makeStage()
        var board = Board()
        func capture() -> SIMD4<Float> { stage.uniforms(width: 390, height: 844, quality: 2, seed: 0).capture }
        play(Array(self.capture.prefix(6)), on: &board, stage: stage)
        #expect(capture().w < 0)
        play([(0, 1)], on: &board, stage: stage)
        #expect(capture().w < 0)
        for _ in 0..<5 { stage.advance(by: 0.1) }
        let ring = capture()
        #expect(abs(ring.x) < 0.01 && abs(ring.y) < 0.01 && abs(ring.z - 1) < 0.01)
        // The first prisoner turns to stone 0.41 s after the move.
        #expect(abs(ring.w - 0.11) < 0.02)
        for _ in 0..<25 { stage.advance(by: 0.1) }
        #expect(capture().w < 0)
    }

    // MARK: Camera

    @Test func theFieldOfTheNextMatchIsFramedAnew() {
        let (stage, _) = makeStage(on: .span)
        let span = stage.camera.home
        stage.show(Board(field: .named(.causeway)), acceptsMoves: true)
        stage.finishMovements()
        #expect(stage.camera.pose == stage.camera.home && stage.camera.home.zoom < span.zoom)
        #expect(stage.maps.cellA.filter { SIMD4<Float>($0).x != 4 }.count == 50)
    }

    /// Lets time pass in frames, as one long step is clamped.
    private func run(_ stage: BoardStage, for seconds: Double) {
        for _ in 0..<Int((seconds * 60).rounded(.up)) { stage.advance(by: 1 / 60.0) }
    }

    /// The camera looks at a ring that closes and comes back.
    @Test(arguments: [Device.phone, .tabletOnItsSide])
    func aClosingRingGetsALookFromCloser(device: Device) throws {
        var (stage, board) = makeStage(on: .span, device)
        play(Array(capture.dropLast(2)), on: &board, stage: stage)
        stage.finishMovements()
        board.place(at: Point(column: 0, row: 1))
        stage.show(board, acceptsMoves: false)
        run(stage, for: BoardTiming.capture(stones: 1).hit + 0.1)
        #expect(stage.camera.pose.zoom < stage.camera.home.zoom)
        #expect(stage.camera.pose.tilt > stage.camera.home.tilt)
        for point in capture.prefix(7) {
            let place = try #require(stage.screenPoint(of: Point(column: point.0, row: point.1)))
            #expect(place.x > 0 && place.x < device.size.x)
        }
        run(stage, for: 3)
        #expect(stage.camera.pose == stage.camera.home)
    }

    @Test func aSwiftMatchKeepsTheCameraWhereItIs() {
        for (isSwift, still) in [(true, false), (false, true)] {
            var (stage, board) = makeStage(on: .span, still: still)
            stage.isSwift = isSwift
            play(Array(capture.dropLast(2)), on: &board, stage: stage)
            stage.finishMovements()
            board.place(at: Point(column: 0, row: 1))
            stage.show(board, acceptsMoves: true)
            for _ in 0..<20 {
                stage.advance(by: 0.05)
                #expect(stage.camera.pose == stage.camera.home)
            }
        }
    }

    // MARK: Fields

    @Test func beyondTheEdgeIsNothing() {
        let (stage, _) = makeStage(on: .lake)
        #expect(cell(0, 0, on: stage).a == SIMD4(4, 1, 0, 0), "a pit")
        #expect(cell(5, 0, on: stage).a == SIMD4(4, 0, 0, 0))
        #expect(cell(1, 1, on: stage).a == .zero)
        // Bit 4 of 8 is the north west, where the pit is.
        #expect(mark(1, 1, on: stage).x > 0 && mark(2, 2, on: stage).x == 0)
        // The board of the old rules has no end.
        let endless = makeStage()
        endless.show(Board(), acceptsMoves: true)
        #expect(cell(20, 20, on: endless).a == .zero)
    }

    @Test func theFallenStandInStone() throws {
        let (stage, board) = makeStage(on: .span)
        for point in board.fallen {
            #expect(cell(point.column, point.row, on: stage).a.x == 5)
            let figure = try #require(unit(point.column, point.row, on: stage))
            #expect(figure.state.x == 1 && figure.state.z == 2)
        }
        #expect(!board.fallen.isEmpty)
    }

    /// Pieces of the field in the air, without those that always hang beyond its edge.
    private func falling(on stage: BoardStage) -> Int {
        stage.units().count { unit in
            if case .slab = unit.model { unit.instance.place.z > Float(stage.camera.field.low.y) } else { false }
        }
    }

    /// A ring in the corner at the top, leaning on both edges, wins and takes its ground down.
    @Test func theGroundOfTheLastRingFalls() throws {
        for still in [false, true] {
            let stage = BoardStage()
            stage.reducesMotion = still
            stage.size = Device.phone.size
            var moments: [BoardStage.Moment] = []
            stage.onMoment = { moments.append($0) }
            stage.catalog.slabs = 3
            var board = Board(target: 1, field: .named(.causeway))
            stage.show(board, acceptsMoves: true)
            stage.advance(by: 0.01)
            let top = -5
            play([(-1, top), (-2, top), (-1, top + 1), (2, 2)], on: &board, stage: stage)
            #expect(!board.isFinished)
            play([(-2, top + 2)], on: &board, stage: stage)
            #expect(board.isFinished && board.ending == .target)
            let square = Point(column: -2, row: top + 1)
            #expect(cell(square.column, square.row, on: stage).a.x != 4)
            var (slabs, cracks): (Int, Float) = (0, 0)
            for _ in 0..<60 {
                stage.advance(by: 0.05)
                slabs = max(slabs, falling(on: stage))
                cracks = min(cracks, mark(square.column, square.row, on: stage).y)
            }
            #expect(cell(square.column, square.row, on: stage).a.x == 4)
            #expect(slabs == 2)
            #expect(moments.contains(.breakOut) == !still)
            if !still { #expect(cracks < -0.5) }
            #expect(falling(on: stage) == 0)
            // The winners stand where they stood.
            #expect(unit(-1, top, on: stage)?.state.w == 1)

            // Playing again puts it all back.
            stage.show(Board(target: 1, field: .named(.causeway)), acceptsMoves: true)
            #expect(cell(square.column, square.row, on: stage).a == .zero)
        }
    }

    /// Both ways from the fighter who closed the ring, along the edge too, within half a second.
    @Test func lightRunsRoundAClosingRing() {
        var (stage, board) = makeStage(on: .causeway)
        var moments: [BoardStage.Moment] = []
        stage.onMoment = { moments.append($0) }
        play([(-1, 0), (-2, 1), (-1, 1), (2, 2), (-1, 2), (2, 3), (-2, 3), (2, 4)], on: &board, stage: stage)
        stage.finishMovements()
        #expect(board.captures.isEmpty)
        play([(-2, -1)], on: &board, stage: stage)
        #expect(board.captures.count == 1)
        run(stage, for: BoardTiming.capture(stones: 1).hit + 0.3)
        let (near, far) = (ground(-1, 0, on: stage).w, ground(-2, 3, on: stage).w)
        #expect(near > 0.2 && far < near, "\(near) \(far)")
        // Beyond the edge the ground is taken too, up to the lip.
        run(stage, for: 1.2)
        #expect(ground(-2, 3, on: stage).w == 1 && ground(-3, 1, on: stage).w == 1)
        #expect(moments == [.rim])
    }

    @Test func nothingTallStandsNearThePlayer() {
        for place in Field.Place.allCases {
            let (stage, board) = makeStage(on: place)
            stage.catalog.ruins = Set(UnitModel.Ruin.allCases)
            stage.catalog.props = 4
            stage.catalog.slabs = 3
            let pits = board.field?.pits ?? []
            for unit in stage.units() where !unit.model.isFighter {
                let spot = SIMD2(Double(unit.instance.place.x), Double(unit.instance.place.z))
                #expect(spot.y < stage.camera.field.high.y - 1, "\(place) \(unit.model)")
                if case .ruin = unit.model, spot.y > stage.camera.field.low.y {
                    #expect(pits.contains(Point(nearest: spot)) || abs(spot.x) > stage.camera.field.half.x - 0.5)
                }
            }
            // A mirror image throws no shadow, and is drawn inside out.
            #expect(stage.units().contains { $0.instance.pose.w < 0 } == (place == .nave))
        }
    }

    @Test func whoeverCanBeCapturedRaisesHisGuard() {
        var (stage, board) = makeStage(on: .span)
        play([(0, 0), (0, -1), (2, 3), (-1, 0), (3, 2), (1, 0)], on: &board, stage: stage)
        for _ in 0..<12 { stage.advance(by: 0.1) }
        #expect(board.current == .black)
        #expect(mark(0, 0, on: stage).z == 1 && mark(2, 3, on: stage).z == 0)
        stage.showsThreats = false
        stage.show(board, acceptsMoves: true)
        for _ in 0..<6 { stage.advance(by: 0.1) }
        #expect(mark(0, 0, on: stage).z == 0)
    }

    /// Never among the flashes of a move, and never cut off.
    @Test func lightningWaitsForAQuietMoment() {
        let (stage, _) = makeStage(on: .crown)
        var light: [Float] = []
        for _ in 0..<900 {
            stage.advance(by: 1 / 60.0)
            light.append(self.light(on: stage).place4.w)
        }
        #expect(light.max() ?? 0 > 0.9)
        #expect(zip(light, light.dropFirst()).allSatisfy { abs($0 - $1) < 0.25 })
        #expect(light.count { $0 > 0 } < 180)
        stage.dimsFlashes = true
        for _ in 0..<900 {
            stage.advance(by: 1 / 60.0)
            #expect(self.light(on: stage).place4.w == 0)
        }
    }

    @Test func theRimTellsWhoseTurnItIs() {
        var (stage, board) = makeStage(on: .span)
        for _ in 0..<5 { stage.advance(by: 0.1) }
        #expect(light(on: stage).place3 == SIMD4(1, 0, 1, 0))
        play([(0, 0)], on: &board, stage: stage)
        for _ in 0..<5 { stage.advance(by: 0.1) }
        #expect(light(on: stage).place3 == SIMD4(0, 1, 1, 0))
        #expect(light(on: stage).place6 == SIMD4(0, -0.5, 3.5, 5))
        // Boards of the old rules have no rim.
        #expect(light(on: makeStage()).place3.z == 0)
    }

    // MARK: The map of a night

    private func island(_ id: Int, step: Int, lane: Int = 0, _ state: RoadIsland.State, trial: Int? = nil) -> RoadIsland {
        RoadIsland(id: id, field: id % 2 == 0 ? .span : .lake, step: step, lane: lane, state: state, trial: trial, isGiant: step == 9)
    }

    private func roadStage(_ device: Device = .phone) -> BoardStage {
        let stage = BoardStage()
        stage.catalog.slabs = 3
        stage.isHero = true
        stage.road = RoadScene(
            islands: [
                island(100, step: 0, .passed), island(101, step: 1, .here), island(0, step: 2, lane: -1, .open),
                island(1, step: 2, lane: 1, .open), island(203, step: 3, .ahead, trial: 2), island(209, step: 9, .ahead),
            ], focus: 0)
        stage.size = device.size
        stage.insets = device.insets
        for _ in 0..<5 { stage.advance(by: 0.1) }
        return stage
    }

    @Test(arguments: Device.allCases)
    func theOpenIslandsLieWhereTheyCanBeTouched(device: Device) throws {
        let stage = roadStage(device)
        let left = try #require(stage.place(ofIsland: 0))
        let right = try #require(stage.place(ofIsland: 1))
        #expect(right.x - left.x > 100)
        let isWide = device == .tabletOnItsSide
        for place in [left, right] {
            #expect(place.x > 20 && place.x < device.size.x * (isWide ? 0.54 : 1) - 20)
            #expect(place.y > device.size.y * 0.12 && place.y < device.size.y * (isWide ? 0.8 : 0.56))
        }
        #expect(stage.place(ofIsland: 7) == nil)
        #expect(!stage.isBusy, "a map at rest costs nothing")
    }

    /// Whoever leaves a match for the map or another scene leaves all of it behind, however soon.
    @Test(arguments: [0, 0.3, 1, 2, 4, 12], [true, false])
    func nothingOfTheMatchFollowsThePlayer(wait: Double, toTheMap: Bool) {
        let fresh = toTheMap ? roadStage() : makeStage()
        let stage = BoardStage()
        stage.size = Device.phone.size
        stage.insets = Device.phone.insets
        stage.catalog.slabs = 3
        var board = Board(target: 1, field: .named(.span))
        stage.show(board, acceptsMoves: true)
        play(Array(capture), on: &board, stage: stage)
        #expect(board.isFinished)
        run(stage, for: wait)
        stage.isHero = true
        stage.road = fresh.road
        while stage.darkness < 1 { stage.advance(by: 1 / 60.0) }
        // Nor does anything begin there that the match still had before it.
        stage.onMoment = { Issue.record("\($0) after the match") }
        for _ in 0..<40 {
            #expect(stage.maps.hasEdge == toTheMap)
            #expect(stage.maps.cellA == fresh.maps.cellA, "no square of the last field")
            #expect(stage.maps.cellB == fresh.maps.cellB)
            #expect(stage.maps.ground == fresh.maps.ground)
            #expect(stage.maps.links == fresh.maps.links)
            #expect(stage.maps.marks == fresh.maps.marks)
            if toTheMap { #expect(stage.effects(quality: 2).draws.isEmpty) }
            stage.advance(by: 0.1)
        }
        // The board is there again for whoever comes back to it.
        stage.isHero = false
        stage.finishMovements()
        #expect(stage.maps.ground != fresh.maps.ground)
    }

    /// Stone of every place, light on the way ahead, and none of the giant's fire from the title.
    @Test func theMapShowsWhereThePlayerCanGo() {
        let stage = roadStage()
        let looks = Set(stage.units().filter { $0.instance.look.x == 4 }.map { SIMD2($0.instance.look.z, $0.instance.look.w) })
        // Span and lake, here, open and ahead, and the stepping stones between them.
        #expect(looks.isSuperset(of: [SIMD2(2, 1), SIMD2(1, 1), SIMD2(2, 0.4), SIMD2(2, 0), .zero]))
        #expect(stage.effects(quality: 2).draws.isEmpty)
    }

    /// Title, map and words lie one below the other. The numbers are where they are on the
    /// simulators: the end of the title and the beginning of the words, in points.
    @Test(arguments: [
        (SIMD2(402.0, 874.0), 105.0, 555.0), (SIMD2(393, 852), 102, 533), (SIMD2(470, 684), 44, 375), (SIMD2(834, 1210), 80, 850),
    ])
    func theMapLiesBetweenTheTitleAndTheWords(size: SIMD2<Double>, title: Double, words: Double) throws {
        let stage = makeStage(width: size.x, height: size.y)
        stage.isHero = true
        for step in 0...1 {
            let roads = [island(0, step: step, lane: -1, .open), island(1, step: step, lane: 1, .open)]
            let lord = island(202, step: 2, .ahead, trial: 1)
            stage.road = RoadScene(
                islands: [island(99, step: step - 1, .here)] + roads + [island(201, step: 1, .ahead), lord].filter { $0.step > step },
                focus: 0)
            stage.finishMovements()
            let here = try #require(stage.place(ofIsland: 99)), end = try #require(stage.place(ofIsland: 202))
            // A lord is about 30 points tall there.
            #expect(end.y - 30 > title && here.y < words, "\(end.y) \(here.y)")
            for road in roads {
                let place = try #require(stage.place(ofIsland: road.id))
                #expect(place.y > end.y && place.y + 50 < words && place.x > 40 && place.x < size.x - 40)
            }
        }
    }

    /// The lord who ends the watch stands clear of the smoke, and those after him don't.
    @Test func theSmokeOpensUpToTheNextLord() {
        let road = RoadScene(
            islands: [
                island(99, step: -1, .here), island(0, step: 0, lane: -1, .open), island(1, step: 0, lane: 1, .open),
                island(201, step: 1, .ahead), island(202, step: 2, .ahead, trial: 1), island(205, step: 5, .ahead, trial: 2),
            ], focus: 0)
        func isClear(_ island: RoadIsland) -> Bool {
            let spot = RoadScene.spot(of: island)
            return abs(spot.x - Double(road.clearing.x)) < Double(road.clearing.z)
                && abs(spot.y - Double(road.clearing.y)) < Double(road.clearing.w)
        }
        #expect(road.islands.map(isClear) == [true, true, true, true, true, false])
    }

    /// The last picture of the way down is the first one of the match.
    @Test func theDiveEndsInTheMatch() {
        let stage = roadStage()
        #expect(stage.units().contains { $0.model == .veteran })
        stage.dive(to: 0)
        #expect(stage.diveTime == RoadScene.diveTime)
        run(stage, for: stage.diveTime)
        let middle = RoadScene.spot(of: stage.road?.islands[2] ?? island(0, step: 0, .open))
        let field = Field.named(.span)
        let map = field.squares.map { stage.steadySight.screen(middle + $0.spot * RoadScene.scale) }
        stage.isHero = false
        #expect(stage.darkness == 0)
        stage.show(Board(field: field), acceptsMoves: true)
        #expect(stage.open() == 0)
        // In the thick of the cloud, which then opens.
        #expect(light(on: stage).place3.z == 2)
        let match = field.squares.map { stage.steadySight.screen($0.spot) }
        for (a, b) in zip(map, match) { #expect(abs(a.x - b.x) < 1 && abs(a.y - b.y) < 1) }
        #expect(stage.choice(at: spot(1, 1, on: stage)) == Point(column: 1, row: 1))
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
        #expect(stage.camera.pose.tilt == stage.camera.home.tilt)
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

    // MARK: Fighters

    @Test func fightersKeepTheirLookAndPace() {
        let points = (0..<40).flatMap { row in (0..<40).map { Point(column: $0 - 20, row: row - 20) } }
        for player in [Player.black, .red] {
            let looks = points.map { $0.look(for: player) }
            for look in UnitModel.fighters(of: player) {
                #expect(looks.count { $0 == look } > points.count / 4)
            }
        }
        #expect(points.allSatisfy { (0..<1).contains($0.chance(2)) && $0.chance(2) == $0.chance(2) })
    }

    @Test func enemiesFaceEachOtherAndRingsFaceInwards() {
        let stage = makeStage()
        var board = Board()
        play([(0, 0), (3, 0)], on: &board, stage: stage)
        stage.finishMovements()
        #expect(isClose(way(unit(0, 0, on: stage)), SIMD2(1, 0)))
        #expect(isClose(way(unit(3, 0, on: stage)), SIMD2(-1, 0)))

        let ring = makeStage()
        board = Board()
        play(Array(capture.dropLast()), on: &board, stage: ring)
        ring.finishMovements()
        #expect(isClose(way(unit(0, -1, on: ring)), SIMD2(0, 1)))
        #expect(isClose(way(unit(1, 0, on: ring)), SIMD2(-1, 0)))
        #expect(unit(1, 0, on: ring)?.look.w == 1)
    }

    @Test func aRingStrikesTheMomentItsPrisonerTurnsToStone() {
        let stage = makeStage()
        var board = Board()
        play(Array(capture.dropLast()), on: &board, stage: stage)
        let clips = UnitClips.standard
        for _ in 0..<3 { stage.advance(by: 0.1) }
        let strike = Int(unit(0, -1, on: stage)?.pose.x ?? 0)
        #expect((clips[.strike].first..<clips[.brace].first + 100).contains(strike))
        #expect(unit(0, 0, on: stage)?.state.x == 0)
        stage.finishMovements()
        let brace = Float(clips[.brace].first + clips[.brace].count - 1)
        // The one that closed the ring braces as well.
        for point in [(0, -1), (-1, 0), (1, 0), (0, 1)] { #expect(unit(point.0, point.1, on: stage)?.pose.x == brace) }

        // Stone doesn't move, everyone else breathes.
        let stone = unit(0, 0, on: stage)
        #expect(stone?.state.x == 1)
        stage.advance(by: 0.1)
        #expect(unit(0, 0, on: stage) == stone)
    }

    @Test func freedFightersComeBackToLife() {
        let stage = makeStage()
        var board = Board(target: 50, skills: [.bomb])
        play(capture, on: &board, stage: stage)
        stage.finishMovements()
        board.use(.bomb, at: Point(column: 1, row: -1))
        stage.use(.bomb, by: board.current, at: Point(column: 1, row: -1))
        stage.show(board, acceptsMoves: true)
        waitForBlow(stage)
        stage.finishMovements()
        let prisoner = board.dot(at: Point(column: 0, row: 0)) == nil ? nil : unit(0, 0, on: stage)
        #expect(prisoner?.state.x ?? 0 == 0)
        #expect(unit(-1, 0, on: stage)?.look.w == 0)
    }

    @Test func theWinnersCheer() {
        let stage = makeStage()
        var board = Board(target: 1)
        play([(5, 5), (6, 6)], on: &board, stage: stage)
        play(Array(capture.dropLast()), on: &board, stage: stage)
        #expect(board.isFinished)
        for _ in 0..<30 { stage.advance(by: 0.1) }
        let cheer = UnitClips.standard[.cheer]
        let isCheering = { (unit: UnitInstance?) in Int(unit?.pose.x ?? 0) >= cheer.first }
        #expect(isCheering(unit(5, 5, on: stage)))
        #expect(!isCheering(unit(6, 6, on: stage)))
        stage.show(Board(target: 1), acceptsMoves: true)
        stage.finishMovements()
        #expect(stage.units().isEmpty)
    }

    @Test func aBoxTurnsItsFightersAlong() throws {
        let stage = makeStage()
        var board = Board(target: 50, skills: [.twist])
        play([(0, -1), (9, 9)], on: &board, stage: stage)
        stage.finishMovements()
        board.use(.twist, at: Point(column: 0, row: 0))
        stage.use(.twist, by: board.current, at: Point(column: 0, row: 0))
        stage.show(board, acceptsMoves: true)
        waitForBlow(stage)
        let start = try #require(stage.units().first { abs($0.instance.place.x) < 2 }?.instance)
        #expect(isClose(SIMD2(start.place.x, start.place.z), SIMD2(0, -1)))
        // It casts the skill itself, so it looks at the middle of the box.
        #expect(isClose(way(start), SIMD2(0, 1)))
        stage.finishMovements()
        #expect(unit(1, 0, on: stage) != nil)
    }

    @Test func wallsRiseWholeAndFightersFadeOut() {
        let stage = makeStage()
        var board = Board(target: 50, skills: [.wall, .bomb])
        play([(0, 0), (6, 6)], on: &board, stage: stage)
        stage.finishMovements()
        board.use(.wall, at: Point(column: 1, row: 0))
        stage.show(board, acceptsMoves: true)
        stage.advance(by: 0.1)
        let wall = unit(1, 0, on: stage)
        #expect(wall?.place.y ?? 0 < -0.5 && wall?.state.w == 1 && wall?.look.x == 0)
        stage.finishMovements()
        #expect(unit(1, 0, on: stage)?.place.y == 0)
        stage.show(Board(), acceptsMoves: true)
        stage.advance(by: 0.1)
        #expect(unit(0, 0, on: stage)?.state.w ?? 1 < 1)
    }

    @Test func dressingLiesAtTheCornersOfSquares() {
        let props = Dressing.props(around: Point(column: 16, row: -32), reach: 40, kinds: 3)
        #expect(props.count > 400 && props.count < 1_200)
        #expect(props == Dressing.props(around: Point(column: 16, row: -32), reach: 40, kinds: 3))
        for prop in props {
            let place = SIMD2(prop.instance.place.x, prop.instance.place.z)
            let corner = place - place.rounded(.down) - 0.5
            #expect(abs(corner.x) < 0.13 && abs(corner.y) < 0.13)
        }
        #expect(Dressing.props(around: Point(column: 0, row: 0), reach: 40, kinds: 0).isEmpty)
    }

    @Test func theTitleShowsASoldierBeforeAMonster() {
        let stage = makeStage()
        stage.isHero = true
        for _ in 0..<8 { stage.advance(by: 0.1) }
        let units = stage.units()
        #expect(units.map(\.model) == [.veteran, .giant])
        #expect(isClose(way(units.first?.instance), SIMD2(0, -1)))
        #expect(units.last?.instance.place.z == -27)
    }

    /// Between the soldier and the middle of the view, on every screen and in every menu.
    @Test(arguments: [SIMD2(375.0, 667.0), SIMD2(402, 874), SIMD2(1194, 834)], [Float(0.16), 0.28, 0.38, 0.82])
    func theGiantsHeadShowsBesideTheSoldier(size: SIMD2<Double>, across: Float) throws {
        let stage = BoardStage()
        stage.size = size
        stage.isHero = true
        stage.hero = HeroFrame(center: SIMD2(across, 0.45), radius: 0.12, phase: 0)
        stage.advance(by: 0.1)
        let giant = try #require(stage.units().last { $0.model == .giant }?.instance)
        let place = stage.steadySight.screen(SIMD2(Double(giant.place.x), Double(giant.place.z)), height: 10) / size
        #expect(abs(place.x - Double(across < 0.5 ? across + 0.2 : across - 0.2)) < 0.01)
        // The top edge cuts the horns off.
        #expect(place.y > -0.1 && place.y < 0.1)
        #expect(giant.pose.w == 17 && giant.pose.z == 1)
    }

    @Test func theGiantCrossesOverSmoothly() {
        var last = HeroFrame(center: SIMD2(0.38, 0.4), radius: 0.1, phase: 0).giant
        #expect(abs(last - 0.58) < 0.001)
        for step in 1...44 {
            let giant = HeroFrame(center: SIMD2(0.38 + 0.01 * Float(step), 0.4), radius: 0.1, phase: 0).giant
            #expect(abs(giant - last) < 0.02)
            last = giant
        }
        #expect(abs(last - 0.62) < 0.001)
    }

    // MARK: Facing the player

    @Test func nobodyTurnsTheirBackOnThePlayer() {
        let stage = makeStage()
        var board = Board(target: 50)
        // Monsters right below, and to either side below, of soldiers.
        play([(0, 0), (0, 2), (4, 0), (5, 3), (-4, 0), (-5, 3), (8, 0)], on: &board, stage: stage)
        stage.finishMovements()
        for (point, player) in board.dots where player == .red {
            let way = way(unit(point.column, point.row, on: stage))
            #expect(way.y > -0.51, "\(point) looks away")
            #expect(way.y < 0, "\(point) doesn't look up at its enemy")
        }
        // The nearer side to whoever they look at.
        #expect(way(unit(5, 3, on: stage)).x < 0)
        #expect(way(unit(-5, 3, on: stage)).x > 0)
    }

    @Test func aRingTurnsInwardsOnlyToStrike() {
        let stage = makeStage()
        var board = Board()
        play(Array(capture.prefix(6)), on: &board, stage: stage)
        stage.finishMovements()
        play([capture[6]], on: &board, stage: stage)
        #expect(!board.captures.isEmpty)
        // The soldier below the prisoner has its back to the player for the blow.
        var least: Float = 1
        for _ in 0..<12 {
            stage.advance(by: 0.05)
            least = min(least, way(unit(0, 1, on: stage)).y)
        }
        #expect(least < -0.99)
        #expect(stage.isBusy)
        stage.finishMovements()
        #expect(way(unit(0, 1, on: stage)).y > -0.51)
        #expect(!stage.isBusy)
    }

    // MARK: The battle light

    @Test func theLightFollowsTheFighters() {
        let stage = makeStage()
        #expect(light(on: stage).pool == .zero && light(on: stage).hero.w == 1)
        var board = Board()
        play([(2, 0), (6, 4)], on: &board, stage: stage)
        stage.advance(by: 0.1)
        let before = light(on: stage).pool
        #expect(before != .zero && before != SIMD4(4, 2, 2, 2), "it has to glide")
        stage.finishMovements()
        #expect(light(on: stage).pool == SIMD4(4, 2, 2, 2))
        stage.isHero = true
        stage.finishMovements()
        #expect(light(on: stage).hero.w == 0)
    }

    // MARK: The opening

    private func duelStage(width: Double = 402, height: Double = 874) -> BoardStage {
        let stage = makeStage(width: width, height: height)
        stage.catalog.walls = 2
        stage.catalog.props = 3
        stage.isHero = true
        stage.cast = .duel
        stage.hero = MenuLayout(size: CGSize(width: width, height: height)).hero(for: .trials, phase: 0)
        stage.finishMovements()
        return stage
    }

    @Test(arguments: [SIMD2(375.0, 647.0), SIMD2(402, 778), SIMD2(820, 1136), SIMD2(1180, 776)])
    func aDuelOpensFaceToFace(size: SIMD2<Double>) throws {
        let stage = duelStage(width: size.x, height: size.y)
        let units = stage.units()
        let soldier = try #require(units.first { $0.model == .veteran }).instance
        let monster = try #require(units.first { $0.model == .brute }).instance
        #expect(way(soldier).x > 0.8 && way(monster).x < -0.7)
        // Both are whole, and clear of the words beside them on a wide screen.
        let end = MenuLayout(size: CGSize(width: size.x, height: size.y)).isWide ? size.x * 0.56 : size.x
        for (figure, reach) in [(soldier, 0.45), (monster, 0.5)] {
            for side in [-reach, reach] {
                let place = stage.steadySight.screen(SIMD2(Double(figure.place.x) + side, Double(figure.place.z)))
                #expect(place.x > -2 && place.x < end + 2, "\(place.x) of \(end)")
            }
        }
    }

    @Test func theCameraComesDownWithoutACut() {
        let stage = duelStage()
        func gap(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> Double { ((a - b) * (a - b)).sum().squareRoot() }
        let start = stage.sight
        #expect(stage.open() == 1.6)
        #expect(!stage.isHero && stage.isBusy)
        #expect(gap(stage.sight.position, start.position) < 0.001)
        #expect(gap(stage.sight.back, start.back) < 0.001 && stage.sight.lens == start.lens)

        var last = stage.sight
        var lastLight = light(on: stage)
        for _ in 0..<98 {
            stage.advance(by: 1 / 60)
            let sight = stage.sight
            let light = light(on: stage)
            #expect(stage.darkness == 0)
            // A smooth way of about 20 steps, always further from the ground.
            #expect(gap(sight.position, last.position) < 1)
            #expect(sight.position.y > last.position.y - 0.02)
            #expect(light.hero.x <= lastLight.hero.x && light.hero.w >= lastLight.hero.w)
            (last, lastLight) = (sight, light)
        }
        #expect(!stage.units().contains { $0.model == .veteran || $0.model == .brute })
        #expect(stage.sight == stage.camera.sight)
        #expect(lastLight.hero == SIMD4(0, 0, 0, 1))
        stage.finishMovements()
        #expect(!stage.isBusy)
    }

    /// Halfway through, a tap means the square under the finger. A far one comes closer.
    @Test func tapsCountWhileTheCameraComesDown() throws {
        let stage = duelStage()
        stage.show(Board(field: .named(.span)), acceptsMoves: true)
        var placed: [Point] = []
        stage.onPlace = { placed.append($0) }
        stage.open()
        stage.advance(by: 0.1)
        for spot in [SIMD2(200.0, 60.0), SIMD2(20, 420), SIMD2(200, 700)] {
            stage.tap(at: spot)
            let point = try #require(placed.last)
            #expect(stage.camera.isVisible(point.spot), "\(point)")
        }
        #expect(placed.count == 3)
        for _ in 0..<10 { stage.advance(by: 0.08) }
        let place = try #require(stage.screenPoint(of: Point(column: 1, row: 1)))
        stage.tap(at: SIMD2(place.x, place.y))
        #expect(placed.last == Point(column: 1, row: 1))
    }

    @Test func theOpeningIsAShortFadeWithReduceMotion() {
        let stage = duelStage()
        stage.reducesMotion = true
        #expect(stage.open() == 0.4)
        for _ in 0..<4 { stage.advance(by: 0.1) }
        #expect(stage.darkness < 0.001)
        #expect(stage.steadySight == stage.camera.steadySight)
        // Without a scene there is nothing to come down from.
        #expect(stage.open() == 0)
    }

    @Test func aLordIsLetGoOnceHeHasDissolved() {
        let stage = lordStage(Lord(id: 2, isBeaten: false), lords: [2])
        stage.catalog.clips[.lord(2)] = .standard
        stage.open()
        stage.advance(by: 0.1)
        #expect(stage.lordsToLoad == [2])
        #expect(stage.units().contains { $0.model == .lord(2) })
        for _ in 0..<8 { stage.advance(by: 0.1) }
        #expect(stage.lordsToLoad.isEmpty)
    }

    @Test func onlyTheFirstOfEachSideGetsAnEntrance() {
        let stage = makeStage()
        var board = Board()
        for (index, move) in [(0, 0), (1, 1), (3, 0), (4, 1)].enumerated() {
            play([move], on: &board, stage: stage)
            for _ in 0..<5 { stage.advance(by: 0.1) }
            let light = light(on: stage)
            if index < 2 {
                #expect(light.pulse.w == 4 && light.pulse.x == Float(move.0) && light.pulse.z > 0)
                #expect(light.hero.w > 1.2 && light.hero.w <= 1.5)
                #expect(stage.steadySight.distance < stage.camera.settledSight(at: stage.camera.pose).distance)
            } else {
                #expect(light.pulse.z < 0 && light.hero.w == 1)
            }
            stage.finishMovements()
            #expect(self.light(on: stage).hero.w == 1)
        }
    }

    // MARK: The winning shot

    /// Black wins with a ring around one monster. Others of both sides stand close and far.
    private func wonBoard(on stage: BoardStage) -> Board {
        var board = Board(target: 1)
        play([(0, -1), (0, 0), (-1, 0), (2, 0), (1, 0), (7, 7), (-8, 3), (0, 3), (0, 1)], on: &board, stage: stage)
        return board
    }

    @Test func onlyTheLastRingStaysInTheLight() throws {
        let stage = makeStage()
        let board = wonBoard(on: stage)
        #expect(board.winner == .black)
        #expect(stage.units().allSatisfy { $0.instance.look.w >= 0 }, "not before the blow")
        stage.finishMovements()
        for star in [(0, -1), (-1, 0), (1, 0), (0, 1), (0, 0)] {
            #expect(try #require(unit(star.0, star.1, on: stage)).look.w >= 0)
            #expect(cell(star.0, star.1, on: stage).b.z == 0)
        }
        for other in [(7, 7), (-8, 3)] {
            #expect(try #require(unit(other.0, other.1, on: stage)).look.w == -1)
            #expect(cell(other.0, other.1, on: stage).b.z == -1)
        }
        // Living monsters next to the ring are gone, but not from the board.
        for near in [(2, 0), (0, 3)] {
            #expect(try #require(unit(near.0, near.1, on: stage)).state.w == 0)
            #expect(cell(near.0, near.1, on: stage).a.y == 0)
        }
        #expect(stage.maps.links.allSatisfy { $0 == .zero })
        let light = light(on: stage)
        #expect(light.access.w == 1 && light.capture == SIMD4(0, 0, 1, -1) && light.pool == SIMD4(0, 0, 1, 1))

        // A replay brings everyone back.
        var start = Board(target: 1)
        start.place(at: Point(column: 0, row: -1))
        start.place(at: Point(column: 0, row: 0))
        start.place(at: Point(column: -1, row: 0))
        start.place(at: Point(column: 2, row: 0))
        stage.show(start, acceptsMoves: false)
        stage.finishMovements()
        #expect(unit(2, 0, on: stage)?.state.w == 1 && unit(2, 0, on: stage)?.look.w == 0)
        #expect(self.light(on: stage).access.w == 0)
    }

    @Test func theOrbitStartsWhereTheFacesShow() throws {
        let stage = makeStage()
        let board = wonBoard(on: stage)
        // Between two of the winners, and not from behind one.
        let shot = try #require(WinningShot(board: board, canTurn: true))
        #expect(shot.crowd == [Point(column: 2, row: 0), Point(column: 0, row: 3)])
        #expect(shot.prisoners == [Point(column: 0, row: 0)])
        #expect(abs(abs(shot.yaw) - .pi / 4) < 0.4)
        let others = shot.ring
        #expect(WinningShot.visibility(of: Point(column: 0, row: 0), from: 0, past: others) < 0.7)
        #expect(WinningShot.visibility(of: Point(column: 0, row: 0), from: shot.yaw, past: others) > 0.9)
        #expect(WinningShot(board: board, canTurn: false)?.yaw == 0)
        #expect(WinningShot(board: Board(), canTurn: true) == nil)

        for _ in 0..<27 { stage.advance(by: 0.1) }
        #expect(abs(stage.camera.pose.yaw - shot.yaw) < 0.1)
        for winner in shot.ring {
            let way = way(unit(winner.column, winner.row, on: stage))
            let camera = SIMD2(Float(sin(shot.yaw)), Float(cos(shot.yaw)))
            #expect((way * camera).sum() > 0.25, "\(winner) shows a back")
        }
    }

    // MARK: Resting behind a menu

    @Test func nothingMovesWhileResting() {
        let stage = makeStage()
        var board = Board()
        stage.advance(by: 0.1)
        play([(0, 0)], on: &board, stage: stage)
        for _ in 0..<6 { stage.advance(by: 0.1) }
        stage.isResting = true
        #expect(stage.isBusy)
        let (units, time) = (stage.units(), light(on: stage).time)
        stage.advance(by: 0.1)
        #expect(stage.rest > 0 && stage.rest < 1)
        for _ in 0..<5 { stage.advance(by: 0.1) }
        #expect(stage.rest == 1 && !stage.isBusy)
        #expect(stage.units() == units && light(on: stage).time == time)

        var placed: [Point] = []
        stage.onPlace = { placed.append($0) }
        let pose = stage.camera.pose
        stage.pinch(by: 2, about: SIMD2(200, 400))
        stage.tap(at: SIMD2(200, 300))
        #expect(stage.camera.pose == pose && placed.isEmpty)

        stage.isResting = false
        for _ in 0..<5 { stage.advance(by: 0.1) }
        #expect(stage.rest == 0 && light(on: stage).time.x > time.x)
    }

    @Test func aBoardAppearsBeforeItRests() {
        let stage = BoardStage()
        stage.size = SIMD2(390, 844)
        stage.isResting = true
        #expect(stage.darkness == 1)
        for _ in 0..<10 { stage.advance(by: 0.1) }
        #expect(stage.darkness == 0 && stage.rest == 1)
        stage.isResting = false
        stage.reducesMotion = true
        stage.advance(by: 0.01)
        #expect(stage.rest == 0)
    }

    // MARK: The lords

    private func lordStage(_ lord: Lord?, lords: Set<Int> = []) -> BoardStage {
        let stage = makeStage()
        stage.catalog.lords = lords
        stage.isHero = true
        stage.cast = lord.map { .lord($0) } ?? .title
        stage.finishMovements()
        return stage
    }

    private func light(on stage: BoardStage) -> BoardUniforms {
        stage.uniforms(width: 390, height: 844, quality: 2, seed: 0)
    }

    @Test func everyLordHasABody() throws {
        #expect(Set(LordBody.all.keys) == Set(Trial.all.map(\.id)))
        for (id, body) in LordBody.all {
            #expect(UnitModel.brood.contains(body.body))
            let stage = lordStage(Lord(id: id, isBeaten: true))
            let lord = try #require(stage.units().first { $0.model == body.body }?.instance)
            #expect(lord.place.x == 0 && lord.place.z == 0 && lord.pose.w == Float(body.scale))
            #expect(lord.look.x == 2 && lord.state.w == 1)
            #expect(!stage.units().contains { $0.model == .veteran || $0.model == .giant })
        }
        #expect(UnitModel.lord(8).fileName == "lord-veshrin")
        #expect(UnitModel.lord(8).isFighter && !UnitModel.figures.contains(.lord(8)))
    }

    @Test func aModelOfHisOwnBringsItsPose() throws {
        let stage = lordStage(Lord(id: 8, isBeaten: true), lords: [8])
        #expect(try #require(stage.units().first { $0.model == .brute }).instance.place.w > 1.5)
        stage.catalog.clips[.lord(8)] = .standard
        let lord = try #require(stage.units().first { $0.model == .lord(8) }).instance
        // Only his idle, which already looks over the shoulder.
        #expect(lord.pose.z == 1 && lord.place.w == 0)
    }

    /// Under a header of 44 points below the status bar.
    @Test(arguments: [(375.0, 667.0, 20.0, 0.0), (402, 874, 62, 34), (1180, 820, 24, 20)])
    func lordsStayClearOfTheTitleAndTheWords(width: Double, height: Double, top: Double, bottom: Double) throws {
        // How high the horns reach at scale 1: the brute's, and those of the lords with a model of their own.
        let crowns = [2: 1.023, 6: 0.87, 8: 1.186, 9: 1.271]
        let stage = makeStage(width: width, height: height)
        let layout = MenuLayout(size: CGSize(width: width, height: height - top - bottom))
        stage.hero = layout.hero(for: .trials, phase: 0)
        stage.isHero = true
        for (id, body) in LordBody.all {
            stage.cast = .lord(Lord(id: id, isBeaten: false))
            stage.finishMovements()
            let sight = stage.steadySight
            let feet = sight.screen(.zero).y
            #expect(abs(feet / height - Double(stage.hero.center.y + stage.hero.radius)) < 0.02)
            #expect(feet < height * (layout.isWide ? 0.8 : 0.53))
            let tallest = max(body.scale * 1.03, crowns[id].map { $0 * (body.ownScale ?? body.scale) } ?? 0)
            let crown = sight.screen(.zero, height: tallest).y
            #expect(crown > top + 44, "lord \(id) reaches \(crown)")
        }
    }

    @Test func oneLordLeavesBeforeTheNextArrives() {
        let stage = lordStage(Lord(id: 1, isBeaten: true))
        let fog = light(on: stage).mood.w
        stage.cast = .lord(Lord(id: 2, isBeaten: false))
        #expect(stage.isBusy)
        var least: Float = 1
        var bodies: [UnitModel] = []
        for _ in 0..<40 {
            stage.advance(by: 0.03)
            let units = stage.units().filter { UnitModel.brood.contains($0.model) }
            #expect(Set(units.map(\.model)).count == 1)
            if let unit = units.first, bodies.last != unit.model {
                // Changes only while nothing shows.
                #expect(bodies.isEmpty || least < 0.05)
                bodies.append(unit.model)
            }
            least = min(least, units.first?.instance.state.w ?? 1)
            if least < 0.02, bodies.count == 1 { #expect(light(on: stage).mood.w > fog * 5) }
        }
        #expect(bodies == [.ravener, .brute])
        #expect(!stage.isBusy)
        #expect(light(on: stage).mood.w == fog)
    }

    @Test func onlyBeatenLordsStandInTheLight() {
        let dark = light(on: lordStage(Lord(id: 4, isBeaten: false)))
        let lit = light(on: lordStage(Lord(id: 4, isBeaten: true)))
        #expect(dark.hero.x > 0.9 && lit.hero.x == 0)
        #expect(dark.sun.w < lit.sun.w * 0.2)
        // Beating him turns the light on, without him leaving.
        let stage = lordStage(Lord(id: 4, isBeaten: false))
        stage.cast = .lord(Lord(id: 4, isBeaten: true))
        for _ in 0..<30 {
            stage.advance(by: 0.03)
            #expect(stage.units().first { $0.model == .ravener }?.instance.state.w == 1)
        }
        #expect(light(on: stage).hero.x == 0)
    }

    @Test func reduceMotionHoldsTheLordStill() {
        let stage = makeStage()
        stage.reducesMotion = true
        stage.isHero = true
        stage.cast = .lord(Lord(id: 5, isBeaten: true))
        stage.finishMovements()
        let before = stage.units()
        let fog = light(on: stage).mood.w
        for _ in 0..<10 { stage.advance(by: 0.1) }
        #expect(stage.units() == before)
        // A plain crossfade, without the mist closing in.
        stage.cast = .lord(Lord(id: 6, isBeaten: true))
        for _ in 0..<20 {
            stage.advance(by: 0.03)
            #expect(light(on: stage).mood.w == fog)
        }
    }

    @Test func onlyTheLordOnStageIsLoaded() {
        let stage = lordStage(Lord(id: 1, isBeaten: true), lords: [2, 6])
        #expect(stage.lordsToLoad.isEmpty)
        stage.cast = .lord(Lord(id: 2, isBeaten: true))
        stage.advance(by: 0.1)
        #expect(stage.lordsToLoad.isEmpty)
        for _ in 0..<5 { stage.advance(by: 0.1) }
        // He waits in the mist for his model.
        #expect(stage.lordsToLoad == [2])
        #expect(stage.units().allSatisfy { $0.model == .lord(2) || $0.instance.state.w == 0 })
        stage.catalog.clips[.lord(2)] = .standard
        for _ in 0..<6 { stage.advance(by: 0.1) }
        #expect(stage.units().first { $0.model == .lord(2) }?.instance.state.w == 1)
        // The one leaving keeps his model until he is gone.
        stage.cast = .lord(Lord(id: 6, isBeaten: true))
        stage.advance(by: 0.1)
        #expect(stage.lordsToLoad == [2])
        for _ in 0..<4 { stage.advance(by: 0.1) }
        #expect(stage.lordsToLoad == [6])
        // If his own never comes, a brute takes his place.
        for _ in 0..<25 { stage.advance(by: 0.1) }
        #expect(stage.units().first { $0.model == .brute }?.instance.state.w == 1)
        // Nobody is kept during play.
        stage.isHero = false
        for _ in 0..<6 { stage.advance(by: 0.1) }
        #expect(stage.lordsToLoad.isEmpty)
    }

    @Test func theLastMatchDoesNotShowUnderALord() {
        let stage = makeStage()
        var board = Board()
        play(capture, on: &board, stage: stage)
        stage.finishMovements()
        let cells = stage.maps.cellA
        let ground = stage.maps.ground
        let revision = stage.maps.revision
        stage.isHero = true
        stage.cast = .lord(Lord(id: 7, isBeaten: true))
        stage.finishMovements()
        #expect(stage.maps.cellA.allSatisfy { $0 == .zero } && stage.maps.ground.allSatisfy { $0 == .zero })
        #expect(stage.maps.cellRows.allSatisfy { $0 > revision }, "the GPU has to hear of it")
        stage.isHero = false
        stage.finishMovements()
        #expect(stage.maps.cellA == cells && stage.maps.ground == ground)
    }

    // MARK: Menus and light

    @Test func menusDipThroughBlackIntoTheMatch() {
        let stage = BoardStage()
        stage.isHero = true
        stage.hero = HeroFrame(center: SIMD2(0.5, 0.3), radius: 0.2, phase: 0.4)
        stage.advance(by: 0.1)
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).hero == SIMD4(1, 0.4, 0, 0))
        stage.finishMovements()
        #expect(stage.darkness == 0)
        #expect(stage.screenPoint(of: Point(column: 0, row: 0)) == nil)
        stage.isHero = false
        stage.advance(by: 0.1)
        #expect(stage.darkness == 0.5)
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).hero.x == 1)
        stage.advance(by: 0.1)
        #expect(stage.uniforms(width: 1, height: 1, quality: 2, seed: 0).hero == SIMD4(0, 0, 0, 1))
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
        #expect(between.y > 0 && between.y < 1)
        stage.mood = StageMood(sky: .zero, sun: SIMD3(1, 0, 0), sunDirection: SIMD3(0, 1, 0), sunStrength: 2, fog: 0, embers: 1)
        stage.finishMovements()
        let end = stage.uniforms(width: 1, height: 1, quality: 2, seed: 0)
        #expect(end.hero == SIMD4(1, 1, 0, 0))
        #expect(end.mood == SIMD4(1, 0, 0, 0))
        #expect(SIMD3(end.sun.x, end.sun.y, end.sun.z) == SIMD3(0, 1, 0))
        #expect(abs(end.sun.w - 6 * 0.17) < 0.001)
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
        stage.use(.twist, by: board.current, at: Point(column: 0, row: 0))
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
        #expect(MemoryLayout<BoardUniforms>.stride == 43 * 16)
        #expect(MemoryLayout<BoardUniforms>.offset(of: \.lens) == 64)
        #expect(MemoryLayout<BoardUniforms>.offset(of: \.viewProjection) == 80)
        #expect(MemoryLayout<BoardUniforms>.offset(of: \.time) == 208)
        #expect(MemoryLayout<BoardUniforms>.offset(of: \.hero) == 320)
        #expect(MemoryLayout<UnitInstance>.stride == 64)
        #expect(MemoryLayout<UnitInstance>.offset(of: \.look) == 48)
        #expect(MemoryLayout<BoardMaps.Texel>.stride == 8)
    }
}

struct UnitFileTests {
    /// A small model: two triangles in two levels, and one bone with two clips.
    private func file(header change: (String) -> String = { $0 }) -> Data {
        let header = change("""
            {"vertexCount":3,"vertexOffset":0,"indexOffset":96,"indexSize":2,\
            "lods":[{"first":0,"count":3,"maxHeightInPixels":1000},{"first":3,"count":3,"maxHeightInPixels":80}],\
            "bones":["spine"],"skinOffset":112,"skinFrames":3,\
            "clips":{"idle":{"first":0,"count":2,"fps":30,"loop":true},"wave":{"first":2,"count":1,"fps":30,"loop":false}},\
            "bounds":{"min":[-0.3,0,-0.4],"max":[0.2,1.6,0.3],"restMax":[0.2,1.1,0.1]}}
            """)
        var data = Data("UNT1".utf8)
        withUnsafeBytes(of: UInt32(header.utf8.count).littleEndian) { data.append(contentsOf: $0) }
        data.append(Data(header.utf8))
        while !data.count.isMultiple(of: 16) { data.append(0) }
        data.append(Data((0..<184).map { UInt8($0) }))
        return data
    }

    @Test func anotherOfItsSideStandsInForAMissingFighter() {
        #expect(UnitModel.standIns(among: Set(UnitModel.figures)).isEmpty)
        #expect(UnitModel.standIns(among: [.halberdier, .brute, .wall(0)]) == [
            .shieldbearer: .halberdier, .veteran: .halberdier, .ravener: .brute, .maw: .brute, .giant: .brute,
        ])
        // Never one of the other side.
        #expect(UnitModel.standIns(among: [.maw]) == [.ravener: .maw, .brute: .maw, .giant: .maw])
        // The giant never fights.
        #expect(!UnitModel.fighters.contains(.giant))
    }

    @Test func readsAModel() throws {
        let unit = try UnitFile(file())
        #expect(unit.vertices.count == 96 && unit.vertices.first == 0)
        #expect(Array(unit.indices) == (96..<108).map { UInt8($0) })
        #expect(unit.skin.count == 72 && unit.skin.first == 112)
        // The ball holds the furthest corner whichever way it is turned.
        #expect(unit.extent.height == 1.1 && unit.extent.middle == 0.8)
        #expect(abs(unit.extent.radius - (0.25 + 0.64).squareRoot()) < 1e-9)
        #expect(unit.boneCount == 1 && unit.rowCount == 3 && !unit.hasWideIndices)
        #expect(unit.clips[.idle] == UnitClip(first: 0, count: 2, fps: 30))
        // A clip that is missing holds still.
        #expect(unit.clips[.cheer].count == 1)
    }

    @Test func picksTheCoarsestLevelThatIsGoodEnough() throws {
        let levels = try UnitFile(file()).levels
        #expect(UnitFile.level(of: levels, height: 60) == 1)
        #expect(UnitFile.level(of: levels, height: 80) == 1)
        #expect(UnitFile.level(of: levels, height: 81) == 0)
        #expect(UnitFile.level(of: levels, height: 5_000) == 0)
    }

    @Test func refusesDamagedFiles() {
        let whole = file()
        for length in [0, 3, 8, 60, whole.count - 1] {
            #expect(throws: (any Error).self) { try UnitFile(whole.prefix(length)) }
        }
        for (old, new) in [
            ("\"vertexCount\":3", "\"vertexCount\":999"), ("\"vertexOffset\":0", "\"vertexOffset\":-32"),
            ("\"count\":3", "\"count\":9223372036854775807"), ("\"indexSize\":2", "\"indexSize\":3"),
            ("\"fps\":30", "\"fps\":0"), ("1.6", "-1.6"), ("\"bounds\"", "\"size\""), ("\"skinOffset\":112", "\"skinOffset\":120"),
        ] {
            #expect(throws: (any Error).self) { try UnitFile(file { $0.replacingOccurrences(of: old, with: new) }) }
        }
    }
}

struct TextureFileTests {
    /// 10×7 texels in blocks of 5, with all four sizes.
    private func file(format: UInt32 = 0x93D2, levels: UInt32 = 4) -> Data {
        var data = Data([0xAB, 0x4B, 0x54, 0x58, 0x20, 0x31, 0x31, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A])
        func add(_ number: UInt32) { withUnsafeBytes(of: number.littleEndian) { data.append(contentsOf: $0) } }
        for number: UInt32 in [0x0403_0201, 0, 1, 0, format, 0x1908, 10, 7, 0, 0, 1, levels, 4, 0] { add(number) }
        for size: UInt32 in [64, 16, 16, 16] {
            add(size)
            data.append(Data(repeating: UInt8(size), count: Int(size)))
        }
        return data
    }

    @Test func readsEverySize() throws {
        let texture = try TextureFile(file())
        #expect(texture.format == TextureFile.Format(block: 5, isColor: true))
        #expect(texture.levels.map(\.width) == [10, 5, 2, 1])
        #expect(texture.levels.map(\.height) == [7, 3, 1, 1])
        #expect(texture.levels.map(\.bytesPerRow) == [32, 16, 16, 16])
        #expect(texture.levels.map(\.data.count) == [64, 16, 16, 16])
        #expect(texture.levels[0].data.allSatisfy { $0 == 64 })
    }

    @Test func refusesDamagedFiles() {
        #expect(throws: (any Error).self) { try TextureFile(file().dropLast()) }
        #expect(throws: (any Error).self) { try TextureFile(file().prefix(40)) }
        #expect(throws: (any Error).self) { try TextureFile(file(format: 0x1908)) }
        #expect(throws: (any Error).self) { try TextureFile(file(levels: 5)) }
        #expect(throws: (any Error).self) { try TextureFile(Data()) }
    }
}

struct DrawListTests {
    private let levels = [
        UnitFile.Level(first: 0, count: 9, maxHeightInPixels: 100_000),
        UnitFile.Level(first: 9, count: 6, maxHeightInPixels: 80),
        UnitFile.Level(first: 15, count: 3, maxHeightInPixels: 30),
    ]

    private func unit(_ model: UnitModel, _ x: Float, _ z: Float, presence: Float = 1, spectre: Float = 0) -> PlacedUnit {
        var instance = UnitInstance()
        instance.place = SIMD4(x, 0, z, 0)
        instance.state = SIMD4(0, spectre, 0, presence)
        return PlacedUnit(model: model, instance: instance)
    }

    private func list(_ units: [PlacedUnit], height: Double = 2_532) -> DrawList {
        var camera = BoardCamera()
        camera.size = SIMD2(390, 844)
        let sight = camera.sight
        let shadow = sight.shadow(towards: SIMD3(-0.66, 0.5, -0.56), height: 1.6, texels: 1_024)
        let shape = DrawList.Shape(extent: UnitFile.Extent(height: 1, middle: 0.6, radius: 1), levels: levels)
        return DrawList(units, sight: sight, steadySight: camera.steadySight, shadow: shadow, renderHeight: height) {
            $0 == .maw ? nil : shape
        }
    }

    @Test func sortsIntoBatchesFromNearToFar() {
        let list = list([
            unit(.brute, 0, -4), unit(.veteran, 1, 0), unit(.veteran, 0, 5), unit(.brute, 2, 1, presence: 0.5),
            unit(.brute, 3, 1, spectre: 1), unit(.maw, 0, 0), unit(.veteran, 90, 0), unit(.veteran, 2, 2, presence: 0),
        ])
        #expect(list.whole.map(\.model) == [.veteran, .brute])
        #expect(list.whole.map(\.count) == [2, 2])
        #expect(list.fading.map(\.count) == [1])
        #expect(list.spectres.map(\.count) == [1])
        #expect(list.instances[list.whole[0].first].place.z == 5)
        #expect(list.wholeShadows.map(\.count).reduce(0, +) == 4)
        for batch in list.whole + list.fading + list.spectres + list.wholeShadows + list.fadingShadows {
            #expect(batch.first.isMultiple(of: DrawList.alignment))
            #expect(batch.first + batch.count <= list.instances.count)
        }
    }

    @Test func smallFightersGetLessDetail() {
        #expect(list([unit(.veteran, 0, 0)]).whole.first?.level == 0)
        #expect(list([unit(.veteran, 0, 0)], height: 1_000).whole.first?.level == 1)
        #expect(list([unit(.veteran, 0, 0)], height: 300).whole.first?.level == 2)
        #expect(list([unit(.veteran, 0, 0)]).wholeShadows.first?.level == 1)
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
