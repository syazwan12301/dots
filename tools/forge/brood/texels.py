"""Bakes a dense sculpt onto its low-poly without ray tracing: each texel looks along its normal for the nearest corners of the sculpt.
The sculpt has about one corner for each texel, so this is as sharp as a ray, takes seconds and little memory."""
import os
import numba as nb
import numpy as np
from scipy.ndimage import distance_transform_edt
from scipy.spatial import cKDTree
from sculpt import normals


@nb.njit(cache=True)
def _raster(uv, size, owner, bary):
    for t in range(len(uv)):
        a, b, c = uv[t, 0] * size - .5, uv[t, 1] * size - .5, uv[t, 2] * size - .5
        det = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(det) < 1e-12: continue
        x0, x1 = int(np.floor(min(a[0], b[0], c[0]))), int(np.ceil(max(a[0], b[0], c[0]))); y0, y1 = int(np.floor(min(a[1], b[1], c[1]))), int(np.ceil(max(a[1], b[1], c[1])))
        for y in range(max(0, y0), min(size, y1 + 1)):
            for x in range(max(0, x0), min(size, x1 + 1)):
                v = ((x - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y - a[1])) / det; w = ((b[0] - a[0]) * (y - a[1]) - (x - a[0]) * (b[1] - a[1])) / det; u = 1 - v - w
                if min(u, v, w) >= -.001: owner[y, x] = t; bary[y, x, 0] = u; bary[y, x, 1] = v; bary[y, x, 2] = w


def bake(o, high, name, out, size=1024):
    from PIL import Image
    m = o.data; m.calc_loop_triangles(); m.calc_tangents(uvmap=m.uv_layers.active.name)
    def read(items, key, w, kind='f4'):
        a = np.empty(len(items) * w, kind); items.foreach_get(key, a); return a.reshape(-1, w)
    L = read(m.loop_triangles, 'loops', 3, 'i4'); co = read(m.vertices, 'co', 3)[read(m.loops, 'vertex_index', 1, 'i4')[:, 0]]
    N, T, S, uv = read(m.loops, 'normal', 3), read(m.loops, 'tangent', 3), read(m.loops, 'bitangent_sign', 1), read(m.uv_layers.active.data, 'uv', 2)
    sharp = .0016 if size <= 1024 else .0011      # how wide each texel looks
    owner = np.full((size, size), -1, 'i4'); bary = np.zeros((size, size, 3), 'f4')
    _raster(uv[L].astype('f8'), size, owner, bary)
    ys, xs = np.nonzero(owner >= 0); tri = L[owner[ys, xs]]; b = bary[ys, xs][:, :, None]
    unit = lambda a: a / (np.linalg.norm(a, axis=1, keepdims=True) + 1e-9)
    p, n, t, s = (co[tri] * b).sum(1), unit((N[tri] * b).sum(1)), unit((T[tri] * b).sum(1)), S[tri[:, 0]]
    v, nh = high['v'], normals(high['v'], high['f']); tree = cKDTree(v)
    got = {k: np.zeros((len(p), w), 'f4') for k, w in (('n', 3), ('color', 3), ('orm', 3), ('heat', 1))}
    for a in range(0, len(p), 60000):
        i = slice(a, a + 60000); P, M = p[i].astype('f8'), n[i]; q = P.copy()
        for step in range(3):
            _, k = tree.query(q, k=10, workers=2)
            d = v[k] - P[:, None]; h = np.einsum('ijk,ik->ij', d, M); side = np.linalg.norm(d - h[..., None] * M[:, None], axis=2)
            face = np.einsum('ijk,ik->ij', nh[k], M)
            w = np.exp(-(side / sharp) ** 2) * np.clip(face + .15, .0, 1) + 1e-7 * np.exp(-side * 200)
            w /= w.sum(1, keepdims=True); hit = (w * h).sum(1); q = P + M * np.clip(hit, -.03, .03)[:, None]
        for key, src in (('n', nh), ('color', high['color']), ('orm', high['orm']), ('heat', high['heat'][:, None])): got[key][i] = (src[k] * w[..., None]).sum(1)
    g = unit(got['n']); bt = np.cross(n, t) * s
    local = unit(np.stack([(g * t).sum(1), (g * bt).sum(1), np.maximum((g * n).sum(1), .05)], 1)) * .5 + .5
    c = np.clip(got['color'], 0, 1); c = np.where(c < .0031308, c * 12.92, 1.055 * np.maximum(c, 1e-6) ** (1 / 2.4) - .055)
    idx = distance_transform_edt(owner < 0, return_distances=False, return_indices=True)
    def save(kind, px):
        im = np.zeros((size, size, px.shape[1]), 'f4'); im[ys, xs] = px; im = im[tuple(idx)][::-1]
        Image.fromarray((np.clip(im, 0, 1) * 255 + .5).astype('u1')).save(os.path.join(out, f'{name}_{kind}.png'), optimize=True)
    save('color', np.concatenate([c, np.clip(got['heat'], 0, 1)], 1)); save('normal', local); save('orm', got['orm'])
    print(f'baked {name}: {len(p) / size ** 2:.0%} of the map used', flush=True)
