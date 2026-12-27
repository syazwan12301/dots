"""Builds slab*.unit, one square of the field broken loose: it falls when ground gives way, and the islands of the map are laid with it.

    python3 slab.py

It wears the ground's own textures. Its top spans one step around the origin at height 0, and its UVs continue the floor once the
shader adds the square it came from, divided by 8. A dressed course runs round it, and torn rock hangs below.
"""
import os
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE + "/..")
import unitfile  # noqa: E402

HALF = 0.496      # a hair of a joint, so that neighbours don't flicker where they meet
COURSE = 0.40     # how deep the dressed stone reaches
TILES = 8         # squares across the ground's textures
# Points on each side and rings of rock below the course.
LEVELS = [((5, 2), 100_000), ((3, 2), 90), ((2, 1), 36)]
# Seed, how deep the rock hangs, how far its tip is off the middle, how fast it narrows.
SHAPES = {"slab": (4, 1.22, (0.08, -0.05), 1.0), "slab-b": (11, 0.88, (-0.14, 0.10), 0.6), "slab-c": (27, 1.42, (-0.06, -0.12), 1.2)}


def around(points, table):
    """Reads one row of chance values at places along the rim, so that every level of detail has the same outline."""
    n = table.shape[-1]
    at = points * n
    low = np.floor(at).astype(int)
    return table[low % n] * (1 - at % 1) + table[(low + 1) % n] * (at % 1)


def rings(per_side, rock, seed, deep, tip, narrow):
    """Loops of points from the top down, and the tip."""
    rng = np.random.default_rng(seed)
    chance = rng.uniform(-1, 1, (12, 20))
    count = per_side * 4
    s = np.arange(count) / count
    side, along = np.arange(count) // per_side, (np.arange(count) % per_side) / per_side
    # Joints between corners aren't evenly spaced.
    along = along + np.where(along > 0, 0.05 * around(s, chance[0]), 0)
    ends = np.array([(-1, 1), (1, 1), (1, -1), (-1, -1)], float) * HALF
    rim = ends[side] * (1 - along[:, None]) + ends[(side + 1) % 4] * along[:, None]
    corner = np.where(np.arange(count) % per_side == 0, 1.0, 0.0)

    def loop(wide, y, shift=0.0):
        flat = rim * np.reshape(wide, (-1, 1)) + np.outer(np.full(count, shift), tip)
        return np.column_stack([flat[:, 0], np.broadcast_to(y, count), flat[:, 1]])

    chip = np.clip(around(s, chance[1]) - 0.45, 0, 1)
    loops = [loop(1 - 0.03 - 0.16 * chip, 0.0),
             loop(1 - 0.02 * chip, -0.03 - 0.16 * chip),
             loop(1 - 0.025 * np.abs(around(s, chance[2])), -COURSE + 0.05 * around(s, chance[3])),
             loop(0.90 - 0.05 * corner + 0.05 * around(s, chance[4]), -COURSE - 0.05 + 0.06 * around(s, chance[5]))]
    for k in range(rock):
        t = (k + 1) / (rock + 1)
        wide = 0.92 * (1 - t ** (1.5 / narrow)) + 0.10 - 0.10 * corner * (1 - t)
        ragged = around(s, chance[6 + k]) * (0.10 + 0.08 * t)
        fall = -COURSE - (deep - COURSE) * t * (1 + 0.45 * around(s, chance[8 + k]))
        loops.append(loop(wide + ragged, fall, t))
    return loops, np.array([tip[0], -deep, tip[1]]), side


def build(per_side, rock, shape):
    loops, point, side = rings(per_side, rock, *shape)
    count = len(side)
    corners, maps = [], []

    def add(a, b, c, uv):
        corners.append((a, b, c))
        maps.append((uv(a), uv(b), uv(c)))

    top = lambda p: ((p[0] + 0.5) / TILES, (p[2] + 0.5) / TILES)
    middle = np.zeros(3)
    for k in range(count):
        n = (k + 1) % count
        add(middle, loops[0][k], loops[0][n], top)

        def wall(p, k=k):
            # Each side shows the face of another stone, and stays clear of the joints round it.
            x = [p[0], -p[2], -p[0], p[2]][side[k]]
            return (side[k] + 1.5 + 0.92 * x) / TILES, (2.06 - 0.60 * p[1] * (1 if p[1] > -COURSE else 0.95)) / TILES

        for upper, lower in zip(loops, loops[1:]):
            add(upper[k], lower[k], upper[n], wall)
            add(upper[n], lower[k], lower[n], wall)
        add(loops[-1][k], point, loops[-1][n], wall)
    return np.array(corners), np.array(maps)


def level(corners, maps):
    """Flat faces with their own normals: broken stone has no soft edges."""
    a, b = corners[:, 1] - corners[:, 0], corners[:, 2] - corners[:, 0]
    normal = np.cross(a, b)
    normal /= np.linalg.norm(normal, axis=1, keepdims=True)
    # v grows downwards in a texture, and green points up.
    p, q = (maps[:, 1] - maps[:, 0]) * (1, -1), (maps[:, 2] - maps[:, 0]) * (1, -1)
    turned = p[:, 0] * q[:, 1] - p[:, 1] * q[:, 0]
    tangent = (a * q[:, 1:] - b * p[:, 1:]) * np.sign(turned)[:, None]
    tangent -= normal * (tangent * normal).sum(1, keepdims=True)
    tangent /= np.maximum(np.linalg.norm(tangent, axis=1, keepdims=True), 1e-9)
    out = np.zeros(corners.shape[:2], unitfile.VERTEX)
    out["position"], out["uv"] = corners, maps
    out["normal"] = np.rint(unitfile.octahedral(normal) * 32767)[:, None]
    out["tangent"] = unitfile.pack_tangents(tangent, np.where(turned < 0, -1.0, 1.0))[:, None]
    out["weights"][..., 0] = 255
    vertices, index = np.unique(out.reshape(-1), return_inverse=True)
    return vertices, index.reshape(-1, 3)


def make(name, folder):
    parts, levels, start = [], [], 0
    for (per_side, rock), height in LEVELS:
        vertices, index = level(*build(per_side, rock, SHAPES[name]))
        parts.append(vertices)
        levels.append((index + start, height))
        start += len(vertices)
    vertices = np.concatenate(parts)
    p = vertices["position"]
    unitfile.write(f"{folder}/{name}.unit", vertices, levels, [], [], None, None, {"min": p.min(0), "max": p.max(0)}, {})
    print(name, "/".join(str(len(i)) for i, _ in levels), "triangles, from", p.min(0).round(2), "to", p.max(0).round(2))


if __name__ == "__main__":
    for shape in SHAPES:
        make(shape, os.path.normpath(HERE + "/../../../Dots/Models"))
