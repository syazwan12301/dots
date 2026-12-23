"""The veteran: beaked helm, heavy shoulders, a long torn cloak thrown over the left side, greatsword on the right shoulder."""
import numpy as np
from kit import *
from armour import *
from shieldbearer import torn, big_folds, worn, TORN, tabard, sword, ragged, hem, sign, breeze, larger, legs_solid, STAND, SWORD
import cloth, stature

deg = np.degrees
BLADE = 1.16

def helm():
    """A bascinet drawn up to a point behind, a beak of a visor, and mail to the shoulders."""
    rim = curve([0, 60, 110, 180], [1.606, 1.600, 1.560, 1.520])
    def f(u, v):
        q = np.radians(mix(-180, 180, u)); a = v * np.pi / 2; r = np.cos(a) ** .80; z0 = rim(np.abs(deg(q))); s, c = np.sin(q), np.cos(q)
        z = z0 + (1.790 - z0) * np.sin(a) ** 1.12; x = .117 * spow(s, .94) * r; back = .070 * np.sin(a) ** 2.2
        ridge = .024 * np.exp(-(x / .014) ** 2) * smooth(.02, .3, v) * smooth(1, .9, v); d = np.where(c > 0, .166, .146) * c * r
        return np.stack([x, -.045 - d * (1 + ridge * 3) + back, z + ridge * .5], -1)
    def d(p, u, v, P, e, m):
        q = np.abs(u - .5) * 360; band = smooth(.032, .029, e); m['bronze'] = band; H = .0024 * band
        for a in (24, 48, 132, 156): H = H + .0050 * bump((q - a) * np.cos(v * np.pi / 2) / 5, .8) * smooth(.12, .22, v) * smooth(.85, .7, v)
        n = np.arange(14) / 14 + 1 / 28; dent = -.010 * np.clip(1 - np.linalg.norm(P - V(.075, -.12, 1.71), axis=-1) / .045, 0, 1) ** 2
        return H + dent + rivets(m, P, along(p, n, np.full(14, .055)), .005, .003, 'steel')
    yield plate('helm', larger(f, k=1.09), 20, [0, .07, .18, .32, .48, .64, .80, .91, 1], 'head', d, rim=(0, 0, .006, 0), density=1.3, look={'mud': 0, 'rust': .5})
    top = lambda q: 1.632 - .006 * smooth(40, 100, np.abs(deg(q))); low = lambda q: 1.462 + .045 * smooth(10, 100, np.abs(deg(q)))
    v = torso(curve([1.45, 1.53, 1.58, 1.64], [.100, .121, .127, .126]), curve([1.45, 1.53, 1.58, 1.64], [.135, .160, .172, .172]), lambda z: .1 + 0 * z, lambda z: -.045 + 0 * z, (-104, 104), (low, top),
              keel=curve([1.45, 1.500, 1.545, 1.595, 1.64], [.050, .128, .118, .044, .012]), kw=.50, p=.96)
    def vis(p, u, w, P, e, m):
        a = np.abs((u - .5) * 208); z = 1.50 + (P[..., 2] - 1.50) / 1.09; line = 1.605 - .012 * smooth(14, 60, a)
        slit = smooth(.0095, .0076, np.abs(z - line)) * smooth(7, 10, a) * smooth(60, 55, a); m['dark'] = slit; H = .0068 * bump(np.abs(z - line) - .0145, .0045) * smooth(4, 9, a) * smooth(70, 60, a) - .013 * slit
        for k in range(6):
            c = 15 + 6.2 * k; s = smooth(1.6, .9, np.abs(a - c)) * smooth(1.512 - .001 * k, 1.516, z) * smooth(1.566 - .002 * k, 1.553 - .002 * k, z); m['dark'] = np.maximum(m['dark'], s); H = H - .008 * s
        return H + groove(e - .012, .002, .0015)
    yield plate('visor', larger(v, k=1.09), 20, 8, 'head', vis, border=(.007, None), rim=(.010,) * 4, density=1.4, look={'mud': 0, 'dirt': .10, 'rust': .4})
    c = V(.1390, -.030, 1.602)
    def disc(u, v): q = u * 2 * np.pi; r = .027 * (1 - v); return c + np.stack([.014 * np.sqrt(np.clip(1 - (1 - v) ** 2, 0, 1)) + 0 * q, np.cos(q) * r, np.sin(q) * r], -1)
    def boss(p, u, v, P, e, m): m['bronze'] = 0 * u + 1; return .003 * np.abs(np.sin(u * np.pi * 5)) * (v < .6)
    yield Part('pivot', disc, 8, [0, .5, 1], 'steel', 'head', rim=(0, 0, .006, 0), detail=boss, mirror=True)
    a = torso(curve([1.36, 1.42, 1.50, 1.58], [.205, .160, .124, .120]), curve([1.36, 1.42, 1.50, 1.58], [.170, .160, .150, .150]), curve([1.36, 1.42, 1.50, 1.58], [.180, .165, .135, .130]), lambda z: -.030 + 0 * z, (-180, 180), (lambda q: 1.375 + .012 * np.cos(q * 8) - .02 * np.cos(q * 2), 1.57))
    yield Part('aventail', raised(a, folds(9, 11, .012)), 20, 4, 'mail', blend('chest', 'head', (0, 0, 1.38), (0, 0, 1.56)), rim=(0, 0, .005, 0), density=.9, look={'mud': 0})

def baldric():
    """The strap that carried the scabbard, from the right shoulder to the left hip."""
    mid = lambda q: 1.225 - .175 * np.sin(q); band = lambda s: (lambda q: mid(q) + s * .021)
    f = torso(wide(W, .015), wide(F, .017), wide(B, .012), C, (-180, 180), (band(-1), band(1)), keel=curve([1.0, 1.24, 1.45], [.006, .017, .004]), kw=.12)
    yield Part('baldric', f, 26, 1, 'leather', trunk_skin, rim=(0, 0, .005, .005), detail=lambda p, u, v, P, e, m: groove(e - .006, .0016, .0012) + rivets(m, P, along(p, np.arange(14) / 14, np.full(14, .5)), .006, .003), density=.8, look={'mud': .2})

def cloak():
    """Pinned at the throat, over the left shoulder and down the back to the calf; the hem is in ribbons."""
    h, w = 74, 92; v, u = np.meshgrid(np.linspace(0, 1, h), np.linspace(0, 1, w), indexing='ij'); q = np.radians(mix(24, 238, u))
    r = mix(.155, .50, v ** .62) + .050 * v ** .7 * np.sin(u * 24 + .5) + .022 * v * np.sin(u * 45 + 2); side = np.clip(np.sin(q), 0, 1)
    z = 1.475 - v * 1.27 + .085 * side * np.sin(np.pi * np.clip(v * 3.2, 0, 1)) ; z = np.where(v * 3.2 > 1, 1.475 - v * 1.27, z)
    grid = np.stack([np.sin(q) * (r + .10 * side * smooth(0, .25, v)), -np.cos(q) * r * .92, z], -1)
    P1, f1 = cloth.solid(torso(wide(W, .020), wide(F, .02), wide(B, .022), C, (-180, 180), (.72, 1.46)), 40, 20); hit = [(P1, f1)] + legs_solid()
    c = [V(.078, .01, 1.385), V(.176, .01, 1.352), V(.262, .012, 1.190)]; o = [V(.118, 0, 1.495), V(.285, 0, 1.490), V(.392, .008, 1.236)]
    P, f = cloth.solid(sweep(c, o, [.120, .180, .118], (-125, 125))); hit.append((P, f)); hit.append((P * V(-1, 1, 1), f[:, ::-1]))
    P, f = cloth.solid(limb(SHOULDER, WRIST, (0, -1, 0), [.09, .085, .08, .075], [.09, .085, .08, .075], [.09, .085, .08, .075])); hit.append((P, f))
    G = cloth.drape('cloak', grid, np.where(v < .025, 1.0, 0), hit, frames=65, soften=(1.6, 2.4), bend=1.5, mass=.5, gap=.008)[::-1]; form, cut = sheet(G), ragged(47, 15, .40)
    def skin(P):
        x, y, z = P.T; s = smooth(.10, .30, x); arm = .45 * s * smooth(1.18, 1.38, z); top = smooth(1.42, 1.24, z) * (1 - arm); a, b = smooth(1.15, .92, z), smooth(.74, .50, z); k = smooth(.95, .75, z)
        return {'chest': 1 - top - arm, 'upper_arm.L': arm, 'cloak.1': top * (1 - s) * (1 - a), 'cloak.2': top * (1 - s) * a * (1 - b), 'cloak.3': top * (1 - s) * a * b, 'drape.1': top * s * (1 - k), 'drape.2': top * s * k}
    side, low = big_folds(((.17, .090, .9), (.43, .095, 1), (.84, .080, .8)), .100), big_folds(((.645, .070, 1),), .085, top=.55)
    big = lambda u, v: side(u, v) + low(u, v)  # the middle fold opens below the ring
    def d(p, u, v, P, e, m): worn(p, u, v, m, big); return hem(p, u, v, P, e, m) + sign(p, P * np.where(P[..., 1:2] > .08, 1, 9), V(.075, 0, 1.10), .125, m, .017)
    yield Part('cloak', raised(torn(form, cut), lambda u, v: .020 * smooth(.45, .75, v) * smooth(1, .93, v) + big(u, v)), 40, TORN + [.36, .46, .56, .66, .76, .86, .94, 1], 'wool', skin, rim=(.004, .004, .005, .004), detail=d, density=.66, lining=.006, look={'mud': 1.5, 'apart': 1, 'tone': (.036, .032, .033)}, flip=False)
    c = V(-.045, -.195, 1.415); n = unit(V(-.2, -1, .35)); g = unit(np.cross(n, V(0, 0, 1))); k = np.cross(n, g)
    def clasp(u, v): q = u * 2 * np.pi; r = .034 * (1 - v); return c + g * (np.cos(q) * r)[..., None] + k * (np.sin(q) * r)[..., None] + n * (.010 * np.sqrt(np.clip(1 - (1 - v) ** 2, 0, 1)))[..., None]
    def cd(p, u, v, P, e, m): m['bronze'] = smooth(.55, .5, v); return .002 * m['bronze'] + .003 * bump(v - .30, .12)
    yield Part('clasp', clasp, 8, [0, .5, 1], 'steel', 'chest', rim=(0, 0, .006, 0), detail=cd, look={'mud': 0})

def lugs(z=.285):
    """Small hooks above the blunt part of the blade, to catch another."""
    o = SWORD
    line = curve([0, .25, .5, .75, 1], [V(0, -.092, z + .030), V(0, -.050, z + .004), V(0, 0, z), V(0, .050, z + .004), V(0, .092, z + .030)])
    yield Part('lugs', tube(lambda t: o + line(t), [.0008, .0105, .0105, .0105, .0008], up=(1, 0, 0)), 4, 4, 'steel', 'weapon', rim=(0,) * 4, look={'mud': 0})

def parts():
    out = []
    for g in (helm(), cuirass(), faulds(), belt(), baldric(), tassets(.70), mail(.665), tabard(), pauldron(1.24, flange=.026, border=.013), arm(), gauntlet(), leg(), cloak(),
              sword(BLADE, .060, .185, .32, rows=(0, .12, .3, .5, .7, .88, .96, 1)), lugs()): out += list(g)
    return stature.apply([p for p in out if p.name not in ('tabardback', 'sidetasset')])

# ---------------------------------------------------------------- performance

def rig():
    from motion import Rig
    return Rig(extra={'cloak.1': ('chest', V(0, .16, 1.40), V(0, .24, 1.05)), 'cloak.2': ('cloak.1', V(0, .24, 1.05), V(0, .31, .64)), 'cloak.3': ('cloak.2', V(0, .31, .64), V(0, .36, .20)),
                      'drape.1': ('chest', V(.27, .05, 1.33), V(.40, .08, .85)), 'drape.2': ('drape.1', V(.40, .08, .85), V(.42, .12, .25)), 'weapon': ('root', SWORD, SWORD + V(0, 0, .9))},
               holds={'hand.R': ('weapon', 0, 1), 'hand.L': ('weapon', -.215, 1)}, grips={'weapon': (SWORD, V(0, 0, 1))},
               swing={'skirt.F': (1.9, .32, None), 'skirt.B': (1.7, .30, None), 'cloak.1': (1.4, .36, breeze(.010)), 'cloak.2': (1.15, .30, breeze(.030)), 'cloak.3': (.95, .24, breeze(.075)),
                      'drape.1': (1.3, .34, breeze(.014)), 'drape.2': (1.0, .26, breeze(.045))})

REST = {k: v for k, v in STAND.items() if k != 'shield'} | {
    'hips': (1, 0, -10), 'move:hips': (-.015, .015, -.040), 'spine': (3, 0, -6), 'chest': (7, 0, -10), 'neck': (5, 0, 8), 'head': (8, 0, 14), 'at:foot.L': (.185, -.105, .085), 'foot.L': (0, 0, 20), 'at:foot.R': (-.195, .120, .085), 'foot.R': (0, 0, -26),
    'weapon': (-.225, -.350, 1.190, -46, -6, 0), 'slide:hand.L': (-.215,), 'elbow.R': (-1, .2, -.6), 'elbow.L': (.9, -.2, -.9)}

def clips(R):
    from motion import join
    p = lambda b, d: {**b, **d}; tau = 2 * np.pi; S = REST
    def breathe(t, T=4.0):
        a = np.sin(tau * t / T); b = np.sin(tau * t / T - .6)
        return {'chest': (-1.8 * a, 0, 0), 'move:hips': (.003 * a, 0, .004 * a), 'clavicle.L': (0, -1.8 * a, 0), 'clavicle.R': (0, 1.8 * a, 0), 'weapon': (0, 0, .009 * b, .5 * b, 0, 0)}
    look = p(S, {'head': (6, 0, -14), 'neck': (4, 0, -2), 'move:hips': (-.030, .015, -.044)}); left = p(S, {'head': (7, 0, 30), 'move:hips': (.006, .012, -.040)})
    idle = R.clip('idle', 4, [(0, S), (1.3, look), (2.0, look), (3.1, left)], True, breathe)
    air = p(S, {'hips': (10, 0, -24), 'move:hips': (0, .42, .50), 'spine': (6, 0, -4), 'chest': (6, 0, -10), 'head': (-12, 0, 20), 'at:foot.L': (.17, -.02, .72), 'foot.L': (-24, 0, 14), 'at:foot.R': (-.17, .74, .58), 'foot.R': (48, 0, -18), 'weapon': (-.23, .09, 1.90, -62, -6, 0)})
    touch = p(S, {'hips': (12, 0, -10), 'move:hips': (0, -.01, -.08), 'head': (-4, 0, 14), 'weapon': (-.22, -.36, 1.24, -38, -8, 0)})
    sunk = p(S, {'hips': (24, 0, -6), 'move:hips': (0, -.04, -.235), 'spine': (11, 0, -4), 'chest': (14, 0, -8), 'head': (-20, 0, 12), 'weapon': (-.20, -.44, .985, -30, -14, 0)})
    arrive = R.clip('arrive', .7, [(0, air), (.30, touch, 'in'), (.40, sunk, 'out'), (.70, S)])
    # Off the shoulder and across the body: a bar between the line and what is coming.
    lift = p(S, {'move:hips': (0, .02, -.03), 'weapon': (-.16, -.36, 1.28, -24, -14, 0)})
    bar = p(S, {'hips': (13, 0, 12), 'move:hips': (0, -.045, -.165), 'spine': (8, 0, 2), 'chest': (10, 0, 2), 'neck': (0, 0, -4), 'head': (-12, 0, -8), 'at:foot.L': (.205, -.165, .085), 'at:foot.R': (-.215, .205, .085),
                'weapon': (.060, -.385, .960, 0, -24, 0), 'elbow.R': (-1, .1, -.3), 'elbow.L': (1, .4, -.5)})
    brace = R.clip('brace', .4, [(0, S), (.12, lift, 'out'), (.28, bar, 'in'), (.40, p(bar, {'move:hips': (0, -.040, -.172)}), 'out')])
    wind = p(S, {'hips': (-6, 0, -20), 'move:hips': (0, .06, -.03), 'spine': (-6, 0, -6), 'chest': (-10, 0, -8), 'head': (4, 0, 24), 'weapon': (-.130, -.060, 1.735, -62, -10, 0), 'elbow.R': (-1, -.2, .1), 'elbow.L': (1, -.5, .1)})
    hit = p(S, {'hips': (22, 0, 6), 'move:hips': (0, -.10, -.145), 'spine': (14, 0, 6), 'chest': (17, 0, 6), 'neck': (-4, 0, -4), 'head': (-18, 0, -6), 'weapon': (-.030, -.560, 1.010, 84, 4, 0), 'elbow.R': (-1, .3, -.3), 'elbow.L': (1, .3, -.3)})
    past = p(hit, {'hips': (25, 0, 8), 'move:hips': (0, -.105, -.170), 'weapon': (-.020, -.530, .860, 106, 6, 0)})
    strike = R.clip('strike', .6, [(0, S), (.17, wind, 'out'), (.30, hit, 'in'), (.37, past, 'out'), (.60, S)])
    up = p(S, {'hips': (-3, 0, -6), 'move:hips': (0, .005, -.018), 'chest': (-8, 0, -6), 'spine': (-4, 0, -2), 'head': (-14, 0, 8), 'weapon': (-.150, -.230, 1.660, 2, -10, 0), 'elbow.R': (-1, 0, 0), 'elbow.L': (1, -.2, -.2)})
    down = p(up, {'move:hips': (0, .005, -.065), 'chest': (0, 0, -6), 'spine': (2, 0, -2), 'head': (-8, 0, 8), 'weapon': (-.160, -.300, 1.430, 8, -14, 0)})
    cheer = R.clip('cheer', 2.2, [(0, up), (.45, down), (1.1, up), (1.55, down)], True, lambda t: breathe(t, 2.2))
    return join({'idle': (idle, True), 'arrive': (arrive, False), 'brace': (brace, False), 'strike': (strike, False), 'cheer': (cheer, True)})
