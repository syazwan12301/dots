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

    let position: Vector
    let right: Vector
    let up: Vector
    /// Points away from what the camera looks at.
    let back: Vector
    let size: SIMD2<Double>

    /// Tangent of half the vertical field of view.
    static let lens = 0.32

    /// Tangents of half the field of view across and down.
    private var reach: SIMD2<Double> { SIMD2(Self.lens * size.x / size.y, Self.lens) }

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

        static let playTilt = 30 * Double.pi / 180
        static let orbitTilt = 52 * Double.pi / 180
    }

    private struct Move: Sendable {
        let from: Pose
        let to: Pose
        let duration: Double
        var time = 0.0
    }

    /// Crossings stay big enough to tap when zoomed out.
    static let zoomRange = 0.6...1.8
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
    private var orbits = false
    private var clock = 0.0
    private var push: (spot: SIMD2<Double>, time: Double)?
    private var jolt: Double?

    /// Whether anything but breathing or orbiting is going on.
    var isMoving: Bool { move != nil || glide != .zero || push != nil || jolt != nil }

    /// Where the camera is heading, or where it is if it stands still.
    var destination: Pose { move?.to ?? pose }

    /// Points on screen for one step of the grid in the middle, at the normal zoom.
    private var stepSize: Double { min(size.x, size.y) >= 600 ? 64 : 46 }

    // MARK: - What it sees

    /// What is on screen right now, with every small movement.
    var sight: Sight {
        var pose = pose
        var closeness = 1.0
        if !reducesMotion {
            if !holdsStill {
                pose.tilt += 0.0045 * sin(clock * 0.53)
                pose.yaw += 0.0035 * sin(clock * 0.37 + 1)
                closeness += 0.004 * sin(clock * 0.41 + 2)
            }
            if let push {
                let amount = Self.pushAmount(at: push.time)
                closeness -= 0.085 * amount
                let away = push.spot - pose.focus
                pose.focus += away * (0.14 * amount)
            }
            if let jolt {
                closeness += 0.012 * exp(-jolt * 9) * sin(jolt * 46)
            }
        }
        return sight(of: pose, closeness: closeness)
    }

    /// What is on screen once the camera has arrived and holds still.
    func settledSight(at pose: Pose) -> Sight { sight(of: pose, closeness: 1) }

    private func sight(of pose: Pose, closeness: Double) -> Sight {
        let distance = size.y / (2 * Sight.lens * stepSize) * pose.zoom * closeness
        let (sinTilt, cosTilt) = (sin(pose.tilt), cos(pose.tilt))
        let (sinYaw, cosYaw) = (sin(pose.yaw), cos(pose.yaw))
        let back = SIMD3(sinTilt * sinYaw, cosTilt, sinTilt * cosYaw)
        return Sight(
            position: SIMD3(pose.focus.x, 0, pose.focus.y) + back * distance,
            right: SIMD3(cosYaw, 0, -sinYaw),
            up: SIMD3(-cosTilt * sinYaw, sinTilt, -cosTilt * cosYaw),
            back: back,
            size: size)
    }

    /// In quickly, a held beat, and slowly out again.
    private static func pushAmount(at time: Double) -> Double {
        time < 0.5
            ? Easing.out(time / 0.32)
            : 1 - Easing.smooth((time - 0.5) / (pushDuration - 0.5))
    }

    private static let pushDuration = 1.7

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
        } else if orbits, !reducesMotion {
            pose.yaw += 0.07 * seconds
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
            self.push = time < Self.pushDuration ? (push.spot, time) : nil
        }
        if let jolt { self.jolt = jolt + seconds < 0.6 ? jolt + seconds : nil }
    }

    /// Jumps to the end of every movement.
    mutating func settle() {
        if let move { pose = move.to }
        move = nil
        glide = .zero
        push = nil
        jolt = nil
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
        pose.zoom = (pose.zoom / max(0.01, scale)).clamped(to: Self.zoomRange)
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
        orbits = false
        go(to: Pose(focus: focus, zoom: zoom ?? destination.zoom))
    }

    /// Shows all the spots clear of the interface, which covers `margin` at the top
    /// and at the bottom.
    mutating func frame(_ spots: [SIMD2<Double>], margin: Double) {
        orbits = false
        go(to: pose(framing: spots, margin: margin, bottom: margin, base: Pose()))
    }

    /// Circles slowly round the spots, low over the floor. They stay in the upper part
    /// of the screen, because the result covers the rest.
    mutating func orbit(_ spots: [SIMD2<Double>], margin: Double) {
        var base = destination
        base.tilt = reducesMotion ? Pose.playTilt : Pose.orbitTilt
        base.zoom = 0.8
        let bottom = max(margin, size.y * 0.5)
        go(to: pose(framing: spots, margin: min(margin, size.y * 0.2), bottom: bottom, base: base), duration: 2.4)
        orbits = true
    }

    /// Whether a spot is on screen and clear of the interface once the camera arrives.
    func isVisible(_ spot: SIMD2<Double>, margin: Double) -> Bool {
        let place = settledSight(at: destination).screen(spot)
        let height = max(stepSize, size.y / 2 - margin)
        return place.x >= 24 && place.x <= size.x - 24 && abs(place.y - size.y / 2) <= height
    }

    /// A short lean towards a spot, for closing a loop.
    mutating func lean(towards spot: SIMD2<Double>, after delay: Double = 0) {
        if !reducesMotion { push = (spot, -delay) }
    }

    /// A shudder, for something heavy.
    mutating func shake() {
        if !reducesMotion { jolt = 0 }
    }

    private mutating func go(to target: Pose, duration: Double = moveDuration) {
        glide = .zero
        var target = target
        target.zoom = target.zoom.clamped(to: Self.zoomRange)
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

    /// The closest pose that shows every spot, within the zoom range.
    private func pose(
        framing spots: [SIMD2<Double>], margin: Double, bottom: Double, base: Pose
    ) -> Pose {
        guard let first = spots.first else { return base }
        var low = first
        var high = first
        for spot in spots {
            low = pointwiseMin(low, spot)
            high = pointwiseMax(high, spot)
        }
        // A step of room all around, so stones aren't cut off.
        low -= 1
        high += 1
        let corners = [low, SIMD2(high.x, low.y), high, SIMD2(low.x, high.y)]
        let free = SIMD2(max(80, size.x - 24), max(120, size.y - margin - bottom))
        let middle = SIMD2(size.x / 2, margin + (size.y - margin - bottom) / 2)

        /// Centers the corners at a zoom, and says how much of the space they fill.
        func fit(_ zoom: Double) -> (pose: Pose, share: Double) {
            var pose = base
            pose.zoom = zoom
            pose.focus = (low + high) / 2
            var share = 1.0
            // Perspective makes the far side smaller, so centering takes a few rounds.
            for _ in 0..<6 {
                let sight = settledSight(at: pose)
                let places = corners.map { sight.screen($0) }
                let least = places.reduce(places[0]) { pointwiseMin($0, $1) }
                let most = places.reduce(places[0]) { pointwiseMax($0, $1) }
                share = ((most - least) / free).max()
                pose.focus += sight.floor(at: (least + most) / 2) - sight.floor(at: middle)
            }
            return (pose, share)
        }

        var near = max(base.zoom, Self.zoomRange.lowerBound)
        var far = Self.zoomRange.upperBound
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
