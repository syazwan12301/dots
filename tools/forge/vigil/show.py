"""python3 show.py out.png <unit> <level> clip:seconds:azimuth:tilt:height_px … : pictures of the exported file itself, in the
game's light. tilt is degrees from vertical (38 in play). height_px 0 fills the frame."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE); sys.path.insert(1, os.path.join(HERE, '..'))
import numpy as np, bpy, finish, unitfile
from PIL import Image
ROOT = os.path.abspath(os.path.join(HERE, '../../..'))

UP = np.array([[1, 0, 0], [0, 0, -1], [0, 1, 0]], float)  # the file's axes (y up) back to Blender's

def show(out, jobs, wide=1200):
    """jobs: [(unit, level, clip, seconds, azimuth, tilt, size, zoom)]"""
    ims = []; last = None
    for name, level, clip, t, az, tilt, size, zoom in jobs:
        if last != (name, level):
            u = unitfile.Unit(f'{ROOT}/Dots/Models/{name}.unit'); finish.fresh(); tri = u.triangles(level); used, tri = np.unique(tri, return_inverse=True); tri = tri.reshape(-1, 3)
            uv = np.asarray(u.vertices['uv'], float)[used]; uv[:, 1] = 1 - uv[:, 1]; ob = finish.mesh(name, u.vertices['position'][used] @ UP.T, tri, uv[tri]); ob.data.materials.append(finish.material(name, f'{ROOT}/assets/textures')); finish.stage(); last = (name, level)
        c = u.info['clips'][clip]; q = np.asarray(u.posed(c['first'] + min(round(t * c['fps']), c['count'] - 1)))[used] @ UP.T; ob.data.vertices.foreach_set('co', q.astype('f').ravel()); ob.data.update()
        ims.append(finish.shoot(out + '.tmp.png', azimuth=az, tilt=tilt, dist=6, look=(0, 0, .55 if tilt > 20 else 0), size=size, samples=12 if max(size) > 200 else 48, lens=zoom))
    H = 0; x = y = 0; spots = []; row = 0
    for i in ims:
        if x + i.width > wide: x = 0; y += row; row = 0
        spots.append((x, y)); x += i.width; row = max(row, i.height)
    r = Image.new('RGB', (wide, y + row), (20, 21, 24)); [r.paste(i, p) for i, p in zip(ims, spots)]; r.save(out); os.remove(out + '.tmp.png')

if __name__ == '__main__':
    name, level = sys.argv[2], int(sys.argv[3]); jobs = []
    for a in sys.argv[4:]:
        c, t, az, tilt, px = a.split(':'); px = int(px)
        # A figure 1.05 tall seen from 6 away; the lens is set so it measures px pixels, or fills a tall frame.
        jobs.append((name, level, c, float(t), float(az), float(tilt), (150, 150) if px else (400, 560), (px / 150 if px else .80) * 36 * 6 / 1.02))
    show(sys.argv[1], jobs)
