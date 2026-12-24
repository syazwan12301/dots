"""Makes what flies when something breaks: debris-*.unit and one small set of textures, debris_*.

    nice python3 debris.py && python3 pack.py debris

Each piece is 1 long, with its middle at the origin: an effect's `size` is its length in steps of the grid. They are cold: heat is an
effect's `glow`, never the mask in the colour's alpha. They are seen at 10 to 40 pixels, so the outline is everything."""
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import bake  # noqa: E402
import export  # noqa: E402
import rig  # noqa: E402

MODELS = os.path.join(HERE, "../../Dots/Models")


def noise(p, scale, seed, layers=4):
    """Smooth value noise about 0, in octaves."""
    out, size = np.zeros(len(p)), 1.0
    table = np.random.default_rng(seed).uniform(-1, 1, (32, 32, 32))
    for k in range(layers):
        q = p * scale * 2**k + 100.3 * (k + 1)
        i = np.floor(q).astype(int)
        f = q - i
        f = f * f * (3 - 2 * f)
        for c in np.ndindex(2, 2, 2):
            w = np.prod(np.where(np.array(c), f, 1 - f), axis=1)
            j = (i + c) % 32
            out += size * w * table[j[:, 0], j[:, 1], j[:, 2]]
        size *= 0.5
    return out / 1.5


def mesh(name, p, faces, paint=None):
    """`paint`: colour, roughness, metal for each vertex."""
    data = bpy.data.meshes.new(name)
    data.from_pydata(p.tolist(), [], [tuple(f) for f in np.asarray(faces).tolist()])
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    data.shade_smooth()
    if paint is not None:
        color, rough, metal = paint
        for what, value in (("tone", np.column_stack([color, rough * 0])), ("stuff", np.column_stack([rough, metal, rough * 0, rough * 0 + 1]))):
            data.attributes.new(what, "FLOAT_COLOR", "POINT").data.foreach_set("color", value.astype("f4").reshape(-1))
        data.materials.append(painted())
    return ob


def painted():
    material = bpy.data.materials.get("painted")
    if material:
        return material
    material = bpy.data.materials.new("painted")
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    tone, stuff, split = nodes.new("ShaderNodeAttribute"), nodes.new("ShaderNodeAttribute"), nodes.new("ShaderNodeSeparateColor")
    tone.attribute_name, stuff.attribute_name = "tone", "stuff"
    links.new(tone.outputs["Color"], shader.inputs["Base Color"])
    links.new(tone.outputs["Alpha"], shader.inputs["Emission Strength"])
    shader.inputs["Emission Color"].default_value = (1, 1, 1, 1)
    links.new(stuff.outputs["Color"], split.inputs[0])
    links.new(split.outputs[0], shader.inputs["Roughness"])
    links.new(split.outputs[1], shader.inputs["Metallic"])
    return material


def ball(detail):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=detail, radius=1)
    ob = bpy.context.object
    p = np.array([v.co for v in ob.data.vertices])
    faces = [tuple(f.vertices) for f in ob.data.polygons]
    bpy.data.objects.remove(ob)
    return p / np.linalg.norm(p, axis=1, keepdims=True), faces


def rock(name, seed, shape, cuts, triangles, broken):
    """A lump cut flat by chance, `shape` wide, deep and high, with one or more fresh faces."""
    rng = np.random.default_rng(seed)
    d, faces = ball(7)
    n = rng.normal(size=(cuts, 3))
    n /= np.linalg.norm(n, axis=1, keepdims=True)
    # Spread them, or two cuts would do for one.
    for _ in range(60):
        push = n[:, None] - n[None]
        n += 0.05 * (push / (np.linalg.norm(push, axis=2, keepdims=True) ** 3 + 0.05)).sum(1)
        n /= np.linalg.norm(n, axis=1, keepdims=True)
    far = rng.uniform(0.62, 0.95, cuts)
    reach = far / np.maximum(d @ n.T, 1e-3)
    order = np.sort(reach, axis=1)
    side = reach.argmin(1)
    edge = np.clip((order[:, 1] - order[:, 0]) / 0.10, 0, 1)      # 0 on an edge
    p = d * order[:, :1]
    fresh = np.isin(side, broken) * 1.0
    rough = noise(p, 4.0, seed, 5)
    step = np.abs(noise(p, 2.6, seed + 1, 3))      # layers of the break
    p = p - d * ((1 - edge) ** 2 * (0.035 + 0.06 * np.abs(noise(p, 5, seed + 2)))[:, None].T).T
    p = p + d * (0.030 * rough + fresh * (0.10 * np.round(step * 6) / 6 - 0.04))[:, None]
    p *= shape
    p -= (p.max(0) + p.min(0)) / 2
    p /= np.ptp(p, axis=0).max()

    grain, spots = noise(p, 9, seed + 3, 4), noise(p, 26, seed + 4, 2)
    tone = 0.105 + 0.035 * grain + 0.02 * spots + 0.05 * (1 - edge) ** 2
    color = tone[:, None] * (1.05, 1.0, 0.93)
    inside = (0.075 + 0.05 * np.clip(step, 0, 1))[:, None] * (1.10, 0.98, 0.88)
    color = color * (1 - fresh[:, None]) + inside * fresh[:, None]
    high = mesh(name + "-high", p, faces, (np.clip(color, 0.02, 1), np.clip(0.86 + 0.1 * grain, 0, 1), np.zeros(len(p))))
    return high, reduced(high, name, triangles)


def reduced(high, name, triangles):
    low = high.copy()
    low.data = high.data.copy()
    bpy.context.scene.collection.objects.link(low)
    low.name = name
    low.data.materials.clear()
    reduce = low.modifiers.new("reduce", "DECIMATE")
    reduce.ratio = triangles / len(low.data.polygons)
    bake._select([low], low)
    bpy.ops.object.modifier_apply(modifier="reduce")
    low.data.shade_smooth()
    return low


def grid(columns, rows, first=0):
    """Triangles between rows of points that go all the way round."""
    i = np.arange(columns * rows).reshape(rows, columns) + first
    j = np.roll(i, -1, axis=1)
    return np.concatenate([np.stack([i[:-1], j[:-1], j[1:]], -1).reshape(-1, 3), np.stack([i[:-1], j[1:], i[1:]], -1).reshape(-1, 3)])


def fan(ring):
    return np.array([(ring[0], b, c) for b, c in zip(ring[1:], ring[2:])])


def splinter(name, seed, wide=0.11):
    """A torn length of a spear shaft or beam: splits along the grain, both ends ragged."""
    rng = np.random.default_rng(seed)
    around, along = 160, 420
    a, t = np.meshgrid(np.arange(around) / around * 2 * np.pi, np.linspace(0, 1, along))
    # How far each fibre reaches at both ends.
    fibre = noise(np.column_stack([np.cos(a[0]) * 1.6, np.sin(a[0]) * 1.6, 0 * a[0]]), 1.7, seed, 3)
    tooth = np.round((fibre - fibre.min()) / np.ptp(fibre) * 5) / 5
    low_end, high_end = 0.24 * tooth, 1 - 0.34 * np.roll(tooth, 53) ** 1.3
    z = low_end + (high_end - low_end) * t
    close = np.clip(np.minimum(t, 1 - t) / 0.03, 0, 1) ** 0.6
    square = (np.abs(np.cos(a)) ** 3.2 + np.abs(np.sin(a) / 0.72) ** 3.2) ** (-1 / 3.2)
    r = wide / 2 * square * close * (0.72 + 0.40 * np.sin(np.pi * np.clip(z * 0.9 + 0.08, 0, 1)))
    ring = np.column_stack([(np.cos(a) * 3).ravel(), (np.sin(a) * 3).ravel(), (z * 0.5).ravel()])
    lines = noise(ring, 3.1, seed + 1, 4).reshape(a.shape)
    split = np.clip(1 - np.abs(lines) * 6, 0, 1) ** 2
    r = r * (1 + 0.12 * lines - 0.30 * split)
    bend = 0.05 * np.sin(z * 2.6 + seed)
    p = np.column_stack([(np.cos(a) * r + bend).ravel(), (np.sin(a) * r).ravel(), z.ravel()])
    faces = grid(around, along)
    end = (1 - np.clip(np.minimum(t * (high_end - low_end), (1 - t) * (high_end - low_end)) / 0.16, 0, 1)).ravel()
    # The game's own is made of some of the same points, and it is the one that has to be 1 long.
    rows, columns = [5, 40, 120, 210, 300, 380, 414], np.arange(0, around, 20) + 6
    few = np.arange(around * along).reshape(along, around)[np.ix_(rows, columns)]
    kept = p[few.ravel()]
    p = (p - (kept.max(0) + kept.min(0)) / 2) / np.ptp(kept, axis=0).max()
    tone = (0.085 + 0.03 * lines.ravel() - 0.05 * split.ravel())[:, None] * (1.30, 1.0, 0.70)
    torn = np.array((0.30, 0.205, 0.115)) * (0.85 + 0.35 * lines.ravel())[:, None]
    color = tone * (1 - end[:, None]) + torn * end[:, None]
    high = mesh(name + "-high", p, faces, (np.clip(color, 0.015, 1), np.clip(0.82 + 0.1 * lines.ravel(), 0, 1), np.zeros(len(p))))
    ends = np.arange(few.size).reshape(few.shape)
    return high, mesh(name, p[few.ravel()], np.concatenate([grid(len(columns), len(rows)), fan(ends[0][::-1]), fan(ends[-1])]).tolist())


def plate(name, seed):
    """A torn piece of armour: a bent sheet with one rolled edge left, rivets, and lips where it was ripped."""
    around, out = 540, 110
    a, s = np.meshgrid(np.arange(around) / around * 2 * np.pi, np.linspace(0, 1, out))
    c, q = np.cos(a[0]), np.sin(a[0])
    whole = np.clip((q - 0.55) * 6, 0, 1)      # the edge that was the smith's
    # The outline, corner by corner: even teeth all round would make a star of it.
    corners = np.array([(0.42, 0.08), (0.50, 0.30), (0.34, 0.40), (0.12, 0.45), (-0.12, 0.45), (-0.34, 0.40), (-0.50, 0.30), (-0.54, 0.10),
                        (-0.45, -0.02), (-0.50, -0.20), (-0.34, -0.24), (-0.28, -0.42), (-0.13, -0.30), (0.02, -0.50), (0.12, -0.33),
                        (0.22, -0.36), (0.30, -0.16), (0.46, -0.12)])
    turn = np.unwrap(np.arctan2(corners[:, 1], corners[:, 0]))
    after = np.append(np.arange(1, len(corners)), 0)
    here = turn[0] + (a[0] - turn[0]) % (2 * np.pi)
    side = np.searchsorted(turn, here, side="right") - 1
    start, way = corners[side], corners[after][side] - corners[side]
    rim = (start[:, 0] * way[:, 1] - start[:, 1] * way[:, 0]) / (c * way[:, 1] - q * way[:, 0])
    x, y = c * rim * s, q * rim * s
    lip = np.clip((s - 0.80) / 0.20, 0, 1) ** 2 * (1 - whole)
    flat = np.column_stack([x.ravel(), y.ravel(), 0 * x.ravel()])
    dent = noise(flat, 2.3, seed, 3).reshape(x.shape)
    z = 0.26 - 0.95 * x**2 - 0.18 * y**2 + 0.05 * dent + lip * (0.10 * np.sin(a * 5 + seed) + 0.05)
    roll = np.clip(1 - np.abs(s - 0.955) / 0.045, 0, 1) ** 0.5 * whole
    thick = 0.022 + 0.030 * roll
    for rx, ry in ((-0.30, 0.33), (0.02, 0.36), (0.32, 0.33)):
        head = np.clip(1 - np.hypot(x - rx, y - ry) / 0.042, 0, 1)
        z = z + 0.036 * np.sqrt(head) * (head > 0)
    top = np.column_stack([x.ravel(), y.ravel(), (z + thick).ravel()])
    under = np.column_stack([x.ravel(), y.ravel(), (z - thick).ravel()])
    p = np.concatenate([top, under])
    def sheet(columns, rows):
        """Upper side, under side, and the rim between them."""
        a, n = np.arange(columns) + columns * (rows - 1), columns * rows
        b, face = np.roll(a, -1), grid(columns, rows)
        # The first row is a single point.
        face[face < columns] = 0
        face = face[(face[:, 0] != face[:, 1]) & (face[:, 1] != face[:, 2]) & (face[:, 0] != face[:, 2])]
        return np.concatenate([face[:, ::-1], face + n, np.column_stack([a, a + n, b + n]), np.column_stack([a, b + n, b])])

    faces = sheet(around, out)
    p -= (p.max(0) + p.min(0)) / 2
    p /= np.ptp(p, axis=0).max()
    scratch = noise(np.column_stack([flat[:, 0] * 9, flat[:, 1] * 1.2, 0 * x.ravel()]), 3, seed + 2, 4)
    soot = np.clip(0.55 + 0.9 * noise(flat, 3.1, seed + 3, 4), 0, 1)
    torn = np.clip((s.ravel() - 0.90) / 0.10, 0, 1) * (1 - np.tile(whole, out))
    steel = (0.34 + 0.08 * scratch)[:, None] * (1.0, 0.97, 0.92) * (1 - 0.72 * soot[:, None])
    steel = steel + (0.30 * torn * (0.8 + 0.5 * dent.ravel()))[:, None]      # bare metal where it was ripped
    rough = np.clip(0.42 + 0.35 * soot + 0.1 * scratch, 0, 1)
    both = lambda v, k=1.0: np.concatenate([v, v * k])
    paint = both(np.clip(steel, 0.02, 1), 0.45), np.clip(both(rough, 1.25), 0, 1), both(1 - 0.75 * soot, 0.8)
    high = mesh(name + "-high", p, faces, paint)
    steps = np.sort(np.round(turn / (2 * np.pi) * around).astype(int) % around)
    rows = [0, 62, out - 1]
    few = (np.arange(around * out).reshape(out, around)[np.ix_(rows, steps)]).ravel()
    return high, mesh(name, p[np.concatenate([few, few + around * out])], sheet(len(steps), len(rows)).tolist())


def main():
    rig.reset()
    made = [
        rock("debris-chunk", 5, (1.0, 0.86, 0.72), 11, 170, (0, 3)),
        rock("debris-chunk-b", 12, (1.0, 0.70, 0.60), 9, 140, (1, 4)),
        rock("debris-shard", 21, (0.40, 0.24, 1.0), 9, 110, (2, 5, 6)),
        rock("debris-shard-b", 33, (0.30, 0.17, 1.0), 8, 90, (0, 3)),
        splinter("debris-splinter", 3),
        splinter("debris-splinter-b", 9, wide=0.15),
        plate("debris-plate", 4),
    ]
    if "--shape" in sys.argv:
        made = [pair for pair in made if len(pair[1].data.polygons)]
        for _, low in made:
            print(low.name, len(low.data.polygons), "triangles")
        return
    # Side by side while rays look for what is above each face.
    for i, pair in enumerate(made):
        for ob in pair:
            ob.location.x = 2.0 * i
    lows = [low for _, low in made]
    bake.unwrap(lows, margin=0.006, angle=60)
    bake.bake(lows, "debris", high=[high for high, _ in made], size=512, cage=0.03, rays=0.09)
    for low in lows:
        low.location.x = 0
        export.export_prop([low], os.path.join(MODELS, low.name + ".unit"), lods=[(1000, 100_000)])


if __name__ == "__main__":
    main()
