# AGENTS.md

Instructions for coding agents working on **dots**, an iOS game.

## Stack

- iOS 27 SDK (Xcode 27 or later), minimum iOS **18.0**
- Swift 6 language mode; code is `@MainActor` by default (build setting)
- SwiftUI for app structure, menus and HUD; SpriteKit for gameplay
- iPhone (portrait) and iPad (all orientations)
- No third-party dependencies. Ask before adding one.

## Layout

- `Dots/DotsApp.swift`: app entry point
- `Dots/Game/GameView.swift`: SwiftUI view that hosts the scene
- `Dots/Game/GameScene.swift`: SpriteKit scene, currently a placeholder
- `Dots/Assets.xcassets`: colors, images, app icon

`Dots/` is a synchronized folder: new files in it join the app target
automatically. Don't edit `project.pbxproj` just to add, move or delete files.

## Build

Needs a Mac with Xcode 27. Check with `xcodebuild -version`.

```sh
xcodebuild -project Dots.xcodeproj -scheme Dots \
  -destination 'generic/platform=iOS Simulator' \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO build
```

Run on a booted simulator:

```sh
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/Dots.app
xcrun simctl launch booted com.syazwan12301.dots
```

There is no test target yet.

Without a Mac (for example, in a Linux cloud session) the app can't be built.
Say so plainly; never report a change as built or tested when it wasn't.

## Rules

**Compatibility**
- Don't raise the deployment target. Wrap any API newer than iOS 18 in
  `if #available(iOS 27, *)` (use the version that introduced it), with a
  fallback that works on iOS 18.
- If unsure when an API was introduced, check Apple's documentation.

**Gameplay code**
- Keep rules, scoring and level data in plain Swift types that don't import
  SpriteKit. Scenes draw state and forward input.
- In `update(_:)`, scale movement by elapsed time, never by frame count:
  displays run at 60 or 120 Hz. Clamp the elapsed time after a pause.
- Avoid creating nodes, textures or other objects every frame. Reuse them.
- Lay out from the scene's size and the safe area, never fixed screen sizes.
  The scene uses `.resizeFill` with (0, 0) at the center; handle size changes
  in `didChangeSize(_:)`.
- Pause gameplay when the app leaves the foreground.

**Swift**
- Fix concurrency errors properly; don't silence them with
  `@unchecked Sendable` or `nonisolated(unsafe)`.
- Avoid force unwraps and `try!`.

**Player experience**
- Make touch targets at least 44x44 pt.
- Don't rely on color alone to convey game state.
- Respect Reduce Motion, and give SwiftUI controls VoiceOver labels.

**Ask first** before changing the bundle ID, signing, deployment target or
supported devices, or adding ads, analytics, purchases or network access.
Never commit certificates, provisioning profiles or API keys.

## Before finishing

1. Build, and fix any new warnings.
2. Run the change on an iPhone and an iPad simulator, including iOS 18 if that
   runtime is installed.
3. Report what you checked and what you couldn't.
4. Update this file if the layout, commands or rules changed.
