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

`arrive` and `strike` should end in idle's first pose, and `brace` and `strike` start from it. A loop's last frame repeats its first (done for you).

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

`pack.py` also takes `noise.png`, `detail.png` and `sky.png`, which hold plain numbers. All `prop-*` models share the textures `props_*`, and all
`arch-*` share `arch_*`.

`unitfile.py` (Python) and `unit.js` (JavaScript) read `.unit` files. List every source in `docs/CREDITS.md`.
