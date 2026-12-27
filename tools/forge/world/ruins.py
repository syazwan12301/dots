"""Builds what stands on and beyond the edge: a ruined gate, broken columns, a leaning banner, a dead tree, a pier of a fallen bridge,
the stump of a column, the head of a stair and a burnt post. One shared set of textures.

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


def drum(rng, face, name, at, turn, radius, tall, broken=False):
    """One fluted piece of a column."""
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
    rim = up * around
    if broken:  # the break is rough stone right across
        for r in (0.82, 0.62, 0.42, 0.22):
            for i in range(around):
                a = 2 * math.pi * i / around
                x, y = math.cos(a) * radius * r, math.sin(a) * radius * r
                rough = waves.fractal(Vector((x, y, 0)) * 16 + seed, 1, 2, 4) * 0.03
                points.append(Vector((x, y, tall * (0.75 + 0.3 * slope[0] * r * math.cos(a - slope[1])) + rough)))
            start = len(points) - around
            for i in range(around):
                n = (i + 1) % around
                faces.append((rim + i, rim + n, start + n, start + i))
            rim = start
    for start, flip in ((0, True), (rim, False)):
        points.append(sum((points[start + i] for i in range(around)), Vector()) / around)
        for i in range(around):
            a, b = start + i, start + (i + 1) % around
            faces.append((b, a, len(points) - 1) if flip else (a, b, len(points) - 1))
    ob = mesh(name, points, faces, face)
    shade = float(np.clip(rng.normal(1, 0.14), 0.7, 1.35))
    ob.data.color_attributes.new("tone", "FLOAT_COLOR", "POINT").data.foreach_set("color", [shade, shade, shade, 1] * len(points))
    ob.location, ob.rotation_euler = at, turn
    return ob


def columns(rng):
    """Three columns of a lost hall: one tall, one stump, one lying in pieces."""
    face = stone.material(CACHE, splash=0.05)

    out = []
    for n, (x, y, drums) in enumerate([(-0.46, 0.05, 4), (0.12, 0.12, 1)]):
        out.append(stone.rock(f"plinth {n}", (0.33, 0.33, 0.09), (x, y, 0.04), (0, 0, 0.03), face, rng, 0.9, 30, 0.006))
        z = 0.085
        for k in range(drums):
            tall = rng.uniform(0.27, 0.32)
            out.append(drum(rng, face, f"drum {n}{k}", (x + rng.normal(0, 0.004), y, z), (0, rng.normal(0, 0.008), rng.uniform(0, 1)), 0.115 - k * 0.003, tall, k == drums - 1))
            z += tall - 0.002
    for k, (x, y, turn) in enumerate([(0.3, -0.24, 0.2), (0.62, -0.13, 0.42)]):
        out.append(drum(rng, face, f"lying {k}", (x, y, 0.095), (0, math.radians(91), turn), 0.112, 0.27, k == 1))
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


def pier(rng):
    """A pier of a bridge whose arches have fallen: a tall shaft, the first stones of an arch on both sides, a scrap of road on top."""
    face = stone.material(CACHE, splash=0.05)
    out, z, rows = [], 0.0, 10
    for row in range(rows):
        tall = rng.uniform(0.145, 0.165)
        wide, deep = 0.50 - 0.008 * row, 0.44 - 0.006 * row
        for side in (-1, 1):
            # Long and short stones change places from row to row.
            split = rng.uniform(-0.16, -0.04) if row % 2 else rng.uniform(0.04, 0.16)
            for a, b in ((-0.5, split), (split, 0.5)):
                size = ((b - a) * wide - 0.004, deep / 2 + 0.02, tall - 0.003)
                out.append(stone.rock(f"shaft {row} {side} {a}", size, ((a + b) / 2 * wide, side * deep / 4, z + tall / 2), rng.normal(0, 0.008, 3), face, rng,
                                      0.7, 26, 0.005, [(side * 0.2, side, 0.2)] if rng.random() < 0.12 else None))
        z += tall
    # What is left of the arches: wedges on a circle that springs from the shaft.
    radius, thick = 0.42, 0.13
    for side, count in ((-1, 4), (1, 3)):
        for k in range(count):
            turn = math.radians(8 + 15 * k)
            x = 0.22 + radius - (radius + thick / 2) * math.cos(turn)
            size = (thick, 0.40 * rng.uniform(0.96, 1.02), 0.118)
            out.append(stone.rock(f"arch {side} {k}", size, (side * x, 0, z - 0.40 + (radius + thick / 2) * math.sin(turn)), (0, side * turn, 0), face, rng, 0.8, 26, 0.005,
                                  [(0, 0.3, 1)] if k == count - 1 else None))
    # The road, torn at both ends.
    for i, x in enumerate((-0.30, -0.10, 0.10, 0.29)):
        for j, y in enumerate((-0.15, 0.13)):
            if (i, j) == (3, 0):
                continue
            size = (0.198, 0.268, 0.085)
            slope = 0.05 * (i == 3) - 0.04 * (i == 0)
            out.append(stone.rock(f"road {i}{j}", size, (x, y, z + 0.035 - 0.25 * abs(slope)), (rng.normal(0, 0.012), slope, rng.normal(0, 0.02)), face, rng, 0.8, 22, 0.005,
                                  [(1 if i else -1, 0, 0)] if i in (0, 3) else None))
    for k, (x, w, high) in enumerate(((-0.17, 0.17, 0.13), (0.02, 0.18, 0.08))):
        out.append(stone.rock(f"wall {k}", (w, 0.09, high), (x, 0.235, z + 0.07 + high / 2), rng.normal(0, 0.03, 3), face, rng, 1.4, 20, 0.006, [(0.6, 0, 1)]))
    bits = stone.rubble(rng, face, 9, (0.3, 0.18), 0.02, 0.06)
    for ob in bits:
        ob.location.z += z + 0.07
    return out + bits, "shell"


def stump(rng):
    """A column broken off just above the floor. It fills a pit, and goes on below it."""
    face = stone.material(CACHE, splash=0.02)
    out, z = [], 0.0
    for k, tall in enumerate((0.27, 0.27, 0.17)):
        out.append(drum(rng, face, f"stump {k}", (rng.normal(0, 0.003), rng.normal(0, 0.003), z), (0, 0, rng.uniform(0, 1)), 0.128 - 0.002 * k, tall, k == 2))
        z += tall - 0.002
    return out, "shell"


def stair(rng):
    """The head of a stair in a pit, which climbs towards the far side, so that the fronts of its steps face the player."""
    face = stone.material(CACHE, scale=1.6, splash=0.02)
    out, steps, wide, deep = [], 6, 0.300, 0.050
    for k in range(steps):
        top = 0.345 - 0.056 * k
        size = (wide, deep + 0.012, top)
        ob = stone.rock(f"step {k}", size, (0, 0.128 - deep * k, top / 2), rng.normal(0, 0.006, 3) * (1, 1, 0.5), face, rng, 0.35, 44, 0.004)
        for v in ob.data.vertices:  # feet have worn the middle down
            if v.co.z > 0:
                v.co.z -= 0.011 * math.exp(-(v.co.x / 0.075) ** 2)
        out.append(ob)
    for side in (-1, 1):  # the stubs of a rail
        out.append(stone.rock(f"newel {side}", (0.045, 0.05, 0.43 if side < 0 else 0.395), (side * 0.128, 0.127, 0.21), rng.normal(0, 0.02, 3), face, rng, 0.9, 26, 0.004))
    for x, k, s in ((0.07, 2, 0.032), (0.095, 3, 0.022), (-0.09, 4, 0.038), (-0.055, 4, 0.02)):
        out.append(stone.rock(f"fallen {x}", (s, s * 0.8, s * 0.7), (x, 0.128 - deep * k, 0.345 - 0.056 * k + s * 0.25), rng.uniform(-0.6, 0.6, 3), face, rng, 0.7, 12, 0.004))
    return out, "shell"


def post(rng):
    """A stake burnt to charcoal, still wearing its iron."""
    coal = paint("coal", (0.030, 0.028, 0.027), 0.8, 0, 0.7, (1, 1, 0.25), tint=(1, 1, 1), amount=0.3, low=0.03)
    ash = paint("ash", (0.080, 0.076, 0.072), 0.97, 0, 0.6, tint=(1, 1, 1), amount=0.6, low=0.0)
    iron = paint("iron", (0.13, 0.125, 0.12), 0.6, 0.7, 0.3, tint=(1, 1, 1), amount=0.2, low=0.0, rust=(0.075, 0.036, 0.018))
    stake = tube("stake", [(0.002 * math.sin(k), 0, k * 0.72 / 40) for k in range(-2, 41)], [0.040 - 0.0001 * k for k in range(43)], 40, coal)
    seed = Vector(rng.uniform(-30, 30, 3))
    for v in stake.data.vertices:
        a = math.atan2(v.co.y, v.co.x)
        flat = Vector((math.cos(a), math.sin(a), 0))
        # Charcoal splits into scales: deep cracks along the grain, shallow ones across.
        grain = waves.noise(Vector((flat.x * 3.2, flat.y * 3.2, v.co.z * 2.2)) + seed)
        across = waves.noise(Vector((flat.x * 1.6, flat.y * 1.6, v.co.z * 30)) + seed)
        eaten = 0.014 * math.exp(-((v.co.z - 0.26) / 0.09) ** 2)
        inward = 0.012 * math.exp(-(grain / 0.09) ** 2) + 0.004 * math.exp(-(across / 0.12) ** 2) + eaten
        v.co -= flat * inward * min(1, math.hypot(v.co.x, v.co.y) / 0.03)
        # The top has burnt to splinters.
        most = 0.62 + 0.09 * math.cos(a - 1.0) + 0.07 * waves.noise(Vector((flat.x * 2.6, flat.y * 2.6, 7)) + seed)
        if v.co.z > most - 0.12:
            thin = min(1, (v.co.z - most + 0.12) / 0.2)
            v.co.x, v.co.y = v.co.x * (1 - 0.7 * thin) + 0.018 * thin, v.co.y * (1 - 0.7 * thin)
            v.co.z = min(v.co.z, most)
    out = [stake]
    # An iron arm, bent by the heat.
    out.append(tube("arm", [(0.02, 0, 0.500), (0.06, 0, 0.512), (0.105, 0, 0.505), (0.135, 0, 0.478), (0.138, 0, 0.462)], [0.008, 0.0075, 0.007, 0.006, 0.003], 6, iron))
    out.append(tube("brace", [(0.03, 0, 0.415), (0.06, 0, 0.455), (0.088, 0, 0.504)], [0.0055] * 3, 6, iron))
    for z in (0.412, 0.500):  # bands
        ring = [Vector((math.cos(a), math.sin(a), 0)) * 0.0385 + Vector((0, 0, z + 0.004 * math.sin(a))) for a in np.linspace(0, 2 * math.pi, 17)]
        out.append(tube(f"band {z}", ring, [0.0055] * 17, 6, iron))
    for k in range(7):  # a chain hangs from the arm
        turn, at = k % 2 * math.pi / 2, Vector((0.112, 0, 0.486 - k * 0.026))
        link = [at + Vector((0.0095 * math.cos(a) * math.cos(turn), 0.0095 * math.cos(a) * math.sin(turn), 0.017 * math.sin(a))) for a in np.linspace(0, 2 * math.pi, 9)]
        out.append(tube(f"link {k}", link, [0.0036] * 9, 5, iron))
    for part in out:
        place(part, (0, 0, 0), (math.radians(-3), math.radians(-7), 0))
    for k in range(9):  # burnt logs lean and lie round the foot
        a = k * 0.72 + rng.normal(0, 0.15)
        way = Vector((math.cos(a), math.sin(a), 0))
        far = rng.uniform(0.15, 0.22)
        start, end = way * far + Vector((0, 0, 0.012)), way * 0.045 + Vector((0, 0, rng.uniform(0.04, 0.12)))
        log = tube(f"log {k}", [start.lerp(end, t) for t in (0, 0.05, 0.35, 0.7, 1)], [0.004, 0.014, 0.018, 0.016, 0.006], 8, coal if k % 3 else ash)
        for v in log.data.vertices:
            v.co += v.normal * waves.noise(v.co * 45) * 0.006
        out.append(log)
    heap, faces = [], []
    for j in range(7):  # a low heap of ash
        for i in range(28):
            a, r = 2 * math.pi * i / 28, 0.21 * j / 6
            r *= 0.9 + 0.45 * waves.noise(Vector((math.cos(a) * 2.2, math.sin(a) * 2.2, 3)))
            heap.append(Vector((r * math.cos(a), r * math.sin(a), 0.045 * (1 - j / 6) ** 0.8 + 0.008 * waves.noise(Vector((r * math.cos(a) * 25, r * math.sin(a) * 25, 1))) - 0.002)))
    for j in range(6):
        for i in range(28):
            a, b = j * 28 + i, j * 28 + (i + 1) % 28
            faces.append((a, a + 28, b + 28, b))
    out.append(mesh("heap", heap, faces, ash))
    return out, "thin"


# How it is made, how many triangles, and how far below the floor its foot lies (small, before GROW).
ALL = {"gate": (gate, 6000, 0), "columns": (columns, 5000, 0), "standard": (standard, 3500, 0), "tree": (tree, 4500, 0),
       "pier": (pier, 2800, 1.60), "stump": (stump, 1000, 0.56), "stair": (stair, 1100, 0.345), "post": (post, 2400, 0)}

# What stands on the board is seen from closer than what lies beyond it.
SHARP = {"stump": 1.5, "stair": 1.7, "post": 1.2, "pier": 0.75}

if __name__ == "__main__":
    rest = sys.argv[2:]
    only = [a for a in rest if a in ALL]
    rig.reset()
    lows, highs, apart = [], [], 0.95 if "--look" in rest and only else 2.2
    for i, (name, (make, count, _)) in enumerate(ALL.items()):
        if only and name not in only:
            continue
        high, way = make(np.random.default_rng(40 + i))
        for ob in high:
            stone.select([ob])
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        low = lighten(high, "arch-" + name, way, count, 0.005 if name == "stair" else 0.009)
        low["uv_scale"] = SHARP.get(name, 1)
        points = np.array([v.co for v in low.data.vertices])
        print(low.name, "triangles", sum(len(f.vertices) - 2 for f in low.data.polygons), "tall %.2f" % (points[:, 2].max() * GROW), flush=True)
        for ob in [low, *high]:
            ob.location = (len(lows) * apart, 0, 0)
        lows.append(low)
        highs += high
    if "--look" in rest:
        import look
        look.at(rest[rest.index("--look") + 1], highs, lows, (apart / 2 * (len(lows) - 1), 0, 0.62), apart * len(lows), 52, (1400, 700))
        sys.exit()
    out = rest[rest.index("--out") + 1] if "--out" in rest else None  # another folder, to swap the whole set in at once
    unfold(lows)
    if "--keep-textures" not in rest:
        stone.bake_maps(lows, "arch", highs, 1024 if "--draft" in rest else 2048, 0.02, 0.05, out)
    for low in lows:
        _, count, sunk = ALL[low.name[5:]]
        low.location = (0, 0, -sunk)
        export.export_prop([low], f"{out or HERE + '/../../../Dots/Models'}/{low.name}.unit", lods=[(count, 100_000), (count // 2, 260), (count // (3 if low.name == "arch-tree" else 8), 90)], scale=GROW)
