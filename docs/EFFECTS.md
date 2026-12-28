# Effects

How spells, blows, deaths and roars are made. The look is in `docs/DESIGN.md`; this is how to build it. Every event of a match gets
a performance: bodies, particles, light, ground, camera, voice and touch, all on one clock.

## Taste

The bar is the elemental bursts of the best action RPGs, played by grim, realistic figures: **shapes you can name** (a crescent, a spear of light,
a falling column, a closing jaw), never a cloud of dots. Each effect has five beats:

1. **Gather** (0.1–0.35 s): light and dust are drawn in, the caster winds up, the surroundings dim a little.
2. **Strike** (one or two frames): the brightest moment, small and white-hot, on the exact time of the blow.
3. **Shape** (0.1–0.4 s): the big readable form. Fast at first, then slowing down hard. Hot core, coloured body, dark edge.
4. **Break** (0.3–0.8 s): the form tears apart from thin places (erosion, never a plain fade). Debris, sparks with streaks, smoke that keeps the light.
5. **Rest** (1–2.5 s): embers settle, a scorched or shining mark cools on the ground. The board is readable again by 1.2 s.

- Vary size: one large shape, a few middle ones, many small. Vary time: nothing starts or ends together. Contrast needs dark: smoke and dimming make light look bright.
- Big moments are rare. A placed fighter is small and crisp, a skill is an event, a ring of eight is the reason to play.
- Every skill has a hue and a form of its own, inside a grave palette. No rainbow, no confetti, no cartoon stars, no blood: the fallen turn to stone, ash and light.

| Event | Form | Light |
|---|---|---|
| Clone | four spectral soldiers or shadows step out of the first and harden | force's own |
| Devour | jaws of slag rise around the victim and close; it is swallowed and born again on the other side | ember, black smoke |
| Ghost | a cold flame leaves the stone body upwards and stands up in it | moon `#BFD6D2`, pale green-grey |
| Double | two crossed crescents, struck one after the other | white steel, corona |
| Bomb | a black sphere pulls everything in, one silent beat, then the blast, a ring of dust and a column | white, ember, black |
| Wall | the ground shakes, slabs burst up, chips fall, dust rolls out | earth, brass sparks |
| Twist | a storm lifts the 3×3 floor's dust, blades of wind, a rune wheel turns a quarter | storm grey, bronze |
| Bounty | a seal is branded into the ground, coins of light circle, chains of gold | bronze, gold |
| Suicide | the prisoner tears its stone open from within and goes up in its own fire | force's own, then ash |

## How it works

An **effect** is one JSON file in `Dots/Effects/`, named after its event, read by the app and by `tools/lookdev/`. No code is needed to
make or change one. `BoardStage` starts effects; they have no state, so any moment can be drawn from the time alone.

Everything is drawn by one vertex and one fragment function (`Dots/Render/FxCore.h`, included by `WorldCore.h`) from a layer's numbers. Two passes in the field's pass, after the
sky: `over` layers (smoke, dust, dark), then `add` (light). Over a square without ground, decals and low dust fade out and columns lose their foot. Colours are premultiplied, so both can share one pipeline: alpha 0 adds.

### File

```json
{
  "length": 2.4,
  "reads": 1.0,
  "layers": [
    { "shape": "decal", "texture": "crack", "start": 0.3, "life": [1.6, 1.6], "size": [1.4, 1.4],
      "grow": [[0, 0.2], [0.1, 1]], "color": [[0, "white", 6], [0.2, "corona", 3], [1, "corona", 0]], "erode": [[0, 0], [0.5, 0], [1, 1]] },
    { "shape": "sprite", "texture": "spark", "count": 40, "start": 0.3, "spread": 0.05, "life": [0.3, 0.9],
      "from": "ring", "radius": 0.3, "speed": [1, 4], "up": 0.6, "gravity": 6, "drag": 2, "stretch": 1.5, "size": [0.012, 0.03],
      "color": [[0, "white", 8], [0.4, "ember", 5], [1, "deepEmber", 0]] }
  ],
  "lights": [ { "start": 0.3, "life": 0.6, "height": 0.4, "radius": 3, "color": "corona", "power": [[0, 0], [0.05, 8], [1, 0]] } ],
  "camera": [ { "kind": "shake", "start": 0.3, "life": 0.35, "amount": 0.05 } ],
  "debris": [ { "model": "chunk", "count": 7, "start": 0.3, "speed": [1, 3], "up": 1.2, "size": [0.06, 0.14] } ]
}
```

Times are seconds from the effect's start. `size`, `radius` and heights are in squares and multiplied by the effect's `scale`. A **curve** is up to 4 keys `[share of life, value]`, or one number.
A **ramp** is up to 4 keys `[share of life, colour, strength]`; colours are names from the palette (`white bone corona bronze gold ember deepEmber ash slate void moon storm earth`, plus `force`: corona or ember,
by the effect's force) or `"#RRGGBB"`; strength above 1 blooms. Unknown fields are errors, so typing mistakes don't go unseen.

| Field | Default | Meaning |
|---|---|---|
| `shape` | `sprite` | `sprite` faces the camera · `decal` lies on the ground · `column` open cylinder standing on the ground · `dome` half sphere · `slash` crescent-shaped strip swept through an angle · `beam` strip from the effect's place to its `aim` · `soul` sprites that fly along a curve to `aim` |
| `texture` | `glow` | a cell of the atlas, see below |
| `blend` | `add` | `add` or `over` |
| `count`, `start`, `spread` | 1, 0, 0 | how many, when, and over how many seconds they are born |
| `loop` | false | reborn for as long as the effect lasts (standing effects such as a bounty) |
| `life` | [1, 1] | least and most seconds |
| `size`, `aspect` | [1,1], 1 | diameter, least and most; height divided by width |
| `grow`, `alpha`, `erode` | 1, 1, 0 | curves: size, opacity, and how far it is eaten away by noise (0 whole, 1 gone) |
| `color` | white | ramp |
| `from`, `radius`, `height` | `point`, 0, 0 | where they are born, at a height from 0 to `height`: `point`, `disc`, `ring`, `box` (the 3×3 or a square, half its side is `radius`), `sphere`, `line` (to `aim`), `path` (the points given with the effect, such as a ring's fighters); for the last two, `radius` scatters them |
| `speed`, `up`, `inward` | [0,0], 0, false | outwards speed, share that goes up, or towards the middle instead |
| `gravity`, `drag`, `swirl` | 0 | pull down (below 0 rises), braking, turning round the middle in radians a second |
| `wobble` | 0 | how far noise carries them, in squares |
| `stretch` | 0 | length along the flight, in shares of size per unit of speed. For a `soul`, the length of its tail in seconds |
| `angle`, `spin` | [0,0], [0,0] | degrees, degrees a second; for a `slash` the tilt of its plane |
| `arc`, `sweep` | 180, 0.15 | a slash's degrees, and the seconds it takes to run through them. A beam reaches its aim in `sweep` seconds. A beam with `inward` runs from where it is born (`ring`, `path` …) to the layer's own middle instead; with `sweep` below 0 it grows from the middle outwards. With `repeat` above 1 the head pulls the pattern along. `spark`, `streak` and `wisp` point ahead and don't repeat |
| `scroll` | [0, 0] | how fast the texture runs along a column, beam, slash or dome |
| `frames` | false | play the texture's frames over the life |
| `tall` | 1 | height of a column, and how much a dome or column widens to the top is `flare` (default 0) |
| `lift` | 0 | constant height above the ground |
| `edge` | 1 | how hot the rim of a hole burns where `erode` eats the shape; 0 for a cold edge |
| `heat` | 0 | curve: how strongly the heart of an `over` shape glows, for smoke with fire in it |
| `repeat` | 1 | how often the texture repeats round a column or dome, or along a beam or slash |
| `toward` | 0.3 | how far towards the camera a sprite is sorted, in shares of its size, so that it lies over a figure instead of being cut by it |
| `lean` | 0 | how far the flight leans towards `aim`, 0 to 1: sparks fly the way the blow goes. For `debris` too |
| `open` | 0.5 | where a column's top begins to fade, in shares of its height; 1 for a hard top |
| `tilt`, `snap`, `fall` | none, 0, 0.06 | a sprite that stands on its foot, like a fang or a slab: degrees `[from, to]` (90 upright, less leans to the middle, more leans outwards), the seconds after birth when it tips, and how many seconds the fall takes. In radians, `snap` in the place of `sweep`, `fall` in the place of `arc` |
| `run` | false | with `from` `path`: the pieces lie evenly along the closed line through the points. They are born over `spread` seconds from the far side of the ring towards the first point, so that two fires run round it and meet there. The first point is the fighter who closed the ring, the others follow in order. A sprite or decal with speed 0 lies along the line and points the way the fire runs |
| `bounce` | 0 | how much speed is kept when it hits the ground; 0 stays where it lands |

`debris`: small solid pieces with shadows: `model` (`chunk`, `shard`, `splinter`, `plate`), `count`, `start`, `life`, `speed`, `up`, `size`, `from`, `radius`, `spin`, `glow` (hot, cools down), `inward`. They fall, bounce once, lie and sink.
`lights`: at most 2 per effect; the renderer keeps the 6 strongest. They light ground, fighters and smoke, and with `loop` their `power` repeats. `camera` entries have `start`, `life` and `amount`: `shake` (squares, dies out with the square of what is left),
`push` (share of the distance, in within a quarter of its life and back), `hold` (a held beat, at most 0.12 s, slows the
stage's clock but never the match's), `dim` (the surroundings, 0 to 1, beyond `radius` squares, default 1.5; comes within a fifth of its life, goes in the last two fifths). `reads`: when the board has to be clear again, at most 1.2.

### Atlas

`Dots/Models/fx_shapes.ktx`, 2048², ASTC 4×4, 8 × 8 cells of 256, one thing in each channel: r shape, g inner heat, b what goes
last when it is eaten away, a light from above for smoke, dust and solid pieces (0.5 is neutral), or, for `crack crackWide rune wheel seal`, the distance to
the mark's edge (0.5 on it), which keeps marks sharp at any size. And `fx_noise.ktx`, 512², tiling, 4 different noises. Cell names and frames are in
`Dots/Effects/atlas.json`: `{"cells": {"glow": {"cell": 0}, "smoke": {"cell": 16, "frames": 16}, …}}`.
Cells: `glow spark dust ember flare streak ring ringThin crack crackWide scorch rune wheel seal husk fang slash slashThin petal shard feather veil chain wisp` and flipbooks `smoke` (16) `flame` (16) `burst` (8).

- `veil`: a curtain of light for columns and domes. `chain`: links that run along a beam. Both fill their cell and repeat (`"tile": true`). `wisp`: a soul, a bright head with two
  veils behind it.
- `spark streak wisp` point up, along their flight; `fang petal feather shard` stand with the tip up.
- **Marks draw themselves:** in the ground marks, b holds the order of drawing. An `erode` that runs from 1 to 0 draws them from the middle outwards, and from 0 to 1 wipes them away.

### Events

Times are when the file's own clock is 0. "Blow" is 0.40 after the tap on a skill, `BoardTiming.cast`.

| File | Time 0 | Place, aim |
|---|---|---|
| `land-vigil`, `land-brood` | with the move; the feet hit at 0.30. Clone's fighters: with their leap, at the blow and 0.09 apart | square |
| `ring-vigil`, `ring-brood` | 0.50 before the lines meet, so the beat is always at 0.50 | middle of the ring, `path` = its fighters, `scale` = its radius |
| `stone-vigil`, `stone-brood` | when stone starts to creep up a prisoner of that side; it is whole at 0.50 | square |
| `freed-vigil`, `freed-brood` | when a prisoner of that side comes back to life; the stone glows until 0.25 and is gone at 0.60 | square |
| `death-vigil`, `death-brood` | when a fighter leaves the board by a bomb or as Suicide: at the blow | square |
| `skill-clone` … `skill-suicide` | with the tap; the blow is at 0.40. `cast-vigil`, `cast-brood` play at the caster at the same time. Twist turns from 0.40 to 0.75 | target, `aim` = caster. Bomb and Twist: middle of the box. Clone: the first fighter, `path` = the new ones. Double: the last own fighter |
| `bounty`, `ghost` | loop, as long as the state lasts | square |
| `roar-vigil`, `roar-brood` | with a `roar` clip; the voice breaks out at 0.40. The giant and the lords breathe in longer, so theirs starts 0.40 into the clip | square, `aim` = where it looks |
| `soul-vigil`, `soul-brood` | 0.15 after the lines of a ring meet, 0.06 apart, one for each prisoner of that side (at most 8) | prisoner, `aim` = score at the top of the view |
| `win-vigil`, `win-brood` | 0.25 after the lines of the last ring meet | middle of the ring |
| `match-point` | 0.50 after the lines meet | square of the last move |
| `turn-lost` | when the time runs out | square of the last move |
| `open-match` | with the first picture of the match; the camera is down at 1.6 | middle of the board |
| `title`, `lord` | loop in the title scene and behind a lord | feet |
| `shatter` | when a statue or a wall breaks. Built in; a file replaces it | square |

Skills strike at `BoardTiming.cast`, 0.40 s after the tap: only then do the board's change, the blow's sound and its haptic show. Rules, input and
clocks don't wait, and a move that comes sooner shows the change at once. Ember never flickers (saturated red): pulses belong to corona or gold.

An event without a file has no effect, and nothing breaks. More files may be added as `<name>` + `-heavy`: used instead when 5 or more are taken at once, or for the winning ring.

### Numbers for the GPU

`FxLayer`, 16 × `float4`, one per drawn layer; the vertex id counts the corners and the instance id the particles. Filled in by `EffectLibrary` in Swift and by `tools/lookdev/`, in this order:

| | x | y | z | w |
|---|---|---|---|---|
| 0 `place` | x | height | z | scale |
| 1 `aim` | x | height | z | force 1 or 2 |
| 2 `clock` | age of the layer in seconds (from its `start`) | `spread` | life least | life most |
| 3 `kind` | shape 0–6 in the order above | seed 0…1 | count | flags: 1 loop, 2 over, 4 frames, 8 inward, 16 run |
| 4 `birth` | from 0–6 | radius | height | lift |
| 5 `motion` | speed least | speed most | up | gravity |
| 6 `drift` | drag | swirl | wobble | stretch |
| 7 `body` | size least | size most | aspect | tall |
| 8 `turn` | angle least | angle most | spin least | spin most (radians) |
| 9 `strip` | arc (radians); sprites: `fall` | sweep; sprites: `snap` | flare | cell (first) |
| 10 `sheet` | scroll x | scroll y | frames | strength 0…1 (Reduce Flashing, fading out early) |
| 11 `grow` | the values of its four keys | | | |
| 12 `times` | the times of those keys | | | |
| 13 `fade` | `edge` | `repeat` | `toward` | `bounce` |
| 14 `more` | `lean` | `open` | `tilt` from | `tilt` to |
| 15 `path` | first point in the path texture | how many | row of the ramp texture | brightness now |

Colours and the curves `alpha`, `erode` and `heat` come from the ramp texture `fxRamp` (`RGBA16Float`, 32 wide, two rows per layer of every file: first linear colour × strength with
alpha in a, then erode in r and heat in g). Texel 0 is share 0 and texel 31 is share 1. `path` points lie in `fxPath` (`RGBA32Float`, 256 wide, point i at (i mod 256, i / 256), xyz).

One draw call per layer, triangles, no culling, depth tested but not written, blending `one, oneMinusSourceAlpha`. Instances: `count`. Vertices: 6 for `sprite` and `decal`,
48 for `beam` and `soul`, 144 for `column` and `slash`, 1152 for `dome`. A curve is linear between its keys, and constant before the first and after the last. Unused keys repeat the last one.

```c
FxPoint placeFx(int vertexIndex, int particle, FxLayer layer, FX_ARGS);   // vertex stage
// Fragment stage, premultiplied. The slopes are dfdx(point.uv) and dfdy(point.uv).
float4 shadeFx(FxPoint point, FxLayer layer, float2 slopeX, float2 slopeY, FX_ARGS);
```

`FX_ARGS` is `WORLD_ARGS`, then the textures `fxShapes`, `fxNoise`, `fxRamp`, `fxPath`.

`BoardUniforms` carries the lights, after `pool`, all `float4`: `dim` (xy middle, z radius that stays clear, w 0…1 how dark the rest is), then `lamp0` … `lamp5`
(xyz place, w radius) and `tint0` … `tint5` (rgb colour × power now, w spare). Strongest first; the first lamp with radius 0 ends the list.

### Limits

- At most 24 effects and 120 layers at a time; the oldest rest phases go first. At most 6 000 sprites at high quality; `count` shrinks with quality.
- Overdraw decides the cost: few large smoke sprites (over 1 square: about 12 per effect), small everything else. Measure it with
  `render.mjs … --cost --size 393x852` and the camera at distance 15: one effect paints at most 3 screens, and only for a moment. `skill-bomb`, the heaviest, peaks at 2.6
  (8 with the camera at 7). Two thirds of that are empty parts of a cell, which cost one texture read; the rest two, or three where frames blend.
- Input never waits for an effect. A new move cuts everything older down to its rest phase.
- **Reduce Motion:** only decals, lights and slow glows, no camera, no debris, no clips. **Dim Flashing Lights** and photosensitivity: never more than
  three flashes a second, no full-screen flash, `strength` drops to 0.35 when the setting is on.
- The app keeps that count itself (`FlashLimit`). A flash is an `add` layer at least 0.8 squares wide that reaches full brightness within 0.2 s and is gone
  0.5 s later, or a light of power 4 or more; what strikes within 0.06 s is one flash. From the fourth in any second on, their `strength` is 0.35:
  landings give way first, then the smallest. A ring or a win never does, so keep each to three flashes a second.
- Never colour alone: what a skill did must be clear from bodies and shapes when the effect has gone.

## Clips

Every fighter has, besides `idle arrive brace strike cheer`:

| Clip | Length | Beats |
|---|---|---|
| `roar` | 1.6 s | wind-up, the voice breaks out at **0.40**, holds to 1.1, settles into idle |
| `cast` | 1.1 s | gathers, lets go at **0.40**, settles into idle |
| `strike2` | 0.8 s | another blow, hits at **0.40** |
| `flinch` | 0.5 s | hit at 0, back in idle at the end |
| `petrify` | 0.9 s | fights against the stone that climbs from the feet; last pose held for good, a statue worth looking at |
| `wake` | 1.0 s | starts in petrify's last pose, tears free at **0.25**, ends in idle |
| `die` | 1.1 s | falls, the body hits the ground at **0.70**; last pose held |
| `fidget` | 2–3 s | something this fighter does when bored; starts and ends in idle |

The giant and the lords have `idle` and `roar`. Missing clips fall back: `strike2` to `strike`, the rest to `idle`.

**The giant** (`brood/giant.py`) has more, for the Black Lake and the Last Hill. He has eyelids, so his eyes open without any help from the light.

| Clip | Length | Beats |
|---|---|---|
| `iceSleep` | 8 s, loop | on his back under the ice, eyes shut, one breath. Height 0 is the ice; his head is to the far side |
| `iceWake` | 3.2 s, from `iceSleep` into `iceWatch` | match point: a shiver at 0.3, eyes open by 1.3, the head has turned to the player at 2.15, his other palm meets the ice at 2.4. Backwards, he falls asleep again |
| `iceWatch` | 6 s, loop | he looks to one side and the other; a claw scrapes |
| `iceBreak` | 2.8 s, from `iceWatch`, holds | the Brood wins: fists and brow hit the ice at **0.80**, horns and one arm come through at **1.60** |
| `climb` | 4 s, ends in `hill` | claws on the far edge at 0.34 and 0.66, he looks at the field from 1.42 to 1.86, a foot on it at 2.28, his palms come down in their place at 2.72 and **3.12**. The edge is 0.53 behind his middle, 1.5 squares |
| `hill` | 6 s, loop | crouched on his palms; his head goes round the ring |
| `hillRoar` | 2.8 s, in and out of `hill` | the voice breaks out at 0.80 |
| `hillFlinch`, `hillFlinchRight` | 0.9 s, in and out of `hill` | a link closed: bitten from his left or his right at 0, glares back at 0.56 |
| `hillFall` | 3.2 s, from `hill`, holds | he rears at 0.22, reaches up until 1.35, sinks by 2.05 and is still at 2.40: stone climbs from 0.6 to 2.4, the raised hand last |

At 2.85 times his size he fills 3 × 3 squares on the hill; at 6.6 he lies under the whole lake, and with his middle at (0, 0.4) his eyes look out of its hole. Lengths above are in his own size.
