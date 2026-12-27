"""The giant: the brute, whole-horned and with its jaws shut. It stands in the title scene, lies under the ice of the Black Lake and climbs onto the
Last Hill. `finish.py` makes its first level of detail, `relod.py` the others and its eyelids."""
import numpy as np
import brute, roars
from brute import SOCKETS, FOCUS, JOINTS, smoothstep

TRIANGLES, LODS, SIZE = 40000, [(40400, 1_000_000), (12000, 1200), (3000, 220)], 2048
ADDED = ('lid.L', 'lid.R')
# The left eye: its middle, the way its slit runs, and how far round the lid is tucked behind the brow while it is open.
EYE, SLIT, OPEN = np.array((.0480, -.2690, .7570)), np.array((.633, .703, .323)), 122
QUIET = np.array((.1465, .1738))        # a patch of plain hide in the textures, v from below


def lid_frame():
    a = SLIT / np.linalg.norm(SLIT); f = np.array((0, -1.0, 0)); f -= a * f.dot(a); f /= np.linalg.norm(f)
    u = np.cross(f, a); return a, f, u * np.sign(u[2])


def lid_turn(degrees):
    """About the slit; more than 0 shuts it."""
    from mathutils import Matrix, Vector
    a, f, u = lid_frame(); way = np.sign(np.cross(a, u).dot(f)); return Matrix.Rotation(np.radians(degrees) * way, 3, Vector(a))


def parts(level):
    """The lids: a shell round each eye, made open."""
    along, round_ = ((10, 8), (6, 4), (4, 2))[level]; a, f, u = lid_frame(); s, t = np.meshgrid(np.linspace(-1, 1, along + 1), np.radians(np.linspace(-95, 95, round_ + 1)), indexing='ij')
    r = .0135 * (1 - .45 * np.abs(s) ** 2.5)[..., None]
    shut = s[..., None] * .037 * a + r * (np.cos(t)[..., None] * f + np.sin(t)[..., None] * u); p = (shut.reshape(-1, 3) @ np.array(lid_turn(-OPEN)).T) + EYE
    i = np.arange((along + 1) * (round_ + 1)).reshape(along + 1, round_ + 1); q = np.stack([i[:-1, :-1], i[1:, :-1], i[1:, 1:], i[:-1, 1:]], -1).reshape(-1, 4)
    tri = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]); n = np.cross(p[tri[0, 1]] - p[tri[0, 0]], p[tri[0, 2]] - p[tri[0, 0]])
    if n.dot(p[tri[0]].mean(0) - EYE) < 0: tri = tri[:, ::-1]
    uv = QUIET + np.stack([s, t / 1.66], -1).reshape(-1, 2) * (.016, .008)
    return [(p, tri, 'lid.L', uv), (p * (-1, 1, 1), tri[:, ::-1], 'lid.R', uv)]


def skeleton(rig):
    return brute.skeleton(rig, {'lid.L': ('head', tuple(EYE), tuple(EYE + .02 * lid_frame()[1]))})


def lids(shut):
    """A layer: `shut(t)` from 0, wide open, to 1."""
    def pose(t):
        k = shut(t); e = np.degrees(lid_turn(OPEN * min(max(k, -.1), 1)).to_euler('XYZ')); return {'lid.L': e, 'lid.R': e * (1, -1, -1)}
    return pose


def blink(*times, shut=.10):
    """It shuts its eyes for a moment, faster than it opens them."""
    return lambda t: max([0] + [smoothstep(-.10, 0, t - b) * (1 - smoothstep(shut, shut + .22, t - b)) for b in times])


def limbs(**tracks):
    """A layer that puts wrists and ankles where they should be: L, R the wrists, l, r the ankles. [(seconds, place, how high it is lifted on the way)]"""
    names = {'L': 'hand.L', 'R': 'hand.R', 'l': 'foot.L', 'r': 'foot.R'}; joint = {'hand': 'wrist', 'foot': 'ankle'}
    def pose(t):
        out = {}
        for k, keys in tracks.items():
            b = names[k]; i = max([0] + [j for j, q in enumerate(keys) if q[0] <= t]); p = np.array(keys[i][1], 'f8')
            if i + 1 < len(keys):
                n = keys[i + 1]; u = (t - keys[i][0]) / (n[0] - keys[i][0]); w = u * u * (3 - 2 * u); p = p + (np.array(n[1]) - p) * w; p[2] += (n[2] if len(n) > 2 else 0) * 4 * u * (1 - u)
            out['at:' + b] = p - JOINTS[joint[b[:4]] + b[4:]]
        return out
    return pose


def both(x, y=0, z=0):
    """The same for the left and the right: y above 0 is outwards on an arm that hangs, z turns it inwards."""
    return {'.L': (x, -y, -z), '.R': (x, y, z)}


def P(**a):
    """A pose: `move` for the hips, `body` for the whole figure's place, `lie` for how it is turned; upper_arm=both(…) for two at once."""
    o = {}
    for k, v in a.items():
        if isinstance(v, dict): o.update({k + s: q for s, q in v.items()})
        else: o[{'move': 'move:hips', 'body': 'move:root', 'lie': 'root'}.get(k, k.replace('__', '.'))] = v
    return o


def clips(rig, arm):
    """Slow: something this large takes its time to breathe."""
    T = np.pi * 2
    names = ('spine', 'chest', 'neck', 'head', 'jaw', 'move:hips')
    P = lambda **a: {**{n: (0, 0, 0) for n in names}, **a}
    # bent over whoever stands before it, so that both eyes look down past the muzzle; the arms hang straight all the same
    def breathe(t):
        b, c = np.sin(T * t / 4), np.sin(T * t / 4 - .8)
        return {'spine': (8, 0, 0), 'chest': (12 - 1.6 * b, 0, 0), 'clavicle.L': (0, -2.4 * b, 0), 'clavicle.R': (0, 2.4 * b, 0), 'neck': (2, 0, 0), 'head': (-2 + 1.2 * c, 0, 0), 'jaw': (14, 0, 0), 'move:hips': (0, 0, .004 * b),
                'upper_arm.L': (-18 + 1.6 * c, 0, 0), 'upper_arm.R': (-18 - 1.4 * c, 0, 0), 'fingers.L': (-5 * c, 0, 0), 'fingers.R': (5 * c, 0, 0)}
    idle = rig.clip(arm, 'idle', 4, [(0, P()), (1.6, P(head=(3, 0, 6), neck=(1, 0, 3), jaw=(2, 0, 0))), (2.6, P(head=(4, 0, 5), neck=(1, 0, 3), jaw=(3, 0, 0)))], loop=True, layer=rig.layers(breathe, lids(blink(2.05))))
    # It rears to its whole height, then throws its voice down on whoever stands before it.
    stance = {n: v for n, v in breathe(0).items() if n[-2:] not in ('.L', '.R') or n.startswith('upper_arm')}
    feet = {'at:foot' + k: tuple(float(x) for x in brute.JOINTS['ankle' + k]) for k in ('.L', '.R')}
    roar = roars.great(rig, arm, stance, feet, idle=rig.first(idle), open=30, shiver=1.0,
        gather={'move:hips': (0, .020, -.045), 'spine': (4, 0, 0), 'chest': (7, 0, 0), 'neck': (4, 0, 0), 'head': (12, 0, -5), 'jaw': (-4, 0, 0), 'upper_arm.L': (-20, -8, 0), 'upper_arm.R': (-20, 8, 0), 'forearm.L': (-26, 0, 0), 'forearm.R': (-26, 0, 0), 'fingers.L': (-30, 0, 0), 'fingers.R': (-30, 0, 0)},
        rear={'move:hips': (0, .075, .035), 'hips': (-10, 0, 0), 'spine': (-18, 0, 0), 'chest': (-32, 0, 0), 'neck': (-4, 0, 0), 'head': (22, 0, 0), 'clavicle.L': (0, -14, 0), 'clavicle.R': (0, 14, 0), 'upper_arm.L': (6, -40, 0), 'upper_arm.R': (6, 40, 0), 'forearm.L': (-74, 0, 0), 'forearm.R': (-74, 0, 0), 'fingers.L': (-50, 0, 0), 'fingers.R': (-50, 0, 0)},
        cry={'move:hips': (0, -.060, -.055), 'hips': (5, 0, 0), 'spine': (4, 0, 0), 'chest': (2, 0, 0), 'neck': (-24, 0, 0), 'head': (-34, 0, 0), 'clavicle.L': (0, -10, 0), 'clavicle.R': (0, 10, 0), 'upper_arm.L': (30, -52, 0), 'upper_arm.R': (30, 52, 0), 'forearm.L': (-44, 0, 0), 'forearm.R': (-44, 0, 0), 'fingers.L': (26, 0, 0), 'fingers.R': (26, 0, 0)},
        turn={'move:hips': (.014, -.014, -.014), 'spine': (2, 0, 2), 'chest': (4, 0, 6), 'neck': (2, 0, 4), 'head': (4, 5, 10), 'upper_arm.L': (6, 8, 0), 'upper_arm.R': (10, -4, 0)},
        spent={'move:hips': (0, 0, -.030), 'spine': (4, 0, 0), 'chest': (6, 0, 0), 'neck': (6, 0, 0), 'head': (8, 0, 4), 'jaw': (3, 0, 0), 'upper_arm.L': (-22, -4, 0), 'upper_arm.R': (-22, 4, 0), 'forearm.L': (-24, 0, 0), 'forearm.R': (-24, 0, 0), 'fingers.L': (-20, 0, 0), 'fingers.R': (-20, 0, 0)})
    return {'idle': idle, 'roar': roar, **under_ice(rig, arm), **on_the_hill(rig, arm)}


# ---------------------------------------------------------------- under the ice
# It lies on its back, its head to the far side. The ice is at height 0 and nothing of it comes through, but for the horns and
# one arm at the end of `iceBreak`. The face is bent towards the player, who looks down from beyond its feet.
LYING = dict(lie=(-90, 0, 0), body=(0, -.56, -.530))


def under_ice(rig, arm):
    T = np.pi * 2; sin = np.sin
    calm = dict(**LYING, hips=(-4, 0, 0), spine=(-3, 0, 2), chest=(-4, 0, 3), clavicle=both(0, 0, 20), hand=both(0), fingers=both(0), jaw=(0, 0, 0), **{'foot': {'.L': (-48, 0, 8), '.R': (-60, 0, -14)}})
    asleep = P(**calm, neck=(16, 0, 5), head=(17, 11, 10)); asleep.update({'hand.L': (-88, 0, 0), 'fingers.L': (4, 0, 0), 'hand.R': (-30, 0, 0), 'fingers.R': (-30, 0, 0)})
    awake = P(**calm, neck=(13, 0, 0), head=(17, 0, 0)); awake.update({'hand.L': (-88, 0, 0), 'fingers.L': (0, 0, 0), 'hand.R': (-104, 0, 0), 'fingers.R': (-6, 0, 0)})
    # where the wrists and ankles are
    LEFT, RIGHT, LOW, l, r = (.395, .205, -.095), (-.410, .160, -.095), (-.450, .000, -.300), (.205, -.545, -.470), (-.235, -.500, -.420)

    def breath(every, depth):
        """Ribs and belly fill, the whole weight rises a little and sinks again, and what floats comes after."""
        def pose(t):
            a, b, c = (sin(T * t / every - x) for x in (0, .5, 1.1))
            return {'chest': (-2.6 * depth * a, 0, 0), 'spine': (-1.4 * depth * a, 0, 0), 'clavicle.L': (0, -3 * depth * b, 0), 'clavicle.R': (0, 3 * depth * b, 0), 'move:root': (0, 0, .010 * depth * a),
                    'head': (1.4 * depth * c, 0, 0), 'neck': (.8 * depth * b, 0, 0), 'fingers.L': (4 * depth * c, 0, 0), 'fingers.R': (7 * depth * c, 0, 0), 'at:hand.R': (0, .006 * depth * c, .010 * depth * b), 'at:foot.L': (0, .005 * b, .006 * c), 'at:foot.R': (0, .004 * c, .006 * a)}
        return pose
    hold = lambda t: 1.0
    still = limbs(L=[(0, LEFT)], R=[(0, LOW)], l=[(0, l)], r=[(0, r)])
    # asleep: one breath in eight seconds; the head rolls a little with the water
    sleep = rig.clip(arm, 'iceSleep', 8, [(0, asleep), (4.2, {**asleep, 'head': (18, 14, 13), 'neck': (16, 0, 6)})], loop=True, layer=rig.layers(breath(8, 1), still, lids(hold)))

    # awake: it looks along the ring, first one way, then the other; the claws scrape, and it blinks once
    look = lambda z, y, x=17: {**awake, 'neck': (13, 0, z * .4), 'head': (x, y, z)}
    scrape = lambda t: {'fingers.L': (-16 * rig.swell(t, .9, 1.2, .3, .4), 0, 0), 'fingers.R': (-18 * rig.swell(t, 3.6, 3.9, .3, .5), 0, 0)}
    watch = rig.clip(arm, 'iceWatch', 6, [(0, awake), (.8, look(-13, -8)), (2.0, look(-15, -9, 15)), (2.7, look(12, 8)), (4.4, look(15, 9, 15)), (5.2, look(2, 1))], loop=True,
                     layer=rig.layers(breath(3, .9), limbs(L=[(0, LEFT)], R=[(0, RIGHT)], l=[(0, l)], r=[(0, r)]), scrape, lids(blink(2.35))), delay={'head': .05})

    # match point: a shiver, the eyes open, only then does the head turn to whoever is up there, and the other hand comes to the ice
    opens = lambda t: 1 - .30 * smoothstep(.50, .62, t) + .16 * smoothstep(.70, .86, t) - .86 * smoothstep(1.05, 1.30, t)
    wake = rig.clip(arm, 'iceWake', 3.2, [(0, asleep), (.50, asleep), (1.30, {**asleep, 'head': (16, 11, 9)}), (2.15, {**awake, 'head': (20, -3, -4)}, 'heavy'), (2.6, awake), (3.2, awake)],
                    layer=rig.layers(breath(8, 1), limbs(L=[(0, LEFT)], R=[(0, LOW), (1.55, LOW), (2.40, RIGHT)], l=[(0, l)], r=[(0, r)]), lids(opens), rig.tremble(.30, .75, 1.2, ('head', 'chest', 'fingers.L', 'fingers.R'), hertz=6)),
                    delay={'neck': .04, 'head': .08}, begin=rig.first(sleep), end=rig.first(watch), blend=.3)
    # the Brood wins: it sinks away, comes up with both fists and its brow, falls back, and the second time an arm goes through
    away = P(lie=(-86, 0, 0), body=(0, -.56, -.66), hips=(6, 0, 0), spine=(10, 0, 0), chest=(14, 0, 0), neck=(10, 0, 0), head=(14, 0, 0), jaw=(-6, 0, 0), hand=both(-10), fingers=both(-70), foot=both(-50, 0, 8))
    hit = P(lie=(-90, 0, 0), body=(0, -.56, -.515), hips=(-8, 0, 0), spine=(-6, 0, 0), chest=(-8, 0, 0), clavicle=both(0, 0, 24), neck=(17, 0, 0), head=(25, 0, 0), jaw=(20, 0, 0), hand=both(-6), fingers=both(-78), foot=both(-70, 0, 10))
    fall = P(lie=(-88, 0, 0), body=(0, -.56, -.58), hips=(2, 0, 0), spine=(4, 0, 0), chest=(6, 0, 0), neck=(10, 0, 0), head=(16, 0, 6), jaw=(6, 0, 0), hand=both(-10), fingers=both(-70), foot=both(-50, 0, 8))
    coil = P(lie=(-86, 8, 0), body=(.03, -.56, -.68), hips=(6, 0, 6), spine=(10, 0, 8), chest=(14, 0, 14), neck=(8, 0, -6), head=(10, 0, -10), jaw=(-4, 0, 0), hand=both(-10), fingers=both(-74), foot=both(-50, 0, 8))
    through = P(lie=(-90, -7, 0), body=(-.02, -.55, -.330), hips=(-8, 0, -4), spine=(-6, 0, -5), chest=(-10, 0, -8), clavicle__R=(0, 6, 26), neck=(18, 0, 6), head=(22, 0, 9), jaw=(30, 0, 0), hand=both(-50), fingers=both(16), foot=both(-70, 0, 10))
    grip = {**through, 'hand.R': (-88, 0, 0), 'fingers.R': (-34, 0, 0), 'move:root': (-.02, -.55, -.335), 'jaw': (26, 0, 0)}
    FIST_L, FIST_R, HOLE = (.270, .290, -.115), (-.270, .280, -.115), (-.310, .190, .100)
    arms = limbs(L=[(0, LEFT), (.10, LEFT), (.55, (.36, .10, -.42)), (.68, (.36, .10, -.42)), (.80, FIST_L), (.95, FIST_L), (1.25, (.38, .16, -.34)), (1.62, (.40, .205, -.085)), (2.8, (.40, .205, -.085))],
                 R=[(0, RIGHT), (.12, RIGHT), (.55, (-.36, .08, -.42)), (.68, (-.36, .08, -.42)), (.80, FIST_R), (.95, FIST_R), (1.35, (-.38, .00, -.52)), (1.48, (-.38, .00, -.52)), (1.60, HOLE), (1.85, HOLE), (2.10, (-.325, .155, .070)), (2.8, (-.325, .155, .070))],
                 l=[(0, l), (.60, (.22, -.50, -.55)), (.80, (.20, -.60, -.42)), (1.4, (.22, -.50, -.56)), (1.60, (.20, -.60, -.42))], r=[(0, r), (.60, (-.24, -.47, -.53)), (.80, (-.22, -.58, -.40)), (1.4, (-.24, -.47, -.55)), (1.60, (-.22, -.58, -.40))])
    breaks = rig.clip(arm, 'iceBreak', 2.8, [(0, awake), (.55, away), (.68, away), (.80, hit, 'whip'), (.92, {**hit, 'jaw': (26, 0, 0)}), (1.18, fall), (1.40, coil), (1.48, coil), (1.60, through, 'whip'), (1.85, through), (2.10, grip), (2.8, grip)],
                      layer=rig.layers(arms, lids(lambda t: .35 * rig.swell(t, .60, .92, .2, .3)), rig.tremble(1.62, 2.45, 1.6, ('head', 'chest', 'fingers.L', 'fingers.R', 'jaw'), hertz=7, fall=.35), rig.tremble(.5, .7, 1.0, ('chest', 'head'), hertz=8)),
                      begin=rig.first(watch), blend=.25)
    return {'iceSleep': sleep, 'iceWake': wake, 'iceWatch': watch, 'iceBreak': breaks}


def on_the_hill(rig, arm):
    """It fills 3 x 3 squares, crouched on its knuckles so that its face, horns and back all show from above. Nothing reaches past 0.52 from the middle but
    in `hillRoar`, so it is drawn 2.85 times as large as it is made. `climb` comes over the far edge, EDGE behind the middle."""
    T = np.pi * 2; sin = np.sin
    EDGE = 1.55
    # both knuckles and both feet are on the ground
    FL, FR, l, r = (.335, -.205, .098), (-.330, -.225, .104), (.235, .110, .071), (-.235, .200, .075)
    G = dict(l=[(0, l)], r=[(0, r)]); stand = limbs(L=[(0, FL)], R=[(0, FR)], **G)
    # hands turn with the ground they lie on, like feet, not with the arm: -60 is flat, -150 a palm held up
    ground = ('foot.L', 'foot.R', 'hand.L', 'hand.R')
    crouch = P(move=(0, .055, -.075), hips=(16, 0, 0), spine=(10, 0, 0), chest=(12, 0, 0), neck=(-24, 0, 0), head=(-42, 0, 0), jaw=(2, 0, 0), hand=both(-60), fingers=both(-12), foot=both(0, 0, -12), clavicle=both(0), upper_arm=both(0), forearm=both(0), body=(0, 0, 0), lie=(0, 0, 0))
    add = lambda base, **a: {**base, **{k: tuple(np.array(base.get(k, (0, 0, 0)), 'f8') + v) for k, v in P(**a).items()}}

    def heave(every, depth):
        """The breath of something this large: the back lifts like a hill, the shoulders after it."""
        def pose(t):
            a, b, c = (depth * sin(T * t / every - x) for x in (0, .45, 1.0))
            return {'chest': (-2.0 * a, 0, 0), 'spine': (-1.2 * a, 0, 0), 'move:hips': (0, 0, .008 * a), 'clavicle.L': (0, -3 * b, 0), 'clavicle.R': (0, 3 * b, 0), 'head': (1.8 * c, 0, 0), 'jaw': (3 * c, 0, 0)}
        return pose
    # it turns on the ring round it: to one side, to the other, and once its weight goes from fist to fist
    look = lambda z, y=0, x=0, m=0: add(crouch, move=(m, 0, 0), spine=(0, 0, z * .12), chest=(0, m * 160, z * .22), neck=(0, 0, z * .3), head=(x, y, z * .36))
    knead = lambda t: {'fingers.L': (-14 * rig.swell(t, 1.2, 1.5, .3, .4), 0, 0), 'fingers.R': (-14 * rig.swell(t, 4.2, 4.5, .3, .4), 0, 0)}
    crouched = rig.clip(arm, 'hill', 6, [(0, crouch), (1.0, look(36, 5, 2, .016)), (2.2, look(42, 6, 0, .020)), (3.1, look(-30, -5, 3, -.014)), (4.5, look(-40, -6, 0, -.020)), (5.4, look(-6, 0, -2))], loop=True, planted=ground,
                        layer=rig.layers(heave(3, 1), stand, knead, lids(blink(2.75, 5.0))), delay={'neck': .05, 'head': .10})
    home = rig.first(crouched)

    # 4.6 s: one hand on the edge, the other, the horns, a long look at the field, and then all of it
    hang = P(body=(0, EDGE + .20, -1.16), hips=(4, 0, 0), chest=(4, 0, 0), neck=(-24, 0, 0), head=(-36, 0, 0), hand=both(-60), fingers=both(-12), foot=both(30))
    pull = P(body=(.02, EDGE + .17, -.72), hips=(6, 0, 5), spine=(6, 0, 5), chest=(10, 0, 8), neck=(-24, 0, -4), head=(-36, 0, -8), hand=both(-60), fingers=both(-12), foot=both(30))
    glare = P(body=(0, EDGE + .13, -.56), hips=(12, 0, 0), spine=(10, 0, 0), chest=(16, 0, 0), neck=(-26, 0, 0), head=(-46, 0, 0), jaw=(6, 0, 0), hand=both(-60), fingers=both(-12), foot=both(30))
    over = P(body=(-.02, EDGE - .06, -.20), move=(0, .02, -.02), hips=(34, 0, -8), spine=(14, 0, -6), chest=(16, 0, -6), neck=(-30, 0, 4), head=(-50, 0, 8), jaw=(8, 0, 0), hand=both(-60), fingers=both(-12), foot=both(6, 0, -12))
    up = add(crouch, body=(0, EDGE - .42, 0), hips=(12, 0, 0), chest=(4, 0, 0), head=(-6, 0, 0), jaw=(8, 0, 0))
    walk = lambda y, z, m, d=0: add(crouch, body=(0, y, 0), move=(m, 0, d), hips=(6, 0, -z), chest=(2, m * 200, z), head=(-4, 0, -z * .3), jaw=(4, 0, 0))
    keys = [(0, hang), (.62, hang), (1.18, pull, 'heavy'), (1.42, glare, 'out'), (1.86, add(glare, neck=(0, 0, 8), head=(0, 4, 12))), (2.38, over), (2.68, up), (2.98, walk(EDGE * .50, 9, .020, .01)), (3.30, walk(EDGE * .24, -9, -.020, -.01)), (3.58, add(crouch, move=(0, 0, -.045), chest=(6, 0, 0), head=(6, 0, 0), jaw=(-4, 0, 0)), 'in'), (4.0, crouch)]
    at = lambda p, dy, dx=0, z=None: (p[0] + dx, p[1] + dy, p[2] if z is None else z); E = EDGE
    HL, HR = (.340, E - .130, .092), (-.330, E - .110, .098)
    steps = limbs(L=[(0, (.36, E + .10, -.62)), (.10, (.36, E + .10, -.62)), (.34, HL, .10), (2.42, HL), (2.72, at(FL, E * .52), .10), (3.02, at(FL, E * .52)), (3.32, at(FL, 0), .10)],
                  R=[(0, (-.34, E + .12, -.80)), (.40, (-.34, E + .12, -.80)), (.66, HR, .10), (2.12, HR), (2.40, at(FR, E * .72), .10), (2.76, at(FR, E * .72)), (3.06, at(FR, E * .18), .10), (3.34, at(FR, E * .18)), (3.56, FR, .06)],
                  l=[(0, (.16, E + .22, -1.06)), (1.55, (.17, E + .16, -.92)), (1.90, (.19, E + .14, -.52)), (2.26, (.250, E - .06, .071), .05), (2.86, (.250, E - .06, .071)), (3.14, at(l, E * .22), .08), (3.38, at(l, E * .22)), (3.58, l, .05)],
                  r=[(0, (-.16, E + .24, -1.10)), (1.20, (-.17, E + .18, -.96)), (2.10, (-.18, E + .16, -.62)), (2.54, (-.240, E - .10, .075), .10), (2.98, (-.240, E - .10, .075)), (3.24, at(r, E * .10), .08), (3.40, at(r, E * .10)), (3.60, r, .04)])
    slow = lambda t: t if t < 2.38 else 2.38 + (t - 2.38) * 1.37      # the walk to the middle takes its time
    keys, quick = [(slow(k[0]), *k[1:]) for k in keys], lambda t: t if t < 2.38 else 2.38 + (t - 2.38) / 1.37
    grabs = lambda t: {'fingers.L': (34 * (1 - smoothstep(.30, .38, t)), 0, 0), 'fingers.R': (34 * (1 - smoothstep(.62, .70, t)), 0, 0)}
    climb = rig.clip(arm, 'climb', 4.6, [*keys[:-1], (4.6, crouch)], layer=rig.layers(lambda t: steps(quick(t)), grabs, rig.tremble(.75, 2.2, 1.0, {'chest': .6, 'head': .8, 'upper_arm.L': 1, 'upper_arm.R': 1}, hertz=7, rise=.3), lids(blink(1.62))),
                     delay={'neck': .03, 'head': .06}, end=home, blend=.25, planted=ground)

    # the voice, from its knees: it draws itself in over the ring, rears, and throws its arms out over the field
    feet = {'at:foot.L': l, 'at:foot.R': r}; low = {k: v for k, v in crouch.items() if k[-2:] not in ('.L', '.R') or k.startswith('foot')}; low.update({'upper_arm.L': (-22, 6, 0), 'upper_arm.R': (-24, -6, 0), 'forearm.L': (-44, 0, 0), 'forearm.R': (-44, 0, 0), 'neck': (-14, 0, 0), 'head': (-28, 0, 0)})
    roar = roars.great(rig, arm, low, feet, idle=home, open=32, shiver=1.1, name='hillRoar',
        gather={'move:hips': (0, .015, -.030), 'spine': (4, 0, 0), 'chest': (8, 0, 0), 'neck': (8, 0, 0), 'head': (20, 0, 0), 'jaw': (-6, 0, 0), 'upper_arm.L': (-14, -14, 0), 'upper_arm.R': (-14, 14, 0), 'forearm.L': (-26, 0, 0), 'forearm.R': (-26, 0, 0), 'fingers.L': (-40, 0, 0), 'fingers.R': (-40, 0, 0)},
        rear={'move:hips': (0, .040, .040), 'hips': (-20, 0, 0), 'spine': (-20, 0, 0), 'chest': (-32, 0, 0), 'neck': (10, 0, 0), 'head': (24, 0, 0), 'clavicle.L': (0, -14, 0), 'clavicle.R': (0, 14, 0), 'upper_arm.L': (10, -44, 0), 'upper_arm.R': (10, 44, 0), 'forearm.L': (-40, 0, 0), 'forearm.R': (-40, 0, 0), 'fingers.L': (-50, 0, 0), 'fingers.R': (-50, 0, 0)},
        cry={'move:hips': (0, .000, -.010), 'hips': (-10, 0, 0), 'spine': (-8, 0, 0), 'chest': (-12, 0, 0), 'neck': (-8, 0, 0), 'head': (-14, 0, 0), 'clavicle.L': (0, -10, 0), 'clavicle.R': (0, 10, 0), 'upper_arm.L': (24, -46, 0), 'upper_arm.R': (24, 46, 0), 'forearm.L': (-22, 0, 0), 'forearm.R': (-22, 0, 0), 'fingers.L': (26, 0, 0), 'fingers.R': (26, 0, 0)},
        turn={'spine': (2, 0, 4), 'chest': (4, 0, 9), 'neck': (0, 0, 6), 'head': (2, 4, 12), 'upper_arm.L': (6, 8, 0), 'upper_arm.R': (8, -4, 0)},
        spent={'move:hips': (0, 0, -.020), 'chest': (6, 0, 0), 'neck': (6, 0, 0), 'head': (12, 0, 4), 'upper_arm.L': (-10, -4, 0), 'upper_arm.R': (-10, 4, 0), 'forearm.L': (-8, 0, 0), 'forearm.R': (-8, 0, 0)})

    # a link of the ring closes: light bites it from that side. It tears the hand on that side off the ground, shies away, then glares back at it
    def flinch(name, g):
        away = lambda k, **a: add(crouch, move=(-g * .045 * k, .020 * k, -.030 * k), hips=(0, 0, -g * 6 * k), spine=(-4 * k, g * 5 * k, -g * 6 * k), chest=(-10 * k, g * 12 * k, -g * 12 * k), **a)
        near, far, (p, q) = ('L', 'R', (FL, FR)) if g > 0 else ('R', 'L', (FR, FL)); shield, up = (g * .28, -.25, .42), 'hand.' + near
        arms = limbs(**{near: [(0, p), (.10, shield), (.36, (g * .28, -.24, .38)), (.72, p, .04)], far: [(0, q)]}, **G)
        palm = lambda x, p: {**p, up: (x, 0, 0)}
        return rig.clip(arm, name, .9, [(0, crouch), (.10, palm(-140, away(1, neck=(4, 0, -g * 10), head=(10, g * 10, -g * 22), jaw=(16, 0, 0))), 'out'), (.32, palm(-120, away(.9, neck=(4, 0, 0), head=(12, 0, -g * 4), jaw=(-4, 0, 0)))), (.56, away(.35, neck=(0, 0, g * 14), head=(4, g * 4, g * 20), jaw=(10, 0, 0))), (.9, crouch)],
                        layer=rig.layers(arms, lids(lambda t: .9 * rig.swell(t, .06, .20, .05, .14)), rig.tremble(.10, .5, 1.4, ('chest', 'head', 'forearm.L', 'forearm.R'), hertz=9)), begin=home, end=home, blend=.10, planted=ground)

    # the ring is whole: it rears against it, reaches for the sky, and the stone takes it from the ground up; the last thing to stop is the hand
    struck = P(move=(0, .060, .020), hips=(-6, 0, 0), spine=(-12, 0, 0), chest=(-26, 0, 6), neck=(-6, 0, 0), head=(-20, 0, 8), jaw=(30, 0, 0), hand=both(-70), fingers=both(16), foot=both(0, 0, -12))
    reach = P(move=(.010, .040, -.060), hips=(6, 0, 6), spine=(2, -4, 8), chest=(-6, -6, 14), neck=(-14, 0, 4), head=(-26, 0, 6), jaw=(24, 0, 0), hand=both(-150), fingers=both(10), foot=both(0, 0, -12)); reach.update({'hand.R': (-60, 0, 0), 'fingers.R': (-12, 0, 0)})
    sink = add(reach, move=(0, .010, -.045), hips=(12, 0, 0), spine=(8, 0, 0), chest=(12, 0, -4), neck=(6, 0, -10), head=(8, 0, -22), jaw=(-8, 0, 0))
    stone = add(sink, move=(0, .004, -.020), chest=(4, 0, 0), neck=(4, 0, 0), head=(8, 0, -4), jaw=(-4, 0, 0)); stone.update({'hand.L': (-105, 0, 0), 'fingers.L': (14, 0, 0)})
    last = limbs(L=[(0, FL), (.22, (.42, -.20, .60)), (.75, (.30, -.24, .88), .02), (1.35, (.29, -.27, .88)), (2.15, (.375, -.280, .54)), (3.2, (.375, -.280, .54))], R=[(0, FR), (.22, (-.42, -.16, .56)), (.62, (-.310, -.240, .104)), (3.2, (-.310, -.240, .104))], **G)
    def strain(t):
        k = smoothstep(.2, .5, t) * (1 - smoothstep(1.7, 2.35, t)); return {'chest': (1.2 * k * sin(T * 7 * t), 0, .8 * k * sin(T * 5.3 * t)), 'head': (1.8 * k * sin(T * 6.1 * t + 1), 0, 1.6 * k * sin(T * 7.3 * t)), 'fingers.L': (6 * k * sin(T * 6.7 * t), 0, 0), 'jaw': (2.5 * k * sin(T * 7.9 * t), 0, 0), 'at:hand.L': (0, .004 * k * sin(T * 7 * t), .006 * k * sin(T * 6.1 * t))}
    falls = rig.clip(arm, 'hillFall', 3.2, [(0, crouch), (.22, struck, 'out'), (.75, reach), (1.35, add(reach, move=(0, 0, -.015), head=(-4, 0, 0), jaw=(6, 0, 0))), (2.05, sink, 'heavy'), (2.40, stone), (3.2, stone)],
                     layer=rig.layers(last, strain, lids(lambda t: smoothstep(1.75, 2.30, t))), delay={'neck': .03, 'head': .05}, begin=home, blend=.12, planted=ground)
    return {'hill': crouched, 'climb': climb, 'hillRoar': roar, 'hillFlinch': flinch('hillFlinch', 1), 'hillFlinchRight': flinch('hillFlinchRight', -1), 'hillFall': falls}


if __name__ == '__main__':
    import detail
    detail.main(lambda vox: brute.build(vox, giant=True), scale=.72, seed=2, clean=lambda p: smoothstep(-.02, .05, -p[:, 1]) * smoothstep(.30, .45, p[:, 2]) * (np.abs(p[:, 0]) < .2),
                veins=lambda p: .8 * smoothstep(.52, .72, p[:, 2]) * smoothstep(-.20, .02, p[:, 1] + .3 * np.abs(p[:, 0])))
