"""Maw: a jaw with a creature behind it. The jaw is wider than the body that drags it, so the trap shows from every side, and it gapes
upwards, so the fire shows from the game's high camera."""
import json
import numpy as np
from sculpt import *
import brute

J = {
    'hips': (0, .118, .245), 'spine': (0, .112, .310), 'chest': (0, .092, .385), 'neck': (0, .085, .430), 'head': (0, .100, .470), 'jaw': (0, .085, .345),
    'shoulder.L': (.160, .100, .345), 'elbow.L': (.278, .200, .225), 'wrist.L': (.335, .000, .130), 'knuckle.L': (.335, -.092, .080),
    'shoulder.R': (-.160, .095, .345), 'elbow.R': (-.280, .180, .225), 'wrist.R': (-.345, -.035, .138), 'knuckle.R': (-.340, -.120, .085),
    'hip.L': (.105, .130, .245), 'knee.L': (.232, .030, .205), 'ankle.L': (.232, .195, .080), 'ball.L': (.258, .085, .028),
    'hip.R': (-.105, .130, .245), 'knee.R': (-.236, .045, .200), 'ankle.R': (-.238, .215, .080), 'ball.R': (-.266, .110, .028),
}
J = {k: np.array(v, 'f8') for k, v in J.items()}
# The rims the teeth stand in, from its left hinge round the front to its right one. They sag towards the corners and hang lower on
# its left, where the jaw was once broken: rims that rise at the corners make it grin.
LOWER = [(.340, .115, .400), (.378, .000, .300), (.290, -.165, .260), (.146, -.285, .296), (-.022, -.368, .334), (-.162, -.272, .326), (-.296, -.160, .298), (-.380, .000, .322), (-.340, .115, .408)]
UPPER = [(0.257, 0.070, 0.448), (0.262, -0.020, 0.488), (0.201, -0.104, 0.552), (0.104, -0.182, 0.606), (-0.012, -0.246, 0.612), (-0.099, -0.176, 0.622), (-0.190, -0.098, 0.592), (-0.257, -0.020, 0.530), (-0.257, 0.070, 0.468)]


def body(s):
    y, z = (0, 1, 0), (0, 0, 1)
    # what drags the jaw along is only a stalk of a body, low behind and narrow, with a waist between it and the hinge
    s.sweep([(-.035, .112, .270), (0, .120, .278), (.035, .112, .270)], [.088, .102, .088], 1.0, y, k=.035)
    s.sweep([(-.050, .075, .395), (0, .090, .420), (.050, .075, .395)], [.082, .104, .082], 1.0, y, k=.045)
    for h, r in ((.265, .020), (.320, .024), (.375, .024)):     # flanks: ropes of muscle that carry the jaw
        s.muscle([(.040, .205, h), (.105, .165, h + .008), (.180, .090, h + .020), (.275, .045, h + .015)], [.012, r, r, .012], .6, [(0, 1, 0), (.6, .8, 0), (1, .2, 0), (1, -.2, 0)], fibres=5)
    s.muscle([(.05, -.02, .175), (.14, .04, .180), (.20, .13, .215)], [.02, .04, .02], .6, (0, 0, -1), fibres=5)


def skull(s):
    s.part = HEAD; s.slim = .88      # narrower than the jaw below it, so that there is daylight between the two
    # a flat wedge like a snapping turtle's: broad snout of bare bone, a ridge down the middle, jaw muscle on both sides of it
    s.sweep([(-.085, .050, .532), (0, .050, .552), (.085, .050, .532)], [.080, .102, .080], .80, (0, .1, 1), k=.05)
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
    s.slim = 1.0
    rng = np.random.default_rng(17)
    for i in range(16):     # vessels once ran out of the bone above the teeth
        t = -.92 + 1.84 * (i + rng.uniform(.2, .8)) / 16; p, n = (q[0] for q in s.snap((t * .216, -.255 + .235 * t * t, .640 - .045 * abs(t) + rng.uniform(-.012, .014))))
        s.sweep([p + n * .004, p - n * .010], [rng.uniform(.0045, .0070), .003], k=.003, op=1)
    s.sweep([(.016, -.262, .624), (.024, -.225, .648), (.022, -.180, .668)], [.008, .011, .002], .8, (1, 0, 0), k=.004, op=1, mirror=True)
    for i in range(5): s.sweep([(-.050 + i * .004, -.128 - i * .017, .664 - i * .006), (.003, -.142 - i * .018, .672 - i * .007), (.050 - i * .004, -.128 - i * .017, .664 - i * .006)], [.002, .0055, .002], k=.005, mat=BONE, rough=.002, freq=60)
    s.slim = 1.0; s.sweep(UPPER, [.014, .018, .022, .018, .021, .016, .019, .016, .013], 1.15, (0, 0, 1), k=.024, mat=BONE, p=2.2, rough=.012, freq=34, n=44)      # the ridge the teeth stand in
    # the bite: the thickest muscles it has, from the ridge of the skull down to the lower jaw
    for a, b, c, r in (((.122, .070, .610), (.236, .062, .545), (.345, .040, .405), .024), ((.220, .040, .600), (.290, .012, .500), (.362, -.030, .365), .024)):
        s.muscle([a, b, c], [.018, r, .018], .7, [(0, 0, 1), (1, 0, .5), (1, 0, 0)], fibres=5, k=.008, depth=.004)      # cords with daylight between them: the corner of the mouth is open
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
    s.part = HEAD; s.sweep([(-.108, -.030, .478), (.108, -.030, .478)], .096, .92, (0, 0, 1), k=.012, op=1, mat=HOT, heat=.42, reach=.120); s.part = JAW
    s.sweep([(0, -.05, .410), (0, .05, .400), (0, .13, .385)], [.082, .062, .030], op=1, k=.014, mat=HOT, heat=.80, reach=.095, fibres=8, depth=.022, rough=.012, freq=24)      # the gullet
    s.sweep([(0, .08, .398), (0, .15, .385)], [.018, .022], op=2, heat=1.0, reach=.055)
    for x, y in ((0, -.10), (.12, -.08), (-.12, -.08), (0, .06)): s.hot.append((x, y, .42, .045))
    s.part = 0


def gullet(s):
    # burnt ribs stand out against the light: over the palate, and up the walls from the gullet to the teeth
    for i, (y, w, z) in enumerate(((-.150, .132, .565), (-.110, .163, .556), (-.068, .180, .545), (-.024, .189, .530), (.020, .176, .505))):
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
    def row(rim, part, up, sizes, inset, base, back, flare=0.0, reach=.80):
        s.part = part; c = curve(np.array(rim, 'f8'), 200); n = len(sizes)
        for i, ln in enumerate(sizes):
            if not ln: continue
            u = .5 - reach / 2 + reach * (i + .5) / n + rng.normal(0, .006); p = c[int(u * 199)].copy(); out = p - (0, -.06, p[2]); out[2] = 0; out /= np.linalg.norm(out) + 1e-9
            p -= out * inset; p[2] += base; ln *= rng.uniform(.85, 1.15); r = .0062 + ln * .098; d = np.array((0, 0, up)) * ln
            side = np.array((-out[1], out[0], 0)); lean = side * ln * rng.normal(0, .20) + out * ln * flare * smoothstep(.15, .32, abs(p[0]))       # each has grown its own way
            if not inner and rng.random() < .30:     # snapped, with a slanted edge
                s.horn([p - d / ln * .020, p + d * .30 + out * .006, p + d * .52 + lean * .5], [r, r * .90, r * .66], mat=TOOTH, rings=60, ring=.0008, k=.003, flat=.85, up=tuple(out), rough=.004, freq=90)
                q = p + d * .56 + lean * .5; s.sweep([q - side * r * 1.6 + d / ln * .006, q + side * r * 1.6 - d / ln * .005], r * .55, k=.001, op=1, mat=TOOTH, rough=.003, freq=110)
            else:
                s.horn([p - d / ln * .020, p + d * .45 + out * .010 + lean * .3, p + d - out * back * ln + lean], [r, r * .82, .0008], mat=TOOTH, rings=60, ring=.0008, k=.003, flat=.85, up=tuple(out))
    if not inner: row(LOWER, JAW, 1, [.062, .096, .070, .0, .122, .078, .104, .060, .128, .050, .0, .092, .076, .118, .054, .0, .108, .064, .094, .0, .126, .080, .100, .058], .000, .034, .16, .62, .93)
    if inner: row(LOWER, JAW, 1, [0, .040, .048, .036, .050, .040, .054, .042, .036, .048, .040, .050, .036, .044, .038, 0], .040, .024, .30)
    if not inner: row(UPPER, HEAD, -1, [.040, .062, .096, .050, .0, .110, .058, .084, .0, .066, .122, .052, .0, .074, .104, .048, .0, .070, .042], -.002, -.018, .06)
    if inner: row(UPPER, HEAD, -1, [0, .034, .042, .036, .046, .034, .042, .038, .046, .036, .042, .034, 0], .036, -.010, .16)
    if inner: return
    # the corners of the jaw grow on past the hinge as hooks, and a great tusk stands out on each side: what shows of the mouth from behind
    s.part = JAW
    for sd, up, tip in ((1, 1.0, .0010), (-1, .86, .0010)):
        s.horn([(.325 * sd, .040, .365), (.370 * sd, .100, .395), (.398 * sd, .122, .490 * up + .055 * (1 - up)), (.412 * sd, .105, .650 * up), (.372 * sd, .070, .830 * up)], [.050, .046, .037, .024, tip], rings=52, ring=.0035, k=.012, flat=.80, up=(0, 1, .3), fibres=5, depth=.005, rough=.004, freq=44)
        # teeth on the inside of the hook, as on a trap: from behind they are what tells a jaw from a horn
        hook = curve(np.array([(.370 * sd, .100, .395), (.398 * sd, .122, .490 * up + .055 * (1 - up)), (.412 * sd, .105, .650 * up), (.372 * sd, .070, .830 * up)]), 40)
        for t, ln in ((.08, .080), (.24, .110), (.40, .070), (.56, .095), (.72, .055)) if sd > 0 else ((.04, .085), (.22, .060), (.38, .094), (.66, .062)):
            q = hook[int(t * 39)]; d = np.array((-sd * .92, .10, .42)); r = .010 + ln * .09
            s.horn([q - d * .004, q + d * ln * .55 + (0, 0, -.004), q + d * ln + (0, 0, ln * .14)], [r * 1.15, r * .85, .0010], rings=60, ring=.0008, k=.005, flat=.85, mat=TOOTH)
        s.pale += [(.400 * sd, .110, .420, .10), (.400 * sd, .120, .560, .12), (.350 * sd, .020, .330, .08), (.385 * sd, .080, .720, .12)]
    s.horn([(.345, -.055, .285), (.394, -.070, .335), (.414, -.060, .440), (.400, -.030, .580)], [.036, .032, .022, .0010], rings=55, ring=.003, mat=TOOTH, k=.008, fibres=4, depth=.002)
    s.horn([(-.345, -.060, .300), (-.394, -.078, .345), (-.415, -.070, .430), (-.410, -.050, .505)], [.037, .034, .026, .017], rings=55, ring=.003, mat=TOOTH, k=.008, fibres=4, depth=.002)
    s.sweep([(-.450, -.050, .505), (-.410, -.055, .520), (-.370, -.050, .488)], [.016, .020, .014], k=.001, op=1, mat=TOOTH, rough=.010, freq=70)
    # tusks that close outside the lip; the right one snapped long ago, on a slant
    s.part = JAW
    s.horn([(.225, -.205, .270), (.284, -.262, .312), (.314, -.275, .400), (.300, -.262, .505)], [.033, .029, .019, .0008], rings=55, ring=.003, mat=TOOTH, k=.006, fibres=4, depth=.002)
    s.horn([(-.228, -.200, .300), (-.286, -.258, .334), (-.312, -.274, .384)], [.034, .031, .026], rings=55, ring=.003, mat=TOOTH, k=.006, fibres=4, depth=.002)
    s.sweep([(-.350, -.262, .372), (-.312, -.282, .398), (-.272, -.300, .384)], [.020, .024, .016], k=.001, op=1, mat=TOOTH, rough=.012, freq=70)
    s.part = 0


def sinew(s):
    """Hide torn open to the hinge: ropes still hold at the corners, the rest hangs in strips. They hide where the rims meet."""
    for top, low, r, bow in (((.231, -.055, .520), (.332, -.080, .290), .0125, .012), ((.257, .000, .478), (.362, -.010, .305), .0165, .010), ((.208, -.098, .545), (.288, -.145, .275), .0085, -.010),
                             ((-.251, -.010, .520), (-.362, -.010, .322), .0165, .008), ((-.216, -.070, .565), (-.325, -.095, .312), .0095, -.014)):
        top, low = np.array(top), np.array(low); mid = (top + low) / 2; out = np.array((np.sign(top[0]) * .8, -.6, 0)) * bow
        s.part = HEAD; s.sweep([top + (0, 0, .015), top * .75 + low * .25 + out * .6, mid + out], [r * 1.9, r * 1.1, r * .8], .65, (np.sign(top[0]), -.8, 0), k=.010, fibres=4, depth=.002, rough=.003, freq=60)
        s.part = JAW; s.sweep([mid + out, top * .25 + low * .75 + out * .6, low - (0, 0, .010)], [r * .8, r * 1.1, r * 2.0], .65, (np.sign(top[0]), -.8, 0), k=.010, fibres=4, depth=.002, rough=.003, freq=60)
    s.part = HEAD
    for x, y, z, ln, r in ((.176, -.132, .572, .120, .0100), (.060, -.205, .600, .085, .0080), (-.168, -.120, .598, .150, .0095)):      # torn through, hanging from the palate
        s.sweep([(x, y + .012, z), (x * 1.02, y, z - ln * .5), (x * .98 + .006, y + .010, z - ln)], [r * 1.7, r, .0025], .6, (.3, -1, 0), k=.007, fibres=3, depth=.0015, rough=.003, freq=60)
    s.part = 0


def keel(s):
    """No shell: ribs, and one crooked ridge of spines from the brow to the tail."""
    s.part = 0
    for i, (z, r) in enumerate(((.470, .0165), (.405, .0185), (.340, .0175), (.280, .0155))):
        for sd in (1, -1):
            j = .008 * np.sin(i * 5.1 + sd); q = s.snap([(.008 * sd, .30, z + .022), (.070 * sd, .24, z + .010 + j), (.125 * sd, .16, z - .010 + j), (.150 * sd, .06, z - .030)], depth=-.004)[0]
            s.sweep(q, [r * .9, r, r * .85, .006], .85, (0, .6, .5), k=.009, fibres=4, depth=.003, rough=.004, freq=44)
    rng = np.random.default_rng(14)
    for i, (y, z, ln, x) in enumerate(((-.010, .705, .150, .014), (.045, .705, .290, -.012), (.105, .660, .090, .014), (.155, .595, .235, -.010), (.200, .500, .085, .012), (.225, .410, .165, -.008), (.230, .330, .060, .008))):
        s.part = HEAD if i < 3 else 0
        q, n = (a[0] for a in s.snap((x, y, z))); d = np.array((rng.normal(0, .13), -.12 + .10 * i, 1.0)); d /= np.linalg.norm(d); w = .020 + ln * .125; along = np.array((0, 1, -.4 - .15 * i)); bent = np.array((rng.normal(0, .10), .10, -.02)) * ln
        s.sweep([q - d * .030, q + d * ln * .28, q + d * ln * .66 + bent * .35, q + d * ln + bent], [w * 1.25, w, w * .60, .0012], [.62, .52, .50, .6], (1, 0, 0), k=.014, mat=BONE, p=1.7, rings=60, ring=.002, fibres=4, depth=.004, rough=.005, freq=42)
        s.pale.append((*(q + d * ln + bent), ln * .45))
    for x, y, z, ln, r in ((-.196, .000, .615, .120, .031), (-.150, .010, .680, .265, .034), (-.075, .000, .700, .085, .026), (.095, -.005, .700, .200, .028), (.165, .015, .670, .095, .034), (.202, .000, .608, .190, .028)):      # and on both sides of it, so that the skull never closes to a dome
        s.part = HEAD; q, n = (a[0] for a in s.snap((x, y, z))); stub = ln in (.120, .095); d = np.array((x * 2.3 + rng.normal(0, .16), -.06, 1.0)); d /= np.linalg.norm(d)
        s.horn([q - d * .015, q + d * ln * .5, q + d * ln + (.06 * x, .02 * ln, .16 * ln)], [r, r * .78, r * .52 if stub else .001], rings=60, ring=.003, k=.010, fibres=4, depth=.003, rough=.003, freq=50)
    s.part = 0


def fissures(s):
    c = lambda q, w, sd, n=4, leak=.045: s.crack(q, [.001, w, w * .8, .001], leak, n, seed=sd, sinew=w > .009, depth=1.8)
    s.part = HEAD
    c([(-.02, -.12, .74), (-.06, -.02, .74), (-.05, .08, .73), (-.10, .16, .70)], .0085, 11, 5); c([(.05, -.05, .73), (.11, .03, .72), (.13, .12, .69)], .0095, 12, 5)
    c([(-.120, -.170, .690), (-.100, -.215, .655), (-.105, -.225, .630)], .0060, 15, 2, .03); c([(-.140, -.140, .695), (-.125, -.080, .720), (-.090, -.020, .735)], .0070, 16, 4, .035); c([(-.155, -.140, .680), (-.200, -.085, .665), (-.240, -.040, .620)], .0055, 17, 3, .03)
    c([(.19, -.03, .70), (.23, .05, .66), (.24, .12, .60)], .007, 13); c([(-.17, -.02, .71), (-.22, .04, .67), (-.27, .05, .58)], .0075, 14)
    s.part = 0
    c([(.035, .20, .52), (.040, .24, .43), (.036, .25, .34)], .0070, 21, 2); c([(-.040, .23, .46), (-.042, .25, .37), (-.036, .24, .29)], .0065, 22, 1)      # along the keel, not across the back
    s.part = JAW
    c([(.08, -.35, .31), (.15, -.29, .27), (.23, -.22, .26)], .0065, 31, 3, .035); c([(-.04, -.38, .30), (-.10, -.33, .25), (-.13, -.27, .21)], .0070, 32, 3, .035); c([(.34, -.10, .33), (.36, -.03, .34), (.33, .05, .38)], .0065, 33, 3, .035)
    s.part = 0
    for sd, a, b, e in ((1, 'elbow.L', 'wrist.L', 41), (-1, 'elbow.R', 'wrist.R', 42)):
        l = Frame(J[a], J[b], sd, (0, -.3, 1)); c([l(-.1, .02, .05), l(.3, .015, .06), l(.75, -.01, .05)], .0085, e, 4)


def settle(p):
    return np.array(p, 'f8') * (.922, .922, .955) + (0, .018, .006)


def build(vox=.004):
    s = Sculpt((-.50, -.44, -.02), (.50, .52, 1.0), vox)
    body(s); s.gain = .74
    for sd, b in ((1, 1.0), (-1, 1.08)): brute.arm(s, sd, b, J, {1: 1.0, -1: 1.12})
    s.gain = .98
    for sd in (1, -1): brute.leg(s, sd, J)
    s.gain = 1.0
    skull(s); jaw(s); furnace(s); keel(s); teeth(s); sinew(s); s.keep_base(); gullet(s); teeth(s, inner=True); fissures(s)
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
    import act
    q = JOINTS; T = np.pi * 2; sin = np.sin
    def breathe(t):
        b = sin(T * t / 1.9); return {'chest': (-1.2 * b, 0, 0), 'move:hips': (0, 0, .004 * b), 'clavicle.L': (0, -2 * b, 0), 'clavicle.R': (0, 2 * b, 0), 'head': (-1.5 * b, 0, 0), 'fingers.L': (-6 * b, 0, 0), 'fingers.R': (5 * b, 0, 0)}
    st = act.Stage(rig, arm, {'move:hips': (0, 0, .008)}, {n: (6.5, .4, .020, ('hips', 'chest')) for n in ('fingers.L', 'fingers.R')}); st.trunk = ('hips', 'spine', 'chest', 'jaw', 'clavicle.L', 'clavicle.R')
    st.mesh = next((o for o in rig.bpy.data.objects if o.type == 'MESH'), None)
    where = {'hand.L': 'wrist.L', 'hand.R': 'wrist.R', 'foot.L': 'ankle.L', 'foot.R': 'ankle.R'}; arm['planted'] = json.dumps([*where])      # it walks on its hands too
    zero = {k: (0, 0, 0) for k in ('move:hips', 'move:head', 'hips', 'spine', 'chest', 'neck', 'head', 'jaw', *(b + s for b in ('clavicle', 'upper_arm', 'hand', 'fingers', 'thigh', 'foot') for s in ('.L', '.R')))}
    def P(move=(0, 0, 0), L=(0, 0, 0), R=(0, 0, 0), l=(0, 0, 0), r=(0, 0, 0), **a):
        """`L`, `R`: how far the hands are from where they stand; `l`, `r`: the feet. Head below 0 and jaw above 0 open the mouth."""
        o = {**zero, 'move:hips': move, **{k.replace('move__', 'move:').replace('__', '.'): v for k, v in a.items()}}
        for k, d in (('hand.L', L), ('hand.R', R), ('foot.L', l), ('foot.R', r)): o['at:' + k] = tuple(float(x) for x in q[where[k]] + d)
        return o
    claws = lambda a: {'fingers__L': (a, 0, 0), 'fingers__R': (a, 0, 0)}; all4 = lambda d: dict(L=d, R=d, l=d, r=d)

    # it chews on its own heat: the mouth nearly shuts, grinds sideways, then gapes and lets the light out
    idle = [(0, P()), (.8, P((-.004, 0, -.002), head=(11, 0, 3), jaw=(-7, 0, -2), chest=(1, 0, 1))), (1.25, P((-.004, 0, -.002), head=(13, 2, -2), jaw=(-8, 0, 3), chest=(1, 0, 1))),
            (1.65, P((.002, 0, -.002), head=(12, -2, -4), jaw=(-8, 0, -3), chest=(1, 0, -1))), (2.6, P((.004, 0, .004), head=(-9, 0, -4), jaw=(6, 0, 0), chest=(-3, 0, 0))), (3.1, P((.004, 0, .006), head=(-10, 0, -2), jaw=(5, 0, 0), chest=(-3, 0, 0)))]
    # out of the ground, mouth first, as if it bit its way up; it falls on its belly and shuts
    under = P((0, 0, -.80), **all4((0, 0, -.64)), chest=(-22, 0, 0), head=(-24, 0, 0), jaw=(16, 0, 0))
    over = P((0, -.020, .22), L=(0, -.04, .22), R=(0, -.02, .26), l=(0, .03, .14), r=(0, .05, .12), hips=(-14, 0, 0), chest=(-10, 0, 0), head=(-38, 0, 0), jaw=(28, 0, 0), **claws(-24))
    hit = P((0, 0, -.040), L=(.015, 0, 0), R=(-.015, 0, 0), hips=(5, 0, 0), chest=(8, 0, 0), head=(-10, 0, 0), jaw=(8, 0, 0))
    sink = P((0, .010, -.085), L=(.015, 0, 0), R=(-.015, 0, 0), hips=(5, 0, 0), chest=(7, 0, 0), head=(15, 0, 0), jaw=(-8, 0, 0))
    heave = P((0, .005, .022), hips=(-4, 0, 0), chest=(-4, 0, 0), head=(-10, 0, 3), jaw=(4, 0, 0))
    brace = P((0, .008, -.028), hips=(1, 0, 0), chest=(2, 0, 0), head=(14, 0, 0), jaw=(-9, 0, 0))

    # the bite: the whole front opens, then falls shut on it and tears
    gape = P((0, .015, .020), L=(.010, .02, .03), R=(-.010, .02, .03), hips=(-13, 0, 0), chest=(-10, 0, 0), head=(-36, 0, 0), jaw=(25, 0, 0), **claws(-14))
    bite = P((0, -.095, .010), hips=(9, 0, 0), chest=(11, 0, 0), head=(18, 0, 0), jaw=(-12, 0, 0))
    worry = lambda z: {**bite, 'move:hips': (z * .0012, -.080, .004), 'chest': (10, z * .4, z), 'head': (17, z * .5, z * .3)}
    # the other: it stands up and lets all of itself fall
    tower = P((0, .000, .085), L=(.010, -.02, .32), R=(-.010, .00, .36), hips=(-34, 0, 0), chest=(-8, 0, 0), head=(-18, 0, 0), jaw=(26, 0, 0), **claws(-34))
    slam = P((0, -.055, -.070), L=(.010, -.050, 0), R=(-.010, -.050, 0), hips=(9, 0, 0), chest=(9, 0, 0), head=(16, 0, 0), jaw=(-10, 0, 0), **claws(10))
    grind = lambda z: {**slam, 'move:hips': (z * .001, -.050, -.095), 'jaw': (-10, 0, z), 'head': (18, 0, -z * .6)}

    # the voice: it swallows, shakes with what is coming up, and then opens; and when it can't open any further, it does
    swallow = P((0, .020, -.070), L=(.010, 0, 0), R=(-.010, 0, 0), hips=(3, 0, 0), chest=(8, 0, 0), head=(17, 0, 0), jaw=(-11, 0, 0))
    full = P((0, .040, -.085), L=(.015, 0, 0), R=(-.015, 0, 0), hips=(-4, 0, 0), chest=(4, 0, 0), head=(20, 0, 0), jaw=(-12, 0, 0))
    open_ = P((0, -.010, .055), L=(.030, -.020, 0), R=(-.030, -.020, 0), hips=(-15, 0, 0), chest=(-10, 0, 0), head=(-32, 0, 0), jaw=(24, 0, 0), **claws(8))
    def loud(z, h, j): return P((z * .0008, -.060, .095), L=(.030, -.020, 0), R=(-.030, -.020, 0), hips=(-14, 0, 0), chest=(-9, z * .3, z * .6), head=(h, z * .4, z * .5), jaw=(j, 0, -z * .3), **claws(8))
    shut = P((0, -.010, -.050), L=(.030, -.020, 0), R=(-.030, -.020, 0), hips=(4, 0, 0), chest=(9, 0, 0), head=(20, 0, 0), jaw=(-13, 0, 0))
    chew = lambda z: P((z * .001, 0, -.012), head=(10, z * .3, -z * .6), jaw=(-7, 0, z), chest=(2, 0, 0))
    ring = act.swell(.38, .42, 1.04, 1.16); brew = act.swell(.12, .24, .28, .36)
    def roaring(t): r, b = ring(t), brew(t); return {'jaw': (3.0 * r * sin(T * 9.5 * t), 0, 1.2 * r * sin(T * 7 * t)), 'head': (2.4 * r * sin(T * 9 * t + 1) + 1.4 * b * sin(T * 11 * t), 1.6 * r * sin(T * 8 * t), 0), 'chest': (1.2 * r * sin(T * 9.5 * t + 2), 2.2 * b * sin(T * 10 * t), 0),
                                                     'move:hips': (.004 * b * sin(T * 10 * t), 0, .004 * r * sin(T * 9.5 * t)), 'fingers.L': (9 * r * sin(T * 8 * t), 0, 0), 'fingers.R': (9 * r * sin(T * 8 * t + 1), 0, 0)}

    # the spell: it leans back with its cheeks full, and spits
    fill = P((0, .075, .010), L=(.005, .03, 0), R=(-.005, .03, 0), hips=(-15, 0, 0), chest=(-12, 0, 0), head=(12, 0, 0), jaw=(-9, 0, 0))
    spit = P((0, -.085, .015), L=(.015, 0, 0), R=(-.015, 0, 0), hips=(4, 0, 0), chest=(2, 0, 0), head=(-34, 0, 0), jaw=(30, 0, 0), **claws(10))
    recoil = P((0, .055, -.025), L=(.015, 0, 0), R=(-.015, 0, 0), hips=(-7, 0, 0), chest=(-4, 0, 0), head=(-22, 0, 0), jaw=(20, 0, 0))
    drip = P((0, .020, -.045), hips=(1, 0, 0), chest=(6, 0, 0), head=(0, 0, 4), jaw=(10, 0, -3)); brim = act.swell(.12, .24, .30, .38)

    # struck: the jaw is knocked out of line
    struck = P((.030, .065, .010), L=(.02, .02, .05), hips=(-12, 6, -8), chest=(-10, 8, -12), head=(-20, 10, -14), jaw=(14, -8, -20), **claws(-20))
    reel = P((.010, .035, -.060), hips=(3, -2, 2), chest=(7, -3, 5), head=(14, -4, 6), jaw=(-6, 2, 9))

    # stone: it gnaws at the leg that won't come, tears at it, and dies gaping at the sky
    gnaw = lambda j, d: P((-.045, -.010 - d, -.015), hips=(4, -8, -10), chest=(12, -10, -18), head=(j, -4, -8), jaw=(-j * .55, 0, 0))
    tear = P((-.005, -.040, .010), L=(.020, -.050, .180), hips=(-11, 5, 0), chest=(-4, 8, 3), head=(8, 6, 6), jaw=(-7, 0, 3), **claws(-20))
    statue = P((.012, -.072, .065), L=(.000, -.120, .330), R=(0, 0, 0), hips=(-22, 5, 5), chest=(-10, 5, 7), head=(-30, 3, -4), jaw=(26, -3, 5), hand__L=(-40, 0, 0), fingers__L=(30, 0, 0), fingers__R=(12, 0, 0))
    stone = {'foot.L': 0, 'foot.R': 0, 'hand.R': 0, 'fingers.R': .3, 'hips': .54, 'spine': .56, 'chest': .66, 'clavicle.R': .56, 'clavicle.L': .68, 'hand.L': .72, 'fingers.L': .76, 'jaw': .76, 'head': .84}
    strain = lambda t: {n: np.array(v) * act.smooth(0, .12, t) for n, v in {'head': (2.0 * sin(T * 9 * t), 1.6 * sin(T * 8 * t + 1), 0), 'jaw': (2.2 * sin(T * 9.5 * t), 0, 0), 'chest': (1.0 * sin(T * 9 * t + 2), 0, 0)}.items()}
    crack = {**statue, 'move:hips': (.010, -.010, .020), 'head': (-10, 2, -2), 'jaw': (8, -2, 3)}
    burst = P((0, -.045, .095), L=(.040, .000, .26), R=(-.040, .010, .24), hips=(-24, 0, 0), chest=(-14, 0, 0), head=(-50, 0, 0), jaw=(34, 0, 0), **claws(-34))
    land = P((0, .005, -.075), L=(.020, 0, 0), R=(-.020, 0, 0), hips=(4, 0, 0), chest=(9, 0, 0), head=(18, 0, 0), jaw=(-12, 0, 0)); wet = act.swell(.52, .60, .78, .94)
    stand = P((0, 0, .000), L=(.020, 0, 0), R=(-.020, 0, 0), head=(8, 0, 0), jaw=(-5, 0, 0))
    def dry(t):
        w = lambda late: wet(t - late) * sin(T * 5.6 * (t - late)) * (1 - act.smooth(.84, .98, t)); s = act.swell(0, .2, .22, .25)(t)
        return {'chest': (1.2 * s * sin(T * 10 * t), 13 * w(0), 6 * w(0)), 'hips': (0, 6 * w(-.03), 0), 'head': (2.0 * s * sin(T * 9 * t), 6 * w(.05), 5 * w(.05)), 'jaw': (2.0 * s * sin(T * 9 * t) + 4 * abs(w(.08)), 0, -12 * w(.10))}

    # the end: the fire goes out of it, and there is nothing else that held it up. It falls into its own mouth
    thrown = P((0, .005, .065), L=(.010, .02, .10), R=(-.010, .02, .12), hips=(-18, 4, 0), chest=(-12, 4, 0), head=(-46, 0, 0), jaw=(32, 0, 0), **claws(-24))
    sag = P((.010, .030, -.060), L=(.020, -.03, 0), R=(-.015, .02, 0), hips=(-4, 6, 2), chest=(4, 6, 2), head=(-20, 4, 0), jaw=(22, 0, 4))
    fall = P((.015, .010, -.170), L=(.030, -.070, -.010), R=(-.030, .040, -.030), l=(.030, -.03, 0), r=(-.030, .02, 0), hips=(-7, 7, 2), chest=(2, 4, 3), head=(18, 3, 2), jaw=(12, 0, 4), move__head=(0, .01, -.080))
    clap = P((.015, .010, -.180), L=(.040, -.090, -.030), R=(-.040, .050, -.040), l=(.040, -.03, 0), r=(-.040, .02, 0), hips=(-8, 7, 2), chest=(2, 5, 3), head=(14, 3, 4), jaw=(12, 0, 6), move__head=(0, .00, -.080))
    dead = P((.015, .010, -.190), L=(.050, -.100, -.050), R=(-.050, .055, -.050), l=(.045, -.03, 0), r=(-.045, .02, 0), hips=(-9, 8, 2), chest=(2, 6, 3), head=(30, 4, 6), jaw=(13, 0, 8), move__head=(.006, .015, -.105), **claws(16))

    # bored: it ploughs its jaw through the ground, tosses what it finds into its throat, chews, and swallows hard
    dig = lambda y: P((0, y, .000), L=(.010, 0, 0), R=(-.010, 0, 0), hips=(9, 0, 0), chest=(14, 0, 0), head=(-34, 0, 0), jaw=(14, 0, 0))
    toss = P((0, .000, .045), hips=(-17, 0, 0), chest=(-14, 0, 0), head=(-8, 0, 0), jaw=(6, 0, 0)); catch = P((0, -.030, .045), hips=(-15, 0, 0), chest=(-12, 0, 0), head=(-30, 0, 0), jaw=(20, 0, 0)); snap = P((0, .010, .020), hips=(-9, 0, 0), chest=(-8, 0, 0), head=(17, 0, 0), jaw=(-11, 0, 0))
    gulp = P((0, .030, .020), hips=(-8, 0, 0), chest=(-10, 0, 0), head=(6, 0, 0), jaw=(-10, 0, 0))

    howl = lambda z: P((0, -.045, .030), L=(.010, 0, 0), R=(-.010, 0, 0), hips=(-12, 0, 0), chest=(-8, 0, z), head=(-36, 0, z * .6), jaw=(24, 0, 0)); clack = lambda z: P((0, -.010, -.035), L=(.010, 0, 0), R=(-.010, 0, 0), hips=(3, 0, 0), chest=(5, 0, z), head=(17, 0, z * .4), jaw=(-12, 0, 0))
    half = lambda z: P((0, .010, .000), L=(.010, 0, 0), R=(-.010, 0, 0), hips=(-4, 0, 0), chest=(-2, 0, z), head=(-14, 0, z * .5), jaw=(12, 0, 0)); held = act.swell(1.10, 1.25, 2.60, 2.78)
    shake = lambda t: {'jaw': (2.2 * held(t) * sin(T * 9 * t), 0, 0), 'head': (1.8 * held(t) * sin(T * 8 * t + 1), 1.0 * held(t) * sin(T * 7 * t), 0), 'move:hips': (0, 0, .003 * held(t) * sin(T * 8 * t))}
    c = st.play
    return {'idle': c('idle', 3.8, idle, loop=True, layer=breathe),
            'arrive': c('arrive', .7, [(0, under), (.17, over, 'out'), (.30, hit, 'in'), (.38, sink, 'out'), (.44, sink), (.58, heave), (.70, P())]),
            'brace': c('brace', .4, [(0, P()), (.4, brace, 'out')]),
            'strike': c('strike', .6, [(0, P()), (.17, gape, 'out'), (.21, gape), (.30, bite, 'in'), (.37, worry(-13)), (.45, worry(11)), (.60, P())]),
            'cheer': c('cheer', 3.4, [(0, clack(0)), (.18, half(-6)), (.30, clack(-6), 'in'), (.48, half(6)), (.60, clack(6), 'in'), (.92, clack(0)), (1.14, howl(-4), 'out'), (1.65, howl(-9)), (2.25, howl(9)), (2.65, howl(2)), (2.80, clack(0), 'in'), (3.10, clack(4))], loop=True, layer=shake),
            'roar': c('roar', 1.6, [(0, P()), (.14, swallow, 'out'), (.31, full), (.40, open_, 'in'), (.54, loud(0, -34, 25)), (.64, loud(0, -60, 42), 'out'), (.84, loud(9, -58, 41)), (1.06, loud(-10, -60, 43)), (1.18, shut, 'in'), (1.30, chew(6)), (1.42, chew(-5)), (1.60, P())], layer=roaring),
            'cast': c('cast', 1.1, [(0, P()), (.09, swallow, 'out'), (.26, fill, 'out'), (.32, fill), (.40, spit, 'in'), (.52, recoil, 'out'), (.72, drip), (1.10, P())], layer=lambda t: {'head': (1.6 * brim(t) * sin(T * 10 * t), 0, 0), 'chest': (0, 2.0 * brim(t) * sin(T * 9 * t), 0)}),
            'strike2': c('strike2', .8, [(0, P()), (.08, swallow, 'out'), (.27, tower, 'out'), (.31, tower), (.40, slam, 'in'), (.48, grind(7), 'out'), (.58, grind(-7)), (.80, P())]),
            'flinch': c('flinch', .5, [(0, P()), (.066, struck, 'out'), (.20, reel), (.50, P())]),
            'petrify': c('petrify', .9, [(0, P()), (.12, gnaw(-14, 0), 'out'), (.20, gnaw(18, .02), 'in'), (.29, gnaw(-12, 0)), (.36, gnaw(18, .02), 'in'), (.56, tear), (.84, statue)], freeze=stone, layer=strain),
            'wake': c('wake', 1.0, [(0, statue), (.10, statue), (.234, crack, 'in'), (.29, burst, 'out'), (.37, burst), (.54, land), (.64, stand), (.84, stand), (1.0, P())], layer=dry),
            'die': c('die', 1.1, [(0, P()), (.13, thrown, 'out'), (.44, sag), (.70, fall, 'in'), (.79, clap, 'out'), (1.0, dead), (1.1, dead)], floor=.70),
            'fidget': c('fidget', 3.0, [(0, P()), (.34, dig(.030)), (.44, dig(.035)), (.70, dig(-.060)), (.84, toss, 'out'), (.96, catch), (1.06, snap, 'in'), (1.30, chew(9)), (1.48, chew(-9)), (1.66, chew(9)), (1.84, chew(-9)), (2.02, chew(5)), (2.28, gulp), (2.46, gulp), (3.0, P())])}


if __name__ == '__main__':
    import detail
    detail.main(build, scale=.9, seed=9, light=.85, clean=lambda p: smoothstep(.25, .15, p[:, 2]), veins=lambda p: smoothstep(.48, .62, p[:, 2]))
