"""From sculpt to game: low-poly, skeleton, clips, textures, .unit. Used by ravener, brute, maw, giant and the lords.

python3 finish.py <name> <sculpt.npz> [--draft]   (the sculpt comes from `python3 <name>.py <sculpt.npz> 0.0035`)
"""
import importlib, os, subprocess, sys
import bpy
import numpy as np
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.dirname(HERE)]
import bake, export, rig
import preview as P
import texels

MODELS = os.path.join(HERE, '../../../Dots/Models')


def lens(v, spots, back=False):
    """Magnifies some places (centre, radius, gain), or undoes that. The reduction then leaves more triangles there."""
    v = v.astype('f8')
    for c, r, g in (reversed(spots) if back else spots):
        t = np.linspace(0, r * (1 + 1e-6), 400); u = t / r; big = t * (1 + g * (1 - u * u * (3 - 2 * u)))
        d = v - c; l = np.linalg.norm(d, axis=1); far = l >= r
        n = np.interp(l, big, t) if back else np.interp(l, t, big)
        v = c + d * np.where(far, 1, n / np.maximum(l, 1e-9))[:, None]
    return v.astype('f4')


def reduce(low, triangles, spots):
    o = P.mesh('low', lens(low['v'], spots), low['f']); bpy.context.view_layer.objects.active = o
    m = o.modifiers.new('fewer', 'DECIMATE'); m.ratio = triangles / len(o.data.polygons); m.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=m.name)
    v = np.empty(len(o.data.vertices) * 3, 'f4'); o.data.vertices.foreach_get('co', v)
    o.data.vertices.foreach_set('co', lens(v.reshape(-1, 3), spots, back=True).ravel()); o.data.update()
    import bmesh
    b = bmesh.new(); b.from_mesh(o.data); print('low-poly:', len(b.verts), 'corners,', len(b.faces), 'faces,', sum(not e.is_manifold for e in b.edges), 'bad edges', flush=True); b.free()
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


def main():
    name, path = sys.argv[1], sys.argv[2]; draft = '--draft' in sys.argv
    M = importlib.import_module('lords').NAMED[name] if name.startswith('lord-') else importlib.import_module(name)
    d = dict(np.load(path)); low = dict(np.load(path.replace('.npz', '-low.npz'))); print('to reduce:', len(low['f']), flush=True)
    rig.reset()
    o = reduce(low, getattr(M, 'TRIANGLES', 8900), M.FOCUS); hug(o, d['v']); o.name = name
    bpy.ops.object.shade_smooth()
    arm, right, rigid = M.skeleton(rig); adjust(arm, right); weigh(o, arm, low, rigid, getattr(M, 'SKIP', ()))
    clips = M.clips(rig, arm)
    bake.unwrap([o], margin=.0018, angle=70)
    os.makedirs(MODELS, exist_ok=True)
    if '--nobake' not in sys.argv: texels.bake(o, d, name, bake.SOURCES, 512 if draft else getattr(M, 'SIZE', 1024))
    more = hasattr(M, 'parts')     # then relod.py makes the coarser levels, and adds the parts
    export.export_unit([o], arm, clips, os.path.join(MODELS, name + '.unit'), lods=M.LODS[:1] if more else getattr(M, 'LODS', export.UNIT_LODS), sockets=M.SOCKETS)
    bpy.ops.wm.save_as_mainfile(filepath=path.replace('.npz', '.blend'), compress=True)
    if more: subprocess.run([sys.executable, os.path.join(os.path.dirname(HERE), 'relod.py'), name], check=True)


if __name__ == '__main__': main()
