"""The key art: the Vigil's line holds against the Brood, with the giant behind.

    python3 tools/icon/keyart.py <folder> [share of the full size, 0...1]

Writes keyart.png (3840 x 2160) and keyart-phone.png (1290 x 2796): one scene of the game's own
models, drawn by tools/lookdev with the game's own light. Upper left in the wide picture, and above
and below the battle in the tall one, there is quiet space for the title.
Places are in squares, x to the right and z towards us. Turns are in degrees; 90 looks right."""
import json
import random
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

LOOKDEV = Path(__file__).resolve().parents[1] / "lookdev/render.mjs"
luck = random.Random(7)
giants, props = [], []


def stand(name, x, z, turn, clip="idle", at=1.0, scale=1.05, force=1, height=0.0, loose=0.0):
    giants.append(dict(
        name=name, at=[x + luck.uniform(-loose, loose), z + luck.uniform(-loose, loose), height],
        turn=turn + luck.uniform(-100, 100) * loose, scale=scale, force=force, clip=clip, time=at,
        linked=force - 1, seed=luck.random()))


def beast(name, x, z, turn, clip="idle", at=1.0, scale=1.1, **more):
    stand(name, x, z, turn, clip, at, scale, 2, **more)


def prop(name, x, z, turn=0, scale=1.0):
    props.append(dict(name=name, at=[x, z, 0], turn=turn, scale=scale))


# The duel, clear against the fire.
stand("veteran", -0.5, 0.95, 92, "strike", 0.15, 1.12)
beast("brute", 1.12, 0.55, -78, "strike", 0.15, 1.32)

# The line of light runs from the near left into the depth, and the shieldbearers stand on it.
LINE = [(-4, 2), (-3, 1), (-2, 0), (-2, -1), (-1, -2), (-1, -3), (0, -4), (0, -5), (1, -6), (1, -7), (2, -8)]
BRACE, RAISE, STRIKE = ("brace", 0.4), ("strike", 0.17), ("strike", 0.3)
for (x, z), act in zip(LINE[1:], (BRACE, BRACE, RAISE, BRACE, STRIKE, BRACE, RAISE, BRACE, BRACE, RAISE)):
    stand("shieldbearer", x, z, 102, *act, loose=0.07)
# As lookdev stores a ring's border: 2 joins a square to the one nearer to us, 8 to the one nearer and left.
border = [[x, z, 0, 0, 2 if LINE[i][0] == x else 8] for i, (x, z) in enumerate(LINE[1:])]

for i, (x, z) in enumerate([(-3.9, -0.1), (-3.0, -1.1), (-2.3, -2.2), (-1.9, -3.5), (-1.1, -4.6), (-0.7, -6.0), (0, -7.3)]):
    stand("halberdier", x, z, 100, *(BRACE, RAISE, ("idle", 1.3))[i % 3], loose=0.09)
for name, x, z in (("veteran", -4.6, -1.6), ("shieldbearer", -3.9, -3.0), ("halberdier", -3.2, -4.4), ("veteran", -2.6, -5.8),
                   ("halberdier", -1.9, -7.3), ("halberdier", -5.4, -3.4), ("shieldbearer", -4.7, -5.2)):
    stand(name, x, z, 100, at=luck.uniform(0, 3), loose=0.08)

beast("ravener", 0.45, -1.9, -76, "strike", 0.3)
beast("ravener", 1.35, -2.9, -78, "arrive", 0.14)
beast("maw", 0.55, -3.35, -66, "cheer", 0.9)
beast("brute", 1.35, -4.3, -72, "strike", 0.17, 1.2)
beast("ravener", 2.75, 1.2, -70, "strike", 0.12)
beast("maw", 2.35, -1.05, -60, "cheer", 1.1, 1.15)
beast("ravener", 3.1, -0.1, -68, at=2)
beast("brute", 3.2, -2.2, -62, at=1.7, scale=1.25)
for i in range(24):
    column, row = i % 6, i // 6
    beast(("ravener", "brute", "maw", "ravener", "brute")[i % 5], 2.1 + column + row * 0.3, -4.0 - row * 1.7, -58,
          at=i * 0.37, scale=1.15, loose=0.3)

prop("arch-gate", -13.5, -13, 28)
prop("arch-columns", 16, -15, -20)
prop("arch-standard", -6.3, -7.5, -70, 0.8)
for name, x, z, turn in (("shield", -1.5, 2.3, 30), ("sword", 0.1, 1.75, 80), ("helmet", 0.75, 2.0, 10), ("bones", 1.7, 2.2, 50),
                         ("rubble", 2.9, 1.9, 0), ("arrows", -0.2, -0.4, 20)):
    prop(f"prop-{name}", x, z, turn)

# The title scene's light. Just under 1, `hero` leaves the near monsters an edge of firelight.
SCENE = dict(
    hero=[0.972, 1, 0, 0], mood=[1, 0.62, 0.36, 1], mood2=[0.3, 0.4, 0.56, 0.35], sun=[-0.45, 0.3, -0.84, 0.5],
    time=9, giants=giants, props=props, ground=border)
# The size of each picture, where the giant stands in it, and the camera.
PICTURES = {
    "keyart": ((3840, 2160), dict(x=3.3, scale=14.6, height=-5.25), dict(center=[-0.45, -1.0], height=0.95, distance=5.4, tilt=86, yaw=9, tangent=0.42)),
    "keyart-phone": ((1290, 2796), dict(x=2.0, scale=19, height=-6.4), dict(center=[0.05, -1.0], height=1.0, distance=5.9, tilt=87, yaw=0, tangent=0.72)),
}


def glow(path):
    """The game's bloom is a fixed number of pixels wide, thin at this size. This adds the wide part."""
    light = (np.asarray(Image.open(path).convert("RGB"), np.float32) / 255) ** 2.2
    strong = light * np.clip((light.max(2, keepdims=True) - 0.22) / 0.5, 0, 1)
    for size, share in ((0.0024, 0.10), (0.008, 0.09), (0.024, 0.08)):
        spread = np.stack([gaussian_filter(strong[..., k], size * light.shape[1]) for k in range(3)], 2)
        light = 1 - (1 - light) * (1 - np.clip(spread * share, 0, 1))
    Image.fromarray((np.clip(light, 0, 1) ** (1 / 2.2) * 255 + 0.5).astype(np.uint8)).save(path, optimize=True)


if __name__ == "__main__":
    folder, share = Path(sys.argv[1]).resolve(), float(sys.argv[2]) if len(sys.argv) > 2 else 1
    for name, (size, seat, camera) in PICTURES.items():
        beast("giant", seat["x"], -27, -8, scale=seat["scale"], height=seat["height"])
        state, out = folder / f"{name}.json", folder / f"{name}.png"
        state.write_text(json.dumps(dict(SCENE, camera=camera, size=[round(side * share) for side in size])))
        subprocess.run(["node", str(LOOKDEV), str(state), str(out)], check=True)
        state.unlink()
        giants.pop()
        glow(out)
