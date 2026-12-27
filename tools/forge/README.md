# Forge

Makes every model and texture in the game from scripts. `example.py` is a complete fighter in 100 lines: copy it.
Run scripts with `nice python3 <script>` (Blender is the Python module `bpy`, no window). Two threads at most.

```python
import sys; sys.path.insert(0, "<repo>/tools/forge")
import rig, bake, export

rig.reset()                                        # empty scene, 30 fps, 2 threads
arm = rig.skeleton(rig.HUMANOID, height=1.0)       # or rig.QUADRUPED; or your own dictionary of bones
```

**Space.** Model in the game's size: 1 unit = 1 step, z up, feet at z = 0, facing **-y**, its left is +x. The exporter turns
that into y up, facing +z. Everything inside a circle of radius 0.45; 0.95–1.15 tall, horns to 1.25.
**Closed surfaces.** The back of a face isn't drawn: cloth, wings and straps need two sides (a Solidify modifier does it). `check.py` measures
open edges; those hidden inside the body don't matter.

**Skeleton.** `skeleton(template, height, move, extra, leave_out)`. `move={"thigh.L": (head, tail)}` or a function of (x, y, z) fits
the joints to your body; `extra={"cloak.1": ("chest", head, tail)}` adds bones. Give left sides only (`.L`), the right mirrors them.
40 bones at most. Weapons hang on `prop.R` / `prop.L`. Put joints inside the mesh before you bind.

**Weights.** `rig.bind(mesh, arm)` for skin and cloth; `skip=` names bones that must not pull at it. `rig.bind_rigid(mesh, arm, "head")` for
helmets, plates, weapons, horns, teeth. Every mesh needs one of the two.

**Clips.** `rig.clip(arm, name, seconds, keys, loop, layer, planted)`. A key is `(time, pose)` or `(time, pose, ease)`: `"in"` gathers speed
into a blow, `"out"` settles. A pose is `{bone: (x, y, z)}` in degrees about the *figure's* axes, whatever the bone's own axes are:
x tips forward (a hanging arm swings back, so lift it with a **negative** x), y tips to its left, z turns to its left. Children follow parents.
Also `"move:hips": (x, y, z)`, `"at:foot.L": (x, y, z)` (ankle there, the knee bends), `"at:hand.R"`, and
`"grip:hand.L": ("prop.R", (x, y, z))` for a second hand on a shaft. Feet stay where they stand at rest unless a pose moves them.

| Clip | Length | Must |
|---|---|---|
| `idle` | 3–4 s, loop | feet still |
| `arrive` | 0.7 s | start in the air or far off; feet or claws hit the ground at **0.30 s** |
| `brace` | 0.4 s | hold its last frame |
| `strike` | 0.6 s | the blow lands at **0.30 s** |
| `cheer` | 1–4 s, loop | |
| `roar` | 1.6 s (giant and lords 2.5–3 s) | the voice breaks out at **0.40 s** (0.80 s) |
| `cast` | 1.1 s | lets go at **0.40 s** |
| `strike2` | 0.8 s | another blow, lands at **0.40 s** |
| `flinch` | 0.5 s | hit at 0: the first frames are the fastest |
| `petrify` | 0.9 s | hold its last frame for good: a statue |
| `wake` | 1.0 s | start in petrify's last pose, tear free at **0.25 s** |
| `die` | 1.1 s | hit the ground at **0.70 s**, hold its last frame |
| `fidget` | 2–3 s | |

All but `brace`, `petrify` and `die` end in idle's first pose, and all but `arrive`, `flinch` and `wake` start in it. A loop's last frame
repeats its first (done for you). Reach: 0.45 from the middle, 0.70 in `strike strike2 roar cast wake die`; head up to 1.50 high,
a raised weapon to 1.90. What each clip is
for: `docs/EFFECTS.md`.

**Weight.** What makes a clip good, all of it in `rig.py`:
- Eases, the third item of a key: `in out linear`, `whip` (a heavy limb; jaws snapping), `burst` (a roar breaking out), `heavy` (huge, slow to
  start), `over`, `settle`, `stay`. Wind up slowly, strike in two or three frames, then hold.
- `delay={"chest": .02, "head": .07, "hand.R": .15}`: joints follow one after another. Costs nothing, gains the most.
- `springs={"tail.1": rig.spring(2, .3, .6), "cloak.1": rig.spring(1.6)}`: cloth, tails and spines hang on behind, swing through and settle,
  worked out and baked. They don't sink into the ground.
- `layer=rig.layers(rig.breath(1.8), rig.tremble(.2, .7, 2), rig.voice(.4, 1.1, open=28))`: breathing also over holds, strain, a roaring jaw.
- `begin=rig.last(petrify)`, `end=rig.first(idle)`: exact joins, blended over `blend` seconds.
- Raise an arm forward with x and then spread it with **z**: turns are about the figure's axes, x first.

- A hand that carries weight stays on its spot with `"at:hand.L"`, and flat on the ground if `planted` names it. `brood/giant.py` has `limbs(…)` for
  steps and grips.

`brood/roars.py` shows all of it in one performance.

**Only the clips changed?** `python3 tools/forge/reclip.py brute --only roar --strip roar out.png` puts them into the finished model in seconds and
draws eight moments, large and at the size of play (`--at 0,.4,.7` picks them; `--turn 40 --tilt 80` looks from the side and from low down).

**Only the levels of detail changed?** `python3 tools/forge/relod.py giant` makes them from the first one, in seconds, with all clips, and adds the small
parts that the model's module makes in `parts(level)`, such as eyelids. The first level and the textures stay as they are.

**Textures.** Use any Blender nodes that end in a Principled BSDF.
`bake.unwrap(low)` gives all meshes one shared UV map (`ob["uv_scale"] = 2` for a sharper face; `keep=True` only packs yours). Then
`bake.bake(low, "brute", high=[detailed meshes], cage=0.02, rays=0.05)` writes `assets/textures/brute_color.png` (alpha = emission strength,
0–1), `_normal.png` and `_orm.png`. Without `high` it bakes the low meshes' own materials. 15 s at 512² for a small figure; expect a minute or two at 1024².
Unwrap before you bake, and don't touch the UVs after.

**Export.** `export.export_unit(meshes, arm, {"idle": action, …}, "<repo>/Dots/Models/brute.unit", sockets={"core": ("chest", (x, y, z))})`, or
`export.export_prop(meshes, path)`. It triangulates, applies modifiers, keeps the four strongest weights, makes tangents and three levels of
detail (9k / 3k / 800 triangles; props 1500 / 500 / 150; change with `lods=[(triangles, maxHeightInPixels), …]`). On a phone in play a
fighter is about 90 pixels tall and uses the **middle** one: judge that. The big one is for close-ups.

**Then**

```sh
python3 tools/forge/pack.py brute                                      # PNG -> ASTC in KTX, with mipmaps, into Dots/Models
python3 tools/forge/check.py --sheet /tmp/sheet.png Dots/Models/brute.unit   # rules, and all clips in one picture
python3 tools/forge/check.py                                           # everything that ships
```

`pack.py` also takes `noise.png`, `detail.png` and `sky.png`, which hold plain numbers. All `prop-*` models share the textures `props_*`, all
`arch-*` share `arch_*`, all `debris-*` share `debris_*`, and `slab*` wears the ground's own.

**Debris.** `debris.py` makes the pieces that fly when something breaks: 1 long, middle at the origin, 60–200 triangles, one level of detail.
They are cold: the mask in the colour's alpha is 0, and an effect's `glow` adds the heat, which cools.

`unitfile.py` (Python) and `unit.js` (JavaScript) read `.unit` files. List every source in `docs/CREDITS.md`.
