"""Clay and material previews of high-poly sculpts, several views on one sheet (Cycles, CPU)."""
import math, sys
import bpy, numpy as np
from mathutils import Vector


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    s.cycles.device = 'CPU'
    s.render.threads_mode = 'FIXED'
    s.render.threads = 2
    s.cycles.use_denoising = True
    s.cycles.max_bounces = 4
    s.view_settings.view_transform = 'Khronos PBR Neutral'
    s.render.film_transparent = False
    s.render.use_persistent_data = True
    w = bpy.data.worlds.new('w'); s.world = w
    w.use_nodes = True
    w.node_tree.nodes['Background'].inputs[0].default_value = (0.32, 0.38, 0.5, 1)
    w.node_tree.nodes['Background'].inputs[1].default_value = 0.35
    return s


def light(kind, loc, energy, color, size=1.0, aim=(0, 0, 0.5)):
    l = bpy.data.lights.new('l', kind); l.energy = energy; l.color = color
    if kind == 'AREA': l.size = size
    if kind == 'SUN': l.angle = math.radians(4)
    o = bpy.data.objects.new('l', l); bpy.context.scene.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = (Vector(aim) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    return o


def stage(floor=True):
    light('SUN', (-3, -2.2, 2.6), 4.2, (1, 0.86, 0.7))
    light('AREA', (2.5, 2.0, 2.2), 90, (0.6, 0.75, 1), 1.5)
    if floor:
        bpy.ops.mesh.primitive_plane_add(size=30)
        m = bpy.data.materials.new('floor'); m.use_nodes = True
        b = m.node_tree.nodes['Principled BSDF']
        b.inputs['Base Color'].default_value = (0.11, 0.11, 0.115, 1); b.inputs['Roughness'].default_value = 0.8
        bpy.context.object.data.materials.append(m)


def mesh(name, v, f, smooth=True):
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(v)); me.vertices.foreach_set('co', np.asarray(v, 'f4').ravel())
    n = len(f); k = f.shape[1]
    me.loops.add(n * k); me.loops.foreach_set('vertex_index', np.asarray(f, 'i4').ravel())
    me.polygons.add(n); me.polygons.foreach_set('loop_start', np.arange(0, n * k, k, 'i4'))
    if smooth: me.polygons.foreach_set('use_smooth', np.ones(n, bool))
    me.update(); me.validate()
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    return o


def attribute(o, name, c):
    a = o.data.attributes.new(name, 'FLOAT_COLOR', 'POINT')
    c = np.asarray(c, 'f4')
    if c.ndim == 1: c = np.stack([c] * 3, 1)
    if c.shape[1] == 3: c = np.concatenate([c, np.ones((len(c), 1), 'f4')], 1)
    a.data.foreach_set('color', c.ravel())


def clay(o, color=(0.33, 0.3, 0.28), rough=0.55):
    m = bpy.data.materials.new('clay'); m.use_nodes = True
    b = m.node_tree.nodes['Principled BSDF']
    b.inputs['Base Color'].default_value = (*color, 1); b.inputs['Roughness'].default_value = rough
    o.data.materials.clear(); o.data.materials.append(m)


def surface(o, glow=9.0):
    """Material from the attributes `color` (linear), `orm` and `heat`."""
    m = bpy.data.materials.new('surface'); m.use_nodes = True
    t = m.node_tree; b = t.nodes['Principled BSDF']
    def at(n):
        x = t.nodes.new('ShaderNodeAttribute'); x.attribute_name = n; return x
    t.links.new(at('color').outputs['Color'], b.inputs['Base Color'])
    s = t.nodes.new('ShaderNodeSeparateColor'); t.links.new(at('orm').outputs['Color'], s.inputs[0])
    t.links.new(s.outputs[1], b.inputs['Roughness'])
    ramp = t.nodes.new('ShaderNodeValToRGB')
    e = ramp.color_ramp.elements
    e[0].color = (0, 0, 0, 1); e[1].color = (1, 0.20, 0.022, 1)
    x = ramp.color_ramp.elements.new(0.3); x.color = (0.10, 0.004, 0.0008, 1)
    x = ramp.color_ramp.elements.new(0.65); x.color = (0.52, 0.038, 0.004, 1)
    t.links.new(at('heat').outputs['Fac'], ramp.inputs[0])
    t.links.new(ramp.outputs[0], b.inputs['Emission Color']); b.inputs['Emission Strength'].default_value = glow
    o.data.materials.clear(); o.data.materials.append(m)


VIEWS = {  # azimuth from the front, elevation, half height of the frame, centre height
    'front': (0, 8, 0.72, 0.56), 'side': (90, 8, 0.72, 0.56), 'back': (180, 12, 0.72, 0.56), 'rear': (150, 40, 0.68, 0.5),
    'three': (38, 14, 0.72, 0.56), 'other': (-40, 14, 0.72, 0.56), 'game': (18, 52, 0.8, 0.45), 'face': (22, 6, 0.3, 0.86),
}


def shoot(views, out, size=400, samples=24, cols=None, centre=(0, 0)):
    from PIL import Image
    s = bpy.context.scene
    c = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', c); s.collection.objects.link(co); s.camera = co
    s.render.resolution_x = s.render.resolution_y = size; s.cycles.samples = samples
    s.render.image_settings.file_format = 'PNG'
    ims = []
    for i, name in enumerate(views):
        az, el, half, h = VIEWS[name] if isinstance(name, str) else name
        a, e = math.radians(az), math.radians(el); d = 6.0
        aim = Vector((centre[0], centre[1], h))
        co.location = aim + d * Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e)))
        co.rotation_euler = (aim - co.location).to_track_quat('-Z', 'Y').to_euler()
        c.angle = 2 * math.atan(half / d)
        s.render.filepath = out + f'.{i}.png'; bpy.ops.render.render(write_still=True)
        ims.append(Image.open(s.render.filepath).convert('RGB'))
    cols = cols or (2 if len(ims) in (2, 4) else 3); rows = -(-len(ims) // cols)
    sheet = Image.new('RGB', (cols * size, rows * size))
    for i, im in enumerate(ims): sheet.paste(im, (i % cols * size, i // cols * size))
    sheet.save(out)
    import os
    for i in range(len(ims)): os.remove(out + f'.{i}.png')
