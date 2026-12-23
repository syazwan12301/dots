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
LOWER = [(.295, .085, .400), (.338, -.030, .322), (.262, -.160, .300), (.140, -.275, .306), (0, -.372, .322)]      # the rim of the lower jaw, from the hinge to the chin
UPPER = [(.292, .070, .475), (.290, -.020, .540), (.216, -.100, .598), (.112, -.178, .628), (0, -.246, .618)]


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
    # a flat wedge like a snapping turtle's: broad snout of bare bone, a ridge down the middle, jaw muscle on both sides of it
    s.sweep([(-.155, .100, .525), (0, .100, .545), (.155, .100, .525)], [.105, .125, .105], .78, (0, .1, 1), k=.05)
    s.sweep([(0, .080, .585), (0, -.060, .612), (0, -.140, .632), (0, -.215, .628)], [.195, .215, .150, .055], [.42, .32, .28, .34], (0, .22, 1), k=.025, mat=BONE, p=2.6, rough=.005, freq=20)
    s.sweep([(-.262, .020, .578), (-.180, -.068, .628), (-.085, -.148, .648), (0, -.190, .650), (.085, -.148, .648), (.180, -.068, .628), (.262, .020, .578)], [.036, .050, .050, .046, .050, .050, .036], .78, (0, -.5, 1), k=.022, mat=BONE, rough=.005, freq=28)      # the face between lip and brow
    s.sweep([(0, -.250, .636), (.004, -.130, .672), (0, .0, .705), (-.004, .100, .705), (0, .190, .635)], [.007, .011, .017, .024, .012], [.8, .9, 1.1, 1.3, 1.0], (0, 0, 1), k=.024, mat=BONE, p=1.7, rough=.007, freq=36)
    for a, b, c, r in (((.022, .010, .705), (.110, .010, .680), (.225, .030, .585), .034), ((.022, .075, .710), (.125, .085, .680), (.245, .080, .570), .038), ((.018, .145, .680), (.125, .170, .640), (.240, .130, .540), .036)):
        s.muscle([a, b, c], [.014, r, .016], .55, [(0, 0, 1), (.4, 0, 1), (1, 0, .4)], fibres=6, k=.009, depth=.0045)
    s.sweep([(.022, -.190, .655), (.092, -.104, .694), (.178, -.030, .686), (.258, .045, .618)], [.012, .024, .029, .014], [.7, .7, .7, .7], (-.25, -.45, 1), k=.020, mat=BONE, p=1.8, rough=.007, freq=34, mirror=True, vary=.005)      # brow, sharp-edged
    s.sweep([(.092, -.190, .622), (.190, -.118, .600), (.272, -.020, .562), (.302, .070, .500)], [.013, .019, .021, .014], .75, (.6, -.4, .6), k=.018, mat=BONE, p=2.2, rough=.005, freq=36, mirror=True, vary=.003)               # cheek arch
    s.sweep([(.066, -.200, .680), (.122, -.146, .682), (.184, -.080, .664)], [.007, .0215, .009], 1.1, (0, -.4, 1), k=.004, op=1, mirror=True)
    s.sweep([(.236, -.040, .612), (.258, -.012, .596)], [.010, .006], .8, (0, 0, 1), k=.003, op=1, mirror=True)
    s.sweep([(.094, -.168, .669), (.122, -.141, .671), (.150, -.112, .665)], [.0045, .0125, .0070], .8, k=.001, mat=HOT, mirror=True, heat=.85, reach=.001)
    s.sweep([(.236, -.030, .606), (.244, -.020, .600)], .0050, k=.001, mat=HOT, mirror=True, heat=.8, reach=.001)
    s.sweep([(.016, -.262, .624), (.024, -.225, .648), (.022, -.180, .668)], [.008, .011, .002], .8, (1, 0, 0), k=.004, op=1, mirror=True)
    for i in range(5): s.sweep([(-.050 + i * .004, -.128 - i * .017, .664 - i * .006), (.003, -.142 - i * .018, .672 - i * .007), (.050 - i * .004, -.128 - i * .017, .664 - i * .006)], [.002, .0055, .002], k=.005, mat=BONE, rough=.002, freq=60)
    full = lambda half: half + [(-x, y, z) for x, y, z in half[-2::-1]]
    s.sweep(full(UPPER), [.014, .017, .019, .017, .020, .018, .018, .017, .014], 1.25, (0, 0, 1), k=.016, mat=BONE, p=2.4, rough=.008, freq=42, n=36)      # the ridge the teeth stand in
    # the bite: the thickest muscles it has, from the ridge of the skull down to the lower jaw
    for a, b, c, r in (((.205, .105, .610), (.300, .080, .530), (.330, .040, .395), .044), ((.250, .040, .600), (.318, .012, .510), (.345, -.040, .365), .034), ((.165, .170, .600), (.262, .150, .510), (.305, .100, .400), .044)):
        s.muscle([a, b, c], [.018, r, .018], .6, [(0, 0, 1), (1, 0, .5), (1, 0, 0)], fibres=6, k=.008, depth=.0045)
    s.part = 0


def jaw(s):
    s.part = JAW
    full = lambda half: half + [(-x, y, z) for x, y, z in half[-2::-1]]
    s.sweep([(-.17, -.05, .262), (0, -.08, .243), (.17, -.05, .262)], [.150, .185, .150], .42, (0, 0, 1), k=.03)
    s.sweep([(-.08, -.18, .270), (0, -.24, .285), (.08, -.18, .270)], .105, .44, (0, 0, 1), k=.03)
    for sd in (1, -1):      # two long bones that never quite grew together at the chin
        q = [(x * sd, y, z + .006) for x, y, z in LOWER]; q[-1] = (.012 * sd, -.376, .328)
        s.sweep(q, [.026, .036, .040, .038, .030], [1.2, 1.3, 1.25, 1.2, 1.35], (0, 0, 1), k=.010, mat=BONE, p=2.5, rough=.009, freq=30, fibres=5, depth=.004, n=30)
        s.sweep([(x * sd * 1.03, y - .010, z - .020) for x, y, z in LOWER[1:4]], [.010, .022, .008], .7, (sd, -.6, 0), k=.010, mat=BONE, rough=.006, freq=40)
    for x, y, ln in ((.030, -.380, .046), (-.050, -.355, .030), (.125, -.310, .034), (-.150, -.290, .046)):    # broken barbs under the chin
        s.horn([(x, y + .02, .250), (x * 1.05, y - .010, .232), (x * 1.08, y - .008, .232 - ln)], [.018, .012, .001], rings=80, ring=.0015, mirror=False, mat=BONE)
    for a, b in (((.02, -.30, .210), (.05, -.02, .160)), ((.10, -.27, .210), (.13, .0, .170)), ((.19, -.18, .220), (.21, .02, .195)), ((.27, -.12, .255), (.27, .04, .25))):       # cords of the throat climb over the bone
        s.muscle([np.add(a, (.0, -.02, .02)), np.add(a, b) / 2 + (0, 0, -.016), b], [.008, .024, .012], .6, (0, 0, -1), fibres=5, k=.006, depth=.004)
    s.part = 0


def furnace(s):
    s.part = JAW
    s.sweep([(0, -.27, .425), (0, -.20, .415)], [.060, .095], .95, k=.012, op=1, mat=HOT, heat=.45, reach=.085)
    s.sweep([(-.12, -.090, .400), (0, -.115, .400), (.12, -.090, .400)], [.108, .135, .108], .95, (0, 0, 1), k=.012, op=1, mat=HOT, heat=.66, reach=.105)
    s.sweep([(-.14, -.03, .455), (.14, -.03, .455)], .100, .95, (0, 0, 1), k=.012, op=1, mat=HOT, heat=.45, reach=.120)
    s.sweep([(0, -.05, .410), (0, .05, .400), (0, .13, .385)], [.082, .062, .030], op=1, k=.014, mat=HOT, heat=.80, reach=.095, fibres=8, depth=.022, rough=.012, freq=24)      # the gullet
    s.sweep([(0, .08, .398), (0, .15, .385)], [.018, .022], op=2, heat=1.0, reach=.055)
    for x, y in ((0, -.10), (.12, -.08), (-.12, -.08), (0, .06)): s.hot.append((x, y, .42, .045))
    s.part = 0


def gullet(s):
    # burnt ribs stand out against the light: over the palate, and up the walls from the gullet to the teeth
    for i, (y, w, z) in enumerate(((-.150, .150, .565), (-.110, .185, .556), (-.068, .205, .545), (-.024, .215, .530), (.020, .200, .505))):
        s.part = HEAD; s.sweep([(-w * 1.12, y + .01, z - .075), (-w * .6, y - .004, z - .012), (.004, y, z + .004), (w * .6, y - .004, z - .012), (w * 1.12, y + .01, z - .075)], [.0075, .0098, .0110, .0098, .0075], .9, k=.005, rough=.004, freq=50, fibres=3, depth=.0015, n=26)
    s.part = JAW
    for i in range(11):
        a = -1.25 + i * .25; o = np.array((np.sin(a), -np.cos(a), 0)); j = .008 * np.sin(i * 7.3)
        s.sweep([(o[0] * .055, .020 + o[1] * .05, .350 + j), (o[0] * .150, -.045 + o[1] * .115, .312), (o[0] * .235, -.085 + o[1] * .170, .345), (o[0] * .285, -.110 + o[1] * .200, .372)], [.0060, .0100 + .003 * (i % 3 == 0), .0085, .0110], .95, (0, 0, 1), k=.005, rough=.004, freq=50, fibres=3, depth=.0015)
    for i, (y, r) in enumerate(((.060, .058), (.020, .074), (-.018, .094))):
        t = np.linspace(0, 2 * np.pi, 13); s.sweep([(np.cos(a) * r * 1.2, y + .012 * np.sin(a * 3 + i), .412 + np.sin(a) * r * .86) for a in t], .0080 + .0015 * i, k=.005, rough=.005, freq=45, n=40)
    s.sweep([(0, .01, .325), (.012, -.10, .312), (-.010, -.20, .325), (.014, -.265, .352), (.026, -.295, .385)], [.050, .052, .038, .022, .004], .40, (0, 0, 1), k=.008, mat=HIDE, fibres=7, depth=.005, rough=.006, freq=36)     # tongue, a slab of slag
    s.part = 0


def teeth(s, inner=False):
    rng = np.random.default_rng(21)
    def row(rim, part, up, sizes, inset, base, back):
        s.part = part; full = np.array(rim + [(-x, y, z) for x, y, z in rim[-2::-1]], 'f8'); c = curve(full, 200); n = len(sizes)
        for i, ln in enumerate(sizes):
            if not ln: continue
            u = .10 + .80 * (i + .5) / n + rng.normal(0, .006); p = c[int(u * 199)].copy(); out = p - (0, -.06, p[2]); out[2] = 0; out /= np.linalg.norm(out) + 1e-9
            p -= out * inset; p[2] += base; ln *= rng.uniform(.88, 1.12); r = .0062 + ln * .098; d = np.array((0, 0, up)) * ln
            s.horn([p - d / ln * .020, p + d * .45 + out * .010, p + d - out * back * ln + (rng.normal(0, .005), 0, 0)], [r, r * .82, .0008], mat=TOOTH, rings=60, ring=.0008, k=.003, flat=.85, up=tuple(out))
    if not inner: row(LOWER, JAW, 1, [.052, .078, .058, .098, .066, .124, .060, .088, .070, .104, .062, .080, .0, .112, .072, .096, .058, .074, .050], .000, .034, .16)
    if inner: row(LOWER, JAW, 1, [0, .040, .048, .036, .050, .040, .054, .042, .036, .048, .040, .050, .036, .044, .038, 0], .040, .024, .30)
    if not inner: row(UPPER, HEAD, -1, [.046, .066, .054, .092, .060, .0, .082, .064, .112, .058, .074, .100, .056, .068, .094, .062, .078, .054, .046], -.002, -.018, .06)
    if inner: row(UPPER, HEAD, -1, [0, .034, .042, .036, .046, .034, .042, .038, .046, .036, .042, .034, 0], .036, -.010, .16)
    if inner: return
    # tusks that close outside the lip; the right one is worn down
    s.part = JAW
    s.horn([(.225, -.205, .300), (.282, -.262, .340), (.312, -.275, .420), (.302, -.262, .520)], [.033, .029, .019, .0008], rings=55, ring=.003, mat=TOOTH, k=.006, fibres=4, depth=.002)
    s.horn([(-.225, -.205, .300), (-.284, -.262, .338), (-.312, -.278, .400)], [.034, .031, .024], rings=55, ring=.003, mat=TOOTH, k=.006, fibres=4, depth=.002, rough=.005, freq=55)
    s.part = 0


def carapace(s):
    # the back: courses of slag plate, and a broken row of thorns instead of horns
    s.part = 0
    for row_, (z, y, xs, w) in enumerate(((.23, .32, (-.13, 0, .13), .062), (.32, .33, (-.19, -.065, .065, .19), .066), (.42, .31, (-.15, .0, .15), .076), (.52, .25, (-.20, -.07, .07, .20), .066))):
        for x in xs:
            yy = y - .9 * x * x
            s.plate([(x * .92, yy - .015, z + .050), (x, yy, z), (x * 1.04, yy, z - .055)], [w * .75, w, w * .95, w * .45], [.014, .019, .016, .008], [.002, .006, .011, .016], mat=HIDE, rough=.005)
    rng = np.random.default_rng(9)
    for i, (x, y, z, ln, r) in enumerate(((-.262, .085, .610, .150, .030), (-.185, .185, .640, .095, .026), (-.095, .200, .690, .185, .035), (.015, .190, .700, .080, .024), (.090, .200, .690, .130, .031), (.175, .185, .650, .195, .036), (.258, .110, .600, .085, .025))):
        s.part = HEAD; q, n = (a[0] for a in s.snap((x, y, z))); d = n * .45 + np.array((x * 2.2, .80, .30)); d /= np.linalg.norm(d)
        tip = q + d * ln + (0, -.05 * ln, .42 * ln)
        s.horn([q - d * .015, q + d * ln * .5, tip], [r, r * .74, .001 if i not in (1, 4) else r * .5], rings=60, ring=.003, k=.010, fibres=4, depth=.003, rough=.003, freq=50)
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
    c([(.08, -.35, .31), (.15, -.29, .27), (.23, -.22, .26)], .0065, 31, 3, .035); c([(-.04, -.38, .30), (-.10, -.33, .25), (-.13, -.27, .21)], .0070, 32, 3, .035); c([(.34, -.10, .33), (.36, -.03, .34), (.33, .05, .38)], .0065, 33, 3, .035)
    s.part = 0
    for sd, a, b, e in ((1, 'elbow.L', 'wrist.L', 41), (-1, 'elbow.R', 'wrist.R', 42)):
        l = Frame(J[a], J[b], sd, (0, -.3, 1)); c([l(-.1, .02, .05), l(.3, .015, .06), l(.75, -.01, .05)], .0085, e, 4)


def settle(p):
    return np.array(p, 'f8') * (.945, .945, .955) + (0, .018, .006)


def build(vox=.004):
    s = Sculpt((-.50, -.44, -.02), (.50, .52, 1.0), vox)
    body(s); s.gain = .92
    for sd, b in ((1, 1.0), (-1, 1.08)): brute.arm(s, sd, b, J, {1: 1.0, -1: 1.12})
    s.gain = 1.16
    for sd in (1, -1): brute.leg(s, sd, J)
    s.gain = 1.0
    skull(s); jaw(s); furnace(s); carapace(s); teeth(s); s.keep_base(); gullet(s); teeth(s, inner=True); fissures(s)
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
    idle = [(0, P()), (.8, P(head=(11, 0, 3), jaw=(-7, 0, -2), chest=(1, 0, 4), move=(.008, 0, -.002))), (1.25, P(head=(13, 2, -2), jaw=(-8, 0, 3), chest=(1, 0, 3), move=(.009, 0, -.002))),
            (1.65, P(head=(12, -2, -4), jaw=(-8, 0, -3), chest=(1, 0, -1), move=(.002, 0, -.002))), (2.6, P(head=(-9, 0, -4), jaw=(6, 0, 0), chest=(-3, 0, -5), move=(-.008, 0, .004))),
            (3.1, P(head=(-10, 0, -2), jaw=(5, 0, 0), chest=(-3, 0, -4), move=(-.008, 0, .006)))]
    def breathe(t):
        b = np.sin(T * t / 1.9); return {'chest': (-1.2 * b, 0, 0), 'move:hips': (0, 0, .008 + .004 * b), 'clavicle.L': (0, -2 * b, 0), 'clavicle.R': (0, 2 * b, 0), 'head': (-1.5 * b, 0, 0), 'fingers.L': (-6 * b, 0, 0), 'fingers.R': (5 * b, 0, 0)}
    # out of the ground, mouth first
    under = P(feet(-.62, -.02), move=(0, 0, -.80), chest=(-22, 0, 0), head=(-16, 0, 0), jaw=(8, 0, 0), upper_arm__L=(-60, 0, 0), upper_arm__R=(-66, 0, 0), forearm__L=(-20, 0, 0), forearm__R=(-20, 0, 0))
    over = P(feet(.15, -.02), move=(0, 0, .19), chest=(-14, 0, 0), head=(-22, 0, 0), jaw=(14, 0, 0), upper_arm__L=(-34, 0, 0), upper_arm__R=(-40, 0, 0), forearm__L=(-16, 0, 0), forearm__R=(-16, 0, 0))
    hit = P(move=(0, 0, -.030), hips=(4, 0, 0), chest=(8, 0, 0), head=(4, 0, 0), jaw=(-4, 0, 0))
    sink = P(move=(0, 0, -.060), hips=(5, 0, 0), chest=(9, 0, 0), head=(12, 0, 0), jaw=(-9, 0, 0))
    brace = P(move=(0, .008, -.028), hips=(1, 0, 0), chest=(2, 0, 0), head=(14, 0, 0), jaw=(-9, 0, 0), upper_arm__L=(-6, 5, 0), upper_arm__R=(-6, -5, 0), forearm__L=(-6, 0, 0), forearm__R=(-6, 0, 0))
    gape = P(move=(0, .050, -.010), hips=(-7, 0, 0), chest=(-9, 0, 0), head=(-26, 0, 0), jaw=(17, 0, 0), upper_arm__L=(10, 0, 0), upper_arm__R=(10, 0, 0))
    bite = P(move=(0, -.085, .0), hips=(8, 0, 0), chest=(11, 0, 0), head=(17, 0, 0), jaw=(-11, 0, 0), upper_arm__L=(14, 0, 0), upper_arm__R=(14, 0, 0))
    worry = {**bite, 'chest': (12, 0, 9), 'head': (17, 5, 0)}
    roar = P(move=(0, .0, -.010), hips=(-3, 0, 0), chest=(-5, 0, 0), head=(-24, 0, 0), jaw=(13, 0, 0), upper_arm__L=(8, 0, 0), upper_arm__R=(8, 0, 0))
    left = {**roar, 'chest': (-7, 0, 10), 'head': (-27, 0, 3), 'jaw': (16, 0, 0)}; right = {**roar, 'chest': (-9, 0, -10), 'head': (-22, 0, -3), 'jaw': (12, 0, 0)}
    shake = lambda t: {'jaw': (1.5 * np.sin(T * t * 9), 0, 0), 'head': (1.4 * np.sin(T * t * 8 + 1), .8 * np.sin(T * t * 7), 0), 'move:hips': (0, 0, .003 * np.sin(T * t * 8))}
    return {'idle': c(arm, 'idle', 3.8, idle, loop=True, layer=breathe),
            'arrive': c(arm, 'arrive', .7, [(0, under), (.17, over, 'out'), (.30, hit, 'in'), (.40, sink, 'out'), (.70, P())]),
            'brace': c(arm, 'brace', .4, [(0, P()), (.4, brace, 'out')]),
            'strike': c(arm, 'strike', .6, [(0, P()), (.17, gape, 'out'), (.30, bite, 'in'), (.40, worry), (.60, P())]),
            'cheer': c(arm, 'cheer', 2.8, [(0, roar), (.95, left), (1.9, right)], loop=True, layer=shake)}


if __name__ == '__main__':
    import detail
    detail.main(build, scale=.9, seed=9, light=.85, clean=lambda p: smoothstep(.25, .15, p[:, 2]), veins=lambda p: np.maximum(smoothstep(.48, .62, p[:, 2]), smoothstep(.14, .24, p[:, 1]) * smoothstep(.18, .30, p[:, 2])))
