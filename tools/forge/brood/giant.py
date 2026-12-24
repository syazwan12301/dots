"""The giant of the title scene: the brute, whole-horned and with its jaws shut, for one big picture. One level of detail; it breathes, and it roars."""
import numpy as np
import brute, roars
from brute import SOCKETS, FOCUS, skeleton, smoothstep

TRIANGLES, LODS, SIZE = 40000, [(40000, 1_000_000)], 2048


def clips(rig, arm):
    """Slow: something this large takes its time to breathe."""
    T = np.pi * 2
    names = ('spine', 'chest', 'neck', 'head', 'jaw', 'move:hips')
    P = lambda **a: {**{n: (0, 0, 0) for n in names}, **{k.replace('move', 'move:hips'): v for k, v in a.items()}}
    # bent over whoever stands before it, so that both eyes look down past the muzzle; the arms hang straight all the same
    def breathe(t):
        b, c = np.sin(T * t / 4), np.sin(T * t / 4 - .8)
        return {'spine': (8, 0, 0), 'chest': (12 - 1.6 * b, 0, 0), 'clavicle.L': (0, -2.4 * b, 0), 'clavicle.R': (0, 2.4 * b, 0), 'neck': (2, 0, 0), 'head': (-2 + 1.2 * c, 0, 0), 'jaw': (14, 0, 0), 'move:hips': (0, 0, .004 * b),
                'upper_arm.L': (-18 + 1.6 * c, 0, 0), 'upper_arm.R': (-18 - 1.4 * c, 0, 0), 'fingers.L': (-5 * c, 0, 0), 'fingers.R': (5 * c, 0, 0)}
    idle = rig.clip(arm, 'idle', 4, [(0, P()), (1.6, P(head=(3, 0, 6), neck=(1, 0, 3), jaw=(2, 0, 0))), (2.6, P(head=(4, 0, 5), neck=(1, 0, 3), jaw=(3, 0, 0)))], loop=True, layer=breathe)
    # It rears to its whole height, then throws its voice down on whoever stands before it.
    stance = {n: v for n, v in breathe(0).items() if n[-2:] not in ('.L', '.R') or n.startswith('upper_arm')}
    feet = {'at:foot' + k: tuple(float(x) for x in brute.JOINTS['ankle' + k]) for k in ('.L', '.R')}
    roar = roars.great(rig, arm, stance, feet, idle=rig.first(idle), open=30, shiver=1.0,
        gather={'move:hips': (0, .020, -.045), 'spine': (4, 0, 0), 'chest': (7, 0, 0), 'neck': (4, 0, 0), 'head': (12, 0, -5), 'jaw': (-4, 0, 0), 'upper_arm.L': (-20, -8, 0), 'upper_arm.R': (-20, 8, 0), 'forearm.L': (-26, 0, 0), 'forearm.R': (-26, 0, 0), 'fingers.L': (-30, 0, 0), 'fingers.R': (-30, 0, 0)},
        rear={'move:hips': (0, .075, .035), 'hips': (-10, 0, 0), 'spine': (-18, 0, 0), 'chest': (-32, 0, 0), 'neck': (-4, 0, 0), 'head': (22, 0, 0), 'clavicle.L': (0, -14, 0), 'clavicle.R': (0, 14, 0), 'upper_arm.L': (6, -40, 0), 'upper_arm.R': (6, 40, 0), 'forearm.L': (-74, 0, 0), 'forearm.R': (-74, 0, 0), 'fingers.L': (-50, 0, 0), 'fingers.R': (-50, 0, 0)},
        cry={'move:hips': (0, -.060, -.055), 'hips': (5, 0, 0), 'spine': (4, 0, 0), 'chest': (2, 0, 0), 'neck': (-24, 0, 0), 'head': (-34, 0, 0), 'clavicle.L': (0, -10, 0), 'clavicle.R': (0, 10, 0), 'upper_arm.L': (30, -52, 0), 'upper_arm.R': (30, 52, 0), 'forearm.L': (-44, 0, 0), 'forearm.R': (-44, 0, 0), 'fingers.L': (26, 0, 0), 'fingers.R': (26, 0, 0)},
        turn={'move:hips': (.014, -.014, -.014), 'spine': (2, 0, 2), 'chest': (4, 0, 6), 'neck': (2, 0, 4), 'head': (4, 5, 10), 'upper_arm.L': (6, 8, 0), 'upper_arm.R': (10, -4, 0)},
        spent={'move:hips': (0, 0, -.030), 'spine': (4, 0, 0), 'chest': (6, 0, 0), 'neck': (6, 0, 0), 'head': (8, 0, 4), 'jaw': (3, 0, 0), 'upper_arm.L': (-22, -4, 0), 'upper_arm.R': (-22, 4, 0), 'forearm.L': (-24, 0, 0), 'forearm.R': (-24, 0, 0), 'fingers.L': (-20, 0, 0), 'fingers.R': (-20, 0, 0)})
    return {'idle': idle, 'roar': roar}


if __name__ == '__main__':
    import detail
    detail.main(lambda vox: brute.build(vox, giant=True), scale=.72, seed=2, clean=lambda p: smoothstep(-.02, .05, -p[:, 1]) * smoothstep(.30, .45, p[:, 2]) * (np.abs(p[:, 0]) < .2),
                veins=lambda p: .8 * smoothstep(.52, .72, p[:, 2]) * smoothstep(-.20, .02, p[:, 1] + .3 * np.abs(p[:, 0])))
