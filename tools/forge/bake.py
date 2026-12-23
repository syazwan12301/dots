"""Turns a detailed model with any Blender materials into the game's three textures, with Cycles on two threads."""
import os
import time

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCES = os.path.join(HERE, "../../assets/textures")


def _select(objects, active):
    for ob in bpy.context.selected_objects:
        ob.select_set(False)
    for ob in objects:
        ob.hide_set(False)
        ob.select_set(True)
    bpy.context.view_layer.objects.active = active


def unwrap(objects, margin=0.004, angle=66, keep=False):
    """One UV map for all the meshes together, with no overlaps. `ob["uv_scale"] = 2` gives a part twice the sharpness.
    `keep=True` keeps the islands there are and only packs them."""
    objects = list(objects)
    for ob in objects:
        if not ob.data.uv_layers:
            ob.data.uv_layers.new(name="uv")
            if keep:
                raise ValueError(f"{ob.name} has no UV map to keep")
    _select(objects, objects[0])
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    if not keep:
        bpy.ops.uv.smart_project(angle_limit=np.radians(angle), island_margin=margin)
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.average_islands_scale()
    bpy.ops.object.mode_set(mode="OBJECT")
    for ob in objects:
        scale = ob.get("uv_scale", 1)
        if scale != 1:
            layer = ob.data.uv_layers.active.data
            uv = np.empty(len(layer) * 2)
            layer.foreach_get("uv", uv)
            layer.foreach_set("uv", uv * scale)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.select_all(action="SELECT")
    bpy.ops.uv.pack_islands(margin=margin, rotate=True)
    bpy.ops.object.mode_set(mode="OBJECT")


def _principled(material):
    return next((n for n in material.node_tree.nodes if n.type == "BSDF_PRINCIPLED"), None) if material.node_tree else None


def _show(material, what):
    """Makes the material glow with one of its own inputs, so that Cycles can bake it. Returns how to undo that."""
    tree, shader = material.node_tree, _principled(material)
    end = next(n for n in tree.nodes if n.type == "OUTPUT_MATERIAL" and n.is_active_output)
    was = end.inputs["Surface"].links[0].from_socket if end.inputs["Surface"].links else None
    made = [tree.nodes.new("ShaderNodeEmission")]
    glow = made[0]

    def feed(name, socket):
        source = shader.inputs[name]
        if source.links:
            tree.links.new(source.links[0].from_socket, socket)
        elif source.type == "RGBA":
            socket.default_value = source.default_value
        else:
            v = source.default_value
            socket.default_value = (v, v, v, 1) if socket.type == "RGBA" else v

    if shader is None:
        glow.inputs["Color"].default_value = (0, 0, 0, 1)
    elif what == "Emission":
        feed("Emission Color", glow.inputs["Color"])
        feed("Emission Strength", glow.inputs["Strength"])
    else:
        feed(what, glow.inputs["Color"])
    tree.links.new(glow.outputs[0], end.inputs["Surface"])

    def undo():
        if was:
            tree.links.new(was, end.inputs["Surface"])
        for n in made:
            tree.nodes.remove(n)
    return undo


def bake(low, name, high=None, size=1024, cage=0.02, rays=0.05, occlusion=64, out=SOURCES, glow=1.0, maps=None):
    """Bakes <name>_color, _normal and _orm. `low`: the meshes to export, with their shared UV map. `high`: the detailed ones;
    without them the low ones' own materials are baked. `cage` is how far out rays start, and `rays` how far they go.
    Emission strength times `glow` becomes the emissive mask, 0 to 1. Returns {map: file}."""
    from PIL import Image

    scene, start = bpy.context.scene, time.time()
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.render.threads_mode, scene.render.threads = "FIXED", 2
    scene.cycles.use_denoising = False
    if scene.world is None:
        scene.world = bpy.data.worlds.new("world")

    # Cycles fills one image per object, so bake onto a joined copy.
    copies = []
    for ob in low:
        copy = ob.copy()
        copy.data = ob.data.copy()
        scene.collection.objects.link(copy)
        for m in [m for m in copy.modifiers if m.type == "ARMATURE"]:
            copy.modifiers.remove(m)
        copies.append(copy)
    _select(copies, copies[0])
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(copies) > 1:
        bpy.ops.object.join()
    target = bpy.context.view_layer.objects.active
    if high or not any(target.data.materials):
        target.data.materials.clear()
        blank = bpy.data.materials.new("bake")
        blank.use_nodes = True
        target.data.materials.append(blank)
    image = bpy.data.images.new("bake", size, size, float_buffer=True, alpha=True)
    image.colorspace_settings.name = "Non-Color"
    nodes = []
    for m in {m for m in target.data.materials if m}:
        node = m.node_tree.nodes.new("ShaderNodeTexImage")
        node.image = image
        m.node_tree.nodes.active = node
        nodes.append((m, node))
    # Only the detailed model may be hit by rays, and nothing else may shade it.
    keep = {target, *(high or [])}
    hidden = [o for o in scene.objects if o not in keep and not o.hide_render]
    for ob in hidden:
        ob.hide_render = True
    seen = {s.material for o in (high or [target]) for s in o.material_slots if s.material}

    def run(kind, samples):
        scene.cycles.samples = samples
        image.pixels.foreach_set(np.zeros(size * size * 4, "f4"))
        _select([*(high or []), target], target)
        extra = {"use_selected_to_active": True, "cage_extrusion": cage, "max_ray_distance": rays} if high else {}
        bpy.ops.object.bake(type=kind, margin=16, margin_type="EXTEND", use_clear=False, **extra)
        out = np.empty(size * size * 4, "f4")
        image.pixels.foreach_get(out)
        return out.reshape(size, size, 4)[::-1]

    def own(what):
        undo = [_show(m, what) for m in seen]
        try:
            return run("EMIT", 4)
        finally:
            for u in undo:
                u()

    wanted, files = maps or ("color", "normal", "orm"), {}
    os.makedirs(out, exist_ok=True)

    def save(kind, pixels):
        files[kind] = os.path.abspath(os.path.join(out, f"{name}_{kind}.png"))
        Image.fromarray((np.clip(pixels, 0, 1) * 255 + 0.5).astype(np.uint8)).save(files[kind], optimize=True)

    if "color" in wanted:
        c = np.clip(own("Base Color")[..., :3], 0, 1)
        c = np.where(c < 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-6) ** (1 / 2.4) - 0.055)
        save("color", np.dstack([c, own("Emission")[..., :3].max(2) * glow]))
    if "normal" in wanted:
        n = run("NORMAL", 4)[..., :3]
        n[(n == 0).all(2)] = (0.5, 0.5, 1)
        save("normal", n)
    if "orm" in wanted:
        save("orm", np.dstack([run("AO", occlusion)[..., 0], own("Roughness")[..., 0], own("Metallic")[..., 0]]))

    for m, node in nodes:
        m.node_tree.nodes.remove(node)
    for ob in hidden:
        ob.hide_render = False
    bpy.data.objects.remove(target)
    bpy.data.images.remove(image)
    print(f"forge: baked {name} at {size} in {time.time() - start:.0f} s")
    return files
