# AGENTS.md

Instructions for coding agents working on **dots**, an iOS game.

## Stack

- iOS 27 SDK (Xcode 27 or later), minimum iOS **18.0**
- Swift 6 language mode; code is `@MainActor` by default (build setting)
- SwiftUI for app structure, menus and HUD; SpriteKit for gameplay
- iPhone (portrait) and iPad (all orientations)
- No third-party dependencies. Ask before adding one.

## Game

A two-player strategy game on math paper, for two people on one device or one
player against the computer (easy or hard). The grid is endless. Before a match,
players choose the score to win and who starts.

- Players take turns placing one dot in the middle of an empty square.
- Dots connect to all eight neighbors. A closed loop of a player's dots around
  at least one enemy dot captures everything inside. Loops close automatically.
- Score = enemy dots currently captured.
- Captured areas are out of play, and captured dots can't be part of a loop.
- An empty loop stays playable, but an enemy dot placed inside is captured
  unless it captures part of that loop first.
- Capturing an area frees your own dots held inside it.
- The first player to reach the chosen score wins.
- Tap to place, drag to move around, pinch to zoom.
- Each player brings up to 3 skills, chosen from the home or setup screen. The
  computer gets as many, picked by chance. A turn allows one skill, used before placing the dot; it doesn't use
  up the turn. Cooldowns count the owner's own turns with a placed
  dot, so the two dots of Double count once.
  - Clone (5): summons dots on the four corners around the player's last dot.
  - Devour (8): turns one free enemy dot into the player's.
  - Ghost Dot (15): a captured dot can form loops again but still counts as
    captured.
  - Double (10): places two dots this turn.
  - Bomb (12): clears a 3×3 box of all dots and walls.
  - Wall (7): closes an empty point to both players. Loops go around it.
  - Twist (10): turns a 3×3 box, dots and walls, a quarter turn clockwise. The box
    can't touch a captured area.
  - Bounty (12): one free enemy dot is worth 3 points once captured.
  - Suicide (8): removes one of the player's captured dots.
- Frenzy mode, for either opponent, gives each player 2 seconds per move. When time
  runs out the turn passes to the other player and cooldowns don't move on. The
  clock starts after the first dot, restarts after a skill, and stops while a menu
  is open or the app is in the background.
- A loop that loses a dot opens, and its prisoners go free. A captured area with
  no enemy dots left opens too.

## Layout

- `Dots/DotsApp.swift`: app entry point
- `Dots/ContentView.swift`: moves between home, setup, settings and the match
- `Dots/UI/`: theme, home, skills, setup, settings, rules and result screens
- `Dots/Audio/`: `Feedback.swift` (sounds, music, haptics, setting keys), WAV sounds
  and `music.m4a`
  - The music is a lossless loop, exactly 40 bars. Don't re-encode it as AAC or MP3,
    which add silence at the ends
  - The sounds are made with [earshot](https://github.com/Leonxlnx/earshot): paper,
    pencil and stamp for the board, marimba for good news, piano for bad news. Tonal
    ones are in D major or B minor, to fit the music. Placing a dot has four takes a player
- `Dots/Rules/`: rules, skills, computer player and capture outlines. Plain Swift only
- `Dots/Game/GameModel.swift`: one match; turns, the Frenzy clock and
  the computer's moves
- `Dots/Game/GameView.swift`: score, status, skill bar, and the view hosting the scene
- `Dots/Game/GameScene.swift`: draws the board, moves the camera, handles gestures
- `DotsTests/`: tests for the rules and the match screen
- `Dots/Assets.xcassets`: colors, images, app icon

`Dots/` and `DotsTests/` are synchronized folders: new files in them join their
target automatically. Don't edit `project.pbxproj` just to add, move or delete files.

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

Test (use a simulator listed by `xcrun simctl list devices available`):

```sh
xcodebuild -project Dots.xcodeproj -scheme Dots \
  -destination 'platform=iOS Simulator,name=<simulator>' test
```

GitHub Actions (`.github/workflows/build.yml`) builds and tests on Xcode 27 when
app code changes on `main` or a `claude/` branch. Pushing a `v*` tag also
publishes a GitHub release. macOS minutes are costly, so avoid needless pushes.

Claude Code cloud sessions can't push tags or create releases. Ask the user to
publish the release on GitHub; the workflow then attaches the builds.

Without a Mac (for example, in a Linux cloud session) the app can't be built
locally; use the Actions run. Never report a change as built or tested when it wasn't.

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
  The world is fixed at `GameScene.spacing` points per step and the camera moves
  over it. The board can hold hundreds of dots, so add nodes, don't rebuild them.
- Pause gameplay when the app leaves the foreground.

**Swift**
- Fix concurrency errors properly; don't silence them with
  `@unchecked Sendable` or `nonisolated(unsafe)`.
- Avoid force unwraps and `try!`.

**Design**
- Ink and red pen on math paper: use `Theme` colors, `Font.game`, `IconButton`
  and `ChunkyButtonStyle`. The app is always light.
- The logo is a black loop around a red dot. It is the app icon, and the "o" in
  the `Logo` image.

**Player experience**
- Make touch targets at least 44x44 pt.
- Don't rely on color alone to convey game state.
- Respect Reduce Motion, and give SwiftUI controls VoiceOver labels.

**Ask first** before changing the bundle ID, signing, deployment target or
supported devices, or adding ads, analytics, purchases or network access.
Never commit certificates, provisioning profiles or API keys.

## Before finishing

1. Build, fix any new warnings, and run the tests. Add tests for rule changes.
2. Run the change on an iPhone and an iPad simulator, including iOS 18 if that
   runtime is installed.
3. Report what you checked and what you couldn't.
4. Update this file if the layout, commands or rules changed.
