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
# The rims the teeth stand in, from its left hinge round the front to its right one. They sag towards the corners and hang lower on
# its left, where the jaw was once broken: rims that rise at the corners make it grin.
LOWER = [(.295, .085, .385), (.336, -.030, .282), (.262, -.165, .258), (.142, -.285, .296), (-.022, -.368, .334), (-.158, -.272, .326), (-.268, -.160, .294), (-.338, -.030, .306), (-.295, .085, .392)]
UPPER = [(.292, .070, .448), (.298, -.020, .488), (.228, -.104, .552), (.118, -.182, .606), (-.014, -.246, .612), (-.112, -.176, .622), (-.216, -.098, .592), (-.292, -.020, .530), (-.292, .070, .468)]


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
    s.sweep([(.268, .010, .540), (.190, -.072, .598), (.090, -.150, .636), (0, -.192, .646), (-.085, -.148, .648), (-.180, -.068, .624), (-.264, .015, .566)], [.040, .056, .054, .046, .050, .052, .038], .82, (0, -.5, 1), k=.028, mat=BONE, rough=.012, freq=15)      # the face above the lip
    s.sweep([(0, -.250, .636), (.004, -.130, .672), (0, .0, .705), (-.004, .100, .705), (0, .190, .635)], [.007, .011, .017, .024, .012], [.8, .9, 1.1, 1.3, 1.0], (0, 0, 1), k=.024, mat=BONE, p=1.7, rough=.007, freq=36)
    for a, b, c, r in (((.022, .010, .705), (.110, .010, .680), (.225, .030, .585), .034), ((.022, .075, .710), (.125, .085, .680), (.245, .080, .570), .038), ((.018, .145, .680), (.125, .170, .640), (.240, .130, .540), .036)):
        s.muscle([a, b, c], [.014, r, .016], .55, [(0, 0, 1), (.4, 0, 1), (1, 0, .4)], fibres=6, k=.009, depth=.0045)
    s.sweep([(.075, -.085, .690), (.150, -.060, .690), (.225, .005, .650)], [.030, .046, .030], .62, (.1, -.35, 1), k=.045, mat=BONE, rough=.008, freq=26)      # a shelf over the left eye, grown into the skull
    s.sweep([(-.085, -.075, .688), (-.140, -.045, .684)], [.026, .034], .55, (-.1, -.35, 1), k=.045, mat=BONE, rough=.012, freq=34)
    # its left eye: a slanted pit that goes a long way in under the shelf, with a coal at the bottom
    s.sweep([(.074, -.200, .654), (.120, -.158, .664), (.172, -.100, .664)], [.0080, .0185, .0095], 1.0, (0, -.5, 1), k=.006, op=1)
    s.sweep([(.112, -.150, .660), (.122, -.105, .640)], [.0160, .0110], k=.006, op=1)
    s.sweep([(.100, -.158, .652), (.124, -.134, .653), (.146, -.108, .652)], [.0040, .0092, .0050], .8, k=.001, mat=HOT, heat=.95, reach=.001)
    # its right one burst long ago: a ragged hole that leaks fire, split down to the lip and back over the skull
    s.sweep([(-.126, -.180, .672), (-.134, -.125, .662), (-.132, -.080, .640)], [.0215, .0170, .0110], [.8, .9, 1], (-.4, 0, 1), k=.004, op=1, rough=.007, freq=55)
    s.sweep([(-.134, -.110, .650), (-.130, -.085, .642)], [.0085, .0070], k=.001, mat=HOT, heat=.70, reach=.001)
    s.sweep([(-.104, -.105, .722), (-.150, -.085, .712), (-.165, -.060, .712)], [.004, .016, .004], .7, k=.008, op=1, rough=.008, freq=50)      # where the shelf broke off
    rng = np.random.default_rng(17)
    for i in range(16):     # vessels once ran out of the bone above the teeth
        t = -.92 + 1.84 * (i + rng.uniform(.2, .8)) / 16; p, n = (q[0] for q in s.snap((t * .245, -.255 + .235 * t * t, .640 - .045 * abs(t) + rng.uniform(-.012, .014))))
        s.sweep([p + n * .004, p - n * .010], [rng.uniform(.0045, .0070), .003], k=.003, op=1)
    s.sweep([(.016, -.262, .624), (.024, -.225, .648), (.022, -.180, .668)], [.008, .011, .002], .8, (1, 0, 0), k=.004, op=1, mirror=True)
    for i in range(5): s.sweep([(-.050 + i * .004, -.128 - i * .017, .664 - i * .006), (.003, -.142 - i * .018, .672 - i * .007), (.050 - i * .004, -.128 - i * .017, .664 - i * .006)], [.002, .0055, .002], k=.005, mat=BONE, rough=.002, freq=60)
    s.sweep(UPPER, [.014, .018, .022, .018, .021, .016, .019, .016, .013], 1.15, (0, 0, 1), k=.024, mat=BONE, p=2.2, rough=.012, freq=34, n=44)      # the ridge the teeth stand in
    # the bite: the thickest muscles it has, from the ridge of the skull down to the lower jaw
    for a, b, c, r in (((.205, .105, .610), (.300, .080, .530), (.330, .040, .395), .044), ((.250, .040, .600), (.318, .012, .510), (.345, -.040, .365), .034), ((.165, .170, .600), (.262, .150, .510), (.305, .100, .400), .044)):
        s.muscle([a, b, c], [.018, r, .018], .6, [(0, 0, 1), (1, 0, .5), (1, 0, 0)], fibres=6, k=.008, depth=.0045)
    s.part = 0


def jaw(s):
    s.part = JAW
    s.sweep([(-.17, -.05, .262), (0, -.08, .243), (.17, -.05, .262)], [.150, .185, .150], .42, (0, 0, 1), k=.03)
    s.sweep([(-.08, -.18, .270), (0, -.24, .285), (.08, -.18, .270)], .105, .44, (0, 0, 1), k=.03)
    for sd in (1, -1):      # two long bones that never quite grew together at the chin
        half = LOWER[:5] if sd > 0 else LOWER[:3:-1]; q = [(x, y, z + .006) for x, y, z in half]; q[-1] = (-.022 + .014 * sd, -.374, .326 + .014 * (sd < 0))
        s.sweep(q, [.026, .036, .040, .038, .030], [1.2, 1.3, 1.25, 1.2, 1.35], (0, 0, 1), k=.010, mat=BONE, p=2.5, rough=.009, freq=30, fibres=5, depth=.004, n=30)
        s.sweep([(x * 1.03, y - .010, z - .020) for x, y, z in half[1:4]], [.010, .022, .008], .7, (sd, -.6, 0), k=.010, mat=BONE, rough=.006, freq=40)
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
    # The roof of the furnace goes with the skull, so that skin only has to stretch at the back, close to the hinge.
    s.part = HEAD; s.sweep([(-.145, -.028, .478), (.145, -.028, .478)], .102, .92, (0, 0, 1), k=.012, op=1, mat=HOT, heat=.42, reach=.120); s.part = JAW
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
        s.part = part; c = curve(np.array(rim, 'f8'), 200); n = len(sizes)
        for i, ln in enumerate(sizes):
            if not ln: continue
            u = .10 + .80 * (i + .5) / n + rng.normal(0, .006); p = c[int(u * 199)].copy(); out = p - (0, -.06, p[2]); out[2] = 0; out /= np.linalg.norm(out) + 1e-9
            p -= out * inset; p[2] += base; ln *= rng.uniform(.85, 1.15); r = .0062 + ln * .098; d = np.array((0, 0, up)) * ln
            side = np.array((-out[1], out[0], 0)); lean = side * ln * rng.normal(0, .20)       # each has grown its own way
            if not inner and rng.random() < .30:     # snapped, with a slanted edge
                s.horn([p - d / ln * .020, p + d * .30 + out * .006, p + d * .52 + lean * .5], [r, r * .90, r * .66], mat=TOOTH, rings=60, ring=.0008, k=.003, flat=.85, up=tuple(out), rough=.004, freq=90)
                q = p + d * .56 + lean * .5; s.sweep([q - side * r * 1.6 + d / ln * .006, q + side * r * 1.6 - d / ln * .005], r * .55, k=.001, op=1, mat=TOOTH, rough=.003, freq=110)
            else:
                s.horn([p - d / ln * .020, p + d * .45 + out * .010 + lean * .3, p + d - out * back * ln + lean], [r, r * .82, .0008], mat=TOOTH, rings=60, ring=.0008, k=.003, flat=.85, up=tuple(out))
    if not inner: row(LOWER, JAW, 1, [.046, .070, .0, .104, .060, .128, .050, .0, .092, .076, .118, .054, .0, .108, .064, .0, .098, .058, .044], .000, .034, .16)
    if inner: row(LOWER, JAW, 1, [0, .040, .048, .036, .050, .040, .054, .042, .036, .048, .040, .050, .036, .044, .038, 0], .040, .024, .30)
    if not inner: row(UPPER, HEAD, -1, [.040, .062, .096, .050, .0, .110, .058, .084, .0, .066, .122, .052, .0, .074, .104, .048, .0, .070, .042], -.002, -.018, .06)
    if inner: row(UPPER, HEAD, -1, [0, .034, .042, .036, .046, .034, .042, .038, .046, .036, .042, .034, 0], .036, -.010, .16)
    if inner: return
    # tusks that close outside the lip; the right one snapped long ago, on a slant
    s.part = JAW
    s.horn([(.225, -.205, .270), (.284, -.262, .312), (.314, -.275, .400), (.300, -.262, .505)], [.033, .029, .019, .0008], rings=55, ring=.003, mat=TOOTH, k=.006, fibres=4, depth=.002)
    s.horn([(-.228, -.200, .300), (-.286, -.258, .334), (-.312, -.274, .384)], [.034, .031, .026], rings=55, ring=.003, mat=TOOTH, k=.006, fibres=4, depth=.002)
    s.sweep([(-.350, -.262, .372), (-.312, -.282, .398), (-.272, -.300, .384)], [.020, .024, .016], k=.001, op=1, mat=TOOTH, rough=.012, freq=70)
    s.part = 0


def sinew(s):
    """Hide torn open to the hinge: ropes still hold at the corners, the rest hangs in strips. They hide where the rims meet."""
    for top, low, r, bow in (((.262, -.055, .520), (.300, -.090, .285), .0125, .012), ((.292, .000, .478), (.325, -.030, .300), .0165, .010), ((.236, -.098, .545), (.262, -.150, .275), .0085, -.010),
                             ((-.285, -.010, .520), (-.320, -.035, .320), .0165, .008), ((-.246, -.070, .565), (-.292, -.110, .312), .0095, -.014)):
        top, low = np.array(top), np.array(low); mid = (top + low) / 2; out = np.array((np.sign(top[0]) * .8, -.6, 0)) * bow
        s.part = HEAD; s.sweep([top + (0, 0, .015), top * .75 + low * .25 + out * .6, mid + out], [r * 1.9, r * 1.1, r * .8], .65, (np.sign(top[0]), -.8, 0), k=.010, fibres=4, depth=.002, rough=.003, freq=60)
        s.part = JAW; s.sweep([mid + out, top * .25 + low * .75 + out * .6, low - (0, 0, .010)], [r * .8, r * 1.1, r * 2.0], .65, (np.sign(top[0]), -.8, 0), k=.010, fibres=4, depth=.002, rough=.003, freq=60)
    s.part = HEAD
    for x, y, z, ln, r in ((.176, -.132, .572, .120, .0100), (.060, -.205, .600, .085, .0080), (-.168, -.120, .598, .150, .0095)):      # torn through, hanging from the palate
        s.sweep([(x, y + .012, z), (x * 1.02, y, z - ln * .5), (x * .98 + .006, y + .010, z - ln)], [r * 1.7, r, .0025], .6, (.3, -1, 0), k=.007, fibres=3, depth=.0015, rough=.003, freq=60)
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
    c([(-.120, -.170, .690), (-.100, -.215, .655), (-.105, -.225, .630)], .0060, 15, 2, .03); c([(-.140, -.140, .695), (-.125, -.080, .720), (-.090, -.020, .735)], .0070, 16, 4, .035); c([(-.155, -.140, .680), (-.200, -.085, .665), (-.240, -.040, .620)], .0055, 17, 3, .03)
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
    skull(s); jaw(s); furnace(s); carapace(s); teeth(s); sinew(s); s.keep_base(); gullet(s); teeth(s, inner=True); fissures(s)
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
    idle = [(0, P()), (.8, P(head=(11, 0, 3), jaw=(-7, 0, -2), chest=(1, 0, 1), move=(-.004, 0, -.002))), (1.25, P(head=(13, 2, -2), jaw=(-8, 0, 3), chest=(1, 0, 1), move=(-.004, 0, -.002))),
            (1.65, P(head=(12, -2, -4), jaw=(-8, 0, -3), chest=(1, 0, -1), move=(.002, 0, -.002))), (2.6, P(head=(-9, 0, -4), jaw=(6, 0, 0), chest=(-3, 0, 0), move=(.004, 0, .004))),
            (3.1, P(head=(-10, 0, -2), jaw=(5, 0, 0), chest=(-3, 0, 0), move=(.004, 0, .006)))]
    def breathe(t):
        b = np.sin(T * t / 1.9); return {'chest': (-1.2 * b, 0, 0), 'move:hips': (0, 0, .008 + .004 * b), 'clavicle.L': (0, -2 * b, 0), 'clavicle.R': (0, 2 * b, 0), 'head': (-1.5 * b, 0, 0), 'fingers.L': (-6 * b, 0, 0), 'fingers.R': (5 * b, 0, 0),
                'upper_arm.L': (0, 3, 0), 'upper_arm.R': (0, -3, 0)}      # elbows in, to stay on its square
    # out of the ground, mouth first
    under = P(feet(-.62, -.02), move=(0, 0, -.80), chest=(-22, 0, 0), head=(-16, 0, 0), jaw=(8, 0, 0), upper_arm__L=(-60, 0, 0), upper_arm__R=(-66, 0, 0), forearm__L=(-20, 0, 0), forearm__R=(-20, 0, 0))
    over = P(feet(.15, -.02), move=(0, 0, .19), chest=(-14, 0, 0), head=(-22, 0, 0), jaw=(14, 0, 0), upper_arm__L=(-34, 0, 0), upper_arm__R=(-40, 0, 0), forearm__L=(-16, 0, 0), forearm__R=(-16, 0, 0))
    hit = P(move=(0, 0, -.030), hips=(4, 0, 0), chest=(8, 0, 0), head=(4, 0, 0), jaw=(-4, 0, 0))
    sink = P(move=(0, 0, -.060), hips=(5, 0, 0), chest=(9, 0, 0), head=(12, 0, 0), jaw=(-9, 0, 0))
    brace = P(move=(0, .008, -.028), hips=(1, 0, 0), chest=(2, 0, 0), head=(14, 0, 0), jaw=(-9, 0, 0), upper_arm__L=(-6, 5, 0), upper_arm__R=(-6, -5, 0), forearm__L=(-6, 0, 0), forearm__R=(-6, 0, 0))
    gape = P(move=(0, .050, -.010), hips=(-7, 0, 0), chest=(-9, 0, 0), head=(-26, 0, 0), jaw=(17, 0, 0), upper_arm__L=(10, 0, 0), upper_arm__R=(10, 0, 0))
    bite = P(move=(0, -.085, .0), hips=(8, 0, 0), chest=(11, 0, 0), head=(17, 0, 0), jaw=(-11, 0, 0), upper_arm__L=(14, 0, 0), upper_arm__R=(14, 0, 0))
    worry = {**bite, 'chest': (12, 0, 9), 'head': (17, 5, 0)}
    roar = P(move=(0, -.013, -.008), hips=(0, 0, 0), chest=(2, 0, 0), head=(-15, 0, 0), jaw=(15, 0, 0), upper_arm__L=(-2, 0, 0), upper_arm__R=(-2, 0, 0))
    left = {**roar, 'chest': (1, 0, 6), 'head': (-17, 0, 5), 'jaw': (17, 0, 0)}; right = {**roar, 'chest': (3, 0, -6), 'head': (-13, 0, -5), 'jaw': (13, 0, 0)}
    shake = lambda t: {'jaw': (1.5 * np.sin(T * t * 9), 0, 0), 'head': (1.4 * np.sin(T * t * 8 + 1), .8 * np.sin(T * t * 7), 0), 'move:hips': (0, 0, .003 * np.sin(T * t * 8))}
    return {'idle': c(arm, 'idle', 3.8, idle, loop=True, layer=breathe),
            'arrive': c(arm, 'arrive', .7, [(0, under), (.17, over, 'out'), (.30, hit, 'in'), (.40, sink, 'out'), (.70, P())]),
            'brace': c(arm, 'brace', .4, [(0, P()), (.4, brace, 'out')]),
            'strike': c(arm, 'strike', .6, [(0, P()), (.17, gape, 'out'), (.30, bite, 'in'), (.40, worry), (.60, P())]),
            'cheer': c(arm, 'cheer', 2.8, [(0, roar), (.95, left), (1.9, right)], loop=True, layer=shake)}


if __name__ == '__main__':
    import detail
    detail.main(build, scale=.9, seed=9, light=.85, clean=lambda p: smoothstep(.25, .15, p[:, 2]), veins=lambda p: np.maximum(smoothstep(.48, .62, p[:, 2]), smoothstep(.14, .24, p[:, 1]) * smoothstep(.18, .30, p[:, 2])))
