"""Broken stone for walls, ruins and rubble: rough blocks, their material and a light shell round them."""
import glob
import math

import bpy
import mathutils
import numpy as np
from mathutils import noise as waves


def image(path, is_data):
    picture = bpy.data.images.load(path, check_existing=True)
    picture.colorspace_settings.name = "Non-Color" if is_data else "sRGB"
    return picture


def material(cache, scan="rock_boulder_dry", tone=(0.15, 0.148, 0.146), scale=0.9, contrast=1.15, ash=0.6, soot=0.5, splash=0.1):
    """A scan wrapped round the shape from three sides, tinted, with ash on what faces up and soot in the hollows."""
    m = bpy.data.materials.new("stone " + scan)
    m.use_nodes = True
    nodes, links = m.node_tree.nodes, m.node_tree.links
    shader = nodes["Principled BSDF"]

    def add(kind, **settings):
        node = nodes.new("ShaderNode" + kind)
        for key, value in settings.items():
            setattr(node, key, value)
        return node

    def maths(kind, a, b, clamp=False):
        node = add("Math", operation=kind, use_clamp=clamp)
        for socket, value in zip(node.inputs, (a, b)):
            if isinstance(value, (int, float)):
                socket.default_value = value
            else:
                links.new(value, socket)
        return node.outputs[0]

    def mix(a, b, amount, blend="MIX"):
        node = add("Mix", data_type="RGBA", blend_type=blend)
        for socket, value in ((node.inputs[0], amount), (node.inputs[6], a), (node.inputs[7], b)):
            if isinstance(value, (int, float)):
                socket.default_value = value
            elif isinstance(value, tuple):
                socket.default_value = (*value, 1)
            else:
                links.new(value, socket)
        return node.outputs[2]

    place = add("TexCoord")
    size = add("Mapping")
    size.inputs["Scale"].default_value = (scale,) * 3
    links.new(place.outputs["Object"], size.inputs["Vector"])

    def read(label, is_data):
        node = add("TexImage", projection="BOX", projection_blend=0.25)
        node.image = image(glob.glob(f"{cache}/{scan}/{label}.*")[0], is_data)
        links.new(size.outputs["Vector"], node.inputs["Vector"])
        return node.outputs["Color"]

    mean = np.array(image(glob.glob(f"{cache}/{scan}/color.*")[0], False).pixels[:400000]).reshape(-1, 4)[:, :3].mean(0)
    mean = float(np.where(mean < 0.04, mean / 12.9, ((mean + 0.055) / 1.055) ** 2.4).mean())
    grey = add("RGBToBW")
    links.new(read("color", False), grey.inputs[0])
    light = maths("POWER", maths("DIVIDE", grey.outputs[0], mean), contrast)
    # Each block has its own shade.
    own = add("VertexColor", layer_name="tone")
    base = mix(tone, own.outputs["Color"], 1.0, "MULTIPLY")
    lit = add("CombineColor")
    for socket in lit.inputs:
        links.new(light, socket)
    color = mix(base, lit.outputs[0], 1.0, "MULTIPLY")

    cloud = add("TexNoise")
    cloud.inputs["Scale"].default_value, cloud.inputs["Detail"].default_value = 5, 8
    links.new(place.outputs["Object"], cloud.inputs["Vector"])
    form = add("NewGeometry")
    hollow = add("AmbientOcclusion", samples=8)
    hollow.inputs["Distance"].default_value = 0.09
    dark = maths("SUBTRACT", 1, hollow.outputs["AO"], True)
    color = mix(color, (0.018, 0.016, 0.015), maths("MULTIPLY", maths("POWER", dark, 0.8), 1.15, True))
    # Rain has run soot down the faces.
    streak = add("TexNoise")
    streak.inputs["Scale"].default_value, streak.inputs["Detail"].default_value = 7, 4
    thin = add("Mapping")
    thin.inputs["Scale"].default_value = (1, 1, 0.12)
    links.new(place.outputs["Object"], thin.inputs["Vector"])
    links.new(thin.outputs["Vector"], streak.inputs["Vector"])
    run = maths("MULTIPLY", maths("MULTIPLY", maths("SUBTRACT", streak.outputs[0], 0.45), 4, True), soot, True)
    color = mix(color, (0.03, 0.028, 0.027), run)
    up = add("SeparateXYZ")
    links.new(form.outputs["Normal"], up.inputs[0])
    flat = maths("MULTIPLY", maths("SUBTRACT", up.outputs[2], 0.55), 3.2, True)
    dust = maths("MULTIPLY", maths("MULTIPLY", flat, maths("MULTIPLY", maths("SUBTRACT", cloud.outputs[0], 0.3), 3.5, True)), ash, True)
    color = mix(color, (0.2, 0.194, 0.185), dust)
    # Mud has splashed up from the ground.
    height = add("SeparateXYZ")
    links.new(form.outputs["Position"], height.inputs[0])
    low = maths("ADD", splash - 0.05, maths("MULTIPLY", cloud.outputs[0], min(0.5, splash * 3.5) + 0.05))
    muddy = maths("SUBTRACT", low, height.outputs[2])
    color = mix(color, (0.026, 0.022, 0.019), maths("MULTIPLY", muddy, 0.6 / splash, True))
    links.new(color, shader.inputs["Base Color"])
    links.new(maths("ADD", maths("MULTIPLY", read("rough", True), 0.35), 0.55), shader.inputs["Roughness"])
    bump = add("Bump")
    bump.inputs["Strength"].default_value, bump.inputs["Distance"].default_value = 1.0, 0.03
    links.new(read("height", True), bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    return m


def rock(name, size, at, turn, paint, rng, wear=1.0, cuts=20, round_off=0.02, broken=None):
    """One rough block: chiselled faces, chipped edges and corners. `size` and `at` in steps.
    `broken`: directions from which a big piece has been split off."""
    count = [max(2, min(cuts, round(cuts * s / max(size)))) for s in size]
    # A box as a grid of points on six faces, then welded.
    bpy.ops.mesh.primitive_cube_add(size=1)
    ob = bpy.context.object
    ob.name = name
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.subdivide(number_cuts=max(count), smoothness=0)
    bpy.ops.object.mode_set(mode="OBJECT")
    p = np.empty(len(ob.data.vertices) * 3)
    ob.data.vertices.foreach_get("co", p)
    p = p.reshape(-1, 3) * size
    half = np.array(size) / 2
    # Round the edges: pull points onto a rounded box.
    core = np.clip(p, -(half - round_off), half - round_off)
    out = p - core
    length = np.linalg.norm(out, axis=1, keepdims=True)
    p = np.where(length > 1e-6, core + out / np.maximum(length, 1e-6) * round_off, p)
    # Corners and edges knocked off by slanting planes.
    planes = []
    for i in range(30):
        sign = rng.choice([-1, 1], 3).astype(float)
        if i % 3:  # along an edge, else across a corner
            sign[rng.integers(0, 3)] *= rng.uniform(-0.3, 0.3)
        normal = sign * rng.uniform(0.5, 1.5, 3)
        normal /= np.linalg.norm(normal)
        deep = rng.uniform(0.002, 0.02) if i > 3 else rng.uniform(0.015, 0.06)
        planes.append((normal, (np.abs(normal) * half).sum() - deep * wear))
    for direction in broken or []:
        for _ in range(7):
            normal = np.array(direction, float) + rng.normal(0, 0.33, 3)
            normal /= np.linalg.norm(normal)
            planes.append((normal, (np.abs(normal) * half).sum() * rng.uniform(0.42, 0.75)))
    for normal, reach in planes:
        over = p @ normal - reach
        p = p - np.where(over > 0, over, 0)[:, None] * normal
    seed = mathutils.Vector(rng.uniform(-50, 50, 3))
    normals = p - np.clip(p, -(half - 0.03), half - 0.03)
    normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-6)
    for i, point in enumerate(p):
        at_point = mathutils.Vector(point) * 6 + seed
        swell = waves.fractal(at_point, 0.9, 2.1, 5) * 0.007 * wear
        # Flakes have a sharp rim and a flat floor.
        chip = min(max(0.0, waves.fractal(at_point * 1.3 + seed, 0.8, 2.2, 3) - 0.36) * 0.2, 0.011) * wear
        p[i] = point + normals[i] * (swell - chip)
    ob.data.vertices.foreach_set("co", p.ravel())
    ob.data.update()
    ob.location, ob.rotation_euler = at, turn
    ob.data.shade_smooth()
    shade = float(np.clip(rng.normal(1, 0.17), 0.65, 1.4))
    warm = rng.normal(0, 0.03)
    tone = ob.data.color_attributes.new("tone", "FLOAT_COLOR", "POINT")
    tone.data.foreach_set("color", np.tile([shade * (1 + warm), shade, shade * (1 - warm), 1], len(p)))
    ob.data.materials.append(paint)
    return ob


def rubble(rng, paint, count, reach, small=0.03, big=0.11, clear=None):
    """Broken bits lying round the origin, within `reach` (x, y)."""
    out = []
    while len(out) < count:
        a, far = rng.uniform(0, 2 * math.pi), rng.uniform(0.35, 1) ** 0.6
        x, y = reach[0] * far * math.cos(a), reach[1] * far * math.sin(a)
        s = small + (big - small) * rng.random() ** 2.5
        if clear and clear(x, y, s):
            continue
        size = s * rng.uniform(0.6, 1.2, 3)
        out.append(rock(f"bit {len(out)}", size, (x, y, size[2] * 0.32), rng.uniform(-0.5, 0.5, 3) + (0, 0, a), paint, rng,
                        wear=min(1, s * 7), cuts=7, round_off=s * 0.1))
    return out


def select(objects, active=None):
    bpy.ops.object.select_all(action="DESELECT")
    for ob in objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = active or objects[0]


def joined(objects, name):
    """One applied copy of several meshes."""
    copies = []
    for ob in objects:
        copy = ob.copy()
        copy.data = ob.data.copy()
        bpy.context.scene.collection.objects.link(copy)
        copies.append(copy)
    select(copies)
    if len(copies) > 1:
        bpy.ops.object.join()
    out = bpy.context.object
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    out.name = name
    return out


def shell(objects, name, triangles, voxel=0.012, floor=0.0):
    """One closed mesh round the objects with about `triangles` triangles, cut flat and open at the ground."""
    out = joined(objects, name)
    if max(out.dimensions) > 900 * voxel:
        raise ValueError(f"{name} is {max(out.dimensions):.2f} wide: too big for voxels of {voxel}")
    out.data.remesh_voxel_size = voxel
    bpy.ops.object.voxel_remesh()
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.bisect(plane_co=(0, 0, floor), plane_no=(0, 0, 1), clear_inner=True)
    bpy.ops.object.mode_set(mode="OBJECT")
    for _ in range(3):  # open rims are kept, so the first try can stay above the target
        have = sum(len(f.vertices) - 2 for f in out.data.polygons)
        if have <= triangles * 1.03:
            break
        reduce = out.modifiers.new("reduce", "DECIMATE")
        reduce.ratio = triangles / have
        bpy.ops.object.modifier_apply(modifier="reduce")
    crumbs(out)
    out.data.materials.clear()
    out.data.shade_smooth()
    return out


def crumbs(ob, smallest=12):
    """Removes loose splinters left over by the wrapping."""
    import bmesh

    bm = bmesh.new()
    bm.from_mesh(ob.data)
    seen, gone = set(), []
    for start in bm.verts:
        if start in seen:
            continue
        seen.add(start)
        part, queue = [], [start]
        while queue:
            v = queue.pop()
            part.append(v)
            for e in v.link_edges:
                w = e.other_vert(v)
                if w not in seen:
                    seen.add(w)
                    queue.append(w)
        if len({f for v in part for f in v.link_faces}) < smallest:
            gone += part
    bmesh.ops.delete(bm, geom=gone, context="VERTS")
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    bm.to_mesh(ob.data)
    bm.free()


def bake_maps(low, name, high, size, cage, rays, out=None):
    """The game's three textures. Occlusion is soft and by far the slowest, so that map is baked at half the size."""
    import bake
    from PIL import Image

    out = out or bake.SOURCES
    bake.bake(low, name, high=high, size=size, cage=cage, rays=rays, maps=("color", "normal"), out=out)
    path = bake.bake(low, name, high=high, size=size // 2, cage=cage, rays=rays, occlusion=12, maps=("orm",), out=out)["orm"]
    Image.open(path).resize((size, size), Image.Resampling.BICUBIC).save(path)


def chart(ob, smallest=14):
    """Unfolds a rough mesh into few large pieces, where Blender's own projection makes hundreds of tiny ones: faces go to the
    side of a box they face, judged by the average of their surroundings, and crumbs join the piece next to them."""
    import bmesh

    axes = np.vstack([np.eye(3), -np.eye(3)])
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bm.faces.ensure_lookup_table()
    near = [[f.index for e in face.edges for f in e.link_faces if f is not face] for face in bm.faces]
    area = np.array([f.calc_area() for f in bm.faces])[:, None]
    normals = np.array([f.normal for f in bm.faces]) * area
    for _ in range(4):
        normals = normals + np.array([normals[n].sum(0) if n else (0, 0, 0) for n in near]) * 0.6
        normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-9)
        normals *= area
    side = (normals @ axes.T).argmax(1)
    for _ in range(25):
        piece, count = np.full(len(side), -1), []
        for start in range(len(side)):
            if piece[start] >= 0:
                continue
            piece[start], queue, size = len(count), [start], 0
            while queue:
                face = queue.pop()
                size += 1
                for other in near[face]:
                    if piece[other] < 0 and side[other] == side[face]:
                        piece[other] = len(count)
                        queue.append(other)
            count.append(size)
        changed = False
        for face in range(len(side)):
            if count[piece[face]] < smallest:
                outside = [side[n] for n in near[face] if piece[n] != piece[face] and count[piece[n]] >= count[piece[face]]]
                if outside:
                    side[face], changed = max(set(outside), key=outside.count), True
        if not changed:
            break
    for edge in bm.edges:
        edge.seam = len({side[f.index] for f in edge.link_faces}) > 1 or len(edge.link_faces) > 2
    bm.to_mesh(ob.data)
    bm.free()
    if not ob.data.uv_layers:
        ob.data.uv_layers.new(name="uv")
    select([ob])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0.002)
    bpy.ops.object.mode_set(mode="OBJECT")
