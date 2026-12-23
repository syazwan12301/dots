"""Builds the far pieces: a ruined gate, broken columns, a leaning banner and a dead tree. One shared set of textures.

    python3 ruins.py <cache folder> [--look <picture>] [--draft] [names]

They are modelled small, like the walls, and grown on export (GROW), so the stone keeps its grain.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils import noise as waves

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, HERE + "/.."]
import bake  # noqa: E402
import export  # noqa: E402
import rig  # noqa: E402
import stone  # noqa: E402
from props import grime, lighten, mesh, paint, place, tube, unfold  # noqa: E402

CACHE = sys.argv[1]
GROW = 3.2


def gate(rng):
    """Two piers and most of a pointed arch, the right shoulder fallen."""
    face = stone.material(CACHE, splash=0.05)
    out, half, thick = [], 0.42, 0.32
    for side in (-1, 1):
        z = 0.0
        for row in range(5 if side < 0 else 4):
            tall = rng.uniform(0.15, 0.19)
            wide = 0.42 if row == 0 else 0.34
            gone = row == 3 and side > 0
            cuts = [0, 1] if row % 2 else [0, rng.uniform(0.4, 0.6), 1]
            for a, b in zip(cuts, cuts[1:]):
                size = ((b - a) * wide - 0.006, thick * (1.2 if row == 0 else 1) * rng.uniform(0.95, 1.05), tall - 0.005)
                x = side * (half + 0.16) + ((a + b) / 2 - 0.5) * wide
                out.append(stone.rock(f"pier {side} {row}", size, (x, rng.normal(0, 0.006), z + tall / 2), rng.normal(0, 0.012, 3), face, rng,
                                      1.3 if gone else 0.9, 30, 0.006, [(1, 0, 0.7)] if gone else None))
            z += tall
        if side < 0:
            left = z
    # A pointed arch: each half is part of a circle round the foot of the other side.
    radius, start = half * 2 + 0.0, left - 0.06
    for side, last in ((-1, 6), (1, 2)):
        steps = 6
        for k in range(last):
            a = math.radians(60) * (k + 0.5) / steps
            x = -side * half + side * (radius + 0.12) * math.cos(a)
            z = start + (radius + 0.12) * math.sin(a)
            if side > 0:
                z -= 0.12
            arc = (radius + 0.12) * math.radians(60) / steps
            size = (0.25 * rng.uniform(0.93, 1.08), thick * rng.uniform(0.92, 1.04), arc + 0.006)
            out.append(stone.rock(f"arch {side} {k}", size, (x, 0, z), (0, -side * a, 0), face, rng, 1.0, 26, 0.006,
                                  [(0.1, 0, 1)] if (side > 0 and k == last - 1) else None))
    # Masonry still clinging to the tall side.
    for k, (x, z, w) in enumerate([(-0.73, left + 0.08, 0.17), (-0.71, left + 0.25, 0.2), (-0.62, left + 0.42, 0.24)]):
        out.append(stone.rock(f"spandrel {k}", (w, thick * 0.9, 0.165), (x, 0, z), rng.normal(0, 0.02, 3), face, rng, 1.4, 26, 0.006,
                              [(-0.5, 0, 0.8)] if k == 2 else None))
    for k, (x, y, s) in enumerate([(0.3, -0.24, 0.2), (0.74, -0.2, 0.17), (0.08, 0.2, 0.15), (0.52, -0.3, 0.12)]):
        out.append(stone.rock(f"fallen {k}", (s, s * 0.8, s * 0.7), (x, y, s * 0.28), rng.uniform(-0.5, 0.5, 3), face, rng, 1.2, 22, 0.006))
    return out + stone.rubble(rng, face, 14, (0.9, 0.36), 0.03, 0.08), "shell"


def columns(rng):
    """Three columns of a lost hall: one tall, one stump, one lying in pieces."""
    face = stone.material(CACHE, splash=0.05)

    def drum(name, at, turn, radius, tall, broken=False):
        around, up = 96, 36
        points, faces = [], []
        seed = Vector(rng.uniform(-40, 40, 3))
        slope = rng.uniform(0.3, 0.9), rng.uniform(0, 6.28)
        for j in range(up + 1):
            t = j / up
            for i in range(around):
                a = 2 * math.pi * i / around
                flute = 0.045 * abs(math.sin(a * 8)) ** 0.7
                edge = 1 - 0.03 * math.exp(-min(t, 1 - t) * tall / 0.006)
                p = Vector((math.cos(a), math.sin(a), 0)) * radius * (0.955 + flute) * edge
                p.z = t * tall
                if broken:
                    top = tall * (0.75 + 0.3 * slope[0] * math.cos(a - slope[1])) + waves.fractal(Vector((p.x, p.y, 0)) * 16 + seed, 1, 2, 4) * 0.03
                    p.z = min(p.z, top)
                chip = min(max(0, waves.fractal(p * 9 + seed, 0.8, 2.2, 3) - 0.3) * 0.2, 0.012)
                p -= Vector((math.cos(a), math.sin(a), 0)) * (chip + waves.noise(p * 30 + seed) * 0.002)
                points.append(p)
        for j in range(up):
            for i in range(around):
                a, b = j * around + i, j * around + (i + 1) % around
                faces.append((a, b, b + around, a + around))
        for ring, flip in ((0, True), (up, False)):
            middle = sum((points[ring * around + i] for i in range(around)), Vector()) / around
            if broken and not flip:
                middle.z += 0.01
            points.append(middle)
            for i in range(around):
                a, b = ring * around + i, ring * around + (i + 1) % around
                faces.append((b, a, len(points) - 1) if flip else (a, b, len(points) - 1))
        ob = mesh(name, points, faces, face)
        shade = float(np.clip(rng.normal(1, 0.14), 0.7, 1.35))
        ob.data.color_attributes.new("tone", "FLOAT_COLOR", "POINT").data.foreach_set("color", [shade, shade, shade, 1] * len(points))
        ob.location, ob.rotation_euler = at, turn
        return ob

    out = []
    for n, (x, y, drums) in enumerate([(-0.46, 0.05, 4), (0.12, 0.12, 1)]):
        out.append(stone.rock(f"plinth {n}", (0.33, 0.33, 0.09), (x, y, 0.04), (0, 0, 0.03), face, rng, 0.9, 30, 0.006))
        z = 0.085
        for k in range(drums):
            tall = rng.uniform(0.27, 0.32)
            out.append(drum(f"drum {n}{k}", (x + rng.normal(0, 0.004), y, z), (0, rng.normal(0, 0.008), rng.uniform(0, 1)), 0.115 - k * 0.003, tall, k == drums - 1))
            z += tall - 0.002
    for k, (x, y, turn) in enumerate([(0.3, -0.24, 0.2), (0.62, -0.13, 0.42)]):
        out.append(drum(f"lying {k}", (x, y, 0.095), (0, math.radians(91), turn), 0.112, 0.27, k == 1))
    return out + stone.rubble(rng, face, 16, (0.75, 0.4), 0.025, 0.09), "shell"


def standard(rng):
    """A tall war banner, leaning, its cloth in rags."""
    wood = paint("mast", (0.085, 0.066, 0.05), 0.85, 0, 0.35, (1, 1, 0.3), tint=(1, 1, 1), amount=0.6, low=0.05)
    iron = paint("spear", (0.17, 0.17, 0.175), 0.5, 0.8, 0.3, tint=(1, 1, 1), amount=0.2, low=0.02, rust=(0.06, 0.033, 0.018))
    cloth = bpy.data.materials.new("rags")
    cloth.use_nodes = True
    nodes = cloth.node_tree.nodes
    dye = nodes.new("ShaderNodeVertexColor")
    dye.layer_name = "dye"
    cloth.node_tree.links.new(dye.outputs[0], nodes["Principled BSDF"].inputs["Base Color"])
    nodes["Principled BSDF"].inputs["Roughness"].default_value = 0.95
    grime(cloth, amount=0.35, low=0.0)
    wide, long, points, tones, keep = 60, 120, [], [], []
    for j in range(long + 1):
        for i in range(wide + 1):
            u, v = i / wide - 0.5, j / long
            here = Vector((u * 5, v * 6, 2.2))
            blow = v ** 1.3
            y = math.sin(u * 15 + waves.noise(here * 0.6) * 3) * (0.012 + 0.02 * v) + waves.noise(here) * 0.05 * blow - 0.12 * blow ** 2
            points.append(Vector((u * 0.42 * (1 - 0.18 * v) + 0.07 * blow, y - 0.03, 1.32 - v * 0.86)))
            worn = 0.75 + waves.fractal(here * 6, 1, 2, 4) * 0.45
            ring = math.hypot(u * 0.42, (v - 0.34) * 0.86)
            shine = abs(ring - 0.115) < 0.016 or 0.5 - abs(u) < 0.04
            tones.append([*(np.array([0.3, 0.26, 0.19]) if shine and worn > 0.5 else np.array([0.045, 0.052, 0.066])) * max(0.4, worn), 1])
            tear = waves.fractal(Vector((u * 9, v * 2.5, 8)), 1, 2, 4)
            keep.append(v < 0.66 + 0.3 * (0.5 + 0.5 * math.sin(u * 19 + 1)) + tear * 0.2 and abs(u) < 0.485 + tear * 0.05
                        and not (waves.noise(Vector((u * 11, v * 13, 6))) > 0.55 and v > 0.25))
    faces = []
    for j in range(long):
        for i in range(wide):
            q = [j * (wide + 1) + i, j * (wide + 1) + i + 1, (j + 1) * (wide + 1) + i + 1, (j + 1) * (wide + 1) + i]
            if all(keep[k] for k in q):
                faces.append(q[::-1])
    rags = mesh("rags", points, faces, cloth)
    rags.data.color_attributes.new("dye", "FLOAT_COLOR", "POINT").data.foreach_set("color", np.ravel(tones))
    stone.select([rags])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete_loose()
    bpy.ops.object.mode_set(mode="OBJECT")
    thick = rags.modifiers.new("both sides", "SOLIDIFY")
    thick.thickness = 0.004
    bpy.ops.object.modifier_apply(modifier="both sides")
    parts = [rags, tube("mast", [(0, 0, -0.05), (0.004, 0, 0.5), (-0.003, 0, 1.0), (0, 0, 1.5)], [0.02, 0.018, 0.016, 0.014], 10, wood),
             tube("yard", [(-0.25, -0.02, 1.33), (0, -0.022, 1.335), (0.26, -0.02, 1.32)], [0.011, 0.012, 0.01], 8, wood),
             tube("tip", [(0, 0, 1.48), (0, 0, 1.53), (0, 0, 1.56), (0, 0, 1.68)], [0.018, 0.015, 0.032, 0.001], 4, iron)]
    for part in parts:
        place(part, (0, 0, 0), (math.radians(4), math.radians(9), 0))
    face = stone.material(CACHE, splash=0.03)
    feet = [stone.rock(f"foot {k}", (s, s * 0.8, s * 0.7), (x, y, s * 0.25), rng.uniform(-0.4, 0.4, 3), face, rng, 1.1, 20, 0.006)
            for k, (x, y, s) in enumerate([(0.08, 0.03, 0.14), (-0.07, 0.06, 0.12), (0.0, -0.09, 0.13)])]
    return parts + feet, "thin"


def tree(rng):
    """A dead tree, split by lightning."""
    bark = paint("bark", (0.075, 0.066, 0.06), 0.95, 0, 0.55, (1, 1, 0.22), tint=(1, 1, 1), amount=0.5, low=0.08)
    out = []

    def grow(start, aim, radius, long, depth):
        steps, path, sizes = 9 if depth < 2 else 5, [Vector(start)], [radius]
        aim = Vector(aim).normalized()
        for k in range(steps):
            bend = Vector(rng.normal(0, 0.17 + 0.05 * depth, 3))
            bend.z += 0.05 if depth else 0
            aim = (aim + bend).normalized()
            path.append(path[-1] + aim * long / steps)
            sizes.append(radius * (1 - (0.62 if depth < 3 else 0.9) * (k + 1) / steps))
        out.append(tube(f"limb {len(out)}", path, sizes, 14 if depth == 0 else 9 if depth < 2 else 6, bark))
        if depth >= 3:
            return
        for _ in range([6, 4, 3][depth]):
            k = rng.integers(3 if depth == 0 else 1, steps + 1)
            side = aim.cross(Vector(rng.normal(0, 1, 3))).normalized()
            grow(path[k], aim * rng.uniform(0.4, 0.9) + side * rng.uniform(0.7, 1.1), sizes[k] * rng.uniform(0.55, 0.75), long * rng.uniform(0.5, 0.75), depth + 1)

    grow((0, 0, -0.04), (0.2, 0.02, 1), 0.068, 0.92, 0)
    for k in range(6):  # roots
        a = k * 1.05 + rng.normal(0, 0.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        out.append(tube(f"root {k}", [Vector((0, 0, 0.13)) + d * 0.03, d * 0.09 + Vector((0, 0, 0.05)), d * 0.17 + Vector((0, 0, 0.018)), d * rng.uniform(0.24, 0.33) - Vector((0, 0, 0.02))],
                        [0.045, 0.036, 0.022, 0.006], 8, bark))
    for ob in out:  # ridges and knots
        for v in ob.data.vertices:
            thin = min(1, max(0, (0.9 - v.co.z) * 1.6))
            v.co += v.normal * thin * (waves.noise(Vector((v.co.x * 45, v.co.y * 45, v.co.z * 7))) * 0.012 + waves.noise(v.co * 11) * 0.012)
    return out, "thin"


ALL = {"gate": (gate, 6000), "columns": (columns, 5000), "standard": (standard, 3500), "tree": (tree, 4500)}

if __name__ == "__main__":
    rest = sys.argv[2:]
    only = [a for a in rest if a in ALL]
    rig.reset()
    lows, highs = [], []
    for i, (name, (make, count)) in enumerate(ALL.items()):
        if only and name not in only:
            continue
        high, way = make(np.random.default_rng(40 + i))
        for ob in high:
            stone.select([ob])
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        low = lighten(high, "arch-" + name, way, count, 0.009)
        points = np.array([v.co for v in low.data.vertices])
        print(low.name, "triangles", sum(len(f.vertices) - 2 for f in low.data.polygons), "tall %.2f" % (points[:, 2].max() * GROW), flush=True)
        for ob in [low, *high]:
            ob.location = (len(lows) * 2.2, 0, 0)
        lows.append(low)
        highs += high
    if "--look" in rest:
        import look
        look.at(rest[rest.index("--look") + 1], highs, lows, (3.1, 0, 0.62), 8.6, 78, (1200, 330))
        sys.exit()
    out = rest[rest.index("--out") + 1] if "--out" in rest else None  # another folder, to swap the whole set in at once
    unfold(lows)
    if "--keep-textures" not in rest:
        stone.bake_maps(lows, "arch", highs, 1024 if "--draft" in rest else 2048, 0.02, 0.05, out)
    for low in lows:
        low.location = (0, 0, 0)
        count = ALL[low.name[5:]][1]
        export.export_prop([low], f"{out or HERE + '/../../../Dots/Models'}/{low.name}.unit", lods=[(count, 100_000), (count // 2, 260), (count // (3 if low.name == "arch-tree" else 8), 90)], scale=GROW)
