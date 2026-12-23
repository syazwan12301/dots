"""Builds the things lying where the corners of squares meet, with one shared set of textures.

    python3 props.py <cache folder> <file with Blender's human base meshes> [--draft | --look <picture>] [names]

They are modelled a little large, for sharper shapes, and shrunk on export to fit between four fighters: within 0.28 of the
corner and under 0.16 tall.
"""
import math
import os
import sys

import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector
from mathutils import noise as waves

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, HERE + "/.."]
import bake  # noqa: E402
import export  # noqa: E402
import rig  # noqa: E402
import stone  # noqa: E402

CACHE = sys.argv[1]
TRIANGLES = 1450
SHRINK = 0.66


# Materials

def grime(material, tint=(1, 1, 1), grey=0.0, amount=0.75, low=0.05, rust=None):
    """Tints a material, takes colour out of it, and lets mud climb up it and gather in its hollows."""
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    base = shader.inputs["Base Color"]

    def mix(a, b, amount, blend="MIX"):
        node = nodes.new("ShaderNodeMix")
        node.data_type, node.blend_type, node.clamp_factor = "RGBA", blend, True
        for socket, value in ((node.inputs[0], amount), (node.inputs[6], a), (node.inputs[7], b)):
            if isinstance(value, (int, float)):
                socket.default_value = value
            elif isinstance(value, tuple):
                socket.default_value = (*value, 1)
            else:
                links.new(value, socket)
        return node.outputs[2]

    def maths(kind, a, b):
        node = nodes.new("ShaderNodeMath")
        node.operation, node.use_clamp = kind, True
        for socket, value in zip(node.inputs, (a, b)):
            if isinstance(value, (int, float)):
                socket.default_value = value
            else:
                links.new(value, socket)
        return node.outputs[0]

    color = base.links[0].from_socket if base.links else tuple(base.default_value)[:3]
    if grey:
        dull = nodes.new("ShaderNodeHueSaturation")
        dull.inputs["Saturation"].default_value = 1 - grey
        if isinstance(color, tuple):
            dull.inputs["Color"].default_value = (*color, 1)
        else:
            links.new(color, dull.inputs["Color"])
        color = dull.outputs[0]
    color = mix(color, tint, 1.0, "MULTIPLY")
    form, height, cloud = nodes.new("ShaderNodeNewGeometry"), nodes.new("ShaderNodeSeparateXYZ"), nodes.new("ShaderNodeTexNoise")
    links.new(form.outputs["Position"], height.inputs[0])
    links.new(form.outputs["Position"], cloud.inputs["Vector"])
    cloud.inputs["Scale"].default_value, cloud.inputs["Detail"].default_value = 16, 7
    hollow = nodes.new("ShaderNodeAmbientOcclusion")
    hollow.samples = 6
    hollow.inputs["Distance"].default_value = 0.05
    patches = maths("MULTIPLY", maths("SUBTRACT", cloud.outputs[0], 0.47), 7)
    if rust:
        color = mix(color, rust, maths("MULTIPLY", patches, 0.8))
    climb = maths("MULTIPLY", maths("SUBTRACT", maths("ADD", low - 0.06, maths("MULTIPLY", cloud.outputs[0], 0.12)), height.outputs[2]), 30)
    pockets = maths("MULTIPLY", maths("SUBTRACT", 0.8, hollow.outputs["AO"]), 1.6)
    mud = maths("MULTIPLY", maths("MAXIMUM", climb, pockets), amount)
    links.new(mix(color, (0.026, 0.022, 0.019), mud), base)
    for name, value in (("Roughness", 0.9), ("Metallic", 0.0)):
        socket, node = shader.inputs[name], nodes.new("ShaderNodeMix")
        node.data_type = "FLOAT"
        if socket.links:
            links.new(socket.links[0].from_socket, node.inputs[2])
        else:
            node.inputs[2].default_value = socket.default_value
        node.inputs[3].default_value = value
        links.new(maths("MAXIMUM", mud, maths("MULTIPLY", patches, 0.7)) if rust else mud, node.inputs[0])
        links.new(node.outputs[0], socket)
    return material


def paint(name, color, rough=0.7, metal=0.0, grain=0.35, stretch=(1, 1, 1), **dirt):
    """A plain material with uneven tone, then dirt."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    shader = nodes["Principled BSDF"]
    place, size, cloud, shade = (nodes.new("ShaderNode" + k) for k in ("TexCoord", "Mapping", "TexNoise", "MapRange"))
    size.inputs["Scale"].default_value = stretch
    links.new(place.outputs["Object"], size.inputs["Vector"])
    links.new(size.outputs["Vector"], cloud.inputs["Vector"])
    cloud.inputs["Scale"].default_value, cloud.inputs["Detail"].default_value = 30, 8
    shade.inputs["From Min"].default_value, shade.inputs["From Max"].default_value = 0.3, 0.7
    shade.inputs["To Min"].default_value, shade.inputs["To Max"].default_value = 1 - grain, 1 + grain
    links.new(cloud.outputs[0], shade.inputs["Value"])
    tone = nodes.new("ShaderNodeVectorMath")
    tone.operation = "MULTIPLY"
    tone.inputs[0].default_value = color
    links.new(shade.outputs[0], tone.inputs[1])
    links.new(tone.outputs[0], shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value, shader.inputs["Metallic"].default_value = rough, metal
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = 0.35, 0.004
    links.new(cloud.outputs[0], bump.inputs["Height"])
    links.new(bump.outputs[0], shader.inputs["Normal"])
    return grime(m, **dirt)


# Shapes

def mesh(name, points, faces, material, smooth=True):
    data = bpy.data.meshes.new(name)
    data.from_pydata([tuple(p) for p in points], [], faces)
    data.materials.append(material)
    if smooth:
        data.shade_smooth()
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def tube(name, path, radii, sides, material, turn=0.0):
    """A closed tube along a path."""
    points, faces = [], []
    path = [Vector(p) for p in path]
    for i, p in enumerate(path):
        along = (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]).normalized()
        side = along.cross(Vector((0.31, 0.17, 0.94)) if abs(along.z) < 0.9 else Vector((1, 0, 0))).normalized()
        up = along.cross(side)
        for k in range(sides):
            a = turn + 2 * math.pi * k / sides
            points.append(p + (side * math.cos(a) + up * math.sin(a)) * radii[i])
    for i in range(len(path) - 1):
        for k in range(sides):
            a, b = i * sides + k, i * sides + (k + 1) % sides
            faces.append((a, b, b + sides, a + sides))
    faces += [tuple(range(sides))[::-1], tuple(range((len(path) - 1) * sides, len(path) * sides))]
    ob = mesh(name, points, faces, material)
    return outwards(ob)


def outwards(ob):
    """Turns every face of a closed mesh to the outside."""
    stone.select([ob])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def shift(ob, change):
    """Changes the points of a mesh in world space with a function from (n, 3) to (n, 3)."""
    stone.select([ob])
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    p = np.empty(len(ob.data.vertices) * 3)
    ob.data.vertices.foreach_get("co", p)
    ob.data.vertices.foreach_set("co", change(p.reshape(-1, 3)).ravel())
    ob.data.update()
    return ob


def place(ob, at=(0, 0, 0), turn=(0, 0, 0), scale=1.0):
    matrix = Matrix.LocRotScale(Vector(at), Euler(turn), Vector((scale,) * 3 if isinstance(scale, (int, float)) else scale))
    ob.data.transform(matrix)
    ob.data.update()
    return ob


def cut(ob, at, normal, keep="below", fill=True):
    stone.select([ob])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.bisect(plane_co=at, plane_no=normal, use_fill=fill, clear_outer=keep == "below", clear_inner=keep != "below")
    bpy.ops.object.mode_set(mode="OBJECT")
    return ob


def bring(name):
    """A Poly Haven model as one mesh, centred on the origin."""
    bpy.ops.import_scene.gltf(filepath=f"{CACHE}/{name}/{name}.gltf")
    got = [o for o in bpy.context.selected_objects if o.type == "MESH"]
    out = stone.joined(got, name)
    for ob in got:
        bpy.data.objects.remove(ob)
    box = np.array(out.bound_box)
    out.data.transform(Matrix.Translation(-Vector((box.min(0) + box.max(0)) / 2)))
    return out


def copy(ob):
    new = ob.copy()
    new.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(new)
    return new


# The props. Each returns the detailed meshes, and how to get the light one: "shell" (wrap) or "thin" (reduce as it is).

def sword(rng):
    blade = bring("antique_estoc")
    for m in blade.data.materials:
        grime(m, tint=(0.75, 0.74, 0.74), amount=0.75, low=0.02, rust=(0.055, 0.03, 0.017))
    # Point along -y, twice as wide and thick as the real one, so that it reads from above.
    size = np.ptp([v.co for v in blade.data.vertices], axis=0)
    if size[2] > size[1]:
        place(blade, turn=(math.pi / 2, 0, 0))
        size = size[[0, 2, 1]]
    p = np.array([v.co for v in blade.data.vertices])
    guard = p[np.abs(p[:, 0]).argmax(), 1]
    if guard < 0:
        place(blade, turn=(0, 0, math.pi))
        guard = -guard
    place(blade, scale=0.6)
    guard *= 0.6
    shift(blade, lambda p: np.column_stack([p[:, 0] * np.where(p[:, 1] < guard - 0.02, 3.0, 1.25), p[:, 1], p[:, 2] * 1.7]))
    tip = copy(blade)
    cut(blade, (0, guard - 0.27, 0), (0.45, -1, 0.1), "below")
    cut(tip, (0, guard - 0.3, 0), (0.5, -1, 0), "above")
    place(blade, (0, -guard + 0.1, 0))
    place(blade, (-0.1, 0.03, 0.05), (math.radians(-5), math.radians(16), math.radians(52)))
    place(tip, (0, -guard + 0.45, 0))
    place(tip, (0.16, -0.12, 0.012), (0, 0.1, math.radians(-28)))
    face = stone.material(CACHE, tone=(0.115, 0.113, 0.112), splash=0.015)
    bits = [stone.rock("prop stone", (0.09, 0.07, 0.06), (-0.17, -0.1, 0.022), (0.2, 0.1, 0.4), face, rng, 0.8, 14, 0.006)]
    return [blade, tip] + bits, "thin"


def shield(rng):
    ob = bring("kite_shield")
    for m in ob.data.materials:
        grime(m, tint=(0.33, 0.33, 0.35), grey=0.6, amount=0.85, low=0.05, rust=(0.05, 0.032, 0.02) if "trim" in m.name else None)
    # Its face looks along -y or y: turn it to the sky.
    side = np.array([v.co for v in ob.data.vertices])
    middle = side[(np.abs(side[:, 0]) < 0.08) & (np.abs(side[:, 2]) < 0.3)][:, 1]
    rim = side[np.abs(side[:, 0]) > 0.24][:, 1]
    place(ob, turn=(math.radians(-90 if middle.mean() < rim.mean() else 90), 0, 0), scale=0.48)
    # A corner has been hacked off.
    cut(ob, (0.05, 0.26, 0), (0.75, 0.66, 0.1), "below")
    cut(ob, (0.0, 0.29, 0), (-0.2, 0.97, 0.05), "below")
    place(ob, (0.0, 0.0, 0.05), (math.radians(7), math.radians(-9), math.radians(-35)))
    return [ob], "sheet"


def helmet(rng):
    steel = paint("steel", (0.3, 0.3, 0.31), 0.42, 0.85, 0.25, tint=(1, 1, 1), amount=0.8, low=0.04, rust=(0.07, 0.036, 0.018))
    dark = paint("dark", (0.006, 0.006, 0.006), 1.0, 0, 0.1, amount=0.0)
    around, up = 128, 72
    profile = [(0.0, 0.1), (0.3, 0.104), (0.55, 0.103), (0.75, 0.095), (0.9, 0.078), (0.97, 0.045), (1.0, 0.0)]
    points, faces, kind = [], [], []
    for j in range(up + 1):
        t = j / up
        r = np.interp(t, *zip(*profile))
        for i in range(around):
            a = 2 * math.pi * i / around
            front = math.cos(a)  # faces +x
            keel = 1 + 0.16 * max(0, front) ** 6 * min(1, (1 - t) * 4)
            x, y = r * math.cos(a) * 1.12 * keel, r * math.sin(a) * 0.95
            push = 0.0
            high = t * 0.235
            flat = r * a if a < math.pi else r * (a - 2 * math.pi)
            if abs(high - 0.135) < 0.007 and 0.012 < abs(flat) < 0.085:
                push = -0.022  # eye slits
            elif abs(flat) < 0.012 and 0.02 < high < 0.21 or abs(high - 0.135) < 0.017 and abs(flat) < 0.1:
                push = 0.0045  # the cross of brass over the face
            elif abs(high - 0.012) < 0.012 or abs(high - 0.178) < 0.006:
                push = 0.0035
            elif front > 0.3 and high < 0.1:
                hole = math.hypot((flat % 0.022) - 0.011, (high % 0.022) - 0.011)
                push = -0.014 if hole < 0.0045 and 0.025 < flat < 0.08 and high > 0.03 else 0.0
            p = Vector((x, y, high))
            out = Vector((math.cos(a), math.sin(a), 0))
            dent = max(0, 1 - (p - Vector((-0.02, 0.1, 0.16))).length / 0.075)
            points.append(p + out * push - out * 0.055 * dent ** 1.5 + out * waves.noise(p * 14) * 0.004)
            kind.append(push < -0.01)
    for j in range(up):
        for i in range(around):
            a, b = j * around + i, j * around + (i + 1) % around
            faces.append((a, b, b + around, a + around))
    ob = mesh("helmet", points, faces, steel)
    ob.data.materials.append(dark)
    for f in ob.data.polygons:
        if sum(kind[v] for v in f.vertices) >= 3:
            f.material_index = 1
    inside = mesh("inside", [Vector((p.x * 0.93, p.y * 0.93, p.z * 0.95)) for p in points], [f[::-1] for f in faces], dark)
    rim = mesh("rim", points[:around] + [Vector((p.x * 0.93, p.y * 0.93, p.z * 0.95)) for p in points[:around]],
               [(i, (i + 1) % around, around + (i + 1) % around, around + i) for i in range(around)], steel)
    for part in (ob, inside, rim):
        # On its side, half sunk, the face turned up and towards the viewer.
        place(part, scale=1.08)
        place(part, (0, 0, -0.12))
        place(part, (0.0, 0.02, 0.078), (math.radians(-52), math.radians(-62), math.radians(-78)))
    return [ob, inside, rim], "shell"


def bones(rng):
    with bpy.data.libraries.load(sys.argv[2]) as (source, out):
        wanted = ("skull", "jaw", "mandib", "teeth", "femur", "humerus", "ripcage", "tibia", "spine_thoracic")
        out.objects = [n for n in source.objects if n.startswith("GEO-skeletion") and any(w in n.lower() for w in wanted)]
    parts = {ob.name: ob for ob in out.objects if ob.type == "MESH"}
    for ob in parts.values():
        while ob:  # what a bone hangs on is needed for its position
            if ob.name not in bpy.context.scene.objects:
                bpy.context.scene.collection.objects.link(ob)
            ob = ob.parent
    bpy.context.view_layer.update()
    worlds = {name: ob.matrix_world.copy() for name, ob in parts.items()}
    others = [ob for ob in bpy.context.scene.objects if ob.name.startswith("GEO-") and ob.name not in parts]
    for name, ob in parts.items():
        ob.parent = None
        ob.matrix_world = worlds[name]
        for m in ob.modifiers:
            if m.type == "SUBSURF":
                m.levels = m.render_levels = 0 if len(ob.data.polygons) > 9000 else 1
    bone = paint("bone", (0.27, 0.245, 0.2), 0.75, 0, 0.3, tint=(1, 1, 1), amount=0.95, low=0.035)

    def group(name, *keys):
        found = [o for n, o in parts.items() if any(k in n.lower() for k in keys)]
        points, faces = [], []
        for ob in found:
            solid = ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh()
            order = -1 if ob.matrix_world.determinant() < 0 else 1  # mirrored bones are inside out
            faces += [[v + len(points) for v in f.vertices][::order] for f in solid.polygons]
            points += [ob.matrix_world @ v.co for v in solid.vertices]
            ob.to_mesh_clear()
        one = mesh(name, points, faces, bone)
        box = np.array([v.co for v in one.data.vertices])
        place(one, tuple(-(box.min(0) + box.max(0)) / 2))
        return one

    skull = group("skull", "skull", "jaw", "mandib", "teeth")
    place(skull, (-0.1, -0.13, 0.062), (math.radians(-38), math.radians(14), math.radians(-28)), 0.72)
    ribs = group("ribs", "ripcage", "spine_thoracic")
    place(ribs, turn=(math.radians(-84), 0, 0), scale=0.72)
    ribs = place(ribs, (0.07, 0.08, 0.015), (math.radians(4), math.radians(10), math.radians(38)))
    cut(ribs, (0, 0, 0.0), (0, 0, 1), "above", False)  # filling so many holes takes gigabytes
    thigh = group("thigh", "femur.l")
    place(thigh, (0.19, -0.13, 0.02), (math.radians(90), 0, math.radians(62)), 0.62)
    arm = group("arm", "humerus.r")
    place(arm, (-0.2, 0.1, 0.015), (math.radians(90), 0, math.radians(-25)), 0.68)
    for ob in others + list(parts.values()):
        bpy.data.objects.remove(ob)
    return [skull, ribs, thigh, arm], "shell"


def arrows(rng):
    wood = paint("shaft", (0.12, 0.085, 0.055), 0.8, 0, 0.3, (4, 4, 0.5), tint=(1, 1, 1), amount=0.6, low=0.03)
    quill = paint("feathers", (0.3, 0.29, 0.27), 0.9, 0, 0.35, tint=(1, 1, 1), amount=0.5, low=0.02)
    out = []
    for i, (x, y) in enumerate([(-0.13, 0.05), (0.02, -0.1), (0.13, 0.1), (0.04, 0.16), (-0.05, -0.19)]):
        lean = Vector((rng.normal(0.35, 0.15), rng.normal(-0.2, 0.2), 1)).normalized()
        if i == 4:  # one lies broken on the ground
            lean = Vector((0.93, 0.3, 0.06)).normalized()
        long = 0.225 if i < 4 else 0.27
        foot, end = Vector((x, y, -0.02 if i < 4 else 0.012)), None
        end = foot + lean * long
        out.append(tube(f"shaft {i}", [foot, foot.lerp(end, 0.5), end], [0.0068] * 3, 6, wood))
        if i == 3:
            continue  # snapped, no feathers left
        side = lean.cross(Vector((0, 1, 0.2))).normalized()
        for k in range(3):
            d = Matrix.Rotation(2 * math.pi * k / 3 + i, 3, lean) @ side
            n = lean.cross(d) * 0.0022
            a, b = end - lean * 0.085, end - lean * 0.006
            shape = [a + d * 0.005, a + lean * 0.014 + d * 0.027, b + d * (0.03 + rng.normal(0, 0.003)), b - lean * 0.012 + d * 0.005]
            points = [p + n for p in shape] + [p - n for p in shape]
            faces = [(0, 1, 2, 3), (7, 6, 5, 4)] + [((j + 1) % 4, j, j + 4, (j + 1) % 4 + 4) for j in range(4)]
            out.append(outwards(mesh(f"feather {i}{k}", points, faces, quill, False)))
    return out, "thin"


def rubble(rng):
    face = stone.material(CACHE, tone=(0.115, 0.113, 0.112), splash=0.015)
    big = [stone.rock("rubble a", (0.22, 0.17, 0.14), (-0.1, 0.05, 0.05), (0.35, -0.2, 0.5), face, rng, 1.2, 30, 0.006, [(1, 0.3, 0.6)]),
           stone.rock("rubble b", (0.16, 0.13, 0.12), (0.12, -0.05, 0.04), (-0.3, 0.3, 1.2), face, rng, 1.2, 26, 0.006, [(-1, 0.2, 0.5)]),
           stone.rock("rubble c", (0.12, 0.1, 0.07), (0.03, 0.19, 0.022), (0.1, 0.25, 2.0), face, rng, 1.0, 20, 0.005)]
    return big + stone.rubble(rng, face, 16, (0.33, 0.3), 0.025, 0.08), "shell"


def grass(rng):
    straw = paint("straw", (0.15, 0.125, 0.08), 0.95, 0, 0.45, (1, 1, 0.3), tint=(1, 1, 1), amount=0.85, low=0.035)
    out = []
    for clump, (cx, cy, size) in enumerate([(-0.04, 0.02, 1.0), (0.15, -0.12, 0.62), (-0.17, -0.13, 0.5)]):
        for i in range(int(44 * size)):
            a, far = rng.uniform(0, 2 * math.pi), rng.uniform(0, 0.055) * size
            root = Vector((cx + far * math.cos(a), cy + far * math.sin(a), -0.01))
            a += rng.normal(0, 0.5)
            long, lean = rng.uniform(0.1, 0.24) * size ** 0.5, rng.uniform(0.25, 1.1)
            aim = Vector((math.cos(a), math.sin(a), 0))
            path = [root]
            for step in range(3):  # each length bends further over
                bend = lean * (0.35 + step * 0.55)
                path.append(path[-1] + (aim * math.sin(bend) + Vector((0, 0, 1)) * math.cos(bend)) * long / 3)
            for p in path:
                p.z = max(p.z, -0.01 if p is root else 0.008)
            out.append(tube(f"blade {clump} {i}", path, [0.0062, 0.0056, 0.004, 0.0008], 3, straw, rng.uniform(0, 6)))
    return out, "thin"


def banner(rng):
    cloth = bpy.data.materials.new("cloth")
    cloth.use_nodes = True
    nodes, links = cloth.node_tree.nodes, cloth.node_tree.links
    shader = nodes["Principled BSDF"]
    tone = nodes.new("ShaderNodeVertexColor")
    tone.layer_name = "dye"
    links.new(tone.outputs[0], shader.inputs["Base Color"])
    shader.inputs["Roughness"].default_value = 0.95
    grime(cloth, amount=0.8, low=0.02)
    wide, long = 110, 170
    points, dye, keep = [], [], []
    for j in range(long + 1):
        for i in range(wide + 1):
            u, v = i / wide - 0.5, j / long
            p = Vector((u * 0.34, 0.27 - v * 0.55, 0))
            here = Vector((u * 5, v * 5, 1.7))
            # Folds run down the cloth and gather towards the pole.
            fold = math.sin(u * 21 + waves.noise(here) * 3.2) * (0.012 + 0.016 * (1 - v)) + waves.noise(here * 1.3) * 0.03
            wrinkle = waves.fractal(here * 3, 1, 2, 4) * 0.007
            over = 0.045 * math.exp(-((v - 0.03) / 0.12) ** 2)
            p.z = max(0.006, 0.026 + fold + wrinkle + over)
            p.x += waves.noise(here * 0.7) * 0.05 + 0.05 * v
            p.y += waves.noise(here * 0.8 + Vector((9, 0, 0))) * 0.04
            points.append(p)
            ring = math.hypot(u * 0.34, (v - 0.43) * 0.55)
            worn = 0.75 + waves.fractal(here * 7, 1, 2, 4) * 0.5
            weave = 0.92 + 0.08 * ((i + j) % 2)
            hem = min(0.5 - abs(u), 9) < 0.035
            shine = abs(ring - 0.085) < 0.0125 or hem
            base = np.array([0.31, 0.27, 0.2]) if shine and worn > 0.55 else np.array([0.05, 0.057, 0.07])
            dye.append([*(base * max(0.4, worn) * weave), 1])
            tear = waves.fractal(Vector((u * 9, v * 3, 5)), 1, 2, 4)
            split = v > 0.72 + 0.28 * (0.5 + 0.5 * math.sin(u * 17)) + tear * 0.22
            hole = waves.noise(Vector((u * 13, v * 17, 3))) > 0.56 and v > 0.3
            keep.append(not (split or hole or abs(u) > 0.485 + tear * 0.05))
    faces = []
    for j in range(long):
        for i in range(wide):
            q = (j * (wide + 1) + i, j * (wide + 1) + i + 1, (j + 1) * (wide + 1) + i + 1, (j + 1) * (wide + 1) + i)
            if all(keep[k] for k in q):
                faces.append(q[::-1])
    ob = mesh("cloth", points, faces, cloth)
    ob.data.color_attributes.new("dye", "FLOAT_COLOR", "POINT").data.foreach_set("color", np.ravel(dye))
    stone.select([ob])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.delete_loose()
    bpy.ops.object.mode_set(mode="OBJECT")
    wood = paint("pole", (0.1, 0.072, 0.05), 0.8, 0, 0.35, (1, 1, 1), tint=(1, 1, 1), amount=0.6, low=0.02)
    iron = paint("iron", (0.2, 0.2, 0.205), 0.5, 0.8, 0.3, tint=(1, 1, 1), amount=0.6, low=0.02, rust=(0.06, 0.033, 0.018))
    pole = tube("pole", [(-0.27, 0.27, 0.03), (0, 0.262, 0.036), (0.2, 0.255, 0.045), (0.215, 0.258, 0.05)], [0.0125, 0.0125, 0.012, 0.004], 9, wood)
    spear = tube("spear", [(-0.262, 0.27, 0.03), (-0.29, 0.27, 0.03), (-0.3, 0.27, 0.03), (-0.35, 0.272, 0.03)], [0.015, 0.012, 0.024, 0.001], 4, iron)
    parts = [ob, pole, spear]
    for part in parts:
        place(part, (0, 0, 0), (0, 0, math.radians(24)), 0.9)
    return parts, "thin"


def trunk(rng):
    ob = bring("dead_tree_trunk_02")
    for m in ob.data.materials:
        grime(m, tint=(0.5, 0.48, 0.47), grey=0.55, amount=0.8, low=0.03)
    place(ob, scale=0.158)
    low = np.percentile([v.co.z for v in ob.data.vertices], 1)
    place(ob, (0, 0, -low - 0.02), (0, 0, math.radians(32)))
    return [ob], "shell"


ALL = [sword, shield, helmet, bones, arrows, rubble, grass, banner, trunk]


def lighten(high, name, way, triangles=TRIANGLES, voxel=0.0045):
    if way == "thin":
        low = stone.joined(high, name)
        low.data.materials.clear()
        have = sum(len(f.vertices) - 2 for f in low.data.polygons)
        if have > triangles:
            reduce = low.modifiers.new("reduce", "DECIMATE")
            reduce.ratio = triangles / have
            stone.select([low])
            bpy.ops.object.modifier_apply(modifier="reduce")
        low.data.shade_smooth()
    elif way == "sheet":  # too thin to wrap as it is
        thick = stone.joined(high, name)
        solid = thick.modifiers.new("thick", "SOLIDIFY")
        solid.thickness, solid.offset = 0.012, 0
        bpy.ops.object.modifier_apply(modifier="thick")
        low = stone.shell([thick], name, triangles, voxel)
        bpy.data.objects.remove(thick)
    else:
        low = stone.shell(high, name, triangles, voxel)
    # When meshes are joined for baking, UV maps with different names would stay apart.
    while low.data.uv_layers:
        low.data.uv_layers.remove(low.data.uv_layers[0])
    low.name = name
    low["whole"] = way != "thin"
    return low


def unfold(lows):
    """One shared UV map: large pieces for what was wrapped, Blender's own projection for blades and shafts."""
    for low in lows:
        if low["whole"]:
            stone.chart(low)
        else:
            low.data.uv_layers.new(name="uv")
            stone.select([low])
            bpy.ops.object.mode_set(mode="EDIT")
            bpy.ops.mesh.select_all(action="SELECT")
            bpy.ops.uv.smart_project(angle_limit=math.radians(82), island_margin=0.002)
            bpy.ops.object.mode_set(mode="OBJECT")
    bake.unwrap(lows, margin=0.002, keep=True)


if __name__ == "__main__":
    rest = sys.argv[3:]
    only = [a for a in rest if a in {f.__name__ for f in ALL}]
    rig.reset()
    lows, highs = [], []
    for i, make in enumerate(ALL):
        if only and make.__name__ not in only:
            continue
        high, way = make(np.random.default_rng(100 + i))
        for ob in high:
            stone.select([ob])
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        low = lighten(high, "prop-" + make.__name__, way)
        points = np.array([v.co for v in low.data.vertices])
        if np.ptp(points, axis=0).max() > 1:
            raise ValueError(low.name + " is too big")
        print(low.name, "triangles", sum(len(f.vertices) - 2 for f in low.data.polygons), "tall %.3f" % (points[:, 2].max() * SHRINK),
              "reach %.3f" % (np.hypot(points[:, 0], points[:, 1]).max() * SHRINK), flush=True)
        # Side by side, so that no ray meets a neighbour.
        for ob in [low, *high]:
            ob.location = (len(lows) % 3 * 0.85, -(len(lows) // 3) * 0.85, 0)
        lows.append(low)
        highs += high
    if "--look" in rest:
        import look
        look.at(rest[rest.index("--look") + 1], lows if "--low" in rest else highs, lows)
        sys.exit()
    draft = "--draft" in rest
    out = rest[rest.index("--out") + 1] if "--out" in rest else None  # another folder, to swap the whole set in at once
    unfold(lows)
    if "--keep-textures" not in rest:
        stone.bake_maps(lows, "props", highs, 512 if draft else 1024, 0.012, 0.03, out)
    for low in lows:
        low.location = (0, 0, 0)
        export.export_prop([low], f"{out or HERE + '/../../../Dots/Models'}/{low.name}.unit", scale=SHRINK,
                           lods=[(1500, 100_000), (1000, 160), (700, 60)] if low.name == "prop-grass" else export.PROP_LODS)  # blades collapse
