"""python3 view.py <soldier> [texture side] [clip:seconds ...]: bakes him, then shows him posed. Side 0 keeps the last bake."""
import sys, os, importlib, time, pickle
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np, bpy, finish
from motion import deform, weights
S = '/tmp/claude-0/s/441378259072/scratchpad/legion/'

def views(name, frames, M, R, path, shots):
    """frames: [(clip, seconds)]. Each picture shows the figure in that frame."""
    P, tris, uv, W = pickle.load(open(S + name + '.mesh', 'rb')); finish.fresh(); ob = finish.mesh(name, P, tris, uv)
    ob.data.materials.append(finish.material(name, S + 'tex')); finish.stage(); ims = []
    for (c, t), k in zip(frames, shots):
        m = M[c][0]; q = deform(P, W, m[min(round(t * 30), len(m) - 1)]); ob.data.vertices.foreach_set('co', q.astype('f').ravel()); ob.data.update()
        ims.append(finish.shoot(path + '.tmp.png', **k))
    return ims

if __name__ == '__main__':
    name, side = sys.argv[1], int(sys.argv[2]); t = time.time(); mod = importlib.import_module(name); R = mod.rig()
    if side:
        ob = finish.bake(name, mod.parts(), S + 'tex', side=side, over=2 if side > 512 else 1, samples=24 if side > 512 else 8); me = ob.data
        P = np.array([v.co for v in me.vertices]); T = np.array([p.vertices for p in me.polygons]); U = np.empty(len(me.loops) * 2, 'f'); me.uv_layers[0].uv.foreach_get('vector', U)
        pickle.dump((P, T, U.reshape(-1, 3, 2), weights(ob, R.names)), open(S + name + '.mesh', 'wb')); print('baked', round(time.time() - t))
    M = mod.clips(R); f = [(a.split(':')[0], float(a.split(':')[1])) for a in sys.argv[3:]] or [('idle', 0)] * 4
    from PIL import Image
    if len(sys.argv) > 3: shots = [dict(azimuth=28, tilt=58, dist=5.6, look=(0, 0, .9), size=(300, 420), samples=8, lens=62)] * len(f)
    else: shots = [dict(azimuth=a, tilt=e, dist=d, look=(0, 0, .92), size=(400, 640), samples=14, lens=70) for a, e, d in ((-22, 80, 5.3), (35, 40, 5.0), (165, 60, 5.2))] + [dict(azimuth=25, tilt=38, dist=9, look=(0, 0, .8), size=(130, 130), samples=48, lens=112)]
    ims = views(name, f, M, R, S + name, shots); w = 1200; H = max(i.height for i in ims); r = Image.new('RGB', (min(sum(i.width for i in ims), w), H * ((sum(i.width for i in ims[:-1]) // w) + 1)), (20, 21, 24)); x = y = 0
    if len(sys.argv) == 3:
        r = Image.new('RGB', (1200, 640)); [r.paste(i, (400 * k, 0)) for k, i in enumerate(ims[:3])]; r.paste(ims[3], (1070, 510))
    else:
        for i in ims:
            if x + i.width > w: x = 0; y += H
            r.paste(i, (x, y)); x += i.width
    r.save(S + name + ('.png' if len(sys.argv) == 3 else '-clips.png')); os.remove(S + name + '.tmp.png'); print('done', round(time.time() - t))
