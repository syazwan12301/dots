"""Hanging cloth, simulated once by Blender and kept as a grid of points."""
import hashlib, os
import numpy as np
import bpy
from finish import mesh, fresh
from scipy.ndimage import gaussian_filter

CACHE = os.environ.get('VIGIL_CACHE', '/tmp/claude-0/s/441378259072/scratchpad/legion/cache')

def solid(form, nu=24, nv=16):
    """A collider from any of the armour's shapes."""
    u, v = np.meshgrid(np.linspace(0, 1, nu), np.linspace(0, 1, nv)); P = form(u, v); i = np.arange(nu * nv).reshape(nv, nu)
    q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4); P = P.reshape(-1, 3)
    n = (np.cross(P[q[:, 1]] - P[q[:, 0]], P[q[:, 3]] - P[q[:, 0]]) * (P[q].mean(1) - P.mean(0))).sum()
    return P, q if n > 0 else q[:, ::-1]

def drape(name, grid, pins, colliders, frames=70, wind=None, stiffness=8, bend=.6, gap=.006, mass=.35, soften=None):
    """grid: [row][column] points, first row highest. pins: weight 0…1 for each point.
    soften: rows and columns to smooth over, so no fold is finer than the game mesh can follow."""
    key = hashlib.md5(b''.join([np.asarray(grid, 'f').tobytes(), np.asarray(pins, 'f').tobytes(), repr((frames, wind, stiffness, bend, gap, mass)).encode()] + [np.asarray(c[0], 'f').tobytes() for c in colliders])).hexdigest()[:10]
    path = f'{CACHE}/{name}-{key}.npy'
    ease = lambda G: G if soften is None else np.stack([gaussian_filter(G[..., i], soften, mode='nearest') for i in range(3)], -1)
    if os.path.exists(path): return ease(np.load(path))
    fresh(); s = bpy.context.scene; s.frame_end = frames; h, w = grid.shape[:2]; i = np.arange(h * w).reshape(h, w)
    for k, (P, q) in enumerate(colliders):
        c = mesh(f'c{k}', P, q); c.modifiers.new('hit', 'COLLISION'); c.collision.thickness_outer = gap; c.collision.cloth_friction = 12
    ob = mesh('cloth', grid.reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4))
    g = ob.vertex_groups.new(name='pin')
    for j, x in enumerate(np.asarray(pins).ravel()):
        if x > 0: g.add([j], float(x), 'REPLACE')
    m = ob.modifiers.new('cloth', 'CLOTH'); t = m.settings; t.vertex_group_mass = 'pin'; t.quality = 7; t.mass = mass; t.air_damping = 1.5
    t.tension_stiffness = t.compression_stiffness = stiffness; t.shear_stiffness = 3; t.bending_stiffness = bend
    m.collision_settings.distance_min = gap; m.collision_settings.collision_quality = 3; m.point_cache.frame_end = frames
    if wind:
        bpy.ops.object.effector_add(type='WIND'); e = bpy.context.object; e.field.strength = wind[0]; e.rotation_euler = wind[1]; e.field.noise = wind[2]
    for f in range(1, frames + 1): s.frame_set(f)
    P = np.empty(h * w * 3, 'f'); ob.evaluated_get(bpy.context.evaluated_depsgraph_get()).data.vertices.foreach_get('co', P)
    P = P.reshape(h, w, 3).astype(float); os.makedirs(CACHE, exist_ok=True); np.save(path, P); return ease(P)
