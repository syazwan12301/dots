"""Pieces shared by the three soldiers. Left-hand pieces sit at +x and are mirrored."""
import numpy as np
from kit import *

SHOULDER, ELBOW, WRIST = V(.170, .010, 1.355), V(.295, .015, 1.090), V(.383, -.070, .875)
HIP, KNEE, ANKLE = V(.095, -.015, .900), V(.135, .012, .475), V(.180, .055, .085)

# ---------------------------------------------------------------- helpers

def raised(form, h):
    """The same surface pushed out along its normal by h(u, v), for ridges, folds and flanges."""
    s = Part('probe', form, 2, 2, 'steel', 'x'); sign = -1 if s.flip else 1
    def f(u, v):
        k = 2e-3; a, b = np.clip(u, k, 1 - k), np.clip(v, k, 1 - k)
        n = unit(np.cross(form(a + k, b) - form(a - k, b), form(a, b + k) - form(a, b - k))) * sign
        return form(u, v) + n * np.asarray(h(u, v))[..., None]
    return f

def rivets(m, P, points, r=.0052, h=.0032, kind='bronze'):
    H = np.zeros(P.shape[:-1])
    for c in points:
        d = np.linalg.norm(P - c, axis=-1); H = np.maximum(H, h * np.sqrt(np.clip(1 - (d / r) ** 2, 0, 1)))
    m[kind] = np.maximum(m.get(kind, 0), (H > 0) * 1.0); return H

def along(p, us, vs): return [p.form(np.array(float(u)), np.array(float(v))) for u, v in zip(np.broadcast_to(us, np.broadcast(us, vs).shape), np.broadcast_to(vs, np.broadcast(us, vs).shape))]

def trim(m, e, w=.010, kind='bronze', h=.0016):
    """A raised border along the edge, with a groove on its inner side."""
    q = smooth(w + .0015, w - .0015, e)
    if kind: m[kind] = np.maximum(m.get(kind, 0), q)
    return h * q - .0012 * bump(e - w - .003, .0022)

def groove(d, w=.0025, depth=.0016): return -depth * bump(d, w)

def lames(x, n, step=.004):
    """Overlapping strips: each rises towards its free edge, then drops to the next."""
    f = (x * n) % 1; return step * f - step * 1.0 * smooth(.985, 1, f) - .0022 * bump(f - .03, .035)

def plate(name, form, us, vs, skin, detail=None, edge='roll', rivet=None, border=None, look=None, **k):
    """A steel plate with a rolled or bordered edge, and rivets at the given (u, v) positions."""
    def d(p, u, v, P, e, m):
        H = 0
        if border: H = H + trim(m, e, *(border if isinstance(border, tuple) else (border,)))
        if detail: H = H + detail(p, u, v, P, e, m)
        if rivet: H = H + rivets(m, P, along(p, rivet[0], rivet[1]))
        return H
    k.setdefault('rim', (.0055,) * 4); k.setdefault('roll', .0024 if edge == 'roll' else 0)
    return Part(name, form, us, vs, 'steel', skin, detail=d, look=look, **k)

def folds(seed, n, depth, grow=1.4):
    """Uneven pleats that deepen towards the hem, and die out at the seam so its two sides meet."""
    r = np.random.default_rng(seed); ph = r.uniform(0, 6.28, 6)
    def h(u, v):
        t = 1 - v; w = u * n + .28 * np.sin(u * 9 + ph[0]) + .16 * np.sin(u * 23 + ph[1] + t * 1.7)
        a = np.abs(((w) % 1) * 2 - 1); b = np.abs(((w * 1.9 + ph[2]) % 1) * 2 - 1)
        return smooth(0, .05, u) * smooth(1, .95, u) * depth * t ** grow * ((smooth(0, 1, a) - .5) + .35 * (smooth(0, 1, b) - .5) * t)
    return h

def blend(a, b, A, B, lo=.35, hi=.65):
    """Weights that pass from bone a to bone b between two points."""
    A, B = np.asarray(A, float), np.asarray(B, float); d = B - A; L = d @ d
    def w(P): t = smooth(lo, hi, (P - A) @ d / L); return {a: 1 - t, b: t}
    return w

def both(a, b, t):
    """A rigid plate between two bones: it takes a share of each one's turn."""
    return lambda P: {a: np.full(len(P), 1.0 - t), b: np.full(len(P), float(t))}
ELBOWS, KNEES = both('upper_arm.L', 'forearm.L', .5), both('thigh.L', 'shin.L', .5)
CAP, TASSET = both('clavicle.L', 'upper_arm.L', .35), both('hips', 'thigh.L', .55)

# ---------------------------------------------------------------- trunk

W = curve([.70, .90, .98, 1.06, 1.12, 1.22, 1.31, 1.38, 1.47], [.235, .222, .196, .163, .163, .186, .204, .188, .115])
F = curve([.70, .90, .98, 1.06, 1.12, 1.22, 1.29, 1.38, 1.47], [.205, .192, .170, .138, .144, .172, .170, .130, .088])
B = curve([.70, .90, .98, 1.06, 1.12, 1.25, 1.36, 1.47], [.195, .182, .158, .118, .120, .150, .150, .098])
C = lambda z: -.015 + 0 * z
def wide(f, d): return lambda z: f(z) + d

def trunk_skin(P):
    z = P[:, 2]; a, b = smooth(1.00, 1.10, z), smooth(1.12, 1.24, z)
    return {'hips': 1 - a, 'spine': a * (1 - b), 'chest': a * b}

def cuirass(border=.011):
    deg = np.degrees
    top = curve([0, 18, 40, 62, 80, 98], [1.418, 1.432, 1.462, 1.425, 1.300, 1.250]); low = curve([0, 30, 98], [1.045, 1.062, 1.066])
    keel = curve([1.04, 1.15, 1.24, 1.36, 1.46], [.006, .013, .017, .010, .003])
    front = torso(W, F, B, C, (-98, 98), (lambda q: low(abs(deg(q))), lambda q: top(abs(deg(q)))), keel=keel, kw=.10)
    def flutes(p, u, v, P, e, m):  # shallow ribs that rise from the waist and fan over the chest
        q = (u - .5) * 196; H = 0
        for a in (-52, -36, -20, 20, 36, 52): H = H + .0034 * bump(q - a * (.55 + .75 * v), 2.2 + 1.5 * v) * smooth(.90, .62, v)
        return H + .003 * bump(e - .026, .004) * smooth(.75, .85, v)
    yield plate('breast', front, 14, 9, 'chest', flutes, border=border)
    ptop = curve([0, 7, 20, 45, 70, 100], [1.272, 1.232, 1.196, 1.158, 1.142, 1.138])
    under = torso(wide(W, .008), wide(F, .008), wide(B, .008), C, (-99, 99), (1.036, lambda q: ptop(abs(deg(q)))), keel=keel, kw=.10)
    yield plate('plackart', under, 14, 4, blend('spine', 'chest', (0, 0, 1.04), (0, 0, 1.12)), lambda p, u, v, P, e, m: groove(e - .019, .002, .0018), border=(border, None),
                rivet=([.06, .94, .5], [.5, .5, .74]))
    btop = curve([82, 100, 125, 150, 180], [1.255, 1.31, 1.425, 1.462, 1.445])
    back = torso(wide(W, -.002), F, wide(B, .002), C, (84, 276), (1.05, lambda q: btop(180 - abs(180 - deg(q)))), keel=None)
    def spine(p, u, v, P, e, m):
        q = (u - .5) * 192; w = 26 * v + 8
        return -.005 * bump(q, 7) + .0035 * (bump(q - w, 3) + bump(q + w, 3)) * smooth(.95, .7, v) + .003 * bump(v - .30, .012) - .003 * smooth(.31, .29, v)
    yield plate('back', back, 12, 7, 'chest', spine, border=(border, None))

def faulds(n=3):
    z = 1.062
    for i in range(n):
        lo = z - .058; g = .004 * (n - i) - .002
        f = torso(wide(W, g), wide(F, g), wide(B, g), C, (-180, 180), (lambda q, lo=lo: lo - .010 * bump(q, .5), z))
        yield plate(f'fauld{i}', f, 18, 1, 'hips' if i else blend('hips', 'spine', (0, 0, 1.0), (0, 0, 1.08)), lambda p, u, v, P, e, m: 0 * u,
                    rim=(0, 0, .0055, .003), rivet=(np.arange(.5, 10) / 10, np.full(10, .55)), density=.9)
        z -= .042

def tassets(low=.725):
    deg = np.degrees
    def shape(a0, a1, lo, tip, g):
        mid = (a0 + a1) / 2; half = (a1 - a0) / 2
        bottom = lambda q: lo + tip * (np.abs(deg(q) - mid) / half) ** 1.6
        f = torso(wide(W, g), wide(F, g), wide(B, g), C, (a0, a1), (bottom, .955))
        return raised(f, lambda u, v: .013 * bump(u - .5, .13) + .012 * np.sin(np.pi * u) + .010 * smooth(.5, 0, v))
    def lines(p, u, v, P, e, m): return .0026 * bump(e - .024, .003) + groove(e - .030, .002)
    yield plate('tasset', shape(9, 66, low, .055, .020), 6, 5, TASSET, lines, border=(.010, None), mirror=True, rivet=([.2, .5, .8], [.93, .93, .93]))
    yield plate('sidetasset', shape(70, 122, low + .035, .045, .014), 5, 4, TASSET, lines, border=(.010, None), mirror=True, rivet=([.25, .75], [.92, .92]))

def belt(z=1.052):
    f = torso(wide(W, .017), wide(F, .017), wide(B, .017), C, (-180, 180), (lambda q: z - .018 - .022 * np.sin(q), lambda q: z + .016 - .022 * np.sin(q)))
    def d(p, u, v, P, e, m): return groove(e - .006, .0016, .0012) + rivets(m, P, along(p, np.arange(16) / 16 + .02, np.full(16, .5)), .006, .003)
    yield Part('belt', f, 18, 1, 'leather', blend('hips', 'spine', (0, 0, 1.0), (0, 0, 1.08)), rim=(0, 0, .005, .005), detail=d)
    c = V(.028, -.015 - F(1.05) - .024, 1.045)
    buckle = lambda u, v: c + np.stack([(u - .5) * .052, .004 * (2 * u - 1) ** 2 + 0 * v, (v - .5) * .056], -1)
    def b(p, u, v, P, e, m): m['bronze'] = 1.0 * (e < .010) + (abs(v - .5) < .07); m['dark'] = 1 - np.clip(m['bronze'], 0, 1); return .004 * np.clip(m['bronze'], 0, 1)
    yield Part('buckle', buckle, 1, 1, 'steel', 'hips', rim=(.006,) * 4, detail=b, flip=False)

def mail(hem=.70):
    """Shirt at the armpits and waist, sleeves, and a skirt below the plates."""
    shirt = torso(wide(W, -.012), wide(F, -.014), wide(B, -.012), C, (-180, 180), (1.10, 1.44))
    yield Part('shirt', shirt, 12, 4, 'mail', trunk_skin, rim=(0,) * 4, density=.28)
    out = lambda f: (lambda z: f(z) + mix(.010, -.006, smooth(.85, .91, z)))  # clear of the coat below, tucked under the plates above
    sk = raised(torso(out(W), out(F), out(B), C, (-180, 180), (lambda q: hem + .012 * np.sin(q * 7), .955)), folds(5, 13, .016))
    yield Part('mailskirt', sk, 26, 3, 'mail', skirt_skin, rim=(0, 0, .005, 0), density=.75, lining=.006)
    sl = limb(SHOULDER + V(-.03, 0, .03), ELBOW, (0, -1, 0), [.080, .072, .060, .056], [.085, .074, .062, .056], [.070, .062, .055, .052], t=(0, 1.05))
    yield Part('sleeve', sl, 8, 4, 'mail', blend('upper_arm.L', 'forearm.L', SHOULDER, ELBOW, .86, 1.04), rim=(0,) * 4, mirror=True, density=.5)

def skirt_skin(P):
    """Hanging cloth follows the hips at the top and four swinging bones below."""
    x, y, z = P.T; t = smooth(.97, .80, z); q = np.arctan2(x, -(y + .015)); s = smooth(-.35, .35, np.sin(q)); f = smooth(-.45, .45, np.cos(q))
    l = .45 * t * s; r = .45 * t * (1 - s); k = t - l - r  # the legs push it, the swinging bones carry the rest
    return {'hips': 1 - t, 'thigh.L': l, 'thigh.R': r, 'skirt.F': k * f, 'skirt.B': k * (1 - f)}

# ---------------------------------------------------------------- arms

def pauldron(scale=1.0, flange=.030, border=.011):
    c = [V(.078, .01, 1.385), V(.130, .01, 1.378), V(.176, .01, 1.352), V(.208, .01, 1.312), V(.236, .011, 1.255), V(.262, .012, 1.190)]
    q = [V(.118, .0, 1.480), V(.186, .0, 1.492), V(.254, .0, 1.468), V(.309, .0, 1.402), V(.337, .004, 1.318), V(.349, .008, 1.236)]
    q = [a + (b - a) * scale for a, b in zip(c, q)]; ry = np.array([.094, .124, .138, .130, .108, .088]) * scale
    cap = sweep(c, q, ry, (-118, 118), (lambda u: .02 + .10 * (2 * u - 1) ** 2, lambda u: .53 - .05 * (2 * u - 1) ** 2), p=.92)
    cap = raised(cap, lambda u, v: flange * smooth(.20, 0, v) * smooth(.98, .60, np.abs(2 * u - 1)) + .013 * bump(u - .5, .055) * smooth(1, .75, v) * smooth(.1, .3, v))
    def fan(p, u, v, P, e, m):
        H = 0
        for a in (.20, .32, .68, .80): H = H + .0034 * bump(u - .5 - (a - .5) * (.55 + .6 * v), .013) * smooth(.12, .3, v) * smooth(.97, .8, v)
        return H + groove(e - .020, .002, .0018)
    skin = CAP
    yield plate('pauldron', cap, 12, 7, skin, fan, border=border, mirror=True, density=1.15, rivet=([.10, .90], [.72, .72]))
    for i, (a, b) in enumerate(((.46, .67), (.61, .81), (.76, .97))):
        k = 1 - .035 * i - .03
        f = sweep(c, [x + (y - x) * k for x, y in zip(c, q)], ry * k, (-112, 112), (a, b), p=.95)
        f = raised(f, lambda u, v: .010 * bump(u - .5, .05) + .003 * v)
        yield plate(f'pauldronlame{i}', f, 10, 2, both('clavicle.L', 'upper_arm.L', (.5, .72, .9)[i]), None, border=(.007, None, .0008),
                    mirror=True, rivet=([.09, .91], [.4, .4]))

def arm():
    out = V(.35, 1, .1)
    f = limb(SHOULDER, ELBOW, (.9, 0, .4), [.070, .066, .058], [.066, .062, .056], [.070, .066, .058], t=(.50, .88), keel=.004)
    yield plate('rerebrace', f, 10, 2, 'upper_arm.L', lambda p, u, v, P, e, m: groove(np.abs(v - .5) * p.Lv - .014, .002), rim=(0, 0, .005, .005), mirror=True)
    A, D = ELBOW + V(-.036, 0, .076), ELBOW + V(.030, -.026, -.072)
    f = limb(A, D, out, [.054, .066, .088, .066, .052], [.050, .052, .054, .050, .048], [.056, .064, .070, .062, .054], th=(-128, 128), keel=curve([0, .5, 1], [.002, .016, .002]), kw=.3)
    yield plate('couter', f, 10, 6, ELBOWS, lambda p, u, v, P, e, m: .0022 * (bump(v - .22, .02) + bump(v - .78, .02)) - .0022 * (bump(v - .17, .015) + bump(v - .83, .015)),
                border=(.007, None), mirror=True, rivet=([.12, .88], [.5, .5]))
    n = unit(V(.86, -.42, .20)); g = unit(np.cross(n, V(0, 0, 1))); h = np.cross(n, g); c = ELBOW + n * .070 + V(.004, 0, 0)
    yield fan('elbowfan', c, n, g, h, .072, ELBOWS)
    f = limb(ELBOW, WRIST, (.7, -.7, 0), [.060, .064, .060, .052, .045], [.056, .060, .056, .048, .042], [.058, .062, .058, .050, .043], t=(.13, .90), keel=.004)
    def vam(p, u, v, P, e, m): return groove(np.abs(u - .5) * p.Lu - .030, .002) + .002 * bump(v - .9, .03)
    yield plate('vambrace', f, 10, 3, 'forearm.L', vam, rim=(0, 0, .005, .005), mirror=True, rivet=([.25, .25, .75, .75], [.2, .8, .2, .8]))

def fan(name, c, n, g, h, r, skin):
    """A heart-shaped wing guarding a joint, dished, with radiating ribs."""
    def f(u, v):
        q = u * 2 * np.pi; R = r * (1 - .16 * np.cos(q)) * (1 + .10 * np.abs(np.sin(q))) * (1 - v)
        return c + g * (np.cos(q) * R)[..., None] + h * (np.sin(q) * R * 1.12)[..., None] + n * (.018 * np.cos(np.pi * .5 * (1 - v)) - .012 * (1 - v) ** 3)[..., None]
    def d(p, u, v, P, e, m):
        return .0032 * np.abs(np.sin(u * 2 * np.pi * 4)) ** 3 * smooth(.75, .5, v) * smooth(.14, .3, v) + trim(m, e, .007, None) + rivets(m, P, [f(np.array(0.), np.array(1.))], .011, .006)
    return Part(name, f, 10, [0, .55, 1], 'steel', skin, rim=(0, 0, .005, 0), detail=d, mirror=True, density=.9)

HAND = 1.15  # hands are drawn a little large so they read from a hilltop
def hand_frame():
    d = unit(WRIST - ELBOW); n = V(1, 0, 0); n = unit(n - d * (n @ d)); g = np.cross(d, n); g = g if g[1] < 0 else -g
    return np.stack([n, g, d], 1) * HAND, WRIST
GRIP = V(-.032, 0, .080)  # where a handle passes through the closed fist, in the hand's frame
def grip_point(): M, o = hand_frame(); return o + M @ GRIP
def _on_fist(t, R=.0365): M, o = hand_frame(); return o + M @ (GRIP + V(np.cos(np.radians(t)) * R, 0, np.sin(np.radians(t)) * R))
KNUCKLE, FINGER = _on_fist(12), _on_fist(92)  # where the fingers bend
def finger_skin(P):
    """The row a point is on, from how far round the fist it is."""
    M, o = hand_frame(); q = (P - o) @ np.linalg.inv(M).T - GRIP; t = (np.degrees(np.arctan2(q[:, 2], q[:, 0])) + 60) % 360 - 60; a = smooth(8, 30, t); b = smooth(78, 108, t)
    return {'hand.L': 1 - a, 'fingers.L': a * (1 - b), 'tips.L': a * b}

def gauntlet():
    M, o = hand_frame(); put = lambda f: place(f, M, o)
    cu = tube([V(.004, 0, -.105), V(.002, 0, -.060), V(0, 0, -.018), V(0, 0, .016)], [V(.060, .062), V(.047, .050), V(.037, .043), V(.036, .046)], up=(0, 1, 0))
    def cuffd(p, u, v, P, e, m):
        return .003 * np.abs(np.sin(u * np.pi * 7)) ** 6 * smooth(.62, .4, v) * smooth(.05, .16, v) + trim(m, e, .008, None) * (v < .5) + .002 * bump(v - .72, .03)
    yield Part('cuff', put(cu), 10, 3, 'steel', 'hand.L', rim=(0, 0, .005, 0), detail=cuffd, mirror=True, density=1.1, lining=.006)
    def back(u, v):
        q = np.radians(mix(-108, 108, u)); w = curve([0, .5, 1], [.044, .050, .051])(v); z = mix(-.004, .100, v)
        return np.stack([.004 + (.027 + .006 * np.sin(np.pi * v) + .004 * smooth(.75, 1, v)) * spow(np.cos(q), .8), w * spow(np.sin(q), .9), z], -1)
    def knuckle(p, u, v, P, e, m):
        H = lames(v, 4, .0028) * smooth(.80, .74, v); q = np.abs(((u - .16) / .68 * 4) % 1 - .5) * (u > .16) * (u < .84) + .5 * ((u <= .16) | (u >= .84))
        return H + .0065 * bump(v - .90, .055) * bump(q, .26)
    yield Part('handback', put(back), 7, 4, 'steel', 'hand.L', rim=(.004, .004, 0, .004), detail=knuckle, mirror=True, density=1.3)
    palm = tube([V(-.004, 0, -.02), V(-.006, 0, .03), V(-.006, 0, .088)], [V(.030, .038), V(.024, .043), V(.020, .044)], up=(0, 1, 0))
    yield Part('palm', put(palm), 6, 1, 'leather', 'hand.L', rim=(0,) * 4, mirror=True, density=.6, look={'tone': (.03, .020, .014)})
    H = GRIP
    for i, (y, s, r) in enumerate(((.036, 0, .0150), (.0125, .004, .0158), (-.0115, .002, .0152), (-.0345, -.004, .0138))):
        ts = np.radians([8, 45, 90, 135, 180, 222]); R = .0335
        pts = [V(H[0] + np.cos(t) * R * (1.12 if k == 0 else 1), y * (1 - .05 * k), H[2] + s + .004 + np.sin(t) * (R + .003)) for k, t in enumerate(ts)]
        f = tube(pts, [r * 1.10, r * 1.08, r, r * .95, r * .9, r * .72], up=(0, 1, 0))
        def fd(p, u, v, P, e, m):
            top = smooth(-.35, .15, -np.sin(u * 2 * np.pi)); m['hide'] = 1 - top
            return top * lames(v, 6, .0026) - .0015 * (1 - top)
        yield Part(f'finger{i}', put(f), 6, 5, 'steel', finger_skin, rim=(0, 0, 0, 0), detail=fd, mirror=True, density=.95)
    f = tube([V(.004, .040, .012), V(-.012, .056, .040), V(-.038, .056, .066), V(-.060, .040, .086), V(-.066, .022, .098)], [.0175, .0180, .0165, .0150, .0100], up=(0, 0, 1))
    yield Part('thumb', put(f), 6, 4, 'steel', 'hand.L', rim=(0,) * 4, detail=lambda p, u, v, P, e, m: lames(v, 5, .0026), mirror=True)

# ---------------------------------------------------------------- legs

def leg():
    f = limb(HIP + V(.01, 0, 0), KNEE, (0, -1, 0), [.100, .092, .072, .062], [.100, .092, .072, .060], [.092, .084, .070, .060], t=(-.18, 1.05))
    yield Part('thigh', f, 8, 3, 'wool', blend('thigh.L', 'shin.L', HIP, KNEE, .88, 1.05), rim=(0,) * 4, mirror=True, density=.2, detail=lambda p, u, v, P, e, m: .006 * np.sin(v * 26 + 3 * np.sin(u * 6.28)))
    f = limb(HIP + V(.01, 0, 0), KNEE, (.25, -1, 0), [.112, .106, .092, .076], [.10, .09, .08, .07], [.106, .100, .088, .074], t=(.28, .93), th=(-128, 128), keel=.006)
    yield plate('cuisse', f, 9, 4, 'thigh.L', lambda p, u, v, P, e, m: .003 * bump(v - .80, .02) + groove((v - .84) * p.Lv, .002), border=(.008, None), mirror=True, density=.6)
    A, D = V(.129, .004, .560), V(.146, .024, .385)
    f = limb(A, D, (.16, -1, 0), [.076, .080, .101, .080, .068], [.06] * 5, [.072, .076, .084, .074, .066], th=(-124, 124), keel=curve([0, .5, 1], [.003, .017, .004]), kw=.3)
    def po(p, u, v, P, e, m):
        s = np.abs(v - .5); return .0024 * bump(s - .27, .018) - .003 * bump(s - .315, .014) + .0024 * bump(s - .39, .018)
    yield plate('poleyn', f, 10, 7, KNEES, po, border=(.008, None), mirror=True, rivet=([.13, .87], [.5, .5]))
    n = unit(V(.94, -.30, .05)); g = unit(np.cross(n, V(0, 0, 1))); h = np.cross(n, g)
    yield fan('kneefan', V(.138, .010, .475) + n * .084, n, g, h, .078, KNEES)
    f = limb(KNEE, ANKLE, (.22, -1, 0), [.074, .075, .071, .064, .061, .072], [.066, .088, .092, .074, .058, .068], [.070, .080, .078, .065, .056, .068], t=(.13, .99), keel=.007, kw=.15)
    def gr(p, u, v, P, e, m):
        q = np.abs(np.abs(u - .5) * 2 - .5) * p.Lu / 2; return groove(q, .002, .002) + .0026 * bump(v - .07, .012) + groove((v - .1) * p.Lv, .002)
    yield plate('greave', f, 10, 6, 'shin.L', gr, rim=(0, 0, .005, .005), mirror=True, rivet=([.255, .255, .745, .745], [.25, .75, .25, .75]))
    d = unit(V(.055, -.165, 0)); s = V(-d[1], d[0], 0); O = V(.180, .055, 0)
    w = curve([-.060, -.050, -.02, .04, .115, .165, .200, .222], [.001, .032, .044, .046, .056, .050, .032, .001]); h = curve([-.060, -.045, .0, .045, .10, .15, .20, .222], [.030, .095, .118, .108, .074, .054, .036, .001])
    def foot(u, v):
        x = mix(-.060, .222, v); q = np.pi * u
        return O + d * x[..., None] + s * (w(x) * spow(np.cos(q), .75))[..., None] + V(0, 0, 1) * (h(x) * (spow(np.sin(q), .62) + .14 * bump(q - np.pi / 2, .25) * (x > .02)))[..., None]
    def sab(p, u, v, P, e, m): return lames(np.clip((v - .32) / .60, 0, 1), 6, .0060) * (v > .32) * (v < .92) + trim(m, np.minimum(u, 1 - u) * p.Lu, .008, None)
    yield Part('sabaton', foot, 8, [0, .06, .2, .38, .52, .66, .82, 1], 'steel', 'foot.L', rim=(0,) * 4, detail=sab, mirror=True)

# ---------------------------------------------------------------- neck

def gorget():
    f = torso(curve([1.385, 1.43, 1.505], [.158, .118, .100]), curve([1.385, 1.43, 1.505], [.140, .124, .128]), curve([1.385, 1.43, 1.505], [.135, .115, .098]), lambda z: -.020 - .15 * (z - 1.385), (-180, 180), (1.392, 1.508))
    yield plate('gorget', f, 16, 4, blend('chest', 'neck', (0, 0, 1.39), (0, 0, 1.50)), lambda p, u, v, P, e, m: lames(1 - v, 3, .004), rim=(0, 0, .005, .005))
