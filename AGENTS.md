# AGENTS.md

Instructions for coding agents working on **Vigil and Brood**, an iOS game. The project, target
and bundle ID are still called Dots.

## Stack

- iOS 27 SDK (Xcode 27 or later), minimum iOS **18.0**
- Swift 6 language mode; code is `@MainActor` by default (build setting)
- SwiftUI for app structure, menus and HUD; our own Metal renderer for the battlefield
- iPhone 15 Pro, iPad with M1, iPad mini with A17 Pro, or later: `Config/Info.plist` requires
  `metal` and `iphone-performance-gaming-tier`
- iPhone (portrait) and iPad (all orientations)
- No third-party dependencies. Ask before adding one.

## Game

A strategy game of an army, the Vigil, against monsters, the Brood, on stone battlefields over
an abyss. The main mode is **The Night**: nine battles from dusk to dawn against the computer. In
a Duel, two people play on one device or one plays the computer (easy, hard or master). In Lords,
one player faces the nine lords of the Brood again, each with its own skill, oath and field.

In code a fighter is a dot, a ring is a loop, the Vigil is `Player.black`, the Brood is
`Player.red`, and the Lords are `Trial`s. The rules below use the code's words. On screen, say
fighter, ring, square and edge, never dot, loop, stone (for a fighter) or crossing.

- Players take turns placing one dot in the middle of an empty square.
- Seven fields of at most 7×10 squares (`Field.swift`), some with pits. Nobody stands beyond the
  edge, in a pit or on a square of the fallen. The whole field always fits the screen.
- Dots connect to all eight neighbors. A closed loop of a player's dots around at least one enemy
  dot captures everything inside. Loops close automatically.
- A loop may lean on the edge, but its area can't reach two opposite sides. A loop goes around a pit.
- Two fallen soldiers stand on every field. No skill touches them. A loop around one holds him for
  2 points, even without an enemy inside.
- Score = enemy dots currently captured, plus the fallen held.
- Captured areas are out of play, and captured dots can't be part of a loop.
- An empty loop stays playable, but an enemy dot placed inside is captured
  unless it captures part of that loop first.
- Capturing an area frees your own dots held inside it.
- The first to the target wins (3, 5 or 7). If no square is left, the higher score does; on a tie,
  whoever moved second. There are no draws.
- Touch and slide to aim, lift to place, slide off the field to cancel. Pinch to zoom.
- Each player brings up to 3 skills. A turn allows one, used before placing the dot; it doesn't use
  up the turn and can be taken back until then, except in Frenzy. Cooldowns count the owner's own
  turns with a placed dot, so the two dots of Double count once. They start half cooled, and two turns
  less for whoever moves second; a lord's own skill starts ready. No skill comes before the first dot.
  - Clone (9): summons dots on the four corners around the player's last dot.
  - Devour (13): turns one free enemy dot into the player's.
  - Ghost (6): the player's captured dots in one area can form loops again but still count as
    captured.
  - Double (7): places two dots this turn.
  - Bomb (14): clears a 3×3 box of all dots and walls.
  - Wall (5): closes an empty point to both players. Loops go around it.
  - Twist (12): turns a 3×3 box, dots and walls, a quarter turn clockwise. The box must lie on the
    field and can't touch a captured area.
  - Bounty (6): one free enemy dot is worth 3 points once captured.
  - Suicide (8): removes one of the player's captured dots and the enemy dots on its four sides.
- Frenzy gives each player 2 seconds per move. When time
  runs out the turn passes to the other player and cooldowns don't move on. The
  clock starts after the first dot, once the camera has come down to the board. It
  restarts after a skill, and stops while a menu is open or the app is in the background.
- A loop that loses a dot opens, and its prisoners go free. A captured area with
  no enemy dots and no fallen left opens too.

The Night (`NightRun.swift`):

- Three watches of two roads and a lord. The player picks each road, and after a win one of three
  gifts: a skill, or an oath (`Oath.swift`, 13 rule changes held per player on the `Board`).
- A lost battle costs one of three banners, and a lord must be fought again. Without banners the
  night is lost. Winning while holding both fallen raises a banner again.
- Cooldowns carry over between battles. One undo a battle. Saved after every move.
- Five levels; each night won opens the next. A hard computer in the player's place wins about 53, 33, 21, 10
  and 2% of them: measure again after changing a rule, a skill or a lord. Once all nine lords have fallen in nights, the giant
  (`Board.colossus`, 3×3 squares) comes after the ninth battle. Only a loop around all of him beats
  him. **He is a surprise: never mention him in menus, How to play or store text.**

## Layout

- `Dots/DotsApp.swift`: app entry point
- `Dots/ContentView.swift`: moves between home, the Night, Duel, Lords, settings and the match
- `Dots/UI/`: theme, crests, skill sigils, home, the Night, Lords, skills, Duel's setup, settings, rules
  and result screens
  - Motion is timed in plain numbers: `Beat.swift` for a match, `MenuBeat.swift` for the menus. The views that
    perform it are in `Performance.swift` and `MenuMotion.swift`. Change a timing there, not in a view
  - `NightFlow` turns the answers given on `NightView` (dusk, the road, gifts, dawn) into moves of a `NightRun` and
    saves them. `ContentView` only starts its battles
- `Dots/Rules/`: rules, skills, trials, saved matches and the computer player. Plain Swift
  only. If a rule change makes old moves play out differently, raise `MatchRecord.version`
  - `SearchBoard` must follow every rule of `Board`; `MasterTests` compares them. `Foresight.swift` holds the hints
    that the picture, the HUD and VoiceOver share. `Board(field: nil)` is endless, only for tests of the old rules
- `Dots/Game/`: `GameModel.swift` (one match: turns, clock, undo, the computer's moves),
  `GameView.swift` and the HUD, `SavedMatch.swift`, and First Light, the first match (`FirstMatch*`)
- `Dots/Render/`: the battlefield. `BoardStage` turns the board into things to draw and
  `BoardCamera` looks at them, both without Metal; `BoardRenderer` draws; `BoardView` hosts it and
  handles gestures. `WorldCore.h` holds all shading and must stay valid as both Metal and
  GLSL ES 3.00
  - `BoardMaps.swift` holds what the shaders know of the ground, `SetPieces.swift` what stands around each field,
    `FallingGround.swift` the ground that breaks away, and `RoadScene.swift` the map of the Night, from which
    `BoardStage.dive(to:)` falls into the match without a cut
  - Every square has to be easy to hit on every device: `BoardStageTests` checks each one on each field, and
    `DotsUITests` with real touches. Run both after any change to the camera, the insets or what lies over the board
  - `Effect*.swift` read and play the effects of `Dots/Effects/`; `FxCore.h` draws them. The match only
    says what happened: `BoardStage.use` for a skill, then `show`. What shows of a skill waits for its blow at
    `BoardTiming.cast`, 0.40 s after the tap. Rules, input, clocks and the computer never wait
  - `FlashLimit.swift` keeps a match to three flashes in any second. Light that isn't an effect, such as lightning,
    asks `EffectPlayer.reserve` first. `EffectSafetyTests` checks the files; don't loosen either to let an effect pass
  - `LordBody.swift` gives each lord of the Trials its body, pose and company. A lord's own model
    is `lord-<name>`; only the lords on stage or on the map are loaded, and none during play
- `Dots/Models/`: models (`.unit`) and textures (`.ktx`), made by `tools/forge/`. Don't edit by hand
- `Dots/Effects/`: every effect as a JSON file, named after its event. docs/EFFECTS.md has the format; look at
  them with `tools/lookdev/`. Unknown fields are errors
- `Dots/Audio/`: `Feedback.swift` (what plays when, setting keys), `SoundEngine.swift` (music,
  ambience, reverb, ducking), `Haptics.swift`, and the sounds. Everything is lossless, 48 kHz
  - `music.m4a` is a lossless loop, exactly 40 bars, and the `ambience-*` files are loops too.
    Don't re-encode them as AAC or MP3, which add silence at the ends
  - Effects are layered from CC0 recordings. Tonal ones are in D or A, to fit the music. A
    landing has four takes a player and falls `BoardTiming.fall` after the move
- `DotsTests/`: tests for the rules, the stage and the screens
- `DotsUITests/`: plays the app with real touches. Anything laid over the board can take its touches, and only
  these tests notice. A `UIView` that fills the screen must have `isUserInteractionEnabled` off
- `assets/textures/`: texture sources, as PNG
- `tools/forge/`: makes the models and textures with Blender. `python3 tools/forge/check.py` checks them
- `tools/lookdev/`: draws a scene with the game's own shading and models, without a Mac
- `docs/DESIGN.md`: the look, the world and how the parts fit. Read it before visual work
- `docs/EFFECTS.md`: how effects and the clips of fighters are made, and when each starts
- `docs/CREDITS.md`: the source and licence of every model, texture and sound. Only use our own
  or CC0 material, and list it there

`Dots/`, `DotsTests/` and `DotsUITests/` are synchronized folders: new files in them join their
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
publishes a GitHub release. The repository is public, so its minutes are free; should it become private again,
a full run costs several dollars. `[skip ci]` in the commit message runs nothing, and `[ipa only]` runs only the
touch tests before building the app. Every simulator has a Mac of its own, as two are too much for one.
Everything pushed here can be read by anyone: no secrets, private paths or personal details.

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
  SwiftUI or Metal. The stage draws state and forwards input.
- Scale movement by elapsed time, never by frame count:
  displays run at 60 or 120 Hz. Clamp the elapsed time after a pause.
- Avoid creating buffers, textures or other objects every frame. Reuse them.
- Lay out from the view's size and the safe area, never fixed screen sizes.
  The world is fixed at one unit per square and the
  camera fits the field between the bars (`BoardStage.insets`). The board can hold hundreds of fighters, so keep them instanced.
- Pause gameplay when the app leaves the foreground.

**Swift**
- Fix concurrency errors properly; don't silence them with
  `@unchecked Sendable` or `nonisolated(unsafe)`.
- Avoid force unwraps and `try!`.

**Design**
- Dark, grave and grounded: bone and gold for the Vigil, ember for the Brood. Use `Theme` colors,
  `Font.display` for titles, `Font.ui` for text, and the button styles in `Dots/UI/`. The app is always dark.
- Fighters stand in the middle of squares and stay within 0.45 of a step from it. They must
  differ by outline at play size, not only by color.
- Judge models and light in `tools/lookdev/`, not in Blender.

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
