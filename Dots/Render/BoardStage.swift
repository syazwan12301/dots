import Foundation
import Observation

/// Where the menu eclipse is, as shares of the view. The origin is the top left.
nonisolated struct HeroFrame: Equatable, Sendable {
    /// The middle of the black disc.
    var center: SIMD2<Float>
    /// The disc's radius as a share of the view's height.
    var radius: Float
    /// From 0, a thin crescent, to 1, a full ring.
    var phase: Float

    static let standard = HeroFrame(center: SIMD2(0.5, 0.33), radius: 0.175, phase: 0)
}

/// Turns changes on the board into moving stones, light and camera work, and gives the
/// renderer the maps and numbers it draws from. Knows nothing about Metal.
///
/// The renderer calls `advance(by:)` before each frame. Fingers and the interface use
/// the other methods.
@Observable
final class BoardStage {
    // MARK: - For the interface

    @ObservationIgnored var onPlace: ((Point) -> Void)?
    /// Called instead of `onPlace` while there are targets to pick from.
    @ObservationIgnored var onTarget: ((Point) -> Void)?
    /// Called when a tap on the board can't do anything.
    @ObservationIgnored var onMiss: (() -> Void)?
    /// Space the score and the controls take up at the top and at the bottom, in points.
    @ObservationIgnored var controlsHeight = 190.0

    /// How the players are called, for VoiceOver.
    var names = BoardNames() {
        didSet { if names != oldValue { onChange?() } }
    }
    /// Whether a screen inside the match covers the board, so that assistive technology
    /// skips it. Doesn't change what is drawn.
    @ObservationIgnored var isCovered = false {
        didSet { if isCovered != oldValue { onChange?() } }
    }
    /// The skill waiting for a target, for VoiceOver.
    var selectedSkill: Skill? {
        didSet { if selectedSkill != oldValue { onChange?() } }
    }
    /// Called when VoiceOver uses a skill on a crossing.
    @ObservationIgnored var onSkill: ((Skill, Point) -> Void)?

    private(set) var board = Board()
    private(set) var targets: Set<Point> = []
    private(set) var acceptsMoves = true

    /// Shows the eclipse for the menus instead of the board.
    var isHero = false {
        didSet {
            guard isHero != oldValue else { return }
            press = nil
            // Before the first frame there is nothing to fade from.
            if clock == 0 { showsHero = isHero }
            onChange?()
        }
    }
    /// Glides to a new place when set.
    var hero = HeroFrame.standard {
        didSet { if hero != oldValue { glideHero(to: hero) } }
    }
    /// The light changes smoothly when set.
    var mood = StageMood.standard {
        didSet { if mood != oldValue { glideLight(to: mood) } }
    }

    // MARK: - For the renderer

    /// Called on every change of the board, the turn, the names or the selected skill, in
    /// order.
    @ObservationIgnored var onChange: (() -> Void)?
    @ObservationIgnored private(set) var camera = BoardCamera()
    @ObservationIgnored private(set) var maps = BoardMaps()
    /// How dark the whole frame is, from 0 to 1. Cuts between the menus and the board
    /// dip through black.
    @ObservationIgnored private(set) var darkness = 1.0

    /// Size of the view in points.
    @ObservationIgnored var size: SIMD2<Double> {
        get { camera.size }
        set { camera.size = newValue }
    }
    @ObservationIgnored var reducesMotion = false {
        didSet { if reducesMotion != oldValue { camera.reducesMotion = reducesMotion } }
    }
    /// Keeps the camera from breathing, so that crossings stay under a VoiceOver finger.
    @ObservationIgnored var holdsStill: Bool {
        get { camera.holdsStill }
        set { camera.holdsStill = newValue }
    }
    /// What the player asked for in the Accessibility settings.
    @ObservationIgnored var increasesContrast = false
    @ObservationIgnored var differentiatesWithoutColor = false
    @ObservationIgnored var dimsFlashes = false

    // MARK: - Inside

    @ObservationIgnored private var clock = 0.0
    @ObservationIgnored private var pieces: [Point: Piece] = [:]
    @ObservationIgnored private var movingPieces: Set<Point> = []
    @ObservationIgnored private var ground: [Point: Ground] = [:]
    @ObservationIgnored private var movingGround: Set<Point> = []
    @ObservationIgnored private var hasSmallTargets = false
    @ObservationIgnored private var press: Press?
    @ObservationIgnored private var pulse: Pulse?
    @ObservationIgnored private var turningBox: Point?
    @ObservationIgnored private var bombedBox: Point?
    @ObservationIgnored private var twist: Twist?
    @ObservationIgnored private var orbitStart: Double?
    @ObservationIgnored private var showsHero = false
    @ObservationIgnored private var light = Light(.standard)
    @ObservationIgnored private var lightMove: Glide<Light>?
    @ObservationIgnored private var heroNow = HeroFrame.standard
    @ObservationIgnored private var heroMove: Glide<HeroFrame>?

    private static let pulseTime = 1.6

    init() {}

    /// Whether something is happening that deserves the full frame rate.
    var isBusy: Bool {
        if darkness > 0 || showsHero != isHero || heroMove != nil || lightMove != nil { return true }
        if showsHero { return false }
        return !movingPieces.isEmpty || !movingGround.isEmpty || camera.isMoving
            || twist != nil || press != nil || pulse != nil || orbitStart != nil
    }

    // MARK: - Showing the board

    func show(_ board: Board, acceptsMoves: Bool) {
        let old = self.board
        defer {
            turningBox = nil
            bombedBox = nil
        }
        guard board != old || acceptsMoves != self.acceptsMoves else { return }
        self.acceptsMoves = acceptsMoves
        self.board = board
        defer { onChange?() }
        guard board != old else { return }
        press = nil

        let isNewMatch = board.lastMove == nil && old.lastMove != nil
        // A position that was already there when the stage first sees it just appears.
        let isAnimated = !old.dots.isEmpty || board.dots.count <= 1

        // Taking a move back returns to a last move that was already on the board.
        let isUndo = turningBox == nil && board.lastMove != old.lastMove
            && (board.lastMove.map { old.dot(at: $0) != nil } ?? true)
        if let turningBox { turn(around: turningBox) }

        let prisoners = board.dots.keys.filter { board.isCaptured($0) && !old.isCaptured($0) }
        let gained = isUndo ? [] : board.captures.filter { !old.captures.contains($0) }
        let hit = isUndo || prisoners.isEmpty ? 0 : BoardTiming.capture(stones: prisoners.count).hit
        let changed = updatePieces(isAnimated: isAnimated, prisoners: prisoners)
        updateGround(isAnimated: isAnimated, delay: hit)

        if isNewMatch {
            pulse = nil
            orbitStart = nil
            camera.look(at: .zero, zoom: 1)
            return
        }
        if old.isFinished, !board.isFinished {
            // A replay: back up from the last loop to see all of the match.
            orbitStart = nil
            if let bounds = old.bounds { frame(bounds) }
        }
        if isAnimated, !isUndo {
            react(to: gained, changed: changed, isMove: board.lastMove != old.lastMove, delay: hit)
        }

        if board.isFinished {
            // Hold on the last loop for a moment before circling it.
            orbitStart = clock + (isAnimated && !reducesMotion ? 1.3 : 0)
            if reducesMotion { startOrbit() }
        } else if let lastMove = board.lastMove, lastMove != old.lastMove, board.dot(at: lastMove) != nil {
            reveal([lastMove])
        }
        if !board.isFinished, board.lastMove == old.lastMove || board.dots.count <= old.dots.count {
            // A skill can change things that are out of view.
            let dots = Set(old.dots.keys).union(board.dots.keys).filter { old.dot(at: $0) != board.dot(at: $0) }
            reveal(dots
                .union(board.ghosts.subtracting(old.ghosts))
                .union(board.bounties.subtracting(old.bounties))
                .union(board.walls.subtracting(old.walls)))
        }
    }

    /// Call before `show(_:acceptsMoves:)` when a skill changes a 3×3 box, so that its
    /// stones turn or burst instead of just changing.
    func showBox(around center: Point, turning: Bool) {
        if turning { turningBox = center } else { bombedBox = center }
    }

    /// Marks the points a skill can act on. Tapping one calls `onTarget`.
    /// Small marks suit skills with many targets.
    func showTargets(_ targets: Set<Point>, small: Bool = false) {
        guard targets != self.targets || small != hasSmallTargets else { return }
        let changed = self.targets.union(targets)
        self.targets = targets
        hasSmallTargets = small
        press = nil
        for point in changed { draw(point) }
        if !targets.isEmpty, !targets.contains(where: isVisible) { showAllDots() }
    }

    /// Shows every dot, as far as zooming allows.
    func showAllDots() {
        if let bounds = board.bounds { frame(bounds) } else { camera.look(at: .zero, zoom: 1) }
    }

    private func frame(_ bounds: Board.Extent) {
        camera.frame(
            [
                SIMD2(Double(bounds.columns.lowerBound), Double(bounds.rows.lowerBound)),
                SIMD2(Double(bounds.columns.upperBound), Double(bounds.rows.upperBound)),
            ], margin: controlsHeight)
    }

    /// Glides until a crossing is in the middle. The camera keeps the zoom from then on.
    func focus(on point: Point, zoom: Double? = nil) {
        camera.look(at: point.spot, zoom: zoom)
    }

    /// Where a crossing is in the view right now, in points from the top left. Nil when
    /// it is off screen, while the menus show, and before the first frame.
    func screenPoint(of point: Point) -> CGPoint? {
        clock == 0 ? nil : place(of: point, in: camera.sight)
    }

    /// Where a crossing is once the camera has come to rest.
    func restingPoint(of point: Point) -> CGPoint? {
        place(of: point, in: camera.settledSight(at: camera.destination))
    }

    /// The crossing at a place in the view once the camera has come to rest.
    func restingCrossing(at place: CGPoint) -> Point {
        Point(nearest: camera.settledSight(at: camera.destination).floor(at: SIMD2(place.x, place.y)))
    }

    /// Brings a crossing into the clear part of the view at once.
    func show(_ point: Point) {
        guard !isVisible(point) else { return }
        camera.look(at: point.spot)
        camera.settle()
    }

    private func place(of point: Point, in sight: Sight) -> CGPoint? {
        guard !isHero else { return nil }
        let spot = sight.screen(point.spot)
        guard spot.x >= 0, spot.y >= 0, spot.x <= size.x, spot.y <= size.y else { return nil }
        return CGPoint(x: spot.x, y: spot.y)
    }

    private func isVisible(_ point: Point) -> Bool {
        camera.isVisible(point.spot, margin: controlsHeight)
    }

    /// Moves to the middle of the points if any is out of view.
    private func reveal(_ points: Set<Point>) {
        guard !points.allSatisfy(isVisible) else { return }
        camera.look(at: Self.middle(of: points))
    }

    private func startOrbit() {
        orbitStart = nil
        guard let capture = board.captures.last(where: { $0.player == board.winner }) else { return }
        camera.orbit(capture.region.map(\.spot), margin: controlsHeight)
    }

    /// Light and camera work for what just happened.
    private func react(to gained: [Capture], changed: Set<Point>, isMove: Bool, delay: Double) {
        if let capture = gained.last {
            let middle = Self.middle(of: capture.region)
            let origin = isMove ? board.lastMove?.spot : nil
            pulse = Pulse(
                center: origin ?? middle, start: clock + delay, kind: capture.player == .black ? .onyx : .ember)
            camera.lean(towards: middle, after: delay)
        } else if let bombedBox {
            pulse = Pulse(center: bombedBox.spot, start: clock, kind: .bomb)
        } else if turningBox == nil, !isMove, !changed.isEmpty {
            pulse = Pulse(center: Self.middle(of: changed), start: clock, kind: .skill)
        }
        if bombedBox != nil { camera.shake() }
    }

    private static func middle(of points: Set<Point>) -> SIMD2<Double> {
        points.reduce(SIMD2<Double>.zero) { $0 + $1.spot } / Double(max(1, points.count))
    }

    // MARK: - Stones

    /// Brings every stone and wall in line with the board. Returns the points that changed.
    private func updatePieces(isAnimated: Bool, prisoners: [Point]) -> Set<Point> {
        var changed: Set<Point> = []
        let isStill = !isAnimated
        for (point, piece) in pieces where !piece.isLeaving && board.dots[point] == nil && !board.walls.contains(point) {
            var piece = piece
            piece.leave(at: clock, quickly: bombedBox?.box.contains(point) == true)
            if isStill { piece.settle() }
            set(piece, at: point)
            changed.insert(point)
        }

        // Prisoners go dark one after another, the closest to the last move first.
        var dims: [Point: Double] = [:]
        let times = BoardTiming.capture(stones: prisoners.count).dims
        let order = prisoners.sorted { distance(to: $0) < distance(to: $1) }
        for (index, point) in order.enumerated() { dims[point] = times[min(index, times.count - 1)] }
        let arrivals = board.dots.keys.filter { pieces[$0] == nil }.sorted { ($0.row, $0.column) < ($1.row, $1.column) }
        for (point, player) in board.dots {
            let kind: Piece.Kind = player == .black ? .onyx : .ember
            var piece: Piece
            if let before = pieces[point], !before.isLeaving, before.kind != .wall {
                piece = before
                if piece.finalKind != kind {
                    piece.flip(to: kind, at: clock)
                    changed.insert(point)
                }
            } else {
                piece = Piece(kind: kind)
                if reducesMotion { piece.appear(at: clock) } else { piece.fall(at: clock + Double(arrivals.firstIndex(of: point) ?? 0) * BoardTiming.summonGap) }
                changed.insert(point)
            }
            let isGhost = board.ghosts.contains(point)
            let isCaptured = board.isCaptured(point)
            let hasBounty = board.bounties.contains(point)
            if piece.isGhost != isGhost || piece.hasBounty != hasBounty { changed.insert(point) }
            piece.isGhost = isGhost
            piece.hasBounty = hasBounty
            piece.captured.go(to: isCaptured ? 1 : 0, at: clock + (dims[point] ?? 0), over: 0.22)
            piece.ghost.go(to: isGhost ? 1 : 0, at: clock, over: 0.5)
            piece.bounty.go(to: hasBounty ? 1 : 0, at: clock, over: 0.5)
            if isStill { piece.settle() }
            if piece != pieces[point] { set(piece, at: point) }
        }
        for point in board.walls {
            if let before = pieces[point], !before.isLeaving, before.kind == .wall { continue }
            var piece = Piece(kind: .wall)
            if reducesMotion { piece.appear(at: clock) } else { piece.rise(at: clock) }
            if isStill { piece.settle() }
            set(piece, at: point)
            changed.insert(point)
        }
        return changed
    }

    private func set(_ piece: Piece, at point: Point) {
        pieces[point] = piece
        movingPieces.insert(point)
        draw(point)
    }

    /// Moves the stones of a box to where they are after a quarter turn. The picture
    /// starts from where they were, through the `twist` uniform.
    private func turn(around center: Point) {
        var turned: [Point: Piece] = [:]
        for point in center.ring {
            guard let piece = pieces.removeValue(forKey: point), !piece.isLeaving else { continue }
            turned[point.turned(around: center)] = piece
        }
        for (point, piece) in turned {
            pieces[point] = piece
            if reducesMotion { pieces[point]?.appear(at: clock) }
        }
        for point in center.ring {
            movingPieces.insert(point)
            draw(point)
        }
        if !reducesMotion { twist = Twist(center: center.spot, start: clock) }
    }

    /// Steps from the last move.
    private func distance(to point: Point) -> Double {
        guard let lastMove = board.lastMove else { return 0 }
        let offset = point.spot - lastMove.spot
        return (offset * offset).sum().squareRoot()
    }

    // MARK: - Captured ground

    private func updateGround(isAnimated: Bool, delay: Double) {
        var wanted: [Point: Ground.Shape] = [:]
        for capture in board.captures {
            let outline = CaptureOutline(capture)
            for piece in outline.pieces { wanted.add(piece, of: capture.player) }
            for line in outline.lines { wanted.add(line, of: capture.player) }
        }
        for (point, shape) in wanted {
            var area = ground[point] ?? Ground()
            guard area.shape != shape || area.isLeaving else { continue }
            let isNew = area.isLeaving || !area.shape.isWithin(shape)
            area.shape = shape
            area.isLeaving = false
            // An area that only grew keeps its light, and only new ground lights up.
            if isNew { area.reveal = Track(0) }
            area.reveal.go(to: 1, at: clock + delay + (reducesMotion ? 0 : 0.05 * distance(to: point)), over: 0.6)
            if !isAnimated { area.reveal.settle() }
            set(area, at: point)
        }
        for (point, area) in ground where wanted[point] == nil && !area.isLeaving {
            var area = area
            area.isLeaving = true
            area.reveal.go(to: 0, at: clock, over: 0.4)
            if !isAnimated { area.reveal.settle() }
            set(area, at: point)
        }
    }

    private func set(_ area: Ground, at point: Point) {
        ground[point] = area
        movingGround.insert(point)
        maps.set(ground: area.texel(at: clock), at: point)
    }

    // MARK: - Maps

    private func draw(_ point: Point) {
        var a = SIMD4<Float>.zero
        var b = SIMD4<Float>.zero
        if let piece = pieces[point] {
            a = piece.cellA(at: clock)
            b = piece.cellB(at: clock)
        } else if let press, press.point == point, targets.isEmpty, !press.isFaded(at: clock) {
            // The stone under the finger is only a promise: faint and off the floor.
            a.x = (board.current == .black ? Piece.Kind.onyx : .ember).code
            a.y = Float(0.5 * press.strength.value(at: clock))
            b.w = 0.12
        }
        if targets.contains(point) {
            b.z = hasSmallTargets && press?.point != point ? 0.5 : 1
        }
        maps.set(cellA: a, cellB: b, at: point)
    }

    /// Keeps the map centered under the camera. The maps repeat every 128 steps, so
    /// far away stones would otherwise show up twice.
    private func recenterMaps() {
        guard maps.recenter(on: camera.pose.focus) else { return }
        for point in pieces.keys { draw(point) }
        for point in targets { draw(point) }
        for (point, area) in ground { maps.set(ground: area.texel(at: clock), at: point) }
    }

    // MARK: - Time

    /// Moves everything on. Long gaps, such as a pause, count as one slow frame.
    func advance(by seconds: Double) {
        let step = min(max(seconds, 0), 0.1)
        clock += step
        camera.advance(by: step)
        if let orbitStart, clock >= orbitStart { startOrbit() }

        fade(by: step)
        if let move = lightMove {
            light = move.value(at: clock)
            if clock >= move.end { lightMove = nil }
        }
        if let move = heroMove {
            heroNow = move.value(at: clock)
            if clock >= move.end { heroMove = nil }
        }
        if let pulse, clock - pulse.start > Self.pulseTime { self.pulse = nil }
        if let twist, clock - twist.start > BoardTiming.twist { self.twist = nil }

        for point in movingPieces {
            if var piece = pieces[point] {
                piece.update(at: clock)
                let isGone = piece.isLeaving && !piece.presence.isMoving(at: clock)
                pieces[point] = isGone ? nil : piece
                if isGone || !piece.isMoving(at: clock) { movingPieces.remove(point) }
            } else {
                movingPieces.remove(point)
            }
            draw(point)
        }
        for point in movingGround {
            guard let area = ground[point] else {
                movingGround.remove(point)
                continue
            }
            if !area.reveal.isMoving(at: clock) {
                movingGround.remove(point)
                if area.isLeaving {
                    ground[point] = nil
                    maps.set(ground: .zero, at: point)
                    continue
                }
            }
            maps.set(ground: area.texel(at: clock), at: point)
        }
        if let press {
            draw(press.point)
            if press.isFaded(at: clock) { self.press = nil }
        }
        recenterMaps()
    }

    /// Runs until everything has come to rest. For still pictures and tests.
    func finishMovements() {
        for _ in 0..<80 {
            advance(by: 0.1)
            if !isBusy { break }
        }
    }

    private func fade(by step: Double) {
        if showsHero != isHero {
            // Down to black, change what is shown, and up again.
            darkness = min(1, darkness + step / 0.2)
            if darkness == 1 { showsHero = isHero }
        } else if darkness > 0 {
            darkness = max(0, darkness - step / 0.3)
        }
    }

    private func glideHero(to target: HeroFrame) {
        if clock == 0 || !showsHero {
            heroNow = target
            heroMove = nil
        } else {
            heroMove = Glide(from: heroNow, to: target, start: clock, duration: reducesMotion ? 0 : 0.9)
        }
    }

    private func glideLight(to mood: StageMood) {
        let target = Light(mood)
        if clock == 0 {
            light = target
        } else {
            lightMove = Glide(from: light, to: target, start: clock, duration: 1.2)
        }
    }

    // MARK: - Fingers

    /// The crossing a tap at a spot in the view means, or nil if it lands on something
    /// that can't be chosen.
    func choice(at spot: SIMD2<Double>) -> Point? {
        guard acceptsMoves, !isHero, !board.isFinished else { return nil }
        let sight = camera.sight
        let ray = sight.ray(through: spot)
        let floor = sight.floor(at: spot)
        let crossing = Point(nearest: floor)
        // Stones have height, so the one under the finger can stand in front of the
        // crossing that lies behind it.
        let stone = pieceHit(by: ray, from: sight.position, near: crossing)
        if !targets.isEmpty {
            if let stone, targets.contains(stone) { return stone }
            return targets.contains(crossing) ? crossing : nil
        }
        return stone == nil && board.isLegal(crossing) ? crossing : nil
    }

    /// The closest stone or wall a ray hits before it reaches the floor. They count as a
    /// bit smaller than they look, so a tap past the edge means the crossing behind.
    private func pieceHit(by ray: SIMD3<Double>, from start: SIMD3<Double>, near crossing: Point) -> Point? {
        var closest: (point: Point, depth: Double)?
        for row in -2...2 {
            for column in -2...2 {
                let point = Point(column: crossing.column + column, row: crossing.row + row)
                guard let piece = pieces[point], !piece.isLeaving else { continue }
                let (radius, height) = piece.kind == .wall ? (0.28, 0.6) : (0.27, 0.27)
                // An upright cylinder: where the ray passes between its floor and top.
                let top = (start.y - height) / -ray.y
                let bottom = start.y / -ray.y
                let from = SIMD2(start.x, start.z) - point.spot
                let along = SIMD2(ray.x, ray.z)
                let length = (along * along).sum()
                let nearest = length == 0 ? top : min(max(-(from * along).sum() / length, top), bottom)
                let offset = from + along * nearest
                guard (offset * offset).sum() <= radius * radius else { continue }
                if closest.map({ nearest < $0.depth }) ?? true { closest = (point, nearest) }
            }
        }
        return closest?.point
    }

    /// A finger is down here: show what lifting it would do.
    func pressBegan(at spot: SIMD2<Double>) {
        guard let point = choice(at: spot) else { return pressEnded() }
        guard press?.point != point || press?.isLetGo == true else { return }
        pressEnded()
        if let old = press?.point { erasePress(at: old) }
        press = Press(point: point, start: clock)
    }

    /// The finger lifted without choosing, or turned into a drag.
    func pressEnded() {
        press?.letGo(at: clock)
    }

    private func erasePress(at point: Point) {
        press = nil
        draw(point)
    }

    /// The finger lifted here, so that is the choice.
    func tap(at spot: SIMD2<Double>) {
        let point = choice(at: spot)
        if let old = press?.point { erasePress(at: old) }
        if let point {
            choose(point)
        } else if !isHero {
            onMiss?()
        }
    }

    /// Does what a tap on a crossing does.
    func choose(_ point: Point) {
        guard acceptsMoves, !isHero, !board.isFinished else { return }
        if targets.isEmpty {
            if board.isLegal(point) { onPlace?(point) }
        } else if targets.contains(point) {
            onTarget?(point)
        }
    }

    func drag(by translation: SIMD2<Double>, to spot: SIMD2<Double>) {
        if !isHero { camera.drag(by: translation, to: spot) }
    }

    func release(at spot: SIMD2<Double>, velocity: SIMD2<Double>) {
        if !isHero { camera.release(at: spot, velocity: velocity) }
    }

    func pinch(by scale: Double, about spot: SIMD2<Double>) {
        if !isHero { camera.pinch(by: scale, about: spot) }
    }

    // MARK: - Uniforms

    /// The numbers for one frame of the given size in pixels.
    func uniforms(width: Int, height: Int, quality: Int, seed: Float) -> BoardUniforms {
        let sight = camera.sight
        var uniforms = BoardUniforms()
        uniforms.right = SIMD4(SIMD3<Float>(sight.right), 0)
        uniforms.up = SIMD4(SIMD3<Float>(sight.up), 0)
        uniforms.back = SIMD4(SIMD3<Float>(sight.back), 0)
        uniforms.position = SIMD4(SIMD3<Float>(sight.position), 1)
        uniforms.lens = SIMD4(
            Float(Sight.lens), Float(width) / Float(max(1, height)), Float(width), Float(height))
        uniforms.time = SIMD4(Float(clock), seed, reducesMotion ? 1 : 0, Float(quality))

        if let lastMove = board.lastMove, let player = board.dot(at: lastMove) {
            uniforms.turn = SIMD4(Float(lastMove.column), Float(lastMove.row), player == .black ? 1 : 2, 0)
        }
        uniforms.turn.w = (board.winner ?? board.current) == .black ? 1 : 2

        uniforms.pulse = SIMD4(0, 0, -1, 0)
        if let pulse, clock >= pulse.start {
            uniforms.pulse = SIMD4(
                Float(pulse.center.x), Float(pulse.center.y), Float(clock - pulse.start), pulse.kind.rawValue)
        }
        if let twist {
            let left = 1 - Easing.smooth((clock - twist.start) / BoardTiming.twist)
            uniforms.twist = SIMD4(
                Float(twist.center.x), Float(twist.center.y), Float(left * .pi / 2), left > 0 ? 1 : 0)
        }
        uniforms.mood = light.sun
        uniforms.mood2 = light.sky
        uniforms.sun = light.direction
        if showsHero {
            uniforms.hero = SIMD4(heroNow.radius, heroNow.phase, heroNow.center.x, heroNow.center.y)
        }
        uniforms.access = SIMD4(
            increasesContrast ? 1 : 0, differentiatesWithoutColor ? 1 : 0, dimsFlashes ? 1 : 0, 0)
        return uniforms
    }
}

/// The same memory layout as `BoardUniforms` in BoardCore.h. docs/DESIGN.md says what
/// each means. The first four are the columns of `cameraToWorld`.
nonisolated struct BoardUniforms: Equatable, Sendable {
    var right = SIMD4<Float>.zero
    var up = SIMD4<Float>.zero
    var back = SIMD4<Float>.zero
    var position = SIMD4<Float>.zero
    var lens = SIMD4<Float>.zero
    var time = SIMD4<Float>.zero
    var turn = SIMD4<Float>.zero
    var pulse = SIMD4<Float>.zero
    var twist = SIMD4<Float>.zero
    var mood = SIMD4<Float>.zero
    var mood2 = SIMD4<Float>.zero
    var sun = SIMD4<Float>.zero
    var hero = SIMD4<Float>.zero
    var access = SIMD4<Float>.zero
}

// MARK: - Parts

/// A number on its way from one value to another.
nonisolated struct Track: Equatable, Sendable {
    private var from: Double
    private(set) var target: Double
    private var start = 0.0
    private var duration = 0.0
    private var accelerates = false

    init(_ value: Double) {
        from = value
        target = value
    }

    func value(at time: Double) -> Double {
        guard duration > 0 else { return target }
        let share = min(max((time - start) / duration, 0), 1)
        return from + (target - from) * (accelerates ? share * share : Easing.smooth(share))
    }

    func isMoving(at time: Double) -> Bool { duration > 0 && time < start + duration }

    /// Does nothing if it is already on its way there.
    mutating func go(to target: Double, at start: Double, over duration: Double, accelerating: Bool = false) {
        guard target != self.target else { return }
        from = value(at: start)
        self.target = target
        self.start = start
        self.duration = duration
        accelerates = accelerating
    }

    mutating func settle() { duration = 0 }
}

/// A stone or a wall as it is drawn.
private nonisolated struct Piece: Equatable, Sendable {
    enum Kind: Sendable {
        case onyx, ember, wall

        var code: Float {
            switch self {
            case .onyx: 1
            case .ember: 2
            case .wall: 3
            }
        }
    }

    private(set) var kind: Kind
    private(set) var isLeaving = false
    var isGhost = false
    var hasBounty = false
    private(set) var presence = Track(1)
    private(set) var height = Track(0)
    var captured = Track(0)
    var ghost = Track(0)
    var bounty = Track(0)
    /// When it last struck the floor.
    private var strike: Double?
    /// What it is turning into, and when.
    private var nextKind: Kind?
    private var nextTime = 0.0

    init(kind: Kind) { self.kind = kind }

    var finalKind: Kind { nextKind ?? kind }

    /// Drops from just above the floor.
    mutating func fall(at time: Double) {
        presence = Track(0)
        presence.go(to: 1, at: time, over: 0.06)
        height = Track(0.6)
        height.go(to: 0, at: time, over: BoardTiming.fall, accelerating: true)
        strike = time + BoardTiming.fall
    }

    mutating func appear(at time: Double) {
        presence = Track(0)
        presence.go(to: 1, at: time, over: 0.25)
    }

    mutating func rise(at time: Double) {
        presence = Track(0)
        presence.go(to: 1, at: time, over: BoardTiming.rise)
        strike = time + BoardTiming.rise
    }

    mutating func leave(at time: Double, quickly: Bool) {
        isLeaving = true
        presence.go(to: 0, at: time, over: quickly ? 0.18 : 0.35)
        if quickly { strike = time }
    }

    /// Goes out, and comes back as the other player's.
    mutating func flip(to kind: Kind, at time: Double) {
        nextKind = kind
        nextTime = time + 0.22
        presence.go(to: 0, at: time, over: 0.22)
    }

    mutating func update(at time: Double) {
        guard let next = nextKind, time >= nextTime else { return }
        kind = next
        nextKind = nil
        presence = Track(0)
        presence.go(to: 1, at: nextTime, over: 0.34)
        strike = nextTime + 0.1
    }

    mutating func settle() {
        if let nextKind {
            kind = nextKind
            self.nextKind = nil
            presence = Track(1)
        }
        height = Track(0)
        presence.settle()
        captured.settle()
        ghost.settle()
        bounty.settle()
        strike = nil
    }

    func isMoving(at time: Double) -> Bool {
        nextKind != nil || [presence, height, captured, ghost, bounty].contains { $0.isMoving(at: time) }
            || flash(at: time) > 0 || strike.map { time < $0 } ?? false
    }

    private func flash(at time: Double) -> Double {
        guard let strike, time >= strike else { return 0 }
        let flash = exp((strike - time) / 0.2)
        return flash > 0.01 ? flash : 0
    }

    func cellA(at time: Double) -> SIMD4<Float> {
        SIMD4(
            kind.code, Float(presence.value(at: time)), Float(captured.value(at: time)),
            Float(ghost.value(at: time)))
    }

    func cellB(at time: Double) -> SIMD4<Float> {
        SIMD4(Float(bounty.value(at: time)), Float(flash(at: time)), 0, Float(height.value(at: time)))
    }
}

/// Captured ground at one crossing and in the square to its lower right.
private nonisolated struct Ground: Equatable, Sendable {
    struct Shape: Equatable, Sendable {
        /// For each player, the part of the square they hold: 0 none, 1 all of it, and
        /// 2 to 5 the triangle at the top left, top right, bottom right or bottom left.
        var squares = SIMD2<Float>.zero
        /// Border lines that start here, as bits.
        var links = 0

        /// Whether the other shape covers all of this one.
        func isWithin(_ other: Shape) -> Bool {
            links & ~other.links == 0 && (0..<2).allSatisfy {
                squares[$0] == 0 || squares[$0] == other.squares[$0] || other.squares[$0] == 1
            }
        }
    }

    var shape = Shape()
    var reveal = Track(0)
    var isLeaving = false

    func texel(at time: Double) -> SIMD4<Float> {
        SIMD4(shape.squares.x, shape.squares.y, Float(shape.links), Float(reveal.value(at: time)))
    }
}

private nonisolated extension [Point: Ground.Shape] {
    /// Adds a piece of a `CaptureOutline`: a whole square, or a triangle whose right
    /// angle comes second.
    mutating func add(_ piece: [Point], of player: Player) {
        guard let column = piece.map(\.column).min(), let row = piece.map(\.row).min() else { return }
        let origin = Point(column: column, row: row)
        var code: Float = 1
        if piece.count == 3 {
            code = switch (piece[1].column - column, piece[1].row - row) {
            case (0, 0): 2
            case (1, 0): 3
            case (1, 1): 4
            default: 5
            }
        }
        let side = player == .black ? 0 : 1
        let before = self[origin]?.squares[side] ?? 0
        // Two different triangles can only be opposite halves.
        self[origin, default: Ground.Shape()].squares[side] = before == 0 || before == code ? code : 1
    }

    mutating func add(_ line: CaptureOutline.Line, of player: Player) {
        let bit = switch (line.end.column - line.start.column, line.end.row - line.start.row) {
        case (1, 0): 1
        case (0, 1): 2
        case (1, 1): 4
        default: 8
        }
        self[line.start, default: Ground.Shape()].links |= player == .black ? bit : bit << 4
    }
}

/// The three pictures the shader reads the board from: 128×128 texels that repeat, so
/// a crossing's texel is its column and row modulo 128.
nonisolated struct BoardMaps: Sendable {
    typealias Texel = SIMD4<Float16>

    static let side = 128
    /// Steps in which the covered area moves along with the camera.
    private static let stride = 16

    private(set) var cellA = [Texel](repeating: .zero, count: side * side)
    private(set) var cellB = [Texel](repeating: .zero, count: side * side)
    private(set) var ground = [Texel](repeating: .zero, count: side * side)
    /// Counts changes. Each row remembers the count when it last changed, so every
    /// reader can tell which rows are new to it.
    private(set) var revision = 1
    private(set) var cellRows = [Int](repeating: 1, count: side)
    private(set) var groundRows = [Int](repeating: 1, count: side)
    private(set) var center = Point(column: 0, row: 0)

    /// The texel for a point, or nil if it is too far from the camera to be in the maps.
    func index(of point: Point) -> Int? {
        let half = Self.side / 2
        let columns = (center.column - half)..<(center.column + half)
        let rows = (center.row - half)..<(center.row + half)
        guard columns.contains(point.column), rows.contains(point.row) else { return nil }
        // Works for negative numbers too.
        return (point.row & (Self.side - 1)) * Self.side + (point.column & (Self.side - 1))
    }

    mutating func set(cellA a: SIMD4<Float>, cellB b: SIMD4<Float>, at point: Point) {
        guard let index = index(of: point) else { return }
        let (a, b) = (Texel(a), Texel(b))
        guard cellA[index] != a || cellB[index] != b else { return }
        cellA[index] = a
        cellB[index] = b
        revision += 1
        cellRows[index / Self.side] = revision
    }

    mutating func set(ground value: SIMD4<Float>, at point: Point) {
        guard let index = index(of: point) else { return }
        let value = Texel(value)
        guard ground[index] != value else { return }
        ground[index] = value
        revision += 1
        groundRows[index / Self.side] = revision
    }

    /// Clears the maps and covers a new area if the camera has moved far enough.
    /// Returns whether everything has to be drawn again.
    mutating func recenter(on focus: SIMD2<Double>) -> Bool {
        func snapped(_ value: Double) -> Int { Int((value / Double(Self.stride)).rounded()) * Self.stride }
        let center = Point(column: snapped(focus.x), row: snapped(focus.y))
        guard center != self.center else { return false }
        self.center = center
        cellA = [Texel](repeating: .zero, count: cellA.count)
        cellB = cellA
        ground = cellA
        revision += 1
        cellRows = [Int](repeating: revision, count: Self.side)
        groundRows = cellRows
        return true
    }
}

/// The stone shown under a finger.
private nonisolated struct Press: Sendable {
    let point: Point
    private(set) var strength = Track(0)
    private(set) var isLetGo = false

    /// Waits a moment, so that starting a drag doesn't flash a stone.
    init(point: Point, start: Double) {
        self.point = point
        strength.go(to: 1, at: start + 0.05, over: 0.12)
    }

    mutating func letGo(at time: Double) {
        guard !isLetGo else { return }
        isLetGo = true
        strength.go(to: 0, at: time, over: 0.1)
    }

    func isFaded(at time: Double) -> Bool { isLetGo && !strength.isMoving(at: time) }
}

/// A shockwave across the floor.
private nonisolated struct Pulse: Sendable {
    enum Kind: Float { case onyx, ember, bomb, skill }

    let center: SIMD2<Double>
    let start: Double
    let kind: Kind
}

/// A 3×3 box on its way through a quarter turn.
private nonisolated struct Twist: Sendable {
    let center: SIMD2<Double>
    let start: Double
}

/// A mood as the uniforms hold it.
private nonisolated struct Light: Blendable {
    /// Key light tint, and the fog.
    var sun: SIMD4<Float>
    /// Sky tint, and the embers in the air.
    var sky: SIMD4<Float>
    /// Direction to the key light, and its strength.
    var direction: SIMD4<Float>

    /// What the shader calls a key light of strength 1.
    private static let keyLight: Float = 3

    init(_ mood: StageMood) {
        sun = SIMD4(mood.sun, mood.fog)
        sky = SIMD4(mood.sky, mood.embers)
        direction = SIMD4(mood.sunDirection, mood.sunStrength * Self.keyLight)
    }

    func blended(with other: Light, by share: Float) -> Light {
        var light = self
        light.sun += (other.sun - sun) * share
        light.sky += (other.sky - sky) * share
        light.direction += (other.direction - direction) * share
        // Halfway between two directions is shorter than either.
        let length = (light.direction * SIMD4(1, 1, 1, 0) * light.direction).sum().squareRoot()
        if length > 0.001 { light.direction *= SIMD4(SIMD3(repeating: 1 / length), 1) }
        return light
    }
}

private nonisolated protocol Blendable: Sendable {
    func blended(with other: Self, by share: Float) -> Self
}

nonisolated extension HeroFrame: Blendable {
    fileprivate func blended(with other: HeroFrame, by share: Float) -> HeroFrame {
        HeroFrame(
            center: center + (other.center - center) * share,
            radius: radius + (other.radius - radius) * share,
            phase: phase + (other.phase - phase) * share)
    }
}

private nonisolated struct Glide<Value: Blendable>: Sendable {
    let from: Value
    let to: Value
    let start: Double
    let duration: Double

    var end: Double { start + duration }

    func value(at time: Double) -> Value {
        guard time < end else { return to }
        return from.blended(with: to, by: Float(Easing.smooth((time - start) / duration)))
    }
}

nonisolated extension Point {
    /// Its place on the floor: x is the column and y the row.
    var spot: SIMD2<Double> { SIMD2(Double(column), Double(row)) }

    init(nearest spot: SIMD2<Double>) {
        self.init(column: Int(spot.x.rounded()), row: Int(spot.y.rounded()))
    }
}
