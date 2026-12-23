"""Builds the two walls: stumps of thick masonry that fill a square nearly from joint to joint, up to 1.3 tall.

    python3 wall.py <cache folder> <a or b> [--draft | --look <picture>]

Dressed stone runs round the outside, and rubble shows in the middle where the top has broken away. Only one corner or side
is tall, so that little of the square behind is hidden.
"""
import math
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, HERE + "/.."]
import bake  # noqa: E402
import export  # noqa: E402
import rig  # noqa: E402
import stone  # noqa: E402

WIDE, THICK = 0.9, 0.25
ROWS = [0.17, 0.27, 0.25, 0.24, 0.2, 0.2]


def broken_top(which, x, y):
    """How high the masonry still stands. x and y from -0.5 to 0.5."""
    if which == "a":  # one tall corner
        far = math.hypot(x + 0.36, y - 0.36)
        return 1.34 - 0.98 * min(1, max(0, far - 0.16) / 0.78) ** 0.75
    # A tall side that steps down along its length.
    return max(0.46, 1.34 - 0.55 * max(0, x + 0.12) / 0.6 - 2.7 * max(0, 0.22 - y)) if y > -0.1 else 0.46 + 0.22 * (x < -0.2)


def build(which, cache):
    rng = np.random.default_rng({"a": 7, "b": 24}[which])
    face = stone.material(cache, "rock_boulder_dry")
    blocks, z = [], 0.0
    for row, tall in enumerate(ROWS):
        wide = WIDE + (0.04 if row == 0 else 0)
        for side in range(4):
            # Each side owns one of its corners, in turn from row to row, so the stones lock into each other.
            left, right = (-wide / 2, wide / 2 - THICK) if row % 2 else (-wide / 2 + THICK, wide / 2)
            middle = left + (right - left) * rng.uniform(0.42, 0.6)
            for a, b in ((left, middle), (middle, right)):
                out = wide / 2 - THICK / 2
                along = (a + b) / 2
                turn = side * math.pi / 2
                x, y = along * math.cos(turn) + out * math.sin(turn), along * math.sin(turn) - out * math.cos(turn)
                top = broken_top(which, x, y) + rng.normal(0, 0.03)
                if z + tall * 0.6 > top:
                    continue
                last = z + tall * 1.5 > top
                size = (b - a - 0.008, THICK * rng.uniform(0.96, 1.03), tall - 0.006)
                slant = None
                if last and rng.random() < 0.6:
                    slant = [(rng.choice([-1, 1]) * rng.uniform(0.3, 0.9), rng.uniform(-0.2, 0.8), 0.9)]
                loose = 0.035 if last else 0.01
                blocks.append(stone.rock(f"block {len(blocks)}", size, (x, y, z + tall / 2), rng.normal(0, loose, 3) + (0, 0, turn), face, rng,
                                         wear=1.5 if last else 1.0, cuts=36, round_off=0.006, broken=slant))
        z += tall
    # The core: solid below, loose stones on top.
    hold = WIDE - THICK * 2
    for i in range(3):
        for j in range(3):
            x, y = (i - 1) * hold / 3, (j - 1) * hold / 3
            top = broken_top(which, x, y) - 0.1
            blocks.append(stone.rock(f"core {i}{j}", (hold / 3 + 0.05, hold / 3 + 0.05, top), (x, y, top / 2), (0, 0, 0), face, rng, 0.8, 16, 0.006))
    for i in range(46):
        x, y = rng.uniform(-0.3, 0.3, 2)
        s = 0.05 + 0.13 * rng.random() ** 1.7
        size = s * rng.uniform(0.6, 1.15, 3)
        at = (x, y, broken_top(which, x, y) - 0.09 + size[2] * 0.3)
        blocks.append(stone.rock(f"fill {i}", size, at, rng.uniform(-0.6, 0.6, 3) + (0, 0, rng.uniform(0, 6)), face, rng, 1.0, 14, 0.005))
    # A little of it lies in the joints.
    for i in range(12):
        side, along, s = rng.integers(0, 4) * math.pi / 2, rng.uniform(-0.45, 0.45), rng.uniform(0.02, 0.05)
        x, y = along * math.cos(side) + 0.475 * math.sin(side), along * math.sin(side) - 0.475 * math.cos(side)
        blocks.append(stone.rock(f"bit {i}", s * rng.uniform(0.7, 1.2, 3), (x, y, s * 0.25), rng.uniform(-1, 1, 3), face, rng, 0.4, 7, 0.003))
    return blocks


if __name__ == "__main__":
    cache, which = sys.argv[1:3]
    draft = "--draft" in sys.argv
    rig.reset()
    name = "wall-" + which
    high = build(which, cache)
    if "--look" in sys.argv:
        import look
        look.at(sys.argv[sys.argv.index("--look") + 1], high, [], (0, 0, 0.5), 2.1, 48, (600, 600))
        sys.exit()
    low = stone.shell(high, name, 3400)
    bake.unwrap([low], margin=0.003, angle=60)
    bake.bake([low], name, high=high, size=512 if draft else 1024, cage=0.025, rays=0.06, occlusion=8 if draft else 32)
    export.export_prop([low], f"{HERE}/../../../Dots/Models/{name}.unit", lods=[(3400, 100_000), (1300, 200), (420, 80)])
