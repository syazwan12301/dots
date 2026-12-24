"""Four lords of the Brood with the brute's body: other horns, other shoulders, other cracks and a stance of their own. Seen alone and
large, in the Trials and before a match. Each has to be known by its outline, without light."""
import sys
import numpy as np
import brute, roars
from brute import J, HIDE, BONE, HEAD, Frame, FORE, smoothstep, curve


class Lord:
    """What a lord shares with the others; it is also what finish.py reads."""
    TRIANGLES, LODS = 24000, [(24000, 1_000_000), (3000, 220), (800, 80)]
    SOCKETS, FOCUS, skeleton = brute.SOCKETS, brute.FOCUS, staticmethod(brute.skeleton)
    top, comb, heat, light, seconds = 1.27, 1.0, 1.0, 1.0, 4
    pose, sway, roar, voice = {}, {}, {}, {}

    def cracks(self, s): brute.fissures(s)

    def veins(self, p): return smoothstep(.52, .72, p[:, 2]) * smoothstep(-.16, .02, p[:, 1] + .3 * np.abs(p[:, 0]))

    def clips(self, rig, arm):
        """All start from the lord's stance: idle breathes in it, cheer holds a roar out of it, roar is the whole performance. The feet never move."""
        T = np.pi * 2; feet = {'at:foot' + k: tuple(float(x) for x in brute.JOINTS['ankle' + k]) for k in ('.L', '.R')}
        names = set(self.pose) | set(self.sway) | set(self.roar) | {'chest', 'head', 'jaw', 'move:hips'}
        key = lambda *more: {**{n: tuple(sum(np.array(m.get(n, (0, 0, 0)), 'f8') for m in (self.pose, *more))) for n in names}, **feet}
        def breathe(t):
            b, c = np.sin(T * t / 2), np.sin(T * t / 2 - .8)
            return {'chest': (-1.5 * b, 0, 0), 'clavicle.L': (0, -2.2 * b, 0), 'clavicle.R': (0, 2.2 * b, 0), 'head': (1.2 * c, 0, 0), 'move:hips': (0, 0, .004 * b), 'fingers.L': (-5 * c, 0, 0), 'fingers.R': (5 * c, 0, 0)}
        shake = lambda t: {'jaw': (1.8 * np.sin(T * t * 9), 0, 0), 'head': (.7 * np.sin(T * t * 8 + 1), 0, .9 * np.sin(T * t * 7))}
        half = {n: np.multiply(v, .8) for n, v in self.roar.items()}
        idle = rig.clip(arm, 'idle', self.seconds, [(0, key()), (self.seconds * .42, key(self.sway)), (self.seconds * .62, key(self.sway))], loop=True, layer=breathe)
        return {'idle': idle, 'roar': roars.great(rig, arm, self.pose, feet, idle=rig.first(idle), **self.voice),
                'cheer': rig.clip(arm, 'cheer', 3, [(0, key(self.roar)), (1.5, key(half))], loop=True, layer=shake)}


def saw(s, end, along, r):
    """Cuts a horn flat across, `along` being the way it grew."""
    along = np.array(along, 'f8') / np.linalg.norm(along); side = np.cross(along, (0, .3, 1)); side /= np.linalg.norm(side); c = np.array(end) + along * r
    s.sweep([c - side * r * 2, c + side * r * 2], [r * 1.9, r * 1.9], r / (r * 1.9), along, k=.0015, op=1, mat=BONE, p=7, rough=.0025, freq=70, straight=True)


class Obrem(Lord):
    """The Mason: a wall that breathes. Slabs of old bone stand across its back like a rampart, and its horns are sawn flat."""
    comb, light = .45, .62

    def horns(self, s, at):
        for sd in (1, -1):
            q = [at(.055 * sd, -.030, .040), at(.130 * sd, -.030, .058), at(.215 * sd, .020, .066), at((.282 + .014 * sd) * sd, .095, .088)]
            s.horn(q, [.052, .060, .058, .054], rings=42, ring=.005, k=.012, flat=.92, up=(0, .5, 1), fibres=5, depth=.005, rough=.005, freq=40, n=36)
            s.pale.pop(); saw(s, q[-1] + (q[-2] - q[-1]) * .10, q[-1] - q[-2], .062)

    def shoulders(self, s):
        rng = np.random.default_rng(3)
        # x of the middle, depth, foot and top, half its width and thickness; no two tops on one level
        for i, (x, y, foot, top, w, t) in enumerate(((-.395, .030, .74, 1.010, .062, .040), (-.290, .085, .78, 1.150, .066, .044), (-.170, .130, .80, 1.075, .064, .046), (-.050, .155, .82, 1.185, .066, .044),
                                      (.075, .150, .82, 1.120, .068, .046), (.195, .120, .80, 1.020, .062, .044), (.305, .075, .78, 1.170, .064, .046), (.405, .020, .72, 1.085, .056, .040))):
            stuff = HIDE if i in (1, 4, 7) else BONE      # slag among the bone
            lean = rng.normal(0, .012); a = np.array((x * .90, y - .020, foot)); b = np.array((x + lean, y + .030, top)); m = (a + b) / 2 + (rng.normal(0, .006), .010, 0); out = (x * .9, 1, .10)
            s.sweep([a, m, b], [w * .96, w * 1.06, w * .90], [1.45 * t / w, 1.25 * t / w, .85 * t / w], out, k=.016, mat=stuff, p=3.4, rough=.015, freq=13, fibres=7, depth=.011, n=20)
            # the top has broken off on a slant, and something has bitten the edges since
            side = np.array((1, -.9 * x, 0)); slant = rng.uniform(-.030, .030)
            s.sweep([b - side * w * 1.6 + (0, 0, .034 + slant), b + side * w * .1 + (0, 0, .024), b + side * w * 1.6 + (0, 0, .034 - slant)], .042, 1.4, (0, 1, 0), k=.004, op=1, mat=stuff, p=4, rough=.012, freq=15)
            for h in rng.uniform(.25, .80, 2):      # split across, where the weight has worked on it
                c = a + (b - a) * h; dz = rng.normal(0, .014); f = c - (0, t * 1.15, 0)
                s.sweep([f - side * w * 1.1 - (0, 0, dz), f + side * w * .1 + (0, 0, rng.normal(0, .008)), f + side * w * 1.1 + (0, 0, dz)], [.004, .009, .003], 1.6, (0, 1, 0), k=.004, op=1, mat=stuff, rough=.005, freq=50)
            for _ in range(1):
                g = rng.choice([-1, 1]); h = rng.uniform(.45, .95); q = a + (b - a) * h + side * w * 1.06 * g
                s.sweep([q - (0, .06, 0), q + (0, .06, rng.normal(0, .02))], rng.uniform(.012, .022), k=.006, op=1, mat=stuff, rough=.009, freq=28)
        # hide and tendon have climbed up the slabs and hold them
        for x, y, z, ln in ((-.340, .035, .84, .13), (-.225, .080, .86, .17), (-.110, .115, .88, .12), (.015, .125, .90, .16), (.135, .110, .88, .11), (.250, .070, .86, .16), (.355, .025, .83, .12)):
            s.sweep([(x * .93, y - .030, z - .05), (x, y - .026, z + ln * .4), (x * 1.02 + rng.normal(0, .015), y - .004, z + ln)], [.034, .022, .003], .6, (0, -1, .2), k=.018, fibres=6, depth=.004, rough=.004, freq=44)

    def cracks(self, s):
        brute.fissures(s)
        for i, q in enumerate(([(-.345, .02, .86), (-.340, .02, .98)], [(-.230, .06, .90), (-.232, .06, 1.02)], [(-.112, .10, .93), (-.108, .11, 1.05)], [(.012, .12, .94), (.010, .12, 1.08)], [(.135, .10, .92), (.137, .10, .99)], [(.250, .06, .90), (.252, .06, 1.00)], [(.358, .01, .85), (.356, .01, 1.03)],
                               [(-.170, .20, .86), (-.165, .20, 1.00)], [(.075, .22, .88), (.078, .22, 1.04)], [(.300, .14, .84), (.303, .14, 1.02)])):
            s.crack([q[0], (np.add(*q)) / 2, q[1]], [.010, .0075, .001], .035, 1, jag=.005, seed=200 + i, sinew=False)      # fire for mortar

    pose = {'move:hips': (0, .010, -.020), 'chest': (3, 0, 0), 'neck': (2, 0, 0), 'head': (-14, 0, 0), 'jaw': (-9, 0, 0), 'upper_arm.L': (-4, -8, 0), 'upper_arm.R': (-4, 8, 0), 'forearm.L': (-8, 0, 0), 'forearm.R': (-8, 0, 0), 'fingers.L': (-24, 0, 0), 'fingers.R': (-24, 0, 0)}
    sway = {'head': (3, 0, 10), 'neck': (0, 0, 5)}
    roar = {'chest': (5, 0, 0), 'head': (-12, 0, 0), 'jaw': (27, 0, 0), 'upper_arm.L': (8, -6, 0), 'upper_arm.R': (8, 6, 0)}
    # a ram: it lowers the wall on its back, plants both fists and heaves the voice out from under it
    voice = dict(open=36, shiver=1.3,
        gather={'move:hips': (0, .015, -.030), 'chest': (6, 0, 0), 'neck': (4, 0, 0), 'head': (18, 0, 0), 'upper_arm.L': (-18, -4, 0), 'upper_arm.R': (-18, 4, 0), 'forearm.L': (-22, 0, 0), 'forearm.R': (-22, 0, 0)},
        rear={'move:hips': (0, .050, .020), 'hips': (-5, 0, 0), 'spine': (-10, 0, 0), 'chest': (-20, 0, 0), 'head': (26, 0, 0), 'clavicle.L': (0, -14, 0), 'clavicle.R': (0, 14, 0), 'upper_arm.L': (-112, -8, 62), 'upper_arm.R': (-112, 8, -62), 'forearm.L': (-30, 0, 0), 'forearm.R': (-30, 0, 0), 'fingers.L': (-70, 0, 0), 'fingers.R': (-70, 0, 0)},
        cry={'move:hips': (0, -.040, -.070), 'hips': (6, 0, 0), 'spine': (4, 0, 0), 'chest': (6, 0, 0), 'neck': (-16, 0, 0), 'head': (-24, 0, 0), 'clavicle.L': (0, -6, 0), 'clavicle.R': (0, 6, 0), 'upper_arm.L': (-30, -26, 0), 'upper_arm.R': (-30, 26, 0), 'forearm.L': (-14, 0, 0), 'forearm.R': (-14, 0, 0), 'fingers.L': (-60, 0, 0), 'fingers.R': (-60, 0, 0)},
        turn={'move:hips': (0, -.010, -.010), 'chest': (3, 0, 0), 'neck': (0, 0, -5), 'head': (4, 0, -12)},
        spent={'move:hips': (0, 0, -.025), 'chest': (5, 0, 0), 'head': (12, 0, 0), 'upper_arm.L': (-18, -4, 0), 'upper_arm.R': (-18, 4, 0), 'forearm.L': (-20, 0, 0), 'forearm.R': (-20, 0, 0)})


class Maurn(Lord):
    """The Unburdened: it has torn off everything it could, horns first. Bent double, nearly cold, trailing its own hide."""
    comb, heat, light = .30, .55, .85

    def horns(self, s, at):
        for sd, ln in ((1, .030), (-1, .012)):
            q = [at(.058 * sd, -.030, .042), at((.088 + ln * .5) * sd, -.040, .058), at((.105 + ln) * sd, -.040, .070 + ln * .4)]
            s.horn(q, [.044, .040, .036], rings=48, ring=.004, k=.012, flat=.85, up=(0, .5, 1), rough=.006, freq=50); s.pale.pop()
            e = q[-1]; s.sweep([e + (.030 * sd, .03, .034), e + (.004 * sd, 0, .012), e + (.034 * sd, -.03, -.022)], [.026, .022, .026], k=.002, op=1, mat=BONE, rough=.014, freq=60)

    def shoulders(self, s):
        s.sweep([(-.10, .130, .885), (.005, .165, .925), (.11, .125, .880)], [.085, .112, .080], .9, (0, .3, 1), k=.05, fibres=9, depth=.005)      # the hump is the highest thing on it
        for sd in (1, -1): s.muscle([(.06 * sd, .10, .96), (.17 * sd, .06, .93), (.29 * sd, .02, .85)], [.02, .046, .02], .6, (0, .3, 1), mirror=False)
        # strips of hide, torn and left hanging
        rng = np.random.default_rng(8)
        for k, sd in (('.L', 1), ('.R', -1)):
            l = Frame(J['elbow' + k], J['wrist' + k], sd, (0, -1, .6), FORE[sd])
            for t in (-.02, .34, .72):
                a = l(t, .050, -.012); ln = rng.uniform(.17, .30); d = np.array(((.22 + .08 * rng.normal()) * sd, .14 + .05 * rng.normal(), -1)); w = rng.uniform(.036, .050)
                s.sweep([a, a + d * ln * .4 + (0, .012, 0), a + d * ln * .75, a + d * ln], [w * 1.1, w, w * .80, w * .25], [.40, .22, .20, .35], (sd, .3, 0), k=.007, fibres=8, depth=.004, rough=.010, freq=30)
        for x, y, z, ln in ((-.23, -.08, .78, .24), (.19, -.11, .77, .18), (.24, .09, .74, .28), (-.17, .13, .70, .26), (.02, .17, .62, .22), (-.33, .02, .80, .26), (.34, .01, .78, .30)):
            q = s.snap((x, y, z))[0][0]; w = rng.uniform(.034, .050)
            s.sweep([q + (0, 0, .02), q + (x * .17, y * .32, -ln * .30), q + (x * .24, y * .50, -ln * .70), q + (x * .20 + rng.normal(0, .02), y * .46, -ln)], [w * 1.2, w, w * .82, w * .22], [.45, .22, .20, .35], (x, y, 0), k=.007, fibres=8, depth=.004, rough=.010, freq=30)

    def cracks(self, s):
        s.crack([(.012, -.16, .735), (.070, -.16, .765), (.135, -.13, .775)], [.0090, .006, .0008], .03, 1, seed=31)
        s.crack([(-.040, .22, .80), (-.02, .20, .93), (.03, .11, 1.00), (.02, .02, .98)], [.001, .0095, .0080, .001], .035, 2, seed=241)      # one long split down the hump
        u = Frame(J['elbow.L'], J['wrist.L'], 1, (0, -1, .6), FORE[1]); s.crack([u(.15, .0, .06), u(.55, .0, .06)], [.007, .001], .03, 1, seed=242)

    def veins(self, p): return np.zeros(len(p))

    pose = {'move:hips': (0, .045, -.035), 'spine': (10, 0, 0), 'chest': (24, 0, 4), 'neck': (2, 0, 0), 'head': (-20, 0, -6), 'jaw': (6, 0, 0), 'upper_arm.L': (-32, 0, 0), 'upper_arm.R': (-26, 0, 0), 'forearm.L': (-22, 0, 0), 'forearm.R': (-32, 0, 0)}
    sway = {'chest': (-2, 0, -7), 'head': (-10, 4, 14), 'neck': (-4, 0, 4)}
    roar = {'chest': (-10, 0, 0), 'neck': (-8, 0, 0), 'head': (-14, 0, 0), 'jaw': (15, 0, 0), 'upper_arm.L': (8, 0, 0), 'upper_arm.R': (8, 0, 0)}
    # a howl more than a roar: it straightens for the first time, tears its arms wide and gives its throat to the sky
    voice = dict(open=30, shiver=1.6, lasts=1.2,
        gather={'move:hips': (0, .010, -.020), 'spine': (4, 0, 0), 'chest': (6, 0, 4), 'neck': (6, 0, 0), 'head': (18, 0, 10), 'upper_arm.L': (-8, 10, 0), 'upper_arm.R': (-8, -10, 0), 'forearm.L': (-26, 0, 0), 'forearm.R': (-26, 0, 0), 'fingers.L': (-30, 0, 0), 'fingers.R': (-30, 0, 0)},
        rear={'move:hips': (0, -.010, .020), 'spine': (-10, 0, 0), 'chest': (-20, 0, -4), 'neck': (4, 0, 0), 'head': (30, 0, 6), 'clavicle.L': (0, -6, 0), 'clavicle.R': (0, 6, 0), 'upper_arm.L': (26, 6, 0), 'upper_arm.R': (26, -6, 0), 'forearm.L': (-34, 0, 0), 'forearm.R': (-34, 0, 0), 'fingers.L': (-60, 0, 0), 'fingers.R': (-60, 0, 0)},
        cry={'move:hips': (0, -.030, .040), 'hips': (-6, 0, 0), 'spine': (-20, 0, 0), 'chest': (-34, 0, 0), 'neck': (-20, 0, 0), 'head': (-22, 0, 4), 'clavicle.L': (0, -14, 0), 'clavicle.R': (0, 14, 0), 'upper_arm.L': (44, -46, 0), 'upper_arm.R': (44, 46, 0), 'forearm.L': (10, 0, 0), 'forearm.R': (10, 0, 0), 'fingers.L': (30, 0, 0), 'fingers.R': (30, 0, 0)},
        turn={'move:hips': (-.012, 0, -.020), 'chest': (6, 0, -8), 'neck': (0, 4, 0), 'head': (6, 8, -10), 'upper_arm.L': (-6, 10, 0), 'upper_arm.R': (4, -4, 0)},
        spent={'move:hips': (0, .010, -.030), 'spine': (4, 0, 0), 'chest': (8, 0, 0), 'neck': (10, 0, 0), 'head': (26, 0, 0), 'upper_arm.L': (-8, 0, 0), 'upper_arm.R': (-8, 0, 0), 'forearm.L': (-24, 0, 0), 'forearm.R': (-24, 0, 0)})


class Veshrin(Lord):
    """Of the Quarter Turn: nothing on it stands straight. Both horns are wound the same way, and it looks back over its shoulder."""
    top, comb = 1.50, .55

    def horns(self, s, at):
        # both leave the skull on their own side and end on its left; they coil once on the way
        for q, r, turn in (([(.060, -.030, .045), (.135, -.050, .058), (.225, -.045, .075), (.305, -.020, .135), (.345, .015, .225), (.345, .025, .320)], [.046, .045, .040, .032, .021, .0012], .020),
                           ([(-.060, -.030, .045), (-.120, -.055, .085), (-.145, -.060, .165), (-.095, -.050, .250), (.005, -.035, .315), (.115, -.015, .370), (.215, .010, .440)], [.048, .048, .044, .038, .030, .020, .0012], .026)):
            p = curve(np.array(q), 40); t = np.linspace(0, 1, 40); d = np.gradient(p, axis=0); d /= np.linalg.norm(d, axis=1, keepdims=True)
            a = np.cross(d, (0, 1, .2)); a /= np.linalg.norm(a, axis=1, keepdims=True); b = np.cross(d, a); w = turn * smoothstep(.12, .45, t) * (1 - .5 * t); g = t * np.pi * 3.4
            p = p + a * (np.cos(g) * w)[:, None] + b * (np.sin(g) * w)[:, None]
            s.horn([at(*x) for x in p], r, rings=46, ring=.005, k=.010, flat=.74, up=(0, .5, 1), twist=2.6, fibres=5, depth=.007, rough=.004, freq=40, n=80)

    def shoulders(self, s):
        # tall blades on the right shoulder only, all raked the way the horns go
        for x, y, z, ln, r in ((-.315, .010, .830, .150, .030), (-.270, .045, .885, .230, .036), (-.205, .075, .915, .280, .038), (-.130, .110, .930, .210, .032)):
            q, n = (a[0] for a in s.snap((x, y, z))); d = np.array((.10, .25, 1.0))
            s.horn([q - d * .03, q + d * ln * .35 + (-.045, 0, 0), q + d * ln * .72 + (-.020, .01, 0), q + d * ln + (.060, .02, 0)], [r * 1.15, r, r * .62, .001], rings=55, ring=.003, k=.012, flat=.55, up=(0, 1, 0), fibres=4, depth=.004, rough=.004, freq=46)
        s.plate([(.180, .020, .92), (.250, .020, .90), (.312, .0, .845)], [.032, .052, .046, .030, .004], [.012, .017, .014, .010, .003], [.004, .008, .012, .016, .018], mat=HIDE)

    pose = {'hips': (0, 0, 12), 'spine': (0, 0, 10), 'chest': (2, 4, 16), 'neck': (0, 0, -16), 'head': (-12, -10, -26), 'jaw': (3, 0, 0), 'upper_arm.L': (10, -4, 0), 'upper_arm.R': (-16, 6, 0), 'forearm.R': (-18, 0, 0), 'fingers.R': (-20, 0, 0)}
    sway = {'chest': (0, 0, 5), 'neck': (0, 0, -6), 'head': (2, 6, -8)}
    roar = {'chest': (4, 0, -8), 'head': (-14, 6, 8), 'jaw': (16, 0, 0), 'upper_arm.L': (10, -6, 0), 'forearm.L': (-24, 0, 0)}
    # wound up like a spring: it turns away further still, then the whole body unwinds and the voice sweeps round with it
    voice = dict(open=34, shiver=.9, late=1.4,
        gather={'move:hips': (.008, .010, -.020), 'spine': (0, 0, 8), 'chest': (4, 0, 12), 'neck': (0, 0, 10), 'head': (12, 0, 14), 'upper_arm.L': (-8, 0, 0), 'upper_arm.R': (-8, 0, 0), 'forearm.L': (-20, 0, 0), 'forearm.R': (-20, 0, 0)},
        rear={'move:hips': (.015, .040, .015), 'hips': (-4, 0, 6), 'spine': (-8, 0, 14), 'chest': (-18, 6, 22), 'neck': (0, 0, 10), 'head': (16, 0, 12), 'clavicle.R': (0, 14, 0), 'upper_arm.R': (-50, 30, 0), 'forearm.R': (-50, 0, 0), 'upper_arm.L': (30, -20, 0), 'forearm.L': (-40, 0, 0), 'fingers.L': (-40, 0, 0), 'fingers.R': (-40, 0, 0)},
        cry={'move:hips': (-.010, -.045, -.045), 'hips': (4, 0, -14), 'spine': (4, 0, -18), 'chest': (6, -6, -32), 'neck': (-16, 0, -4), 'head': (-20, 14, 4), 'clavicle.R': (0, 8, 0), 'upper_arm.R': (44, 40, 0), 'forearm.R': (-14, 0, 0), 'upper_arm.L': (-40, -40, 0), 'forearm.L': (-24, 0, 0), 'fingers.L': (24, 0, 0), 'fingers.R': (24, 0, 0)},
        turn={'move:hips': (-.010, 0, -.010), 'spine': (0, 0, -4), 'chest': (0, -4, -10), 'neck': (0, 0, -6), 'head': (4, 10, -14)},
        spent={'move:hips': (0, .005, -.025), 'chest': (6, 0, -6), 'neck': (4, 0, 4), 'head': (14, 0, 6), 'upper_arm.L': (-14, -4, 0), 'upper_arm.R': (-14, 4, 0), 'forearm.L': (-22, 0, 0), 'forearm.R': (-22, 0, 0)})


class Ulvenne(Lord):
    """The Remaining, the last of the nine: whole horns, and thorns grown round the skull and down the back like a crown."""
    top, comb = 1.56, 1.6

    def horns(self, s, at):
        brute.horns(s, at, whole=True)
        for a, ln, r, stub in ((-78, .200, .022, 0), (-54, .330, .027, 0), (-31, .240, .024, 1), (-10, .430, .030, 0), (13, .350, .027, 0), (35, .400, .028, 0), (58, .220, .023, 1), (80, .260, .022, 0)):
            x, z = np.sin(np.radians(a)), np.cos(np.radians(a)); b = at(x * .075, -.075, .020 + z * .055); d = np.array((x, .20, z))
            s.horn([b - d * .02, b + d * ln * .45 + (0, .012, 0), b + d * ln], [r * 1.2, r * .82, r * .55 if stub else .0010], rings=60, ring=.0025, k=.009, flat=.8, up=(0, 1, 0), fibres=4, depth=.003, rough=.004, freq=50)

    def shoulders(self, s):
        for sd in (1, -1):      # thorns down both shoulders, longest at the neck
            for i, (x, y, z, ln) in enumerate(((.160, .060, .920, .270), (.245, .045, .895, .210), (.312, .028, .835, .150))):
                ln *= 1 + .16 * sd * (-1) ** i; q, n = (a[0] for a in s.snap((x * sd, y, z))); d = np.array(((.35 + i * .22) * sd, .30, 1.0)); d /= np.linalg.norm(d); r = .017 + ln * .06
                s.horn([q - d * .03, q + d * ln * .5 + (0, .012, 0), q + d * ln + (.02 * sd, -.004, .01)], [r * 1.2, r * .8, .001], rings=60, ring=.0025, k=.010, flat=.85, fibres=4, depth=.003, rough=.004, freq=50)

    pose = {'move:hips': (0, -.010, .006), 'spine': (-3, 0, 0), 'chest': (-7, 0, 0), 'neck': (-2, 0, 0), 'head': (0, 0, 0), 'jaw': (-2, 0, 0), 'upper_arm.L': (6, -14, 0), 'upper_arm.R': (6, 14, 0), 'forearm.L': (-16, 0, 0), 'forearm.R': (-16, 0, 0), 'fingers.L': (14, 0, 0), 'fingers.R': (14, 0, 0)}
    sway = {'head': (6, 3, -7), 'neck': (2, 0, -3), 'chest': (1, 0, -2)}
    roar = {'chest': (-4, 0, 0), 'head': (-18, 0, 0), 'jaw': (18, 0, 0), 'upper_arm.L': (4, -12, 0), 'upper_arm.R': (4, 12, 0)}
    # the last of the nine doesn't hurry: it opens its arms, rises to its whole height, and leans down over you with its voice
    voice = dict(open=36, shiver=1.0, lasts=1.25, late=1.2,
        gather={'move:hips': (0, .010, -.025), 'chest': (6, 0, 0), 'neck': (4, 0, 0), 'head': (14, 0, 0), 'upper_arm.L': (-8, 8, 0), 'upper_arm.R': (-8, -8, 0), 'forearm.L': (-22, 0, 0), 'forearm.R': (-22, 0, 0), 'fingers.L': (-40, 0, 0), 'fingers.R': (-40, 0, 0)},
        rear={'move:hips': (0, .060, .050), 'hips': (-8, 0, 0), 'spine': (-16, 0, 0), 'chest': (-26, 0, 0), 'neck': (-2, 0, 0), 'head': (20, 0, 0), 'clavicle.L': (0, -18, 0), 'clavicle.R': (0, 18, 0), 'upper_arm.L': (-20, -78, 0), 'upper_arm.R': (-20, 78, 0), 'forearm.L': (-50, 0, 0), 'forearm.R': (-50, 0, 0), 'fingers.L': (10, 0, 0), 'fingers.R': (10, 0, 0)},
        cry={'move:hips': (0, -.050, -.030), 'hips': (6, 0, 0), 'spine': (8, 0, 0), 'chest': (10, 0, 0), 'neck': (-14, 0, 0), 'head': (-26, 0, 0), 'clavicle.L': (0, -14, 0), 'clavicle.R': (0, 14, 0), 'upper_arm.L': (20, -66, 0), 'upper_arm.R': (20, 66, 0), 'forearm.L': (-40, 0, 0), 'forearm.R': (-40, 0, 0), 'fingers.L': (34, 0, 0), 'fingers.R': (34, 0, 0)},
        turn={'move:hips': (0, -.015, -.015), 'spine': (3, 0, 0), 'chest': (5, 0, -4), 'neck': (3, 0, 0), 'head': (6, -4, 6), 'upper_arm.L': (4, 12, 0), 'upper_arm.R': (4, -12, 0)},
        spent={'move:hips': (0, 0, -.020), 'chest': (5, 0, 0), 'neck': (4, 0, 0), 'head': (12, 0, 0), 'upper_arm.L': (-10, 0, 0), 'upper_arm.R': (-10, 0, 0), 'forearm.L': (-20, 0, 0), 'forearm.R': (-20, 0, 0)})


NAMED = {'lord-' + c.__name__.lower(): c() for c in (Obrem, Maurn, Veshrin, Ulvenne)}


if __name__ == '__main__':
    import detail
    lord = NAMED[sys.argv.pop(1)]
    detail.main(lambda vox: brute.build(vox, lord=lord), scale=.85, warmth=lord.heat, light=lord.light, clean=lambda p: smoothstep(-.02, .05, -p[:, 1]) * smoothstep(.30, .45, p[:, 2]) * (np.abs(p[:, 0]) < .2), veins=lord.veins)
