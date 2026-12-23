"""The giant of the title scene: the brute, whole-horned and with its jaws shut, for one big still picture. Idle only, one level of detail."""
import numpy as np
import brute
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
    return {'idle': rig.clip(arm, 'idle', 4, [(0, P()), (1.6, P(head=(3, 0, 6), neck=(1, 0, 3), jaw=(2, 0, 0))), (2.6, P(head=(4, 0, 5), neck=(1, 0, 3), jaw=(3, 0, 0)))], loop=True, layer=breathe)}


if __name__ == '__main__':
    import detail
    detail.main(lambda vox: brute.build(vox, giant=True), scale=.72, seed=2, clean=lambda p: smoothstep(-.02, .05, -p[:, 1]) * smoothstep(.30, .45, p[:, 2]) * (np.abs(p[:, 0]) < .2),
                veins=lambda p: .8 * smoothstep(.52, .72, p[:, 2]) * smoothstep(-.20, .02, p[:, 1] + .3 * np.abs(p[:, 0])))
