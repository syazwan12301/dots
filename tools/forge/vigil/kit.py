"""Plate-making kit for the Vigil.

Every piece of armour or cloth is a function from two numbers to a point: `form(u, v)`. The kit
samples it three ways: once per texel (the high-detail surface, with dents, rivets and stitching
added along the normal), on a coarse grid (the game mesh) and as a rectangle of the texture.
Because all three share the same numbers, detail lands on the game mesh exactly: no ray casting
between a high and a low model, so no missed or borrowed detail where plates overlap.

Metres, z up, facing -y, +x is the figure's left.
"""
import os
import numpy as np
from numba import njit, prange, set_num_threads
from scipy.interpolate import PchipInterpolator
from scipy.ndimage import gaussian_filter, distance_transform_edt, map_coordinates

set_num_threads(2)
CACHE = os.environ.get('VIGIL_CACHE', os.path.expanduser('~/.cache/vigil'))  # draped cloth, textures and the last bake

# ---------------------------------------------------------------- small maths

def V(*a): return np.array(a, dtype=float)
def unit(a): a = np.asarray(a, float); return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)
def mix(a, b, t): return a + (b - a) * t
def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def bump(x, w): return np.exp(-(x / w) ** 2)
def curve(xs, ys):
    """Smooth curve through points, without overshoot. `ys` may be vectors."""
    f = PchipInterpolator(np.asarray(xs, float), np.asarray(ys, float), axis=0, extrapolate=True)
    lo, hi = xs[0], xs[-1]
    return lambda x: f(np.clip(x, lo, hi))
def even(points):
    return curve(np.linspace(0, 1, len(points)), points)
def spow(x, p): return np.sign(x) * np.abs(x) ** p

@njit(cache=True, fastmath=True)
def _hash(x, y, z, s):
    h = (x * 374761393 + y * 668265263 + z * 2147483647 + s * 1274126177) & 0xffffffff
    h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
    h = ((h ^ (h >> 16)) * 2246822519) & 0xffffffff
    return ((h ^ (h >> 15)) & 0xffffff) / 16777215.0

@njit(cache=True, fastmath=True, parallel=True)
def _fbm(p, oct, seed):
    out = np.zeros(len(p))
    for i in prange(len(p)):
        x, y, z = p[i]; a = 1.0; t = 0.0; n = 0.0
        for o in range(oct):
            ix, iy, iz = int(np.floor(x)), int(np.floor(y)), int(np.floor(z))
            fx, fy, fz = x - ix, y - iy, z - iz
            fx = fx * fx * (3 - 2 * fx); fy = fy * fy * (3 - 2 * fy); fz = fz * fz * (3 - 2 * fz)
            c = 0.0
            for dz in range(2):
                wz = fz if dz else 1 - fz
                for dy in range(2):
                    wy = fy if dy else 1 - fy
                    for dx in range(2):
                        c += (fx if dx else 1 - fx) * wy * wz * _hash(ix + dx, iy + dy, iz + dz, seed + o)
            t += a * c; n += a; a *= 0.5
            x = x * 2.03 + 11.3; y = y * 2.03 + 5.7; z = z * 2.03 + 3.1
        out[i] = t / n
    return out

@njit(cache=True, fastmath=True)
def _cells(p, seed):
    f1 = np.empty(len(p)); f2 = np.empty(len(p))
    for i in range(len(p)):
        x, y, z = p[i]; ix, iy, iz = int(np.floor(x)), int(np.floor(y)), int(np.floor(z)); a = b = 9.0
        for dz in range(-1, 2):
            for dy in range(-1, 2):
                for dx in range(-1, 2):
                    X, Y, Z = ix + dx, iy + dy, iz + dz
                    d = ((X + _hash(X, Y, Z, seed) - x) ** 2 + (Y + _hash(X, Y, Z, seed + 7) - y) ** 2
                         + (Z + _hash(X, Y, Z, seed + 13) - z) ** 2)
                    if d < a: b = a; a = d
                    elif d < b: b = d
        f1[i] = a ** .5; f2[i] = b ** .5
    return f1, f2

def fbm(P, freq, oct=4, seed=0):
    """Soft noise, 0 to 1, mean one half."""
    p = (np.asarray(P, float) * freq).reshape(-1, 3)
    return _fbm(p, oct, seed).reshape(P.shape[:-1])
def cells(P, freq, seed=0):
    p = (np.asarray(P, float) * freq).reshape(-1, 3)
    a, b = _cells(p, seed); return a.reshape(P.shape[:-1]), b.reshape(P.shape[:-1])

def scratches(a, b, seed, count, length=(.02, .07), width=.0011, angle=None):
    """Thin cuts as a mask over the metric coordinates a, b (metres)."""
    r = np.random.default_rng(seed); m = np.zeros(a.shape)
    a0, a1, b0, b1 = a.min(), a.max(), b.min(), b.max()
    for _ in range(count):
        c = V(r.uniform(a0, a1), r.uniform(b0, b1)); L = r.uniform(*length)
        t = r.uniform(0, np.pi) if angle is None else r.normal(angle, .35)
        d = V(np.cos(t), np.sin(t)); x = (a - c[0]) * d[0] + (b - c[1]) * d[1]
        y = -(a - c[0]) * d[1] + (b - c[1]) * d[0] + r.uniform(-1, 1) * 3 * x * x
        w = width * r.uniform(.6, 1.6)
        m = np.maximum(m, np.exp(-(y / w) ** 2) * np.clip((L / 2 - abs(x)) / (L * .3), 0, 1) * r.uniform(.4, 1))
    return m

# ---------------------------------------------------------------- shapes

def limb(A, B, front, F, K, S, t=(0, 1), th=(-180, 180), p=1.0, shift=None, keel=0, kw=.22, flip=False):
    """A plate round a limb from A to B. F, K, S: radius to the front, back and side along it,
    as lists over 0…1 or functions. `th` is the arc in degrees, 0 = front, positive = outwards."""
    A, B = V(*A), V(*B); L = np.linalg.norm(B - A); a = (B - A) / L
    f = np.asarray(front, float); f = unit(f - a * (f @ a)); s = np.cross(f, a)
    if s[0] < 0: s = -s
    F, K, S = [x if callable(x) else even(x) for x in (F, K, S)]
    kl = keel if callable(keel) else (lambda x: keel)
    def form(u, v):
        th0, th1 = [np.radians(x(v) if callable(x) else x) for x in th]
        t0, t1 = [x(u) if callable(x) else x for x in t]
        T = mix(t0, t1, v); q = mix(th0, th1, u); c, n = np.cos(q), np.sin(q)
        rf = np.where(c > 0, F(T), K(T)); k = kl(T) * bump(q, kw)
        P = A + a * (T * L)[..., None] + f * (spow(c, p) * rf + k)[..., None] + s * (spow(n, p) * S(T))[..., None]
        return P if shift is None else P + shift(T, q)
    return form

def torso(W, F, B, C, th, z, p=.92, keel=None, kw=.16):
    """A plate round the trunk: half width, front depth, back depth and centre as functions of height."""
    def form(u, v):
        q = np.radians(mix(th[0], th[1], u))
        z0, z1 = [x(q) if callable(x) else x for x in z]
        Z = mix(z0, z1, v); c, s = np.cos(q), np.sin(q)
        d = np.where(c > 0, F(Z), B(Z)) * spow(c, p)
        if keel is not None: d = d + keel(Z) * bump(q, kw)
        return np.stack([W(Z) * spow(s, p), C(Z) - d, Z + 0 * d], -1)
    return form

def sweep(C, Q, ry, th, s=(0, 1), p=1.0):
    """Plates over a shoulder or a joint: arcs through the outline Q, round the path C."""
    C, Q, ry = even(C), even(Q), even(ry)
    def form(u, v):
        s0, s1 = [x(u) if callable(x) else x for x in s]
        S = mix(s0, s1, v); q = np.radians(mix(th[0], th[1], u)); c, o = C(S), Q(S) - C(S)
        return c + o * spow(np.cos(q), p)[..., None] + V(0, -1, 0) * (ry(S) * spow(np.sin(q), p))[..., None]
    return form

def tube(path, r, up=(0, 0, 1), th=(0, 360), p=1.0):
    """A tube along a path. r(t) gives one radius or (across, up)."""
    path = path if callable(path) else even([V(*x) for x in path])
    r = r if callable(r) else even(r)
    def form(u, v):
        e = 1e-3; c = path(v); d = unit(path(np.minimum(v + e, 1)) - path(np.maximum(v - e, 0)))
        s = unit(np.cross(d, np.asarray(up, float))); n = np.cross(s, d); q = np.radians(mix(th[0], th[1], u))
        R = r(v); rs, rn = (R[..., 0], R[..., 1]) if R.ndim > v.ndim else (R, R)
        return c + s * (spow(np.cos(q), p) * rs)[..., None] + n * (spow(np.sin(q), p) * rn)[..., None]
    return form

def sheet(grid):
    """A surface through a grid of points [row][column], for simulated cloth."""
    G = np.asarray(grid, float); h, w = G.shape[:2]
    def form(u, v):
        c = np.stack([np.clip(v, 0, 1) * (h - 1), np.clip(u, 0, 1) * (w - 1)])
        return np.stack([map_coordinates(G[..., k], c, order=3, mode='nearest') for k in range(3)], -1)
    return form

def place(form, M, t):
    """The same shape turned by the matrix M (columns are the new axes) and moved to t."""
    M = np.asarray(M, float); t = np.asarray(t, float)
    return lambda u, v: form(u, v) @ M.T + t

# ---------------------------------------------------------------- parts

class Part:
    """rim: how far the edge turns in, in metres, at (left, right, bottom, top); 0 leaves it open.
    us, vs: columns and rows of the game mesh, as counts or explicit positions.
    skin: bone name or function(points) -> {bone: weight}. mirror: also build the right-hand copy.
    lining: give the back its own faces. detail(part, u, v, P, e, m): height in metres; may set masks."""
    def __init__(self, name, form, us, vs, mat, skin, rim=(.004,) * 4, detail=None, density=1.0, mirror=False,
                 lining=0.0, round=.003, seed=None, cut=None, roll=0.0, flip=None, look=None):
        self.name, self.form, self.mat, self.skin, self.rim = name, form, mat, skin, rim
        self.us = np.linspace(0, 1, us + 1) if np.isscalar(us) else np.asarray(us, float)
        self.vs = np.linspace(0, 1, vs + 1) if np.isscalar(vs) else np.asarray(vs, float)
        self.detail, self.density, self.mirror, self.lining = detail, density, mirror, lining
        self.warp = lambda P: P  # set by stature.py: from the shape as modelled to its final place
        self.round, self.roll, self.cut, self.flip, self.look = round, roll, cut, flip, look or {}
        self.seed = seed if seed is not None else sum(ord(c) * (i + 3) for i, c in enumerate(name)) % 9973
        g = np.linspace(0, 1, 41); U, W = np.meshgrid(g, g); P = form(U, W)
        lu = np.linalg.norm(np.diff(P, axis=1), axis=-1).sum(1); lv = np.linalg.norm(np.diff(P, axis=0), axis=-1).sum(0)
        self.Lu, self.Lv = float(np.percentile(lu, 80)), float(np.percentile(lv, 70))
        if flip is None:  # outwards is away from the middle of a curved plate
            n = np.cross(np.gradient(P, axis=1), np.gradient(P, axis=0)); self.flip = float((n * (P - P.mean((0, 1)))).sum()) < 0

    def surface(self, a, b):
        """Points at metric positions a (across) and b (up) that may run past the edge into the rim."""
        u, v = np.clip(a / self.Lu, 0, 1), np.clip(b / self.Lv, 0, 1); h = 2e-3
        F = lambda s, t: self.warp(self.form(s, t)); P = F(u, v)
        du = F(np.clip(u + h, 0, 1), v) - F(np.clip(u - h, 0, 1), v); dv = F(u, np.clip(v + h, 0, 1)) - F(u, np.clip(v - h, 0, 1))
        N = unit(np.cross(du, dv)) * (-1 if self.flip else 1)
        return u, v, P, N

    def edges(self, a, b):
        """Distance to each closed edge (large where the edge is open), and how far past it."""
        e, past = np.full(a.shape, 9.0), np.zeros(a.shape)
        for r, d in zip(self.rim, (a, self.Lu - a, b, self.Lv - b)):
            if r > 0: e = np.minimum(e, np.maximum(d, 0)); past = np.maximum(past, -d)
        return e, past

    def turn(self, e, past):
        """Height lost at the edge: a rounded corner, then straight down. `roll` adds a bead."""
        r = self.round; q = np.clip(r - e, 0, r)
        h = -(r - np.sqrt(np.maximum(r * r - q * q, 0))) * (past <= 0) - (past > 0) * r - past
        return h + self.roll * np.exp(-((e - 1.4 * self.roll) / (1.1 * self.roll)) ** 2) * (past <= 0) if self.roll else h

    def low(self):
        """The coarse grid: points, and texture position across its rectangle."""
        def axis(s, L, r0, r1):
            x = list(s * L)
            if r0 > 0: x = [-r0] + x
            if r1 > 0: x = x + [L + r1]
            return np.array(x)
        a, b = axis(self.us, self.Lu, *self.rim[:2]), axis(self.vs, self.Lv, *self.rim[2:])
        A, B = np.meshgrid(a, b); _, _, P, N = self.surface(A, B); e, past = self.edges(A, B)
        h = -past + (self.roll * .7 * ((e < 1e-6) & (past <= 0)) if self.roll else 0)
        P = P + N * h[..., None]
        s = np.stack([(A + self.rim[0]) / self.width, (B + self.rim[2]) / self.height], -1)
        return P, s, self.form(np.clip(A / self.Lu, 0, 1), np.clip(B / self.Lv, 0, 1))

    @property
    def width(self): return self.Lu + self.rim[0] + self.rim[1]
    @property
    def height(self): return self.Lv + self.rim[2] + self.rim[3]

    def fine(self, w, h):
        """The detailed surface on a w by h grid of texel centres, with the masks the paint needs."""
        a = (np.arange(w) + .5) / w * self.width - self.rim[0]; b = (np.arange(h) + .5) / h * self.height - self.rim[2]
        A, B = np.meshgrid(a, b); u, v, P, N = self.surface(A, B); e, past = self.edges(A, B)
        m = {'e': e, 'past': past, 'a': A, 'b': B, 'u': u, 'v': v, 'base': self.form(u, v), 'N0': N}
        H = self.turn(e, past)
        if self.detail is not None: H = H + self.detail(self, u, v, m['base'], e, m)
        return P + N * H[..., None], H, m

def normals(P, flip):
    return unit(np.cross(np.gradient(P, axis=1), np.gradient(P, axis=0))) * (-1 if flip else 1)

# ---------------------------------------------------------------- packing

def pack(sizes, side, pad):
    """Rectangles (w, h) in texels onto a square, best short side first. None when they don't fit."""
    free = [(0, 0, side, side)]; out = [None] * len(sizes)
    for i in sorted(range(len(sizes)), key=lambda i: -max(sizes[i]) * 4 - min(sizes[i])):
        best = None
        for turned in (False, True):
            w, h = sizes[i][::-1] if turned else sizes[i]; w += pad; h += pad
            for x, y, fw, fh in free:
                if w <= fw and h <= fh:
                    k = (min(fw - w, fh - h), max(fw - w, fh - h))
                    if best is None or k < best[0]: best = (k, x, y, w, h, turned)
        if best is None: return None
        _, x, y, w, h, turned = best; out[i] = (x + pad // 2, y + pad // 2, turned); new = []
        for fx, fy, fw, fh in free:
            if x >= fx + fw or x + w <= fx or y >= fy + fh or y + h <= fy: new.append((fx, fy, fw, fh)); continue
            if x > fx: new.append((fx, fy, x - fx, fh))
            if x + w < fx + fw: new.append((x + w, fy, fx + fw - x - w, fh))
            if y > fy: new.append((fx, fy, fw, y - fy))
            if y + h < fy + fh: new.append((fx, y + h, fw, fy + fh - y - h))
        free = [r for j, r in enumerate(new) if not any(j != k and r[0] >= o[0] and r[1] >= o[1] and r[0] + r[2] <= o[0] + o[2]
                and r[1] + r[3] <= o[1] + o[3] and (r != o or j > k) for k, o in enumerate(new))]
    return out

def layout(parts, side=1024, pad=6):
    """Gives each part a rectangle `box` = (x, y, w, h, turned), as large as the square allows."""
    lo, hi = 100.0, 2000.0; best = None
    for _ in range(16):
        k = (lo + hi) / 2
        sz = [(max(int(p.width * k * p.density), 6), max(int(p.height * k * p.density), 6)) for p in parts]
        r = pack(sz, side - 24, pad)
        if r: lo, best = k, (sz, r)
        else: hi = k
    for p, (w, h), (x, y, t) in zip(parts, *best): p.box = (x + 12, y + 12, w, h, t)  # a margin, so reduced meshes stay inside
    return lo

# ---------------------------------------------------------------- the game mesh

def assemble(parts, side=1024):
    """Vertices, triangles with a texture position per corner, and bone weights. Mirrored parts and
    linings are extra triangles over the same texels, listed after `own`, the ones that are baked."""
    Vs, Ts, UVs, Ws, own, tag = [], [], [], [], [], []; n = 0
    for k, p in enumerate(parts):
        P, s, raw = p.low(); x, y, w, h, turned = p.box; r, c = P.shape[:2]
        # Texel rows run upwards here; the picture is flipped once, when it is saved.
        if turned: uv = np.stack([(x + s[..., 1] * h) / side, (y + s[..., 0] * w) / side], -1)
        else: uv = np.stack([(x + s[..., 0] * w) / side, (y + s[..., 1] * h) / side], -1)
        i = np.arange(r * c).reshape(r, c); q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
        if p.flip: q = q[:, ::-1]
        pv, puv = P.reshape(-1, 3), uv.reshape(-1, 2)
        # Split each quad along its shorter diagonal: it follows the curve better.
        d0 = np.linalg.norm(pv[q[:, 0]] - pv[q[:, 2]], axis=1); d1 = np.linalg.norm(pv[q[:, 1]] - pv[q[:, 3]], axis=1)
        t = np.where((d0 <= d1)[:, None, None], q[:, [[0, 1, 2], [0, 2, 3]]], q[:, [[0, 1, 3], [1, 2, 3]]]).reshape(-1, 3)
        area = np.linalg.norm(np.cross(pv[t[:, 1]] - pv[t[:, 0]], pv[t[:, 2]] - pv[t[:, 0]]), axis=1); t = t[area > 1e-9]
        def add(pv, t, right, mine):
            nonlocal n
            Vs.append(pv); Ts.append(t + n); UVs.append(puv[t]); own.append(np.full(len(t), mine)); tag.append(np.full(len(t), k))
            m = raw.reshape(-1, 3)  # weights are worked out on the shape as modelled
            ws = p.skin(m) if callable(p.skin) else {p.skin: np.ones(len(pv))}
            Ws.append((n, len(pv), {b.replace('.L', '.R') if right else b: x for b, x in ws.items()})); n += len(pv)
        lin = None
        if p.lining:
            A = s[..., 0] * p.width - p.rim[0]; B = s[..., 1] * p.height - p.rim[2]
            past = p.edges(A, B)[1]; lin = (P - p.surface(A, B)[3] * (p.lining * (past <= 0))[..., None]).reshape(-1, 3)
        for right in ((False, True) if p.mirror else (False,)):
            f = V(-1, 1, 1) if right else V(1, 1, 1); o = t[:, ::-1] if right else t
            add(pv * f, o, right, not right)
            if lin is not None: add(lin * f, o[:, ::-1], right, False)
    return np.concatenate(Vs), np.concatenate(Ts), np.concatenate(UVs), Ws, np.concatenate(own), np.concatenate(tag)

@njit(cache=True)
def raster(uv, data, side):
    """Interpolates per-corner data over the texels of each triangle, with a texel of bleed."""
    out = np.zeros((side, side, data.shape[2])); hit = np.zeros((side, side), np.uint8)
    for bleed in (0.0, 1.2):
        for t in range(len(uv)):
            a, b, c = uv[t] * side; d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
            if abs(d) < 1e-9: continue
            x0 = max(int(min(a[0], b[0], c[0]) - 2), 0); x1 = min(int(max(a[0], b[0], c[0]) + 2), side)
            y0 = max(int(min(a[1], b[1], c[1]) - 2), 0); y1 = min(int(max(a[1], b[1], c[1]) + 2), side)
            la = ((b[0] - c[0]) ** 2 + (b[1] - c[1]) ** 2) ** .5; lb = ((a[0] - c[0]) ** 2 + (a[1] - c[1]) ** 2) ** .5
            lc = ((b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2) ** .5; ad = abs(d)
            for y in range(y0, y1):
                for x in range(x0, x1):
                    if hit[y, x]: continue
                    px, py = x + .5, y + .5
                    wb = ((px - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (py - a[1])) / d
                    wc = ((b[0] - a[0]) * (py - a[1]) - (px - a[0]) * (b[1] - a[1])) / d; wa = 1 - wb - wc
                    if wa * ad < -bleed * la - 1e-6 or wb * ad < -bleed * lb - 1e-6 or wc * ad < -bleed * lc - 1e-6: continue
                    hit[y, x] = 1
                    for k in range(data.shape[2]): out[y, x, k] = wa * data[t, 0, k] + wb * data[t, 1, k] + wc * data[t, 2, k]
    return out, hit

def bleed(img, mask):
    """Fills empty texels from the nearest painted one, so smaller mip levels stay clean."""
    i = distance_transform_edt(~mask, return_distances=False, return_indices=True); return img[i[0], i[1]]
