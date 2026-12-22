# dots

An iOS game built with SwiftUI and SpriteKit.

- **SDK:** iOS 27 (needs Xcode 27 or later)
- **Minimum iOS:** 18.0
- **Devices:** iPhone and iPad

## Run

1. Open `Dots.xcodeproj` in Xcode 27.
2. To run on a real device, pick your team under *Signing & Capabilities*.
3. Choose a simulator or device and press ⌘R.

Files added under `Dots/` join the app target automatically.

APIs newer than iOS 18 need an `if #available(iOS 27, *)` check.
