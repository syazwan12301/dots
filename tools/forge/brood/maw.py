"""Maw: squat and wide, a furnace with a jaw round it. The mouth gapes upwards, so the fire shows from the game's high camera."""
import numpy as np
from sculpt import *
import brute

J = {
    'hips': (0, .150, .245), 'spine': (0, .140, .310), 'chest': (0, .110, .385), 'neck': (0, .100, .430), 'head': (0, .120, .470), 'jaw': (0, .100, .345),
    'shoulder.L': (.255, .080, .395), 'elbow.L': (.372, .135, .265), 'wrist.L': (.365, -.045, .135), 'knuckle.L': (.350, -.130, .080),
    'shoulder.R': (-.255, .070, .395), 'elbow.R': (-.370, .105, .260), 'wrist.R': (-.375, -.085, .140), 'knuckle.R': (-.362, -.165, .085),
    'hip.L': (.155, .150, .250), 'knee.L': (.262, .035, .205), 'ankle.L': (.250, .195, .080), 'ball.L': (.272, .085, .028),
    'hip.R': (-.155, .150, .250), 'knee.R': (-.265, .050, .200), 'ankle.R': (-.255, .215, .080), 'ball.R': (-.280, .110, .028),
}
J = {k: np.array(v, 'f8') for k, v in J.items()}
LOWER = [(.290, .085, .385), (.335, -.040, .330), (.275, -.205, .292), (.150, -.300, .272), (0, -.330, .262)]      # the rim of the lower jaw, from the hinge to the chin
UPPER = [(.285, .070, .500), (.285, -.020, .585), (.215, -.110, .640), (.115, -.165, .665), (0, -.185, .668)]


def body(s):
    y, z = (0, 1, 0), (0, 0, 1)
    s.sweep([(-.13, .130, .290), (0, .150, .300), (.13, .130, .290)], [.150, .165, .150], .95, y, k=.04)
    s.sweep([(-.17, .100, .400), (0, .140, .430), (.17, .100, .400)], [.130, .165, .130], .95, y, k=.05)
    for i, (h, r) in enumerate(((.27, .030), (.33, .034), (.39, .034))):     # flanks: slabs of muscle that carry the jaw
        s.muscle([(.10, .285 - i * .006, h), (.215, .225, h + .012), (.285, .120, h + .025), (.262, .045, h + .02)], [.016, r, r, .014], .55, [(0, 1, 0), (.6, .8, 0), (1, .2, 0), (1, -.2, 0)], fibres=6)
    s.muscle([(.050, .290, .20), (.062, .305, .33), (.075, .285, .47), (.080, .200, .585)], [.022, .036, .038, .020], .7, y, fibres=5, k=.012)
    s.muscle([(.160, .245, .50), (.215, .160, .52), (.262, .085, .46)], [.020, .042, .022], .6, (.5, .5, .7), fibres=6)
    s.muscle([(.05, -.02, .175), (.14, .04, .180), (.20, .13, .215)], [.02, .04, .02], .6, (0, 0, -1), fibres=5)


def skull(s):
    s.part = HEAD
    # a low vault, wider than it is long, with a heavy lip
    s.sweep([(-.15, .080, .565), (0, .070, .590), (.15, .080, .565)], [.120, .145, .120], .82, (0, .15, 1), k=.05)
    s.sweep([(-.10, -.045, .610), (.10, -.045, .610)], [.105, .105], .62, (0, -.25, 1), k=.04)
    full = lambda half: half + [(-x, y, z) for x, y, z in half[-2::-1]]
    s.sweep(full(UPPER), [.034, .036, .034, .032, .034, .032, .034, .036, .034], [.9], (0, -.3, 1), k=.018, rough=.005, freq=26, n=36)
    s.sweep(full([(x * 1.0, y - .008, z - .014) for x, y, z in UPPER]), [.020, .023, .023, .022, .024, .022, .023, .023, .020], k=.007, mat=BONE, rough=.005, freq=40, n=36)      # gum bone
    # brows: knuckled ridges with the small eyes buried under them
    s.sweep([(.050, -.135, .700), (.120, -.110, .712), (.190, -.060, .690), (.245, .010, .640)], [.016, .027, .027, .014], .75, (0, 0, 1), k=.008, mat=BONE, rough=.006, freq=36, mirror=True, vary=.004)
    s.sweep([(.0, -.170, .690), (.004, -.10, .725), (0, .02, .738), (0, .15, .705)], [.012, .019, .021, .012], .9, k=.012, mat=BONE, rough=.006, freq=40)
    for q, w in ((((.118, -.170, .678), (.160, -.132, .672), (.200, -.095, .652)), .0145), (((.222, -.075, .640), (.246, -.040, .618)), .0095)):
        s.sweep(q, [w * .5, w, w * .5] if len(q) == 3 else w, .8, (0, 0, 1), k=.004, op=1, mirror=True)
    s.sweep([(.146, -.128, .668), (.168, -.110, .662)], [.0068, .0074], k=.001, mat=HOT, mirror=True, heat=.85, reach=.001)
    s.sweep([(.226, -.052, .628), (.232, -.045, .625)], .0052, k=.001, mat=HOT, mirror=True, heat=.8, reach=.001)
    s.sweep([(.018, -.215, .686), (.020, -.180, .702), (.014, -.140, .715)], [.007, .009, .002], .8, (1, 0, 0), k=.004, op=1, mirror=True)
    # jaw muscles: the thickest thing on it
    for a, b, c, r in (((.150, .110, .690), (.262, .075, .590), (.318, .040, .415), .046), ((.200, .040, .690), (.292, .015, .560), (.334, -.025, .380), .036), ((.110, .170, .660), (.235, .150, .560), (.300, .110, .420), .044)):
        s.muscle([a, b, c], [.018, r, .018], .6, [(0, 0, 1), (1, 0, .5), (1, 0, 0)], fibres=6, k=.010)
    s.part = 0


def jaw(s):
    s.part = JAW
    full = lambda half: half + [(-x, y, z) for x, y, z in half[-2::-1]]
    s.sweep([(-.17, -.05, .265), (0, -.08, .245), (.17, -.05, .265)], [.150, .185, .150], .42, (0, 0, 1), k=.03)
    s.sweep([(-.10, -.18, .270), (.10, -.18, .270)], .115, .46, (0, 0, 1), k=.03)
    s.sweep(full(LOWER), [.040, .050, .050, .050, .056, .050, .050, .050, .040], 1.0, (0, 0, 1), k=.018, rough=.006, freq=24, n=36)
    s.sweep(full([(x * 1.01, y - .006, z + .024) for x, y, z in LOWER]), [.022, .028, .028, .028, .033, .028, .028, .028, .022], .95, k=.007, mat=BONE, rough=.007, freq=34, n=36)
    for x, y, ln in ((.045, -.375, .036), (-.055, -.372, .028), (.150, -.335, .030), (-.165, -.325, .040), (.255, -.245, .026), (.0, -.380, .020)):    # broken barbs under the chin
        s.horn([(x, y + .02, .255), (x * 1.05, y - .008, .235), (x * 1.08, y - .004, .235 - ln)], [.017, .012, .001], rings=80, ring=.0015, mirror=False, mat=BONE)
    for a, b in (((.02, -.30, .215), (.05, -.02, .165)), ((.10, -.27, .215), (.13, .0, .175)), ((.19, -.18, .225), (.21, .02, .20))):       # cords of the throat
        s.muscle([a, np.add(a, b) / 2 + (0, 0, -.016), b], [.010, .022, .012], .6, (0, 0, -1), fibres=4)
    s.part = 0


def furnace(s):
    s.part = JAW
    s.sweep([(-.12, -.105, .400), (0, -.125, .400), (.12, -.105, .400)], [.115, .135, .115], .95, (0, 0, 1), k=.012, op=1, mat=HOT, heat=.62, reach=.105)
    s.sweep([(-.14, -.03, .455), (.14, -.03, .455)], .100, .95, (0, 0, 1), k=.012, op=1, mat=HOT, heat=.62, reach=.100)
    s.sweep([(0, -.05, .410), (0, .05, .400), (0, .13, .385)], [.080, .066, .040], op=1, k=.014, mat=HOT, heat=1.0, reach=.07)      # the gullet
    s.sweep([(0, .02, .405), (0, .12, .390)], [.050, .040], op=2, heat=1.0, reach=.05)
    for x, y in ((0, -.10), (.12, -.08), (-.12, -.08), (0, .06)): s.hot.append((x, y, .42, .045))
    # rings of gristle round the gullet, burnt black against the light
    for i, (y, r) in enumerate(((.045, .070), (.000, .090), (-.040, .112))):
        t = np.linspace(0, 2 * np.pi, 11); s.sweep([(np.cos(a) * r * 1.15, y + .012 * np.sin(a * 3 + i), .412 + np.sin(a) * r * .88) for a in t], .0085 + .0012 * i, k=.006, rough=.004, freq=45, n=40)
    s.sweep([(0, -.02, .315), (.012, -.12, .300), (-.006, -.215, .305), (.014, -.262, .325)], [.052, .050, .036, .010], .42, (0, 0, 1), k=.010, mat=HIDE, fibres=6, depth=.004, rough=.004, freq=40)     # tongue, a slab of slag
    s.part = 0


def teeth(s):
    rng = np.random.default_rng(21)
    def row(rim, part, up, sizes, inset, base, back):
        s.part = part; full = np.array(rim + [(-x, y, z) for x, y, z in rim[-2::-1]], 'f8'); c = curve(full, 200); n = len(sizes)
        for i, ln in enumerate(sizes):
            if not ln: continue
            u = .10 + .80 * (i + .5) / n + rng.normal(0, .006); p = c[int(u * 199)].copy(); out = p - (0, -.06, p[2]); out[2] = 0; out /= np.linalg.norm(out) + 1e-9
            p -= out * inset; p[2] += base; ln *= rng.uniform(.88, 1.12); r = .0070 + ln * .125; d = np.array((0, 0, up)) * ln
            s.horn([p - d / ln * .020, p + d * .45 + out * .010, p + d - out * back * ln + (rng.normal(0, .005), 0, 0)], [r, r * .82, .0008], mat=TOOTH, rings=60, ring=.0008, k=.003, flat=.85, up=tuple(out))
    row(LOWER, JAW, 1, [.045, .062, .050, .085, .058, .110, .050, .072, .088, .052, .070, .0, .095, .060, .080, .048, .060, .044], .004, .040, .20)
    row(LOWER, JAW, 1, [0, .034, .040, .030, .042, .034, .044, .036, .030, .040, .034, .042, .030, .036, .032, 0], .040, .030, .30)
    row(UPPER, HEAD, -1, [.040, .055, .045, .078, .050, .0, .066, .054, .092, .046, .070, .052, .084, .056, .048, .062, .042], .002, -.024, .10)
    row(UPPER, HEAD, -1, [0, .028, .034, .030, .036, .028, .034, .030, .036, .030, .034, .028, 0], .036, -.016, .20)
    # tusks that close outside the lip; the right one is worn down
    s.part = JAW
    s.horn([(.262, -.215, .300), (.318, -.262, .350), (.330, -.262, .450), (.292, -.225, .545)], [.034, .033, .025, .001], rings=55, ring=.003, mat=TOOTH, k=.006, fibres=4, depth=.002)
    s.horn([(-.262, -.215, .300), (-.320, -.262, .345), (-.340, -.268, .415)], [.036, .035, .027], rings=55, ring=.003, mat=TOOTH, k=.006, fibres=4, depth=.002, rough=.005, freq=55)
    s.part = 0


def carapace(s):
    # the back: courses of slag plate, and a broken row of thorns instead of horns
    s.part = 0
    for row_, (z, y, xs, w) in enumerate(((.23, .32, (-.13, 0, .13), .062), (.32, .33, (-.19, -.065, .065, .19), .066), (.42, .31, (-.15, .0, .15), .076), (.52, .25, (-.20, -.07, .07, .20), .066))):
        for x in xs:
            yy = y - .9 * x * x
            s.plate([(x * .92, yy - .015, z + .050), (x, yy, z), (x * 1.04, yy, z - .055)], [w * .75, w, w * .95, w * .45], [.014, .019, .016, .008], [.002, .006, .011, .016], mat=HIDE, rough=.005)
    rng = np.random.default_rng(9)
    for i, (x, y, z, ln, r) in enumerate(((-.235, .13, .640, .100, .027), (-.170, .185, .675, .135, .031), (-.085, .20, .710, .080, .025), (.010, .205, .715, .150, .032), (.095, .195, .705, .115, .029), (.185, .170, .665, .070, .024), (.245, .115, .630, .120, .027))):
        s.part = HEAD; q, n = (a[0] for a in s.snap((x, y, z))); d = n * .6 + np.array((x * 1.6, .75, .45)); d /= np.linalg.norm(d)
        tip = q + d * ln + (0, 0, .25 * ln)
        s.horn([q - d * .015, q + d * ln * .5, tip], [r, r * .78, .001 if i not in (2, 5) else r * .55], rings=60, ring=.003, k=.010, fibres=4, depth=.003, rough=.003, freq=50)
        s.part = 0; q, n = (a[0] for a in s.snap((x * .85, y + .085, z - .13))); d = n * .8 + np.array((x, .5, .25)); d /= np.linalg.norm(d)
        s.horn([q - d * .01, q + d * ln * .30, q + d * ln * .55 + (0, 0, .015)], [r * .72, r * .55, .001], rings=60, ring=.002, k=.008, fibres=4, depth=.002, mat=BONE if i % 3 == 0 else HIDE)
    s.part = 0


def fissures(s):
    c = lambda q, w, sd, n=4, leak=.045: s.crack(q, [.001, w, w * .8, .001], leak, n, seed=sd, sinew=w > .009, depth=1.8)
    s.part = HEAD
    c([(-.02, -.12, .74), (-.06, -.02, .74), (-.05, .08, .73), (-.10, .16, .70)], .0085, 11, 5); c([(.05, -.05, .73), (.11, .03, .72), (.13, .12, .69)], .0095, 12, 5)
    c([(.19, -.03, .70), (.23, .05, .66), (.24, .12, .60)], .007, 13); c([(-.17, -.02, .71), (-.22, .04, .67), (-.27, .05, .58)], .0075, 14)
    s.part = 0
    c([(-.03, .33, .55), (-.05, .35, .44), (-.02, .34, .34), (-.05, .33, .25)], .0085, 21, 5); c([(.10, .30, .56), (.14, .31, .46), (.12, .31, .36)], .0085, 22, 5); c([(-.16, .27, .54), (-.21, .25, .44), (-.24, .22, .33)], .0075, 23)
    s.part = JAW
    c([(.10, -.375, .30), (.16, -.35, .25), (.24, -.28, .24)], .0065, 31, 3, .035); c([(-.05, -.39, .28), (-.11, -.37, .23), (-.13, -.30, .20)], .0070, 32, 3, .035); c([(.34, -.10, .33), (.36, -.03, .34), (.33, .05, .38)], .0065, 33, 3, .035)
    s.part = 0
    for sd, a, b, e in ((1, 'elbow.L', 'wrist.L', 41), (-1, 'elbow.R', 'wrist.R', 42)):
        l = Frame(J[a], J[b], sd, (0, -.3, 1)); c([l(-.1, .02, .05), l(.3, .015, .06), l(.75, -.01, .05)], .0085, e, 4)


def settle(p):
    return np.array(p, 'f8') * (.925, .975, 1.06) + (0, .012, 0)


def build(vox=.004):
    s = Sculpt((-.50, -.44, -.02), (.50, .52, 1.0), vox)
    body(s); s.gain = .92
    for sd, b in ((1, 1.0), (-1, 1.08)): brute.arm(s, sd, b, J, {1: 1.0, -1: 1.12})
    s.gain = .88
    for sd in (1, -1): brute.leg(s, sd, J)
    s.gain = 1.0
    skull(s); jaw(s); furnace(s); carapace(s); teeth(s); s.keep_base(); fissures(s)
    return finished(s, settle)


JOINTS = {k: settle(v) for k, v in J.items()}
SOCKETS = {'core': ('jaw', tuple(settle((0, -.06, .40)))), 'mouth': ('jaw', tuple(settle((0, -.12, .42))))}
FOCUS = [(settle((0, -.16, .45)), .34, .35)]


def skeleton(rig):
    q = JOINTS; at = lambda *p: tuple(settle(p))
    def side(k):
        g = 1 if k == '.L' else -1
        S, E, W, K, H, N, A, B = (q[n + k] for n in ('shoulder', 'elbow', 'wrist', 'knuckle', 'hip', 'knee', 'ankle', 'ball'))
        return {'clavicle': (at(.12 * g, .10, .42), S), 'upper_arm': (S, E), 'forearm': (E, W), 'hand': (W, K), 'fingers': (K, K + (0, -.03, -.06)),
                'thumb': (W + (K - W) * .3 + (-.045 * g, 0, 0), W + (K - W) * .8 + (-.07 * g, -.01, -.02)), 'thigh': (H, N), 'shin': (N, A), 'foot': (A, B), 'toes': (B, B + (0, -.07, -.01))}
    mid = {'hips': (q['hips'], q['spine']), 'spine': (q['spine'], q['chest']), 'chest': (q['chest'], q['neck']), 'neck': (q['neck'], q['head']), 'head': (q['head'], at(0, -.10, .62)), 'jaw': (q['jaw'], at(0, -.30, .28))}
    tup = lambda m, e='': {k + e: (tuple(map(float, a)), tuple(map(float, b))) for k, (a, b) in m.items()}
    arm = rig.skeleton(rig.HUMANOID, move={**tup(mid), **tup(side('.L'), '.L')}, leave_out=('prop.L', 'prop.R'))
    # The jaw hangs from the chest, so the skull can lift on its own.
    import bpy
    bpy.context.view_layer.objects.active = arm; bpy.ops.object.mode_set(mode='EDIT'); arm.data.edit_bones['jaw'].parent = arm.data.edit_bones['chest']; bpy.ops.object.mode_set(mode='OBJECT')
    return arm, tup(side('.R'), '.R'), {HEAD: 'head', JAW: 'jaw'}


def clips(rig, arm):
    q = JOINTS; T = np.pi * 2; c = rig.clip
    names = ('move:hips', 'hips', 'spine', 'chest', 'neck', 'head', 'jaw', 'upper_arm.L', 'upper_arm.R', 'forearm.L', 'forearm.R', 'hand.L', 'hand.R', 'fingers.L', 'fingers.R', 'foot.L', 'foot.R')
    feet = lambda dz=0, out=0, dy=0: {'at:foot' + k: tuple(float(x) for x in q['ankle' + k] + (g * out, dy, dz)) for k, g in (('.L', 1), ('.R', -1))}
    P = lambda f=None, **a: {**{n: (0, 0, 0) for n in names}, **(f or feet()), **{(k.replace('__', '.') if k != 'move' else 'move:hips'): v for k, v in a.items()}}
    # it chews on its own heat: the mouth nearly shuts, grinds sideways, then gapes and lets the light out
    idle = [(0, P()), (.8, P(head=(11, 0, 3), jaw=(-7, 0, -2), chest=(2, 0, 4), move=(.008, 0, -.008))), (1.25, P(head=(13, 2, -2), jaw=(-8, 0, 3), chest=(2, 0, 3), move=(.009, 0, -.009))),
            (1.65, P(head=(12, -2, -4), jaw=(-8, 0, -3), chest=(2, 0, -1), move=(.002, 0, -.008))), (2.6, P(head=(-9, 0, -4), jaw=(6, 0, 0), chest=(-3, 0, -5), move=(-.008, 0, .004))),
            (3.1, P(head=(-10, 0, -2), jaw=(7, 0, 0), chest=(-3, 0, -4), move=(-.008, 0, .005)))]
    def breathe(t):
        b = np.sin(T * t / 1.9); return {'chest': (-1.2 * b, 0, 0), 'move:hips': (0, 0, .004 * b), 'clavicle.L': (0, -2 * b, 0), 'clavicle.R': (0, 2 * b, 0), 'head': (-1.5 * b, 0, 0), 'fingers.L': (-6 * b, 0, 0), 'fingers.R': (5 * b, 0, 0)}
    # out of the ground, mouth first
    under = P(feet(-.62, -.02), move=(0, 0, -.80), chest=(-22, 0, 0), head=(-16, 0, 0), jaw=(8, 0, 0), upper_arm__L=(-60, 0, 0), upper_arm__R=(-66, 0, 0), forearm__L=(-20, 0, 0), forearm__R=(-20, 0, 0))
    over = P(feet(.15, -.02), move=(0, 0, .19), chest=(-14, 0, 0), head=(-22, 0, 0), jaw=(14, 0, 0), upper_arm__L=(-34, 0, 0), upper_arm__R=(-40, 0, 0), forearm__L=(-16, 0, 0), forearm__R=(-16, 0, 0))
    hit = P(move=(0, 0, -.030), hips=(4, 0, 0), chest=(8, 0, 0), head=(4, 0, 0), jaw=(-4, 0, 0))
    sink = P(move=(0, 0, -.060), hips=(5, 0, 0), chest=(9, 0, 0), head=(12, 0, 0), jaw=(-9, 0, 0))
    brace = P(move=(0, .008, -.045), hips=(3, 0, 0), chest=(3, 0, 0), head=(14, 0, 0), jaw=(-9, 0, 0), upper_arm__L=(-6, 5, 0), upper_arm__R=(-6, -5, 0), forearm__L=(-6, 0, 0), forearm__R=(-6, 0, 0))
    gape = P(move=(0, .050, -.010), hips=(-7, 0, 0), chest=(-9, 0, 0), head=(-26, 0, 0), jaw=(17, 0, 0), upper_arm__L=(10, 0, 0), upper_arm__R=(10, 0, 0))
    bite = P(move=(0, -.085, .0), hips=(8, 0, 0), chest=(11, 0, 0), head=(17, 0, 0), jaw=(-11, 0, 0), upper_arm__L=(14, 0, 0), upper_arm__R=(14, 0, 0))
    worry = {**bite, 'chest': (12, 0, 9), 'head': (17, 5, 0)}
    roar = P(move=(0, .025, -.010), hips=(-5, 0, 0), chest=(-8, 0, 0), head=(-24, 0, 0), jaw=(13, 0, 0), upper_arm__L=(8, 0, 0), upper_arm__R=(8, 0, 0))
    left = {**roar, 'chest': (-7, 0, 10), 'head': (-27, 0, 3), 'jaw': (16, 0, 0)}; right = {**roar, 'chest': (-9, 0, -10), 'head': (-22, 0, -3), 'jaw': (12, 0, 0)}
    shake = lambda t: {'jaw': (1.5 * np.sin(T * t * 9), 0, 0), 'head': (1.4 * np.sin(T * t * 8 + 1), .8 * np.sin(T * t * 7), 0), 'move:hips': (0, 0, .003 * np.sin(T * t * 8))}
    return {'idle': c(arm, 'idle', 3.8, idle, loop=True, layer=breathe),
            'arrive': c(arm, 'arrive', .7, [(0, under), (.17, over, 'out'), (.30, hit, 'in'), (.40, sink, 'out'), (.70, P())]),
            'brace': c(arm, 'brace', .4, [(0, P()), (.4, brace, 'out')]),
            'strike': c(arm, 'strike', .6, [(0, P()), (.17, gape, 'out'), (.30, bite, 'in'), (.40, worry), (.60, P())]),
            'cheer': c(arm, 'cheer', 2.8, [(0, roar), (.95, left), (1.9, right)], loop=True, layer=shake)}


if __name__ == '__main__':
    import detail
    detail.main(build, scale=.9, seed=9, clean=lambda p: smoothstep(.25, .15, p[:, 2]), veins=lambda p: np.maximum(smoothstep(.48, .62, p[:, 2]), smoothstep(.14, .24, p[:, 1]) * smoothstep(.18, .30, p[:, 2])))
