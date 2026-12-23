"""A plain test figure with everything a fighter needs, and the example to copy: python3 example.py <folder>"""
import math
import os
import sys

import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bake
import export
import rig

out = sys.argv[1] if len(sys.argv) > 1 else "."
rig.reset()
arm = rig.skeleton(rig.HUMANOID, height=1.0)


def capsule(name, bone, radius):
    b = arm.data.bones[bone]
    a, c = b.head_local, b.tail_local
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=9, radius=1)
    ob = bpy.context.object
    ob.name = name
    ob.scale = (radius, radius, (c - a).length / 2 + radius * 0.6)
    ob.location = (a + c) / 2
    ob.rotation_mode = "QUATERNION"
    ob.rotation_quaternion = (c - a).to_track_quat("Z", "Y")
    bpy.ops.object.transform_apply()
    bpy.ops.object.shade_smooth()
    return ob


thick = {"hips": .075, "spine": .07, "chest": .085, "head": .06, "upper_arm": .034, "forearm": .028, "hand": .026,
         "thigh": .045, "shin": .034, "foot": .028}
parts = []
for bone in arm.data.bones:
    kind = bone.name.split(".")[0]
    if kind in thick:
        parts.append(rig.bind(capsule(bone.name, bone.name, thick[kind]), arm))
bpy.ops.mesh.primitive_cube_add(size=1, location=(-0.25, -0.20, 0.445), scale=(0.02, 0.40, 0.045))
sword = bpy.context.object
bpy.ops.object.transform_apply()
bpy.context.view_layer.objects.active = sword
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.subdivide(number_cuts=3)
bpy.ops.object.mode_set(mode="OBJECT")
parts.append(rig.bind_rigid(sword, arm, "prop.R"))

stance = {"hips": (4, 0, 8), "move:hips": (0, 0, -0.025), "chest": (4, 0, -8), "upper_arm.R": (-20, 0, 0), "forearm.R": (-35, 0, 0),
          "prop.R": (-55, 0, 0),
          "at:foot.L": (0.075, -0.06, 0.05), "at:foot.R": (-0.075, 0.09, 0.05)}
swing = {**stance, "chest": (-6, 0, -30), "upper_arm.R": (-150, 0, -10), "forearm.R": (-50, 0, 0)}
hit = {**stance, "chest": (22, 0, 22), "upper_arm.R": (-55, 0, 15), "forearm.R": (-8, 0, 0), "move:hips": (0, -0.05, -0.07)}
fall = {**stance, "move:hips": (0, 0, 0.55), "at:foot.L": (0.09, -0.05, 0.62), "at:foot.R": (-0.09, 0.05, 0.60)}
land = {**stance, "hips": (18, 0, 0), "chest": (16, 0, 0), "move:hips": (0, 0.01, -0.15)}
breathe = lambda t: {"chest": (1.5 * math.sin(t * math.tau / 3), 0, 0), "move:hips": (0, 0, 0.004 * math.sin(t * math.tau / 3))}
actions = {
    "idle": rig.clip(arm, "idle", 3, [(0, stance), (1.5, {**stance, "head": (0, 0, 14)})], loop=True, layer=breathe),
    # The feet hit the ground 0.30 s in, and the blow of `strike` lands 0.30 s in: sound and light rely on both.
    "arrive": rig.clip(arm, "arrive", 0.7, [(0, fall), (0.3, stance, "in"), (0.4, land, "out"), (0.7, stance)]),
    "brace": rig.clip(arm, "brace", 0.4, [(0, stance), (0.4, land, "out")]),
    "strike": rig.clip(arm, "strike", 0.6, [(0, stance), (0.17, swing, "out"), (0.3, hit, "in"), (0.6, stance)]),
    "cheer": rig.clip(arm, "cheer", 2, [(0, {**stance, "upper_arm.R": (-160, 0, 0)}), (1, {**stance, "upper_arm.R": (-130, 0, 0)})], loop=True),
}

# One texture for all parts. The materials here are plain; real ones can be any Blender nodes that end in a Principled BSDF.
for ob in parts:
    core = ob.name.startswith("chest")
    m = bpy.data.materials.new(ob.name)
    m.use_nodes = True
    shader = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    metal = ob is sword or core
    shader.inputs["Base Color"].default_value = (0.55, 0.56, 0.58, 1) if metal else (0.16, 0.12, 0.09, 1)
    shader.inputs["Roughness"].default_value = 0.35 if metal else 0.8
    shader.inputs["Metallic"].default_value = float(metal)
    shader.inputs["Emission Color"].default_value = (1, 1, 1, 1)
    shader.inputs["Emission Strength"].default_value = 0.6 if ob.name.startswith("head") else 0.0
    ob.data.materials.append(m)
bake.unwrap(parts)
if "--bake" in sys.argv:
    bake.bake(parts, "test", size=512, occlusion=32, out=out)
export.export_unit(parts, arm, actions, os.path.join(out, "test.unit"), sockets={"core": ("chest", (0, -0.08, 0.76))})
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(os.path.abspath(out), "test.blend"))
