"""Brute: two legs, a hunched back, arms like battering rams. One horn is broken, the right forearm is overgrown."""
import sys
import numpy as np
from sculpt import *

J = {  # joints, left side +x; the right side is written out because the pose isn't mirrored
    'pelvis': (0, .07, .43), 'spine': (0, .065, .54), 'chest': (0, .05, .68), 'neck': (0, -.07, .875), 'head': (0, -.17, .885),
    'jaw': (0, -.185, .845),
    'shoulder.L': (.245, -.005, .80), 'elbow.L': (.338, .065, .555), 'wrist.L': (.342, -.075, .315), 'knuckle.L': (.345, -.135, .205),
    'shoulder.R': (-.245, -.015, .80), 'elbow.R': (-.332, .035, .545), 'wrist.R': (-.335, -.135, .325), 'knuckle.R': (-.325, -.20, .225),
    'hip.L': (.10, .055, .415), 'knee.L': (.185, -.085, .265), 'ankle.L': (.195, .06, .095), 'ball.L': (.215, -.065, .03),
    'hip.R': (-.10, .055, .415), 'knee.R': (-.19, -.045, .255), 'ankle.R': (-.20, .115, .10), 'ball.R': (-.225, -.005, .03),
}
J = {k: np.array(v, 'f8') for k, v in J.items()}


def torso(s):
    y = (0, 1, 0)
    s.sweep([(0, .075, .54), (0, .055, .64), (0, .02, .76), (0, -.01, .84)], [.10, .165, .195, .13], .80, y, k=.03)
    s.sweep([(0, .12, .62), (0, .125, .76), (0, .07, .875), (0, -.03, .90)], [.07, .135, .13, .08], .75, (0, 1, .5), k=.05)
    s.sweep([(0, .06, .42), (0, .045, .50), (0, .045, .60)], [.11, .105, .115], .80, y, k=.04)
    s.sweep([(-.075, .07, .43), (.075, .07, .43)], .085, k=.04)
    s.sweep([(0, .02, .86), (0, -.08, .875), (0, -.15, .885)], [.115, .092, .075], .95, k=.04)
    # ribs show through at the flanks
    for i in range(6):
        z = .755 - i * .034; g = .165 - abs(i - 1.5) * .010
        s.sweep([(.05, .155 - i * .008, z + .035), (g, .10, z + .01), (g + .008, .0, z - .03), (g * .74, -.10, z - .05)],
                [.006, .0105, .0105, .006], .8, k=.012, mirror=True, vary=.002)
    # lats sweep from the spine up under the arm
    for a, b, c, r in ((.60, .075, .165, .034), (.66, .11, .185, .036), (.72, .14, .195, .034), (.55, .05, .150, .028)):
        s.muscle([(.022, .15, a - .04), (c - .035, .135, a + .025), (c + .012, .06, a + .075), (.215, .015, .775)], [.018, r, r, .016], .45, [(0, 1, 0), (.5, .8, 0), (1, .3, 0), (1, 0, 0)], fibres=6)
    # spinal erectors, trapezius, shoulder blades
    s.muscle([(.035, .135, .43), (.04, .145, .54), (.045, .175, .66), (.045, .165, .80), (.035, .08, .905)], [.022, .032, .034, .03, .02], .75, y, k=.012, fibres=4)
    for q, r in (((.012, .20, .70), .03), ((.012, .19, .79), .036), ((.015, .13, .885), .040), ((.03, .01, .93), .036)):
        s.muscle([q, (.115, q[1] - .035, q[2] + (.80 - q[2]) * .25 + .035), (.215, .035, .845)], [.018, r, .018], .5, (0, .7, .7), fibres=6)
    s.muscle([(.075, .185, .68), (.13, .165, .755), (.205, .085, .81)], [.02, .044, .022], .55, (.3, .9, .3), fibres=5)
    s.muscle([(.09, .175, .63), (.15, .145, .70), (.225, .075, .77)], [.018, .034, .02], .55, (.4, .9, 0), fibres=5)
    s.muscle([(.045, -.035, .90), (.12, -.04, .915), (.215, -.01, .865)], [.03, .042, .025], .65, (0, -.3, 1), fibres=5)
    # chest: a fan of four bundles into the arm
    for z, yy, r in ((.80, -.115, .026), (.755, -.138, .031), (.705, -.138, .032), (.665, -.118, .026)):
        s.muscle([(.018, yy, z), (.10, yy - .022, z + .008), (.185, -.085, (z + .78) / 2 + .006), (.245, -.045, .77)], [.016, r, r, .014], .62, (0, -1, 0), fibres=5)
    # serratus: fingers between the ribs
    for i in range(5):
        z = .665 - i * .031
        s.muscle([(.155 - i * .004, .045, z + .03), (.158 - i * .006, -.02, z + .005), (.125 - i * .006, -.085, z - .018)], [.008, .0155, .006], .6, (1, -.4, 0), fibres=3, depth=.002)
    # belly: hard segments, pulled in below the ribs
    for i, z in enumerate((.615, .57, .525, .475)):
        s.muscle([(.030, -.068 + i * .008, z + .026), (.034, -.075 + i * .009, z), (.030, -.068 + i * .008, z - .024)], [.020, .029 - i * .002, .018], .5, y, fibres=3, depth=.002, vary=.002)
    for i in range(4):
        z = .61 - i * .04
        s.muscle([(.145 - i * .005, .06, z), (.125 - i * .004, -.015, z - .035), (.068, -.055, z - .06)], [.012, .023, .010], .5, (1, -.5, 0), fibres=4, depth=.002)


FORE = {1: 1.16, -1: 1.34}    # forearms swell towards the fists


def arm(s, side, big=1.0, J=J, FORE=FORE):
    k = '.L' if side > 0 else '.R'
    S, E, W, K = (J[n + k] for n in ('shoulder', 'elbow', 'wrist', 'knuckle'))
    u = Frame(S, E, side); fb = FORE[side]; l = Frame(E, W, side, (0, -1, .6), fb); b = big
    m = lambda pts, r, fl, up, **a: s.muscle(pts, [x * b for x in r], fl, up, mirror=False, **a)
    s.sweep([S, u(.5), E], [.068, .052 * b, .046 * b], k=.03)
    s.sweep([E, l(.3), l(.7), W], [.046 * b, .064 * fb, .054 * fb, .042 * fb], k=.02)
    # deltoid: three heads around the point of the shoulder
    m([S + (-.03 * side, -.055, .045), u(.12, .035, .062), u(.52, .035, .03)], [.022, .046, .014], .62, u.f, fibres=5)
    m([S + (0, 0, .062), u(.10, .068, .0), u(.55, .044, .0)], [.028, .052, .015], .62, u.o, fibres=6)
    m([S + (-.05 * side, .06, .035), u(.12, .035, -.062), u(.52, .04, -.02)], [.022, .046, .014], .62, -u.f, fibres=5)
    # biceps, brachialis, triceps
    m([u(.12, -.02, .045), u(.50, -.010, .066), u(1.0, -.012, .036)], [.014, .036, .012], .9, u.f)
    m([u(.15, .012, .045), u(.55, .022, .060), u(1.0, .012, .036)], [.012, .030, .012], .9, u.f)
    m([u(.40, .050, .018), u(.72, .050, .022), l(.10, .03, .02)], [.012, .025, .012], .8, u.o)
    m([u(.08, -.025, -.045), u(.50, -.022, -.062), u(.97, -.004, -.035)], [.018, .040, .014], .8, -u.f)
    m([u(.18, .030, -.040), u(.52, .038, -.050), u(.95, .012, -.036)], [.014, .036, .012], .8, -u.f)
    # elbow: bare bone
    s.sweep([u(.93, 0, -.040), E - u.f * .052 * b + (0, 0, -.004)], [.022 * b, .017 * b], k=.012)
    # forearm: long bundles that turn into tendons
    b = fb; m([u(.78, .040, .012), l(.20, .058, .022), l(.55, .040, .036), l(1.0, .012, .032)], [.014, .036, .026, .008], .8, l.o, fibres=6)
    m([l(-.02, .040, -.005), l(.30, .066, -.012), l(.65, .046, -.006), l(1.02, .022, .012)], [.014, .034, .023, .008], .8, l.o, fibres=6)
    m([l(-.02, .012, -.034), l(.32, .036, -.050), l(.70, .026, -.036), l(1.02, .012, -.022)], [.015, .034, .022, .008], .8, -l.f, fibres=5)
    m([l(.02, -.030, -.020), l(.32, -.044, -.024), l(.70, -.030, -.012), l(1.0, -.016, .0)], [.014, .034, .020, .008], .8, -l.o, fibres=5)
    m([l(.0, -.020, .034), l(.30, -.032, .046), l(.68, -.016, .038), l(1.0, -.006, .028)], [.014, .034, .021, .008], .8, l.f, fibres=5)
    hand(s, side, W, K, b * .94)


def hand(s, side, W, K, b):
    h = Frame(W, K, side, (0, -1, .5)); back = h.f; o = h.o
    s.sweep([W, h(.45), K], [.043 * b, .054 * b, .060 * b], .56, back, k=.02)
    # three fingers and a thumb, half closed, claws down
    down = np.array((0, 0, -1.0))
    for i, (w, ln, sp) in enumerate(((-.040, .92, -.25), (.002, 1.05, .02), (.042, .95, .28))):
        kn = K + o * w * b + back * .010
        d1 = (h.b - h.a) / np.linalg.norm(h.b - h.a) * .75 + back * .45 + o * sp * .5; d1 /= np.linalg.norm(d1)
        p1 = kn + d1 * .056 * ln * b
        d2 = down * .92 + back * .10 + o * sp * .3; d2 /= np.linalg.norm(d2); p2 = p1 + d2 * .050 * ln * b
        d3 = down * .75 - back * .55 + o * sp * .1; d3 /= np.linalg.norm(d3); p3 = p2 + d3 * .026 * ln * b
        s.sweep([kn - d1 * .01, p1], [.0225 * b, .0185 * b], k=.008, fibres=3, depth=.0015)
        s.sweep([p1, p2], [.0195 * b, .0165 * b], k=.005, fibres=3, depth=.0015)
        s.sweep([p2, p3], [.0165 * b, .0145 * b], k=.005)
        for q, r in ((kn, .0245), (p1, .021), (p2, .018)): s.sweep([q + back * .003, q + back * .0031], r * b, k=.006, rough=.002, freq=60)
        s.sweep([W + o * w * .4 * b + back * .022 * b, h(.55) + o * w * .8 * b + back * .030 * b, kn + back * .012], [.007 * b, .008 * b, .009 * b], k=.008)   # tendon
        s.horn([p3 - d3 * .012, p3 + d3 * .022 + back * .004, p3 + down * .052 - back * .022], [.0135 * b, .011 * b, .001], rings=120, ring=.0012, k=.003)
    t0 = h(.25) - o * .040 * b; t1 = h(.75) - o * .068 * b + back * .012; t2 = t1 + down * .040 * b + back * .018 - o * .002; t3 = t2 + down * .022 + back * .004 + o * .008
    s.sweep([t0, t1], [.028 * b, .021 * b], k=.012); s.sweep([t1, t2, t3], [.021 * b, .017 * b, .014 * b], k=.005)
    s.horn([t3 + (0, 0, .01), t3 + down * .022, t3 + down * .048 + o * .016], [.013 * b, .010 * b, .001], rings=120, ring=.0012, k=.003)


def leg(s, side, J=J):
    k = '.L' if side > 0 else '.R'
    H, N, A, B = (J[n + k] for n in ('hip', 'knee', 'ankle', 'ball'))
    t = Frame(H, N, side); c = Frame(N, A, side)
    m = lambda pts, r, fl, up, **a: s.muscle(pts, r, fl, up, mirror=False, **a)
    s.sweep([H, t(.5), N], [.085, .068, .046], k=.03)
    s.sweep([N, c(.4), A], [.044, .042, .028], k=.02)
    m([H + (.02 * side, .07, .045), t(.15, .035, -.075), t(.55, .040, -.030)], [.03, .058, .018], .7, (0, 1, 0), fibres=6)    # glute
    m([H + (.03 * side, -.03, .05), t(.45, .008, .058), t(.98, 0, .034)], [.018, .040, .013], .8, t.f, fibres=5)     # rectus
    m([t(.05, .055, .010), t(.52, .055, .022), t(.96, .024, .026)], [.018, .043, .015], .8, t.o, fibres=5)          # outer quad
    m([t(.30, -.035, .035), t(.68, -.036, .040), t(.98, -.024, .022)], [.014, .036, .016], .8, t.f, fibres=4)       # inner quad
    m([t(.0, -.04, -.01), t(.40, -.052, .0), t(.85, -.030, -.005)], [.022, .040, .012], .8, -t.o, fibres=5)
    m([H + (.01 * side, .05, -.01), t(.50, .025, -.056), c(.10, .030, -.026)], [.018, .038, .011], .8, -t.f, fibres=5)
    m([H + (-.02 * side, .05, -.02), t(.50, -.022, -.056), c(.10, -.026, -.026)], [.018, .038, .011], .8, -t.f, fibres=5)
    s.sweep([N + (0, -.022, .004), N + (0, -.026, -.012)], [.026, .022], .8, k=.010)                                  # knee cap
    m([c(.02, .024, -.026), c(.32, .026, -.046), c(.72, .008, -.030)], [.014, .034, .010], .85, -c.f, fibres=4)     # calf
    m([c(.02, -.024, -.026), c(.36, -.026, -.044), c(.72, -.008, -.030)], [.014, .034, .010], .85, -c.f, fibres=4)
    m([c(.05, .012, .024), c(.35, .020, .024), c(.90, -.004, .020)], [.012, .024, .009], .8, c.f, fibres=4)
    m([c(.10, .036, .004), c(.45, .032, -.004), c(.95, .020, -.004)], [.010, .020, .008], .8, c.o, fibres=3)
    s.sweep([c(.60, 0, -.032), c(1.0, 0, -.034), A + (0, .034, -.045)], [.013, .010, .016], k=.012)                  # heel tendon
    s.sweep([A + (0, .025, -.052), A + (0, .012, -.02)], [.026, .030], k=.016)
    f = B - A; f[2] = 0; f /= np.linalg.norm(f); o = np.array((-f[1], f[0], 0)); o *= np.sign(o[0] * side)
    s.sweep([A, (A + B) / 2 + (0, 0, .018), B], [.031, .038, .045], .72, k=.018)
    for w, ln, sp in ((-.038, .062, -.30), (0, .078, .0), (.038, .066, .32)):
        d = f + o * sp; d /= np.linalg.norm(d)
        p0 = B + o * w - f * .01 + (0, 0, .004); p1 = p0 + d * ln * .5 + (0, 0, .006); p2 = p0 + d * ln + (0, 0, -.006)
        s.sweep([p0, p1, p2], [.022, .0195, .0155], k=.008); s.sweep([p1 + (0, 0, .005), p1 + f * .001 + (0, 0, .005)], .017, k=.006)
        s.sweep([A + o * w * .4 + f * .02 + (0, 0, -.004), (A + B) / 2 + o * w * .75 + (0, 0, .040), p0 + (0, 0, .016)], [.007, .008, .008], k=.008)
        s.horn([p2 - d * .01 + (0, 0, .004), p2 + d * .022 + (0, 0, .007), p2 + d * .046 + (0, 0, -.017)], [.0135, .0105, .001], rings=120, ring=.0012, k=.003)


def horns(s, at, whole=False):
    L = [at(.060, -.030, .045), at(.125, -.050, .075), at(.200, -.030, .100), at(.248, .040, .150), at(.240, .115, .235), at(.205, .150, .315)]
    if whole:      # both horns whole, and longer
        L = [at(.060, -.030, .045), at(.130, -.055, .070), at(.215, -.045, .092), at(.285, .020, .135), at(.300, .095, .220), at(.272, .150, .325), at(.225, .175, .400)]
        s.horn([p * (-1, 1, 1) + (0, .006, -.008 * i / 6) for i, p in enumerate(L)], [.044, .043, .039, .033, .024, .013, .0012], rings=48, ring=.0045, k=.010, flat=.80, up=(0, .5, 1), twist=.7, fibres=5, depth=.005, rough=.003, freq=40, n=44)
    else:
        R = [at(-.060, -.030, .045), at(-.125, -.055, .070), at(-.205, -.045, .090), at(-.258, .015, .130), at(-.266, .060, .175)]
        s.horn(R, [.046, .044, .039, .034, .030], rings=48, ring=.0045, k=.010, flat=.80, up=(0, .5, 1), twist=.7, fibres=5, depth=.005, rough=.004, freq=50, n=40)
        s.sweep([at(-.262, .095, .215), at(-.264, .066, .182), at(-.240, .055, .200)], [.034, .022, .018], op=1, k=.001, mat=BONE, rough=.014, freq=60)
    s.horn(L, [.044, .043, .039, .033, .024, .013, .0012] if whole else [.044, .042, .037, .030, .018, .0015], rings=48, ring=.0045, k=.010, flat=.80, up=(0, .5, 1), twist=.7, fibres=5, depth=.005, rough=.003, freq=40, n=44)


def head(s, giant=False, lord=None):
    s.part = HEAD
    c = np.array((0, -.215, .900))
    at = lambda x, f, z: c + (x, -f, z)      # x across, f forward, z up
    # skull: low and long; the face leans back so it can be read from above
    s.sweep([at(0, -.055, .012), at(0, .015, .020), at(0, .065, .004)], [.076, .082, .056], .74, k=.02, mat=BONE)
    s.sweep([at(0, .045, -.008), at(0, .115, -.022), at(0, .172, -.044)], [.060, .046, .033], .72, k=.014, mat=BONE)       # upper jaw
    s.sweep([at(-.072, -.01, -.03), at(-.050, .06, -.040), at(-.030, .14, -.048)], [.024, .020, .014], k=.018, mirror=True, mat=BONE)
    # jaw muscles over the back of the skull
    s.muscle([at(.030, -.055, .066), at(.080, -.020, .022), at(.088, .010, -.040)], [.022, .034, .016], .55, (1, 0, .4), fibres=6, k=.012)
    s.muscle([at(.086, .020, -.018), at(.094, -.005, -.060), at(.080, -.02, -.105)], [.016, .030, .014], .6, (1, 0, 0), fibres=5, k=.012)
    # brow: two heavy ledges that slope down to the nose and leave the eyes in shadow
    s.sweep([at(.006, .108, -.008), at(.036, .088, .022), at(.074, .046, .042), at(.104, -.005, .040)], [.011, .022, .025, .012], .72, (0, -.6, 1), k=.007, mat=BONE, rough=.004, mirror=True)
    s.sweep([at(0, .150, -.020), at(0, .100, .008), at(0, .040, .055), at(0, -.05, .078)], [.008, .013, .017, .010], .8, k=.012, mat=BONE, rough=.005, freq=45)  # crest
    s.sweep([at(.038, .118, -.036), at(.072, .066, -.034), at(.100, .010, -.018)], [.011, .019, .013], .75, (0, -.3, 1), k=.009, mat=BONE, rough=.003, mirror=True)     # cheekbone
    # sockets: slanted slits, deep and dark; nose: two torn slots
    s.sweep([at(.030, .110, -.012), at(.052, .086, -.002), at(.078, .052, .012)], [.007, .0135, .008], .8, (0, .4, 1), k=.004, op=1, mirror=True, mat=HIDE)
    s.sweep([at(.012, .186, -.036), at(.013, .150, -.012), at(.009, .112, .004)], [.0075, .0090, .002], .8, (1, 0, 0), k=.004, op=1, mirror=True, mat=HIDE)
    for i in range(4):   # folds of bone across the snout
        f = .100 + i * .014
        s.sweep([at(-.034 + i * .003, f - .010, -.012 - i * .005), at(.002, f + .008, .006 - i * .007), at(.034 - i * .003, f - .010, -.012 - i * .005)], [.002, .0045, .002], k=.004, mat=BONE)
    # lower jaw: a long straight trap, hinged far back
    s.part = JAW
    # The giant of the title keeps its mouth shut: the same jaw, turned up about its hinge until the teeth cross.
    a = np.radians(15 if giant else 0); hinge = (-.030, -.050)
    jw = lambda x, f, z: at(x, hinge[0] + (f - hinge[0]) * np.cos(a) - (z - hinge[1]) * np.sin(a), hinge[1] + (f - hinge[0]) * np.sin(a) + (z - hinge[1]) * np.cos(a))
    s.sweep([jw(.088, -.030, -.050), jw(.086, .006, -.112), jw(.060, .085, -.140), jw(.026, .160, -.150)], [.018, .026, .024, .022], [.8, .75, .8, .9], (1, 0, 0), k=.010, mat=BONE, rough=.005, mirror=True)
    s.sweep([jw(-.028, .162, -.150), jw(0, .176, -.152), jw(.028, .162, -.150)], [.022, .025, .022], k=.008, mat=BONE, rough=.005)
    s.sweep([jw(0, -.01, -.120), jw(0, .08, -.150), jw(0, .15, -.158)], [.070, .052, .030], .30, k=.010, mat=HIDE, fibres=6, depth=.003)
    for x, d in ((.018, .020), (-.014, .014)): s.horn([jw(x, .178, -.160), jw(x * 1.1, .186, -.172 - d * .5), jw(x * .8, .180, -.176 - d)], [.010, .008, .001], rings=110, ring=.0015)
    s.part = HEAD
    # throat: heat far behind the teeth
    deep = dict(heat=.30, reach=.085) if giant else dict(heat=.55, reach=.07)
    s.sweep([at(0, .150, -.098), at(0, .07, -.088), at(0, -.030, -.066)], [.034, .056, .040], [.75, .62, .7], k=.006, op=1, mat=HOT, **deep)
    if giant:       # seen from below and very large: a small core far back, with ribs and a tongue dark against it
        s.sweep([at(0, -.020, -.070), at(0, -.062, -.062)], [.010, .020], .8, op=2, heat=1.0, reach=.060)
        for i, f in enumerate((-.006, .022, .050, .080)):
            w = .036 + .005 * i; s.sweep([at(-w, f + .006, -.108), at(-w * .8, f, -.070), at(.003, f - .004, -.056 - i * .003), at(w * .8, f, -.070), at(w, f + .006, -.108)], [.006, .0065, .0075, .0065, .006], .9, k=.004, rough=.003, freq=60, fibres=3, depth=.0012)
        s.sweep([at(.002, -.020, -.112), at(-.003, .050, -.108), at(.004, .110, -.112), at(.010, .140, -.106)], [.026, .028, .018, .004], .45, (0, 0, 1), k=.006, fibres=6, depth=.003, rough=.004, freq=40)
        s.hot.append((*at(0, -.045, -.066), .016))
        # embers banked behind the teeth: what the soldier sees of its fire when the head is bent over him
        s.part = JAW; s.sweep([jw(-.050, .050, -.112), jw(-.038, .105, -.108), jw(0, .140, -.108), jw(.038, .105, -.108), jw(.050, .050, -.112)], [.013, .017, .018, .017, .013], .9, (0, 0, 1), k=.002, mat=HOT, heat=.50, reach=.001, fibres=5, depth=.004, rough=.008, freq=45)
        s.part = HEAD
    else:
        s.sweep([at(0, .005, -.074), at(0, -.05, -.066)], [.030, .040], .8, op=2, heat=1.0, reach=.035)
        for q in ((0, .06, -.09), (0, -.01, -.07)): s.hot.append((*at(*q), .022))
    # torn hide stretched between the jaws
    for x, f, r in ((.088, .040, .0065), (.080, .056, .0045), (.085, .022, .008)):
        s.sweep([at(x - .004, f + .008, -.030), at(x - .012, f + .004, -.080), at(x - .006, f - .004, -.125)], [r * 1.7, r, r * 1.9], .6, (1, -.4, 0), k=.010, mirror=True, vary=.002, fibres=3, depth=.0015)
    # teeth: crowded, uneven, no two alike; the back ones small, the front ones long
    rng = np.random.default_rng(5); bite = .66 if giant else 1      # shorter teeth, so that a nearly shut mouth still shows light
    up = [(.058, .068, .020), (.055, .084, .026), (.050, .100, .024), (.045, .116, .036), (.039, .134, .058), (.030, .152, .034), (.020, .168, .044), (.007, .178, .030)]
    lo = [(.066, .070, .024), (.061, .088, .030), (.055, .106, .026), (.049, .124, .036), (.032, .160, .030), (.019, .176, .038), (.006, .182, .026)]
    for sd in (1, -1):
        s.part = HEAD
        for x, f, ln in up:
            if (sd, f) == (-1, .152): continue
            ln *= rng.uniform(.8, 1.2) * bite; r = .0055 + ln * .11; p = at(x * sd, f, -.056)
            s.horn([p + (0, .004, .014), p + (.002 * sd, -.003, -ln * .4), p + (rng.normal(0, .003), .004, -ln)], [r, r * .8, .0006], mat=TOOTH, rings=0, ring=0, k=.002, flat=.85)
        s.part = JAW
        for x, f, ln in lo:
            if (sd, f) == (1, .106): continue
            ln *= rng.uniform(.8, 1.2) * bite; r = .0055 + ln * .11; p = jw(x * sd, f, -.130)
            s.horn([p - (0, 0, .014), p + (.003 * sd, -.003, ln * .4), p + (rng.normal(0, .003), .003, ln)], [r, r * .8, .0006], mat=TOOTH, rings=0, ring=0, k=.002, flat=.85)
    s.part = JAW     # tusks, the right one snapped
    s.horn([jw(.050, .135, -.140), jw(.071, .162, -.122), jw(.080, .176, -.075), jw(.072, .186, -.025)], [.016, .0165, .012, .0008], rings=60, ring=.0015, mat=TOOTH, k=.004)
    s.horn([jw(-.050, .135, -.140), jw(-.072, .162, -.122), jw(-.083, .172, -.086)], [.017, .0175, .0135], rings=60, ring=.0015, mat=TOOTH, k=.004, rough=.004, freq=70)
    s.part = HEAD    # eyes: coals deep in the sockets
    s.sweep([at(.040, .080, -.006), at(.062, .054, .004)], [.0050, .0062], .8, (0, .4, 1), k=.001, mat=HOT, op=0, mirror=True, heat=.8, reach=.001)
    # horns
    if lord: lord.horns(s, at)
    else: horns(s, at, giant)
    for a, b, t, r in (((.090, .005, .040), (.130, .030, .058), (.146, .072, .088), .014), ((.096, -.02, .0), (.138, .0, .0), (.158, .037, .018), .011)):   # lesser horns
        s.horn([at(*a), at(*b), at(*t)], [r, r * .8, .001], rings=80, ring=.0016, mirror=True, vary=.005, k=.006, fibres=3, depth=.002)
    s.part = 0


def plates(s, comb=1.0, shoulders=True):
    # spine: hooked blades of bone, tallest over the hump, uneven like a broken comb
    rng = np.random.default_rng(11)
    line, nrm = s.snap(curve([(0, .165, .44), (0, .165, .54), (0, .205, .66), (0, .212, .78), (0, .150, .89), (0, .045, .95)], 9))
    size = np.multiply([.018, .024, .036, .040, .066, .098, .060, .084, .034], comb)
    for i, (q, d, h) in enumerate(zip(line, nrm, size)):
        d = d * (0, 1, 1); d /= np.linalg.norm(d); lean = rng.normal(0, .10); w = .022 + h * .16
        back = np.array((0, .35, -.6)) if i < 5 else np.array((0, .85, .1))
        s.sweep([q - d * .035, q + d * .008, q + d * h * .55 + (lean * h, 0, 0), q + d * h + back * h * .55 + (lean * h * 2, 0, 0)],
                [w * 1.15, w, w * .62, .0012], [.62, .5, .42, .5], (1, 0, 0), k=.012, mat=BONE if h > .055 else HIDE, p=1.6, fibres=4, depth=.003, rough=.005, freq=42)
        for sd in (1, -1): s.sweep([q + (.004 * sd, 0, 0), q + (.034 * sd, 0, 0) - d * .008], [.014, .007], .8, d, k=.010, mat=HIDE, rough=.003, freq=50)
    # shoulders: bone has grown over the right one; on the left only burnt hide has hardened
    def cap(sd, g, mat, rows):
        X = lambda x, y, z: (x * sd, y, z)
        w = lambda k: [.030 * g * k, .050 * g * k, .046 * g * k, .030 * g * k, .004]; th = [.012 * g, .017 * g, .015 * g, .010, .003]; up = [.0, .004, .010, .015, .018]
        for q, k, more in rows: s.plate([X(*x) for x in q], w(k), np.multiply(th, 1 + more * 12), np.add(up, more), mat=mat)
    if shoulders:
        cap(-1, 1.18, BONE, [([(.245, -.035, .87), (.300, -.030, .83), (.330, -.045, .77)], .80, .004), ([(.170, .030, .92), (.250, .012, .90), (.322, .010, .845)], 1.15, .010)])
        cap(-1, 1.10, HIDE, [([(.300, .020, .79), (.325, .030, .74), (.330, .020, .68)], .85, .0), ([(.130, .090, .90), (.185, .100, .88), (.250, .105, .83)], .90, .003)])
        cap(1, 1.0, HIDE, [([(.298, .020, .80), (.322, .010, .745), (.325, .015, .69)], .86, .0), ([(.180, .020, .92), (.250, .020, .90), (.312, .0, .845)], 1.05, .006), ([(.235, .060, .86), (.295, .065, .80), (.318, .075, .74)], .75, .0)])
        for a, b, c, r in (((-.250, .025, .900), (-.290, .035, .950), (-.300, .070, .990), .024), ((-.215, .06, .90), (-.232, .085, .950), (-.225, .120, .975), .015)):
            s.horn([a, b, c], [r, r * .8, .001], rings=60, ring=.002, k=.009, fibres=4, depth=.003)
    # the right forearm: a club of fused plates and spikes
    l = Frame(J['elbow.R'], J['wrist.R'], -1, (0, -1, .6), FORE[-1])
    for t, o, f, w in ((.72, .06, .015, .044), (.44, .08, .012, .052), (.16, .08, .0, .050), (-.08, .06, -.02, .042)):
        s.plate([l(t - .14, o, f - .004), l(t + .08, o, f), l(t + .36, o, f + .004)], [w * .7, w * 1.05, w, w * .7, .004], [.012, .016, .014, .010, .003], [.0, .003, .006, .010, .013], mat=HIDE)
    for t, r, ln in ((.10, .015, .040), (.40, .020, .055)):
        s.horn([l(t, .060, .0), l(t - .06, .072 + ln * .45, -.012), l(t - .24, .074 + ln * .8, -.03)], [r, r * .8, .001], rings=70, ring=.0018, k=.007, fibres=4, depth=.002)
    l = Frame(J['elbow.L'], J['wrist.L'], 1, (0, -1, .6), FORE[1])
    for t, w in ((.15, .032), (.50, .034), (.82, .024)):
        s.plate([l(t - .16, .07, 0), l(t + .04, .07, 0), l(t + .28, .06, 0)], [w * .7, w, w * .9, w * .5, .003], [.010, .013, .011, .008, .003], [.0, .002, .005, .008, .010], mat=HIDE)
    for kk, sd in (('.L', 1), ('.R', -1)):   # knees and shins
        c = Frame(J['knee' + kk], J['ankle' + kk], sd)
        s.plate([c(-.16, 0, .05), c(.05, 0, .05), c(.60, 0, .03)], [.022, .031, .024, .015, .003], .012, [.002, .006, .005, .004, .004], mat=HIDE)


def furnace(s):
    # chest: the breastbone has split and the furnace shows behind burnt ribs
    s.cut([(.010, -.150, .800), (-.004, -.160, .750), (.010, -.150, .690), (-.008, -.118, .630), (.006, -.080, .570), (-.004, -.07, .52)], [.004, .019, .029, .025, .013, .001], 1.7, (0, 1, 0), rough=.014, freq=34, leak=.055, reach=.036)
    for z, y, h, w in ((.765, -.156, .010, .034), (.728, -.158, .012, .042), (.692, -.150, .010, .044), (.655, -.134, .012, .040), (.620, -.112, .008, .032)):
        for sd in (1, -1):
            gap = .004 + .010 * (hash((z, sd)) % 7) / 7
            s.sweep([(w * sd, y + .012, z - h), (w * .55 * sd, y + .006, z + h * .4), (gap * sd, y + .004, z + h)], [.0085, .0068, .0035], .8, (0, 1, 0), k=.004, rough=.002, freq=60, fibres=3, depth=.001)


def fissures(s):
    # Every crack is placed by hand, and no side repeats the other.
    s.crack([(.012, -.16, .735), (.070, -.16, .765), (.135, -.13, .775), (.20, -.09, .80)], [.0100, .0075, .005, .0008], .035, 3, seed=31)
    s.crack([(-.010, -.16, .690), (-.065, -.16, .668), (-.120, -.12, .690)], [.0095, .006, .0008], .035, 2, seed=32)
    s.crack([(-.008, -.12, .630), (-.045, -.10, .585), (-.10, -.08, .565)], [.008, .005, .0008], .03, 1, seed=35)
    k = lambda n, sd: J[n + ('.L' if sd > 0 else '.R')]
    # right: one long wound from the hump over the shoulder
    s.crack([(-.030, .200, .77), (-.070, .150, .87), (-.110, .070, .925), (-.125, -.015, .920), (-.150, -.095, .855)], [.001, .009, .0135, .0105, .001], .05, 5, seed=41)
    # left: two shorter ones, further back and further out
    s.crack([(.085, .105, .905), (.115, .015, .925), (.095, -.06, .905)], [.001, .0115, .001], .045, 3, seed=52)
    s.crack([(.050, .205, .755), (.105, .195, .705), (.150, .165, .650), (.165, .12, .59)], [.001, .0115, .0085, .001], .045, 3, seed=45)
    s.crack([(-.075, .190, .66), (-.095, .165, .59)], [.001, .006, .001], .03, 2, seed=48)
    l = Frame(k('elbow', 1), k('wrist', 1), 1, (0, -1, .6), FORE[1])
    s.crack([l(-.05, .0, .05), l(.25, .010, .065), l(.55, -.010, .060), l(.92, .0, .045)], [.001, .0095, .0105, .001], .042, 4, seed=61)
    u = Frame(k('shoulder', -1), k('elbow', -1), -1); l = Frame(k('elbow', -1), k('wrist', -1), -1, (0, -1, .6), FORE[-1])
    s.crack([u(.55, .02, .06), u(.95, .0, .05), l(.25, -.022, .062)], [.001, .0085, .001], .035, 3, seed=64)
    s.crack([l(.48, .012, .062), l(.80, -.004, .055), l(1.12, .010, .040)], [.001, .0095, .001], .035, 2, seed=67)
    for q, w, sd in (([(-.02, .215, .80), (.03, .175, .87), (.055, .10, .915), (.03, .03, .94)], .0065, 81), ([(-.16, .12, .88), (-.19, .05, .91), (-.23, -.03, .895)], .006, 82), ([(.17, .13, .85), (.215, .08, .88), (.25, .01, .89)], .0065, 83),
                     ([(.27, .04, .84), (.31, .03, .78), (.32, .01, .70)], .006, 84), ([(-.03, .215, .70), (-.10, .19, .72), (-.16, .15, .74)], .006, 85), ([(.02, .20, .66), (.07, .18, .60), (.08, .155, .53)], .005, 86),
                     ([(.10, .02, .925), (.17, -.02, .915), (.22, -.05, .87)], .0055, 87)):
        s.crack(q, [.001, w, w * .8, .001], .032, 4, seed=sd, sinew=False, depth=1.9)
    s.crack([(.012, -.175, .915), (.045, -.14, .960), (.040, -.06, .99)], [.0006, .0050, .0006], .022, 3, jag=.006, seed=77, sinew=False)       # split skull
    s.crack([(-.02, -.22, .96), (-.055, -.17, .97), (-.05, -.12, .98)], [.0006, .0035, .0006], .016, 2, jag=.005, seed=78, sinew=False)


def crouch(p):
    """Lower and wider than the sculpt: the legs fold, the hands stay on their level."""
    p = np.array(p, 'f8'); x, z = np.abs(p[..., 0]), p[..., 2]
    limb = smoothstep(.245, .295, x) * (1 - smoothstep(.62, .80, z))
    front = smoothstep(.10, .20, -p[..., 1]) * smoothstep(.66, .80, z)      # the head, carried low before the chest
    p[..., 2] = z - .080 * ((1 - limb) * smoothstep(.03, .40, z) + limb * smoothstep(.28, .72, z)) - .022 * front
    p[..., 2] -= .015 * (1 - limb) * (1 - smoothstep(.02, .36, z))      # soles on the ground
    p[..., 0] *= 1 + .06 * smoothstep(.55, .75, z) * (1 - smoothstep(.13, .30, x) * .6)
    p[..., 1] += .030 - .030 * smoothstep(.45, .85, z) - .022 * front
    return p * (.885, .885, .95)


def build(vox=.004, giant=False, lord=None):
    s = Sculpt((-.50, -.44, -.015), (.50, .36, lord.top if lord else 1.34 if giant else 1.27), vox)
    torso(s)
    for sd, b in ((1, 1.04), (-1, 1.14)): arm(s, sd, b); leg(s, sd)
    plates(s, lord.comb, False) if lord else plates(s)
    if lord: lord.shoulders(s)
    head(s, giant, lord); furnace(s); s.keep_base(); (lord.cracks if lord else fissures)(s)
    return finished(s, crouch, .0050 if giant else .0056 if lord else .0072)


JOINTS = {k: crouch(v) for k, v in J.items()}
SOCKETS = {'core': ('chest', tuple(crouch((0, -.13, .69)))), 'mouth': ('head', tuple(crouch((0, -.33, .82))))}


FOCUS = [(crouch((0, -.25, .87)), .27, .6), (JOINTS['knuckle.L'] - (0, 0, .04), .13, .35), (JOINTS['knuckle.R'] - (0, 0, .04), .13, .35)]     # face and fists get more triangles


def skeleton(rig, extra=None):
    q = JOINTS; at = lambda *p: tuple(crouch(p))
    def side(k):
        g = 1 if k == '.L' else -1
        S, E, W, K, H, N, A, B = (q[n + k] for n in ('shoulder', 'elbow', 'wrist', 'knuckle', 'hip', 'knee', 'ankle', 'ball'))
        d = np.array((0, 0, -1.0))
        return {'clavicle': (at(.05 * g, .02, .86), S), 'upper_arm': (S, E), 'forearm': (E, W), 'hand': (W, K), 'fingers': (K, K + d * .11 + (0, -.03, 0)),
                'thumb': (W + (K - W) * .3 + (-.045 * g, 0, 0), W + (K - W) * .8 + (-.07 * g, -.01, -.03)),
                'thigh': (H, N), 'shin': (N, A), 'foot': (A, B), 'toes': (B, B + (0, -.07, -.01))}
    mid = {'hips': (q['pelvis'], q['spine']), 'spine': (q['spine'], q['chest']), 'chest': (q['chest'], q['neck']), 'neck': (q['neck'], q['head']),
           'head': (q['head'], at(0, -.33, .90)), 'jaw': (at(0, -.195, .85), at(0, -.36, .755))}
    tup = lambda m, e='': {k + e: (tuple(map(float, a)), tuple(map(float, b))) for k, (a, b) in m.items()}
    arm = rig.skeleton(rig.HUMANOID, move={**tup(mid), **tup(side('.L'), '.L')}, extra=extra, leave_out=('prop.L', 'prop.R'))
    return arm, tup(side('.R'), '.R'), {HEAD: 'head', JAW: 'jaw'}


def clips(rig, arm):
    import act
    q = JOINTS; T = np.pi * 2; sin = np.sin; c0 = sin(-.7)
    # The head is held up a little, so its face shows from the hill the game is seen from.
    lift = {'neck': (-6, 0, 0), 'head': (-14, 0, 0), 'upper_arm.R': (5, -2.5, 0)}
    def breathe(t):
        b = sin(T * t / 1.8); c = sin(T * t / 1.8 - .7) - c0
        return {'chest': (-1.8 * b, 0, 0), 'clavicle.L': (0, -2.6 * b, 0), 'clavicle.R': (0, 2.6 * b, 0), 'head': (1.4 * c, 0, 0), 'move:hips': (0, 0, .004 * b),
                'upper_arm.L': (2.0 * c, 0, 0), 'upper_arm.R': (-1.6 * c, 0, 0), 'forearm.L': (-1.5 * c, 0, 0), 'fingers.L': (-5 * c, 0, 0), 'fingers.R': (4 * c, 0, 0)}
    trunk = ('hips', 'spine', 'chest'); st = act.Stage(rig, arm, lift, {'head': (5.5, .42, .012, trunk), **{n: (6.5, .4, .020, trunk) for n in ('hand.L', 'hand.R', 'fingers.L', 'fingers.R')}})
    st.mesh = next((o for o in rig.bpy.data.objects if o.type == 'MESH'), None)
    zero = {k: (0, 0, 0) for k in ('move:hips', *trunk, 'neck', 'head', 'jaw', *(b + s for b in ('clavicle', 'upper_arm', 'forearm', 'hand', 'fingers', 'thigh', 'foot', 'toes') for s in ('.L', '.R')))}
    def P(move=(0, 0, 0), L=(), R=(), l=(0, 0, 0), r=(0, 0, 0), **a):
        """`L`, `R`: an arm from shoulder to claws: upper arm, forearm, hand, fingers, collarbone; x below 0 lifts it forwards, y above 0 outwards,
        for both; an arm above the shoulder spreads with y below 0. `l`, `r`: how far the feet are from where they stand."""
        o = {**zero, 'move:hips': move, **{k.replace('__', '.'): v for k, v in a.items()}}
        for k, g, joints in (('.L', -1, L), ('.R', 1, R)):
            for b, v in zip(('upper_arm', 'forearm', 'hand', 'fingers', 'clavicle'), joints):
                x, y, z = v if isinstance(v, tuple) else (v, 0, 0); o[b + k] = (x, g * y, -g * z)
        for k, d in (('.L', l), ('.R', r)): o['at:foot' + k] = tuple(float(x) for x in q['ankle' + k] + d)
        return o

    # it smells for the enemy: a slow swing low to one side, a stop, a quick turn, a lift of the muzzle
    idle = [(0, P()), (.9, P((.010, 0, 0), neck=(3, 0, 10), head=(6, 5, 14), jaw=(-7, 0, 0), chest=(1, 0, 3))), (1.5, P((.012, 0, 0), neck=(3, 0, 12), head=(4, 4, 17), jaw=(-9, 0, 0), chest=(1, 0, 4))),
            (2.1, P((-.010, 0, 0), neck=(-3, 0, -8), head=(-7, -5, -13), jaw=(4, 0, 0), chest=(0, 0, -3))), (3.0, P((-.008, 0, 0), neck=(-2, 0, -8), head=(-9, -3, -10), jaw=(7, 0, 0), chest=(0, 0, -2)))]
    # it comes down on both feet and drives a fist into the ground to stop itself
    air = P((0, .10, .62), L=((-110, -30, 0), -30, 0, -30), R=((-150, -14, 0), -40, 0, -60), l=(.02, .20, .52), r=(-.02, .26, .44), hips=(-8, 0, 0), chest=(-14, 0, -10), head=(-12, 0, 0), jaw=(20, 0, 0))
    hit = P((0, .010, -.070), L=((-10, 30, 0), -20, 0, -20), R=((-66, 4, 0), -14, 0, -70), hips=(12, 0, 0), spine=(5, 0, 4), chest=(16, 0, 10), head=(-16, 0, -6), jaw=(16, 0, 0))
    sink = P((0, .010, -.165), L=((22, 34, 0), -30, 0, -20), R=((-52, -4, 0), -4, 0, -80), hips=(22, 0, 0), spine=(12, 0, 6), chest=(24, 8, 14), neck=(-6, 0, 0), head=(-14, 0, -8), jaw=(-12, 0, 0))
    heave = P((0, .008, .008), L=((-4, 14, 0), -22, 0, -30), R=((-6, 14, 0), -26, 0, -40), hips=(-2, 0, 0), chest=(-8, 0, 0), neck=(-4, 0, 0), head=(-8, 0, 0), jaw=(8, 0, 0))
    brace = P((0, .03, -.030), L=((-10, -5, 0), (-10, -5, 0), 0, -18), R=((-12, -5, 0), (-10, -5, 0), 0, -18), hips=(3, 0, 0), chest=(6, 0, 0), head=(-16, 0, 0), jaw=(-13, 0, 0))

    # a hook that starts in the hips: the whole back turns away before the arm comes round
    wind = P((-.016, .060, -.020), L=((-34, 18, 0), -40, 0, -30), R=((-134, -22, 0), -58, 0, -60), hips=(-4, 0, -16), spine=(-4, 0, -12), chest=(-10, 0, -26), neck=(0, 0, 14), head=(-4, 0, 26), jaw=(6, 0, 0))
    blow = P((.012, -.060, -.075), L=((34, 26, 0), -40, 0, -20), R=((-58, -10, 0), -4, 0, -70), hips=(10, 0, 14), spine=(6, 0, 10), chest=(20, 0, 26), neck=(-6, 0, -12), head=(-18, 0, -20), jaw=(24, 0, 0))
    through = {**blow, 'move:hips': (.018, -.062, -.095), 'chest': (24, 0, 36), 'upper_arm.R': (-40, -26, 0), 'jaw': (14, 0, 0)}
    # the hammer: both fists over the head, then the whole back behind them
    lifted = P((0, .050, .010), L=((-142, 2, 0), (-20, -24, 0), 0, -80), R=((-142, 2, 0), (-20, -24, 0), 0, -80), hips=(-10, 0, 0), spine=(-10, 0, 0), chest=(-18, 0, 0), neck=(4, 0, 0), head=(2, 0, 0), jaw=(16, 0, 0))
    hammer = P((0, -.055, -.120), L=((-62, -14, 0), (-8, -14, 0), 0, -80), R=((-62, -14, 0), (-8, -14, 0), 0, -80), hips=(18, 0, 0), spine=(12, 0, 0), chest=(20, 0, 0), neck=(-10, 0, 0), head=(-24, 0, 0), jaw=(26, 0, 0))
    ground = {**hammer, 'move:hips': (0, -.045, -.150), 'chest': (26, 0, 0), 'jaw': (-8, 0, 0), 'head': (-14, 0, 0)}

    # the voice: it closes over itself, stamps, and throws arms and chest open; then it leans over whoever is there
    clench = P((0, .020, -.095), L=((-46, -22, 0), (-78, -16, 0), 0, -80), R=((-46, -22, 0), (-78, -16, 0), 0, -80), hips=(10, 0, 0), spine=(12, 0, 0), chest=(20, 0, 0), neck=(12, 0, 0), head=(20, 0, 0), jaw=(-18, 0, 0))
    deep = {**clench, 'move:hips': (0, .024, -.125), 'chest': (25, 0, 0), 'head': (24, 0, 0)}
    stamp = P((.012, .020, -.030), L=((-20, 30, 0), (-60, 10, 0), 0, -50), R=((-20, 30, 0), (-60, 10, 0), 0, -50), r=(-.020, -.040, .150), hips=(-2, 0, 0), spine=(-2, 0, 0), chest=(-6, 0, 0), neck=(-4, 0, 0), head=(6, 0, 0), jaw=(-8, 0, 0))
    wide = ((-10, 52, 0), (-26, 84, 0), 0, 14, (0, 14, 0)); voice = P((0, -.015, -.040), L=wide, R=wide, r=(-.025, -.025, 0), hips=(-7, 0, 0), spine=(-8, 0, 0), chest=(-20, 0, 0), neck=(-8, 0, 0), head=(-14, 0, 0), jaw=(30, 0, 0))
    def loud(z, lean, j):
        w = ((10 - lean * .3, 5, 0), (-34, 128, 0), 0, 10, (0, 14, 0)); return P((z * .0008, -.020 - lean * .0012, -.050 - lean * .0016), L=w, R=w, r=(-.025, -.025, 0), hips=(lean * .4, 0, 0), spine=(lean * .3, 0, z * .2), chest=(lean * .4 - 6, 0, z * .5), neck=(-12, 0, z * .3), head=(-16 - lean * .9, 0, z * .7), jaw=(j, 0, 0))
    huff = P((0, .020, -.060), L=((-2, 10, 0), -52, 0, -40), R=((-2, 10, 0), -52, 0, -40), r=(-.025, -.025, 0), hips=(6, 0, 0), spine=(4, 0, 0), chest=(14, 0, 0), neck=(4, 0, 0), head=(6, 0, -6), jaw=(-16, 0, 0))
    ring = act.swell(.38, .42, 1.02, 1.18)
    def rage(r, hz=9.5): return lambda t: {'jaw': (2.6 * r(t) * sin(T * hz * t), 0, 0), 'head': (1.6 * r(t) * sin(T * 8 * t + 1), 0, 2.0 * r(t) * sin(T * 7 * t)), 'chest': (1.3 * r(t) * sin(T * hz * t + 2), 0, 0), 'move:hips': (0, 0, .0035 * r(t) * sin(T * hz * t)),
                'forearm.L': (3.5 * r(t) * sin(T * hz * t), 0, 0), 'forearm.R': (3.5 * r(t) * sin(T * hz * t + .8), 0, 0), 'fingers.L': (9 * r(t) * sin(T * 8 * t), 0, 0), 'fingers.R': (9 * r(t) * sin(T * 8 * t + 1), 0, 0)}

    # the spell: fists up at its sides, then both into the ground, so hard that it is on its knees behind them
    raise_ = P((0, .045, .020), L=((-138, -30, 0), (-34, -10, 0), 0, -80), R=((-138, -30, 0), (-34, -10, 0), 0, -80), hips=(-8, 0, 0), spine=(-8, 0, 0), chest=(-16, 0, 0), neck=(-4, 0, 0), head=(-6, 0, 0), jaw=(10, 0, 0))
    beat = P((0, .030, -.150), L=((-64, 12, 0), (-6, 0, 0), 0, -80), R=((-64, 12, 0), (-6, 0, 0), 0, -80), hips=(24, 0, 0), spine=(14, 0, 0), chest=(22, 0, 0), neck=(-12, 0, 0), head=(-34, 0, 0), jaw=(28, 0, 0))
    press = {**beat, 'move:hips': (0, .030, -.180), 'chest': (25, 0, 0), 'jaw': (18, 0, 0)}
    shock = act.swell(.38, .41, .56, .74)

    struck = P((.012, .045, -.030), L=((-34, 16, 0), -84, 0, 10), R=((14, 8, 0), -88, 0, 10), l=(.01, .06, 0), hips=(-10, 0, -10), spine=(-8, -4, -10), chest=(-18, -4, -16), neck=(-10, 0, -10), head=(-14, -16, -22), jaw=(26, 0, 0))
    reel = P((.004, .050, -.080), L=((-6, 10, 0), -62, 0, -40), R=((-8, 10, 0), -62, 0, -40), l=(.01, .04, 0), hips=(8, 0, 2), spine=(6, 0, 2), chest=(16, 0, 4), neck=(6, 0, 4), head=(12, 8, 10), jaw=(-14, 0, 0))

    # stone: it hauls at its own leg, then reaches out of it, one arm for the sky
    look = P((0, .075, -.030), L=((-10, 10, 0), -40, 0, 0), R=((-6, 10, 0), -40, 0, 0), hips=(4, 0, 0), spine=(5, 0, 0), chest=(8, 0, 0), neck=(0, 0, 0), head=(12, 0, -8), jaw=(4, 0, 0))
    haul = P((.020, .080, -.080), L=((-34, -10, 0), (-24, 0, 0), 0, -60), R=((-38, -10, 0), (-20, 0, 0), 0, -60), hips=(11, 0, 4), spine=(10, 0, 4), chest=(16, 0, 6), neck=(-4, 0, 0), head=(-20, 0, 2), jaw=(22, 0, 0))
    heavy = P((.020, .040, .000), L=((-90, 10, 0), (-74, 0, 0), 0, -50), R=((10, 24, 0), (-70, 0, 0), 0, -70), hips=(-6, 3, -4), spine=(-4, 4, -6), chest=(-6, 4, -10), neck=(2, 0, -4), head=(8, 6, -6), jaw=(-14, 0, 0))
    statue = P((.006, .035, -.040), L=((-132, -4, 0), (-40, -10, 0), (-34, 0, 0), 30, (0, 12, 0)), R=((26, 22, 0), (-58, 4, 0), (-10, 0, 0), -80), hips=(-6, 4, -6), spine=(-8, 5, -7), chest=(-10, 7, -10), neck=(-8, 0, 8), head=(-10, -10, 12), jaw=(31, 0, 0))
    stone = {'foot.L': 0, 'foot.R': 0, 'toes.L': 0, 'toes.R': 0, 'hips': .46, 'spine': .54, 'chest': .62, 'clavicle.R': .60, 'upper_arm.R': .62, 'forearm.R': .66, 'hand.R': .69, 'fingers.R': .72, 'clavicle.L': .66, 'upper_arm.L': .72, 'neck': .74, 'forearm.L': .78, 'head': .84, 'jaw': .84, 'hand.L': .82, 'fingers.L': .84}
    strain = lambda t: {n: np.array(v) * act.smooth(0, .12, t) for n, v in {'head': (1.4 * sin(T * 9 * t), 0, 2.0 * sin(T * 8 * t + 1)), 'jaw': (2.4 * sin(T * 9.5 * t), 0, 0), 'chest': (1.2 * sin(T * 9 * t + 2), 0, 0), 'forearm.L': (3 * sin(T * 9 * t), 0, 0), 'forearm.R': (3 * sin(T * 9 * t + 1), 0, 0), 'fingers.L': (7 * sin(T * 8 * t), 0, 0)}.items()}
    crack = {**statue, 'move:hips': (.010, .040, -.060), 'chest': (-2, 6, 8), 'forearm.L': (-64, 0, 0), 'head': (-4, -6, -4), 'jaw': (10, 0, 0)}
    burst = P((0, .010, .010), L=((0, 50, 0), (-30, 80, 0), 0, 14, (0, 14, 0)), R=((0, 50, 0), (-30, 80, 0), 0, 14, (0, 14, 0)), hips=(-8, 0, 0), spine=(-10, 0, 0), chest=(-22, 0, 0), neck=(-8, 0, 0), head=(-20, 0, 0), jaw=(32, 0, 0))
    folded = P((0, .035, -.060), L=((-10, 10, 0), -96, 0, -40), R=((-10, 10, 0), -96, 0, -40), hips=(4, 0, 0), spine=(2, 0, 0), chest=(6, 0, 0), neck=(4, 0, 0), head=(2, 0, 0), jaw=(-4, 0, 0))
    slump = P((0, .035, -.110), L=((-6, 4, 0), -30, 0, -20), R=((-6, 4, 0), -30, 0, -20), hips=(12, 0, 0), spine=(8, 0, 0), chest=(22, 0, 0), neck=(6, 0, 0), head=(4, 0, 0), jaw=(-12, 0, 0))
    stand = P((0, 0, -.030), L=((-8, 6, 0), -16, 0, -20), R=((-8, 6, 0), -16, 0, -20), hips=(3, 0, 0), chest=(6, 0, 0), head=(2, 0, 0), jaw=(-4, 0, 0)); wet = act.swell(.52, .60, .76, .92)
    def dust(t):        # shakes the last of it off its shoulders
        w = lambda late: wet(t - late) * sin(T * 5.2 * (t - late)) * (1 - act.smooth(.84, .98, t)); s = act.swell(0, .2, .22, .25)(t)
        return {'chest': (1.4 * s * sin(T * 10 * t), 0, 15 * w(0)), 'spine': (0, 0, 8 * w(-.02)), 'head': (1.6 * s * sin(T * 9 * t), 12 * w(.06), -8 * w(.04)), 'jaw': (3 * s * sin(T * 9 * t), 0, 0), 'upper_arm.L': (0, -7 * w(.08), 0), 'upper_arm.R': (0, -7 * w(.08), 0), 'forearm.L': (-10 * w(.12), 0, 0), 'forearm.R': (10 * w(.12), 0, 0)}

    # the end: chest open, one step back that finds nothing, and over like a tree; the fire in its chest is the last thing to be seen
    thrown = P((0, .045, .000), L=((-20, 52, 0), (-56, 40, 0), 0, 14), R=((10, 44, 0), (-56, 34, 0), 0, 14), hips=(-9, 0, 4), spine=(-9, 0, 4), chest=(-22, 0, 8), neck=(-12, 0, 0), head=(-22, 0, 10), jaw=(32, 0, 0))
    stagger = P((.010, .050, -.090), L=((-50, 30, 0), -50, 0, 10), R=((-30, 36, 0), -60, 0, 10), r=(-.010, .130, .040), hips=(4, -4, -4), spine=(6, 0, -4), chest=(12, 0, -8), neck=(8, 0, 0), head=(14, 0, -10), jaw=(-4, 0, 0))
    lean = P((.010, .030, -.170), L=((-70, 30, 0), (-30, 20, 0), 0, 14), R=((-60, 34, 0), (-30, 20, 0), 0, 14), l=(.010, -.120, .030), r=(-.020, -.060, .060), hips=(-34, 0, -2), spine=(-2, 0, 0), chest=(4, 0, -4), neck=(12, 0, 0), head=(18, 0, -6), jaw=(16, 0, 0))
    lie = dict(l=(.050, -.330, .000), r=(-.090, -.400, -.005), foot__R=(-6, -34, -20), thigh__R=(0, 24, 0))
    fall = P((-.015, -.235, -.320), L=((-40, 26, 0), (-26, 82, 0), 0, 14), R=((-28, 40, 0), (-24, 56, 0), 0, 14), hips=(-80, 3, 0), spine=(2, 0, 0), chest=(2, 0, 0), neck=(2, 0, 0), head=(-10, 0, 0), jaw=(30, 0, 0), **lie)
    bounce = P((-.015, -.235, -.320), L=((-10, 14, 0), (-24, 90, 0), 0, 14), R=((-8, 34, 0), (-30, 66, 0), 0, 14), hips=(-83, 3, 0), spine=(-3, 0, 0), chest=(-4, 0, 0), neck=(14, 0, -10), head=(18, 0, -16), jaw=(8, 0, 0), **lie)
    dead = P((-.015, -.235, -.320), L=((16, 0, 0), (-10, 92, 0), 0, 8), R=((14, 14, 0), (-14, 72, 0), 0, 4), hips=(-86, 3, 0), spine=(2, 0, 2), chest=(0, 0, 4), neck=(10, 0, -16), head=(10, 0, -30), jaw=(18, 0, 0), **lie)

    # bored: a bull at the gate. It rakes the ground twice, tosses its horns and blows
    low = lambda r, s: P((.022, .080, -.060), L=((-4, 10, 0), -40, 0, -40), R=((0, 10, 0), -44, 0, -40), r=r, hips=(9, 0, 0), spine=(7, 0, 0), chest=(16, 0, s), neck=(12, 0, 0), head=(14, 0, -s), jaw=(-12, 0, 0), foot__R=(18 if r[1] > .03 else -6, 0, 0))
    horns = lambda z, x: P((.004, .055, -.050), L=((-4, 12, 0), -40, 0, -50), R=((-4, 12, 0), -40, 0, -50), hips=(8, 0, 0), spine=(5, 0, z * .2), chest=(10, 0, z * .4), neck=(6 + x * .5, 0, z * .5), head=(8 + x, z * .9, z * .6), jaw=(-10, 0, 0))
    blowing = P((0, .015, .010), L=((14, 4, 0), -46, 0, -30, (0, 10, 0)), R=((16, 2, 0), -46, 0, -30, (0, 10, 0)), hips=(-3, 0, 0), spine=(-4, 0, 0), chest=(-12, 0, 0), neck=(-6, 0, 0), head=(-12, 0, 0), jaw=(12, 0, 0))

    # it beats its chest, then the voice again
    fist = lambda k, z: P((0, .010, -.030), **{k: ((-44, 14, 0), (-104, 0, -58), 0, -80), 'R' if k == 'L' else 'L': ((-36, 8, 0), (-112, 6, 0), 0, -80)}, hips=(0, 0, 0), spine=(-2, 0, z * .3), chest=(-8, 0, z), neck=(-6, 0, 0), head=(-12, 0, -z * .6), jaw=(12, 0, 0))
    def proud(z, j): return P((0, .020, -.020), L=((0, 4, 0), (-52, 124, 0), 0, -80, (0, 12, 0)), R=((0, 4, 0), (-52, 124, 0), 0, -80, (0, 12, 0)), hips=(-5, 0, 0), spine=(-6, 0, z * .2), chest=(-14, 0, z * .4), neck=(-10, 0, z * .3), head=(-16, 0, z * .7), jaw=(j, 0, 0))
    ring2 = act.swell(1.40, 1.52, 2.95, 3.1); c = st.play; S = P
    return {'idle': c('idle', 3.6, idle, loop=True, layer=breathe),
            'arrive': c('arrive', .7, [(0, air), (.30, hit, 'in'), (.38, sink, 'out'), (.44, sink), (.60, heave), (.70, S())]),
            'brace': c('brace', .4, [(0, S()), (.4, brace, 'out')]),
            'strike': c('strike', .6, [(0, S()), (.17, wind, 'out'), (.20, wind), (.30, blow, 'in'), (.38, through, 'out'), (.60, S())]),
            'cheer': c('cheer', 3.6, [(0, fist('R', 14)), (.16, fist('L', -14)), (.32, fist('R', 14)), (.48, fist('L', -14)), (.64, fist('R', 14)), (.80, fist('L', -14)), (1.20, {**clench, 'move:hips': (0, .118, -.090), 'neck': (0, 0, 0)}), (1.42, proud(0, 34), 'out'), (1.85, proud(12, 32)), (2.40, proud(-12, 30)), (2.95, proud(0, 32)), (3.25, huff), (3.45, fist('L', -14))], loop=True, layer=rage(ring2)),
            'roar': c('roar', 1.6, [(0, S()), (.15, clench, 'out'), (.25, deep), (.335, stamp), (.40, voice, 'in'), (.48, {**voice, 'jaw': (33, 0, 0), 'chest': (-23, 0, 0)}), (.68, loud(11, 16, 32)), (1.05, loud(-6, 15, 33)), (1.22, huff), (1.60, S())], layer=rage(ring)),
            'cast': c('cast', 1.1, [(0, S()), (.08, P((0, 0, -.060), L=((-10, 10, 0), -40, 0, -70), R=((-10, 10, 0), -40, 0, -70), hips=(6, 0, 0), chest=(12, 0, 0), head=(8, 0, 0), jaw=(-10, 0, 0)), 'out'), (.25, raise_, 'out'), (.31, raise_), (.40, beat, 'in'), (.48, press, 'out'), (.66, press), (1.10, S())], layer=rage(shock)),
            'strike2': c('strike2', .8, [(0, S()), (.07, P((0, .010, -.050), hips=(5, 0, 0), chest=(10, 0, 0), head=(6, 0, 0)), 'out'), (.26, lifted, 'out'), (.31, lifted), (.40, hammer, 'in'), (.48, ground, 'out'), (.58, ground), (.80, S())]),
            'flinch': c('flinch', .5, [(0, S()), (.066, struck, 'out'), (.20, reel), (.50, S())]),
            'petrify': c('petrify', .9, [(0, S()), (.14, look, 'out'), (.34, haul), (.56, heavy), (.84, statue)], freeze=stone, layer=strain),
            'wake': c('wake', 1.0, [(0, statue), (.10, statue), (.234, crack, 'in'), (.29, burst, 'out'), (.37, burst), (.45, folded), (.54, slump), (.64, stand), (.84, stand), (1.0, S())], layer=dust),
            'die': c('die', 1.1, [(0, S()), (.12, thrown, 'out'), (.32, stagger), (.46, lean), (.70, fall, 'in'), (.79, bounce), (.92, dead), (1.1, dead)], floor=.70),
            'fidget': c('fidget', 2.8, [(0, S()), (.32, low((0, -.03, .045), -6)), (.48, low((0, -.05, 0), -6)), (.72, low((0, .13, .015), 4), 'in'), (.90, low((0, -.02, .055), -4)), (1.04, low((0, -.05, 0), -6)), (1.28, low((0, .13, .015), 4), 'in'), (1.46, horns(0, 6)), (1.60, horns(-20, 0)), (1.76, horns(20, -4)), (1.92, horns(-14, 0)), (2.12, blowing), (2.32, blowing), (2.8, S())])}


if __name__ == '__main__':
    import detail
    detail.main(build, clean=lambda p: smoothstep(-.02, .05, -p[:, 1]) * smoothstep(.30, .45, p[:, 2]) * (np.abs(p[:, 0]) < .2),
                veins=lambda p: smoothstep(.52, .72, p[:, 2]) * smoothstep(-.16, .02, p[:, 1] + .3 * np.abs(p[:, 0])))
