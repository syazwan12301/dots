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

/// Looks down at the endless floor at a tilt. Moves by whole gestures, follows the
/// match, and adds its own small movements on top.
nonisolated struct BoardCamera: Sendable {
    /// What the camera looks at and from where, before the small movements.
    struct Pose: Equatable, Sendable {
        /// The spot on the floor in the middle of the screen.
        var focus = SIMD2<Double>.zero
        /// 1 is the normal distance, and more is further away.
        var zoom = 1.0
        /// Angle from straight down.
        var tilt = Self.playTilt
        /// Turn around the focus.
        var yaw = 0.0

        static let playTilt = 38 * Double.pi / 180
        static let orbitTilt = 62 * Double.pi / 180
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

    private(set) var pose = Pose()
    /// Screen size in points.
    var size = SIMD2(390.0, 844.0) {
        didSet { if size.x < 1 || size.y < 1 { size = oldValue } }
    }
    /// Turns movement the player didn't ask for into cuts.
    var reducesMotion = false {
        didSet { if reducesMotion { settle() } }
    }

    /// Stops the small movements, but not the others.
    var holdsStill = false

    private var move: Move?
    /// Floor steps per second left over from a flick.
    private var glide = SIMD2<Double>.zero
    private var orbit: Orbit?
    private var clock = 0.0
    private var push: (spot: SIMD2<Double>, strength: Double, time: Double)?
    /// What effects do to it right now.
    var jolt = EffectPlayer.Jolt()

    /// Whether anything but breathing or orbiting is going on.
    var isMoving: Bool { move != nil || glide != .zero || push != nil }

    /// Where the camera is heading, or where it is if it stands still.
    var destination: Pose { move?.to ?? pose }

    /// Points on screen for one step of the grid in the middle, at the normal zoom.
    /// Every phone shows about six columns, so that fighters are big enough to enjoy.
    private var stepSize: Double { isWide ? 92 : min(max(63, size.x / 6.2), 72) }
    /// A tablet or an unfolded phone.
    private var isWide: Bool { min(size.x, size.y) >= 500 }

    /// How far fingers can zoom. Any smaller, and the fighters are too small to tell apart.
    var zoomRange: ClosedRange<Double> { isWide ? zooms(from: 122, to: 34) : zooms(from: 78, to: 24) }
    /// Showing every fighter may go further, as far as the maps for the shader reach.
    private var wideRange: ClosedRange<Double> { zoomRange.lowerBound...stepSize / 16 }

    /// The zooms at which a step takes up so many points, from closest to furthest.
    private func zooms(from closest: Double, to furthest: Double) -> ClosedRange<Double> {
        stepSize / closest...stepSize / furthest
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
        let distance = size.y / (2 * Sight.lens * stepSize) * pose.zoom * closeness
        let focus = SIMD3(pose.focus.x, 0, pose.focus.y)
        let back = SIMD3(sin(pose.tilt) * sin(pose.yaw), cos(pose.tilt), sin(pose.tilt) * cos(pose.yaw))
        return Sight(
            tilt: pose.tilt, yaw: pose.yaw, position: focus + back * distance, size: size, distance: distance)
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
            move.time += seconds
            let share = Easing.smooth(move.time / move.duration)
            pose.focus = move.from.focus + (move.to.focus - move.from.focus) * share
            pose.zoom = move.from.zoom + (move.to.zoom - move.from.zoom) * share
            pose.tilt = move.from.tilt + (move.to.tilt - move.from.tilt) * share
            pose.yaw = move.from.yaw + (move.to.yaw - move.from.yaw) * share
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
        if glide != .zero {
            // Exact for any frame rate.
            let kept = exp(-seconds / Self.glideTime)
            pose.focus += glide * (Self.glideTime * (1 - kept))
            glide *= kept
            if (glide * glide).sum() < 0.0004 { glide = .zero }
        }
        if let push {
            let time = push.time + seconds
            self.push = time < Self.pushIn + Self.pushHold + Self.pushOut ? (push.spot, push.strength, time) : nil
        }
    }

    /// Jumps to the end of every movement.
    mutating func settle() {
        if let move { pose = move.to }
        move = nil
        glide = .zero
        push = nil
        jolt = EffectPlayer.Jolt()
    }

    // MARK: - Fingers

    private static let glideTime = 0.18

    /// Takes the floor along with the finger. `spot` is where the finger is now.
    mutating func drag(by translation: SIMD2<Double>, to spot: SIMD2<Double>) {
        stop()
        let sight = sight
        pose.focus += sight.floor(at: spot - translation) - sight.floor(at: spot)
    }

    /// Lets the floor slide on after a flick.
    mutating func release(at spot: SIMD2<Double>, velocity: SIMD2<Double>) {
        guard !reducesMotion, (velocity * velocity).sum() > 60 * 60 else { return }
        let sight = sight
        // Measured over a short stretch, because perspective bends long ones.
        let stretch = velocity * 0.01
        glide = (sight.floor(at: spot - stretch) - sight.floor(at: spot)) / 0.01
    }

    /// Zooms while keeping the floor between the fingers in place. A scale over 1
    /// means the fingers moved apart.
    mutating func pinch(by scale: Double, about spot: SIMD2<Double>) {
        stop()
        let before = sight.floor(at: spot)
        // Every fighter may have been in view, from further away than fingers can go.
        let furthest = max(zoomRange.upperBound, pose.zoom)
        pose.zoom = (pose.zoom / max(0.01, scale)).clamped(to: zoomRange.lowerBound...furthest)
        pose.focus += before - sight.floor(at: spot)
    }

    /// Fingers on the board stop whatever the camera was doing by itself.
    mutating func stop() {
        move = nil
        glide = .zero
    }

    // MARK: - Following the match

    /// The usual view from above, over a spot.
    mutating func look(at focus: SIMD2<Double>, zoom: Double? = nil) {
        orbit = nil
        go(to: Pose(focus: focus, zoom: zoom ?? destination.zoom))
    }

    /// Shows all the spots clear of the interface, which covers `margin` at the top
    /// and at the bottom.
    mutating func frame(_ spots: [SIMD2<Double>], margin: Double) {
        orbit = nil
        let free = SIMD2(max(80, size.x - 24), max(120, size.y - 2 * margin))
        // A step of room all around, so fighters aren't cut off.
        let target = pose(framing: spots, room: 1, around: size / 2, base: Pose(), range: wideRange) {
            max($0.x / free.x, $0.y / free.y)
        }
        go(to: target, range: wideRange)
    }

    /// Circles slowly round a ring, low over the floor and close enough to see faces. It
    /// stays in the upper part of the screen, because the result covers the rest.
    mutating func orbit(_ ring: [SIMD2<Double>], from yaw: Double = 0) {
        guard let first = ring.first else { return }
        let low = ring.reduce(first, pointwiseMin)
        let high = ring.reduce(first, pointwiseMax)
        let center = (low + high) / 2
        var base = destination
        base.yaw = yaw
        base.tilt = reducesMotion ? Pose.playTilt : Pose.orbitTilt
        // The words begin below 0.57 of the height.
        let middle = SIMD2(size.x / 2, size.y * 0.32)
        let free = SIMD2(size.x * 0.8, size.y * 0.49)

        /// Puts the fighters in the middle of that part, from their feet to their heads, and
        /// says how much of it they fill.
        func fit(_ zoom: Double) -> (pose: Pose, share: Double) {
            var pose = base
            pose.zoom = zoom
            pose.focus = center
            var share = 0.0
            // Perspective makes the far side smaller, so centering takes a few rounds.
            for _ in 0..<6 {
                let sight = settledSight(at: pose)
                let across = SIMD2(sight.right.x, sight.right.z) * 0.36
                let places = ring.flatMap { spot in
                    [sight.screen(spot - across), sight.screen(spot + across), sight.screen(spot, height: 1.15)]
                }
                let least = places.reduce(places[0], pointwiseMin)
                let most = places.reduce(places[0], pointwiseMax)
                share = max((most.x - least.x) / free.x, (most.y - least.y) / free.y)
                pose.focus += sight.floor(at: (least + most) / 2) - sight.floor(at: middle)
            }
            return (pose, share)
        }

        // A large ring is cut off at the edges rather than shown small.
        var near = stepSize / 420
        var far = stepSize / (0.19 * min(size.x, size.y * 0.75))
        for _ in 0..<16 {
            let zoom = (near * far).squareRoot()
            if fit(zoom).share <= 1 { far = zoom } else { near = zoom }
        }
        go(to: fit(far).pose, range: near / 2...far * 2, duration: 1.2)
        orbit = Orbit(middle: center)
    }

    /// Whether a spot is on screen and clear of the interface once the camera arrives.
    func isVisible(_ spot: SIMD2<Double>, margin: Double) -> Bool {
        let place = settledSight(at: destination).screen(spot)
        let height = max(stepSize, size.y / 2 - margin)
        return place.x >= 24 && place.x <= size.x - 24 && abs(place.y - size.y / 2) <= height
    }

    /// A short lean towards a ring that closes, deeper for more prisoners.
    mutating func lean(towards spot: SIMD2<Double>, prisoners: Int, after delay: Double = 0) {
        if !reducesMotion { push = (spot, Self.leanStrength(prisoners: prisoners), -delay) }
    }

    private static func leanStrength(prisoners: Int) -> Double {
        0.1 + 0.015 * Double(prisoners.clamped(to: 1...4) - 1)
    }

    /// Makes sure that all of a ring shows, clear of the interface, when its lines meet, and
    /// goes on showing while the camera leans towards it. Moves no more than that takes, and
    /// backs away only from a ring too large for the screen.
    mutating func bring(
        _ ring: [SIMD2<Double>], around middle: SIMD2<Double>, prisoners: Int, margin: Double, over duration: Double
    ) {
        guard !ring.isEmpty else { return }
        let low = SIMD2(10, margin)
        let high = SIMD2(size.x - 10, max(margin + 120, size.y - margin))
        let room = high - low

        /// The box around the fighters, from their feet to their heads.
        func box(_ sight: Sight) -> (low: SIMD2<Double>, high: SIMD2<Double>) {
            let across = SIMD2(sight.right.x, sight.right.z) * 0.42
            let places = ring.flatMap { spot in
                [sight.screen(spot - across), sight.screen(spot + across), sight.screen(spot, height: 1.1)]
            }
            return (places.reduce(places[0], pointwiseMin), places.reduce(places[0], pointwiseMax))
        }

        var target = destination
        // Perspective changes the box as the camera moves, so it takes a few rounds.
        for _ in 0..<12 {
            var seen = box(settledSight(at: target))
            if !reducesMotion {
                var leaning = target
                let closeness = Self.push(&leaning, towards: middle, by: Self.leanStrength(prisoners: prisoners))
                let closest = box(sight(of: leaning, closeness: closeness))
                seen = (pointwiseMin(seen.low, closest.low), pointwiseMax(seen.high, closest.high))
            }
            let extent = seen.high - seen.low
            let excess = max(extent.x / room.x, extent.y / room.y)
            if excess > 1.001 {
                target.zoom = min(target.zoom * excess, max(target.zoom, wideRange.upperBound))
            }
            // What sticks out on one side. In the middle if it is too large either way.
            var shift = SIMD2<Double>.zero
            for axis in 0..<2 {
                let (over, under) = (seen.high[axis] - high[axis], low[axis] - seen.low[axis])
                shift[axis] = extent[axis] > room[axis] ? (over - under) / 2 : max(0, over) - max(0, under)
            }
            guard excess > 1.001 || abs(shift.x) > 0.5 || abs(shift.y) > 0.5 else { break }
            let sight = settledSight(at: target)
            target.focus += sight.floor(at: size / 2 + shift) - sight.floor(at: size / 2)
        }
        guard target != destination else { return }
        go(to: target, range: zoomRange.lowerBound...max(target.zoom, wideRange.upperBound), duration: max(0.3, duration))
    }

    /// A nod to a fighter that has just landed.
    mutating func nod(towards spot: SIMD2<Double>, after delay: Double) {
        if !reducesMotion { push = (spot, 0.03, -delay) }
    }

    private mutating func go(to target: Pose, range: ClosedRange<Double>? = nil, duration: Double = moveDuration) {
        glide = .zero
        var target = target
        target.zoom = target.zoom.clamped(to: range ?? zoomRange)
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

    /// The closest pose from the base on that keeps the spots, and some room around them,
    /// in the space there is. `share` says how much of it a size on screen takes up.
    private func pose(
        framing spots: [SIMD2<Double>], room: Double, around middle: SIMD2<Double>, base: Pose,
        range: ClosedRange<Double>, share: (SIMD2<Double>) -> Double
    ) -> Pose {
        guard let first = spots.first else { return base }
        var low = first
        var high = first
        for spot in spots {
            low = pointwiseMin(low, spot)
            high = pointwiseMax(high, spot)
        }
        low -= room
        high += room
        let corners = [low, SIMD2(high.x, low.y), high, SIMD2(low.x, high.y)]

        /// Centers the corners at a zoom, and says how much of the space they fill.
        func fit(_ zoom: Double) -> (pose: Pose, share: Double) {
            var pose = base
            pose.zoom = zoom
            pose.focus = (low + high) / 2
            var extent = SIMD2<Double>.zero
            // Perspective makes the far side smaller, so centering takes a few rounds.
            for _ in 0..<6 {
                let sight = settledSight(at: pose)
                let places = corners.map { sight.screen($0) }
                let least = places.reduce(places[0]) { pointwiseMin($0, $1) }
                let most = places.reduce(places[0]) { pointwiseMax($0, $1) }
                extent = most - least
                pose.focus += sight.floor(at: (least + most) / 2) - sight.floor(at: middle)
            }
            return (pose, share(extent))
        }

        var near = max(base.zoom, range.lowerBound)
        var far = range.upperBound
        let closest = fit(near)
        if closest.share <= 1 { return closest.pose }
        for _ in 0..<14 {
            let zoom = (near + far) / 2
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
