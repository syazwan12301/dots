# Design bible

One vision for everyone who works on the game. If something here is wrong, change it
here first, then in code. The repository, target and bundle ID keep the name `dots`; players
never see that word, or "dot". Working title on screen: **Vigil and Brood** ("Vigil & Brood" under the icon); "Ringfall" was taken.

## The idea

**The last army on earth fights the way hunters do: it surrounds.**

Two forces take turns sending one fighter onto a ruined field over an abyss. Fighters next to each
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

## Squares

Owner's decision: **fighters stand in the middle of the squares, not on the crossings.** The rules are unchanged: a square has
eight neighbours, and a ring links the middles of its squares.

- Coordinates don't change either: a fighter at `Point(column, row)` stands at world x = column, z = row. That is now the middle of a
  square, so the paving's joints (the grid lines) and the studs lie at half steps: x or z = n + 0.5.
- The slab a finger is on is the square it means: pressing lights the whole slab faintly, and targets for skills are marked on whole slabs.
- The 3×3 box of Bomb and Twist follows the joints exactly, 1.5 out from its middle.
- A wall fills its square from joint to joint, nearly. Low dressing lies at the corners where joints meet, or against a wall, so an empty
  square always looks empty.
- In words: *square*, never *crossing* or *intersection*.

## Field

- A match has an edge: its field is a slab of paving afloat over an abyss, with chipped lips, side walls and pits. `Field.swift` holds
  the plans, `StageMood.swift` the light and `PlaceLook.swift` what lies below. Without a plan the ground is endless.
- Seven places, each with stone of its own tint: span (cold dawn, sea of fog), lake (ice; the giant sleeps under it), nave (still water, one
  shaft of light), crown (stair pit, storm cloud), causeway (wet stone, dark sea, rain), pyre (dying coals, light in the joints), hill (last light, ash).
  Ember belongs to the Brood, so no other place glows orange, and the coals stay darker than any sign.
- The fallen are carved stone with thin gold in their cracks and a diamond at the foot, never a circle: they don't fight.
- Ground: ancient paving, half drowned in ash and black mud, cracked and uneven, with puddles that hold the sky. The grid
  is the paving's own joints, with a worn metal stud where they meet: always readable, never loud.
- Dressing at the corners of squares, low so it never hides a fighter: broken blades, shields, bones, rubble, dead grass. Far off, outside
  play: ruined arches and banners in mist. The title has one broken gate, only in views wider than tall.
- Light: a low sun under heavy cloud, long shadows, cold sky fill. Brood fire and Vigil light touch the ground near them.
  In a match a pool of that light lies round the fighters and the field beyond is dark, but its grid still shows. Past the top edge the
  giant's fire lights the smoke, near black where the scores stand. Increase Contrast brings back even daylight.
- Signs: captures of one side that touch share one border. The last fighter's own sign is heavier and slowly swells. Taken soldiers
  are pale ash, taken monsters mid grey. Soldiers in a closed ring have no foot circle. No sign may rely on color alone.
- Air: ash, embers, ground mist, distant smoke.
- Camera: perspective, about 38° from vertical in play, so fighters stand up and show their faces. Drag, pinch.
  A ring closing: all of it is in view when its lines meet, by the least move and never against a finger. Then a
  short push-in, held beat. Winning: a low camera, 62° from straight down,
  fits the last ring into 80 % of the width above the words and swings slowly to and fro, 30° to either side. Large rings are cut off rather than small.
  A match opens on both sides face to face, low over the field, and the camera comes down to the board in 1.6 s without a cut. It starts
  the winning orbit where the prisoners and the winners' faces show best, while everyone else sinks into the dark, or
  crumbles if they stand within three squares.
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

Passes: shadow map (one, fitted to the view, about 2048²) → HDR colour + depth, 4× MSAA, memoryless where supported: units, walls,
props and slabs, sky, then the ground, then blended light, fire, mist and particles → bloom → final. The ground comes after the sky because
its chipped lips blend into the abyss; it returns premultiplied colour and its own depth, always behind the plane it is drawn on.

## Space

1 unit = 1 step of the grid. World x = column, z = row, y up, ground at y = 0. Fighters stand in the middle of squares, 0.95–1.15 tall
(horns to 1.25), and stay inside a circle of radius 0.45, weapons included, except for a moment while attacking. Walls 1.3 tall.
Models face +z at rest.

## Asset files: `Dots/Models/<name>.unit` (written only by `tools/forge/export.py`)

Little endian: `"UNT1"`, `uint32` JSON length, JSON, zeros up to a multiple of 16 bytes from the file's start, blob. Offsets count from
the start of the blob; `first` and `count` count indices (`lods`) or skin rows (`clips`). JSON: `vertexCount`, `vertexOffset`, `indexOffset`
(uint16 or uint32: `indexSize`), `lods: [{first, count, maxHeightInPixels}]` (3: about 9k, 3k, 800 triangles), `bones` (at most 40), `skinOffset`,
`clips: {name: {first, count, fps, loop}}`, `bounds: {min, max}` over all poses (fighters also `restMin`, `restMax`), `parents`, and
`sockets: {name: {bone, position}}` (spots at rest, such as `core`). Static props have no bones and no clips.
- Triangles are counterclockwise from the front. Lods go from detailed to coarse. A loop's last frame repeats its first.

- Vertex, 32 bytes: position `float3` · normal `snorm16x2` octahedral · tangent `snorm16x2` octahedral, sign in the lowest bit of y
  (1: bitangent = -cross(normal, tangent), 0: +cross)
  · uv `float16x2` · bone indices `uint8x4` · weights `unorm8x4`.
- Skin: rows of `float16x4`, 3 for each bone (a 3×4 matrix, model space, rest pose already removed), one line for each frame. In a texture `SKIN`:
  x = bone × 3 + row, y = frame.
- Clips every fighter has: `idle` (3–4 s loop), `arrive` (0.7 s), `brace` (0.4 s, holds at the end), `strike` (0.6 s), `cheer` (loop, for a win).
  Instances play one clip and blend from the previous frame. Stone freezes the current pose.
- Textures, 1024² (2048² for the ground): `<name>_color` (sRGB, a = emissive mask), `<name>_normal`, `<name>_orm` (occlusion, roughness, metalness).
  The normal map's green points along the bitangent; v = 0 is the picture's top row. Rougher mipmaps make up for lost bumps.
  PNG sources in `assets/textures/`; the app ships ASTC in KTX 1 files with all mipmaps in `Dots/Models/` (color 5×5 sRGB, normal 4×4, orm 6×6). Total app size under 120 MB.
- `sky.ktx`, 1024 × 512, ASTC 4×4: clouds all around, square roots of linear light (not sRGB).
- Models share textures: all `prop-*` use the `props_*` set, all `arch-*` the `arch_*` set.
- Sources must be ours or CC0 (Poly Haven, ambientCG, Blender's human base meshes). Every source is listed in `docs/CREDITS.md`. No AI-service or scraped models.
- Everything is made by scripts in `tools/forge/`, so it can be rebuilt.

## Instance (`UnitInstance`, 64 bytes)

| Name | Meaning |
|---|---|
| `place` | x, height above the ground, z, turn in radians: a turn of t takes the model's +z to (sin t, cos t) |
| `pose` | row of `SKIN` now, row it blends from, weight of the first (1 = no blend), scale. Rows are absolute and fractional, and never run past a clip's last frame |
| `state` | stone 0…1, spectre 0…1, bounty 0…1 (2 to 3: one of the fallen, 3 while a ring holds him), presence 0…1 |
| `look` | force 1 or 2 (0 for walls and props), seed 0…1, flash 0…1, linked 0…1; below 0, down to -1: sunk into the dark on the winning screen |

Some use the fields their own way, and none of these is in the shadow pass:

- A slab of the field that falls: `look.x` 4, `state.xz` the square it came from (its pattern and signs), `place.y` how far it has
  fallen, `pose.xy` its tumble. `placeSlab` and `shadeSlab` draw it, with the ground's textures.
  On the map `look.z` is the island's place, 1 to 7 in the order of `Field`, for its colour and surface, and `look.w` its pool of light 0…1.
- The giant under the ice: `look.x` 5, `look.w` the light of his eyes. Outside the field the black water covers him.
- A prop mirrored in still water: `pose.w` below 0, drawn with the other winding.

`BoardStage.units()` makes them, for fighters, walls, dressing and the title scene:

- A square's look (one of its force's three), seed and wall model come from its position, so they never change by themselves.
- Fighters face the middle of their ring, or else the nearest free enemy within 4 steps, or else roughly the player.
  At rest they never turn more than 120° away from the player, so nobody shows only a back. A ring turns fully inwards for its blow.
- `arrive` lands at 0.30 s (`BoardTiming.fall`), `strike` hits at 0.30 s (`BoardTiming.blow`), the moment the first prisoner next to
  the striker turns to stone. Rings then hold `brace`. Winners `cheer`. A frozen pose thaws when its fighter is freed.
- Walls rise through `place.y` with presence 1. Presence below 1 dissolves, and only that is drawn with `discard`.
- In a twist, `place` already holds the turned spot. `twist` in the uniforms is for the ground only.
- Reduce Motion: no `arrive` or `strike`, loops stand still, everything fades in.
- Fighters are scaled by 1.05 to 1.13, by seed. Walls and props stay at 1 and 0.8 to 1.15.
- Camera: the whole field between the bars, on every screen. Tilt 24° to 32° in play, whichever leaves the furthest row at least 41 points deep; 38° when a match opens and while a ring is held. It goes to a ring only while nobody can aim, so after the player's own against the computer, and is home before the answer (`BoardTiming.visit`): otherwise a tap lands on the square beside the one that was meant. Tangent of half the vertical view 0.32. Two fingers zoom in from there.
- `DrawList` culls, picks the level of detail and sorts into batches of one model and level. Shadows use one level coarser.

## Maps

`int2 size = 128 × 128`, wrapped: texel = (column mod 128, row mod 128). The renderer keeps the area
round the camera up to date. Everything is `RGBA16Float`, read without filtering.

| Map | r | g | b | a |
|---|---|---|---|---|
| `CELL_A` | kind: 0 empty, 1 Onyx, 2 Ember, 3 wall, 4 no ground, 5 one of the fallen | presence 0…1 (appearing, vanishing) | captured 0…1 | ghost 0…1 |
| `CELL_B` | bounty 0…1 | flash: 1 at impact, decays to 0 | target mark: 0 none, 0.5 small, 1 large; below 0, down to -1: the winning screen has let this fighter sink into the dark | pressed 0…1: the slab under the finger |
| `GROUND` | Onyx patch code | Ember patch code | link bits | reveal 0…1 of the newest capture here |
| `LINKS` | link to the east | south | south-east | south-west |
| `MARK` | which neighbours have no ground, as bits: E 1, S 2, W 4, N 8, SE 16, SW 32, NW 64, NE 128 | above 0: a fighter placed here would be captured; below 0: this ground is about to fall | notches round a threatened fighter 0…1 | a refused tap 0…1 |

`LINKS`: two free neighbors of one side, where no closed ring runs already and, for a
diagonal, no straight links lead the same way. From 0 to 1 for the Vigil and from 0 to -1 for the Brood,
fading in and out. From 1 to 2 (-1 to -2) it is a link that the aimed fighter would make, drawn dashed. Only the ground pass has
`LINKS` and `MARK`. For kind 4, presence 1 means a pit inside the field and 0 the abyss around it.
Where a ring leans on the edge, `GROUND` goes on over the abyss, and its light runs along the lip.

A texel of `CELL_A` and `CELL_B` is one square, from n − 0.5 to n + 0.5 around its middle.

`GROUND` at (column, row) describes the patch between the middles of four squares: this one, and those to the east, south and
south-east. So it runs from the texel's own coordinates to one more. Code: 0 none, 1 all of it, 2–5 the triangle whose right angle
is at the middle of the square at the top left, top right, bottom right, bottom left.
Link bits: border lines that start at the middle of this square: 1 east, 2 south, 4 south-east, 8 south-west for Onyx,
and 16, 32, 64, 128 for Ember. These come from `CaptureOutline`.

## Uniforms (`BoardUniforms`, all `float4` or `float4x4`, in this order)

| Name | Meaning |
|---|---|
| `cameraToWorld` | 4×4: columns right, up, back, position |
| `lens` | x tan(half vertical fov), y aspect (width / height), z render width, w render height, in pixels |
| `viewProjection` | 4×4: world to clip space, y up, z from 0 (near) to 1 (far) |
| `shadowMatrix` | 4×4: world to the clip space of the shadow map, orthographic, fitted to the visible ground |
| `time` | x seconds, y film grain seed, z reduce motion 0/1, w quality 0 (low) … 2 (high) |
| `turn` | xy square of the last move, z its player (0 none, 1, 2), w whose turn it is (1, 2) |
| `pulse` | shockwave: xy centre, z age in seconds (negative = none), w kind (0 capture Onyx, 1 capture Ember, 2 bomb, 3 other skill, 4 the first fighter of a side: ash, no light) |
| `twist` | xy centre of the 3×3 box, z angle in radians still to turn, w active 0/1 |
| `mood` | xyz key light tint, w fog density multiplier |
| `mood2` | xyz sky tint, w ember or ash in the air 0…1 |
| `sun` | xyz direction to the key light, w intensity |
| `hero` | x 0 (board, lit lords) … 1 (title scene; 0.92 for lords in the dark), y share of the Trials beaten 0…1, z map look 0…1 (from 34 down to 28 points a step), w battle light 0…1: 0 for the menus' even light, 1 in a match, up to 1.5 for a flare |
| `access` | x increase contrast 0/1, y differentiate without colour 0/1, z dim flashing lights 0/1, w 0…1 the winning screen's light has closed in on the ring in `capture` |
| `capture` | xy middle of the newest ring, z distance to its furthest fighter, w seconds since its first prisoner turned to stone (0 to 2, negative = none) |
| `pool` | xy middle of the box around all fighters, zw half its size: the battle's light lies there and falls off over the next six squares |
| `place` | xyz the abyss' fog colour, w how far below the field it lies |
| `place2` | x surface (0 stone, 1 ice, 2 wet stone), y abyss (0 fog, 1 still water, 2 storm cloud, 3 coals, 4 sea), z light from below, w thickness of the slab |
| `place3` | x the turn's light on the near lip, y on the far lip, z 1 if the field has an edge, up to 2 while the camera falls through a dark cloud, w match point 0…1: the giant's fire comes up through the ice |
| `place4` | xyz colour of the light from below, w lightning 0…1 |
| `place5` | xyz smoke colour, w air: 0 ash, 1 snow, 2 rain |
| `place6` | xy middle of the field, zw half its size |

## Swift side

- `Dots/Render/`: `BoardCamera` (plain maths, no Metal), `BoardStage` (turns `Board` changes into animated
  unit instances, maps and uniforms, no Metal), `BoardRenderer` (Metal), `BoardView` (SwiftUI view with gestures).
- `LordBody` holds the bodies of the nine lords: model, scale, turn, held pose, company. `BoardStage.cast` shows one instead of the title's
  soldier and giant, against the fire until he is beaten and in his Trial's weather afterwards. A model named `lord-<name>` replaces the
  body from the table. Only the lords on stage or on the map are loaded, and none during play.
- `WinningShot` works out the end of a match: the last ring, its prisoners, who steps out of the way, and the angle to start from.
- `UnitFile` and `TextureFile` read `Dots/Models/` (plain Swift), `UnitLibrary` puts them on the GPU. For a missing or damaged
  fighter another of its side stands in, a missing wall or prop isn't drawn, a missing texture becomes a plain colour. Models named `wall*` and `prop-*` are picked up by themselves.
- `BoardView(stage: BoardStage)`; `BoardStage`:
  `show(_ board: Board, acceptsMoves: Bool)`, `showTargets(_:small:)`, `showBox(around:turning:)`,
  `hero: HeroFrame` (centre of the soldier, half the soldier's height, both as shares of the view, and phase; glides when set), `onPlace`, `onTarget`, `onMiss` (a tap that sends nobody, and why), `pressedSquare` (where a finger aims), `insets` (what the bars cover), `mood: StageMood`, `isHero`,
  `cast` (title, a lord, or a duel), `open()` (begins a match: the camera comes down), `road: RoadScene?` (the map of the Night) and `dive(to:)`, `isResting` (all still behind Pause, at 45 % of the light).
- `StageMood` (plain Swift, in `Dots/Rules/`): the numbers behind `mood`, `mood2` and `sun`, one for each Keeper.
- `Theme` holds every colour, font and control style.
