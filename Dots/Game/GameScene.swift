import SpriteKit

/// Draws the endless board and reports which intersection was tapped.
///
/// The camera moves over a fixed world where intersections are `spacing` apart.
/// Tap to place a dot, drag to move around, pinch to zoom.
final class GameScene: SKScene, UIGestureRecognizerDelegate {
    var onPlace: ((Point) -> Void)?
    /// Space the score and the controls take up at the top and bottom.
    var controlsHeight: CGFloat = 190
    /// Called instead of `onPlace` while there are targets to pick from.
    var onTarget: ((Point) -> Void)?

    static let spacing: CGFloat = 48
    /// World points per screen point. Dots stay big enough to tap when zoomed out.
    static let zoomRange: ClosedRange<CGFloat> = 0.6...1.8

    private var board = Board()
    private var acceptsMoves = true
    private var targets: Set<Point> = []

    private let cameraNode = SKCameraNode()
    private let grid = SKShapeNode()
    private let captureLayer = SKNode()
    private let dotLayer = SKNode()
    private let targetLayer = SKNode()
    private let halo = SKShapeNode(circleOfRadius: GameScene.spacing * 0.36)
    private var dotNodes: [Point: SKSpriteNode] = [:]
    private var ghostRings: [Point: SKShapeNode] = [:]
    private var bountyBadges: [Point: SKNode] = [:]
    private var wallNodes: [Point: SKNode] = [:]
    private var gridExtent: CGSize = .zero
    private var gestures: [UIGestureRecognizer] = []
    private var zoomAtPinchStart: CGFloat = 1

    private lazy var dotTextures: [Player: SKTexture] = [
        .black: Self.dotTexture(for: .black), .red: Self.dotTexture(for: .red),
    ]

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = UIColor(Theme.paper)

        grid.strokeColor = UIColor(Theme.gridLine)
        grid.lineWidth = 1.5
        captureLayer.zPosition = 1
        halo.zPosition = 2
        halo.fillColor = .clear
        halo.lineWidth = 3
        halo.isHidden = true
        dotLayer.zPosition = 3
        targetLayer.zPosition = 4
        for node in [cameraNode, grid, captureLayer, halo, dotLayer, targetLayer] { addChild(node) }
        camera = cameraNode
    }

    required init?(coder: NSCoder) {
        fatalError("GameScene is created in code")
    }

    // MARK: - Coordinates

    func position(of point: Point) -> CGPoint {
        CGPoint(x: CGFloat(point.column) * Self.spacing, y: -CGFloat(point.row) * Self.spacing)
    }

    func point(nearest location: CGPoint) -> Point {
        Point(
            column: Int((location.x / Self.spacing).rounded()),
            row: Int((-location.y / Self.spacing).rounded())
        )
    }

    // MARK: - Showing the board

    func show(_ board: Board, acceptsMoves: Bool) {
        let old = self.board
        self.board = board
        self.acceptsMoves = acceptsMoves

        let isNewMatch = board.lastMove == nil && old.lastMove != nil
        if isNewMatch {
            dotLayer.removeAllChildren()
            dotNodes = [:]
            ghostRings = [:]
            bountyBadges = [:]
            wallNodes = [:]
            moveCamera(to: .zero, zoom: 1)
        }
        for (point, node) in dotNodes where board.dot(at: point) == nil {
            dotNodes[point] = nil
            discard(node)
        }
        for (point, player) in board.dots {
            let node = dotNodes[point] ?? addDot(at: point, for: player, animated: !old.dots.isEmpty || board.dots.count == 1)
            if let before = old.dot(at: point), before != player {
                node.texture = dotTextures[player]
                pop(node)
            }
            let isGhost = board.ghosts.contains(point)
            node.alpha = isGhost ? 0.75 : board.isCaptured(point) ? 0.4 : 1
            if isGhost, ghostRings[point] == nil {
                addGhostRing(at: point, for: player)
            }
        }
        for (point, ring) in ghostRings where !board.ghosts.contains(point) {
            ghostRings[point] = nil
            ring.removeFromParent()
        }
        update(&bountyBadges, for: board.bounties, make: Self.bountyBadge)
        update(&wallNodes, for: board.walls, make: Self.wall)
        if board.captures != old.captures {
            captureLayer.removeAllChildren()
            for capture in board.captures { draw(capture) }
        }

        halo.isHidden = board.lastMove.flatMap(board.dot) == nil
        if let lastMove = board.lastMove, let player = board.dot(at: lastMove) {
            halo.position = position(of: lastMove)
            halo.strokeColor = UIColor(Theme.color(for: player)).withAlphaComponent(0.4)
            if board.isFinished {
                // Lift the winning move clear of the result card.
                let zoom = cameraNode.xScale
                let spot = position(of: lastMove)
                moveCamera(to: CGPoint(x: spot.x, y: spot.y - 85 * zoom), zoom: zoom)
            } else if board.lastMove != old.lastMove {
                reveal([lastMove])
            }
        }
        if !isNewMatch, !board.isFinished,
           board.lastMove == old.lastMove || board.dots.count <= old.dots.count {
            // A skill can change things that are out of view.
            let changed = Set(old.dots.keys).union(board.dots.keys).filter { old.dot(at: $0) != board.dot(at: $0) }
            reveal(Array(
                changed
                    .union(board.ghosts.subtracting(old.ghosts))
                    .union(board.bounties.subtracting(old.bounties))
                    .union(board.walls.subtracting(old.walls))))
        }
    }

    /// Adds and removes markers so there is one for each point.
    private func update(_ nodes: inout [Point: SKNode], for points: Set<Point>, make: () -> SKNode) {
        for (point, node) in nodes where !points.contains(point) {
            nodes[point] = nil
            discard(node)
        }
        for point in points where nodes[point] == nil {
            let node = make()
            node.position = position(of: point)
            dotLayer.addChild(node)
            nodes[point] = node
            pop(node)
        }
    }

    private func discard(_ node: SKNode) {
        node.removeAllActions()
        guard !UIAccessibility.isReduceMotionEnabled else { return node.removeFromParent() }
        node.run(.sequence([
            .group([.scale(to: 0.1, duration: 0.2), .fadeOut(withDuration: 0.2)]), .removeFromParent(),
        ]))
    }

    /// A small "3" in the corner of a dot with a bounty.
    private static func bountyBadge() -> SKNode {
        let node = SKNode()
        node.zPosition = 2
        let circle = SKShapeNode(circleOfRadius: spacing * 0.17)
        circle.position = CGPoint(x: spacing * 0.24, y: spacing * 0.24)
        circle.fillColor = UIColor(Theme.highlighter)
        circle.strokeColor = UIColor(Theme.ink)
        circle.lineWidth = 2
        let label = SKLabelNode(text: "\(Board.bountyValue)")
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = spacing * 0.25
        label.fontColor = UIColor(Theme.ink)
        label.verticalAlignmentMode = .center
        label.zPosition = 1
        circle.addChild(label)
        node.addChild(circle)
        return node
    }

    /// A shaded block with a cross, unlike either player's dots.
    private static func wall() -> SKNode {
        let side = spacing * 0.56
        let block = SKShapeNode(
            rect: CGRect(x: -side / 2, y: -side / 2, width: side, height: side), cornerRadius: 5)
        block.fillColor = UIColor(Theme.gridLine)
        block.strokeColor = UIColor(Theme.ink)
        block.lineWidth = 2.5
        let cross = CGMutablePath()
        let arm = side * 0.24
        cross.move(to: CGPoint(x: -arm, y: -arm))
        cross.addLine(to: CGPoint(x: arm, y: arm))
        cross.move(to: CGPoint(x: -arm, y: arm))
        cross.addLine(to: CGPoint(x: arm, y: -arm))
        let mark = SKShapeNode(path: cross)
        mark.strokeColor = UIColor(Theme.ink)
        mark.lineWidth = 3
        mark.lineCap = .round
        mark.zPosition = 1
        block.addChild(mark)
        return block
    }

    /// Outlines the 3×3 box a skill is changing. Call before `show(_:acceptsMoves:)`,
    /// so that turning dots slide to their new places.
    func showBox(around center: Point, turning: Bool) {
        let side = Self.spacing * 2.9
        let box = SKShapeNode(
            rect: CGRect(x: -side / 2, y: -side / 2, width: side, height: side), cornerRadius: 14)
        box.position = position(of: center)
        box.fillColor = UIColor(turning ? Theme.highlighter : Theme.red).withAlphaComponent(0.3)
        box.strokeColor = UIColor(Theme.ink)
        box.lineWidth = 3
        box.zPosition = 5
        addChild(box)
        box.run(.sequence([.wait(forDuration: 0.25), .fadeOut(withDuration: 0.35), .removeFromParent()]))

        guard turning else { return }
        turn(&dotNodes, around: center)
        turn(&bountyBadges, around: center)
        turn(&wallNodes, around: center)
    }

    private func turn<Node: SKNode>(_ nodes: inout [Point: Node], around center: Point) {
        let turning = center.ring.compactMap { point in nodes.removeValue(forKey: point).map { (point, $0) } }
        for (point, node) in turning {
            let end = point.turned(around: center)
            nodes[end] = node
            if UIAccessibility.isReduceMotionEnabled {
                node.position = position(of: end)
            } else {
                node.run(.move(to: position(of: end), duration: 0.25))
            }
        }
    }

    /// Marks the points a skill can act on. Tapping one calls `onTarget`.
    /// Small marks suit skills with many targets.
    func showTargets(_ targets: Set<Point>, small: Bool = false) {
        guard targets != self.targets else { return }
        self.targets = targets
        targetLayer.removeAllChildren()
        // One node for all of them: there can be hundreds.
        let radius = Self.spacing * (small ? 0.13 : 0.42)
        let path = CGMutablePath()
        for point in targets {
            let center = position(of: point)
            path.addEllipse(in: CGRect(
                x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
        }
        let marks = SKShapeNode(path: path)
        marks.fillColor = UIColor(Theme.highlighter).withAlphaComponent(small ? 1 : 0.35)
        marks.strokeColor = UIColor(Theme.ink)
        marks.lineWidth = small ? 2 : 3
        targetLayer.addChild(marks)
        if !UIAccessibility.isReduceMotionEnabled {
            targetLayer.run(
                .repeatForever(.sequence([
                    .fadeAlpha(to: 0.5, duration: 0.5), .fadeAlpha(to: 1, duration: 0.5),
                ])), withKey: "pulse")
        }
        if !targets.isEmpty, !targets.contains(where: isVisible) { showAllDots() }
    }

    /// Centers the match and zooms so every dot fits, as far as zooming allows.
    func showAllDots() {
        guard let bounds = board.bounds else { return moveCamera(to: .zero, zoom: 1) }
        let first = position(of: Point(column: bounds.columns.lowerBound, row: bounds.rows.lowerBound))
        let last = position(of: Point(column: bounds.columns.upperBound, row: bounds.rows.upperBound))
        let width = last.x - first.x + Self.spacing * 2
        let height = first.y - last.y + Self.spacing * 2
        // Leave room for the score above and the controls below.
        let zoom = max(1, width / max(1, size.width), height / max(1, size.height - controlsHeight * 2))
        moveCamera(to: CGPoint(x: (first.x + last.x) / 2, y: (first.y + last.y) / 2), zoom: zoom)
    }

    /// Scrolls to the middle of the points if any is out of view.
    private func reveal(_ points: [Point]) {
        guard !points.allSatisfy(isVisible) else { return }
        let spots = points.map(position(of:))
        let center = CGPoint(
            x: spots.map(\.x).reduce(0, +) / CGFloat(spots.count),
            y: spots.map(\.y).reduce(0, +) / CGFloat(spots.count))
        moveCamera(to: center, zoom: cameraNode.xScale)
    }

    /// Whether a point is on screen and clear of the score and the controls.
    private func isVisible(_ point: Point) -> Bool {
        let offset = position(of: point) - cameraNode.position
        let zoom = cameraNode.xScale
        return abs(offset.x) <= (size.width / 2 - 24) * zoom
            && abs(offset.y) <= max(Self.spacing, (size.height / 2 - controlsHeight) * zoom)
    }

    private func moveCamera(to position: CGPoint, zoom: CGFloat) {
        let zoom = zoom.clamped(to: Self.zoomRange)
        cameraNode.removeAllActions()
        if view == nil || UIAccessibility.isReduceMotionEnabled {
            cameraNode.position = position
            cameraNode.setScale(zoom)
            updateGrid()
            return
        }
        let move = SKAction.group([.move(to: position, duration: 0.3), .scale(to: zoom, duration: 0.3)])
        move.timingMode = .easeInEaseOut
        cameraNode.run(move)
    }

    // MARK: - Drawing

    override func update(_ currentTime: TimeInterval) {
        updateGrid()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        // Also called while the scene is being created, before it has content.
        if grid.parent != nil { updateGrid() }
    }

    /// Keeps one screenful of grid lines under the camera, moving them in whole
    /// steps so the paper looks endless.
    private func updateGrid() {
        let spacing = Self.spacing
        let zoom = cameraNode.xScale
        let needed = CGSize(
            width: (size.width * zoom / spacing / 2).rounded(.up) + 1,
            height: (size.height * zoom / spacing / 2).rounded(.up) + 1
        )
        if needed != gridExtent {
            gridExtent = needed
            let right = needed.width * spacing
            let top = needed.height * spacing
            let path = CGMutablePath()
            for x in stride(from: -right, through: right, by: spacing) {
                path.move(to: CGPoint(x: x, y: -top))
                path.addLine(to: CGPoint(x: x, y: top))
            }
            for y in stride(from: -top, through: top, by: spacing) {
                path.move(to: CGPoint(x: -right, y: y))
                path.addLine(to: CGPoint(x: right, y: y))
            }
            grid.path = path
        }
        let center = position(of: point(nearest: cameraNode.position))
        if grid.position != center { grid.position = center }
    }

    private func addDot(at point: Point, for player: Player, animated: Bool) -> SKSpriteNode {
        let node = SKSpriteNode(texture: dotTextures[player])
        node.size = CGSize(width: Self.spacing * 0.5, height: Self.spacing * 0.5)
        node.position = position(of: point)
        dotLayer.addChild(node)
        dotNodes[point] = node
        if animated { pop(node) }
        return node
    }

    private func pop(_ node: SKNode) {
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        node.setScale(0.2)
        node.run(.sequence([.scale(to: 1.15, duration: 0.1), .scale(to: 1, duration: 0.08)]))
    }

    /// A dashed ring marks a captured dot that can still form loops.
    private func addGhostRing(at point: Point, for player: Player) {
        let circle = CGPath(
            ellipseIn: CGRect(
                x: -Self.spacing * 0.36, y: -Self.spacing * 0.36,
                width: Self.spacing * 0.72, height: Self.spacing * 0.72),
            transform: nil)
        let ring = SKShapeNode(path: circle.copy(dashingWithPhase: 0, lengths: [6, 5]))
        ring.strokeColor = UIColor(Theme.color(for: player))
        ring.lineWidth = 3
        ring.position = position(of: point)
        dotLayer.addChild(ring)
        ghostRings[point] = ring
        if !UIAccessibility.isReduceMotionEnabled {
            ring.run(.repeatForever(.rotate(byAngle: -.pi * 2, duration: 8)))
        }
    }

    /// Black dots are solid and red dots are rings, so color isn't the only cue.
    private static func dotTexture(for player: Player) -> SKTexture {
        let side: CGFloat = 120
        let image = UIGraphicsImageRenderer(size: CGSize(width: side, height: side)).image { context in
            let color = UIColor(Theme.color(for: player)).cgColor
            let line = side * 0.24
            let circle = CGRect(x: 0, y: 0, width: side, height: side)
                .insetBy(dx: line / 2 + 1, dy: line / 2 + 1)
            context.cgContext.setFillColor(player == .black ? color : UIColor.white.cgColor)
            context.cgContext.setStrokeColor(color)
            context.cgContext.setLineWidth(line)
            context.cgContext.addEllipse(in: circle)
            context.cgContext.drawPath(using: .fillStroke)
        }
        return SKTexture(image: image)
    }

    private func draw(_ capture: Capture) {
        let outline = CaptureOutline(capture)
        let color = UIColor(Theme.color(for: capture.player))

        let fillPath = CGMutablePath()
        for piece in outline.pieces {
            fillPath.addLines(between: piece.map { position(of: $0) })
            fillPath.closeSubpath()
        }
        let fill = SKShapeNode(path: fillPath)
        fill.fillColor = color.withAlphaComponent(0.14)
        fill.strokeColor = .clear
        captureLayer.addChild(fill)

        let linePath = CGMutablePath()
        for line in outline.lines {
            linePath.move(to: position(of: line.start))
            linePath.addLine(to: position(of: line.end))
        }
        let loop = SKShapeNode(path: linePath)
        loop.strokeColor = color
        loop.lineWidth = 6
        loop.lineCap = .round
        loop.zPosition = 1
        captureLayer.addChild(loop)
    }

    // MARK: - Gestures

    override func didMove(to view: SKView) {
        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan))
        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch))
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap))
        gestures = [pan, pinch, tap]
        for gesture in gestures {
            gesture.delegate = self
            view.addGestureRecognizer(gesture)
        }
        updateGrid()
    }

    override func willMove(from view: SKView) {
        for gesture in gestures { view.removeGestureRecognizer(gesture) }
        gestures = []
    }

    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        // Dragging and pinching work together; a tap never counts as either.
        !(gestureRecognizer is UITapGestureRecognizer) && !(other is UITapGestureRecognizer)
    }

    @objc private func handleTap(_ gesture: UITapGestureRecognizer) {
        guard acceptsMoves else { return }
        let point = point(nearest: convertPoint(fromView: gesture.location(in: gesture.view)))
        if !targets.isEmpty {
            if targets.contains(point) { onTarget?(point) }
        } else if board.isLegal(point) {
            onPlace?(point)
        }
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        let zoom = cameraNode.xScale
        switch gesture.state {
        case .began, .changed:
            cameraNode.removeAllActions()
            let move = gesture.translation(in: gesture.view)
            cameraNode.position.x -= move.x * zoom
            cameraNode.position.y += move.y * zoom
            gesture.setTranslation(.zero, in: gesture.view)
        case .ended where !UIAccessibility.isReduceMotionEnabled:
            // Glide a little after a flick.
            let velocity = gesture.velocity(in: gesture.view)
            let glide = SKAction.moveBy(
                x: -velocity.x * 0.15 * zoom, y: velocity.y * 0.15 * zoom, duration: 0.45)
            glide.timingMode = .easeOut
            cameraNode.run(glide)
        default:
            break
        }
    }

    @objc private func handlePinch(_ gesture: UIPinchGestureRecognizer) {
        switch gesture.state {
        case .began:
            cameraNode.removeAllActions()
            zoomAtPinchStart = cameraNode.xScale
        case .changed:
            // Keep the spot between the fingers in place.
            let fingers = gesture.location(in: gesture.view)
            let before = convertPoint(fromView: fingers)
            let zoom = (zoomAtPinchStart / max(0.01, gesture.scale)).clamped(to: Self.zoomRange)
            let ratio = zoom / cameraNode.xScale
            cameraNode.position.x = before.x + (cameraNode.position.x - before.x) * ratio
            cameraNode.position.y = before.y + (cameraNode.position.y - before.y) * ratio
            cameraNode.setScale(zoom)
        default:
            break
        }
    }
}

private func - (a: CGPoint, b: CGPoint) -> CGPoint {
    CGPoint(x: a.x - b.x, y: a.y - b.y)
}

private extension CGFloat {
    func clamped(to range: ClosedRange<CGFloat>) -> CGFloat {
        Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}
