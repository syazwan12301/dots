"""python3 make.py <soldier> [--keep]: builds a soldier of the Vigil from nothing into Dots/Models. --keep reuses the last bake, --draft\nmakes a rough one."""
import importlib, os, pickle, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import numpy as np, bpy
import finish
from motion import weights
import export, rig as forge  # from the folder above, which motion.py adds to the path
ROOT = os.path.abspath(os.path.join(HERE, '../../..')); KEPT = os.environ.get('VIGIL_CACHE', '/tmp/claude-0/s/441378259072/scratchpad/legion/cache')
SCALE = .59  # metres to steps of the grid

name = sys.argv[1]; mod = importlib.import_module(name); R = mod.rig()
if '--keep' not in sys.argv:
    draft = '--draft' in sys.argv; ob = finish.bake(name, mod.parts(), f'{ROOT}/assets/textures', side=512 if draft else 1024, over=1 if draft else 2, samples=8 if draft else 24); me = ob.data; U = np.empty(len(me.loops) * 2, 'f'); me.uv_layers[0].uv.foreach_get('vector', U)
    os.makedirs(KEPT, exist_ok=True); pickle.dump((np.array([v.co for v in me.vertices]), np.array([p.vertices for p in me.polygons]), U.reshape(-1, 3, 2), weights(ob, R.names)), open(f'{KEPT}/{name}.mesh', 'wb'))
P, T, U, W = pickle.load(open(f'{KEPT}/{name}.mesh', 'rb'))
clips = mod.clips(R); forge.reset(); arm = R.armature(SCALE); ob = finish.mesh(name, P * SCALE, T, U); forge._store(ob, R.names, W)
ob.modifiers.new('rig', 'ARMATURE').object = arm; ob.data.materials.append(bpy.data.materials.new(name))
actions = {k: R.action(arm, k, M, SCALE, loop) for k, (M, loop) in clips.items()}
export.export_unit([ob], arm, actions, f'{ROOT}/Dots/Models/{name}.unit', sockets={'core': ('chest', (0, -.10, 1.25 * SCALE))})
