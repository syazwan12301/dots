"""The app icon and the key art, rendered in Blender's Cycles from the game's own models.

    python3 tools/icon/scene.py <icon|wide|tall> <monster.npz> <out.png> <width> <height> <samples> [name=value ...]

The monster is the full sculpt, which is not kept: `python3 tools/forge/brood/brute.py monster.npz .005` makes it.
Blender's space: z up, 1 unit is a fighter's height. The soldier stands at the origin with
his back to us, facing +y, where the monster is."""
import math
import sys
from pathlib import Path

import bpy
import numpy as np
from mathutils import Vector
from PIL import Image
from scipy.ndimage import gaussian_filter

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools/forge"))
import unitfile  # noqa: E402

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


def textured(name, scale=None, bump=1.0):
    """Colour, normal, and occlusion-roughness-metal maps, as the game uses them."""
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
    return material


def soldier(name="shieldbearer", clip="idle", seconds=0.0, place=(0, 0, 0), turn=0.0, size=1.0):
    """One of the game's own fighters. A turn of 0 shows us his back."""
    unit = unitfile.Unit(str(ROOT / f"Dots/Models/{name}.unit"))
    used, faces = np.unique(unit.triangles(0), return_inverse=True)
    info = unit.info["clips"][clip]
    frame = info["first"] + min(round(seconds * info["fps"]), info["count"] - 1)
    p = np.asarray(unit.posed(frame))[used]
    points = np.stack([p[:, 0], -p[:, 2], p[:, 1]], 1)
    uv = np.asarray(unit.vertices["uv"], float)[used]
    uv[:, 1] = 1 - uv[:, 1]
    faces = faces.reshape(-1, 3)
    ob = mesh(name, points, faces, uv[faces].reshape(-1, 2))
    ob.data.materials.append(bpy.data.materials.get(name) or textured(name))
    ob.location, ob.scale = place, (size,) * 3
    ob.rotation_euler = (0, 0, math.pi + math.radians(turn))
    return ob


def monster(path, place, size, glow, lean=0.0, turn=0.0):
    """The sculpt, coloured by what the sculptor stored at every point."""
    with np.load(path) as data:
        ob = mesh("monster", data["v"], data["f"])
        for name in ("color", "orm", "heat"):
            value = np.asarray(data[name], "f4")
            if value.ndim == 1:
                value = np.repeat(value[:, None], 3, 1)
            value = np.concatenate([value, np.ones((len(value), 1), "f4")], 1)
            ob.data.attributes.new(name, "FLOAT_COLOR", "POINT").data.foreach_set("color", value.ravel())
    material, tree, surface = principled("hide")

    def stored(name):
        node = tree.nodes.new("ShaderNodeAttribute")
        node.attribute_name = name
        return node

    parts, ramp = tree.nodes.new("ShaderNodeSeparateColor"), tree.nodes.new("ShaderNodeValToRGB")
    tree.links.new(stored("color").outputs["Color"], surface.inputs["Base Color"])
    tree.links.new(stored("orm").outputs["Color"], parts.inputs[0])
    tree.links.new(parts.outputs[1], surface.inputs["Roughness"])
    heat = ramp.color_ramp.elements
    heat[0].color, heat[1].color = (0, 0, 0, 1), (1, 0.22, 0.026, 1)
    for at, color in ((0.3, (0.10, 0.004, 0.0008, 1)), (0.65, (0.52, 0.045, 0.005, 1))):
        heat.new(at).color = color
    tree.links.new(stored("heat").outputs["Fac"], ramp.inputs[0])
    tree.links.new(ramp.outputs[0], surface.inputs["Emission Color"])
    surface.inputs["Emission Strength"].default_value = glow
    ob.data.materials.append(material)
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


def read(path):
    """Linear light and the distance of every pixel, from such a file."""
    data = Path(path).read_bytes()
    at, names, types, box = 8, [], [], None
    while data[at]:
        end = data.index(0, at)
        name, at = data[at:end], end + 1
        at = data.index(0, at) + 1
        size, at = int.from_bytes(data[at:at + 4], "little"), at + 4
        value, at = data[at:at + size], at + size
        if name == b"dataWindow":
            box = np.frombuffer(value, "<i4")
        if name == b"channels":
            k = 0
            while value[k]:
                end = value.index(0, k)
                names.append(value[k:end].decode())
                types.append(int.from_bytes(value[end + 1:end + 5], "little"))
                k = end + 17
    if any(kind != 2 for kind in types):
        raise ValueError("expected 32-bit floats")
    width, height = box[2] - box[0] + 1, box[3] - box[1] + 1
    start = at + 1 + 8 * height
    rows = np.frombuffer(data, np.uint8, height * (8 + 4 * width * len(names)), start).reshape(height, -1)
    planes = rows[:, 8:].copy().view("<f4").reshape(height, len(names), width)

    def plane(ending):
        return planes[:, next(i for i, n in enumerate(names) if n.endswith(ending))]

    light = np.stack([plane(f"Combined.{c}") for c in "RGB"], 2)
    return light.astype(np.float64), plane("Depth.Z").astype(np.float64)


def encode(x):
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - 0.055)


def finish(light, distance, mist=0.0, haze=(0.05, 0.03, 0.025), centre=None, exposure=1.0, bloom=0.08, grain=0.012):
    """Mist, bloom, a filmic curve and grain."""
    height, width, _ = light.shape
    y, x = np.mgrid[0:height, 0:width]
    if mist:
        thick = 1 - np.exp(-np.minimum(distance, 80) * mist)
        air = np.ones((height, width, 1)) * np.array(haze)
        if centre:
            far = np.hypot((x / width - centre[0]) * width / height, y / height - centre[1])
            air = air * (0.05 + np.exp(-(far / centre[2]) ** 2) + 0.35 * np.exp(-far / centre[2]))[..., None]
        light = light * (1 - thick[..., None]) + air * thick[..., None]
    light = light * exposure
    glow = sum(
        share * gaussian_filter(np.minimum(light, 14), (size * height, size * height, 0))
        for size, share in ((0.004, 0.35), (0.014, 0.30), (0.045, 0.22), (0.13, 0.13)))
    light = light * (1 - bloom) + glow * bloom
    edge = np.hypot((x - width / 2) / width, (y - height / 2) / height) / 0.7071
    light = light * (1 - 0.30 * edge ** 2.4)[..., None]
    curve = np.clip(light * (2.51 * light + 0.03) / (light * (2.43 * light + 0.59) + 0.14), 0, 1)
    picture = encode(curve)
    dust = np.random.default_rng(7).normal(0, grain, (height, width, 1))
    return np.clip(picture + dust * (0.4 + picture.mean(2, keepdims=True)), 0, 1)


def icon(beast, o):
    ground()
    monster(beast, (o.get("x", 0), o.get("y", 2.6), o.get("z", -3.3)), o.get("size", 6), o.get("glow", 16),
            lean=o.get("lean", -30), turn=o.get("turn", 0))
    soldier(clip="idle", turn=o.get("face", 0))
    ring(0.44, o.get("ring", 16))
    sky((0.10, 0.13, 0.19), o.get("sky", 0.05))
    # Cold light along the left edges, fire from behind and from the throat.
    lamp("AREA", (-4.5, 1.5, 5), o.get("cold", 220), (0.60, 0.74, 1.0), 2, (0, 1.5, 1.2))
    lamp("AREA", (0, 9, 6), o.get("back", 900), (1.0, 0.36, 0.11), 5, (0, 3, 2))
    lamp("POINT", (0, 1.5, 0.9), o.get("breath", 45), FIRE, 0.4)
    camera((0, -5.2, o.get("eye", 0.8)), (0, 0, o.get("look", 1.08)), o.get("view", 25))
    return dict(
        mist=o.get("mist", 0.035), haze=(0.62, 0.115, 0.018), centre=(0.5, o.get("sun", 0.36), o.get("wide", 0.30)),
        exposure=o.get("exposure", 1))


SCENES = {"icon": icon}

if __name__ == "__main__":
    name, beast, out = sys.argv[1:4]
    width, height, samples = map(int, sys.argv[4:7])
    options = {k: float(v) for k, v in (a.split("=") for a in sys.argv[7:])}
    fresh(samples)
    look = SCENES[name](beast, options)
    take(width, height, out + ".exr")
    light, distance = read(out + ".exr")
    Image.fromarray((finish(light, distance, **look) * 255 + 0.5).astype(np.uint8)).save(out)
