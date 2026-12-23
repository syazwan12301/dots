"""python3 clay.py <mesh.npz> <sheet.png> [views] [size]: a sculpt under the game's kind of light."""
import sys
import numpy as np, preview as P
d = np.load(sys.argv[1]); P.reset(); P.stage()
o = P.mesh('m', d['v'], d['f'])
if 'color' in d: c, orm = d['color'], d['orm']
else:
    b = np.clip(d['bone'] + d['tooth'], 0, 1)[:, None]
    c = np.array([.05, .045, .04]) * (1 - b) + b * np.array([.42, .37, .30]); orm = np.stack([b[:, 0] * 0 + 1, .6 - .1 * b[:, 0], b[:, 0] * 0], 1)
P.attribute(o, 'color', c); P.attribute(o, 'orm', orm); P.attribute(o, 'heat', np.clip(d['heat'], 0, 1))
P.surface(o, 4)
v = sys.argv[3].split(',') if len(sys.argv) > 3 else ['front', 'three', 'side', 'back', 'game', 'face']
P.shoot(v, sys.argv[2], size=int(sys.argv[4]) if len(sys.argv) > 4 else 400, samples=12)
