# Design bible

One vision for everyone who works on the game. If something here is wrong, change it
here first, then in code. The repository, target and bundle ID keep the name `dots`; players
never see that word, or "dot". Working title on screen: **Ringfall**.

## The idea

**The last army on earth fights the way hunters do: it surrounds.**

Two forces take turns sending one fighter onto an endless ruined field. Fighters next to each
other, in all eight directions, hold the line together. Close a ring round the enemy and everyone inside is
turned to stone, and the ground is yours. The moment a ring closes is what the game is about: light, camera,
sound, haptics and interface exist to make it land.

Tone: grim, heavy, ancient, exact. A real battlefield seen from a hilltop at dusk, or a master's painted
miniatures come alive. Realistic materials and proportions, silhouettes a little exaggerated so they read small.

Never: cartoon or chibi proportions, toy plastic, flat-shaded low-poly, thick outlines, candy colours,
confetti, bouncy overshoot, purple-blue neon, card-on-card interfaces. No blood or gore: the fallen turn to stone.

## Forces

| In code | Name on screen | Fighters | Signs | Ground they take |
|---|---|---|---|---|
| `Player.black` | **the Vigil** ("Vigil") | Human soldiers in worn plate, mail and dark cloth. Upright, narrow, disciplined. Tall shields, spears, halberds. Pale steel | A thin ring of white-gold light on the ground round the feet | Broken flagstones mend; cut lines fill with white-gold light. Border: a line of light |
| `Player.red` | **the Brood** ("Brood") | Monsters. Low, wide, hunched, horned, too many teeth. Charred hide and bone plates, heat showing through the cracks | A burning core in the chest and throat, embers, a glowing crack in the ground below | The ground splits and burns; black roots of slag push up. Border: a molten seam |

Tall and pale against low, wide and dark: silhouettes alone must tell them apart, at 40 pixels, in greyscale and
for colour-blind players. Each side has three looks, chosen by position; the rules treat them alike.

- Vigil: **shieldbearer** (tall shield, sword), **halberdier**, **veteran** (greatsword, torn cloak).
- Brood: **ravener** (four-legged, lean, fast), **brute** (two-legged, horned, huge arms), **maw** (squat, mostly jaw).

States: *arriving* (strides or bursts in and lands with weight), *idle* (breathes, shifts, looks at the nearest enemy),
*linked* (part of a ring: braces towards the inside), *stone* (captured: colour drains upwards from the feet to grey
rock, light out, frozen mid-gesture; it reverses if freed), *spectre* (Ghost skill: a pale burning double stands
in the stone body), *marked* (Bounty: a gold sigil on the ground), *leaving* (crumbles to dust or is dragged down).
Wall: a slab of ruined masonry, taller than any fighter.

## Field

- Ground: ancient paving, half drowned in ash and black mud, cracked and uneven, with puddles that hold the sky. The grid
  is the paving's own joints and a worn metal stud at each crossing: always readable, never loud.
- Dressing between crossings, low so it never hides one: broken blades, shields, bones, rubble, dead grass. Far off, outside
  play: ruined arches and banners in mist.
- Light: a low sun under heavy cloud, long shadows, cold sky fill. Brood fire and Vigil light touch the ground near them.
- Air: ash, embers, ground mist, distant smoke.
- Camera: perspective, about 38° from vertical in play, so fighters stand up and show their faces. Drag, pinch.
  A ring closing: short push-in, held beat. Winning: a slow low orbit round the last ring.
- Post: HDR, filmic curve, restrained bloom, fine grain, slight vignette. No motion blur, no chromatic aberration.
- Title screen: one soldier, seen from behind, before something enormous and burning in the mist.

## Palette (sRGB)

void `#07080A` · basalt `#15171B` · slate `#2A2E35` · ash `#8C9198` · bone `#E9E4DA` · bronze `#A88455`
· corona `#FFE9C4` (the Vigil's light) · ember `#FF5A1F` and deep ember `#8E1B0A` (the Brood's)

Interface: bone for text, bronze for lines and things you can touch, corona and ember only for the two forces.

## Type

- Display: **Optima** (on every iOS device; an inscription face, made to be cut in stone).
  Names, titles, big numbers. Sentence case. Never bolder than bold.
- Everything small or functional: SF Pro, regular or medium. Monospaced digits for scores and clocks.
- Dynamic Type for reading text. Display sizes may be capped.

## Interface

- Text and controls sit straight on the scene, over a soft dark falloff where they need contrast. 1 pt bronze hairlines.
- Primary action: a wide bar of worked bronze with dark type. Secondary: text with a hairline. Touch targets at least 44 pt.
- In a match: scores top left and right, each beside its force's mark, the target between. The side to move is lit.
  Three round skill seals at the bottom. One status line, only when it says something the scene doesn't.
- Words: *fighter* (either side), *soldier*, *monster*, *ring* (a closed loop), *captured* (turned to stone). Skills keep the
  owner's names; "Ghost Dot" is shown as "Ghost". Never "dot" or "stone" for a living fighter.
- Motion: ease-out, 200–500 ms, no overshoot. Reduce Motion turns camera moves, orbit and drift into cuts and fades.

## Modes

- **Trials** (solo): you lead the Vigil against nine lords of the Brood, one for each skill, in order.
- **Duel**: two people, one device. **Practice**: against the computer, any setting. Frenzy is an option in both.

The rules in `AGENTS.md` don't change.

## Hardware

iPhone 15 Pro (A17 Pro) and later, iPad with M1 or later, iOS 18. Aim for 120 fps where the
display allows and never under 60. Resolution scales itself down before frames drop. When
the device is hot or in Low Power Mode, drop to 60 fps and lower quality.

# Technical contract

Instanced, skinned meshes with physically based materials, one shadowed sun, then post effects. Our own Metal renderer.

## One shader source

`Dots/Render/WorldCore.h` holds all shading and is valid both as Metal and as GLSL ES 3.00. `Dots/Render/Shaders.metal` and
`tools/lookdev/` (WebGL2, headless Chromium) each define the macros, then include it, and both load the same asset
files. So a lookdev picture is what the phone draws.

- Macros as before: `CONST`, `OUT(type)`, `INOUT(type)`, `WORLD_ARGS` / `WORLD_PASS`, `U.name`, `CELL_A(int2)`, `CELL_B(int2)`, `GROUND(int2)`,
  plus samplers `SAMPLE(name, uv)`, `SKIN(int2)` and `SHADOW(float3)` (filtered compare).
- Entry points: `skinUnit(…)` (vertex), `shadeUnit(…)`, `shadeGround(…)`, `shadeProp(…)`, `shadeSky(…)`, `shadeSpark(…)`, `finishFrame(…)`. All return linear HDR.

Passes: shadow map (one, fitted to the view, about 2048²) → HDR colour + depth, 4× MSAA, memoryless where supported: ground, props,
units, walls, sky, then blended light, fire, mist and particles → bloom → final.

## Space

1 unit = 1 step of the grid. World x = column, z = row, y up, ground at y = 0. Fighters stand on crossings, 0.95–1.15 tall
(horns to 1.25), and stay inside a circle of radius 0.45, weapons included, except for a moment while attacking. Walls 1.3 tall.
Models face +z at rest.

## Asset files: `Dots/Models/<name>.unit` (written only by `tools/forge/export.py`)

Little endian: `"UNT1"`, `uint32` JSON length, JSON, padding to 16 bytes, blob. JSON: `vertexCount`, `vertexOffset`, `indexOffset`
(uint16 or uint32: `indexSize`), `lods: [{first, count, maxHeightInPixels}]` (3: about 9k, 3k, 800 triangles), `bones` (at most 40), `skinOffset`,
`clips: {name: {first, count, fps, loop}}`, `bounds`. Static props have no bones and no clips.

- Vertex, 32 bytes: position `float3` · normal `snorm16x2` octahedral · tangent `snorm16x2` octahedral, sign in the lowest bit of y
  · uv `float16x2` · bone indices `uint8x4` · weights `unorm8x4`.
- Skin: rows of `float16x4`, 3 for each bone (a 3×4 matrix, model space, rest pose already removed), one line for each frame. In a texture `SKIN`:
  x = bone × 3 + row, y = frame.
- Clips every fighter has: `idle` (3–4 s loop), `arrive` (0.7 s), `brace` (0.4 s, holds at the end), `strike` (0.6 s), `cheer` (loop, for a win).
  Instances play one clip and blend from the previous frame. Stone freezes the current pose.
- Textures, 1024² (2048² for the ground): `<name>_color` (sRGB, a = emissive mask), `<name>_normal`, `<name>_orm` (occlusion, roughness, metalness).
  PNG sources in `assets/textures/`; the app ships ASTC in KTX files in `Dots/Models/`. Total app size under 120 MB.
- Sources must be ours or CC0 (Poly Haven, ambientCG, Blender's human base meshes). Every source is listed in `docs/CREDITS.md`. No AI-service or scraped models.
- Everything is made by scripts in `tools/forge/`, so it can be rebuilt.

## Instance (`UnitInstance`, 64 bytes)

`float4 place` (x, height above ground, z, turn in radians) · `float4 pose` (frame now, frame blending from, blend 0…1, scale)
· `float4 state` (stone 0…1, spectre 0…1, bounty 0…1, presence 0…1) · `float4 look` (force 1 or 2, seed 0…1, flash 0…1, linked 0…1)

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
| `hero` | x radius of the menu eclipse as a share of the view height (0 = show the board), y phase 0…1 (its corona grows from a thin crescent to a full ring), zw centre of its disc as a share of the view, origin top left |
| `access` | x increase contrast 0/1, y differentiate without colour 0/1, z dim flashing lights 0/1, w spare |

Also: `viewProjection`, `shadowMatrix` (4×4 each, after `lens`). `hero` = x 0 (board) … 1 (title scene), others spare.

## Swift side

- `Dots/Render/`: `BoardCamera` (plain maths, no Metal), `BoardStage` (turns `Board` changes into animated
  unit instances, maps and uniforms, no Metal), `BoardRenderer` (Metal), `BoardView` (SwiftUI view with gestures).
- `BoardView(stage: BoardStage, onTap:)`; `BoardStage` replaces `GameScene`:
  `show(_ board: Board, acceptsMoves: Bool)`, `showTargets(_:small:)`, `showBox(around:turning:)`,
  `hero: HeroFrame` (centre, radius, phase; glides when set), `showAllDots()`, `onPlace`, `onTarget`, `controlsHeight`, `mood: StageMood`, `isHero`.
- `StageMood` (plain Swift, in `Dots/Rules/`): the numbers behind `mood`, `mood2` and `sun`, one for each Keeper.
- `Theme` holds every colour, font and control style.
