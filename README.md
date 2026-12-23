# Vigil and Brood

A strategy game for iPhone and iPad: close a ring of your fighters around the enemy to turn
them to stone. Play a friend on one device, the computer, or the nine Trials. Built with SwiftUI
and Metal.

- **SDK:** iOS 27 (needs Xcode 27 or later)
- **Minimum iOS:** 18.0
- **Devices:** iPhone 15 Pro, iPad with M1, iPad mini with A17 Pro, or later

## Run

1. Open `Dots.xcodeproj` in Xcode 27.
2. To run on a real device, pick your team under *Signing & Capabilities*.
3. Choose a simulator or device and press ⌘R.

Files added under `Dots/` join the app target automatically.

APIs newer than iOS 18 need an `if #available(iOS 27, *)` check.

The design is in `docs/DESIGN.md`, and the sources of models, textures and sounds are in
`docs/CREDITS.md`.
