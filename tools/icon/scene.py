"""The app icon, rendered in Blender's Cycles from the game's own models.

    python3 tools/icon/scene.py icon <out.png> <width> <height> <samples> [name=value ...]

Blender's space: z up, 1 unit is a fighter's height. The soldier stands at the origin with
his back to us, facing +y, where the monster is."""
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/forge"))
import unitfile  # noqa: E402

from picture import finish, read, save  # noqa: E402

TEXTURES = ROOT / "assets/textures"
CORONA, FIRE = (1.0, 0.80, 0.54), (1.0, 0.16, 0.020)


# Scene parts

def fresh(samples):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.render.threads_mode, scene.render.threads = "FIXED", 2
    scene.cycles.samples = samples
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.02
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 5
    scene.cycles.sample_clamp_indirect = 6
    scene.cycles.caustics_reflective = scene.cycles.caustics_refractive = False
    scene.view_layers[0].use_pass_z = True
    scene.render.film_transparent = True  # the sky is painted in afterwards, behind clean edges
    return scene


def link(name, data):
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def mesh(name, points, faces, uv=None):
    data = bpy.data.meshes.new(name)
    size = faces.shape[1]
    data.vertices.add(len(points))
    data.vertices.foreach_set("co", np.asarray(points, "f4").ravel())
    data.loops.add(faces.size)
    data.loops.foreach_set("vertex_index", np.asarray(faces, "i4").ravel())
    data.polygons.add(len(faces))
    data.polygons.foreach_set("loop_start", np.arange(0, faces.size, size, "i4"))
    data.polygons.foreach_set("use_smooth", np.ones(len(faces), bool))
    if uv is not None:
        layer = data.uv_layers.new(name="uv")
        layer.uv.foreach_set("vector", np.asarray(uv, "f4").ravel())
    data.update()
    data.validate()
    return link(name, data)


def principled(name):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    return material, material.node_tree, material.node_tree.nodes["Principled BSDF"]


def textured(name, scale=None, bump=1.0, glow=0.0):
    """Colour, normal, and occlusion-roughness-metal maps, as the game uses them. The colour's
    alpha holds a monster's heat, which `glow` lights."""
    material, tree, surface = principled(name)

    def picture(kind, is_data):
        node = tree.nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(str(TEXTURES / f"{name}_{kind}.png"))
        node.image.alpha_mode = "CHANNEL_PACKED"
        if is_data:
            node.image.colorspace_settings.name = "Non-Color"
        if scale:
            tree.links.new(place.outputs[0], node.inputs[0])
        return node

    if scale:
        place = tree.nodes.new("ShaderNodeMapping")
        place.inputs["Scale"].default_value = (scale, scale, 1)
        where = tree.nodes.new("ShaderNodeTexCoord")
        tree.links.new(where.outputs["Object"], place.inputs[0])
    color, orm, normal = picture("color", False), picture("orm", True), picture("normal", True)
    parts, turn = tree.nodes.new("ShaderNodeSeparateColor"), tree.nodes.new("ShaderNodeNormalMap")
    turn.inputs["Strength"].default_value = bump
    tree.links.new(color.outputs[0], surface.inputs["Base Color"])
    tree.links.new(orm.outputs[0], parts.inputs[0])
    tree.links.new(parts.outputs[1], surface.inputs["Roughness"])
    tree.links.new(parts.outputs[2], surface.inputs["Metallic"])
    tree.links.new(normal.outputs[0], turn.inputs["Color"])
    tree.links.new(turn.outputs[0], surface.inputs["Normal"])
    if glow:
        cool, heat = tree.nodes.new("ShaderNodeMath"), tree.nodes.new("ShaderNodeValToRGB")
        share = tree.nodes.new("ShaderNodeAttribute")
        share.attribute_name = "heat"
        cool.operation = "MULTIPLY"
        tree.links.new(color.outputs["Alpha"], cool.inputs[0])
        tree.links.new(share.outputs["Fac"], cool.inputs[1])
        stops = heat.color_ramp.elements
        stops[0].color, stops[1].color = (0, 0, 0, 1), (1, 0.22, 0.026, 1)
        for at, shade in ((0.3, (0.10, 0.004, 0.0008, 1)), (0.65, (0.52, 0.045, 0.005, 1))):
            stops.new(at).color = shade
        tree.links.new(cool.outputs[0], heat.inputs[0])
        tree.links.new(heat.outputs[0], surface.inputs["Emission Color"])
        surface.inputs["Emission Strength"].default_value = glow
    return material


def fighter(name, clip, seconds=0.0, place=(0, 0, 0), turn=0.0, size=1.0, lean=0.0, glow=0.0, calm=1.0):
    """One of the game's own fighters, facing us. `calm` cools a monster's fire below
    the face, so the eyes burn brightest."""
    unit = unitfile.Unit(str(ROOT / f"Dots/Models/{name}.unit"))
    used, faces = np.unique(unit.triangles(0), return_inverse=True)
    info = unit.info["clips"][clip]
    frame = info["first"] + min(round(seconds * info["fps"]), info["count"] - 1)
    x, y, z = np.asarray(unit.posed(frame))[used].T
    uv = np.asarray(unit.vertices["uv"], float)[used]
    uv[:, 1] = 1 - uv[:, 1]
    faces = faces.reshape(-1, 3)
    ob = mesh(name, np.stack([x, -z, y], 1), faces, uv[faces].reshape(-1, 2))
    if glow:
        face = np.clip((0.17 - np.abs(x)) / 0.03, 0, 1) * np.clip((z - 0.24) / 0.03, 0, 1) * np.clip((y - 0.48) / 0.03, 0, 1)
        ob.data.attributes.new("heat", "FLOAT", "POINT").data.foreach_set("value", (calm + (1 - calm) * face).astype("f4"))
    ob.data.materials.append(textured(name, glow=glow))
    ob.location, ob.scale = place, (size,) * 3
    ob.rotation_euler = (math.radians(lean), 0, math.radians(turn))
    return ob


def ground(size=60):
    ob = mesh("ground", [(-size, -size, 0), (size, -size, 0), (size, size, 0), (-size, size, 0)], np.array([[0, 1, 2, 3]]))
    ob.data.materials.append(textured("ground", 0.25))
    return ob


def lamp(kind, place, power, color, size=0.1, aim=None):
    data = bpy.data.lights.new("lamp", kind)
    data.energy, data.color = power, color
    if kind == "AREA":
        data.size = size
    elif kind == "SUN":
        data.angle = size
    else:
        data.shadow_soft_size = size
    ob = link("lamp", data)
    ob.location = place
    if aim:
        ob.rotation_euler = (Vector(aim) - Vector(place)).to_track_quat("-Z", "Y").to_euler()
    return ob


def ring(radius, power, width=0.012, place=(0, 0, 0.012)):
    """The Vigil's light on the ground, unbroken."""
    bpy.ops.mesh.primitive_torus_add(
        location=place, major_radius=radius, minor_radius=width, major_segments=160, minor_segments=10)
    ob = bpy.context.object
    ob.scale.z = 0.4
    material, _, surface = principled("light")
    surface.inputs["Emission Color"].default_value = (*CORONA, 1)
    surface.inputs["Emission Strength"].default_value = power
    ob.data.materials.append(material)


def sky(color, power):
    world = bpy.data.worlds.new("sky")
    bpy.context.scene.world = world
    world.use_nodes = True
    back = world.node_tree.nodes["Background"]
    back.inputs[0].default_value, back.inputs[1].default_value = (*color, 1), power


def camera(place, aim, view):
    """`view` is the vertical angle in degrees."""
    data = bpy.data.cameras.new("camera")
    ob = link("camera", data)
    ob.location = place
    ob.rotation_euler = (Vector(aim) - Vector(place)).to_track_quat("-Z", "Y").to_euler()
    data.sensor_fit = "VERTICAL"
    data.angle = math.radians(view)
    data.clip_end = 500
    bpy.context.scene.camera = ob


# Pictures

def take(width, height, scratch):
    """Renders to an uncompressed EXR file."""
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = width, height
    settings = scene.render.image_settings
    settings.media_type = "MULTI_LAYER_IMAGE"
    settings.file_format, settings.color_depth, settings.exr_codec = "OPEN_EXR_MULTILAYER", "32", "NONE"
    settings.use_exr_interleave = True
    scene.render.filepath = scratch
    bpy.ops.render.render(write_still=True)


def icon(o):
    ground()
    fighter("giant", "idle", place=(0, o.get("y", 4.1), o.get("z", -2.12)), size=o.get("size", 4.75),
            turn=o.get("turn", 0), lean=o.get("lean", -18), glow=o.get("glow", 34), calm=o.get("calm", 0.35))
    fighter("shieldbearer", "brace", seconds=0.4, turn=180 + o.get("face", 0))
    ring(0.44, o.get("ring", 16))
    sky((0.10, 0.13, 0.19), o.get("sky", 0.05))
    # Cold light along the left edges, fire from behind and from the throat.
    lamp("AREA", (-4.5, 1.5, 5), o.get("cold", 120), (0.60, 0.74, 1.0), 2, (0, 1.5, 1.2))
    lamp("AREA", (0, 9, 6), o.get("back", 1500), (1.0, 0.36, 0.11), 5, (0, 3, 2))
    lamp("POINT", (0, 1.5, 0.9), o.get("breath", 14), FIRE, 0.4)
    camera((0, -5.2, o.get("eye", 0.8)), (0, 0, o.get("look", 1.02)), o.get("view", 24.5))
    return dict(
        mist=o.get("mist", 0.010), sun=(o.get("sunx", 0.5), o.get("suny", 0.215), o.get("sunr", 0.185)),
        haze=tuple(c * o.get("haze", 0.75) for c in (0.26, 0.026, 0.005)), power=o.get("sun", 1.6),
        spread=o.get("spread", 1.7), exposure=o.get("exposure", 1.12),
        breath=(0.5, o.get("breathy", 0.70), o.get("breathr", 0.16), o.get("fog", 0.78), 6.0))


SCENES = {"icon": icon}

if __name__ == "__main__":
    name, out = sys.argv[1:3]
    width, height, samples = map(int, sys.argv[3:6])
    options = {k: float(v) for k, v in (a.split("=") for a in sys.argv[6:])}
    fresh(samples)
    look = SCENES[name](options)
    if not options.pop("again", 0):  # again=1 only finishes the last render anew
        take(width, height, out + ".exr")
    save(finish(*read(out + ".exr"), **look), out)
