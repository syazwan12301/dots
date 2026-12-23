"""Pictures of the ground under a low sun, from the game camera.

    python3 preview_ground.py <texture folder> <picture> [steps across] [degrees from vertical] [pixels]
"""
import math
import sys

import bpy
import mathutils

folder, picture = sys.argv[1:3]
across, lean, pixels = [float(v) for v in (sys.argv[3:6] + ["9", "38", "640"][len(sys.argv) - 3:])]
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

bpy.ops.mesh.primitive_plane_add(size=48)
plane = bpy.context.object
material = bpy.data.materials.new("ground")
material.use_nodes = True
nodes, links = material.node_tree.nodes, material.node_tree.links
shader = nodes["Principled BSDF"]
place = nodes.new("ShaderNodeTexCoord")
scale = nodes.new("ShaderNodeMapping")
scale.inputs["Scale"].default_value = (6, 6, 1)
links.new(place.outputs["UV"], scale.inputs["Vector"])


def texture(name, is_data):
    node = nodes.new("ShaderNodeTexImage")
    node.image = bpy.data.images.load(f"{folder}/{name}.png")
    node.image.alpha_mode = "CHANNEL_PACKED"
    node.image.colorspace_settings.name = "Non-Color" if is_data else "sRGB"
    links.new(scale.outputs["Vector"], node.inputs["Vector"])
    return node


color, normal, orm = texture("ground_color", False), texture("ground_normal", True), texture("ground_orm", True)
split = nodes.new("ShaderNodeSeparateColor")
links.new(orm.outputs["Color"], split.inputs["Color"])
bump = nodes.new("ShaderNodeNormalMap")
links.new(normal.outputs["Color"], bump.inputs["Color"])
shade = nodes.new("ShaderNodeMix")
shade.data_type = "RGBA"
shade.blend_type = "MULTIPLY"
shade.inputs[0].default_value = 1
links.new(color.outputs["Color"], shade.inputs[6])
links.new(split.outputs["Red"], shade.inputs[7])
links.new(shade.outputs[2], shader.inputs["Base Color"])
links.new(split.outputs["Green"], shader.inputs["Roughness"])
links.new(bump.outputs["Normal"], shader.inputs["Normal"])
plane.data.materials.append(material)

# Stand-ins as tall as fighters, to judge how well figures stand out.
for x, y, tone in ((0, 0, 0.35), (1, 1, 0.35), (2, 0, 0.03), (-2, -1, 0.03)):
    bpy.ops.mesh.primitive_cone_add(radius1=0.26, radius2=0.12, depth=1.0, location=(x, y, 0.5))
    paint = bpy.data.materials.new("figure")
    paint.use_nodes = True
    paint.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (tone, tone, tone, 1)
    bpy.context.object.data.materials.append(paint)

sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
sun.data.energy, sun.data.angle, sun.data.color = 4.2, 0.03, (1, 0.8, 0.62)
sun.rotation_euler = mathutils.Vector((-0.75, 0.35, 0.5)).to_track_quat("Z", "Y").to_euler()
scene.collection.objects.link(sun)
scene.world = bpy.data.worlds.new("sky")
scene.world.use_nodes = True
scene.world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.62, 0.8, 1)
scene.world.node_tree.nodes["Background"].inputs[1].default_value = 0.8

camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
camera.data.angle = math.radians(32)
far = across / 2 / math.tan(math.radians(16))
camera.location = (0, -far * math.sin(math.radians(lean)), far * math.cos(math.radians(lean)))
camera.rotation_euler = (math.radians(lean), 0, 0)
scene.collection.objects.link(camera)
scene.camera = camera
scene.render.engine = "CYCLES"
scene.cycles.samples = 24
scene.cycles.use_denoising = False
scene.render.threads_mode, scene.render.threads = "FIXED", 2
scene.render.resolution_x = scene.render.resolution_y = int(pixels)
scene.view_settings.view_transform = "AgX"
scene.view_settings.exposure = 0.0
scene.render.filepath = picture
bpy.ops.render.render(write_still=True)
