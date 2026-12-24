"""The veteran: beaked helm, heavy shoulders, a long torn cloak thrown over the left side, greatsword on the right shoulder."""
import numpy as np
from kit import *
from armour import *
from shieldbearer import torn, big_folds, worn, TORN, tabard, sword, ragged, hem, sign, breeze, larger, legs_solid, STAND, SWORD, HANDS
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
    from motion import held, join, shake
    p = lambda b, d: {**b, **d}; tau = 2 * np.pi; S = HANDS | REST
    def breathe(t, T=4.0):
        a = np.sin(tau * t / T); b = np.sin(tau * t / T - .6)
        return {'chest': (-1.8 * a, 0, 0), 'move:hips': (.003 * a, 0, .004 * a), 'clavicle.L': (0, -1.8 * a, 0), 'clavicle.R': (0, 1.8 * a, 0), 'weapon': (0, 0, .009 * b, .5 * b, 0, 0)}
    look = p(S, {'head': (6, 0, -14), 'neck': (4, 0, -2), 'move:hips': (-.030, .015, -.044)}); left = p(S, {'head': (7, 0, 30), 'move:hips': (.006, .012, -.040)})
    idle = R.clip('idle', 4, [(0, S), (1.3, look), (2.0, look), (3.1, left)], True, breathe)
    wide = {'at:foot.L': (.245, -.180, .085), 'foot.L': (0, 0, 20), 'at:foot.R': (-.260, .160, .085), 'foot.R': (0, 0, -36)}
    # Point down, the sword stands in the ground with its pommel at his chin, and the fists hold it the other way up.
    planted = lambda x, y, lean=(0, .04), up=0: {'weapon': held(x, y, 1.160 + up, (*lean, -1), (1, 0, 0)), 'flip.L': (180,), 'flip.R': (180,), 'slide:hand.R': (-.03,), 'slide:hand.L': (-.15,), 'elbow.R': (-1, .2, -.4), 'elbow.L': (1, .2, -.4)}
    # Between shoulder and ground the blade swings down past his right side, in one hand; there is no room for it in front.
    across = {'weapon': held(-.36, -.42, 1.14, (-.04, .99, .04), (0, -.04, 1)), 'flip.L': (90,), 'flip.R': (90,), 'free.L': (1,), 'open.L': (.5,), 'at:hand.L': (.36, -.34, 1.04), 'elbow.R': (-1, .3, -.2)}

    # Falls out of the sky with the cloak above him, and catches himself on one hand.
    air = p(S, {'hips': (-6, 0, -30), 'move:hips': (0, .40, .60), 'spine': (-8, 0, -6), 'chest': (-14, 0, -10), 'head': (10, 0, 30), 'at:foot.L': (.16, .20, .92), 'foot.L': (14, 0, 10), 'at:foot.R': (-.18, .84, .76), 'foot.R': (62, 0, -16),
                'weapon': held(-.16, .16, 1.98, (-.10, .74, .66), (0, -.66, .74)), 'elbow.R': (-1, -.1, .2), 'elbow.L': (1, -.4, .2)})
    hang = p(air, {'move:hips': (0, .27, .55), 'hips': (4, 0, -28), 'weapon': held(-.16, .08, 1.98, (-.10, .60, .80), (0, -.80, .60))})
    touch = p(S, {'hips': (22, 0, -14), 'move:hips': (0, -.02, -.11), 'spine': (12, 0, -2), 'chest': (12, 0, -4), 'head': (-10, 0, 14), 'weapon': held(-.40, -.30, 1.30, (-.40, .10, .91), (0, -1, 0)), 'free.L': (.8,), 'open.L': (.7,), 'at:hand.L': (.30, -.46, .74)})
    sunk = p(S, {'hips': (46, 0, -10), 'move:hips': (0, .02, -.40), 'spine': (18, 0, 0), 'chest': (16, 0, -6), 'neck': (-10, 0, 6), 'head': (-34, 0, 10), 'at:foot.L': (.235, -.130, .085), 'at:foot.R': (-.235, .310, .10), 'foot.R': (40, 0, -26),
                 'weapon': held(-.52, .10, .84, (-.44, .46, .77), (-.6, -.5, -.3)), 'free.L': (1,), 'open.L': (.8,), 'at:hand.L': (.20, -.58, .13), 'hand.L': (-60, 0, 0), 'elbow.R': (-1, .5, .3), 'elbow.L': (1, .1, .1)})
    arrive = R.clip('arrive', .7, [(0, air), (.13, hang, 'out'), (.30, touch, 'in'), (.37, sunk, 'out'), (.47, p(sunk, {'move:hips': (0, .015, -.385), 'head': (-38, 0, 12)})), (.70, S)])

    # Off the shoulder and across the body: a bar between the line and what is coming.
    lift = p(S, {'move:hips': (0, .02, -.03), 'weapon': (-.16, -.36, 1.28, -24, -14, 0)})
    bar = p(S, {'hips': (13, 0, 12), 'move:hips': (0, -.045, -.165), 'spine': (8, 0, 2), 'chest': (10, 0, 2), 'neck': (0, 0, -4), 'head': (-12, 0, -8), 'at:foot.L': (.205, -.165, .085), 'at:foot.R': (-.215, .205, .085),
                'weapon': (.060, -.385, .960, 0, -24, 0), 'elbow.R': (-1, .1, -.3), 'elbow.L': (1, .4, -.5)})
    brace = R.clip('brace', .4, [(0, S), (.12, lift, 'out'), (.26, bar, 'in'), (.40, p(bar, {'move:hips': (0, -.040, -.178)}), 'out')])

    # Hauls it off his shoulder until his back bends, and lets the weight do the rest.
    wind = p(S, {'hips': (-14, 0, -30), 'move:hips': (0, .12, -.05), 'spine': (-12, 0, -8), 'chest': (-18, 0, -12), 'neck': (6, 0, 10), 'head': (12, 0, 34), 'clavicle.R': (0, 16, 0), 'clavicle.L': (0, -16, 0),
                 'weapon': held(-.08, .06, 1.80, (.10, .88, .20), (0, -.20, 1)), 'slide:hand.L': (-.14,), 'elbow.R': (-1, -.2, .1), 'elbow.L': (1, -.5, .1)})
    hit = p(S, {'hips': (30, 0, 10), 'move:hips': (0, -.18, -.24), 'spine': (17, 0, 6), 'chest': (20, 0, 8), 'neck': (-4, 0, -4), 'head': (-24, 0, -8), 'at:foot.L': (.190, -.330, .085), 'at:foot.R': (-.205, .190, .12), 'foot.R': (34, 0, -20),
                'weapon': held(-.02, -.60, 1.00, (.02, -1, -.16), (0, .16, -1)), 'elbow.R': (-1, .3, -.3), 'elbow.L': (1, .3, -.3)})
    past = p(hit, {'hips': (36, 0, 14), 'move:hips': (0, -.19, -.29), 'chest': (25, 0, 10), 'weapon': held(.02, -.56, .74, (.12, -.88, -.46), (0, .46, -.88))})
    strike = R.clip('strike', .6, [(0, S), (.14, wind, 'out'), (.20, p(wind, {'move:hips': (0, .13, -.065)})), (.30, hit, 'snap'), (.35, past, 'out'), (.43, p(past, {'move:hips': (0, -.185, -.28)})), (.60, S)])

    # The second blow mows: low behind him, round past his feet, and up over the other shoulder.
    drawn = p(S, {'hips': (14, 0, -44), 'move:hips': (-.04, .06, -.20), 'spine': (8, 0, -14), 'chest': (10, 0, -26), 'neck': (0, 0, 18), 'head': (-8, 0, 52), 'weapon': held(-.34, .00, 1.24, (-.40, .42, -.81), (.7, .7, .1)), 'elbow.R': (-1, .5, .1), 'elbow.L': (.7, -.8, -.3)})
    mow = p(S, {'hips': (18, 0, 16), 'move:hips': (0, -.12, -.25), 'spine': (10, 0, 8), 'chest': (12, 0, 14), 'head': (-14, 0, -18), 'at:foot.L': (.210, -.300, .085), 'at:foot.R': (-.215, .200, .12), 'foot.R': (34, 0, -10),
                'weapon': held(.00, -.38, 1.12, (.10, -.58, -.80), (1, .1, 0)), 'elbow.R': (-1, .2, -.2), 'elbow.L': (1, .4, -.2)})
    through = p(mow, {'hips': (0, 0, 44), 'move:hips': (.04, -.14, -.12), 'spine': (-4, 0, 14), 'chest': (-8, 0, 28), 'neck': (0, 0, -12), 'head': (-14, 0, -44), 'weapon': held(.22, -.26, 1.50, (.38, .28, .88), (.3, .8, .2)), 'elbow.R': (-.6, -.8, .2), 'elbow.L': (1, .4, -.2)})
    strike2 = R.clip('strike2', .8, [(0, S), (.20, drawn, 'out'), (.28, p(drawn, {'move:hips': (-.04, .07, -.225)})), (.40, mow, 'in'), (.49, through, 'out'), (.57, p(through, {'move:hips': (.04, -.13, -.13)})), (.80, S)])

    # Drags the sword through the dirt, heaves it up with a broken back, and roars at the sky.
    drag = p(S, {'hips': (24, 0, -26), 'move:hips': (0, .06, -.24), 'spine': (16, 0, -8), 'chest': (18, 0, -14), 'neck': (10, 0, 0), 'head': (16, 0, 10), 'weapon': held(-.36, -.04, 1.14, (-.34, .44, -.80), (.0, .8, .6)), 'elbow.R': (-1, .5, .1), 'elbow.L': (.7, -.6, -.4)})
    howl = p(S, wide | {'hips': (-10, 0, -4), 'move:hips': (0, -.10, -.08), 'spine': (-13, 0, 0), 'chest': (-23, 0, 0), 'neck': (-12, 0, 0), 'head': (-32, 0, 0), 'clavicle.R': (0, 24, 0), 'clavicle.L': (0, -24, 0), 'weapon': held(-.06, .16, 1.96, (.26, .58, .77), (-.9, .4, 0)), 'elbow.R': (-1, -.2, .2), 'elbow.L': (1, -.2, .2)})
    hoarse = p(howl, {'hips': (4, 0, -4), 'move:hips': (0, -.12, -.15), 'spine': (-2, 0, 0), 'chest': (-10, 0, 0), 'neck': (-4, 0, 0), 'head': (-24, 0, 0), 'weapon': held(-.06, .06, 1.90, (.24, .52, .82), (-.9, .4, 0))})
    roar = R.clip('roar', 1.6, [(0, S), (.18, drag, 'out'), (.26, p(drag, {'move:hips': (0, .07, -.27)})), (.40, howl, 'over'), (.66, p(howl, {'move:hips': (0, -.11, -.09)})), (1.1, hoarse), (1.6, S)], False, shake(.40, 1.1, 1.2))

    # Swings the sword over, stretches to his full height above it, and drives it into the stone on one knee.
    knee = {'at:foot.L': (.200, -.300, .085), 'foot.L': (0, 0, 14), 'at:foot.R': (-.190, .400, .15), 'foot.R': (66, 0, -8), 'knee.R': (-.25, -1, -.2)}
    above = p(S, {'hips': (-6, 0, -4), 'move:hips': (0, .00, .035), 'spine': (-10, 0, 0), 'chest': (-16, 0, 0), 'neck': (6, 0, 0), 'head': (10, 0, 0), 'clavicle.R': (0, 20, 0), 'clavicle.L': (0, -20, 0), 'at:foot.L': (.185, -.105, .125), 'foot.L': (22, 0, 20), 'at:foot.R': (-.195, .120, .125), 'foot.R': (22, 0, -26)} | planted(-.02, -.36, (0, .06), .50) | {'elbow.R': (-1, .1, .2), 'elbow.L': (1, .1, .2)})
    driven = p(S, knee | {'hips': (26, 0, -4), 'move:hips': (0, -.02, -.42), 'spine': (14, 0, 0), 'chest': (14, 0, 0), 'neck': (12, 0, 0), 'head': (24, 0, 0)} | planted(-.02, -.56))
    risen = p(driven, {'hips': (18, 0, -4), 'spine': (4, 0, 0), 'chest': (2, 0, 0), 'neck': (-2, 0, 0), 'head': (-12, 0, 0)})
    cast = R.clip('cast', 1.1, [(0, S), (.11, p(S, across | {'move:hips': (-.01, .02, -.10)})), (.25, above, 'out'), (.30, p(above, {'move:hips': (0, .01, .045)})), (.40, driven, 'snap'), (.50, driven), (.72, risen), (.90, p(S, across | {'hips': (8, 0, -8), 'move:hips': (0, .0, -.14)})), (1.1, S)], False, shake(.40, .62, 1.4))

    knocked = p(S, {'hips': (-14, 0, -36), 'move:hips': (-.02, .13, -.07), 'spine': (-10, 0, -8), 'chest': (-15, 0, -12), 'neck': (-8, 0, 0), 'head': (-20, 0, 32), 'weapon': held(-.30, -.16, 1.24, (-.20, .56, .80), (0, -.8, .56))})
    reel = p(S, {'hips': (20, 0, -8), 'move:hips': (0, .05, -.17), 'spine': (12, 0, -4), 'chest': (15, 0, -8), 'head': (16, 0, 6), 'weapon': held(-.20, -.38, 1.02, (-.08, .66, .75), (0, -.75, .66))})
    flinch = R.clip('flinch', .5, [(0, S), (.075, knocked, 'out'), (.27, reel), (.50, S)])

    # Drives the sword down to pull himself free by it. He sinks to one knee, one hand on the hilt, the other open to the sky.
    caught = {'at:foot.L': (.255, -.300, .085), 'foot.L': (0, 0, 18), 'at:foot.R': (-.215, .270, .15), 'foot.R': (52, 0, -20), 'knee.R': (-.5, -1, -.1)}
    look_ = p(S, caught | across | {'hips': (18, 0, -10), 'move:hips': (0, .04, -.17), 'spine': (12, 0, 0), 'chest': (14, 0, 0), 'neck': (12, 0, 0), 'head': (26, 0, 0)})
    haul = p(S, caught | planted(-.34, -.40) | {'hips': (16, -6, -8), 'move:hips': (-.03, -.09, -.16), 'spine': (14, 0, -4), 'chest': (16, 0, -6), 'neck': (8, 0, 0), 'head': (18, 0, 4)})
    statue = p(S, caught | planted(-.60, -.26, (-.03, .06)) | {'hips': (0, 7, 10), 'move:hips': (.05, -.16, -.30), 'spine': (-13, 6, 6), 'chest': (-21, 8, 10), 'neck': (-10, 4, 0), 'head': (-33, 10, 2), 'clavicle.L': (0, -26, 0), 'slide:hand.R': (.0,), 'free.L': (1,), 'open.L': (1,), 'at:hand.L': (.50, -.30, 1.84), 'hand.L': (-22, 0, 0), 'elbow.L': (1, .5, -.4), 'elbow.R': (-1, .5, -.3)})
    sink = p(statue, {'hips': (14, -6, 0), 'move:hips': (.00, -.15, -.32), 'spine': (2, 0, 0), 'chest': (8, 0, 4), 'neck': (0, 0, 0), 'head': (4, 0, 4), 'open.L': (.3,), 'at:hand.L': (.28, -.42, 1.12), 'hand.L': (0, 0, 0)})
    petrify = R.clip('petrify', .9, [(0, S), (.13, look_, 'out'), (.28, haul, 'in'), (.40, p(haul, {'move:hips': (-.04, -.07, -.10), 'head': (24, 0, 0)})), (.52, sink), (.70, p(statue, {'move:hips': (.04, -.17, -.31), 'spine': (-7, 4, 5), 'chest': (-12, 5, 9), 'neck': (-6, 2, 0), 'head': (-20, 6, 2), 'at:hand.L': (.46, -.34, 1.66)})), (.86, statue, 'out'), (.90, statue)], False, shake(.26, .72, 1.3))

    # Closes the hand on nothing, tears himself up by the hilt, and hangs over the sword before he shoulders it again.
    strain = p(sink, {'at:hand.L': (.34, -.34, 1.30), 'head': (-8, 0, 6), 'chest': (0, -4, 8)})
    burst = p(S, wide | planted(-.58, -.24, (-.03, .06)) | {'hips': (-4, 0, 6), 'move:hips': (0, -.12, -.09), 'spine': (-10, 0, 0), 'chest': (-20, 0, 6), 'neck': (-6, 0, 0), 'head': (-20, 0, 0), 'slide:hand.R': (.0,), 'free.L': (1,), 'open.L': (1,), 'at:hand.L': (.74, .02, 1.40), 'hand.L': (0, 0, 0), 'elbow.L': (.6, .7, -.6)})
    lean = p(S, planted(-.10, -.50) | {'hips': (30, 0, -6), 'move:hips': (0, .04, -.17), 'spine': (16, 0, 0), 'chest': (16, 0, -4), 'neck': (8, 0, 0), 'head': (20, 0, 0)})
    wake = R.clip('wake', 1.0, [(0, statue), (.17, strain), (.25, burst, 'snap'), (.36, p(burst, {'move:hips': (0, -.135, -.11)}), 'out'), (.58, lean), (.80, p(S, across | {'hips': (6, 0, -8), 'move:hips': (0, .01, -.10)})), (1.0, S)], False, shake(.0, .24, 1.0))

    # Plants the sword once more, goes down on both knees before it, rests his brow on the hilt, and lets go. The sword stays standing.
    kneel = {'at:foot.L': (.150, .400, .12), 'foot.L': (74, 0, 4), 'at:foot.R': (-.170, .420, .12), 'foot.R': (74, 0, -6), 'knee.L': (.2, -1, -.3), 'knee.R': (-.2, -1, -.3)}
    jolt = p(S, across | {k: knocked[k] for k in ('hips', 'move:hips', 'spine', 'chest', 'neck', 'head')} | {'weapon': held(-.36, -.30, 1.16, (-.06, .84, .54), (0, -.54, .84))})
    down_ = p(S, kneel | planted(-.04, -.46) | {'hips': (12, 0, -4), 'move:hips': (.02, .02, -.40), 'spine': (12, 0, 0), 'chest': (14, 0, 0), 'neck': (10, 0, 0), 'head': (10, 0, 0)})
    sag = p(down_, {'hips': (20, 4, -2), 'move:hips': (.03, -.07, -.43), 'spine': (16, 2, 0), 'chest': (18, 4, 0), 'neck': (14, 0, 0), 'head': (22, 6, 0)})
    laid = p(down_, {'weapon': held(-.06, -.47, 1.150, (.09, .04, -1), (1, 0, 0)), 'hips': (14, 74, 14), 'move:hips': (.14, .04, -.670), 'spine': (8, 10, 0), 'chest': (6, 9, 0), 'neck': (8, 8, 0), 'head': (14, 14, 0), 'free.L': (1,), 'free.R': (1,), 'open.L': (.8,), 'open.R': (.7,),
                     'at:hand.R': (.36, -.44, .12), 'at:hand.L': (.80, -.38, .10), 'elbow.R': (-.2, -.5, 1), 'elbow.L': (.4, .6, .1), 'at:foot.L': (-.42, .20, .10), 'foot.L': (30, 84, 20), 'at:foot.R': (-.52, .02, .16), 'foot.R': (30, 78, 0), 'knee.L': (-.2, -1, .5), 'knee.R': (-.2, -1, .6)})
    bump_ = p(laid, {'move:hips': (.14, .04, -.640), 'chest': (6, 2, 0), 'head': (10, 0, 0), 'at:hand.R': (.36, -.44, .19), 'weapon': held(-.06, -.47, 1.150, (.12, .05, -1), (1, 0, 0))})
    tip = p(sag, {'hips': (18, 40, 6), 'move:hips': (.09, .02, -.460), 'free.L': (.6,), 'free.R': (.4,), 'at:hand.R': (.20, -.46, .70), 'at:hand.L': (.60, -.42, .50), 'at:foot.L': (-.10, .32, .12), 'foot.L': (56, 40, 10), 'at:foot.R': (-.34, .24, .14), 'foot.R': (56, 38, 0), 'knee.L': (0, -1, .5)})
    die = R.clip('die', 1.1, [(0, S), (.10, jolt, 'out'), (.24, p(S, planted(-.04, -.46) | {'hips': (6, 0, -8), 'move:hips': (0, .04, -.20), 'at:foot.R': (-.18, .28, .12), 'foot.R': (40, 0, -16)}), 'in'), (.36, down_), (.50, sag), (.63, tip), (.70, laid, 'in'), (.77, bump_, 'out'), (.86, laid, 'in'), (1.1, laid)])

    # Lets the point down, leans on the pommel like the old man he is, breathes twice, shakes his head, and takes up the weight again.
    rest = p(S, planted(-.06, -.40) | {'hips': (10, 0, -4), 'move:hips': (0, .06, -.075), 'spine': (10, 0, 0), 'chest': (14, 0, -2), 'neck': (10, 0, 0), 'head': (20, 0, 4)})
    full = p(rest, {'spine': (4, 0, 0), 'chest': (4, 0, -2), 'neck': (4, 0, 0), 'head': (10, 0, 4), 'clavicle.L': (0, -8, 0), 'clavicle.R': (0, 8, 0), 'move:hips': (0, .06, -.055)})
    fidget = R.clip('fidget', 3.0, [(0, S), (.26, p(S, across)), (.55, rest, 'in'), (.90, full), (1.25, rest), (1.55, full), (1.72, p(rest, {'head': (22, 0, 26)})), (1.88, p(rest, {'head': (22, 0, -20)})), (2.04, p(rest, {'head': (20, 0, 14)})), (2.25, p(rest, {'hips': (16, 0, -6), 'move:hips': (0, .05, -.13)})), (2.52, p(S, across | {'move:hips': (0, .03, -.08)})), (3.0, S)])

    up = p(S, {'hips': (-6, 0, -8), 'move:hips': (0, -.03, .010), 'spine': (-8, 0, -2), 'chest': (-15, 0, -4), 'neck': (-6, 0, 0), 'head': (-22, 0, 8), 'clavicle.R': (0, 20, 0), 'clavicle.L': (0, -20, 0), 'at:foot.R': (-.195, .120, .115), 'foot.R': (18, 0, -26),
               'weapon': held(-.10, -.12, 1.84, (.06, .12, 1), (-1, .1, 0)), 'elbow.R': (-1, 0, 0), 'elbow.L': (1, -.2, -.1)})
    down = p(S, {'hips': (16, 0, -10), 'move:hips': (0, .03, -.19), 'spine': (9, 0, -2), 'chest': (12, 0, -6), 'head': (-14, 0, 8), 'weapon': held(-.16, -.36, 1.24, (-.04, .22, 1), (-1, .1, 0))})
    open_ = p(up, {'chest': (-18, 0, 10), 'head': (-24, 0, -8), 'weapon': held(-.38, -.10, 1.66, (-.14, .16, 1), (-1, .1, 0)), 'free.L': (1,), 'open.L': (1,), 'at:hand.L': (.50, -.16, 1.80), 'elbow.L': (1, .1, -.3)})
    cheer = R.clip('cheer', 2.2, [(0, up), (.26, p(up, {'move:hips': (0, -.03, .000)})), (.58, down), (.70, down), (.92, open_, 'over'), (1.30, p(open_, {'move:hips': (0, -.03, -.005)})), (1.64, down), (1.78, down), (2.0, up, 'over')], True, lambda t: breathe(t, 2.2))
    C = {'idle': idle, 'arrive': arrive, 'brace': brace, 'strike': strike, 'cheer': cheer, 'roar': roar, 'cast': cast, 'strike2': strike2, 'flinch': flinch, 'petrify': petrify, 'wake': wake, 'die': die, 'fidget': fidget}
    return join(R, {k: (M, k in ('idle', 'cheer')) for k, M in C.items()})
