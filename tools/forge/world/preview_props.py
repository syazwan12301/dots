"""Stands finished models on the ground, seen from the game camera and closer.

    python3 preview_props.py <picture> <steps across> <degrees from vertical> <pixels> <name[:x:y:turn[:scale]]> ...
"""
import math
import os
import sys

import bpy
import mathutils
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE + "/.."]
import unitfile  # noqa: E402

ROOT = HERE + "/../../../"
TEXTURES, MODELS = os.environ.get("FORGE_OUT", ROOT + "assets/textures"), os.environ.get("FORGE_OUT", ROOT + "Dots/Models")
picture, across, lean, pixels = sys.argv[1], *map(float, sys.argv[2:5])
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene


def find(file):
    return f"{TEXTURES}/{file}" if os.path.exists(f"{TEXTURES}/{file}") else f"{ROOT}/assets/textures/{file}"


def surface(name, repeat=1):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = nodes["Principled BSDF"]
    place, scale = nodes.new("ShaderNodeTexCoord"), nodes.new("ShaderNodeMapping")
    scale.inputs["Scale"].default_value = (repeat, repeat, 1)
    links.new(place.outputs["UV"], scale.inputs["Vector"])
    pictures = []
    for kind in ("color", "normal", "orm"):
        node = nodes.new("ShaderNodeTexImage")
        node.image = bpy.data.images.load(find(f"{name}_{kind}.png"))
        node.image.alpha_mode = "CHANNEL_PACKED"
        node.image.colorspace_settings.name = "sRGB" if kind == "color" else "Non-Color"
        links.new(scale.outputs["Vector"], node.inputs["Vector"])
        pictures.append(node.outputs["Color"])
    split, bump, shade = nodes.new("ShaderNodeSeparateColor"), nodes.new("ShaderNodeNormalMap"), nodes.new("ShaderNodeMix")
    shade.data_type, shade.blend_type = "RGBA", "MULTIPLY"
    shade.inputs[0].default_value = 0.7
    links.new(pictures[2], split.inputs[0])
    links.new(pictures[1], bump.inputs["Color"])
    links.new(pictures[0], shade.inputs[6])
    links.new(split.outputs["Red"], shade.inputs[7])
    links.new(shade.outputs[2], shader.inputs["Base Color"])
    links.new(split.outputs["Green"], shader.inputs["Roughness"])
    links.new(split.outputs["Blue"], shader.inputs["Metallic"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])
    return material


def read(name):
    """The most detailed level of a finished model, back in Blender's axes."""
    unit, mesh = unitfile.Unit(f"{MODELS}/{name}.unit"), bpy.data.meshes.new(name)
    v, faces = unit.vertices, unit.triangles(int(os.environ.get("LEVEL", 0)))
    p, n = v["position"], unitfile.from_octahedral(v["normal"] / 32767)
    mesh.from_pydata(np.column_stack([p[:, 0], -p[:, 2], p[:, 1]]).tolist(), [], faces.tolist())
    uv = v["uv"][faces.reshape(-1)].astype(float)
    mesh.uv_layers.new(name="uv").data.foreach_set("uv", np.column_stack([uv[:, 0], 1 - uv[:, 1]]).ravel())
    mesh.normals_split_custom_set_from_vertices(np.column_stack([n[:, 0], -n[:, 2], n[:, 1]]).tolist())
    return mesh


# Figures stand in the middle of squares, so the joints lie at half steps.
bpy.ops.mesh.primitive_plane_add(size=48, location=(0.5, 0.5, 0))
bpy.context.object.data.materials.append(surface("ground", 6))
made = {}
for item in sys.argv[5:]:
    name, x, y, turn, size = (item.split(":") + ["0", "0", "0", "1"][len(item.split(":")) - 1:])[:5]
    if name not in made:
        mesh, skin = read(name), "props" if name.startswith("prop-") else name
        mesh.materials.append(bpy.data.materials.get(skin) or surface(skin))
        made[name] = mesh
    ob = bpy.data.objects.new(name, made[name])
    ob.location, ob.rotation_euler, ob.scale = (float(x), float(y), 0), (0, 0, math.radians(float(turn))), [float(size)] * 3
    scene.collection.objects.link(ob)

sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.angle, sun.data.color = 4.2, 0.03, (1, 0.8, 0.62)
sun.rotation_euler = mathutils.Vector((-0.75, -0.2, 0.55)).to_track_quat("Z", "Y").to_euler()
scene.collection.objects.link(sun)
scene.world = bpy.data.worlds.new("sky")
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.62, 0.8, 1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.8
camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
camera.data.angle = math.radians(32)
far, up = across / 2 / math.tan(math.radians(16)), float(os.environ.get("LOOK_UP", 0))
camera.location = (0, -far * math.sin(math.radians(lean)), up + far * math.cos(math.radians(lean)))
camera.rotation_euler = (math.radians(lean), 0, 0)
scene.collection.objects.link(camera)
scene.camera = camera
scene.render.engine, scene.cycles.samples, scene.cycles.use_denoising = "CYCLES", 24, False
scene.render.threads_mode, scene.render.threads = "FIXED", 2
scene.render.resolution_x = scene.render.resolution_y = int(pixels)
scene.view_settings.view_transform, scene.view_settings.exposure = "AgX", 0.3
scene.render.filepath = picture
bpy.ops.render.render(write_still=True)
