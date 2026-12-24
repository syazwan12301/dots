"""Ravener: four legs, starved and fast. A long skull, quills swept back, and a furnace that shows between its ribs."""
import numpy as np
from sculpt import *

J = {  # in mid-stalk: no two feet in the same place, one shoulder higher
    'hips': (0, .205, .485), 'loin': (0, .095, .535), 'chest': (0, -.045, .535), 'neck': (0, -.130, .560), 'nape': (0, -.185, .610), 'head': (0, -.215, .615), 'jaw': (0, -.225, .580),
    'shoulder.L': (.088, -.105, .480), 'elbow.L': (.168, -.015, .345), 'wrist.L': (.190, -.175, .135), 'ball.L': (.200, -.235, .030),
    'shoulder.R': (-.088, -.085, .495), 'elbow.R': (-.172, .020, .360), 'wrist.R': (-.200, -.090, .125), 'ball.R': (-.212, -.140, .030),
    'hip.L': (.074, .190, .455), 'knee.L': (.165, .070, .310), 'hock.L': (.180, .270, .175), 'toe.L': (.190, .215, .030),
    'hip.R': (-.074, .195, .455), 'knee.R': (-.170, .100, .300), 'hock.R': (-.190, .320, .160), 'toe.R': (-.202, .270, .030),
}
J = {k: np.array(v, 'f8') for k, v in J.items()}
TAIL = [(0, .235, .500), (.015, .310, .525), (.060, .365, .580), (.110, .370, .660), (.125, .325, .735), (.100, .270, .780)]


def body(s):
    up = (0, 0, 1)
    s.sweep([(0, .245, .470), (0, .190, .485), (0, .095, .535)], [.040, .064, .040], 1.0, up, k=.02)
    s.sweep([(0, .110, .530), (0, .040, .505), (0, -.045, .485), (0, -.120, .500), (0, -.155, .530)], [.036, .064, .078, .068, .045], [1.0, 1.25, 1.45, 1.35, 1.1], up, k=.03)     # deep narrow chest
    s.sweep([(0, -.120, .545), (0, -.170, .585), (0, -.215, .610)], [.052, .043, .040], 1.1, up, k=.02)
    # ribs: every one can be counted
    for i in range(8):
        y = -.118 + i * .0265; d = .100 - abs(i - 2.5) * .006 - max(0, i - 4) * .010; w = .074 - abs(i - 3) * .004
        s.sweep([(.010, y + .004, .575), (w * .85, y + .014, .555), (w * 1.05, y + .012, .500), (w * .80, y - .004, .500 - d * .72), (w * .22, y - .020, .488 - d)],
                [.0055, .0085, .0085, .0075, .004], .9, [(0, 0, 1), (.7, 0, .7), (1, 0, 0), (.8, 0, -.6), (0, 0, -1)], k=.006, mirror=True, vary=.0015, rough=.0015, freq=50)
    # long back muscles, belly cords, neck
    s.muscle([(.016, .235, .515), (.022, .130, .558), (.024, .020, .580), (.022, -.085, .590), (.018, -.165, .625)], [.012, .021, .017, .022, .012], .7, up, fibres=4)
    s.muscle([(.012, .190, .435), (.020, .100, .478), (.022, .030, .420), (.016, -.060, .385)], [.012, .013, .013, .008], .7, (0, 0, -1), fibres=3)
    s.muscle([(.040, .165, .460), (.045, .095, .500), (.062, .030, .475)], [.014, .022, .010], .5, (1, 0, 0), fibres=4)
    for a, b, r in (((.052, -.105, .560), (.030, -.205, .625), .020), ((.050, -.120, .520), (.034, -.205, .600), .019), ((.028, -.140, .485), (.022, -.205, .578), .017)):
        s.muscle([a, (np.add(a, b) / 2 + (.010, 0, 0)), b], [.010, r, .010], .75, (1, 0, 0), fibres=4)
    s.sweep([(0, -.135, .475), (0, -.185, .540), (0, -.215, .575)], [.018, .016, .014], k=.008, rings=110, ring=.0022)      # windpipe


def limbs(s, sd):
    k = '.L' if sd > 0 else '.R'; g = lambda n: J[n + k]
    S, E, W, B = g('shoulder'), g('elbow'), g('wrist'), g('ball'); H, N, K, T = g('hip'), g('knee'), g('hock'), g('toe')
    m = lambda pts, r, fl, up, **a: s.muscle(pts, r, fl, up, mirror=False, **{'fibres': 5, 'depth': .0028, 'k': .007, **a})
    # shoulder blade stands above the spine
    top = np.array((.050 * sd, -.030 + (.012 if sd < 0 else 0), .645 + (.012 if sd < 0 else 0)))
    s.sweep([top, (top + S) / 2 + (.018 * sd, 0, .010), S], [.024, .032, .026], .45, (1, 0, .3), k=.012)
    s.sweep([top + (0, .012, .004), (top + S) / 2 + (.032 * sd, .004, .010), S + (.022 * sd, 0, .01)], [.010, .009, .010], k=.006, mat=BONE, rough=.003, freq=60)      # its ridge
    m([top + (0, .018, -.01), (top + S) / 2 + (.026 * sd, .022, .0), S + (.016 * sd, .010, -.01)], [.012, .022, .010], .6, (1, 0, 0))
    m([top + (0, -.016, -.01), (top + S) / 2 + (.026 * sd, -.022, .0), S + (.012 * sd, -.016, -.01)], [.012, .022, .010], .6, (1, 0, 0))
    u, l, p = Frame(S, E, sd), Frame(E, W, sd), Frame(W, B, sd, (0, -1, 1))
    s.sweep([S, u(.5), E], [.036, .030, .023], k=.015); s.sweep([E, l(.4), W], [.024, .021, .016], k=.012)
    m([S + (.018 * sd, -.018, .0), u(.40, .018, .026), u(1.0, .004, .016)], [.012, .025, .008], .8, u.f)
    m([S + (.010 * sd, .040, .02), u(.45, .010, -.034), u(1.0, .0, -.018)], [.018, .034, .010], .8, -u.f)
    m([S + (.0, .050, -.02), u(.55, -.012, -.030), u(1.0, -.008, -.016)], [.014, .027, .009], .8, -u.f)
    s.sweep([E - u.f * .004, E - u.f * .034 + (0, 0, .010)], [.016, .011], k=.008)                       # point of the elbow
    m([u(.92, .012, .010), l(.25, .017, .014), l(.70, .007, .012), l(1.0, .0, .012)], [.008, .0185, .010, .004], .8, l.f, fibres=4)
    m([u(.95, .014, -.008), l(.28, .018, -.006), l(.70, .009, -.004), l(1.0, .006, .0)], [.008, .0175, .009, .004], .8, l.o, fibres=4)
    m([u(.98, -.008, -.012), l(.30, -.004, -.021), l(.72, .0, -.013), l(1.0, .0, -.011)], [.008, .0175, .009, .004], .8, -l.f, fibres=4)
    h, c, q = Frame(H, N, sd), Frame(N, K, sd), Frame(K, T, sd)
    s.sweep([H, h(.5), N], [.046, .038, .026], k=.015); s.sweep([N, c(.4), K], [.025, .021, .013], k=.012)
    m([H + (.010 * sd, -.035, .035), h(.45, .018, .034), h(1.0, .004, .018)], [.014, .034, .010], .75, h.f)
    m([H + (.022 * sd, .0, .030), h(.50, .034, .004), h(1.0, .016, .004)], [.016, .034, .010], .7, h.o)
    m([H + (.012 * sd, .048, .020), h(.45, .020, -.038), c(.14, .010, .004)], [.018, .037, .008], .75, -h.f, fibres=6)
    m([H + (-.018 * sd, .046, .0), h(.50, -.018, -.034), c(.16, -.012, .004)], [.016, .030, .008], .75, -h.f)
    m([c(.02, .010, -.014), c(.30, .014, -.022), c(.75, .003, -.012)], [.009, .022, .005], .85, -c.f, fibres=4)
    m([c(.02, .006, .012), c(.32, .010, .013), c(.90, .0, .008)], [.008, .016, .005], .85, c.f, fibres=3)
    s.sweep([c(.55, 0, -.016), K + (0, .022, .012), K + (0, .014, -.004)], [.006, .0075, .011], k=.008)     # heel tendon, free of the leg
    s.sweep([N + (0, -.012, .008), N + (0, -.018, -.006)], [.015, .013], k=.006)
    # feet: long toes that grip
    for A, Z, wrist, size in ((W, B, .0165, 1.06), (K, T, .0140, .96)):
        f = Z - A; f[2] = 0
        f = f / np.linalg.norm(f) * .35 + np.array((0, -.65, 0)); f /= np.linalg.norm(f); o = np.array((-f[1], f[0], 0)); o *= np.sign(o[0] * sd)
        s.sweep([A, (A + Z) / 2 + (0, .004, .004), Z + (0, 0, .008)], [wrist, wrist * 1.02, .024 * size], [.95, .9, .75], (0, -.6, .8), k=.012)
        for i, (w, ln, sp) in enumerate(((-.026, .040, -.42), (-.006, .054, -.08), (.014, .050, .22), (.031, .036, .62))):
            d = f + o * sp; d /= np.linalg.norm(d); a = Z + o * w * .75 + (0, 0, .004); b = a + d * ln * .5 + (0, 0, .012); e = a + d * ln + (0, 0, -.010)
            s.sweep([A + (Z - A) * .35 + o * w * .35 + (0, -.006, .006), a + (0, 0, .010)], [.0045, .0055], k=.006)
            s.sweep([a, b, e], [.0125 * size, .0110 * size, .0095 * size], k=.005); s.sweep([b, b + d * .001], .0125 * size, k=.004)
            s.horn([e - d * .006 + (0, 0, .003), e + d * .020 + (0, 0, .008), e + d * .038 + (0, 0, -.016)], [.0088 * size, .0068 * size, .0006], rings=120, ring=.0008, k=.002)


def head(s):
    s.part = HEAD
    o = np.array((0, -.178, .625)); s.zoom = (o, 1.27); f = np.array((0, -.88, -.475)); f /= np.linalg.norm(f); u = np.array((0, f[2], -f[1])); u *= np.sign(u[2])
    at = lambda x, a, z: o + np.array((x, 0, 0)) + f * a + u * z           # across, along the skull, above it
    # the skull: a long wedge like a ship's keel, narrow behind the nose, flared at the cheeks
    s.sweep([at(0, -.030, .0), at(0, .030, .006), at(0, .080, .004)], [.040, .049, .036], .85, u, k=.012, mat=BONE)
    s.sweep([at(0, .060, .002), at(0, .135, -.004), at(0, .205, -.010), at(0, .238, -.014)], [.034, .0245, .0225, .0150], .80, u, k=.010, mat=BONE)
    s.sweep([at(0, -.02, .040), at(0, .055, .040), at(0, .135, .020), at(0, .215, .008)], [.007, .0095, .007, .004], k=.010, mat=BONE, rough=.003, freq=50)       # keel
    s.sweep([at(.018, .118, .012), at(.040, .075, .026), at(.056, .025, .026), at(.050, -.025, .018)], [.0065, .0125, .0140, .006], .7, u, k=.005, mat=BONE, rough=.003, mirror=True)      # brow
    s.sweep([at(.022, .130, -.016), at(.045, .075, -.016), at(.060, .015, -.012), at(.050, -.030, -.004)], [.007, .0105, .0110, .006], .8, (1, 0, 0), k=.006, mat=BONE, rough=.002, mirror=True)      # cheekbone
    s.sweep([at(.030, .100, .004), at(.045, .066, .006), at(.054, .032, .006)], [.005, .0095, .005], .8, u, k=.003, op=1, mirror=True, mat=HIDE)        # sockets, long and slanted
    s.sweep([at(.044, .012, .004), at(.053, -.004, .004)], [.0062, .0045], .8, u, k=.003, op=1, mirror=True, mat=HIDE)                                    # and a second, smaller pair
    s.sweep([at(.0085, .232, .004), at(.0100, .195, .010), at(.0075, .155, .016)], [.0042, .0062, .0010], .8, (1, 0, 0), k=.003, op=1, mirror=True, mat=HIDE)
    for i in range(6): s.sweep([at(-.020, .112 + i * .015, .004 - i * .002), at(0, .121 + i * .015, .019 - i * .0025), at(.020, .112 + i * .015, .004 - i * .002)], [.0012, .0028, .0012], k=.003, mat=BONE)
    s.muscle([at(.030, -.035, .030), at(.056, .000, .006), at(.052, .020, -.035)], [.014, .022, .010], .55, (1, 0, 0), fibres=5, k=.008)
    s.muscle([at(.052, .030, -.020), at(.054, .005, -.042), at(.042, -.010, -.066)], [.010, .018, .009], .6, (1, 0, 0), fibres=4, k=.008)
    # lower jaw, dropped: thin as a scythe, split at the chin
    s.part = JAW; j = np.array((0, -.62, -.785)); j /= np.linalg.norm(j); ju = np.array((0, j[2], -j[1])); ju *= -np.sign(ju[2]) * -1
    jt = lambda x, a, z: at(0, .000, -.030) + np.array((x, 0, 0)) + j * a + ju * z
    s.sweep([jt(.050, -.012, .010), jt(.048, .030, .0), jt(.034, .105, -.004), jt(.021, .175, .0), jt(.012, .205, .010)], [.0105, .0145, .0120, .0105, .0085], .85, (1, 0, 0), k=.006, mat=BONE, rough=.003, mirror=True)
    s.sweep([jt(0, .000, -.010), jt(0, .080, -.006), jt(0, .150, .0)], [.040, .028, .016], .28, ju, k=.006, mat=HIDE, fibres=5, depth=.002)
    s.sweep([jt(0, .020, .008), jt(0, .090, .014), jt(0, .150, .012)], [.017, .014, .004], .45, ju, k=.004, mat=HOT)
    s.part = HEAD
    s.sweep([at(0, .075, -.034), at(0, .030, -.034), at(0, .004, -.030)], [.028, .028, .014], .8, u, k=.005, op=1, mat=HOT, heat=.7, reach=.045)
    s.sweep([at(0, .030, -.034), at(0, .010, -.034)], [.014, .016], op=2, heat=1.0, reach=.025); s.hot.append((*s.placed(at(0, .02, -.05))[0], .016))
    for x, a, r in ((.050, .042, .0042), (.044, .060, .0030)):
        s.sweep([at(x, a, -.020), at(x - .004, a - .010, -.055), jt(x - .004, a - .004, .008)], [r * 1.7, r, r * 1.8], .6, (1, 0, 0), k=.007, mirror=True, vary=.0015)
    # needles, long in front, crossing like a trap
    rng = np.random.default_rng(3)
    for sd in (1, -1):
        for i in range(11):
            t = i / 10; a = .080 + t * .150; x = .0285 - .013 * t ** .7; ln = (.016 + .012 * (i % 2) + (.024 if i in (7, 9) else 0) + .006 * t) * rng.uniform(.8, 1.2); r = .0032 + ln * .075
            if (sd, i) in ((1, 5), (-1, 8)): continue
            p = at(x * sd, a, -.020); s.horn([p + u * .008, p - u * ln * .5 + (0, 0, 0), p - u * ln + f * -.004 + (rng.normal(0, .002), 0, 0)], [r, r * .8, .0005], mat=TOOTH, rings=0, ring=0, k=.002)
        s.part = JAW
        for i in range(10):
            t = i / 9; a = .065 + t * .135; x = .0420 - .027 * t; ln = (.015 + .011 * (i % 2) + (.022 if i in (6, 8) else 0)) * rng.uniform(.8, 1.2); r = .0032 + ln * .075
            if (sd, i) in ((-1, 3),): continue
            p = jt(x * sd, a, .008); s.horn([p - ju * .008, p + ju * ln * .5, p + ju * ln - j * .004 + (rng.normal(0, .002), 0, 0)], [r, r * .8, .0005], mat=TOOTH, rings=0, ring=0, k=.002)
        s.part = HEAD
    s.sweep([at(.034, .080, .003), at(.046, .056, .005)], [.0036, .0046], k=.001, mat=HOT, mirror=True, heat=.85, reach=.001)
    s.sweep([at(.044, .006, .003), at(.047, .002, .003)], .0034, k=.001, mat=HOT, mirror=True, heat=.8, reach=.001)
    # horns lie back low over the shoulders and hook outwards; the left one is chipped short
    b = lambda x, y, z: o + np.array((x, y, z))
    s.horn([b(.030, .000, .034), b(.056, .038, .058), b(.090, .085, .062), b(.120, .118, .056)], [.0165, .0150, .0122, .0080], rings=70, ring=.0026, k=.006, fibres=4, depth=.002, rough=.003, freq=70)
    s.horn([b(-.030, .000, .034), b(-.056, .038, .060), b(-.092, .085, .066), b(-.132, .125, .058), b(-.158, .175, .072)], [.0165, .0155, .0135, .0100, .0008], rings=70, ring=.0026, k=.006, fibres=4, depth=.002)
    s.horn([at(.052, .010, .022), at(.074, -.030, .038), at(.088, -.075, .044)], [.0085, .0065, .0006], rings=90, ring=.0012, k=.004, mirror=True, vary=.004)
    s.part = 0; s.zoom = None


def spines(s):
    rng = np.random.default_rng(8)
    line, nrm = s.snap(curve([(0, .235, .54), (0, .150, .58), (0, .060, .60), (0, -.040, .61), (0, -.120, .63), (0, -.175, .665)], 13))
    for i, (q, d) in enumerate(zip(line, nrm)):       # the spine: one knuckle for each bone, then blades towards the neck
        d = np.array((0, d[1] * .4, 1.0)); d /= np.linalg.norm(d); t = i / 12
        s.sweep([q - (0, .008, .003), q + d * .009 + (0, .006, 0)], [.0125, .0085], .9, (1, 0, 0), k=.006, mat=HIDE, rough=.0015)
        s.sweep([q + (.002, 0, 0), q + (.026, .004, -.010)], [.0075, .0040], .8, d, k=.005, mirror=True)
        h = (.026 + .045 * t) * rng.uniform(.75, 1.2); lean = rng.normal(0, .18)
        s.sweep([q, q + d * h * .55 + (lean * h * .5, .012, 0), q + d * h + (lean * h, .030 + .25 * h, 0)], [.0110, .0075, .0008], .5, (1, 0, 0), k=.005, mat=BONE, p=1.7, rough=.002, freq=60)
    # quills: a mane swept back from the shoulders
    for i in range(26):
        sd = 1 if i % 2 else -1; t = (i // 2) / 12; q = np.array(((.014 + .058 * t + rng.normal(0, .004)) * sd, -.095 + .105 * t + rng.normal(0, .012), .66 - .05 * t))
        q, n = (x[0] for x in s.snap(q)); ln = rng.uniform(.105, .175) * (1.1 - .45 * t); d = n * .55 + np.array((.30 * sd, .85, .55)); d /= np.linalg.norm(d)
        s.horn([q - d * .010, q + d * ln * .5 + n * .010, q + d * ln + (0, 0, .012)], [.0098, .0078, .0006], rings=0, ring=0, k=.004, mat=BONE if i % 2 == 0 else HIDE)
    # tail: bare bones ending in a hooked blade
    c = curve(TAIL, 13); s.sweep(c, [.030, .021, .0165, .0135, .011, .0085], k=.012)
    d = np.gradient(c, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True)
    for i in range(1, 13):
        r = np.interp(i, [0, 12], [.027, .0115]); out = np.cross(d[i], (1, 0, 0)); out *= np.sign(out[1] + .3 * out[2]) or 1
        s.sweep([c[i] - d[i] * .006, c[i] + d[i] * .005], [r, r * .86], k=.004, rough=.0015, freq=60)
        s.sweep([c[i], c[i] + out * r * 1.9 + d[i] * .010], [r * .5, .0008], .6, (1, 0, 0), k=.004, mat=HIDE)
    e = np.array((-.45, -.75, .10)); e /= np.linalg.norm(e)      # a flat blade, turned up so it is seen from above
    s.horn([c[-1] - e * .012, c[-1] + e * .035 + (0, 0, .006), c[-1] + e * .085 + (-.004, 0, 0), c[-1] + e * .135 + (-.022, 0, -.014)], [.0110, .0270, .0190, .0006], flat=.34, up=(0, 0, 1), rings=0, ring=0, k=.004, rough=.002, freq=60, p=1.7)
    s.horn([c[-1] + (0, .006, 0), c[-1] + (.030, .018, .006), c[-1] + (.052, .008, .004)], [.0085, .0070, .0006], flat=.6, rings=0, ring=0, k=.004)


def furnace(s):
    # the fire is behind the ribs: slits that follow the gaps between them
    for sd in (1, -1):
        for i in range(6):
            if (sd, i) in ((1, 5), (-1, 0)): continue
            y = -.105 + i * .0265; w = .074 - abs(i - 2.5) * .004; h = 1.0 - .13 * abs(i - 2.4) + (.12 if sd > 0 and i == 2 else 0)
            q, n = s.snap([((w * .95) * sd, y + .012, .505 + .040 * h), (w * 1.05 * sd, y + .010, .490), (w * .85 * sd, y - .002, .490 - .058 * h)])
            s.cut(q - n * .002, [.0010, .0082 * h, .0008], 2.2, (sd, 0, 0), k=.003, rough=.003, freq=60, leak=.022, reach=.014)
    s.cut([(.004, -.150, .515), (-.003, -.140, .475), (.002, -.115, .430)], [.001, .013, .001], 1.5, (0, -1, 0), k=.004, rough=.006, freq=50, leak=.032, reach=.018)


def fissures(s):
    c = lambda q, w, sd, n=4, leak=.034: s.crack(q, [.001, w, w * .8, .001], leak, n, jag=.006, seed=sd, sinew=False, depth=1.8)
    c([(.045, -.13, .60), (.060, -.06, .62), (.075, -.02, .56)], .0060, 11, 4); c([(-.050, -.10, .63), (-.075, -.05, .58), (-.085, -.06, .52)], .0065, 12, 4)
    c([(.020, .06, .60), (.045, .11, .565), (.050, .17, .545)], .0052, 13, 4); c([(-.015, .02, .61), (-.040, .09, .58), (-.055, .19, .53)], .0055, 14, 4)
    c([(-.075, .17, .50), (-.105, .14, .44), (-.135, .12, .37)], .0055, 15); c([(.090, .20, .46), (.120, .15, .40)], .0050, 16)
    c([(.115, -.07, .45), (.145, -.04, .40), (.180, -.05, .29)], .0050, 17); c([(-.115, -.05, .46), (-.150, .0, .41)], .0050, 18)
    c([(.0, .24, .53), (.02, .31, .54), (.055, .37, .60)], .0045, 19, 2); c([(.012, -.26, .655), (.004, -.32, .615), (-.006, -.37, .575)], .0034, 20, 2, .012)


def settle(p):
    p = np.array(p, 'f8'); p[..., 1] += .012
    return p * (1.24, 1.0, .95)      # broader and lower than it was sculpted


def build(vox=.004):
    s = Sculpt((-.33, -.52, -.015), (.33, .48, .95), vox)
    body(s)
    s.gain = 1.20
    for sd in (1, -1): limbs(s, sd)
    s.gain = 1.0
    spines(s); head(s); furnace(s); s.keep_base(); fissures(s)
    return finished(s, settle)


JOINTS = {k: settle(v) for k, v in J.items()}
SOCKETS = {'core': ('chest', tuple(settle((0, -.03, .47)))), 'mouth': ('head', tuple(settle((0, -.33, .53))))}
FOCUS = [(settle((0, -.30, .56)), .22, .5)]


def skeleton(rig):
    q = JOINTS; at = lambda *p: tuple(settle(p))
    def side(k):
        g = 1 if k == '.L' else -1
        S, E, W, B, H, N, K, T = (q[n + k] for n in ('shoulder', 'elbow', 'wrist', 'ball', 'hip', 'knee', 'hock', 'toe'))
        return {'clavicle': (at(.045 * g, -.030, .640), S), 'upper_arm': (S, E), 'forearm': (E, W), 'hand': (W, B), 'fingers': (B, B + (0, -.06, -.01)),
                'thigh': (H, N), 'shin': (N, K), 'foot': (K, T), 'toes': (T, T + (0, -.055, -.01))}
    t = [at(*x) for x in TAIL]
    mid = {'hips': (q['hips'], q['loin']), 'spine': (q['loin'], q['chest']), 'chest': (q['chest'], q['neck']), 'neck': (q['neck'], q['nape']), 'head': (q['nape'], at(0, -.44, .50)),
           'jaw': (at(0, -.200, .592), at(0, -.330, .430)), 'tail.1': (t[0], t[1]), 'tail.2': (t[1], t[2])}
    tup = lambda m, e='': {k + e: (tuple(map(float, a)), tuple(map(float, b))) for k, (a, b) in m.items()}
    arm = rig.skeleton(rig.QUADRUPED, move={**tup(mid), **tup(side('.L'), '.L')}, extra={**{f'tail.{i + 1}': (f'tail.{i}', tuple(map(float, t[i])), tuple(map(float, t[i + 1]))) for i in (2, 3, 4)}, 'mane': ('chest', tuple(map(float, at(0, -.080, .640))), tuple(map(float, at(0, .030, .740))))})
    return arm, tup(side('.R'), '.R'), {HEAD: 'head', JAW: 'jaw'}


def clips(rig, arm):
    import act
    q = JOINTS; T = np.pi * 2; sin = np.sin; TAILS = [f'tail.{i}' for i in range(1, 6)]
    # The skull is held up a little, jaws apart, so teeth and fire show from the hill the game is seen from.
    lift = {'move:hips': (0, .015, 0), 'neck': (-6, 0, 0), 'head': (-9, 0, 0), 'jaw': (5, 0, 0)}
    def breathe(t):     # quick and shallow, like a dog that has run
        b = sin(T * t / .8); s = sin(T * t / 3.2)
        return {'chest': (-.9 * b, 0, 0), 'neck': (.7 * b, 0, 0), 'jaw': (1.6 * b, 0, 0), 'move:hips': (0, 0, .0022 * b), 'clavicle.L': (1.6 * b, 1.4 * s, 0), 'clavicle.R': (1.6 * b, 1.4 * s, 0),
                'tail.4': (4 * sin(T * t / 1.6), 0, 8 * sin(T * t / 1.6)), 'tail.5': (4 * sin(T * t / 1.6), 0, 9 * sin(T * t / 1.6))}
    spine = ('hips', 'spine', 'chest'); loose = {n: (4.6 - .55 * i, .34, .018 + .010 * i, ('hips',)) for i, n in enumerate(TAILS)}
    st = act.Stage(rig, arm, lift, {**loose, 'mane': (5.5, .30, .045, spine), 'fingers.L': (7, .4, 0, ('hips',)), 'fingers.R': (7, .4, 0, ('hips',))}); st.mesh = next((o for o in rig.bpy.data.objects if o.type == 'MESH'), None)
    where = {'hand.L': 'wrist.L', 'hand.R': 'wrist.R', 'foot.L': 'hock.L', 'foot.R': 'hock.R'}
    zero = {k: (0, 0, 0) for k in ('move:hips', *spine, 'neck', 'head', 'jaw', 'mane', *TAILS, 'clavicle.L', 'clavicle.R', 'upper_arm.L', 'thigh.L', 'hand.L', 'hand.R', 'foot.L', 'foot.R', 'fingers.L', 'fingers.R', 'toes.L', 'toes.R')}
    def P(move=(0, 0, 0), tail=(), L=(0, 0, 0), R=(0, 0, 0), l=(0, 0, 0), r=(0, 0, 0), **a):
        """`L`, `R`: how far the front paws are from where they stand; `l`, `r`: the hind ones. `tail`: from the root to the tip."""
        o = {**zero, 'move:hips': move, **{n: v for n, v in zip(TAILS, tail)}, **{k.replace('__', '.'): v for k, v in a.items()}}
        for k, d in (('hand.L', L), ('hand.R', R), ('foot.L', l), ('foot.R', r)): o['at:' + k] = tuple(float(x) for x in q[where[k]] + d)
        return o
    up = lambda *a, z=0: [(x, 0, z) for x in a]     # a tail that only rises and falls
    claws = lambda a: {'fingers__L': (a, 0, 0), 'fingers__R': (a, 0, 0)}

    # a nose that never rests: low sweep, freeze, snap to the other side, a twitch upward
    idle = [(0, P()), (.7, P((.012, -.006, -.010), up(0, 0, 0, 0, 0, z=6), neck=(5, 0, 12), head=(5, 6, 16), jaw=(-9, 0, 0), chest=(1, 0, 3))), (1.35, P((.014, -.008, -.012), up(0, 0, 0, 0, 0, z=-4), neck=(6, 0, 14), head=(3, 4, 20), jaw=(-13, 0, 0), chest=(1, 0, 4))),
            (1.62, P((-.004, 0, 0), up(0, 0, 0, 0, 0, z=-7), neck=(-5, 0, -9), head=(-6, -8, -16), jaw=(3, 0, 0), chest=(-1, 0, -3), mane=(-8, 0, 0))), (2.4, P((-.008, .004, .004), up(0, 0, 0, 0, 0, z=4), neck=(-7, 0, -11), head=(-9, -4, -13), jaw=(6, 0, 0), chest=(-1, 0, -4))),
            (2.7, P((-.003, 0, 0), up(0, 0, 0, 0, 0, z=6), neck=(-1, 0, -3), head=(2, 5, -2), jaw=(-6, 0, 0), chest=(0, 0, -1)))]

    # it falls out of a leap: claws first, chest nearly on the ground, the head comes down last and shakes the blow off
    leap = P((0, .22, .52), up(20, 14, 6, 4, 4), L=(.03, .10, .66), R=(-.03, .02, .72), l=(-.02, .32, .44), r=(.02, .28, .50), hips=(-16, 0, 0), spine=(-8, 0, 0), chest=(-6, 0, 0), neck=(-10, 0, 0), head=(-12, 0, 0), jaw=(24, 0, 0), mane=(14, 0, 0), **claws(-30))
    hit = P((0, .015, -.050), up(-14, -8, -6, -4, 0), L=(.02, -.02, 0), R=(-.02, -.02, 0), hips=(5, 0, 0), chest=(9, 0, 0), neck=(-4, 0, 0), head=(-16, 0, 0), jaw=(16, 0, 0), **claws(8))
    sink = P((0, .010, -.150), up(-22, -14, -8, -4, 0), L=(.02, -.02, 0), R=(-.02, -.02, 0), hips=(3, 0, 0), spine=(7, 0, 0), chest=(9, 0, 0), neck=(12, 0, 0), head=(2, 0, 0), jaw=(-18, 0, 0))
    rise = P((0, 0, .020), up(12, 8, 6, 4, 4), hips=(-5, 0, 0), spine=(-3, 0, 0), neck=(-16, 0, 6), head=(-12, 8, 8), jaw=(12, 0, 0), mane=(-22, 0, 0))
    brace = P((0, .004, -.070), up(8, 8, 6, 4, 4, z=6), hips=(-4, 0, 0), spine=(3, 0, 0), chest=(7, 0, 0), neck=(-14, 0, 0), head=(-8, 0, 0), jaw=(7, 0, 0), mane=(-20, 0, 0))

    # the bite: coils to one side like a snake, a long lunge, then it worries what it holds
    coil = P((-.012, .075, -.095), up(-16, -10, -6, 0, 0, z=-6), R=(0, .05, .03), hips=(-5, 0, 0), spine=(3, 0, 8), chest=(4, 0, 12), neck=(-28, 0, 20), head=(14, 0, 14), jaw=(-14, 0, 0), mane=(-24, 0, 0))
    lunge = P((0, -.085, -.030), up(16, 10, 6, 4, 2), R=(.03, -.13, .06), hips=(3, 0, 0), spine=(-4, 0, 0), chest=(3, 0, -6), neck=(14, 0, -6), head=(-24, 0, -6), jaw=(30, 0, 0), mane=(6, 0, 0), **claws(-14))
    bite = P((0, -.095, -.050), up(12, 8, 6, 4, 0), R=(.03, -.13, 0), hips=(5, 0, 0), chest=(6, 0, -8), neck=(20, 0, -10), head=(-14, 6, -12), jaw=(-19, 0, 0))
    worry = lambda z, y: {**bite, 'neck': (20, 0, z * .6), 'head': (-12, y, z), 'chest': (7, 0, z * .5), 'move:hips': (0, -.080, -.062)}

    # the voice: it sinks and shuts its jaws, rears, and comes down wide on both paws as the throat opens
    gather = P((0, .060, -.175), up(-18, -10, -8, -4, 0), L=(0, .03, 0), R=(0, .02, 0), hips=(4, 0, 0), spine=(8, 0, 0), chest=(8, 0, 0), neck=(16, 0, 0), head=(14, 0, 0), jaw=(-20, 0, 0), mane=(12, 0, 0))
    deep = {**gather, 'move:hips': (0, .095, -.225), 'neck': (14, 0, 0), 'head': (18, 0, 0)}
    rear = P((0, .050, -.040), up(6, 8, 6, 4, 0), L=(.02, .02, .17), R=(-.02, -.01, .20), hips=(-24, 0, 0), spine=(-9, 0, 0), chest=(-6, 0, 0), neck=(-24, 0, 0), head=(26, 0, 0), jaw=(-14, 0, 0), mane=(-10, 0, 0), **claws(-34))
    voice = P((0, .010, -.060), up(26, 14, 4, -10, -14), L=(.050, -.050, 0), R=(-.050, -.060, 0), hips=(-17, 0, 0), spine=(-7, 0, 0), chest=(-6, 0, 0), neck=(-34, 0, 0), head=(-14, 0, 0), jaw=(35, 0, 0), mane=(-46, 0, 0), **claws(6))
    def loud(z, m, j): return {**voice, 'move:hips': (z * .0006, m + .010, -.056 + m * .3), 'chest': (-6, 0, z * .5), 'neck': (-33, 0, z * .7), 'head': (-13, z * .5, z), 'jaw': (j, 0, 0)}
    snap = P((0, .010, -.050), up(4, 4, 2, 0, 0), L=(.050, -.050, 0), R=(-.050, -.060, 0), hips=(2, 0, 0), chest=(5, 0, 0), neck=(4, 0, -4), head=(12, 0, -6), jaw=(-20, 0, 0), mane=(-26, 0, 0))
    toss = P((0, .004, -.012), up(6, 4, 2, 0, 0), L=(.020, -.020, .030), neck=(-10, 0, 6), head=(-8, 12, 8), jaw=(10, 0, 0), mane=(-12, 0, 0))
    ring = act.swell(.38, .42, 1.0, 1.16); roaring = lambda t: {'jaw': (2.6 * ring(t) * sin(T * 9.5 * t), 0, 0), 'head': (1.4 * ring(t) * sin(T * 8 * t), 2.2 * ring(t) * sin(T * 9 * t + 1), 0), 'chest': (.8 * ring(t) * sin(T * 9.5 * t + 2), 0, 0),
                    'move:hips': (0, 0, .0028 * ring(t) * sin(T * 9.5 * t)), 'mane': (5 * ring(t) * sin(T * 11 * t), 0, 0), 'tail.4': (0, 0, 8 * ring(t) * sin(T * 10 * t)), 'tail.5': (0, 0, 12 * ring(t) * sin(T * 10 * t - .8))}

    # the spell: the tail winds up like a scorpion's and stabs over its head
    wind = P((.014, .050, -.090), up(-20, -12, -4, 6, 10, z=20), R=(0, .03, 0), hips=(-4, 0, -8), spine=(6, 0, -8), chest=(8, 0, -8), neck=(4, 0, -12), head=(16, 0, -14), jaw=(-18, 0, 0), mane=(-14, 0, 0))
    sting = P((0, -.030, -.120), up(60, 40, 16, 8, 24), L=(.040, -.040, 0), R=(-.040, -.040, 0), hips=(8, 0, 0), spine=(4, 0, 0), chest=(4, 0, 0), neck=(-12, 0, 0), head=(-22, 0, 0), jaw=(30, 0, 0), mane=(-34, 0, 0), **claws(8))
    whip = P((0, .040, -.105), up(20, 26, 24, 16, 8, z=6), L=(.020, 0, .02), R=(-.020, 0, 0), hips=(3, 0, 0), spine=(5, 0, 0), chest=(6, 0, 0), neck=(-4, 0, -4), head=(4, 0, -4), jaw=(-6, 0, 0), mane=(-30, 0, 0))
    after = {**sting, 'move:hips': (0, -.022, -.135), 'jaw': (33, 0, 0), **dict(zip(TAILS, up(52, 38, 17, 8, 20)))}

    # both claws from above
    tower = P((0, .085, -.035), up(-22, -8, 8, 12, 10), L=(.050, .050, .40), R=(-.050, .030, .45), hips=(-44, 0, 0), spine=(-8, 0, 0), chest=(-4, 0, 0), neck=(6, 0, 0), head=(20, 0, 0), jaw=(20, 0, 0), mane=(-20, 0, 0), **claws(-40))
    slam = P((0, -.060, -.100), up(24, 12, 6, 0, 0), L=(-.030, -.125, 0), R=(.030, -.125, 0), hips=(7, 0, 0), spine=(4, 0, 0), chest=(6, 0, 0), neck=(-6, 0, 0), head=(-14, 0, 0), jaw=(28, 0, 0), mane=(14, 0, 0), **claws(12))
    crush = {**slam, 'move:hips': (0, -.055, -.140), 'neck': (8, 0, 0), 'head': (-4, 0, 0), 'jaw': (-12, 0, 0)}

    # struck: the head is thrown round, the rest is dragged after it
    struck = P((.022, .070, -.035), up(10, 6, 14, 14, 8, z=-10), L=(.0, .03, .06), hips=(-3, -6, -8), spine=(-5, -4, 10), chest=(-8, -4, 14), neck=(-14, 0, 26), head=(-18, 22, 26), jaw=(30, 0, 0), mane=(-26, 0, 0), **claws(-20))
    reel = P((.010, .040, -.085), up(8, 10, 14, 14, 8, z=8), hips=(2, 4, 0), spine=(4, 0, -2), chest=(6, 0, -4), neck=(10, 0, -8), head=(10, -10, -10), jaw=(-14, 0, 0), mane=(-14, 0, 0))

    # stone: it finds its feet held, wrenches both ways, and the last of it that still moves is a scream
    statue = P((.004, .075, -.050), [(36, 0, 4), (22, 0, 8), (10, 0, 12), (0, 0, 12), (-10, 0, 8)], L=(.050, -.085, .510), hips=(-36, 5, 6), spine=(-9, 3, 7), chest=(-7, 3, 9), neck=(-18, 0, 14), head=(-16, -12, 22), jaw=(33, 0, 0), mane=(-42, 0, 0), hand__L=(-58, 0, 10), fingers__L=(44, 0, 0), fingers__R=(8, 0, 0))
    look = P((0, .010, .022), up(-8, -6, 0, 0, 0), L=(0, 0, .02), hips=(-3, 0, 0), spine=(4, 0, 0), chest=(6, 0, 0), neck=(24, 0, 10), head=(24, 0, 12), jaw=(-6, 0, 0), mane=(-16, 0, 0))
    wrench = P((-.030, .025, -.020), up(24, 14, 6, 4, 0, z=-10), L=(.01, -.02, .12), hips=(-8, -5, -8), spine=(-4, 0, -12), chest=(-4, 0, -14), neck=(-14, 0, -20), head=(-14, 10, -22), jaw=(26, 0, 0), mane=(-34, 0, 0), fingers__L=(-24, 0, 0))
    other = P((.026, .050, -.050), up(28, 18, 12, 6, 0, z=10), L=(.04, -.08, .34), hips=(-20, 5, 8), spine=(-2, 0, 10), chest=(2, 0, 14), neck=(4, 0, 18), head=(8, -10, 22), jaw=(-12, 0, 0), mane=(-26, 0, 0), fingers__L=(-30, 0, 0))
    stone = {'foot.L': 0, 'foot.R': 0, 'hand.R': 0, 'toes.L': 0, 'toes.R': 0, 'fingers.R': .3, 'hips': .52, 'spine': .60, 'clavicle.R': .5, 'chest': .66, 'clavicle.L': .66, 'hand.L': .72, 'fingers.L': .76, 'mane': .74, 'neck': .76, 'jaw': .84, 'head': .84, **{n: .62 + .055 * i for i, n in enumerate(TAILS)}}
    strain = lambda t: {n: v for n, v in {'head': (1.6 * sin(T * 9 * t), 2.4 * sin(T * 8 * t + 1), 0), 'jaw': (2.4 * sin(T * 9.5 * t), 0, 0), 'chest': (.9 * sin(T * 9 * t + 2), 0, 0), 'hand.L': (5 * sin(T * 9 * t), 0, 0)}.items()}
    # and out of it again
    burst = P((0, .040, .030), up(30, 10, -4, -12, -16), L=(.080, .020, .34), R=(-.080, .000, .30), hips=(-30, 0, 0), spine=(-10, 0, 0), chest=(-10, 0, 0), neck=(-22, 0, 0), head=(-26, 0, 0), jaw=(36, 0, 0), mane=(-50, 0, 0), **claws(-40))
    crack = {**statue, 'move:hips': (.004, .060, -.075), 'neck': (-10, 0, 8), 'head': (-2, -8, 12), 'jaw': (22, 0, 0)}
    land = P((0, .0, -.120), up(-8, -6, -4, 0, 0), L=(.040, -.030, 0), R=(-.040, -.030, 0), hips=(4, 0, 0), spine=(6, 0, 0), chest=(7, 0, 0), neck=(12, 0, 0), head=(4, 0, 0), jaw=(-16, 0, 0), mane=(8, 0, 0))
    stand = P((0, 0, -.030), L=(.030, -.020, 0), R=(-.030, -.020, 0), neck=(6, 0, 0), head=(2, 0, 0), jaw=(-6, 0, 0), mane=(-14, 0, 0)); wet = act.swell(.52, .62, .78, .94)
    def dry(t):         # shakes the dust off like a dog, from the nose to the tail
        w = lambda late: wet(t - late) * sin(T * 6.4 * (t - late)) * (1 - act.smooth(.84, .98, t))
        shiver = act.swell(0, .2, .22, .25)(t); return {'head': (1.5 * shiver * sin(T * 10 * t), 30 * w(0) + 2.5 * shiver * sin(T * 9 * t), 6 * w(0)), 'neck': (0, 12 * w(.02), 0), 'chest': (.8 * shiver * sin(T * 10 * t), -10 * w(.05), 0), 'spine': (0, 9 * w(.08), 0), 'mane': (6 * abs(w(.04)), 26 * w(.05), 0),
                'tail.2': (0, 0, 12 * w(.10)), 'tail.4': (0, 0, 20 * w(.13)), 'tail.5': (0, 0, 24 * w(.16))}

    # the end: thrown up, the front gives way and skids, the hind legs fold, it rolls onto its side; the tail is the last to fall
    thrown = P((0, .055, .000), up(-10, -6, 0, 0, 0), L=(.02, .02, .14), R=(-.02, .0, .10), hips=(-20, 4, 0), spine=(-8, 0, 0), chest=(-8, 0, 6), neck=(-20, 0, 10), head=(-26, 10, 14), jaw=(34, 0, 0), mane=(-40, 0, 0), **claws(-30))
    skid = P((.010, -.030, -.130), up(24, 12, 6, 4, 0), L=(.060, -.110, .000), R=(-.040, .110, .020), hips=(20, 10, 0), spine=(4, 4, 0), chest=(-4, 4, 0), neck=(-8, 0, 8), head=(-24, 6, 10), jaw=(16, 0, 0), mane=(6, 0, 0), hand__L=(-14, 0, 0), hand__R=(40, 0, 0))
    fold = P((.060, -.010, -.260), up(26, 16, 8, 6, 4), L=(.000, -.110, -.040), R=(.020, .020, .000), l=(-.060, .020, -.040), r=(.060, -.060, .000), hips=(8, 36, 6), spine=(0, 10, 4), chest=(-4, 10, 4), neck=(-10, 6, 0), head=(-8, 10, -6), jaw=(6, 0, 0), hand__L=(-30, 40, 0), hand__R=(50, 40, 0), foot__L=(-10, 40, 0), foot__R=(20, 40, 0))
    side = dict(upper_arm__L=(0, 46, 0), thigh__L=(0, 46, 0), L=(-.260, .000, -.095), R=(.050, -.070, -.070), l=(-.330, -.090, -.120), r=(.020, .010, -.090), hand__L=(-40, 84, 0), hand__R=(52, 86, 0), foot__L=(34, 84, 0), foot__R=(-8, 86, 0))
    fall = P((.130, .010, -.385), up(16, 10, 6, 4, 4), hips=(0, 80, 10), spine=(-5, 4, 4), chest=(-7, 0, 6), neck=(-14, -20, 10), head=(-14, -18, 4), jaw=(-6, 0, 0), mane=(16, 0, 0), **side)
    bounce = P((.132, .010, -.385), up(6, 6, 6, 6, 6), hips=(3, 82, 10), spine=(6, 3, 2), chest=(0, 2, 0), neck=(-14, -16, -10), head=(-16, -30, -6), jaw=(6, 0, 0), mane=(-10, 0, 0), **side)
    dead = P((.134, .010, -.385), [(0, -6, 0), (6, -4, 0), (14, 0, 0), (16, 0, 0), (12, 0, 0)], hips=(4, 84, 10), spine=(10, 2, 2), chest=(4, 0, -2), neck=(-26, -14, -6), head=(-20, -28, -8), jaw=(16, 0, 0), **side, **claws(18))

    # bored: nose on the ground, three short breaths, something far off, then a flea
    sniff = lambda z, s: P((z * .0010, -.030, -.080), up(6, 4, 2, 0, 0, z=-z * .3), R=(0, -.03, 0), hips=(6, 0, 0), spine=(5, 0, z * .15), chest=(7, 0, z * .25), neck=(26, 0, z * .5), head=(6 + s, 0, z * .7), jaw=(-19, 0, 0), mane=(8, 0, 0))
    alert = P((0, .020, .020), up(14, 8, 4, 0, 0), hips=(-5, 0, 0), spine=(-3, 0, -4), chest=(-4, 0, -6), neck=(-22, 0, -14), head=(2, 0, -18), jaw=(-18, 0, 0), mane=(-34, 0, 0))
    def flank(j, d): return P((-.030, .010, -.045), up(16, 14, 14, 10, 6, z=14), L=(.0, .0, .0), R=(-.02, -.02, 0), hips=(0, 4, 12), spine=(2, 4, 26), chest=(2, 4, 28), neck=(4 + d, 6, 42), head=(8 + d, 10, 40), jaw=(j, 0, 0), mane=(-10, 0, 0))
    shrug = act.swell(2.05, 2.14, 2.24, 2.42); sniffing = act.swell(.25, .35, .85, .95)
    bored = lambda t: {'head': (4.0 * sniffing(t) * max(0, sin(T * 5 * t)), 18 * shrug(t) * sin(T * 6 * t), 0), 'mane': (0, 16 * shrug(t) * sin(T * 6 * t - .6), 0), 'chest': (0, -6 * shrug(t) * sin(T * 6 * t - .8), 0), 'tail.5': (0, 0, 14 * shrug(t) * sin(T * 6 * t - 1.5))}

    howl = lambda z, y: P((0, .010, -.020), up(22, 14, 8, 4, 0), hips=(-13, 0, 0), spine=(-6, 0, z * .2), chest=(-7, 0, z * .3), neck=(-24, 0, z * .6), head=(-28, y, z * .7), jaw=(18, 0, 0), mane=(-34, 0, 0))
    draw = lambda z: P((0, .010, -.090), up(-2, 2, 6, 8, 6), hips=(2, 0, 0), spine=(6, 0, 0), chest=(7, 0, z), neck=(10, 0, z), head=(8, 0, z), jaw=(-16, 0, 0), mane=(6, 0, 0)); held = lambda t: act.swell(.15, .3, 1.15, 1.25)(t) + act.swell(1.95, 2.1, 2.85, 2.95)(t)
    shake = lambda t: {'jaw': (2.2 * held(t) * sin(T * t * 9), 0, 0), 'head': (0, 1.6 * held(t) * sin(T * t * 8), 0), 'mane': (4 * held(t) * sin(T * 10 * t), 0, 0), 'tail.5': (0, 0, 10 * held(t) * sin(T * t * 5))}
    c = st.play
    return {'idle': c('idle', 3.2, idle, loop=True, layer=breathe),
            'arrive': c('arrive', .7, [(0, leap), (.30, hit, 'in'), (.39, sink, 'out'), (.54, rise), (.70, P())]),
            'brace': c('brace', .4, [(0, P()), (.4, brace, 'out')]),
            'strike': c('strike', .6, [(0, P()), (.15, coil, 'out'), (.19, coil), (.27, lunge, 'in'), (.30, bite, 'linear'), (.37, worry(-26, 16)), (.44, worry(16, -14)), (.60, P())]),
            'cheer': c('cheer', 3.6, [(0, draw(0)), (.22, howl(-14, 4), 'out'), (1.15, howl(-6, 8)), (1.45, draw(-6)), (1.72, draw(6)), (1.95, howl(14, -4), 'out'), (2.90, howl(6, -8)), (3.25, draw(4))], loop=True, layer=shake),
            'roar': c('roar', 1.6, [(0, P()), (.13, gather, 'out'), (.24, deep), (.33, rear), (.40, voice, 'in'), (.50, loud(0, -.012, 38)), (.75, loud(13, -.020, 35)), (1.08, loud(-14, -.026, 37)), (1.20, snap), (1.36, toss), (1.60, P())], layer=roaring),
            'cast': c('cast', 1.1, [(0, P()), (.20, wind, 'out'), (.27, wind), (.34, whip), (.40, sting, 'in'), (.58, after), (.78, P((0, .010, -.040), up(8, 4, 0, 0, 0), jaw=(-10, 0, 0), neck=(6, 0, 0))), (1.10, P())]),
            'strike2': c('strike2', .8, [(0, P()), (.09, P((0, .030, -.070), hips=(5, 0, 0), chest=(6, 0, 0), neck=(8, 0, 0), jaw=(-12, 0, 0)), 'out'), (.25, tower, 'out'), (.31, tower), (.40, slam, 'in'), (.50, crush, 'out'), (.60, crush), (.80, P())]),
            'flinch': c('flinch', .5, [(0, P()), (.066, struck, 'out'), (.20, reel), (.50, P())]),
            'petrify': c('petrify', .9, [(0, P()), (.13, look, 'out'), (.32, wrench), (.54, other), (.84, statue)], freeze=stone, layer=strain),
            'wake': c('wake', 1.0, [(0, statue), (.10, statue), (.234, crack, 'in'), (.29, burst, 'out'), (.36, burst), (.54, land), (.64, stand), (.84, stand), (1.0, P())], layer=dry),
            'die': c('die', 1.1, [(0, P()), (.12, thrown, 'out'), (.32, skid, 'in'), (.50, fold), (.70, fall, 'in'), (.80, bounce), (.92, dead), (1.1, dead)], floor=.70),
            'fidget': c('fidget', 2.7, [(0, P()), (.28, sniff(16, 0)), (.58, sniff(-4, 3)), (.86, sniff(-20, 0)), (1.00, alert, 'out'), (1.30, alert), (1.46, flank(20, -4), 'in'), (1.54, flank(-19, 4)), (1.63, flank(8, -2)), (1.70, flank(-19, 5)), (1.79, flank(8, -2)), (1.86, flank(-19, 4)), (2.10, P((0, 0, -.015), neck=(4, 0, 0))), (2.34, P((0, 0, -.010))), (2.7, P())], layer=bored)}


if __name__ == '__main__':
    import detail
    detail.main(build, scale=.62, seed=4, light=2.3, clean=lambda p: .5 * smoothstep(.45, .38, p[:, 2]), veins=lambda p: smoothstep(.36, .50, p[:, 2]) * smoothstep(-.25, -.15, p[:, 1]) * 1.15)
