import Foundation
import Observation

/// Where the soldier of the title scene stands, as shares of the view. The origin is the
/// top left.
nonisolated struct HeroFrame: Equatable, Sendable {
    /// The middle of the soldier.
    var center: SIMD2<Float>
    /// Half the soldier's height as a share of the view's height.
    var radius: Float
    /// How many of the Trials are beaten, from 0 to 1.
    var phase: Float

    static let standard = HeroFrame(center: SIMD2(0.38, 0.52), radius: 0.12, phase: 0)

    /// How far across the view the giant's head is: on the soldier's inner side, so that
    /// they face each other across a diagonal. Passes smoothly from one side to the other.
    var giant: Float { center.x + 0.2 * ((0.5 - center.x) / 0.12).clamped(to: -1...1) }

    /// The same with the camera closer to the feet, which stay where they are.
    func closer(by factor: Float) -> HeroFrame {
        HeroFrame(center: SIMD2(center.x, center.y + radius - radius * factor), radius: radius * factor, phase: phase)
    }
}

/// Turns changes on the board into moving fighters, light and camera work, and gives the
/// renderer the units, maps and numbers it draws from. Knows nothing about Metal.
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
    /// Called when VoiceOver uses a skill on a square.
    @ObservationIgnored var onSkill: ((Skill, Point) -> Void)?

    private(set) var board = Board()
    private(set) var targets: Set<Point> = []
    private(set) var acceptsMoves = true

    /// Shows the title scene for the menus instead of the board.
    var isHero = false {
        didSet {
            guard isHero != oldValue else { return }
            press = nil
            // Before the first frame there is nothing to fade from.
            if clock == 0 { showHero(isHero) }
            onChange?()
        }
    }
    /// Shows a lord instead of the soldier and the giant while `isHero` is on. One dissolves
    /// in the mist before the next gathers.
    var lord: Lord? {
        didSet { if lord != oldValue { changeCast() } }
    }
    /// Where the soldier or the lord stands. Glides to a new place when set.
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
    /// Keeps the camera from breathing, so that squares stay under a VoiceOver finger.
    @ObservationIgnored var holdsStill: Bool {
        get { camera.holdsStill }
        set { camera.holdsStill = newValue }
    }
    /// What the player asked for in the Accessibility settings.
    @ObservationIgnored var increasesContrast = false
    @ObservationIgnored var differentiatesWithoutColor = false
    @ObservationIgnored var dimsFlashes = false

    /// The models there are, and their clips.
    @ObservationIgnored var catalog = UnitCatalog()

    // MARK: - Inside

    @ObservationIgnored private var clock = 0.0
    @ObservationIgnored private var pieces: [Point: Piece] = [:]
    @ObservationIgnored private var movingPieces: Set<Point> = []
    @ObservationIgnored private var dressing: (key: DressingKey, props: [PlacedUnit])?
    @ObservationIgnored private var ground: [Point: Ground] = [:]
    @ObservationIgnored private var movingGround: Set<Point> = []
    @ObservationIgnored private var links: [Point: Links] = [:]
    @ObservationIgnored private var movingLinks: Set<Point> = []
    @ObservationIgnored private var hasSmallTargets = false
    @ObservationIgnored private var press: Press?
    @ObservationIgnored private var pulse: Pulse?
    @ObservationIgnored private var newRing: NewRing?
    @ObservationIgnored private var turningBox: Point?
    @ObservationIgnored private var bombedBox: Point?
    @ObservationIgnored private var twist: Twist?
    @ObservationIgnored private var orbitStart: Double?
    @ObservationIgnored private var showsHero = false
    @ObservationIgnored private var light = Light(.standard)
    @ObservationIgnored private var lightMove: Crossfade<Light>?
    @ObservationIgnored private var heroNow = HeroFrame.standard
    @ObservationIgnored private var heroMove: Crossfade<HeroFrame>?
    /// The lord on stage right now, or nil for the soldier and the giant.
    @ObservationIgnored private var castNow: Lord?
    @ObservationIgnored private var castPresence = Track(1)
    /// Since when the stage has been empty, waiting for a model.
    @ObservationIgnored private var castWait: Double?
    @ObservationIgnored private var lighting = Lighting(nil)
    @ObservationIgnored private var lightingMove: Crossfade<Lighting>?

    private static let pulseTime = 1.6
    private static let newRingTime = 2.0

    init() {}

    /// Whether something is happening that deserves the full frame rate.
    var isBusy: Bool {
        if darkness > 0 || showsHero != isHero || heroMove != nil || lightMove != nil { return true }
        if showsHero { return castNow != lord || castPresence.isMoving(at: clock) || lightingMove != nil }
        return !movingPieces.isEmpty || !movingGround.isEmpty || !movingLinks.isEmpty || camera.isMoving
            || twist != nil || press != nil || pulse != nil || newRing != nil || orbitStart != nil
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
        let outlines = board.captures.map(CaptureOutline.init)
        let changed = updatePieces(isAnimated: isAnimated, prisoners: prisoners)
        updateGround(isAnimated: isAnimated, delay: hit, outlines: outlines)
        updateLinks(isAnimated: isAnimated, changed: changed, delay: hit, outlines: outlines)
        updatePoses(isAnimated: isAnimated, prisoners: prisoners, delay: hit, outlines: outlines)

        if isNewMatch {
            pulse = nil
            newRing = nil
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
            react(
                to: gained, prisoners: prisoners.count, changed: changed, isMove: board.lastMove != old.lastMove, delay: hit)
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
    /// fighters turn or burst instead of just changing.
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

    /// Glides until a square is in the middle. The camera keeps the zoom from then on.
    func focus(on point: Point, zoom: Double? = nil) {
        camera.look(at: point.spot, zoom: zoom)
    }

    /// Where a square is in the view right now, in points from the top left. Nil when
    /// it is off screen, while the menus show, and before the first frame.
    func screenPoint(of point: Point) -> CGPoint? {
        clock == 0 ? nil : place(of: point, in: camera.sight)
    }

    /// Where a square is once the camera has come to rest.
    func restingPoint(of point: Point) -> CGPoint? {
        place(of: point, in: camera.settledSight(at: camera.destination))
    }

    /// The square at a place in the view once the camera has come to rest.
    func restingSquare(at place: CGPoint) -> Point {
        Point(nearest: camera.settledSight(at: camera.destination).floor(at: SIMD2(place.x, place.y)))
    }

    /// Brings a square into the clear part of the view at once.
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
        camera.orbit(Self.ring(of: capture))
    }

    /// Where the fighters around a capture stand.
    private static func ring(of capture: Capture) -> [SIMD2<Double>] {
        CaptureOutline(capture).lines.flatMap { [$0.start.spot, $0.end.spot] }
    }

    /// Light and camera work for what just happened.
    private func react(to gained: [Capture], prisoners: Int, changed: Set<Point>, isMove: Bool, delay: Double) {
        if let capture = gained.last {
            let middle = Self.middle(of: capture.region)
            let origin = isMove ? board.lastMove?.spot : nil
            pulse = Pulse(
                center: origin ?? middle, start: clock + delay, kind: capture.player == .black ? .onyx : .ember)
            camera.lean(towards: middle, prisoners: prisoners, after: delay)
            if let first = BoardTiming.capture(stones: prisoners).dims.first, prisoners > 0 {
                let reach = Self.ring(of: capture).map { (($0 - middle) * ($0 - middle)).sum().squareRoot() }.max() ?? 1
                newRing = NewRing(center: middle, radius: reach, start: clock + first)
            }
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

    // MARK: - Fighters and walls

    /// Brings every fighter and wall in line with the board. Returns the points that changed.
    private func updatePieces(isAnimated: Bool, prisoners: [Point]) -> Set<Point> {
        var changed: Set<Point> = []
        for (point, piece) in pieces where !piece.isLeaving && board.dots[point] == nil && !board.walls.contains(point) {
            var piece = piece
            piece.leave(at: clock, quickly: bombedBox?.box.contains(point) == true)
            if !isAnimated { piece.settle() }
            set(piece, at: point)
            changed.insert(point)
        }

        let dims = dimTimes(of: prisoners)
        let arrivals = board.dots.keys.filter { pieces[$0] == nil }.sorted()
        for (point, player) in board.dots {
            let kind = Piece.Kind.fighter(player)
            var piece: Piece
            if let before = pieces[point], !before.isLeaving, before.kind != .wall {
                piece = before
                if piece.finalKind != kind {
                    piece.change(to: kind, model: point.look(for: player), at: clock)
                    changed.insert(point)
                }
            } else {
                piece = Piece(
                    kind: kind, model: point.look(for: player), seed: point.chance(2), turn: facing(of: point, player: player))
                let delay = Double(arrivals.firstIndex(of: point) ?? 0) * BoardTiming.summonGap
                if reducesMotion { piece.appear(at: clock) } else { piece.arrive(at: clock + delay) }
                changed.insert(point)
            }
            let isGhost = board.ghosts.contains(point)
            let hasBounty = board.bounties.contains(point)
            if piece.isGhost != isGhost || piece.hasBounty != hasBounty { changed.insert(point) }
            piece.setGhost(isGhost, at: clock)
            piece.setBounty(hasBounty, at: clock)
            piece.setCaptured(board.isCaptured(point), at: clock + (dims[point] ?? 0), clips: clips(of: piece.model))
            if !isAnimated { piece.settle() }
            if piece != pieces[point] { set(piece, at: point) }
        }
        for point in board.walls {
            if let before = pieces[point], !before.isLeaving, before.kind == .wall { continue }
            var piece = Piece(
                kind: .wall, model: .wall(Int(point.chance(3) * Double(max(1, catalog.walls)))), seed: point.chance(2),
                turn: (point.chance(4) * 4).rounded(.down) * .pi / 2)
            if reducesMotion { piece.appear(at: clock) } else { piece.rise(at: clock) }
            if !isAnimated { piece.settle() }
            set(piece, at: point)
            changed.insert(point)
        }
        return changed
    }

    /// Prisoners turn to stone one after another, the closest to the last move first.
    private func dimTimes(of prisoners: [Point]) -> [Point: Double] {
        let times = BoardTiming.capture(stones: prisoners.count).dims
        var dims: [Point: Double] = [:]
        for (index, point) in prisoners.sorted(by: { distance(to: $0) < distance(to: $1) }).enumerated() {
            dims[point] = times[min(index, times.count - 1)]
        }
        return dims
    }

    /// Turns fighters towards their enemies. A ring that closes strikes, then braces, and
    /// the winners cheer.
    private func updatePoses(isAnimated: Bool, prisoners: [Point], delay: Double, outlines: [CaptureOutline]) {
        // The middle of the captured squares next to each member of a ring.
        var insides: [Point: SIMD2<Double>] = [:]
        for (capture, outline) in zip(board.captures, outlines) {
            for point in Set(outline.lines.flatMap { [$0.start, $0.end] }) where insides[point] == nil {
                let nearby = capture.region.intersection(point.ring)
                insides[point] = Self.middle(of: nearby.isEmpty ? capture.region : nearby)
            }
        }
        let dims = dimTimes(of: prisoners)
        for (point, player) in board.dots {
            guard var piece = pieces[point], !piece.isLeaving else { continue }
            let isCaptured = board.isCaptured(point)
            let inside = insides[point]
            if !isCaptured { piece.face(facing(of: point, player: player, inside: inside), at: clock) }

            let isFree = !isCaptured && !reducesMotion
            let isNewRing = inside != nil && !piece.motion.isLinked
            piece.setLinked(inside != nil, at: clock + (isNewRing ? delay : 0))
            // Whoever closed the ring is still arriving.
            if isAnimated, isFree, point != board.lastMove || turningBox != nil,
                let first = point.ring.compactMap({ dims[$0] }).min(), inside != nil {
                piece.play(.strike, at: clock + max(0, first - BoardTiming.blow))
            }
            if board.isFinished, player == board.winner, !isCaptured, piece.motion.clip != .cheer {
                if isAnimated {
                    piece.play(.cheer, at: clock + delay + 0.7 + 0.5 * piece.seed)
                } else {
                    piece.play(.cheer, at: clock)
                }
            } else if !board.isFinished {
                piece.stopCheering(at: clock)
            }
            if !isAnimated { piece.settle(keepingClip: true) }
            if piece != pieces[point] { set(piece, at: point) }
        }
    }

    /// The way a fighter looks: into its ring, or at the nearest free enemy, or else
    /// roughly towards the player.
    private func facing(of point: Point, player: Player, inside: SIMD2<Double>? = nil) -> Double {
        var goal = inside
        if goal == nil {
            var nearest = Double.infinity
            for row in -4...4 {
                for column in -4...4 {
                    let other = Point(column: point.column + column, row: point.row + row)
                    let distance = Double(column * column + row * row)
                    if distance < nearest, board.dots[other] == player.opponent, !board.isCaptured(other) {
                        nearest = distance
                        goal = other.spot
                    }
                }
            }
        }
        guard let goal, goal != point.spot else { return (point.chance(5) - 0.5) * 1.2 }
        let way = goal - point.spot
        return atan2(way.x, way.y)
    }

    private func clips(of model: UnitModel) -> UnitClips { catalog.clips[model] ?? .standard }

    private func set(_ piece: Piece, at point: Point) {
        pieces[point] = piece
        movingPieces.insert(point)
        draw(point)
    }

    /// Moves the fighters of a box to where they are after a quarter turn. The picture
    /// starts from where they were, through the `twist` uniform.
    private func turn(around center: Point) {
        var turned: [Point: Piece] = [:]
        for point in center.ring {
            guard let piece = pieces.removeValue(forKey: point), !piece.isLeaving else { continue }
            turned[point.turned(around: center)] = piece
        }
        for (point, piece) in turned {
            var piece = piece
            piece.turnWithBox()
            if reducesMotion { piece.appear(at: clock) }
            pieces[point] = piece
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

    private func updateGround(isAnimated: Bool, delay: Double, outlines: [CaptureOutline]) {
        var wanted: [Point: Ground.Shape] = [:]
        for (capture, outline) in zip(board.captures, outlines) {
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

    // MARK: - Links

    /// Joins neighbors of the same side that could be part of the same ring. Where a ring
    /// is closed, its own line shows instead. A diagonal is left out where two straight
    /// links lead the same way, or a block of fighters would turn into a net of crosses.
    private func updateLinks(isAnimated: Bool, changed: Set<Point>, delay: Double, outlines: [CaptureOutline]) {
        var wanted: [Point: Links.Shape] = [:]
        for player in [Player.black, .red] {
            var free = Set(board.dots.keys.filter { board.isActive($0, for: player) })
            free.subtract(board.land(of: player))
            let lines = zip(board.captures, outlines).filter { $0.0.player == player }.map(\.1.lines)
            for point in free {
                for (index, other) in point.linked.enumerated() where free.contains(other) {
                    let corners = [Point(column: point.column, row: other.row), Point(column: other.column, row: point.row)]
                    if index >= 2, corners.contains(where: free.contains) { continue }
                    if lines.contains(where: { $0.contains(CaptureOutline.Line(start: point, end: other)) }) { continue }
                    wanted[point, default: Links.Shape(player: player)].reach[index] = 1
                }
            }
        }
        for point in Set(wanted.keys).union(links.keys) {
            let old = links[point]
            var new = old ?? Links()
            // New links wait for the fighter to land, and old ones for the ring that replaces them.
            let landed = clock + (changed.contains(point) || point.linked.contains(where: changed.contains) ? BoardTiming.fall : 0)
            new.change(to: wanted[point], start: landed, end: clock + delay)
            if !isAnimated { new.settle() }
            guard new != old else { continue }
            links[point] = new
            movingLinks.insert(point)
            maps.set(links: new.texel(at: clock), at: point)
        }
    }

    // MARK: - Maps

    private func draw(_ point: Point) {
        var a = SIMD4<Float>.zero
        var b = SIMD4<Float>.zero
        if let piece = pieces[point] {
            a = piece.cellA(at: clock)
            b = piece.cellB(at: clock)
        } else if let press, press.point == point, targets.isEmpty, !press.isFaded(at: clock) {
            // The fighter under the finger is only a promise, and faint.
            a.x = Piece.Kind.fighter(board.current).code
            a.y = Float(0.5 * press.strength.value(at: clock))
        }
        // The whole slab under a finger lights up.
        if let press, press.point == point { b.w = Float(press.strength.value(at: clock)) }
        if targets.contains(point) {
            b.z = hasSmallTargets && press?.point != point ? 0.5 : 1
        }
        maps.set(cellA: a, cellB: b, at: point)
    }

    /// Keeps the map centered under the camera. The maps repeat every 128 steps, so
    /// far away fighters would otherwise show up twice.
    private func recenterMaps() {
        if maps.recenter(on: camera.pose.focus) { redrawMaps() }
    }

    private func redrawMaps() {
        for point in pieces.keys { draw(point) }
        for point in targets { draw(point) }
        for (point, area) in ground { maps.set(ground: area.texel(at: clock), at: point) }
        for (point, links) in links { maps.set(links: links.texel(at: clock), at: point) }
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
        if let move = lightingMove {
            lighting = move.value(at: clock)
            if clock >= move.end { lightingMove = nil }
        }
        if castNow != lord { passStage() }
        if let pulse, clock - pulse.start > Self.pulseTime { self.pulse = nil }
        if let newRing, clock - newRing.start > Self.newRingTime { self.newRing = nil }
        if let twist, clock - twist.start > BoardTiming.twist { self.twist = nil }

        for point in movingPieces {
            if var piece = pieces[point] {
                piece.update(at: clock, isStill: reducesMotion, clips: clips)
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
        for point in movingLinks {
            guard let all = links[point] else {
                movingLinks.remove(point)
                continue
            }
            maps.set(links: all.texel(at: clock), at: point)
            guard !all.isMoving(at: clock) else { continue }
            movingLinks.remove(point)
            if all.isEmpty { links[point] = nil }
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
            if darkness == 1 { showHero(isHero) }
        } else if darkness > 0 {
            darkness = max(0, darkness - step / 0.3)
        }
    }

    private func showHero(_ isShown: Bool) {
        showsHero = isShown
        // The last match would show on the ground.
        maps.isHidden = isShown
        if isShown { finishCast() } else { redrawMaps() }
    }

    /// Whether the change can be seen, and so has to be gradual.
    private var changesInView: Bool { showsHero && clock > 0 }

    private func changeCast() {
        guard changesInView else { return finishCast() }
        lightingMove = Crossfade(from: lighting, to: Lighting(lord), start: clock, duration: 0.8)
        if lord?.id == castNow?.id {
            // Only his fate has changed.
            castNow = lord
            castPresence.go(to: 1, at: clock, over: 0.4)
        } else {
            castPresence.go(to: 0, at: clock, over: 0.3)
        }
    }

    /// Once the old one is gone, the new one gathers, as soon as his model is there.
    private func passStage() {
        guard castPresence.target == 0 else { return castPresence.go(to: 0, at: clock, over: 0.3) }
        guard !castPresence.isMoving(at: clock) else { return }
        let wait = castWait ?? clock
        castWait = wait
        // Rather another body than an empty field.
        guard lordToLoad == nil || catalog.clips[.lord(lordToLoad ?? 0)] != nil || clock - wait > 1.5 else { return }
        castNow = lord
        castWait = nil
        castPresence.go(to: 1, at: clock, over: 0.45)
    }

    private func finishCast() {
        castNow = lord
        castWait = nil
        castPresence = Track(1)
        lighting = Lighting(lord)
        lightingMove = nil
    }

    private func glideHero(to target: HeroFrame) {
        if clock == 0 || !showsHero {
            heroNow = target
            heroMove = nil
        } else {
            heroMove = Crossfade(from: heroNow, to: target, start: clock, duration: reducesMotion ? 0 : 0.9)
        }
    }

    private func glideLight(to mood: StageMood) {
        let target = Light(mood)
        if clock == 0 {
            light = target
        } else {
            lightMove = Crossfade(from: light, to: target, start: clock, duration: 1.2)
        }
    }

    // MARK: - Fingers

    /// The square a tap at a spot in the view means, or nil if it lands on something
    /// that can't be chosen.
    func choice(at spot: SIMD2<Double>) -> Point? {
        guard acceptsMoves, !isHero, !board.isFinished else { return nil }
        let sight = camera.sight
        let ray = sight.ray(through: spot)
        let floor = sight.floor(at: spot)
        let square = Point(nearest: floor)
        // The ground comes first: fighters are tall, and one in front mustn't take a tap
        // meant for the square behind it.
        guard !targets.isEmpty else { return board.isLegal(square) ? square : nil }
        if targets.contains(square) { return square }
        return pieceHit(by: ray, from: sight.position, near: square)
    }

    /// The closest target a ray hits before it reaches the ground.
    private func pieceHit(by ray: SIMD3<Double>, from start: SIMD3<Double>, near square: Point) -> Point? {
        var closest: (point: Point, depth: Double)?
        for row in -2...2 {
            for column in -2...2 {
                let point = Point(column: square.column + column, row: square.row + row)
                guard targets.contains(point), let piece = pieces[point], !piece.isLeaving else { continue }
                let (radius, height) = (0.32, 1.0)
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

    /// Does what a tap on a square does.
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

    // MARK: - Drawing

    /// What the camera sees from right now.
    var sight: Sight { showsHero ? camera.sight(of: shot) : camera.sight }

    /// The same without the camera's swaying.
    var steadySight: Sight { showsHero ? camera.sight(of: shot, sways: false) : camera.steadySight }

    private var shot: HeroFrame { heroNow.closer(by: lighting.closeup) }

    /// The lord whose own model is needed now, if there is one. He may only be loaded once
    /// the one before him has left, so that there is never more than one.
    var lordToLoad: Int? {
        guard isHero || showsHero else { return nil }
        let isLeaving = showsHero && castNow != lord && (castPresence.target > 0 || castPresence.isMoving(at: clock))
        return (isLeaving ? castNow : lord).flatMap { catalog.lords.contains($0.id) ? $0.id : nil }
    }

    /// The part of the ground that needs shadows.
    func shadow(texels: Int) -> ShadowView {
        steadySight.shadow(
            towards: SIMD3(Double(light.direction.x), Double(light.direction.y), Double(light.direction.z)),
            height: !showsHero ? 1.6 : castNow == nil ? 9 : 3, texels: texels)
    }

    /// Every fighter, wall and prop there is, seen or not.
    func units() -> [PlacedUnit] {
        let middle = showsHero ? Point(column: 0, row: 0) : Point(nearest: (camera.pose.focus / 16).rounded(.toNearestOrEven) * 16)
        let key = DressingKey(center: middle, kinds: catalog.props, isHero: showsHero)
        if dressing?.key != key {
            var props = Dressing.props(around: middle, reach: showsHero ? 14 : 40, kinds: catalog.props)
            if showsHero {
                // Nothing around whoever stands there.
                props.removeAll { abs($0.instance.place.x) < 1.6 && $0.instance.place.z > -3.2 }
            }
            dressing = (key, props)
        }
        var units = dressing?.props ?? []
        if showsHero {
            let presence = castPresence.value(at: clock)
            guard let castNow else { return units + titleScene(presence: presence) }
            return units + LordBody.units(of: castNow, at: clock, presence: presence, isStill: reducesMotion, catalog: catalog)
        }

        let left = twist.map { 1 - Easing.smooth((clock - $0.start) / BoardTiming.twist) } ?? 0
        for (point, piece) in pieces {
            var unit = piece.unit(at: point.spot, time: clock, isStill: reducesMotion, clips: clips(of: piece.model))
            if let twist, left > 0, abs(point.spot.x - twist.center.x) <= 1, abs(point.spot.y - twist.center.y) <= 1 {
                unit.instance.turnBack(by: left * .pi / 2, around: twist.center)
            }
            units.append(unit)
        }
        if let press, targets.isEmpty, pieces[press.point] == nil, !press.isFaded(at: clock) {
            let player = board.current
            let preview = Piece(
                kind: .fighter(player), model: press.point.look(for: player), seed: press.point.chance(2),
                turn: facing(of: press.point, player: player))
            var unit = preview.unit(at: press.point.spot, time: clock, isStill: true, clips: clips(of: preview.model))
            unit.instance.state.w = Float(0.5 * press.strength.value(at: clock))
            units.append(unit)
        }
        return units
    }

    /// One soldier, seen from behind, before something enormous.
    private func titleScene(presence: Double) -> [PlacedUnit] {
        var soldier = Piece(kind: .fighter(.black), model: .veteran, seed: 0.5, turn: .pi)
            .unit(at: .zero, time: clock, isStill: reducesMotion, clips: clips(of: .veteran))
        soldier.instance.pose.w = 1
        // The top edge cuts his horns off, and he stands so low that the mist hides his legs.
        let head = SIMD3(0.0, 10, -27)
        let sight = steadySight
        let across = (Double(shot.giant) * 2 - 1) * sight.lens * sight.size.x / sight.size.y * sight.depth(of: head)
        var monster = Piece(kind: .fighter(.red), model: .giant, seed: 0.2, turn: -6 * .pi / 180)
            // Something this big moves slowly.
            .unit(at: SIMD2(sight.position.x + across, head.z), time: clock * 0.4, isStill: reducesMotion, clips: clips(of: .giant))
        monster.instance.place.y = -5.7
        monster.instance.pose.w = 17
        soldier.instance.state.w = Float(presence)
        monster.instance.state.w = Float(presence)
        return [soldier, monster]
    }

    // MARK: - Uniforms

    /// How much the field looks like a map, from 0 to 1. From far away, simple signs are
    /// easier to read than fighters.
    private var mapLook: Double {
        let sight = steadySight
        let step = sight.size.y / (2 * sight.lens * sight.distance)
        return ((34 - step) / 6).clamped(to: 0...1)
    }

    /// The numbers for one frame of the given size in pixels.
    func uniforms(width: Int, height: Int, quality: Int, seed: Float, shadowTexels: Int = 2_048) -> BoardUniforms {
        let sight = sight
        var uniforms = BoardUniforms()
        uniforms.right = SIMD4(SIMD3<Float>(sight.right), 0)
        uniforms.up = SIMD4(SIMD3<Float>(sight.up), 0)
        uniforms.back = SIMD4(SIMD3<Float>(sight.back), 0)
        uniforms.position = SIMD4(SIMD3<Float>(sight.position), 1)
        uniforms.lens = SIMD4(
            Float(sight.lens), Float(width) / Float(max(1, height)), Float(width), Float(height))
        uniforms.viewProjection = sight.viewProjection
        uniforms.shadowMatrix = shadow(texels: shadowTexels).matrix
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
        uniforms.capture = SIMD4(0, 0, 0, -1)
        if let newRing, clock >= newRing.start {
            uniforms.capture = SIMD4(
                Float(newRing.center.x), Float(newRing.center.y), Float(newRing.radius), Float(clock - newRing.start))
        }
        uniforms.hero.z = Float(mapLook)
        if showsHero {
            uniforms.hero = SIMD4(lighting.fire, heroNow.phase, 0, 0)
            uniforms.sun.w *= lighting.sun
            uniforms.turn.z = 0
            uniforms.capture.w = -1
            uniforms.pulse.z = -1
            // Whoever comes and goes does so in thick mist. A plain crossfade is calmer.
            if !reducesMotion { uniforms.mood.w *= Float(1 + 5 * (1 - castPresence.value(at: clock))) }
        }
        uniforms.access = SIMD4(
            increasesContrast ? 1 : 0, differentiatesWithoutColor ? 1 : 0, dimsFlashes ? 1 : 0, 0)
        return uniforms
    }
}

/// The same memory layout as `BoardUniforms` in WorldCore.h. docs/DESIGN.md says what
/// each means. The first four are the columns of `cameraToWorld`.
nonisolated struct BoardUniforms: Equatable, Sendable {
    var right = SIMD4<Float>.zero
    var up = SIMD4<Float>.zero
    var back = SIMD4<Float>.zero
    var position = SIMD4<Float>.zero
    var lens = SIMD4<Float>.zero
    var viewProjection = Matrix4()
    var shadowMatrix = Matrix4()
    var time = SIMD4<Float>.zero
    var turn = SIMD4<Float>.zero
    var pulse = SIMD4<Float>.zero
    var twist = SIMD4<Float>.zero
    var mood = SIMD4<Float>.zero
    var mood2 = SIMD4<Float>.zero
    var sun = SIMD4<Float>.zero
    var hero = SIMD4<Float>.zero
    var access = SIMD4<Float>.zero
    var capture = SIMD4<Float>.zero
}

// MARK: - Parts

private nonisolated struct DressingKey: Equatable {
    let center: Point
    let kinds: Int
    let isHero: Bool
}

private nonisolated extension UnitInstance {
    /// Turns it counterclockwise around a point, as seen from above.
    mutating func turnBack(by angle: Double, around center: SIMD2<Double>) {
        let offset = SIMD2(Double(place.x), Double(place.z)) - center
        place.x = Float(center.x + offset.x * cos(angle) + offset.y * sin(angle))
        place.z = Float(center.y - offset.x * sin(angle) + offset.y * cos(angle))
        place.w += Float(angle)
    }
}

/// Captured ground at one square, and in the patch between its middle and those of the
/// squares to the right, below, and to the lower right.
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

/// The lines from a fighter to the neighbors that come after it, so that each pair has one.
private nonisolated struct Links: Equatable, Sendable {
    struct Shape: Equatable, Sendable {
        var player: Player
        /// 1 for each neighbor in `Point.linked` that it is joined to.
        var reach = SIMD4<Double>.zero
    }

    private var player = Player.black
    private var strengths = [Track](repeating: Track(0), count: 4)

    var isEmpty: Bool { strengths.allSatisfy { $0.target == 0 } }

    /// New links grow from one moment on, and old ones fade from another.
    mutating func change(to shape: Shape?, start: Double, end: Double) {
        if let shape, shape.player != player {
            // Someone else stands here now.
            self = Links()
            player = shape.player
        }
        for index in strengths.indices {
            let target = shape?.reach[index] ?? 0
            strengths[index].go(to: target, at: target > 0 ? start : end, over: target > 0 ? 0.35 : 0.25)
        }
    }

    mutating func settle() {
        for index in strengths.indices { strengths[index].settle() }
    }

    func isMoving(at time: Double) -> Bool { strengths.contains { $0.isMoving(at: time) } }

    /// Below 0 for the Brood.
    func texel(at time: Double) -> SIMD4<Float> {
        var texel = SIMD4<Float>.zero
        for index in strengths.indices { texel[index] = Float(strengths[index].value(at: time)) }
        return player == .black ? texel : -texel
    }
}

nonisolated extension Point {
    /// The neighbors to the east, south, south-east and south-west.
    var linked: [Point] {
        [(1, 0), (0, 1), (1, 1), (-1, 1)].map { Point(column: column + $0.0, row: row + $0.1) }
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
/// a square's texel is its column and row modulo 128.
nonisolated struct BoardMaps: Sendable {
    typealias Texel = SIMD4<Float16>

    static let side = 128
    /// Steps in which the covered area moves along with the camera.
    private static let stride = 16

    private(set) var cellA = [Texel](repeating: .zero, count: side * side)
    private(set) var cellB = [Texel](repeating: .zero, count: side * side)
    private(set) var ground = [Texel](repeating: .zero, count: side * side)
    private(set) var links = [Texel](repeating: .zero, count: side * side)
    /// Counts changes. Each row remembers the count when it last changed, so every
    /// reader can tell which rows are new to it.
    private(set) var revision = 1
    private(set) var cellRows = [Int](repeating: 1, count: side)
    private(set) var groundRows = [Int](repeating: 1, count: side)
    private(set) var linkRows = [Int](repeating: 1, count: side)
    private(set) var center = Point(column: 0, row: 0)
    /// Keeps everything empty, while the field stands for another place. Showing it again
    /// takes drawing everything again.
    var isHidden = false {
        didSet { if isHidden != oldValue { clear() } }
    }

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
        guard !isHidden, let index = index(of: point) else { return }
        let (a, b) = (Texel(a), Texel(b))
        guard cellA[index] != a || cellB[index] != b else { return }
        cellA[index] = a
        cellB[index] = b
        revision += 1
        cellRows[index / Self.side] = revision
    }

    mutating func set(ground value: SIMD4<Float>, at point: Point) {
        guard !isHidden, let index = index(of: point) else { return }
        let value = Texel(value)
        guard ground[index] != value else { return }
        ground[index] = value
        revision += 1
        groundRows[index / Self.side] = revision
    }

    mutating func set(links value: SIMD4<Float>, at point: Point) {
        guard !isHidden, let index = index(of: point) else { return }
        let value = Texel(value)
        guard links[index] != value else { return }
        links[index] = value
        revision += 1
        linkRows[index / Self.side] = revision
    }

    /// Clears the maps and covers a new area if the camera has moved far enough.
    /// Returns whether everything has to be drawn again.
    mutating func recenter(on focus: SIMD2<Double>) -> Bool {
        func snapped(_ value: Double) -> Int { Int((value / Double(Self.stride)).rounded()) * Self.stride }
        let center = Point(column: snapped(focus.x), row: snapped(focus.y))
        guard center != self.center else { return false }
        self.center = center
        clear()
        return true
    }

    private mutating func clear() {
        cellA = [Texel](repeating: .zero, count: cellA.count)
        cellB = cellA
        ground = cellA
        links = cellA
        revision += 1
        cellRows = [Int](repeating: revision, count: Self.side)
        groundRows = cellRows
        linkRows = cellRows
    }
}

/// The fighter shown under a finger.
private nonisolated struct Press: Sendable {
    let point: Point
    private(set) var strength = Track(0)
    private(set) var isLetGo = false

    /// Waits a moment, so that starting a drag doesn't flash a fighter.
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

/// A ring that has just closed. The world around it goes dark for a moment.
private nonisolated struct NewRing: Sendable {
    let center: SIMD2<Double>
    /// To the fighter furthest away.
    let radius: Double
    /// When the first prisoner turns to stone.
    let start: Double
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

/// The light on the title scene, and how close the camera is.
private nonisolated struct Lighting: Blendable {
    /// The fire in the mist, against which everyone is dark.
    var fire: Float
    /// The share of the sun that gets through.
    var sun: Float
    var closeup: Float = 1

    init(_ lord: Lord?) {
        (fire, sun) = switch lord?.isBeaten {
        case nil: (1, 0.17)
        case false?: (0.92, 0.12)
        case true?: (0, 1)
        }
        if let lord { closeup = Float(LordBody.all[lord.id]?.closeup ?? 1) }
    }

    func blended(with other: Lighting, by share: Float) -> Lighting {
        var mix = self
        mix.fire += (other.fire - fire) * share
        mix.sun += (other.sun - sun) * share
        mix.closeup += (other.closeup - closeup) * share
        return mix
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

private nonisolated struct Crossfade<Value: Blendable>: Sendable {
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
