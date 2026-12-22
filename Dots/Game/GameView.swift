import SpriteKit
import SwiftUI

/// Hosts the SpriteKit scene. Menus and HUD can be layered on top in SwiftUI.
struct GameView: View {
    @State private var scene = GameScene()

    var body: some View {
        SpriteView(scene: scene)
            .ignoresSafeArea()
            .statusBarHidden()
    }
}

#Preview {
    GameView()
}
