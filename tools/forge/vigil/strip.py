"""python3 strip.py <soldier> <out.png> [clip[:from-to] …]: eight moments of each clip, large and at play size, from the clips as they are
in the code and the last baked colours. A quick look while posing; lookdev has the last word. Also says how far each clip sinks into the ground."""
import importlib, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from numba import njit
from PIL import Image, ImageDraw
import finish
from kit import layout, assemble, V, unit
from motion import deform, weights, FPS
TEX = os.path.join(os.path.dirname(os.path.abspath(__file__)), '../../../assets/textures')

@njit(cache=True)
def fill(q, tri, uv, N, tex, img, depth, lamp, shade):
    h, w = depth.shape; m = tex.shape[0]
    for t in range(len(tri)):
        a, b, c = q[tri[t, 0]], q[tri[t, 1]], q[tri[t, 2]]; d = (b[0] - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (b[1] - a[1])
        if (d > -1e-9 and not shade) or abs(d) < 1e-9: continue
        for y in range(max(int(min(a[1], b[1], c[1])), 0), min(int(max(a[1], b[1], c[1])) + 1, h)):
            for x in range(max(int(min(a[0], b[0], c[0])), 0), min(int(max(a[0], b[0], c[0])) + 1, w)):
                u = ((x + .5 - a[0]) * (c[1] - a[1]) - (c[0] - a[0]) * (y + .5 - a[1])) / d; v = ((b[0] - a[0]) * (y + .5 - a[1]) - (x + .5 - a[0]) * (b[1] - a[1])) / d
                if u < 0 or v < 0 or u + v > 1: continue
                if shade: img[y, x] = .055; continue
                z = a[2] + u * (b[2] - a[2]) + v * (c[2] - a[2])
                if z <= depth[y, x]: continue
                depth[y, x] = z; k = 1 - u - v; n = N[tri[t, 0]] * k + N[tri[t, 1]] * u + N[tri[t, 2]] * v; l = (n * lamp).sum() / max(np.sqrt((n * n).sum()), 1e-6)
                s = uv[t, 0] * k + uv[t, 1] * u + uv[t, 2] * v; img[y, x] = tex[int((1 - s[1]) * m) % m, int(s[0] * m) % m] * (.20 + 1.5 * max(l, 0) + .12 * max(n[2], 0))

def picture(q, tri, uv, tex, size, scale, az, tilt, middle):
    """size: (w, h) of the final picture; scale: its pixels per metre."""
    s = 2; w, h = size[0] * s, size[1] * s; k = scale * s; a, t = np.radians(az), np.radians(tilt); d = V(np.sin(a) * np.sin(t), -np.cos(a) * np.sin(t), np.cos(t)); r = V(np.cos(a), np.sin(a), 0); up = np.cross(d, r)
    see = lambda p: np.stack([(p - middle) @ r * k + w / 2, h / 2 - (p - middle) @ up * k, p @ d], 1)
    F = np.cross(q[tri[:, 1]] - q[tri[:, 0]], q[tri[:, 2]] - q[tri[:, 0]]); N = np.zeros_like(q); [np.add.at(N, tri[:, i], F) for i in range(3)]
    img, depth = np.full((h, w, 3), .16), np.full((h, w), -1e9); lamp = unit(V(-.55, .35, .80)); flat = q - lamp * (np.maximum(q[:, 2], 0) / lamp[2])[:, None]
    fill(see(flat), tri, uv, N, tex, img, depth, lamp, True); fill(see(q), tri, uv, N, tex, img, depth, lamp, False)
    return np.clip(img.reshape(size[1], s, size[0], s, 3).mean((1, 3)), 0, 1) ** (1 / 2.2)

name, out = sys.argv[1:3]; mod = importlib.import_module(name); R = mod.rig(); parts = mod.parts(); layout(parts); ob = finish.weld(name, *assemble(parts)[:4])[0]; me = ob.data
U = np.empty(len(me.loops) * 2, 'f'); me.uv_layers[0].uv.foreach_get('vector', U); U = U.reshape(-1, 3, 2).astype(float); P = np.array([v.co for v in me.vertices]); T = np.array([p.vertices for p in me.polygons]); W = weights(ob, R.names)
tex = (np.asarray(Image.open(f'{TEX}/{name}_color.png').convert('RGB')) / 255.) ** 2.2; clips = mod.clips(R); rows = []; L, S = 230, 150
for want in sys.argv[3:] or clips:
    clip, _, part = want.partition(':'); M = clips[clip][0]; lo, hi = (float(x) * FPS for x in part.split('-')) if part else (0, len(M) - 1); low = np.array([deform(P, W, m)[:, 2] for m in M]); f, v = np.unravel_index(low.argmin(), low.shape)
    print(f'{clip}: {len(M)} frames, lowest {low.min() * 100:.0f} cm at {f / FPS:.2f} s ({R.names[W[v].argmax()]}), last {low[-1].min() * 100:.0f} cm ({R.names[W[low[-1].argmin()].argmax()]})')
    big, small = [], []
    for f in np.round(np.linspace(lo, hi, 8)).astype(int):
        q = deform(P, W, M[min(f, len(M) - 1)]); im = Image.fromarray((picture(q, T, U, tex, (L, L), 88, -22, 60, V(0, -.05, .85)) * 255).astype('u1')); ImageDraw.Draw(im).text((4, 3), f'{clip} {f / FPS:.2f}', fill=(255, 220, 150)); big.append(np.asarray(im))
        small.append((np.concatenate([picture(q, T, U, tex, (L // 2, S), 50, z, 38, V(0, -.05, .7)) for z in (-22, 200)], 1) * 255).astype('u1'))
    rows += [np.concatenate(big, 1), np.concatenate(small, 1)]
Image.fromarray(np.concatenate(rows)).save(out)
