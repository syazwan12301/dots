import SpriteKit

/// Draws the board on math paper and reports which intersection was tapped.
final class GameScene: SKScene {
    var onPlace: ((Point) -> Void)?

    private var board = Board()
    private var acceptsMoves = true
    private let content = SKNode()
    private let preview = SKShapeNode()

    override init(size: CGSize) {
        super.init(size: size)
        // Match the view's size on every device; (0, 0) is the center.
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = .white
        preview.zPosition = 10
        preview.isHidden = true
        addChild(content)
        addChild(preview)
    }

    required init?(coder: NSCoder) {
        fatalError("GameScene is created in code")
    }

    func show(_ board: Board, acceptsMoves: Bool) {
        let isNewMove = board.lastMove != self.board.lastMove
        self.board = board
        self.acceptsMoves = acceptsMoves
        preview.isHidden = true
        redraw(animatingLastMove: isNewMove)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        // Also called while the scene is being created, before it has content.
        guard content.parent != nil else { return }
        redraw(animatingLastMove: false)
    }

    // MARK: - Touch

    // The dot is placed on release, so a finger can slide to the right spot.

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        updatePreview(touches)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        updatePreview(touches)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        preview.isHidden = true
        if let point = playablePoint(touches) { onPlace?(point) }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        preview.isHidden = true
    }

    private func updatePreview(_ touches: Set<UITouch>) {
        guard let point = playablePoint(touches) else {
            preview.isHidden = true
            return
        }
        let radius = spacing * 0.4
        preview.path = CGPath(
            ellipseIn: CGRect(x: -radius, y: -radius, width: radius * 2, height: radius * 2),
            transform: nil
        )
        preview.position = position(of: point)
        preview.strokeColor = color(of: board.current)
        preview.fillColor = color(of: board.current).withAlphaComponent(0.25)
        preview.lineWidth = 2
        preview.isHidden = false
    }

    private func playablePoint(_ touches: Set<UITouch>) -> Point? {
        guard acceptsMoves, let touch = touches.first else { return nil }
        let point = point(nearest: touch.location(in: self))
        return board.isLegal(point) ? point : nil
    }

    func point(nearest location: CGPoint) -> Point {
        Point(
            column: Int((location.x / spacing + CGFloat(board.columns - 1) / 2).rounded()),
            row: Int((CGFloat(board.rows - 1) / 2 - location.y / spacing).rounded())
        )
    }

    // MARK: - Drawing

    private var spacing: CGFloat {
        max(1, min(size.width / CGFloat(board.columns), size.height / CGFloat(board.rows)))
    }

    func position(of point: Point) -> CGPoint {
        CGPoint(
            x: (CGFloat(point.column) - CGFloat(board.columns - 1) / 2) * spacing,
            y: (CGFloat(board.rows - 1) / 2 - CGFloat(point.row)) * spacing
        )
    }

    private func color(of player: Player) -> UIColor {
        player == .black ? .black : UIColor(red: 0.93, green: 0.2, blue: 0.14, alpha: 1)
    }

    private func redraw(animatingLastMove: Bool) {
        content.removeAllChildren()
        drawGrid()
        for capture in board.captures { draw(capture) }
        for point in board.points {
            guard let player = board.dot(at: point) else { continue }
            let node = dotNode(for: player, isLastMove: point == board.lastMove)
            node.position = position(of: point)
            node.alpha = board.isCaptured(point) ? 0.35 : 1
            content.addChild(node)

            if animatingLastMove, point == board.lastMove, !UIAccessibility.isReduceMotionEnabled {
                node.setScale(0.2)
                node.run(.scale(to: 1, duration: 0.15))
            }
        }
    }

    private func drawGrid() {
        let halfWidth = CGFloat(board.columns) * spacing / 2
        let halfHeight = CGFloat(board.rows) * spacing / 2
        let path = CGMutablePath()
        for column in 0..<board.columns {
            let x = position(of: Point(column: column, row: 0)).x
            path.move(to: CGPoint(x: x, y: -halfHeight))
            path.addLine(to: CGPoint(x: x, y: halfHeight))
        }
        for row in 0..<board.rows {
            let y = position(of: Point(column: 0, row: row)).y
            path.move(to: CGPoint(x: -halfWidth, y: y))
            path.addLine(to: CGPoint(x: halfWidth, y: y))
        }
        let grid = SKShapeNode(path: path)
        grid.strokeColor = UIColor(white: 0.8, alpha: 1)
        grid.lineWidth = 2
        content.addChild(grid)
    }

    private func draw(_ capture: Capture) {
        let outline = CaptureOutline(capture)

        let fillPath = CGMutablePath()
        for piece in outline.pieces {
            fillPath.addLines(between: piece.map { position(of: $0) })
            fillPath.closeSubpath()
        }
        let fill = SKShapeNode(path: fillPath)
        fill.fillColor = color(of: capture.player).withAlphaComponent(0.12)
        fill.strokeColor = .clear
        fill.zPosition = 1
        content.addChild(fill)

        let linePath = CGMutablePath()
        for line in outline.lines {
            linePath.move(to: position(of: line.start))
            linePath.addLine(to: position(of: line.end))
        }
        let loop = SKShapeNode(path: linePath)
        loop.strokeColor = color(of: capture.player)
        loop.lineWidth = max(3, spacing * 0.09)
        loop.lineCap = .round
        loop.zPosition = 2
        content.addChild(loop)
    }

    /// Black dots are solid and red dots are rings, so color isn't the only cue.
    private func dotNode(for player: Player, isLastMove: Bool) -> SKNode {
        let radius = spacing * 0.2
        let dot = SKShapeNode(circleOfRadius: radius)
        dot.fillColor = player == .black ? color(of: player) : .white
        dot.strokeColor = color(of: player)
        dot.lineWidth = max(3, spacing * 0.1)
        dot.zPosition = 3
        if isLastMove {
            let halo = SKShapeNode(circleOfRadius: radius * 1.8)
            halo.fillColor = .clear
            halo.strokeColor = color(of: player).withAlphaComponent(0.4)
            halo.lineWidth = 2
            dot.addChild(halo)
        }
        return dot
    }
}
