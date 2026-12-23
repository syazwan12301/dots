"""Builds the two walls: slabs of ruined masonry, 1.3 tall.

    python3 wall.py <cache folder> <a or b> [--draft]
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

WIDTH, DEPTH = 0.86, 0.42
# Rows from the ground up: height, how thick, and which share of the width still stands (left, right).
ROWS = {
    "a": [(0.17, 1.16, 0, 1), (0.3, 1.0, 0, 1), (0.27, 1.0, 0, 1), (0.29, 0.98, 0, 0.8), (0.25, 0.96, 0, 0.5)],
    "b": [(0.17, 1.16, 0, 1), (0.27, 1.0, 0, 1), (0.31, 1.0, 0, 1), (0.26, 0.98, 0.28, 1), (0.27, 0.96, 0.55, 1)],
}


def build(which, cache):
    rng = np.random.default_rng({"a": 7, "b": 23}[which])
    face = stone.material(cache, "rock_boulder_dry")
    blocks, z = [], 0.0
    for level, (tall, thick, left, right) in enumerate(ROWS[which]):
        # Long and short stones in turn, so no joint stands over another.
        span = WIDTH * (1.05 if level == 0 else 1)
        cuts = [0.0, *([0.4] if level % 2 else [0.64]), 1.0]
        cuts = [c + (rng.normal(0, 0.03) if 0 < c < 1 else 0) for c in cuts]
        for a, b in zip(cuts, cuts[1:]):
            a, b = max(a, left), min(b, right)
            if b - a < 0.12:
                continue
            top = (left, right) != (0, 1) or level == 2
            # Where the row ends in the open, its last stone is split.
            open_side = b == right < 1 or a == left > 0
            split = [(1 if right < 1 else -1, 0, 0.8)] if open_side else None
            size = ((b - a) * span - 0.008, DEPTH * thick * rng.uniform(0.95, 1.05), tall - 0.006)
            at = (((a + b) / 2 - 0.5) * span, rng.normal(0, 0.009), z + tall / 2)
            turn = rng.normal(0, 0.012 if not top else 0.03, 3) + (0, 0, rng.normal(0, 0.03))
            blocks.append(stone.rock(f"block {len(blocks)}", size, at, turn, face, rng, wear=1.6 if top else 1.0,
                                     cuts=40, round_off=0.006, broken=split))
        z += tall
    # A fallen stone leans on the low side, with bits round the foot.
    core = stone.rock("core", (WIDTH * 0.7, DEPTH * 0.7, 0.8), (0, 0, 0.4), (0, 0, 0), face, rng, 0.3, 10)
    blocks.append(core)
    side = 1 if which == "a" else -1
    blocks.append(stone.rock("fallen", (0.3, 0.2, 0.17), (side * 0.25, -0.29, 0.08), (0.3, 0.16, 0.45 * side), face, rng, 1.3, 26, 0.006,
                             [(side, 0.3, 0.4)]))
    blocks.append(stone.rock("fallen 2", (0.19, 0.15, 0.12), (-side * 0.2, 0.3, 0.05), (0.2, -0.3, 1.0), face, rng, 1.2, 20, 0.005))
    inside = lambda x, y, s: math.hypot(x, y) > 0.455 - s / 2 or (abs(y) < DEPTH / 2 and abs(x) < WIDTH / 2)
    blocks += stone.rubble(rng, face, 22, (0.44, 0.4), 0.025, 0.085, inside)
    return blocks


if __name__ == "__main__":
    cache, which = sys.argv[1:3]
    draft = "--draft" in sys.argv
    rig.reset()
    name = "wall-" + which
    high = build(which, cache)
    low = stone.shell(high, name, 3000)
    bake.unwrap([low], margin=0.003, angle=60)
    bake.bake([low], name, high=high, size=512 if draft else 1024, cage=0.025, rays=0.06, occlusion=8 if draft else 24)
    export.export_prop([low], f"{HERE}/../../../Dots/Models/{name}.unit", lods=[(3000, 1e9), (1100, 170), (380, 70)])
