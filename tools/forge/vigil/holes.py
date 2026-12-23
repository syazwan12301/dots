"""python3 holes.py [clay.png] <soldier> …: without baking, how far each clip reaches, and which parts show the camera a surface's
back, which the game doesn't draw. Looks from the camera's angle and lower, all round, at several moments of each clip."""
import importlib, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from numba import njit
from kit import layout, assemble
from motion import deform

@njit(cache=True)
def draw(q, tri, tag, n):
    depth = np.full((2, n, n), -1e9); who = np.full((n, n), -1)
    for t in range(len(tri)):
        a, b, c = q[tri[t, 0]], q[tri[t, 1]], q[tri[t, 2]]; d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if abs(d) < 1e-12: continue
        for y in range(max(int(min(a[1], b[1], c[1])), 0), min(int(max(a[1], b[1], c[1])) + 1, n)):
            for x in range(max(int(min(a[0], b[0], c[0])), 0), min(int(max(a[0], b[0], c[0])) + 1, n)):
                u = ((x + .5 - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y + .5 - a[1])) / d; v = ((b[0] - a[0]) * (y + .5 - a[1]) - (x + .5 - a[0]) * (b[1] - a[1])) / d
                if u < 0 or v < 0 or u + v > 1: continue
                z = a[2] + u * (b[2] - a[2]) + v * (c[2] - a[2])
                k = int(d < 0)
                if z > depth[k, y, x]:
                    depth[k, y, x] = z
                    if k: who[y, x] = tag[t]
    # A back counts only when nothing solid stands just behind it.
    return np.where(depth[1] > depth[0] + .03, who, -1), (depth[0] > -1e8) | (depth[1] > -1e8)

def look(name, scale=.59, n=260):
    mod = importlib.import_module(name); R = mod.rig(); parts = mod.parts(); layout(parts)
    P, tri, _, ws, _, tag = assemble(parts); W = np.zeros((len(P), len(R.names)))
    for i, k, w in ws:
        for b, x in w.items(): W[i:i + k, R.names.index(b)] = x
    W /= W.sum(1, keepdims=True); back = np.zeros(len(parts)); seen = 0; said = []
    for clip, (M, _) in mod.clips(R).items():
        reach = 0
        for f in np.linspace(0, len(M) - 1, 5).astype(int):
            q = deform(P, W, M[f]); reach = max(reach, np.hypot(q[:, 0], q[:, 1]).max() * scale)
            for az in range(0, 360, 60):
                for tilt in (38, 62):
                    a, t = np.radians(az), np.radians(tilt); d = np.array([np.sin(a) * np.sin(t), -np.cos(a) * np.sin(t), np.cos(t)]); r = np.array([np.cos(a), np.sin(a), 0]); up = np.cross(d, r)
                    s = np.stack([q @ r * n / 2.8 + n / 2, (q - [0, 0, .9]) @ up * n / 2.8 + n / 2, q @ d], 1); who, hit = draw(s, tri, tag, n); seen += hit.sum()
                    np.add.at(back, who[who >= 0], 1)
        said.append(f'{clip} {reach:.2f}')
    worst = np.argsort(-back)[:9]; print(f'{name}: {len(tri)} triangles; reach', ', '.join(said))
    print(f'  backs showing: {100 * back.sum() / seen:.2f}% of the figure;', ', '.join(f'{parts[i].name} {100 * back[i] / seen:.2f}' for i in worst if back[i]))

def clay(names, path, n=380, views=(('idle', 0, 20, 72), ('idle', 0, 165, 60), ('idle', 0, 25, 38), ('brace', -1, 25, 38))):
    """Plain grey pictures of the shape, before any baking."""
    from PIL import Image
    rows = []
    for name in names:
        mod = importlib.import_module(name); R = mod.rig(); parts = mod.parts(); layout(parts); P, tri, _, ws, _, tag = assemble(parts); W = np.zeros((len(P), len(R.names))); clips = mod.clips(R)
        for i, k, w in ws:
            for b, x in w.items(): W[i:i + k, R.names.index(b)] = x
        W /= W.sum(1, keepdims=True); row = []
        for c, f, az, tilt in views:
            q = deform(P, W, clips[c][0][f]); a, t = np.radians(az), np.radians(tilt); d = np.array([np.sin(a) * np.sin(t), -np.cos(a) * np.sin(t), np.cos(t)]); r = np.array([np.cos(a), np.sin(a), 0]); up = np.cross(d, r)
            s = np.stack([q @ r * n / 2.5 + n / 2, (q - [0, 0, .98]) @ up * n / 2.5 + n / 2, q @ d], 1); N = np.cross(q[tri[:, 1]] - q[tri[:, 0]], q[tri[:, 2]] - q[tri[:, 0]]); N /= np.linalg.norm(N, axis=1, keepdims=True) + 1e-12
            keep = N @ d > 0; T = tri[keep]; who, hit = draw(s, T[:, [0, 2, 1]], np.arange(len(T)), n); tone = np.array([.9 if parts[g].mat == 'steel' else .6 if parts[g].mat == 'mail' else .32 for g in tag])[keep]
            light = np.clip(N[keep] @ np.array([-.5, -.45, .74]), 0, 1) * .75 + .25; im = np.full((n, n), .12); im[who >= 0] = (tone * light)[who[who >= 0]]; row.append(im[::-1])
        rows.append(np.concatenate(row, 1))
    Image.fromarray((np.concatenate(rows) * 255).astype(np.uint8)).save(path)

if sys.argv[1].endswith('.png'): clay(sys.argv[2:], sys.argv[1])
else: [look(name) for name in sys.argv[1:]]
