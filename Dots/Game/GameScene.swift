import SpriteKit

/// Placeholder scene: a dot that moves to wherever you tap.
final class GameScene: SKScene {
    private let dot = SKShapeNode(circleOfRadius: 40)

    override func didMove(to view: SKView) {
        // Match the view's size on every device; (0, 0) is the center.
        scaleMode = .resizeFill
        anchorPoint = CGPoint(x: 0.5, y: 0.5)
        backgroundColor = .black

        // SwiftUI can present the same scene again, so only add the dot once.
        guard dot.parent == nil else { return }
        dot.fillColor = .systemTeal
        dot.strokeColor = .clear
        addChild(dot)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let move = SKAction.move(to: touch.location(in: self), duration: 0.2)
        move.timingMode = .easeOut
        dot.run(move, withKey: "move")
    }
}
