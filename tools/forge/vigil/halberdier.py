"""The halberdier: a wide war hat over a dark hood, riveted coat of plates, pale shoulders, ragged mantle, long pole."""
import numpy as np
from kit import *
from armour import *
from shieldbearer import torn, TORN, coat, tabard, scarf, legs_solid, ragged, hem, sign, breeze, larger, STAND, HANDS
import cloth, stature

deg = np.degrees
POLE = V(-1.1, 0, .84)

def hat():
    """A war hat: a ridged bowl and a brim that hides the eyes. From above it is a pale disc."""
    c = V(0, -.045, 1.654)
    prof = curve([0, .06, .30, .42, .50, .62, .80, .92, 1], [V(.212, -.052), V(.206, -.044), V(.150, .002), V(.128, .018), V(.122, .040), V(.116, .082), V(.086, .138), V(.044, .148), V(0, .156)])
    def f(u, v):
        q = np.radians(mix(-180, 180, u)); p = prof(v); r, z = p[..., 0], p[..., 1]; s, k = np.sin(q), np.cos(q); out = smooth(.42, 0, v)
        long = 1.10 + .10 * smooth(.2, 1, np.abs(k)); x = r * s * (1 - .02 * out); y = -r * k * long
        crest = .022 * np.exp(-(x / .018) ** 2) * smooth(.42, .56, v)
        return c + np.stack([x, y * (1 + crest * 2), z + crest - .014 * out * (k ** 2) + .012 * out * s ** 2], -1)
    def d(p, u, v, P, e, m):
        q = np.abs(u - .5) * 360; band = smooth(.055, .045, np.abs(v - .475)); m['bronze'] = band
        H = .0024 * band + .003 * bump(e - .012, .006) * (v < .2); n = np.arange(12) / 12 + 1 / 24
        for a in (45, 135): H = H + .0024 * bump((q - a) / 60, .07) * smooth(.52, .6, v) * smooth(.98, .85, v)
        return H + rivets(m, P, along(p, n, np.full(12, .475)), .0058, .0034, 'steel')
    yield plate('hat', f, 24, [0, .06, .30, .42, .50, .62, .80, .92, 1], 'head', d, rim=(0, 0, .006, 0), density=1.15, look={'mud': 0, 'rust': .45})
    # A steel half mask up to the eyes, and a hood of dark wool round the rest.
    m = torso(curve([1.40, 1.46, 1.53, 1.63], [.150, .118, .112, .116]), curve([1.40, 1.46, 1.53, 1.63], [.150, .148, .172, .166]), lambda z: .1 + 0 * z, lambda z: -.045 + 0 * z, (-100, 100),
              (lambda q: 1.392 + .055 * smooth(20, 100, np.abs(deg(q))), lambda q: 1.600 + .012 * smooth(10, 60, np.abs(deg(q)))), keel=curve([1.40, 1.50, 1.56, 1.61], [.012, .034, .046, .026]), kw=.30)
    def md(p, u, v, P, e, mm):
        q = np.abs(u - .5) * 200; H = groove(P[..., 2] - 1.475 - .02 * smooth(20, 90, q), .003, .003) + .003 * bump(P[..., 2] - 1.482 - .02 * smooth(20, 90, q), .005); mm['dark'] = 0 * u
        for k in range(4):
            slot = smooth(.0042, .0025, np.abs(P[..., 2] - 1.512 - .017 * k)) * smooth(14, 17, q) * smooth(44, 40, q); mm['dark'] = np.maximum(mm['dark'], slot); H = H - .006 * slot
        return H
    yield plate('mask', larger(m, k=1.06), 14, 6, blend('chest', 'head', (0, 0, 1.40), (0, 0, 1.52)), md, border=(.008, None), density=1.2, look={'mud': 0, 'dirt': .10})
    h = torso(curve([1.40, 1.48, 1.58, 1.68], [.150, .120, .120, .110]), curve([1.40, 1.48, 1.58, 1.68], [.130, .118, .120, .110]), curve([1.40, 1.48, 1.58, 1.68], [.150, .125, .128, .110]), lambda z: -.035 + 0 * z, (-180, 180), (1.39, 1.67))
    def hd(p, u, v, P, e, m): m['dark'] = smooth(1.590, 1.615, P[..., 2]) * smooth(.30, .22, np.abs(u - .5)); return .010 * (fbm(P * V(1, 1, 2.2), 22, 3, 5) - .5)
    yield Part('hood', h, 14, 4, 'wool', blend('chest', 'head', (0, 0, 1.40), (0, 0, 1.52)), rim=(0,) * 4, detail=hd, density=.6, look={'mud': 0, 'tone': (.020, .020, .023)})

def coat_of_plates():
    """Steel strips riveted inside dark leather: rows of bright rivet heads over a soft shape."""
    grow = lambda f, d: (lambda z: f(z) + d)
    top = curve([0, 18, 40, 62, 80, 100, 125, 150, 180], [1.420, 1.434, 1.462, 1.425, 1.300, 1.31, 1.425, 1.462, 1.450])
    body = torso(grow(W, .006), grow(F, .002), grow(B, .004), C, (-180, 180), (.985, lambda q: top(np.abs(deg(q)))), keel=curve([1, 1.2, 1.45], [.004, .010, .002]), kw=.3)
    def d(p, u, v, P, e, m):
        z = P[..., 2]; row = (z - .985) / .058; f = row % 1; n = 40; x = (u * n + .5 * (np.floor(row) % 2)) % 1
        near = np.hypot((x - .5) * p.Lu / n, (f - .80) * .058); head = np.sqrt(np.clip(1 - (near / .0062) ** 2, 0, 1)); m['steel'] = (head > 0) * 1.0
        return .0055 * smooth(0, .9, f) * smooth(1, .97, f) + .0042 * head + trim(m, e, .010, None)
    def skin(P): z = P[:, 2]; a, b = smooth(1.00, 1.10, z), smooth(1.12, 1.24, z); return {'hips': 1 - a, 'spine': a * (1 - b), 'chest': a * b}
    yield Part('plates', body, 24, 9, 'leather', skin, rim=(0, 0, .006, .006), detail=d, density=.95, look={'tone': (.034, .024, .019), 'mud': .8})

def mantle():
    """A ragged collar of wool over the shoulders, longer behind."""
    h, w = 40, 110; v, u = np.meshgrid(np.linspace(0, 1, h), np.linspace(0, 1, w), indexing='ij'); q = np.radians(mix(22, 338, u)); back = smooth(60, 180, deg(np.minimum(q, 2 * np.pi - q)))
    r = mix(.140, .300 - .03 * back, v ** .7) + .016 * v * np.sin(u * 47) + .010 * v * np.sin(u * 83 + 1); drop = mix(.17, .56, back)
    side = np.abs(np.sin(q)); grid = np.stack([np.sin(q) * r * (1 + .18 * v), -np.cos(q) * r - .01, 1.462 - v * drop * (1 - .15 * side) + .03 * side * np.sin(np.pi * v)], -1)
    P1, f1 = cloth.solid(torso(wide(W, .012), wide(F, .012), wide(B, .012), C, (-180, 180), (.95, 1.45)), 36, 16); hit = [(P1, f1)]
    for s in (1, -1):
        P, f = cloth.solid(sweep([V(.078, .01, 1.385), V(.176, .01, 1.352), V(.262, .012, 1.190)], [V(.118, 0, 1.455), V(.235, 0, 1.440), V(.330, .008, 1.236)], [.100, .130, .095], (-125, 125))); hit.append((P * V(s, 1, 1), f if s > 0 else f[:, ::-1]))
    G = cloth.drape('mantle', grid, np.where(v < .03, 1.0, 0), hit, frames=50, soften=(1, 1.6), bend=1.0, mass=.45)[::-1]; form, cut = sheet(G), ragged(31, 15, .30)
    def skin(P):
        x = np.abs(P[:, 0]); a = .55 * smooth(.14, .30, x) * smooth(1.10, 1.30, P[:, 2]); t = smooth(1.30, 1.05, P[:, 2]) * smooth(0, .12, P[:, 1]) * (1 - a); L = P[:, 0] > 0
        return {'chest': 1 - a - t, 'upper_arm.L': a * L, 'upper_arm.R': a * ~L, 'cape.1': t}
    yield Part('mantle', torn(form, cut, .34), 30, TORN + [.45, .65, .82, 1], 'wool', skin, rim=(.004,) * 4, detail=lambda p, u, v, P, e, m: hem(p, u, v, P, e, m) + sign(p, P * np.where(P[..., 1:2] > .05, 1, 9), V(0, 0, 1.225), .088, m, .013),
               density=.80, lining=.005, look={'mud': .4, 'apart': 1, 'tone': (.030, .032, .038)}, flip=False)

def halberd(length=1.67, up=.85):
    """Pole through the leading hand at the origin; the head is a third larger than life."""
    o = POLE; t = lambda *k: o + V(*k); lo = up - length
    yield Part('pole', tube([t(0, 0, lo), t(0, 0, lo * .3), t(0, 0, up - .10)], [.0165, .0175, .0165], up=(0, 1, 0)), 6, 4, 'wood', 'weapon', rim=(0,) * 4, density=.55, look={'mud': 0, 'tone': (.046, .034, .025)},
               detail=lambda p, u, v, P, e, m: (.004 * wrapped(m, P[..., 2] - o[2], ((-.10, .09), (-.47, -.28)))))
    # The head: one flat steel plate cut as axe, beak and socket, thin at the edges.
    ys = curve([0, .12, .3, .5, .7, .88, 1], [-.205, -.228, -.236, -.236, -.232, -.222, -.196]); z0 = up - .10
    def axe(u, v):
        y = mix(ys(v), -.012, u); k = 1 - u; z = mix(.02, .20, v) + k * (2 * v - 1) * .072 + .018 * k; return y, z
    def f(sgn):
        def g(u, v): y, z = axe(u, v); return o + np.stack([sgn * (.0085 * smooth(0, .35, u) + .0008), y, z0 + z], -1)
        return g
    def ad(p, u, v, P, e, m): m['pale'] = smooth(.30, .22, u) * .9; return -.002 * smooth(.24, .30, u) * smooth(.36, .30, u) - .0025 * smooth(.030, .026, np.hypot(P[..., 1] - o[1] + .075, P[..., 2] - o[2] - z0 - .125) - 0) * (1 - smooth(.017, .014, np.hypot(P[..., 1] - o[1] + .083, P[..., 2] - o[2] - z0 - .130)))
    for s in (1, -1): yield Part('axe' + 'lr'[s < 0], f(s), [0, .16, .5, 1], [0, .15, .5, .85, 1], 'steel', 'weapon', rim=(.001, 0, .010, .010), detail=ad, density=1.0 if s > 0 else .8, flip=s < 0, look={'mud': 0, 'rust': .5})
    beak = tube([t(0, .010, z0 + .115), t(0, .070, z0 + .118), t(0, .130, z0 + .100), t(0, .168, z0 + .060)], [V(.012, .040), V(.010, .030), V(.007, .018), .0008 * V(1, 1)], up=(0, 0, 1))
    yield Part('beak', beak, 4, 3, 'steel', 'weapon', rim=(0,) * 4, look={'mud': 0})
    yield Part('socket', tube([t(0, 0, z0 - .16), t(0, 0, z0 - .02), t(0, 0, z0 + .10), t(0, 0, z0 + .215)], [.0195, .0225, .0235, .0205], up=(0, 1, 0)), 6, 3, 'steel', 'weapon', rim=(0,) * 4, look={'mud': 0},
               detail=lambda p, u, v, P, e, m: .003 * (bump(v - .37, .03) + bump(v - .93, .03) + bump(v - .06, .03)))
    spike = curve([0, .10, .22, .30, 1], [.013, .018, .022, .020, .0004])
    yield Part('spike', tube([t(0, 0, z0 + .20), t(0, 0, z0 + .36), t(0, 0, z0 + .53)], spike, up=(0, 1, 0)), 4, [0, .22, .6, 1], 'steel', 'weapon', rim=(0,) * 4, look={'mud': 0})
    # A strip of dark cloth tied below the head, for the wind.
    def rag(u, v): return t(0, 0, z0 - .10) + np.stack([.030 + .012 * np.sin(v * 9) + .02 * v, .020 + .10 * (1 - v) * 0 + .05 * np.sin(v * 5) * (1 - v) + (u - .5) * .062 * (1 - .4 * (1 - v)), -(1 - v) * .30 + .012 * np.sin(u * 5)], -1)
    yield Part('rag', rag, 2, 5, 'wool', lambda P: {'weapon': smooth(POLE[2] + up - .30, POLE[2] + up - .20, P[:, 2]), 'rag': 1 - smooth(POLE[2] + up - .30, POLE[2] + up - .20, P[:, 2])}, rim=(.003,) * 4, density=.6, lining=.004, look={'mud': 0, 'tone': (.030, .033, .042)}, flip=False, detail=hem)

def wrapped(m, z, spans):
    """Leather wound round the pole where the hands go."""
    w = 0
    for a, b in spans: w = w + smooth(a - .002, a, z) * smooth(b + .002, b, z)
    m['hide'] = w; return w * (.7 + .5 * np.abs(np.sin(z * 210)))

def parts():
    out = []
    small = {'pauldron': .98}
    for g in (hat(), coat_of_plates(), belt(1.045), mail(.80), coat(), tabard(), mantle(), pauldron(small['pauldron'], flange=.006), arm(), gauntlet(), leg(), halberd()): out += list(g)
    return stature.apply([p for p in out if p.name != 'tabardback'])

# ---------------------------------------------------------------- performance

def rig():
    from motion import Rig
    return Rig(extra={'cape.1': ('chest', V(0, .14, 1.42), V(0, .20, 1.10)), 'weapon': ('root', POLE, POLE + V(0, 0, .9)), 'rag': ('weapon', POLE + V(.03, .02, .65), POLE + V(.05, .02, .35))},
               holds={'hand.R': ('weapon', 0, 1), 'hand.L': ('weapon', -.43, 1)}, grips={'weapon': (POLE, V(0, 0, 1))},
               swing={'skirt.F': (1.9, .32, None), 'skirt.B': (1.7, .30, None), 'cape.1': (1.6, .32, breeze(.016)), 'rag': (1.5, .20, breeze(.10))})

READY = {k: v for k, v in STAND.items() if k != 'shield'} | {
    'hips': (3, 0, 14), 'move:hips': (0, .0, -.045), 'spine': (3, 0, -4), 'chest': (5, 0, -6), 'neck': (3, 0, -2), 'head': (6, 0, -4), 'at:foot.L': (.165, -.120, .085), 'foot.L': (0, 0, 14), 'at:foot.R': (-.185, .130, .085), 'foot.R': (0, 0, -20),
    'weapon': (-.215, -.310, 1.205, -13, -10.5, 55), 'slide:hand.L': (-.36,), 'elbow.R': (-1, .35, -.35), 'elbow.L': (.9, .5, -.7)}

def clips(R):
    from motion import held, join, shake
    p = lambda b, d: {**b, **d}; tau = 2 * np.pi; S = HANDS | READY
    def breathe(t, T=3.6):
        a = np.sin(tau * t / T); b = np.sin(tau * t / T - .8)
        return {'chest': (-1.4 * a, 0, 0), 'move:hips': (.003 * a, 0, .0035 * a), 'clavicle.L': (0, -1.4 * a, 0), 'clavicle.R': (0, 1.4 * a, 0), 'weapon': (0, 0, .008 * b, .7 * b, .9 * b, 0)}
    look = p(S, {'head': (5, 0, -26), 'neck': (3, 0, -8), 'move:hips': (-.014, 0, -.048)}); left = p(S, {'head': (6, 0, 16), 'move:hips': (.012, .003, -.045), 'weapon': (-.205, -.310, 1.195, -11.5, -9.5, 55)})
    idle = R.clip('idle', 3.6, [(0, S), (1.0, look), (1.7, look), (2.7, left)], True, breathe)
    # The pole is turned about its middle, 23 cm above the leading hand.
    def pole(x, y, z, to, edge=(0, -1, 0)): c = V(x, y, z) - .23 * unit(V(*to)); return held(*c, to, edge)
    wide = {'at:foot.L': (.235, -.190, .085), 'foot.L': (0, 0, 16), 'at:foot.R': (-.255, .170, .085), 'foot.R': (0, 0, -32)}

    # Comes down with the pole behind his head, and folds to the ground round it like a spring.
    air = p(S, {'hips': (-4, 0, 26), 'move:hips': (0, .40, .60), 'spine': (-8, 0, 4), 'chest': (-14, 0, 6), 'head': (4, 0, -20), 'at:foot.L': (.15, .16, .92), 'foot.L': (10, 0, 8), 'at:foot.R': (-.17, .80, .74), 'foot.R': (60, 0, -14),
                'weapon': held(-.22, .24, 2.02, (-.10, .62, .78), (0, -.78, .62)), 'elbow.R': (-1, .1, .2), 'elbow.L': (1, -.2, .2), 'slide:hand.L': (-.24,)})
    hang = p(air, {'move:hips': (0, .27, .55), 'hips': (4, 0, 24), 'weapon': held(-.22, .14, 2.02, (-.12, .45, .88), (0, -.88, .45))})
    touch = p(S, {'hips': (18, 0, 16), 'move:hips': (0, -.02, -.09), 'spine': (10, 0, -2), 'chest': (10, 0, -4), 'head': (-10, 0, -4), 'weapon': held(-.20, -.44, 1.26, (-.25, -.30, .92), (.1, -1, 0))})
    sunk = p(S, {'hips': (34, 0, 26), 'move:hips': (0, -.05, -.38), 'spine': (12, 0, 4), 'chest': (12, 0, 6), 'neck': (-6, 0, 0), 'head': (-26, 0, -22), 'at:foot.R': (-.230, .270, .10), 'foot.R': (30, 0, -26),
                 'weapon': held(-.24, -.40, .82, (-.74, .10, .66), (-.6, -.5, -.6)), 'elbow.R': (-1, .3, .1)})
    arrive = R.clip('arrive', .7, [(0, air), (.13, hang, 'out'), (.30, touch, 'in'), (.37, sunk, 'out'), (.46, p(sunk, {'move:hips': (0, -.045, -.365), 'head': (-28, 0, -26)})), (.70, S)])

    # Drops the point and sets the pole against a charge, back foot braced.
    lift = p(S, {'move:hips': (0, .015, -.03), 'weapon': (-.235, -.260, 1.290, -15, -6, 55)})
    low = p(S, {'hips': (14, 0, -30), 'move:hips': (0, -.045, -.165), 'spine': (8, 0, -4), 'chest': (9, 0, -6), 'neck': (0, 0, 10), 'head': (-10, 0, 22), 'at:foot.L': (.16, -.20, .085), 'foot.L': (0, 0, 6), 'at:foot.R': (-.20, .27, .085), 'foot.R': (0, 0, -36),
                'weapon': (-.215, -.310, 1.060, -3.5, -11, 55), 'slide:hand.L': (-.35,), 'elbow.R': (-1, .4, -.2), 'elbow.L': (1, .4, -.4)})
    brace = R.clip('brace', .4, [(0, S), (.12, lift, 'out'), (.26, low, 'in'), (.40, p(low, {'move:hips': (0, -.040, -.178)}), 'out')])

    # A chop from far behind his back, with a step and the whole length of the pole.
    wind = p(S, {'hips': (-12, 0, 30), 'move:hips': (0, .11, -.05), 'spine': (-10, 0, 8), 'chest': (-16, 0, 12), 'neck': (6, 0, -8), 'head': (10, 0, -32), 'clavicle.R': (0, 14, 0), 'clavicle.L': (0, -14, 0), 'at:foot.L': (.165, -.120, .110), 'foot.L': (-14, 0, 10),
                 'weapon': held(-.16, .16, 1.80, (-.12, .82, .56), (0, -.56, .82)), 'slide:hand.L': (-.20,), 'elbow.R': (-1, 0, .1), 'elbow.L': (1, -.4, 0)})
    hit = p(S, {'hips': (26, 0, -4), 'move:hips': (0, -.19, -.22), 'spine': (15, 0, -4), 'chest': (18, 0, -6), 'head': (-20, 0, 6), 'at:foot.L': (.165, -.340, .085), 'at:foot.R': (-.200, .190, .12), 'foot.R': (34, 0, -18),
                'weapon': held(-.10, -.56, 1.02, (.03, -1, -.12), (0, .12, -1)), 'slide:hand.L': (-.33,), 'elbow.R': (-1, .3, -.4), 'elbow.L': (1, .5, -.4)})
    past = p(hit, {'hips': (31, 0, -8), 'move:hips': (0, -.20, -.265), 'chest': (22, 0, -8), 'weapon': held(-.06, -.52, .84, (.10, -.93, -.36), (0, .36, -.93))})
    strike = R.clip('strike', .6, [(0, S), (.13, wind, 'out'), (.19, p(wind, {'move:hips': (0, .12, -.065)})), (.30, hit, 'snap'), (.35, past, 'out'), (.42, p(past, {'move:hips': (0, -.195, -.255)})), (.60, S)])

    # The second blow comes from below: the blade skims the stones and rips upwards.
    coil = p(S, {'hips': (14, 0, -26), 'move:hips': (-.03, .08, -.20), 'spine': (8, 0, -10), 'chest': (10, 0, -26), 'neck': (0, 0, 14), 'head': (-10, 0, 42), 'weapon': held(-.28, .02, 1.12, (-.34, .46, -.82), (0, -.78, -.62)), 'slide:hand.R': (.10,), 'elbow.L': (.6, -.8, -.4)})
    reap = p(S, {'hips': (12, 0, 18), 'move:hips': (0, -.17, -.20), 'spine': (4, 0, 6), 'chest': (4, 0, 16), 'head': (-12, 0, -20), 'at:foot.L': (.165, -.330, .085), 'at:foot.R': (-.200, .180, .11), 'foot.R': (28, 0, -18),
                 'weapon': held(-.05, -.06, 1.12, (.05, -.78, -.62), (0, -.60, .80)), 'slide:hand.R': (.26,), 'slide:hand.L': (-.12,)})
    risen = p(reap, {'hips': (-8, 0, 34), 'move:hips': (.02, -.18, -.06), 'spine': (-10, 0, 8), 'chest': (-16, 0, 26), 'neck': (-4, 0, -10), 'head': (-18, 0, -34), 'clavicle.R': (0, 16, 0), 'weapon': held(.10, -.32, 1.24, (.36, .10, .93), (.3, 1, 0)), 'slide:hand.R': (.36,), 'slide:hand.L': (-.04,), 'elbow.R': (-1, -.4, .3)})
    past_ = p(coil, {'hips': (8, 0, -8), 'move:hips': (-.02, .05, -.12), 'chest': (4, 0, -12), 'weapon': held(-.10, -.40, 1.20, (-.14, .80, .58), (-1, -.3, .3)), 'slide:hand.R': (.05,)})
    strike2 = R.clip('strike2', .8, [(0, S), (.09, past_), (.16, p(past_, {'weapon': held(-.16, -.28, 1.16, (-.12, .86, -.45), (-.8, .2, .5)), 'hips': (12, 0, -20)})), (.23, coil, 'out'), (.28, p(coil, {'move:hips': (-.03, .09, -.22)})), (.40, reap, 'snap'), (.47, risen, 'out'), (.57, p(risen, {'move:hips': (.02, -.17, -.07)})), (.80, S)])

    # The pole goes once round over his head and its foot strikes the stone as he shouts.
    dip = p(S, {'hips': (14, 0, 20), 'move:hips': (0, .02, -.17), 'spine': (8, 0, 0), 'chest': (10, 0, 6), 'head': (4, 0, -6), 'weapon': held(-.26, -.32, 1.02, (-.40, -.30, .87), (-.3, -1, 0))})
    turn = lambda a, up=.14: p(S, wide | {'hips': (-4, 0, 14 - (a - 225) * .06), 'move:hips': (0, -.02, .00), 'spine': (-6, 0, 0), 'chest': (-8, 0, 6 - (a - 225) * .06), 'head': (-10, 0, -8), 'clavicle.R': (0, 22, 0), 'free.L': (1,), 'open.L': (.6,), 'at:hand.L': (.62, -.12, 1.30), 'elbow.L': (.6, .6, -.8), 'elbow.R': (-1, .1, -.3),
                                  'weapon': pole(-.16, -.06, 1.88, (np.cos(np.radians(a)), np.sin(np.radians(a)), up), (-np.sin(np.radians(a)), np.cos(np.radians(a)), 0)), 'slide:hand.R': (.23,)})
    shout = p(S, wide | {'hips': (-9, 0, 4), 'move:hips': (0, -.09, -.08), 'spine': (-12, 0, 0), 'chest': (-21, 0, -4), 'neck': (-10, 0, 0), 'head': (-26, 0, 0), 'clavicle.L': (0, -12, 0), 'clavicle.R': (0, 8, 0),
                         'weapon': held(-.54, -.20, .815, (-.10, -.02, 1), (-1, -.6, 0)), 'slide:hand.R': (.46,), 'elbow.R': (-1, .4, -.3), 'free.L': (1,), 'open.L': (1,), 'at:hand.L': (.68, .16, 1.10), 'hand.L': (0, 0, 0), 'elbow.L': (.5, .8, -.6)})
    spent = p(shout, {'hips': (2, 0, 4), 'move:hips': (0, -.11, -.13), 'spine': (-2, 0, 0), 'chest': (-8, 0, -4), 'neck': (-4, 0, 0), 'head': (-20, 0, 0), 'at:hand.L': (.64, .08, 1.02), 'open.L': (.7,)})
    roar = R.clip('roar', 1.6, [(0, S), (.09, dip, 'out'), (.15, turn(225, .5)), (.20, turn(315)), (.25, turn(405)), (.30, turn(495)), (.34, turn(545, .7)), (.40, shout, 'in'), (.62, p(shout, {'move:hips': (0, -.10, -.09)})), (1.1, spent), (1.6, S)], False, shake(.40, 1.1))

    # Winds down to the ground and drives the point at the sky, all on one line from the back foot to the blade.
    wound = p(S, {'hips': (26, 0, 28), 'move:hips': (0, .03, -.32), 'spine': (12, 0, 8), 'chest': (14, 0, 12), 'neck': (6, 0, 0), 'head': (10, 0, -10), 'weapon': held(-.26, -.10, .80, (-.52, -.12, .84), (-1, -.6, 0)), 'slide:hand.R': (.22,), 'slide:hand.L': (-.18,)})
    skyward = p(S, {'hips': (4, 0, -26), 'move:hips': (-.02, -.15, -.13), 'spine': (-10, 0, -6), 'chest': (-18, 6, -18), 'neck': (-8, 0, 0), 'head': (-28, 0, 18), 'clavicle.R': (0, 28, 0), 'at:foot.L': (.200, -.360, .085), 'at:foot.R': (-.240, .330, .15), 'foot.R': (44, 0, -16),
                    'weapon': held(-.40, -.16, 1.62, (-.12, -.26, .96), (-1, -.5, 0)), 'slide:hand.R': (.26,), 'elbow.R': (-1, .1, .2), 'free.L': (1,), 'open.L': (1,), 'at:hand.L': (.68, .24, 1.02), 'elbow.L': (.5, .9, -.3)})
    cast = R.clip('cast', 1.1, [(0, S), (.24, wound, 'out'), (.30, p(wound, {'move:hips': (0, .04, -.345)})), (.40, skyward, 'snap'), (.48, p(skyward, {'move:hips': (0, -.14, .00), 'chest': (-18, 0, -18)}), 'out'), (.74, skyward), (1.1, S)], False, shake(.40, .70, 1.3))

    knocked = p(S, {'hips': (-14, 0, 38), 'move:hips': (.02, .13, -.07), 'spine': (-10, 0, 8), 'chest': (-16, 0, 12), 'neck': (-8, 0, 0), 'head': (-20, 0, -30), 'weapon': held(-.26, -.14, 1.26, (-.30, .06, .95), (-1, -.6, 0)), 'slide:hand.L': (-.26,), 'elbow.L': (1, .1, -.3)})
    reel = p(S, {'hips': (16, 0, 10), 'move:hips': (0, .05, -.15), 'spine': (10, 0, -4), 'chest': (13, 0, -6), 'head': (12, 0, 0), 'weapon': held(-.24, -.34, 1.06, (-.24, -.10, .96), (-1, -.6, 0))})
    flinch = R.clip('flinch', .5, [(0, S), (.075, knocked, 'out'), (.25, reel), (.50, S)])

    # Levers at the stone with the pole's foot; then the weight comes over him and he holds it off with the pole across his hands.
    caught = {'at:foot.L': (.275, -.230, .085), 'foot.L': (0, 0, 14), 'at:foot.R': (-.270, .270, .10), 'foot.R': (34, 0, -30), 'knee.L': (.5, -1, 0), 'knee.R': (-.6, -1, 0)}
    look_ = p(S, caught | {'hips': (24, 0, 18), 'move:hips': (0, .05, -.17), 'spine': (14, 0, 0), 'chest': (16, 0, 0), 'neck': (12, 0, 0), 'head': (24, 0, 0), 'weapon': held(-.24, -.36, .98, (-.30, .05, .95), (-1, -.6, 0))})
    pull = p(S, caught | {'hips': (0, -14, 24), 'move:hips': (-.08, .04, -.13), 'spine': (-6, -8, 8), 'chest': (-8, -8, 12), 'head': (6, -6, -20), 'weapon': held(-.30, -.28, 1.00, (-.42, .08, .90), (-1, -.6, 0)), 'slide:hand.R': (.24,), 'slide:hand.L': (-.10,)})
    crushed = p(S, caught | {'hips': (16, 4, 12), 'move:hips': (0, -.06, -.34), 'spine': (10, 0, -4), 'chest': (8, 0, -6), 'head': (4, 0, 0), 'weapon': pole(.04, -.26, 1.38, (-.70, -.06, .70), (-.3, -1, -.5)), 'slide:hand.R': (.54,), 'slide:hand.L': (-.10,), 'elbow.R': (-1, .3, -.8), 'elbow.L': (1, .3, -.8)})
    statue = p(crushed, {'hips': (-2, 6, 10), 'move:hips': (.02, -.17, -.27), 'spine': (-13, 3, -6), 'chest': (-22, 4, -8), 'neck': (-8, 0, 0), 'head': (-26, 10, 8), 'clavicle.R': (0, 22, 0), 'clavicle.L': (0, -18, 0), 'weapon': pole(-.02, -.18, 1.74, (-.80, -.10, .55), (-.3, -1, -.5)), 'elbow.R': (-1, .3, -.5), 'elbow.L': (1, .3, -.5)})
    petrify = R.clip('petrify', .9, [(0, S), (.14, look_, 'out'), (.34, pull), (.52, crushed, 'in'), (.78, statue, 'out'), (.90, statue)], False, shake(.14, .68, 1.2))

    # Heaves it off, throws himself open, and hangs on the grounded pole for breath.
    strain = p(crushed, {'move:hips': (0, -.09, -.33), 'head': (-10, 0, 4), 'weapon': pole(-.02, -.26, 1.50, (-.80, -.10, .55), (-.3, -1, -.5))})
    burst = p(S, wide | {'hips': (-6, 0, -4), 'move:hips': (0, -.12, -.08), 'spine': (-10, 0, 0), 'chest': (-18, 0, -4), 'neck': (-4, 0, 0), 'head': (-16, 0, 0), 'weapon': pole(-.62, -.06, 1.46, (-.34, .04, .94), (-1, -.4, 0)), 'slide:hand.R': (.23,), 'free.L': (1,), 'open.L': (1,), 'at:hand.L': (.72, -.06, 1.42), 'elbow.R': (-.6, .8, -.6), 'elbow.L': (.6, .7, -.6)})
    pant = p(S, {'hips': (28, 0, 12), 'move:hips': (0, .02, -.20), 'spine': (14, 0, 0), 'chest': (16, 0, -4), 'neck': (8, 0, 0), 'head': (16, 0, 0), 'weapon': held(-.26, -.46, .815, (-.05, .03, 1), (-1, -.6, 0)), 'slide:hand.R': (.26,), 'slide:hand.L': (.04,)})
    wake = R.clip('wake', 1.0, [(0, statue), (.17, strain), (.25, burst, 'snap'), (.36, p(burst, {'move:hips': (0, -.135, -.10)}), 'out'), (.60, pant), (1.0, S)], False, shake(.0, .24, 1.0))

    # The blow spins him round; the pole leaves his hands, his legs go, and he comes down on his back.
    spun = p(S, {'hips': (-6, -6, 58), 'move:hips': (.03, .06, -.08), 'spine': (-6, 0, 14), 'chest': (-10, 0, 20), 'head': (-10, 0, 20), 'free.L': (1,), 'open.L': (.8,), 'at:hand.L': (.50, .42, 1.42), 'at:hand.R': (-.42, -.42, 1.40), 'weapon': held(-.44, -.30, 1.22, (-.20, .20, .96), (-1, -.6, 0)), 'slide:hand.R': (.10,), 'elbow.L': (.8, .4, -.4), 'at:foot.R': (-.12, .02, .100), 'foot.R': (20, 0, 20)})
    going = p(spun, {'hips': (-34, -4, 40), 'move:hips': (.05, .02, -.36), 'spine': (-6, 0, 6), 'chest': (-4, 0, 8), 'neck': (14, 0, 0), 'head': (22, 0, 0), 'free.R': (1,), 'open.R': (.9,), 'open.L': (1,), 'at:hand.L': (.56, -.16, 1.18), 'at:hand.R': (-.48, -.34, 1.16), 'weapon': pole(-.52, -.10, .92, (-.20, .62, .76), (-1, -.2, 0)),
                     'at:foot.L': (.26, -.42, .10), 'foot.L': (-14, 0, 24), 'at:foot.R': (.02, -.36, .12), 'foot.R': (-16, 0, 20), 'knee.L': (.5, -1, .6), 'knee.R': (-.2, -1, .6)})
    laid = p(going, {'hips': (-85, 0, 24), 'move:hips': (.10, -.10, -.775), 'spine': (-2, 0, 2), 'chest': (-3, 0, 4), 'neck': (4, 0, 6), 'head': (6, 10, 40), 'at:hand.L': (.56, .46, .10), 'at:hand.R': (-.66, .12, .10), 'hand.L': (0, 0, 0), 'hand.R': (0, 0, 0), 'elbow.L': (1, -.4, .1), 'elbow.R': (-.4, -1, .1),
                     'weapon': pole(-.46, .02, .035, (.12, .99, 0), (-1, .12, 0)), 'at:foot.L': (.40, -.56, .085), 'foot.L': (0, 0, 40), 'at:foot.R': (.10, -.94, .11), 'foot.R': (-70, 0, 0), 'knee.L': (.35, -.2, 1), 'knee.R': (-.3, 0, 1)})
    bump_ = p(laid, {'move:hips': (.10, -.10, -.745), 'spine': (-6, 0, 2), 'head': (-4, 6, 34), 'at:hand.L': (.55, .45, .22), 'at:hand.R': (-.65, .11, .20), 'at:foot.R': (.10, -.93, .17), 'weapon': pole(-.46, .02, .10, (.12, .99, -.05), (-1, .12, 0))})
    die = R.clip('die', 1.1, [(0, S), (.12, spun, 'out'), (.26, p(spun, {'move:hips': (.04, .08, -.13), 'hips': (-10, -8, 66)})), (.48, going), (.70, laid, 'in'), (.77, bump_, 'out'), (.86, laid, 'in'), (1.1, laid)])

    # Grounds the pole, twirls the blade to look at its edge, and knocks its foot on the stone.
    stood = lambda a, up=0, **k: p(S, {'hips': (-1, -3, 8), 'move:hips': (-.025, .005, -.030), 'chest': (0, 0, -14), 'neck': (-2, 0, 4), 'head': (-12, 0, -14), 'weapon': held(-.24, -.42, .815 + up, (-.02, .02, 1), (-np.sin(np.radians(a)), -np.cos(np.radians(a)), 0)), 'slide:hand.R': (.56,), 'slide:hand.L': (.32,), 'elbow.L': (.8, .3, -.9)} | k)
    fidget = R.clip('fidget', 2.6, [(0, S), (.35, stood(55)), (.50, stood(40), 'out'), (.62, stood(150)), (.72, stood(270)), (.84, stood(395), 'out'), (1.40, stood(400, head=(-18, 8, -10))), (1.55, stood(405, .07, head=(0, 0, 14))), (1.62, stood(405, 0, head=(2, 0, 16)), 'in'), (1.76, stood(405, .07, head=(0, 0, 18))), (1.83, stood(405, 0, head=(2, 0, 18)), 'in'), (2.1, stood(410, 0, head=(4, 0, 20))), (2.6, S)], False, breathe)

    up = p(S, {'hips': (-6, 0, 10), 'move:hips': (0, -.03, .015), 'spine': (-8, 0, -2), 'chest': (-13, 0, -4), 'neck': (-4, 0, 0), 'head': (-16, 0, -4), 'clavicle.R': (0, 18, 0), 'clavicle.L': (0, -12, 0), 'at:foot.R': (-.185, .130, .115), 'foot.R': (20, 0, -20),
               'weapon': held(-.16, -.20, 1.80, (-.08, .02, 1), (-1, -.5, 0)), 'slide:hand.L': (-.38,), 'elbow.R': (-1, 0, 0), 'elbow.L': (1, -.1, -.3)})
    down = p(S, {'hips': (14, 0, 14), 'move:hips': (0, .02, -.18), 'spine': (8, 0, -2), 'chest': (10, 0, -4), 'head': (-12, 0, -4), 'weapon': held(-.24, -.32, 1.22, (-.12, -.05, 1), (-1, -.5, 0)), 'slide:hand.L': (-.38,)})
    fist = p(up, {'chest': (-16, 0, -12), 'head': (-20, 0, 8), 'weapon': held(-.36, -.10, 1.42, (-.10, .02, 1), (-1, -.5, 0)), 'slide:hand.R': (.42,), 'free.L': (1,), 'at:hand.L': (.44, -.16, 1.86), 'clavicle.L': (0, -24, 0), 'elbow.L': (1, .1, -.2)})
    cheer = R.clip('cheer', 1.8, [(0, up), (.20, p(up, {'move:hips': (0, -.03, .005)})), (.44, down), (.54, down), (.72, fist, 'over'), (1.04, p(fist, {'move:hips': (0, -.03, .000)})), (1.32, down), (1.44, down), (1.64, up, 'over')], True, lambda t: breathe(t, 1.8))
    C = {'idle': idle, 'arrive': arrive, 'brace': brace, 'strike': strike, 'cheer': cheer, 'roar': roar, 'cast': cast, 'strike2': strike2, 'flinch': flinch, 'petrify': petrify, 'wake': wake, 'die': die, 'fidget': fidget}
    return join(R, {k: (M, k in ('idle', 'cheer')) for k, M in C.items()})
