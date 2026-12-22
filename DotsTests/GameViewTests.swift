#if canImport(UIKit)
import SwiftUI
import Testing
import UIKit
@testable import Dots

struct GameViewTests {
    @Test(arguments: [CGSize(width: 361, height: 600), CGSize(width: 1100, height: 600)])
    func touchesMapToTheNearestIntersection(size: CGSize) {
        let scene = GameScene(size: size)
        for point in Board().points {
            var location = scene.position(of: point)
            #expect(scene.point(nearest: location) == point)
            location.x += 10
            location.y -= 10
            #expect(scene.point(nearest: location) == point)
        }
    }

    /// Shows a real match on screen. Set SNAPSHOT_DIR to save what it looks like.
    @Test func matchScreenShowsACapture() async throws {
        let model = GameModel(opponent: .friend)
        let moves = [(4, 3), (4, 4), (3, 4), (3, 5), (5, 4), (5, 5), (4, 5), (4, 6)]
        for (column, row) in moves { model.place(at: Point(column: column, row: row)) }
        #expect(model.board.score(for: .black) == 1)

        let windowScene = try #require(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: windowScene)
        window.rootViewController = UIHostingController(rootView: GameView(model: model) {})
        window.makeKeyAndVisible()
        try await Task.sleep(for: .seconds(2))

        let image = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            _ = window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        #expect(image.size == window.bounds.size)
        if let directory = ProcessInfo.processInfo.environment["SNAPSHOT_DIR"] {
            try image.pngData()?.write(to: URL(filePath: directory).appending(path: "match.png"))
        }
    }
}
#endif
