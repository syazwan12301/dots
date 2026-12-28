import Foundation

/// How long and how smoothly something changes.
nonisolated enum Easing {
    static func smooth(_ x: Double) -> Double {
        let x = min(max(x, 0), 1)
        return x * x * x * (x * (x * 6 - 15) + 10)
    }

    static func out(_ x: Double) -> Double {
        let rest = 1 - min(max(x, 0), 1)
        return 1 - rest * rest * rest
    }
}

/// Where the camera is and where it points at one moment. Screen positions are in
/// points from the top left. On the floor, x runs along the columns and y down the rows.
nonisolated struct Sight: Equatable, Sendable {
    typealias Vector = SIMD3<Double>

    private(set) var position: Vector
    let right: Vector
    let up: Vector
    /// Points away from what the camera looks at.
    let back: Vector
    let size: SIMD2<Double>
    /// How far away the middle of the picture is.
    let distance: Double

    /// Tangent of half the vertical field of view.
    static let lens = 0.32
    /// The same for this one. The title scene sees more, to make the monster look huge.
    var lens = Sight.lens

    init(tilt: Double, yaw: Double, position: Vector, size: SIMD2<Double>, distance: Double, lens: Double = Sight.lens) {
        let (sinTilt, cosTilt) = (sin(tilt), cos(tilt))
        let (sinYaw, cosYaw) = (sin(yaw), cos(yaw))
        self.position = position
        right = SIMD3(cosYaw, 0, -sinYaw)
        up = SIMD3(-cosTilt * sinYaw, sinTilt, -cosTilt * cosYaw)
        back = SIMD3(sinTilt * sinYaw, cosTilt, sinTilt * cosYaw)
        self.size = size
        self.distance = distance
        self.lens = lens
    }

    /// Tangents of half the field of view across and down.
    private var reach: SIMD2<Double> { SIMD2(lens * size.x / size.y, lens) }

    /// The direction through a spot on the screen. One unit deep, so it isn't normalized.
    func ray(through spot: SIMD2<Double>) -> Vector {
        let x = (spot.x / size.x * 2 - 1) * reach.x
        let y = (1 - spot.y / size.y * 2) * reach.y
        return right * x + up * y - back
    }

    /// The spot on the floor seen at a spot on the screen.
    func floor(at spot: SIMD2<Double>) -> SIMD2<Double> {
        let ray = ray(through: spot)
        // The camera never tilts far enough to see the horizon, but stay finite.
        let depth = position.y / max(0.02, -ray.y)
        return SIMD2(position.x + ray.x * depth, position.z + ray.z * depth)
    }

    /// Where a spot on or above the floor is on the screen.
    func screen(_ spot: SIMD2<Double>, height: Double = 0) -> SIMD2<Double> {
        let offset = Vector(spot.x, height, spot.y) - position
        let depth = max(0.01, -(offset * back).sum())
        let x = (offset * right).sum() / depth / reach.x
        let y = (offset * up).sum() / depth / reach.y
        return SIMD2((x + 1) / 2 * size.x, (1 - y) / 2 * size.y)
    }

    /// How far in front of the camera a spot is.
    func depth(of spot: Vector) -> Double { -((spot - position) * back).sum() }

    /// Whether any of a ball is in the picture.
    func sees(_ middle: Vector, radius: Double) -> Bool {
        let offset = middle - position
        let depth = depth(of: middle)
        guard depth > -radius else { return false }
        // Along the edges of the view, a ball reaches further than its radius.
        let (x, y) = (abs((offset * right).sum()), abs((offset * up).sum()))
        return x <= depth * reach.x + radius * (1 + reach.x * reach.x).squareRoot()
            && y <= depth * reach.y + radius * (1 + reach.y * reach.y).squareRoot()
    }

    /// Part of the way to another view. A spot on the floor moves straight across the screen
    /// meanwhile, and grows or shrinks evenly.
    func blended(with other: Sight, by share: Double, about spot: SIMD2<Double>) -> Sight {
        func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * share }
        let spot = Vector(spot.x, 0, spot.y)
        let (depth, otherDepth) = (max(0.1, depth(of: spot)), max(0.1, other.depth(of: spot)))
        let tilt = between(acos(back.y.clamped(to: -1...1)), acos(other.back.y.clamped(to: -1...1)))
        let yaw = between(atan2(back.x, back.z), atan2(other.back.x, other.back.z))
        let lens = between(lens, other.lens)
        // How large things at the spot look.
        let scale = exp(between(-log(depth * self.lens), -log(otherDepth * other.lens)))
        var sight = Sight(tilt: tilt, yaw: yaw, position: .zero, size: size, distance: between(distance, other.distance), lens: lens)
        let ray = sight.ray(through: SIMD2(
            between(screen(SIMD2(spot.x, spot.z)).x, other.screen(SIMD2(spot.x, spot.z)).x),
            between(screen(SIMD2(spot.x, spot.z)).y, other.screen(SIMD2(spot.x, spot.z)).y)))
        sight.position = spot - ray / (scale * lens)
        return sight
    }

    /// The same view of a copy of the world, `scale` times as large, that stands on another spot.
    func onto(_ spot: SIMD2<Double>, scale: Double) -> Sight {
        Sight(
            tilt: acos(back.y.clamped(to: -1...1)), yaw: atan2(back.x, back.z),
            position: Vector(spot.x, 0, spot.y) + position * scale, size: size, distance: distance * scale, lens: lens)
    }

    /// Closer than the floor at the bottom of the picture, or it would end in a hard edge
    /// when the camera is low.
    private var near: Double {
        let down = -ray(through: SIMD2(size.x / 2, size.y)).y
        return down > 0 ? min(distance * 0.2, position.y / down * 0.8) : distance * 0.02
    }

    private var far: Double { distance * 8 + 60 }

    /// Takes the world to Metal's clip space: x and y from -1 to 1, y up, and z from 0,
    /// near, to 1, far.
    var viewProjection: Matrix4 {
        let slope = far / (far - near)
        func column(_ axis: Vector, _ w: Double) -> SIMD4<Float> {
            let across = (axis * right).sum() / reach.x
            let upward = (axis * up).sum() / reach.y
            let depth = -(axis * back).sum()
            return SIMD4(Float(across), Float(upward), Float(depth * slope - w * near * slope), Float(depth))
        }
        return Matrix4(
            x: column(Vector(1, 0, 0), 0), y: column(Vector(0, 1, 0), 0), z: column(Vector(0, 0, 1), 0),
            w: column(-position, 1))
    }

    /// What the sun's shadow map has to cover: the ground in the picture, and whatever
    /// stands on it up to a height.
    func shadow(towards sun: Vector, height: Double, texels: Int) -> ShadowView {
        let corners = [SIMD2.zero, SIMD2(size.x, 0), size, SIMD2(0, size.y)].map { spot in
            let ray = ray(through: spot)
            // Not all the way when the view is low. The rest is lost in mist.
            let limit = max(distance * 1.9, 14)
            let depth = ray.y < 0 ? min(position.y / -ray.y, limit) : limit
            let end = position + ray * depth
            return Vector(end.x, 0, end.z)
        }
        let middle = corners.reduce(.zero, +) / 4
        let reach = corners.map { (($0 - middle) * ($0 - middle)).sum().squareRoot() }.max() ?? 1
        // Room for tall things next to the picture, and for the camera's swaying.
        return ShadowView(middle: middle, reach: reach + 2.3, height: height, sun: sun, texels: texels)
    }
}

/// The view from the sun, for its shadow map.
nonisolated struct ShadowView: Equatable, Sendable {
    typealias Vector = SIMD3<Double>

    let middle: Vector
    let radius: Double
    /// Half of how deep the view is. As little as possible, because the shader keeps
    /// shadows off their own casters by a share of it.
    private let depth: Double
    private let across: Vector
    private let upward: Vector
    private let sun: Vector

    /// Moves in whole texels and changes size in steps, so shadow edges don't crawl
    /// while the camera moves.
    init(middle: Vector, reach: Double, height: Double, sun: Vector, texels: Int) {
        let sun = sun / max(0.0001, (sun * sun).sum().squareRoot())
        // Any direction does when the sun is straight above.
        let side = abs(sun.y) > 0.999 ? Vector(1, 0, 0) : Vector(sun.z, 0, -sun.x)
        let across = side / (side * side).sum().squareRoot()
        let upward = Vector(
            sun.y * across.z - sun.z * across.y, sun.z * across.x - sun.x * across.z,
            sun.x * across.y - sun.y * across.x)
        let radius = reach.rounded(.up)
        let texel = 2 * radius / Double(texels)
        let x = ((middle * across).sum() / texel).rounded() * texel
        let y = ((middle * upward).sum() / texel).rounded() * texel
        self.middle = across * x + upward * y + sun * (middle * sun).sum()
        self.radius = radius
        depth = radius * (sun.x * sun.x + sun.z * sun.z).squareRoot() + height * abs(sun.y) + 1
        self.across = across
        self.upward = upward
        self.sun = sun
    }

    func sees(_ spot: Vector, radius: Double) -> Bool {
        let offset = spot - middle
        return abs((offset * across).sum()) <= self.radius + radius
            && abs((offset * upward).sum()) <= self.radius + radius
    }

    /// Takes the world to the clip space of the shadow map.
    var matrix: Matrix4 {
        func column(_ axis: Vector, _ w: Double) -> SIMD4<Float> {
            let x = (axis * across).sum() / radius
            let y = (axis * upward).sum() / radius
            // 0 is the closest to the sun.
            let z = 0.5 * w - (axis * sun).sum() / depth / 2
            return SIMD4(Float(x), Float(y), Float(z), Float(w))
        }
        return Matrix4(
            x: column(Vector(1, 0, 0), 0), y: column(Vector(0, 1, 0), 0), z: column(Vector(0, 0, 1), 0),
            w: column(-middle, 1))
    }
}

/// Four columns, laid out like Metal's `float4x4`.
nonisolated struct Matrix4: Equatable, Sendable {
    var x = SIMD4<Float>(1, 0, 0, 0)
    var y = SIMD4<Float>(0, 1, 0, 0)
    var z = SIMD4<Float>(0, 0, 1, 0)
    var w = SIMD4<Float>(0, 0, 0, 1)

    static func * (matrix: Matrix4, vector: SIMD4<Float>) -> SIMD4<Float> {
        let left = matrix.x * vector.x + matrix.y * vector.y
        return left + matrix.z * vector.z + matrix.w * vector.w
    }
}

/// How much of the screen the interface covers on each side, in points from its edges.
nonisolated struct ScreenInsets: Equatable, Sendable {
    var top = 120.0
    var left = 0.0
    var bottom = 180.0
    var right = 0.0
}

/// The rectangle a field takes up on the floor, from edge to edge.
nonisolated struct FieldBox: Equatable, Sendable {
    /// The largest field. A board without edges is framed like it.
    var low = SIMD2(-3.5, -5.5)
    var high = SIMD2(3.5, 4.5)

    init() {}

    init(_ squares: some Collection<Point>) {
        guard let first = squares.first else { return }
        low = squares.reduce(first.spot) { pointwiseMin($0, $1.spot) } - 0.5
        high = squares.reduce(first.spot) { pointwiseMax($0, $1.spot) } + 0.5
    }

    var middle: SIMD2<Double> { (low + high) / 2 }
    /// From the middle to an edge.
    var half: SIMD2<Double> { (high - low) / 2 }
}

/// Looks down at the field at a tilt. Shows all of it unless two fingers come closer, follows
/// the match, and adds its own small movements on top.
nonisolated struct BoardCamera: Sendable {
    /// What the camera looks at and from where, before the small movements.
    struct Pose: Equatable, Sendable {
        /// The spot on the floor in the middle of the screen.
        var focus = SIMD2<Double>.zero
        /// 1 is the normal distance, and more is further away.
        var zoom = 1.0
        /// Angle from straight down.
        var tilt = Self.ringTilt
        /// Turn around the focus.
        var yaw = 0.0
        /// A longer lens keeps the far squares as large as the near ones.
        var lens = Sight.lens

        /// For the moments that belong to the eye and not to the finger.
        static let ringTilt = 38 * Double.pi / 180
        static let orbitTilt = 62 * Double.pi / 180
        /// While playing, from the best looking to the one that saves the most height.
        static let playTilts = [32.0, 30, 28, 26, 24].map { $0 * .pi / 180 }
        static let playLens = 0.2
    }

    private struct Move: Sendable {
        let from: Pose
        let to: Pose
        let duration: Double
        var time = 0.0
    }

    /// Swings slowly to and fro around a ring, so that nobody's back ever comes to the front.
    private struct Orbit: Sendable {
        let middle: SIMD2<Double>
        var time = 0.0

        /// Furthest turn to either side.
        static let reach = 30 * Double.pi / 180
        /// 0.07 radians a second at its fastest.
        var turn: Double { Self.reach * sin(0.07 / Self.reach * time) }
    }

    static let moveDuration = 0.55

    /// Shows the whole field, as large as it goes.
    private(set) var home = Pose()
    private(set) var pose = Pose()
    /// Screen size in points.
    var size = SIMD2(390.0, 844.0) {
        didSet { if size.x < 1 || size.y < 1 { size = oldValue } else if size != oldValue { fitField() } }
    }
    var insets = ScreenInsets() {
        didSet { if insets != oldValue { fitField() } }
    }
    var field = FieldBox() {
        didSet { if field != oldValue { fitField() } }
    }
    /// Turns movement the player didn't ask for into cuts.
    var reducesMotion = false {
        didSet { if reducesMotion { settle() } }
    }

    /// Stops the small movements, but not the others.
    var holdsStill = false
    /// Whether a finger is on the board. The squares under it stay where they are.
    var isHeld = false

    private var move: Move?
    /// Where to go back to after a look at a ring, and how soon.
    private var visit: (back: Pose, left: Double)?
    private var orbit: Orbit?
    private var clock = 0.0
    private var push: (spot: SIMD2<Double>, strength: Double, time: Double)?
    /// What effects do to it right now.
    var jolt = EffectPlayer.Jolt()

    init() { fitField() }

    /// Whether anything but breathing or orbiting is going on.
    var isMoving: Bool { move != nil || visit != nil || push != nil }

    /// Where the camera is heading, or where it is if it stands still.
    var destination: Pose { visit?.back ?? move?.to ?? pose }

    /// Points on screen for one step of the grid in the middle, at the normal zoom.
    private var stepSize: Double { isWide ? 92 : min(max(63, size.x / 6.2), 72) }
    /// A tablet or an unfolded phone.
    private var isWide: Bool { min(size.x, size.y) >= 500 }

    /// How far fingers can zoom: from fighters to admire to the whole field.
    var zoomRange: ClosedRange<Double> { min(home.zoom, stepSize / (isWide ? 122 : 78))...home.zoom }

    /// The part of the screen that the interface leaves free.
    private var room: (low: SIMD2<Double>, high: SIMD2<Double>) {
        let low = SIMD2(insets.left + 6, insets.top)
        let high = SIMD2(size.x - insets.right - 6, size.y - insets.bottom)
        // Something to stand on, even before the interface has measured itself.
        return (low, pointwiseMax(high, low + 60))
    }

    // MARK: - What it sees

    /// What is on screen right now, with every small movement.
    var sight: Sight { sight(sways: true) }

    /// The same without swaying and shaking, for choices that mustn't flip back and forth
    /// while nothing happens.
    var steadySight: Sight { sight(sways: false) }

    private func sight(sways: Bool) -> Sight {
        var pose = pose
        var closeness = 1.0
        if let push, !reducesMotion {
            closeness = Self.push(&pose, towards: push.spot, by: push.strength * Self.pushAmount(at: push.time))
        } else if jolt.push > 0, !reducesMotion {
            closeness = Self.push(&pose, towards: jolt.spot, by: jolt.push)
        }
        if !reducesMotion {
            if sways, !holdsStill {
                pose.tilt += 0.0045 * sin(clock * 0.53)
                pose.yaw += 0.0035 * sin(clock * 0.37 + 1)
                closeness += 0.004 * sin(clock * 0.41 + 2)
            }
            if sways, jolt.shake > 0 {
                // Smooth, and never the same way twice in a row.
                pose.focus += jolt.shake * SIMD2(
                    0.6 * sin(clock * 31.5) + 0.4 * sin(clock * 55.5), 0.6 * sin(clock * 31.5 + 5) + 0.4 * sin(clock * 55.5 + 11))
            }
        }
        return sight(of: pose, closeness: closeness)
    }

    /// Leans a pose towards a spot, and returns the share of the distance that is left.
    private static func push(_ pose: inout Pose, towards spot: SIMD2<Double>, by strength: Double) -> Double {
        pose.focus += (spot - pose.focus) * min(0.14, 1.6 * strength)
        return 1 - strength
    }

    /// What is on screen once the camera has arrived and holds still.
    func settledSight(at pose: Pose) -> Sight { sight(of: pose, closeness: 1) }

    private func sight(of pose: Pose, closeness: Double) -> Sight {
        let distance = size.y / (2 * pose.lens * stepSize) * pose.zoom * closeness
        let focus = SIMD3(pose.focus.x, 0, pose.focus.y)
        let back = SIMD3(sin(pose.tilt) * sin(pose.yaw), cos(pose.tilt), sin(pose.tilt) * cos(pose.yaw))
        return Sight(
            tilt: pose.tilt, yaw: pose.yaw, position: focus + back * distance, size: size, distance: distance,
            lens: pose.lens)
    }

    private static let titleLens = 0.42

    /// The menus: low behind a lone soldier at the origin, who stands where `hero` says.
    func sight(of hero: HeroFrame, sways: Bool = true) -> Sight {
        let tilt = 82 * Double.pi / 180 + (reducesMotion || !sways ? 0 : 0.003 * sin(clock * 0.31))
        let back = SIMD3(0, cos(tilt), sin(tilt))
        let up = SIMD3(0, sin(tilt), -cos(tilt))
        // He is one unit tall and takes up twice the radius.
        let distance = 1 / (4 * Self.titleLens * max(0.02, Double(hero.radius)))
        let shift = SIMD2(0.5 - Double(hero.center.x), Double(hero.center.y) - 0.5) * (2 * Self.titleLens * distance)
        var position = SIMD3(0, 0.5, 0) + back * distance
        position.x += shift.x * size.x / size.y
        position += up * shift.y
        // Never under the ground.
        position.y = max(position.y, 0.25)
        return Sight(tilt: tilt, yaw: 0, position: position, size: size, distance: distance, lens: Self.titleLens)
    }

    /// In quickly, a held beat, and slowly out again.
    private static func pushAmount(at time: Double) -> Double {
        time < pushIn + pushHold
            ? Easing.out(time / pushIn)
            : 1 - Easing.smooth((time - pushIn - pushHold) / pushOut)
    }

    private static let (pushIn, pushHold, pushOut) = (0.18, 0.5, 1.2)

    // MARK: - Time

    mutating func advance(by seconds: Double) {
        clock += seconds
        if var move {
            if !isHeld { move.time += seconds }
            let share = Easing.smooth(move.time / move.duration)
            func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * share }
            pose.focus = move.from.focus + (move.to.focus - move.from.focus) * share
            pose.zoom = between(move.from.zoom, move.to.zoom)
            pose.tilt = between(move.from.tilt, move.to.tilt)
            pose.yaw = between(move.from.yaw, move.to.yaw)
            pose.lens = between(move.from.lens, move.to.lens)
            self.move = move.time < move.duration ? move : nil
            if self.move == nil { pose = move.to }
        } else if var orbit, !reducesMotion {
            let before = orbit.turn
            orbit.time += seconds
            self.orbit = orbit
            let turn = orbit.turn - before
            pose.yaw += turn
            // The ring isn't in the middle of the picture, but it is what stays in place.
            let away = pose.focus - orbit.middle
            pose.focus = orbit.middle + SIMD2(
                away.x * cos(turn) + away.y * sin(turn), away.y * cos(turn) - away.x * sin(turn))
        }
        if let visit, !isHeld {
            let left = visit.left - seconds
            self.visit = (visit.back, left)
            if left <= 0 { go(to: visit.back, duration: Self.returnTime) }
        }
        if let push {
            let time = push.time + seconds
            self.push = time < Self.pushIn + Self.pushHold + Self.pushOut ? (push.spot, push.strength, time) : nil
        }
    }

    /// Jumps to the end of every movement.
    mutating func settle() {
        pose = destination
        move = nil
        visit = nil
        push = nil
        jolt = EffectPlayer.Jolt()
    }

    // MARK: - Fingers

    /// Zooms and moves while keeping the floor between two fingers in place. `spot` is the middle
    /// between them, `translation` how far it has come, and a scale over 1 means that they moved apart.
    mutating func pinch(by scale: Double, about spot: SIMD2<Double>, moved translation: SIMD2<Double> = .zero) {
        // The fingers take over from wherever it is.
        move = nil
        visit = nil
        orbit = nil
        let held = settledSight(at: pose).floor(at: spot - translation)
        pose.tilt = home.tilt
        pose.lens = home.lens
        pose.yaw = 0
        pose.zoom = (pose.zoom / max(0.01, scale)).clamped(to: zoomRange)
        pose.focus += held - settledSight(at: pose).floor(at: spot)
        pose = kept(pose)
    }

    /// The fingers have lifted. Nearly the whole field becomes the whole field.
    mutating func release() {
        if move == nil, pose.zoom > home.zoom * 0.94 { goHome() }
    }

    /// Keeps the field in the picture. The closer the camera, the further it may go from the middle.
    private func kept(_ pose: Pose) -> Pose {
        var pose = pose
        pose.zoom = pose.zoom.clamped(to: zoomRange)
        let reach = field.half * (1 - pose.zoom / home.zoom)
        for axis in 0..<2 {
            let away = pose.focus[axis] - home.focus[axis]
            pose.focus[axis] = home.focus[axis] + away.clamped(to: -reach[axis]...reach[axis])
        }
        return pose
    }

    // MARK: - Following the match

    /// Fits the field into the space there is, with the best tilt it leaves room for.
    private mutating func fitField() {
        let wasHome = destination == home
        var best: Pose?
        for tilt in Pose.playTilts {
            let pose = whole(tilt: tilt, lens: Pose.playLens)
            // Looking further down helps as long as it is the height that keeps the squares
            // small, or the last row is too flat for a finger.
            if let before = best, before.zoom / pose.zoom < 1.01, lastRow(in: before) >= Self.leastRow { break }
            best = pose
        }
        guard let best else { return }
        home = best
        if wasHome || visit != nil {
            pose = home
            move = nil
            visit = nil
        } else if orbit == nil {
            pose = kept(pose)
            move = nil
        }
    }

    /// How deep the last row should be on the screen, in points.
    private static let leastRow = 41.0

    private func lastRow(in pose: Pose) -> Double {
        let sight = settledSight(at: pose)
        return sight.screen(SIMD2(field.middle.x, field.low.y + 1)).y - sight.screen(SIMD2(field.middle.x, field.low.y)).y
    }

    /// Everything from edge to edge, and the heads in the last row.
    private func whole(tilt: Double, lens: Double) -> Pose {
        let (low, high) = (field.low, field.high)
        return framing(Pose(focus: field.middle, tilt: tilt, lens: lens), in: room, zooms: stepSize / 122...stepSize / 12) { sight in
            [
                sight.screen(low), sight.screen(SIMD2(high.x, low.y)), sight.screen(high), sight.screen(SIMD2(low.x, high.y)),
                sight.screen(low + 0.5, height: 1),
            ]
        }
    }

    /// Back to the whole field.
    mutating func goHome(over duration: Double = moveDuration) { go(to: home, duration: duration) }

    /// Glides towards a spot, as far as the edges of the field allow.
    mutating func look(at focus: SIMD2<Double>, zoom: Double? = nil) {
        var target = home
        target.focus = focus
        target.zoom = zoom ?? min(destination.zoom, home.zoom)
        go(to: kept(target))
    }

    /// Goes to a ring that closes, low and close enough to see faces, and back where it was after
    /// a while. Only for a moment when nobody aims, because every square moves on the screen.
    mutating func visit(_ ring: [SIMD2<Double>], over duration: Double, holding hold: Double) {
        guard !reducesMotion, !isHeld, !ring.isEmpty else { return }
        let back = destination
        let base = Pose(focus: ring.reduce(.zero, +) / Double(ring.count), zoom: back.zoom)
        let closest = back.zoom * 0.68
        let target = framing(base, in: room, zooms: closest...max(closest, back.zoom)) { sight in
            Self.outline(of: ring, in: sight)
        }
        go(to: target, duration: max(0.3, duration))
        visit = (back, duration + hold)
    }

    /// How long the way back from a ring takes.
    static let returnTime = 0.5

    /// Goes back from a ring at once, if it is still there or on its way.
    mutating func endVisit() {
        guard let visit else { return }
        go(to: visit.back, duration: 0.35)
    }

    /// The room fighters take up on the screen, from their feet to their heads.
    private static func outline(of spots: [SIMD2<Double>], in sight: Sight) -> [SIMD2<Double>] {
        let across = SIMD2(sight.right.x, sight.right.z) * 0.42
        return spots.flatMap { spot in
            [sight.screen(spot - across), sight.screen(spot + across), sight.screen(spot, height: 1.15)]
        }
    }

    /// Circles slowly round a ring, low over the floor and close enough to see faces. It
    /// stays in the upper part of the screen, because the result covers the rest.
    mutating func orbit(_ ring: [SIMD2<Double>], from yaw: Double = 0) {
        guard let first = ring.first else { return }
        let center = (ring.reduce(first, pointwiseMin) + ring.reduce(first, pointwiseMax)) / 2
        let base = Pose(focus: center, tilt: reducesMotion ? Pose.ringTilt : Pose.orbitTilt, yaw: yaw)
        // The words begin below 0.57 of the height.
        let middle = SIMD2(size.x / 2, size.y * 0.32)
        let free = SIMD2(size.x * 0.8, size.y * 0.49)
        // A large ring is cut off at the edges rather than shown small.
        let target = framing(
            base, in: (middle - free / 2, middle + free / 2),
            zooms: stepSize / 420...stepSize / (0.19 * min(size.x, size.y * 0.75))
        ) { Self.outline(of: ring, in: $0) }
        go(to: target, duration: 1.2)
        orbit = Orbit(middle: center)
    }

    /// Looks over a map from far away, so that some places on it lie in a part of the screen.
    mutating func overlook(
        in room: (low: SIMD2<Double>, high: SIMD2<Double>), over duration: Double, places: (Sight) -> [SIMD2<Double>]
    ) {
        let base = Pose(tilt: 54 * .pi / 180)
        go(to: framing(base, in: room, zooms: stepSize / 80...stepSize / 16, places: places), duration: duration)
    }

    /// Whether a spot is on screen and clear of the interface once the camera arrives.
    func isVisible(_ spot: SIMD2<Double>) -> Bool {
        let place = settledSight(at: destination).screen(spot)
        let (low, high) = room
        return place.x >= low.x && place.y >= low.y && place.x <= high.x && place.y <= high.y
    }

    /// A short lean towards a ring that closes, deeper for more prisoners.
    mutating func lean(towards spot: SIMD2<Double>, prisoners: Int, after delay: Double = 0) {
        if !reducesMotion { push = (spot, 0.05 + 0.01 * Double(prisoners.clamped(to: 1...4) - 1), -delay) }
    }

    /// A nod to a fighter that has just landed.
    mutating func nod(towards spot: SIMD2<Double>, after delay: Double) {
        if !reducesMotion { push = (spot, 0.03, -delay) }
    }

    private mutating func go(to target: Pose, duration: Double = moveDuration) {
        orbit = nil
        visit = nil
        // Turn back the short way round after an orbit.
        let turn = (pose.yaw - target.yaw) / (2 * .pi)
        pose.yaw -= turn.rounded() * 2 * .pi
        if reducesMotion {
            pose = target
            move = nil
        } else if target != pose {
            move = Move(from: pose, to: target, duration: duration)
        } else {
            move = nil
        }
    }

    /// The closest pose from which everything `places` returns lies in a part of the screen, in
    /// its middle. The furthest there is if nothing fits.
    private func framing(
        _ base: Pose, in room: (low: SIMD2<Double>, high: SIMD2<Double>), zooms: ClosedRange<Double>,
        places: (Sight) -> [SIMD2<Double>]
    ) -> Pose {
        let free = room.high - room.low
        let middle = (room.low + room.high) / 2

        func fit(_ zoom: Double) -> (pose: Pose, share: Double) {
            var pose = base
            pose.zoom = zoom
            var share = 0.0
            // Perspective makes the far side smaller, so centering takes a few rounds.
            for _ in 0..<6 {
                let sight = settledSight(at: pose)
                let places = places(sight)
                let least = places.reduce(places[0], pointwiseMin)
                let most = places.reduce(places[0], pointwiseMax)
                share = max((most.x - least.x) / free.x, (most.y - least.y) / free.y)
                pose.focus += sight.floor(at: (least + most) / 2) - sight.floor(at: middle)
            }
            return (pose, share)
        }

        var (near, far) = (zooms.lowerBound, zooms.upperBound)
        let closest = fit(near)
        if closest.share <= 1 { return closest.pose }
        for _ in 0..<16 {
            let zoom = (near * far).squareRoot()
            if fit(zoom).share <= 1 { far = zoom } else { near = zoom }
        }
        return fit(far).pose
    }
}

nonisolated extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self {
        min(max(self, range.lowerBound), range.upperBound)
    }
}
