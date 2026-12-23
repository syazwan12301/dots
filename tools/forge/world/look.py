"""A quick picture of detailed models before they are baked."""
import math

import bpy
import mathutils


def at(picture, show, hide, middle=(0.85, -0.85, 0), across=2.8, lean=48, size=(1000, 900)):
    scene = bpy.context.scene
    for ob in hide:
        ob.hide_render = ob not in show
    bpy.ops.mesh.primitive_plane_add(size=200)
    ground = bpy.data.materials.new("floor")
    ground.use_nodes = True
    ground.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.075, 0.075, 0.075, 1)
    bpy.context.object.data.materials.append(ground)
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy, sun.data.angle, sun.data.color = 4.2, 0.03, (1, 0.8, 0.62)
    sun.rotation_euler = mathutils.Vector((-0.75, -0.3, 0.6)).to_track_quat("Z", "Y").to_euler()
    scene.collection.objects.link(sun)
    scene.world = scene.world or bpy.data.worlds.new("sky")
    scene.world.use_nodes = True
    back = scene.world.node_tree.nodes["Background"]
    back.inputs[0].default_value, back.inputs[1].default_value = (0.5, 0.62, 0.8, 1), 0.8
    camera = bpy.data.objects.new("camera", bpy.data.cameras.new("camera"))
    camera.data.angle = math.radians(24)
    far, lean = across / 2 / math.tan(math.radians(12)), math.radians(lean)
    camera.location = mathutils.Vector(middle) + mathutils.Vector((0, -far * math.sin(lean), far * math.cos(lean)))
    camera.rotation_euler = (lean, 0, 0)
    scene.collection.objects.link(camera)
    scene.camera = camera
    scene.render.engine, scene.cycles.samples, scene.cycles.use_denoising = "CYCLES", 20, False
    scene.render.threads_mode, scene.render.threads = "FIXED", 2
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.view_settings.view_transform, scene.view_settings.exposure = "AgX", 0.3
    scene.render.filepath = picture
    bpy.ops.render.render(write_still=True)
