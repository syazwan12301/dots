"""From sculpt to game: low-poly, skeleton, clips, textures, .unit. Used by ravener, brute and maw.

python3 finish.py <name> <sculpt.npz> [--draft]   (the sculpt comes from `python3 <name>.py <sculpt.npz> 0.0035`)
"""
import importlib, os, sys
import bpy
import numpy as np
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import bake, export, rig
import preview as P

MODELS = os.path.join(HERE, '../../../Dots/Models')


def reduce(low, triangles, focus):
    """Fewer triangles, spent where `focus(points, part)` asks for them."""
    o = P.mesh('low', low['v'], low['f']); bpy.context.view_layer.objects.active = o
    g = o.vertex_groups.new(name='keep'); w = np.clip(focus(low['v'], low['part']), 0, 1)
    for level in range(11):
        idx = np.nonzero(np.round(w * 10) == level)[0]
        if len(idx): g.add(idx.tolist(), level / 10, 'REPLACE')
    for ratio, group in ((min(1, 60000 / (2 * len(low['f']))), False), (None, True)):
        m = o.modifiers.new('fewer', 'DECIMATE')
        m.ratio = ratio or triangles / (2 * len(o.data.polygons) if len(o.data.polygons[0].vertices) == 4 else len(o.data.polygons))
        if group: m.vertex_group = 'keep'; m.invert_vertex_group = True; m.vertex_group_factor = 1.0
        m.use_collapse_triangulate = True
        bpy.ops.object.modifier_apply(modifier=m.name)
    o.vertex_groups.clear()
    return o


def hug(o, high, reach=.02):
    """Puts the corners of the low-poly on the finished surface."""
    v = np.empty(len(o.data.vertices) * 3, 'f4'); o.data.vertices.foreach_get('co', v); v = v.reshape(-1, 3)
    d, i = cKDTree(high).query(v, k=6, workers=2)
    q = high[i].mean(1); v = np.where((d.mean(1) < reach)[:, None], v + .7 * (q - v), v)
    o.data.vertices.foreach_set('co', v.astype('f4').ravel()); o.data.update()


def weigh(o, arm, low, rigid, skip=()):
    """Heat weights for the body; the parts named in `rigid` {part: bone} follow one bone, with a soft seam."""
    rig.bind(o, arm, skip=('root', 'prop.L', 'prop.R', 'jaw', *skip), smooth=2)
    names = [g.name for g in o.vertex_groups]
    for b in set(rigid.values()) - set(names): names.append(b)
    n = len(o.data.vertices); t = np.zeros((n, len(names)))
    for v in o.data.vertices:
        for g in v.groups: t[v.index, g.group] = g.weight
    co = np.array([v.co for v in o.data.vertices]); k = cKDTree(low['v']).query(co, k=5)[1]
    part = low['part'][k]; share = {p: (part == p).mean(1) for p in rigid}
    for p, b in rigid.items():
        s = np.where(share[p] > .5, 1.0, 0.0)[:, None]; one = np.zeros(len(names)); one[names.index(b)] = 1
        t = t * (1 - s) + one * s
    e = np.array([x.vertices[:] for x in o.data.edges]); a, b = e.T
    fixed = np.zeros(n)
    for p in rigid: fixed = np.maximum(fixed, share[p])
    for _ in range(2):    # soften only the seam
        s, c = t.copy(), np.ones(n)
        np.add.at(s, a, t[b]); np.add.at(s, b, t[a]); np.add.at(c, a, 1); np.add.at(c, b, 1); s /= c[:, None]
        edge = (np.abs(s - t).sum(1) > .25)[:, None]; t = np.where(edge, .4 * t + .6 * s, t)
    rig._store(o, names, t)


def adjust(arm, right):
    """Joints of the right side that don't mirror the left."""
    if not right: return
    bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode='EDIT')
    for n, (h, t) in right.items(): arm.data.edit_bones[n].head, arm.data.edit_bones[n].tail = h, t
    bpy.ops.object.mode_set(mode='OBJECT')


def high_mesh(d):
    o = P.mesh('high', d['v'], d['f'])
    for n in ('color', 'orm'): P.attribute(o, n, d[n])
    P.attribute(o, 'heat', np.clip(d['heat'], 0, 1)); P.surface(o, 1)
    t = o.data.materials[0].node_tree; b = t.nodes['Principled BSDF']      # the mask is baked as it is, without its colours
    t.links.remove(b.inputs['Emission Color'].links[0]); b.inputs['Emission Color'].default_value = (1, 1, 1, 1)
    t.links.new(next(n for n in t.nodes if n.type == 'ATTRIBUTE' and n.attribute_name == 'heat').outputs['Fac'], b.inputs['Emission Strength'])
    return o


def main():
    name, path = sys.argv[1], sys.argv[2]; draft = '--draft' in sys.argv
    M = importlib.import_module(name)
    d = np.load(path); low = dict(np.load(path.replace('.npz', '-low.npz')))
    rig.reset()
    o = reduce(low, 8900, M.focus); hug(o, d['v']); o.name = name
    bpy.ops.object.shade_smooth()
    arm, right, rigid = M.skeleton(rig); adjust(arm, right); weigh(o, arm, low, rigid, getattr(M, 'SKIP', ()))
    clips = M.clips(rig, arm)
    bake.unwrap([o], margin=.003, angle=72)
    os.makedirs(MODELS, exist_ok=True)
    if '--nobake' not in sys.argv:
        bake.bake([o], name, high=[high_mesh(d)], size=512 if draft else 1024, cage=.016, rays=.045, occlusion=16 if draft else 48)
        bpy.data.objects.remove(bpy.data.objects['high'])
    export.export_unit([o], arm, clips, os.path.join(MODELS, name + '.unit'), sockets=M.SOCKETS)
    bpy.ops.wm.save_as_mainfile(filepath=path.replace('.npz', '.blend'), compress=True)


if __name__ == '__main__': main()
