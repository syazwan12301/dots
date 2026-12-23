"""Sculpting on a signed distance grid: muscles, plates, horns and fissures swept along curves.

Space while sculpting: x to the monster's left, -y forward, z up, one unit per grid step of the game.
"""
import math
import numba as nb
import numpy as np

nb.set_num_threads(2)
HIDE, BONE, TOOTH, HOT = 0, 1, 2, 3
HEAD, JAW = 1, 2      # parts of the body that follow one bone


# ---------------------------------------------------------------- noise
@nb.njit(cache=True, fastmath=True)
def _hash(i, j, k, s):
    h = (i * 374761393 + j * 668265263 + k * 1274126177 + s * 974711) & 0xffffffff
    h = ((h ^ (h >> 13)) * 1103515245) & 0xffffffff
    h = ((h ^ (h >> 16)) * 1911520717) & 0xffffffff
    return ((h ^ (h >> 15)) & 0xffffff) / 16777215.0


@nb.njit(cache=True, fastmath=True)
def noise(x, y, z, s=0):
    i, j, k = int(math.floor(x)), int(math.floor(y)), int(math.floor(z))
    u, v, w = x - i, y - j, z - k
    u = u * u * u * (u * (u * 6 - 15) + 10); v = v * v * v * (v * (v * 6 - 15) + 10); w = w * w * w * (w * (w * 6 - 15) + 10)
    r = 0.0
    for a in range(2):
        for b in range(2):
            for c in range(2):
                r += _hash(i + a, j + b, k + c, s) * (u if a else 1 - u) * (v if b else 1 - v) * (w if c else 1 - w)
    return r * 2 - 1


@nb.njit(cache=True, fastmath=True)
def fbm(x, y, z, s=0, octaves=4):
    r, a = 0.0, 0.5
    for o in range(octaves):
        r += a * noise(x, y, z, s + o * 17); x *= 2.03; y *= 2.03; z *= 2.03; a *= 0.5
    return r


@nb.njit(cache=True, parallel=True, fastmath=True)
def fbm_at(p, freq, seed, octaves=4):
    out = np.empty(len(p), np.float32)
    for n in nb.prange(len(p)):
        out[n] = fbm(p[n, 0] * freq, p[n, 1] * freq, p[n, 2] * freq, seed, octaves)
    return out


@nb.njit(cache=True, parallel=True, fastmath=True)
def cells_at(p, freq, seed, jitter=1.0):
    """Distance to the border between the two nearest cells, and a random number for the cell."""
    edge = np.empty(len(p), np.float32); rnd = np.empty(len(p), np.float32)
    for n in nb.prange(len(p)):
        x, y, z = p[n, 0] * freq, p[n, 1] * freq, p[n, 2] * freq
        i, j, k = int(math.floor(x)), int(math.floor(y)), int(math.floor(z))
        d1 = 1e9; cx = cy = cz = 0.0; r = 0.0
        for a in range(-1, 2):
            for b in range(-1, 2):
                for c in range(-1, 2):
                    fx = i + a + 0.5 + jitter * (_hash(i + a, j + b, k + c, seed) - 0.5)
                    fy = j + b + 0.5 + jitter * (_hash(i + a, j + b, k + c, seed + 1) - 0.5)
                    fz = k + c + 0.5 + jitter * (_hash(i + a, j + b, k + c, seed + 2) - 0.5)
                    d = (fx - x) ** 2 + (fy - y) ** 2 + (fz - z) ** 2
                    if d < d1: d1 = d; cx, cy, cz = fx, fy, fz; r = _hash(i + a, j + b, k + c, seed + 3)
        e = 1e9
        for a in range(-2, 3):
            for b in range(-2, 3):
                for c in range(-2, 3):
                    fx = i + a + 0.5 + jitter * (_hash(i + a, j + b, k + c, seed) - 0.5)
                    fy = j + b + 0.5 + jitter * (_hash(i + a, j + b, k + c, seed + 1) - 0.5)
                    fz = k + c + 0.5 + jitter * (_hash(i + a, j + b, k + c, seed + 2) - 0.5)
                    dx, dy, dz = fx - cx, fy - cy, fz - cz
                    l = dx * dx + dy * dy + dz * dz
                    if l < 1e-9: continue
                    l = math.sqrt(l)
                    m = ((0.5 * (fx + cx) - x) * dx + (0.5 * (fy + cy) - y) * dy + (0.5 * (fz + cz) - z) * dz) / l
                    if m < e: e = m
        edge[n] = e / freq; rnd[n] = r
    return edge, rnd


# ---------------------------------------------------------------- curves
def curve(points, n):
    """Centripetal-ish Catmull-Rom through the points, n samples evenly spaced along it."""
    p = np.asarray(points, 'f8')
    if len(p) == 1: p = np.repeat(p, 2, 0)
    if len(p) == 2:
        t = np.linspace(0, 1, n)[:, None]; return p[0] * (1 - t) + p[1] * t
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(1, len(q) - 2):
        t = np.linspace(0, 1, 24, endpoint=False)[:, None]
        a, b, c, d = q[i - 1], q[i], q[i + 1], q[i + 2]
        out.append(0.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    out = np.vstack(out + [p[-1:]])
    s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(out, axis=0), axis=1))])
    u = np.linspace(0, s[-1], n)
    return np.stack([np.interp(u, s, out[:, k]) for k in range(3)], 1)


def spread(values, n):
    v = np.atleast_1d(np.asarray(values, 'f8'))
    if len(v) == 1: return np.full(n, v[0])
    x = np.linspace(0, 1, len(v)); t = np.linspace(0, 1, n)
    if len(v) == 2: return np.interp(t, x, v)
    from scipy.interpolate import PchipInterpolator
    return PchipInterpolator(x, v)(t)


@nb.njit(cache=True, parallel=True, fastmath=True)
def _sweep(d, mat, heat, lo, vox, P, U, A, B, S, p, op, k, mid, fn, fa, fs, rf, ra_, ns, nf, hw, hv, seed):
    n = len(P); nx, ny, nz = d.shape
    m = 0.0
    for i in range(n): m = max(m, A[i], B[i])
    pad = m + 2.5 * k + 0.03 + hw
    b0 = [0, 0, 0]; b1 = [0, 0, 0]
    for c in range(3):
        b0[c] = max(0, int((P[:, c].min() - pad - lo[c]) / vox)); b1[c] = min(d.shape[c], int((P[:, c].max() + pad - lo[c]) / vox) + 2)
    total = S[-1]
    for ix in nb.prange(b0[0], b1[0]):
        x = lo[0] + ix * vox
        for iy in range(b0[1], b1[1]):
            y = lo[1] + iy * vox
            for iz in range(b0[2], b1[2]):
                z = lo[2] + iz * vox
                best = 1e9; bi = 0; bt = 0.0
                for i in range(n - 1):
                    ex, ey, ez = P[i + 1, 0] - P[i, 0], P[i + 1, 1] - P[i, 1], P[i + 1, 2] - P[i, 2]
                    l = ex * ex + ey * ey + ez * ez + 1e-12
                    t = ((x - P[i, 0]) * ex + (y - P[i, 1]) * ey + (z - P[i, 2]) * ez) / l
                    t = min(1.0, max(0.0, t))
                    qx, qy, qz = x - P[i, 0] - t * ex, y - P[i, 1] - t * ey, z - P[i, 2] - t * ez
                    r = max(A[i] * (1 - t) + A[i + 1] * t, B[i] * (1 - t) + B[i + 1] * t)
                    q = math.sqrt(qx * qx + qy * qy + qz * qz) - r
                    if q < best: best = q; bi = i; bt = t
                if best > pad: continue
                i, t = bi, bt
                ex, ey, ez = P[i + 1, 0] - P[i, 0], P[i + 1, 1] - P[i, 1], P[i + 1, 2] - P[i, 2]
                l = math.sqrt(ex * ex + ey * ey + ez * ez) + 1e-9; ex /= l; ey /= l; ez /= l
                qx, qy, qz = x - P[i, 0] - t * l * ex, y - P[i, 1] - t * l * ey, z - P[i, 2] - t * l * ez
                ux, uy, uz = U[i, 0] * (1 - t) + U[i + 1, 0] * t, U[i, 1] * (1 - t) + U[i + 1, 1] * t, U[i, 2] * (1 - t) + U[i + 1, 2] * t
                g = ux * ex + uy * ey + uz * ez; ux -= g * ex; uy -= g * ey; uz -= g * ez
                g = math.sqrt(ux * ux + uy * uy + uz * uz)
                if g < 1e-3:   # thickness along the curve itself: any other direction will do
                    ux, uy, uz = (0.0, ez, -ey) if abs(ex) < 0.9 else (-ez, 0.0, ex); g = math.sqrt(ux * ux + uy * uy + uz * uz)
                ux /= g; uy /= g; uz /= g
                sx, sy, sz = ey * uz - ez * uy, ez * ux - ex * uz, ex * uy - ey * ux
                a = qx * sx + qy * sy + qz * sz; b = qx * ux + qy * uy + qz * uz; c = qx * ex + qy * ey + qz * ez
                ra = A[i] * (1 - t) + A[i + 1] * t; rb = B[i] * (1 - t) + B[i + 1] * t; rc = min(ra, rb)
                s = S[i] * (1 - t) + S[i + 1] * t
                bump = 0.0
                th = math.atan2(b / rb, a / ra)
                if fa != 0.0:   # fibres that run along the muscle and wander a little
                    w = noise(x * 14, y * 14, z * 14, seed) * 0.9
                    f = math.cos(th * fn + fs * s / total * 6.283 + w * 2)
                    f2 = math.cos(th * fn * 2.7 + 1.3 + w * 5)
                    prof = math.sqrt(max(0.0, math.sin(3.14159 * min(1.0, max(0.0, s / total)))))
                    bump += fa * (0.7 * (1 - abs(f)) ** 1.0 * -1.0 + 0.35 + 0.25 * f2) * prof
                if ra_ != 0.0:   # growth rings of horn: a slow swell, then a sharp step
                    q = s * rf + 1.5 * noise(s * 28, 0.5, 0.5, seed) + 0.45 * noise(x * 30, y * 30, z * 30, seed + 3) + 0.10 * math.cos(th * 2)
                    q = q - math.floor(q)
                    bump += ra_ * (q ** 1.6 - 0.4) * min(1.0, 1.4 * (1 - s / total) + 0.1)
                if ns != 0.0:
                    bump += ns * fbm(x * nf, y * nf, z * nf, seed + 5, 3)
                ra = max(ra, 1e-4); rb = max(rb, 1e-4); rc = max(rc, 1e-4)
                aa, bb, cc = abs(a) / ra, abs(b) / rb, abs(c) / rc
                k0 = (aa ** p + bb ** p + cc ** p) ** (1 / p) + 1e-9
                ga, gb, gc = (aa / k0) ** (p - 1) / ra, (bb / k0) ** (p - 1) / rb, (cc / k0) ** (p - 1) / rc
                gl = math.sqrt(ga * ga + gb * gb + gc * gc) + 1e-9
                e = (k0 - 1) / gl - bump
                if k0 < 0.3: e = -(1 - k0) * rc - bump
                o = d[ix, iy, iz]
                if op == 0:
                    h = max(k - abs(o - e), 0.0) / k
                    d[ix, iy, iz] = min(o, e) - h * h * k * 0.25
                    if e < o: mat[ix, iy, iz] = mid
                elif op == 1:
                    h = max(k - abs(o + e), 0.0) / k
                    d[ix, iy, iz] = max(o, -e) + h * h * k * 0.25
                    if mid >= 0 and -e > o - 0.004: mat[ix, iy, iz] = mid
                    if hw > 0 and -e > o - 0.002:   # hotter the deeper it goes, so the lips of a fissure stay dark
                        f = min(1.0, max(0.0, -o / hw)) ** 1.5
                        if f * hv > heat[ix, iy, iz]: heat[ix, iy, iz] = f * hv
                elif op == 3:   # push the surface in or out softly, no edge
                    f = max(0.0, 1 - max(0.0, e) / k)
                    d[ix, iy, iz] = o + hv * f * f * (3 - 2 * f)
                if hw > 0 and (op == 0 or op == 2):
                    f = 1 - max(0.0, e) / hw
                    if f * hv > heat[ix, iy, iz]: heat[ix, iy, iz] = f * hv


class Sculpt:
    def __init__(self, lo, hi, vox=0.004):
        self.lo = np.asarray(lo, 'f8'); self.vox = vox
        n = np.ceil((np.asarray(hi) - self.lo) / vox).astype(int) + 1
        self.d = np.full(n, 0.2, 'f4'); self.mat = np.zeros(n, 'i1'); self.heat = np.zeros(n, 'f4')
        self.pale = []    # (point, reach) where bone is worn bright: the tips of horns and claws
        self.hot = []     # (point, reach) where heat leaks into the hide round a fissure
        self.seed = 1
        self.part = 0     # which part of the body is being made; the rig reads it back
        self.zoom = None  # (centre, factor): everything is made larger about a spot, thickness included
        self.gain = 1.0   # thickens what follows
        self.slim = 1.0   # narrows what follows, left to right
        self.base = None  # the shape before the fissures, for the low-poly model

    def placed(self, points):
        p = np.asarray(points, 'f8').reshape(-1, 3) * (self.slim, 1, 1)
        return p if self.zoom is None else self.zoom[0] + (p - self.zoom[0]) * self.zoom[1]

    def sweep(self, points, r, flat=1.0, up=(0, 0, 1), k=0.01, mat=HIDE, op=0, p=2.0, fibres=0, depth=0.0, twist=0.0,
              rings=0.0, ring=0.0, rough=0.0, freq=30, heat=0.0, reach=0.0, n=None, mirror=False, vary=0.0, straight=False):
        """r: half widths along the curve; flat: thickness as a share of the width; up: direction of the thickness."""
        pts = self.placed(points); r = np.asarray(r, 'f8') * self.gain * (self.zoom[1] if self.zoom else 1)
        sides = [1, -1] if mirror else [1]
        for sd in sides:
            q = pts * (sd, 1, 1); rng = np.random.default_rng(self.seed * 7 + (sd < 0)); self.seed += 1
            if vary: q = q + rng.normal(0, vary, q.shape)
            m = n or max(3, min(40, 5 * len(q)))
            P = q if straight else curve(q, m)
            u = np.asarray(up, 'f8'); u = np.atleast_2d(u) * (sd, 1, 1)
            U = np.stack([spread(u[:, c], m) for c in range(3)], 1) if len(u) > 1 else np.repeat(u, m, 0)
            A = np.maximum(spread(r, m), 1e-4); B = np.maximum(A * spread(flat, m), 1e-4)
            S = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))])
            S[-1] = max(S[-1], 1e-6)
            _sweep(self.d, self.mat, self.heat, self.lo, self.vox, P, U, A, B, S, p, op, max(k, 1e-5), mat + 4 * self.part, float(fibres), depth,
                   twist * sd, rings, ring, rough, freq, reach, heat, self.seed)

    def muscle(self, points, r, flat=0.6, up=(0, 0, 1), k=0.009, fibres=5, depth=0.0035, mirror=True, **a):
        """A spindle that thins into tendons at both ends."""
        self.sweep(points, r, flat, up, k, fibres=fibres, depth=depth, mirror=mirror, **a)

    def horn(self, points, r, k=0.006, mirror=False, rings=75, ring=0.0035, flat=0.85, mat=BONE, **a):
        q = self.placed(points); reach = .30 * np.linalg.norm(np.diff(q, axis=0), axis=1).sum()
        for sd in ([1, -1] if mirror else [1]): self.pale.append((*(q[-1] * (sd, 1, 1)), reach))
        self.sweep(points, r, flat, k=k, mat=mat, rings=rings, ring=ring, mirror=mirror, **a)

    def cut(self, points, r, flat=1.0, up=(0, 0, 1), k=0.006, mat=HOT, heat=1.0, reach=0.012, leak=0.08, mirror=False, rough=0.004, **a):
        """A fissure: opens the hide and shows the heat below."""
        self.sweep(points, r, flat, up, k=k, mat=mat, op=1, heat=heat, reach=reach, mirror=mirror, rough=rough, **a)
        if heat and leak:
            for sd in ([1, -1] if mirror else [1]):
                for q in curve(self.placed(points) * (sd, 1, 1), 16): self.hot.append((*q, leak))

    def snap(self, p, depth=0.0, steps=12):
        """Moves points to the surface (depth: how far below it) and gives the normals there."""
        p = np.array(p, 'f8').reshape(-1, 3); h = self.vox
        val = lambda q: _sample(self.d, (q - self.lo) / self.vox)
        for i in range(steps):
            g = np.stack([val(p + np.eye(3)[c] * h * 1.5) - val(p - np.eye(3)[c] * h * 1.5) for c in range(3)], 1)
            g /= np.linalg.norm(g, axis=1, keepdims=True) + 1e-9
            p = p - g * np.clip(val(p) + depth, -.02, .02)[:, None] * .8
        return p, g

    def crack(self, points, r, leak=0.05, branches=3, jag=0.009, depth=1.5, seed=0, sinew=True, _level=0):
        """A split that runs over the surface through the points, wandering and forking like a crack in slag."""
        rng = np.random.default_rng(seed + 100 * _level); q = curve(points, max(5, 4 * len(points)))
        q, nrm = self.snap(q)
        t = np.gradient(q, axis=0); t /= np.linalg.norm(t, axis=1, keepdims=True) + 1e-9; side = np.cross(nrm, t)
        j = rng.normal(0, 1, len(q)); j[1:-1] *= np.where(np.arange(len(q) - 2) % 2, 1, -.7); j[[0, -1]] = 0
        q, nrm = self.snap(q + side * (j * jag)[:, None], depth=.001)
        w = spread(r, len(q)) * rng.uniform(.45, 1.15, len(q))
        self.sweep(q, w, depth, nrm, k=.0035, mat=HOT, op=1, heat=1.0, reach=.0165, rough=.0045, freq=85, n=len(q), p=1.5, straight=True)
        self.hot += [(*x, leak * (.35 + .65 * a / max(w))) for x, a in zip(q, w)]
        for i in range(1, len(q) - 1) if sinew else ():    # burnt sinew still holds the lips together
            if w[i] > .0075 and rng.random() < .75:
                a, b = q[i] + (side[i] + t[i] * rng.uniform(-.7, .7)) * w[i] * 1.5, q[i] - (side[i] + t[i] * rng.uniform(-.7, .7)) * w[i] * 1.5
                self.sweep([a + nrm[i] * .001, (a + b) / 2 - nrm[i] * w[i] * rng.uniform(.3, .8), b + nrm[i] * .001], [.0042, rng.uniform(.0018, .003), .0042], k=.004, rough=.001, freq=90)
        if _level < 2:
            for _ in range(branches):
                i = rng.integers(1, len(q) - 1); d = t[i] * rng.uniform(.4, 1.1) + side[i] * rng.choice([-1, 1]) * rng.uniform(.6, 1.1); d /= np.linalg.norm(d)
                L = rng.uniform(.03, .065) * (.7 if _level else 1)
                self.crack([q[i], q[i] + d * L * .5, q[i] + d * L], [w[i] * .7, w[i] * .5, .0008], leak * .7, 1 if _level == 0 else 0, jag * .7, depth, seed + 7 + int(rng.integers(1e6)), sinew, _level + 1)

    def plate(self, points, w, thick=0.012, lift=0.002, p=3.2, rough=0.0035, freq=22, k=0.003, mat=BONE, **a):
        """A slab of bone grown out of the hide; it lies on the surface below the points, `lift` above it along its length."""
        q, nrm = self.snap(curve(points, 9)); w = spread(w, 9); nrm = nrm + nrm.mean(0); nrm /= np.linalg.norm(nrm, axis=1, keepdims=True)
        self.sweep(q + nrm * spread(lift, 9)[:, None], w, np.minimum(spread(thick, 9) / w, .9), nrm, k=k, mat=mat, p=p, rough=rough, freq=freq, fibres=5, depth=.003, n=18, **a)

    def press(self, points, r, amount, soft=0.03, **a):
        """Moves the surface in (amount > 0) or out softly, for hollows and swellings."""
        s, self_heat = soft, self.heat
        pts = np.asarray(points, 'f8').reshape(-1, 3)
        self.sweep(pts, r, op=3, k=s, heat=amount, **a)

    def mesh(self):
        """Surface nets, then attributes read back from the grid."""
        v, f = _nets(self.d)
        v = v.astype('f8')
        out = {'v': (v * self.vox + self.lo).astype('f4'), 'f': f}
        for name, g in (('bone', self.mat & 3 == BONE), ('tooth', self.mat & 3 == TOOTH), ('inner', self.mat & 3 == HOT), ('heat', self.heat)):
            out[name] = _sample(g.astype('f4'), v)
        return out

    def keep_base(self):
        self.base = self.d.copy()

    def low(self, step=.0072):
        """The shape to reduce to a low-poly, with the part each vertex belongs to."""
        d = (self.d if self.base is None else self.base); z = self.vox / step
        from scipy.ndimage import gaussian_filter, zoom
        d = gaussian_filter(np.clip(d, -.03, .03), .6)
        g = zoom(d, z, order=1, grid_mode=False); g[[0, -1]] = g[:, [0, -1]] = g[:, :, [0, -1]] = .01
        v, f = _tetrahedra(g)
        i = v * ((np.array(d.shape) - 1) / (np.array(g.shape) - 1)); w = i * self.vox + self.lo
        i = np.clip(np.round(i).astype(int), 0, np.array(d.shape) - 1)
        return {'v': w.astype('f4'), 'f': f, 'part': (self.mat[tuple(i.T)] >> 2).astype('f4')}


@nb.njit(cache=True)
def _tetrahedra(d):
    """A closed surface in which every edge has exactly two faces, which the reduction to a low-poly needs."""
    paths = ((1, 3), (1, 5), (2, 3), (2, 6), (4, 5), (4, 6))
    idx = np.full((d.shape[0], d.shape[1], d.shape[2], 7), -1, np.int32); vs = []; fs = []
    def_val = np.zeros(8); q = np.zeros(4, np.int64)
    for i in range(d.shape[0] - 1):
        for j in range(d.shape[1] - 1):
            for k in range(d.shape[2] - 1):
                neg = 0
                for a in range(8):
                    def_val[a] = d[i + (a & 1), j + (a >> 1 & 1), k + (a >> 2)]; neg += def_val[a] < 0
                if neg == 0 or neg == 8: continue
                for m0, m1 in paths:
                    c = (0, m0, m1, 7); ins = [x for x in c if def_val[x] < 0]; out = [x for x in c if def_val[x] >= 0]
                    if len(ins) == 0 or len(out) == 0: continue
                    if len(ins) == 2: pairs = [(ins[0], out[0]), (ins[0], out[1]), (ins[1], out[1]), (ins[1], out[0])]
                    elif len(ins) == 1: pairs = [(ins[0], out[0]), (ins[0], out[1]), (ins[0], out[2])]
                    else: pairs = [(ins[0], out[0]), (ins[1], out[0]), (ins[2], out[0])]
                    for n, (a, b) in enumerate(pairs):
                        lo, hi = min(a, b), max(a, b); e = hi - lo
                        x, y, z = i + (lo & 1), j + (lo >> 1 & 1), k + (lo >> 2)
                        if idx[x, y, z, e - 1] < 0:
                            t = def_val[lo] / (def_val[lo] - def_val[hi]); t = min(.94, max(.06, t))
                            idx[x, y, z, e - 1] = len(vs); vs.append((x + t * (e & 1), y + t * (e >> 1 & 1), z + t * (e >> 2)))
                        q[n] = idx[x, y, z, e - 1]
                    A, B, C = vs[q[0]], vs[q[1]], vs[q[2]]
                    ux, uy, uz, wx, wy, wz = B[0] - A[0], B[1] - A[1], B[2] - A[2], C[0] - A[0], C[1] - A[1], C[2] - A[2]
                    ox = oy = oz = 0.0
                    for x in out: ox += (x & 1) / len(out); oy += (x >> 1 & 1) / len(out); oz += (x >> 2) / len(out)
                    for x in ins: ox -= (x & 1) / len(ins); oy -= (x >> 1 & 1) / len(ins); oz -= (x >> 2) / len(ins)
                    r = (uy * wz - uz * wy) * ox + (uz * wx - ux * wz) * oy + (ux * wy - uy * wx) * oz > 0
                    fs.append((q[0], q[1], q[2]) if r else (q[0], q[2], q[1]))
                    if len(pairs) == 4: fs.append((q[0], q[2], q[3]) if r else (q[0], q[3], q[2]))
    return np.array(vs, np.float32), np.array(fs, np.int32)


@nb.njit(cache=True)
def _nets(d):
    nx, ny, nz = d.shape
    idx = np.full(d.shape, -1, np.int32); vs = []; fs = []
    for i in range(nx - 1):
        for j in range(ny - 1):
            for k in range(nz - 1):
                s = d[i, j, k] < 0; same = True
                for a in range(8):
                    if (d[i + (a & 1), j + (a >> 1 & 1), k + (a >> 2)] < 0) != s: same = False; break
                if same: continue
                x = y = z = 0.0; c = 0
                for a in range(8):
                    ia, ja, ka = a & 1, a >> 1 & 1, a >> 2
                    for b in (1, 2, 4):
                        if a & b: continue
                        e = a | b
                        d0 = d[i + ia, j + ja, k + ka]; d1 = d[i + (e & 1), j + (e >> 1 & 1), k + (e >> 2)]
                        if (d0 < 0) == (d1 < 0): continue
                        t = d0 / (d0 - d1)
                        x += ia + t * ((e & 1) - ia); y += ja + t * ((e >> 1 & 1) - ja); z += ka + t * ((e >> 2) - ka); c += 1
                idx[i, j, k] = len(vs); vs.append((i + x / c, j + y / c, k + z / c))
    for i in range(1, nx - 1):
        for j in range(1, ny - 1):
            for k in range(1, nz - 1):
                s = d[i, j, k] < 0
                if s != (d[i + 1, j, k] < 0):
                    q = (idx[i, j - 1, k - 1], idx[i, j, k - 1], idx[i, j, k], idx[i, j - 1, k])
                    fs.append(q if s else (q[3], q[2], q[1], q[0]))
                if s != (d[i, j + 1, k] < 0):
                    q = (idx[i - 1, j, k - 1], idx[i - 1, j, k], idx[i, j, k], idx[i, j, k - 1])
                    fs.append(q if s else (q[3], q[2], q[1], q[0]))
                if s != (d[i, j, k + 1] < 0):
                    q = (idx[i - 1, j - 1, k], idx[i, j - 1, k], idx[i, j, k], idx[i - 1, j, k])
                    fs.append(q if s else (q[3], q[2], q[1], q[0]))
    return np.array(vs, np.float32), np.array(fs, np.int32)


@nb.njit(cache=True, parallel=True)
def _sample(g, v):
    out = np.empty(len(v), np.float32)
    for n in nb.prange(len(v)):
        i, j, k = int(v[n, 0]), int(v[n, 1]), int(v[n, 2]); x, y, z = v[n, 0] - i, v[n, 1] - j, v[n, 2] - k
        r = 0.0
        for a in range(2):
            for b in range(2):
                for c in range(2):
                    r += g[min(i + a, g.shape[0] - 1), min(j + b, g.shape[1] - 1), min(k + c, g.shape[2] - 1)] * (x if a else 1 - x) * (y if b else 1 - y) * (z if c else 1 - z)
        out[n] = r
    return out


class Frame:
    """Places points along a bone: t along it, then outward and forward."""
    def __init__(self, a, b, side, fwd=(0, -1, 0), size=1.0):
        self.a, self.b, self.size = a, b, size; d = (b - a) / np.linalg.norm(b - a)
        f = np.array(fwd, 'f8'); f -= d * f.dot(d); self.f = f / np.linalg.norm(f)
        o = np.cross(d, self.f); self.o = o * np.sign(o[0] * side or 1)
    def __call__(self, t, o=0, f=0): return self.a + (self.b - self.a) * t + (self.o * o + self.f * f) * self.size


# ---------------------------------------------------------------- mesh tools
def drop_islands(m, share=0.002):
    """Forgets bits that float free of the body (teeth and claws overlap it, so they stay)."""
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    v, f = m['v'], m['f']; a = f.ravel(); b = np.roll(f, -1, 1).ravel()
    _, lab = connected_components(coo_matrix((np.ones(len(a), 'i1'), (a, b)), shape=(len(v),) * 2), directed=False)
    big = np.bincount(lab); keep = big[lab] > share * len(v)
    remap = np.cumsum(keep) - 1
    return {k: (remap[f[keep[f].all(1)]].astype('i4') if k == 'f' else x[keep]) for k, x in m.items()}


def refine(m):
    """Splits every quad in four and rounds the result (Catmull-Clark without creases)."""
    v, f = m['v'].astype('f8'), m['f']; n = len(v)
    e = np.stack([f, np.roll(f, -1, 1)], 2).reshape(-1, 2); e.sort(1)
    ue, inv = np.unique(e[:, 0].astype('i8') * n + e[:, 1], return_inverse=True); inv = inv.reshape(-1, 4)
    ea, eb = ue // n, ue % n; ne = len(ue); fi = np.arange(len(f))
    fc = v[f].mean(1)
    es = np.zeros((ne, 3)); cnt = np.bincount(inv.ravel(), minlength=ne)
    for c in range(3): es[:, c] = np.bincount(inv.ravel(), np.repeat(fc[:, c], 4), ne)
    mid = (v[ea] + v[eb]) / 2
    ep = (mid + es / cnt[:, None]) / 2
    val = np.bincount(f.ravel(), minlength=n).astype('f8'); F = np.zeros((n, 3)); E = np.zeros((n, 3)); ve = np.bincount(np.concatenate([ea, eb]), minlength=n)
    for c in range(3):
        F[:, c] = np.bincount(f.ravel(), np.repeat(fc[:, c], 4), n)
        E[:, c] = np.bincount(np.concatenate([ea, eb]), np.concatenate([mid[:, c]] * 2), n)
    val = np.maximum(val, 1)[:, None]; ve = np.maximum(ve, 1)[:, None]
    nv = (F / val + 2 * E / ve + (val - 3) * v) / val
    out = {'v': np.vstack([nv, ep, fc]).astype('f4')}
    eo, fo = n, n + ne
    q = [np.stack([f[:, i], eo + inv[:, i], fo + fi, eo + inv[:, i - 1]], 1) for i in range(4)]
    out['f'] = np.concatenate(q).astype('i4')
    for k, x in m.items():
        if k not in 'vf': out[k] = np.concatenate([x, (x[ea] + x[eb]) / 2, x[f].mean(1)]).astype('f4')
    return out


def normals(v, f):
    a = np.cross(v[f[:, 2]] - v[f[:, 0]], v[f[:, 3 % f.shape[1]]] - v[f[:, 1]]) if f.shape[1] == 4 else np.cross(v[f[:, 1]] - v[f[:, 0]], v[f[:, 2]] - v[f[:, 0]])
    n = np.stack([np.bincount(f.ravel(), np.repeat(a[:, c], f.shape[1]), len(v)) for c in range(3)], 1)
    return (n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-20)).astype('f4')


class Smoother:
    """Averages values over neighbours; the base for cavity masks and soft edges."""
    def __init__(self, n, f):
        from scipy.sparse import coo_matrix, diags
        a = f.ravel(); b = np.roll(f, -1, 1).ravel()
        w = coo_matrix((np.ones(2 * len(a), 'f4'), (np.concatenate([a, b]), np.concatenate([b, a]))), shape=(n, n)).tocsr()
        self.w = diags(1 / np.maximum(np.asarray(w.sum(1)).ravel(), 1)).astype('f4') @ w

    def __call__(self, x, steps):
        x = x.astype('f4')
        for _ in range(steps): x = 0.5 * x + 0.5 * (self.w @ x)
        return x


def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def finished(s, warp, step=.0072):
    """The meshes and points the next steps need, after a last change of posture."""
    m = s.mesh(); n = normals(m['v'], m['f']); shade = np.zeros(len(n), 'f4')
    for h, w in ((.010, .30), (.025, .35), (.050, .35), (.090, .30)):      # how closed in each spot is, from the distance field
        shade += w * np.clip(1 - _sample(s.d, ((m['v'] + n * h - s.lo) / s.vox).clip(0)) / h, 0, 1)
    m['open'] = 1 - np.clip(shade, 0, 1) ** 1.2
    m = drop_islands(m); m['v'] = warp(m['v']).astype('f4')
    for name in ('hot', 'pale'):
        q = np.array(getattr(s, name), 'f8'); q[:, :3] = warp(q[:, :3]); m[name] = q.astype('f4')
    m['low'] = drop_islands(s.low(step), .03); m['low']['v'] = warp(m['low']['v']).astype('f4')
    return m
