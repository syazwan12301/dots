"""The halberdier: a wide war hat over a dark hood, riveted coat of plates, pale shoulders, ragged mantle, long pole."""
import numpy as np
from kit import *
from armour import *
from shieldbearer import torn, TORN, coat, tabard, scarf, legs_solid, ragged, hem, sign, breeze, larger, STAND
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
    from motion import join
    p = lambda b, d: {**b, **d}; tau = 2 * np.pi; S = READY
    def breathe(t, T=3.6):
        a = np.sin(tau * t / T); b = np.sin(tau * t / T - .8)
        return {'chest': (-1.4 * a, 0, 0), 'move:hips': (.003 * a, 0, .0035 * a), 'clavicle.L': (0, -1.4 * a, 0), 'clavicle.R': (0, 1.4 * a, 0), 'weapon': (0, 0, .008 * b, .7 * b, .9 * b, 0)}
    look = p(S, {'head': (5, 0, -26), 'neck': (3, 0, -8), 'move:hips': (-.014, 0, -.048)}); left = p(S, {'head': (6, 0, 16), 'move:hips': (.012, .003, -.045), 'weapon': (-.205, -.310, 1.195, -11.5, -9.5, 55)})
    idle = R.clip('idle', 3.6, [(0, S), (1.0, look), (1.7, look), (2.7, left)], True, breathe)
    air = p(S, {'hips': (12, 0, 24), 'move:hips': (0, .44, .48), 'spine': (8, 0, -4), 'chest': (10, 0, -8), 'head': (-12, 0, -8), 'at:foot.L': (.15, .02, .70), 'foot.L': (-24, 0, 8), 'at:foot.R': (-.16, .74, .58), 'foot.R': (48, 0, -14), 'weapon': (-.30, .14, 1.78, 8, -40, 0)})
    touch = p(S, {'hips': (12, 0, 14), 'move:hips': (0, -.01, -.08), 'weapon': (-.275, -.335, 1.215, 8, -28, 0)})
    sunk = p(S, {'hips': (22, 0, 12), 'move:hips': (0, -.03, -.225), 'spine': (10, 0, -4), 'chest': (13, 0, -6), 'head': (-14, 0, -4), 'weapon': (-.270, -.390, 1.040, 14, -34, 0)})
    arrive = R.clip('arrive', .7, [(0, air), (.30, touch, 'in'), (.40, sunk, 'out'), (.70, S)])
    # Drops the point and sets the pole against a charge, back foot braced.
    lift = p(S, {'move:hips': (0, .015, -.03), 'weapon': (-.235, -.260, 1.290, -15, -6, 55)})
    low = p(S, {'hips': (14, 0, -30), 'move:hips': (0, -.045, -.165), 'spine': (8, 0, -4), 'chest': (9, 0, -6), 'neck': (0, 0, 10), 'head': (-10, 0, 22), 'at:foot.L': (.16, -.20, .085), 'foot.L': (0, 0, 6), 'at:foot.R': (-.20, .27, .085), 'foot.R': (0, 0, -36),
                'weapon': (-.215, -.310, 1.060, -3.5, -11, 55), 'slide:hand.L': (-.35,), 'elbow.R': (-1, .4, -.2), 'elbow.L': (1, .4, -.4)})
    brace = R.clip('brace', .4, [(0, S), (.12, lift, 'out'), (.28, low, 'in'), (.40, p(low, {'move:hips': (0, -.040, -.172)}), 'out')])
    # A chop from overhead with the whole length of the pole.
    wind = p(S, {'hips': (-6, 0, 22), 'move:hips': (0, .06, -.03), 'spine': (-6, 0, 6), 'chest': (-10, 0, 8), 'head': (6, 0, -20), 'weapon': (-.200, .020, 1.700, -38, -8, 0), 'slide:hand.L': (-.31,), 'elbow.R': (-1, 0, .1), 'elbow.L': (1, -.4, 0)})
    hit = p(S, {'hips': (20, 0, 4), 'move:hips': (0, -.10, -.14), 'spine': (13, 0, -2), 'chest': (16, 0, -4), 'head': (-14, 0, 0), 'weapon': (-.120, -.490, 1.080, 84, -4, 0), 'slide:hand.L': (-.33,), 'elbow.R': (-1, .3, -.4), 'elbow.L': (1, .5, -.4)})
    past = p(hit, {'hips': (22, 0, 2), 'move:hips': (0, -.105, -.16), 'weapon': (-.115, -.480, .960, 100, -4, 0)})
    strike = R.clip('strike', .6, [(0, S), (.17, wind, 'out'), (.30, hit, 'in'), (.37, past, 'out'), (.60, S)])
    up = p(S, {'hips': (-3, 0, 8), 'move:hips': (0, 0, -.018), 'chest': (-8, 0, -4), 'spine': (-4, 0, -2), 'head': (-10, 0, -4), 'weapon': (-.235, -.180, 1.720, -9, -11, 55), 'slide:hand.L': (-.40,), 'elbow.R': (-1, 0, 0), 'elbow.L': (1, -.1, -.3)})
    down = p(up, {'move:hips': (0, 0, -.065), 'chest': (0, 0, -4), 'spine': (2, 0, -2), 'weapon': (-.245, -.240, 1.500, -11, -15, 55)})
    cheer = R.clip('cheer', 1.8, [(0, up), (.38, down), (.9, up), (1.28, down)], True, lambda t: breathe(t, 1.8))
    return join({'idle': (idle, True), 'arrive': (arrive, False), 'brace': (brace, False), 'strike': (strike, False), 'cheer': (cheer, True)})
