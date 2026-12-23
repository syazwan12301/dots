# dots: design bible

One vision for everyone who works on the game. If something here is wrong, change it
here first, then in code.

## The idea

**An eclipse fights an ember on an endless slab of black stone.**

The logo has always been a black loop around a red dot. That is now the whole world.
Two forces set stones on a floor nobody has seen the edge of. When a loop closes, the
ground inside it changes hands: that moment is what the game is about, and every
system (light, camera, sound, haptics, interface) exists to make it land.

Tone: quiet, heavy, ancient, exact. Closer to a chess match in a cathedral at night
than to an arcade. Confidence comes from restraint: few elements, perfect materials,
one light source, silence before impact.

Never: cartoon outlines, chunky buttons, rounded candy type, confetti, emoji, bouncy
overshoot, purple-blue neon, glassy blurred cards everywhere, lens-flare soup, text
in monospaced capitals as decoration.

## Forces

| In code | Name on screen | Stone | Territory once captured |
|---|---|---|---|
| `Player.black` | **Onyx** | Polished obsidian lens, nearly black, with a thin white-gold ring of light burning round its edge: a total eclipse. Hollow light. | The stone floor sinks into still black water that mirrors the stones and sky. Its border is a hairline of corona light |
| `Player.red` | **Ember** | Smoked-glass orb with a molten core glowing inside. Solid light. | The floor cracks into plates with fire between them. Its border is a molten seam |

Ring against core: they must be told apart in greyscale, at thumbnail size and by
colour-blind players. Captured stones go dead: light out, dusty, sunk a little into the
floor. Ghost stones: dead, but hovering slightly, with a thin broken ring turning.
Bounty: a gold sigil ring on the floor round the stone. Wall: a rough basalt
pillar, taller than any stone, with a cut mark on top.

## Stage

- Floor: honed basalt. Fine grain, faint veins, slight wear, big slabs so it isn't uniform.
  The grid is hairline inlaid bronze, with a tiny stud at each crossing. It must stay readable
  everywhere, and never shout.
- Light: one low, warm key from the upper left (long soft shadows), a cold weak sky from
  above. Stones light the floor near them: Ember visibly, Onyx barely.
- Air: fine dust in the light; the floor falls into dark mist at the horizon and at the
  edges of the screen.
- Camera: perspective, looking down at a tilt (about 30° from vertical in play), so stones
  have height. Drag to move, pinch to zoom. It breathes very slightly. Closing a loop: a
  short push-in and a held beat. Winning: a slow low orbit of the last loop.
- Post: HDR, ACES-like curve, restrained bloom, fine film grain, slight vignette.
  No chromatic aberration in play, no motion blur.

## Palette (sRGB)

void `#07080A` · basalt `#15171B` · slate `#2A2E35` · ash `#8C9198` · bone `#E9E4DA`
· bronze `#A88455` · corona `#FFE9C4` · ember `#FF5A1F` · deep ember `#8E1B0A`

Bone is for text, bronze for lines and things you can touch, corona and ember only for the two
forces. Nothing else is coloured.

## Type

- Display: **Optima** (on every iOS device; an inscription face, made to be cut in stone).
  Names, titles, big numbers. Sentence case. Never bolder than bold.
- Everything small or functional: SF Pro, regular or medium. Monospaced digits for scores and clocks.
- Dynamic Type for reading text. Display sizes may be capped.

## Interface

- No cards on cards. Text and controls sit straight on the scene, over a soft dark falloff
  where they need contrast. Lines are 1 pt bronze hairlines.
- Primary action: a wide bar of worked bronze with dark type. Secondary: text with a hairline.
  Touch targets are at least 44 pt.
- In a match: both scores are at the top left and right, each beside its force's mark, with the target between.
  The side to move is lit, and the other dims. Skills are three round seals at the bottom, in
  thumb reach: cut stone when cooling (moves left as notches round the rim), lit when ready.
- One status line, only when it says something the scene doesn't.
- Motion: ease-out, 200–500 ms, no springs that overshoot. Reduce Motion turns camera
  moves, orbit and drift into cuts and fades.

## Modes

- **Trials** (solo): nine Keepers, one for each skill, played in order. Each has a name, one
  spoken line, a signature skill, a difficulty, a target score and a stage mood. Beating one
  opens the next.
- **Duel**: two people, one device.
- **Practice**: against the computer, any setting.
- Frenzy is an option in Duel and Practice.

The rules in `AGENTS.md` don't change.

## Hardware

iPhone 15 Pro (A17 Pro) and later, iPad with M1 or later, iOS 18. Aim for 120 fps where the
display allows and never under 60. Resolution scales itself down before frames drop. When
the device is hot or in Low Power Mode, drop to 60 fps and lower quality.

# Technical contract

Rendering is one full-screen pass that traces rays through the board, then post effects.
Stones sit on whole-number grid points and are never taller than one step, so a ray only
needs to walk a few cells: shadows, reflections and refraction are exact and cheap, and need no
meshes and no hardware ray tracing.

## One shader source

`Dots/Render/BoardCore.h` holds all shading and is valid both as Metal and as GLSL ES 3.00.
`Dots/Render/Shaders.metal` and `tools/lookdev/` each define the macros and then include it. So
what the lookdev page shows is what the phone shows.

- Metal types (`float2`, `float3x3`…), mapped to `vec2`… for GLSL. `mix`, `fract`, `clamp` are in both.
- `CONST` for global constants, `OUT(type)` / `INOUT(type)` for out parameters.
- `BOARD_ARGS` ends each parameter list and `BOARD_PASS` each call of a function that needs uniforms or textures.
  `U.name` reads a uniform. `CELL_A(int2)`, `CELL_B(int2)`, `GROUND(int2)` read the maps.
- No GLSL-only features (`gl_*`, swizzle writes through functions, implicit conversions), and always
  float suffix-free literals with a decimal point.

## Space

1 unit = 1 step of the grid. World x = column, world z = row, y is up, floor at y = 0.
Stone radius about 0.36, height at most 0.5; wall height at most 0.8.

## Maps

`int2 size = 128 × 128`, wrapped: texel = (column mod 128, row mod 128). The renderer keeps the area
round the camera up to date. Everything is `RGBA16Float`, read without filtering.

| Map | r | g | b | a |
|---|---|---|---|---|
| `CELL_A` | kind: 0 empty, 1 Onyx, 2 Ember, 3 wall | presence 0…1 (appearing, vanishing) | captured 0…1 | ghost 0…1 |
| `CELL_B` | bounty 0…1 | flash: 1 at impact, decays to 0 | target mark: 0 none, 0.5 small, 1 large | height above rest |
| `GROUND` | Onyx square code | Ember square code | link bits | reveal 0…1 of the newest capture here |

`GROUND` at (column, row) describes the unit square whose top left corner is that crossing. Square code: 0 none,
1 all of it, 2–5 the triangle whose right angle is at corner top left, top right, bottom right, bottom left.
Link bits: border lines that start at this crossing: 1 east, 2 south, 4 south-east, 8 south-west for Onyx,
and 16, 32, 64, 128 for Ember. These come from `CaptureOutline`.

## Uniforms (`BoardUniforms`, all `float4` or `float4x4`, in this order)

| Name | Meaning |
|---|---|
| `cameraToWorld` | 4×4: columns right, up, back, position |
| `lens` | x tan(half vertical fov), y aspect (width / height), z render width, w render height, in pixels |
| `time` | x seconds, y film grain seed, z reduce motion 0/1, w quality 0 (low) … 2 (high) |
| `turn` | xy last crossing, z its player (0 none, 1, 2), w whose turn it is (1, 2) |
| `pulse` | shockwave: xy centre, z age in seconds (negative = none), w kind (0 capture Onyx, 1 capture Ember, 2 bomb, 3 other skill) |
| `twist` | xy centre of the 3×3 box, z angle in radians still to turn, w active 0/1 |
| `mood` | xyz key light tint, w fog density multiplier |
| `mood2` | xyz sky tint, w ember or ash in the air 0…1 |
| `sun` | xyz direction to the key light, w intensity |
| `hero` | x 1 on menus: a single huge eclipse instead of the board, y its phase 0…1, zw spare |

Entry point in `BoardCore.h`: `float3 shadeBoard(float2 pixel, BOARD_ARGS)` returns linear HDR colour for a pixel
(origin top left). Post (bloom, curve, grain, vignette) is `float3 finishFrame(float3 hdr, float3 bloom, float2 uv, …)`, also in the core.

## Swift side

- `Dots/Render/`: `BoardCamera` (plain maths, no Metal), `BoardStage` (turns `Board` changes into animated
  maps and uniforms, no Metal), `BoardRenderer` (Metal), `BoardView` (SwiftUI view with gestures).
- `BoardView(stage: BoardStage, onTap:)`; `BoardStage` replaces `GameScene`:
  `show(_ board: Board, acceptsMoves: Bool)`, `showTargets(_:small:)`, `showBox(around:turning:)`,
  `showAllDots()`, `onPlace`, `onTarget`, `controlsHeight`, `mood: StageMood`, `isHero`.
- `StageMood` (plain Swift, in `Dots/Rules/`): the numbers behind `mood`, `mood2` and `sun`, one for each Keeper.
- `Theme` holds every colour, font and control style.
