"""Poses and clips for figures in armour. The weapon leads: it is keyed in space, and each closed fist is turned so its
handle runs through it, then the arm bends to reach. Hanging cloth trails on springs. Curves come from ../rig.py.

A pose is {name: numbers}, in metres and degrees about the figure's own axes (x tips forward, y to its left, z turns left):
  "chest": (x, y, z)        a bone's turn; "move:hips": a shift
  "at:foot.L": (x, y, z)    where the ankle is; "foot.L" is then the foot's turn in space
  "weapon", "shield": (x, y, z, tip, lean, turn)   where the grip is, and its turn from upright
  "elbow.L", "knee.L": (x, y, z)   which way the joint points"""
import os, sys
import numpy as np
sys.path.insert(1, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import rig
from kit import V, unit
import stature
from armour import SHOULDER, ELBOW, WRIST, HIP, KNEE, ANKLE, hand_frame, grip_point

FPS = 30
BONES = {
    'root': (None, V(0, 0, 0), V(0, -.2, 0)), 'hips': ('root', V(0, 0, .93), V(0, 0, 1.03)), 'spine': ('hips', V(0, 0, 1.03), V(0, 0, 1.16)),
    'chest': ('spine', V(0, 0, 1.16), V(0, 0, 1.42)), 'neck': ('chest', V(0, 0, 1.42), V(0, -.01, 1.50)), 'head': ('neck', V(0, -.01, 1.50), V(0, -.03, 1.74)),
    'clavicle.L': ('chest', V(.04, .0, 1.385), SHOULDER), 'upper_arm.L': ('clavicle.L', SHOULDER, ELBOW), 'forearm.L': ('upper_arm.L', ELBOW, WRIST),
    'hand.L': ('forearm.L', WRIST, WRIST + .09 * unit(WRIST - ELBOW)), 'thigh.L': ('hips', HIP, KNEE), 'shin.L': ('thigh.L', KNEE, ANKLE), 'foot.L': ('shin.L', ANKLE, V(.235, -.11, .02)),
    'skirt.F': ('hips', V(0, -.15, .95), V(0, -.20, .50)), 'skirt.B': ('hips', V(0, .15, .95), V(0, .20, .50)),
}

class Rig:
    """extra: more bones. holds: {'hand.R': ('weapon', place along the handle, +1 thumb up or -1 thumb down)}.
    grips: {'weapon': rest position of its handle, and the handle's direction}."""
    def __init__(self, extra, holds, grips, swing):
        b = {**BONES, **extra}
        for k in [k for k in b if k.endswith('.L')]:
            p, h, t = b[k]; f = V(-1, 1, 1); b[k[:-1] + 'R'] = (p[:-1] + 'R' if p and p.endswith('.L') else p, h * f, t * f)
        for k in b:
            if k not in grips and k.split('.')[0] not in ('rag', 'root') and not k.endswith('.R'):
                p, h, t = b[k]; low = 'hand' if k.startswith('forearm') else k; b[k] = (p, stature.joint(k, h), stature.joint(low, t))
        for k in [k for k in b if k.endswith('.L')]: p, h, t = b[k]; q = b[k[:-1] + 'R']; b[k[:-1] + 'R'] = (q[0], h * V(-1, 1, 1), t * V(-1, 1, 1))
        self.names = []
        while len(self.names) < len(b): self.names += [k for k in b if k not in self.names and (b[k][0] is None or b[k][0] in self.names)]
        self.parent = {k: b[k][0] for k in b}; self.head = {k: b[k][1] for k in b}; self.tail = {k: b[k][2] for k in b}
        self.template = {k: v for k, v in b.items() if not k.endswith('.R')}; self.holds, self.grips, self.swing = holds, grips, swing
        M, o = hand_frame(); M = M / np.linalg.norm(M, axis=0); self.hand = {}
        for s, f in (('L', V(1, 1, 1)), ('R', V(-1, 1, 1))): self.hand['hand.' + s] = [M[:, 1] * f, M[:, 2] * f, (grip_point() - o) * f]

    def solve(self, pose):
        """Turn and shift of every bone from rest, and how far each fist is from the handle it holds."""
        T, S = {}, {}; miss = 0
        def follow(k, own=None):
            p = self.parent[k]; base, spot = (T[p], T[p] @ self.head[k] + S[p]) if p else (np.eye(3), self.head[k])
            if k in self.grips:
                g = np.array(pose[k], float); g[2] += stature.LIFT * (1 if k == 'weapon' else np.clip((g[2] - .83) / .12, 0, 1)); T[k] = rig._turn(g[3:]); S[k] = g[:3] - T[k] @ self.grips[k][0]; return
            T[k] = base @ rig._turn(pose.get(k, (0, 0, 0))) if own is None else own; S[k] = spot + pose.get('move:' + k, np.zeros(3)) - T[k] @ self.head[k]
        for k in self.names: follow(k)
        at = lambda k, x: T[k] @ x + S[k]
        def reach(up, lo, end, goal, hint):
            a = at(up, self.head[up]); one = np.linalg.norm(self.head[lo] - self.head[up]); two = np.linalg.norm(self.head[end] - self.head[lo])
            w = goal - a; far = np.clip(np.linalg.norm(w), abs(one - two) * 1.02, (one + two) * .998); w = unit(w); h = np.asarray(hint, float); h = unit(h - w * (h @ w))
            x = (one ** 2 - two ** 2 + far ** 2) / (2 * far); j = a + w * x + h * np.sqrt(max(one ** 2 - x ** 2, 0)); return a, j, a + w * far
        def aim(up, lo, a, j, e, hint):
            # Turn the whole bone frame: along the limb, and with its rest hinge facing the bend.
            for k, p, q, r0, r1 in ((up, a, j, self.head[up], self.head[lo]), (lo, j, e, self.head[lo], self.tail[lo])):
                z0, z1 = unit(r1 - r0), unit(q - p); own = rig._between(T[k] @ z0, z1) @ T[k]; T[k] = own; S[k] = p - own @ self.head[k]
        for s in 'LR':
            k = 'foot.' + s; goal = np.asarray(pose.get('at:' + k, self.head[k]), float) + V(0, 0, (self.head[k][2] - ANKLE[2]) * ('at:' + k in pose)); hint = pose.get('knee.' + s, (.28 if s == 'L' else -.28, -1, 0))
            a, j, e = reach('thigh.' + s, 'shin.' + s, k, goal, hint); aim('thigh.' + s, 'shin.' + s, a, j, e, hint)
            T[k] = rig._turn(pose.get(k, (0, 0, 0))); S[k] = e - T[k] @ self.head[k]
        for k, (what, along, sense) in self.holds.items():
            s = k[-1]; g0, d0, off = self.hand[k]; pos, axis = self.grips[what]; ax = T[what] @ axis; spot = at(what, pos) + ax * pose.get('slide:' + k, (along,))[0]
            hint = pose.get('elbow.' + s, (.5 if s == 'L' else -.5, .55, -1)); d = unit(spot - at('upper_arm.' + s, self.head['upper_arm.' + s]))
            for _ in range(6):
                dd = unit(d - ax * (d @ ax)); g = ax * sense; R = np.stack([g, dd, np.cross(g, dd)], 1) @ np.stack([g0, d0, np.cross(g0, d0)], 1).T
                a, j, e = reach('upper_arm.' + s, 'forearm.' + s, k, spot - R @ off, hint); d = unit(e - j)
            aim('upper_arm.' + s, 'forearm.' + s, a, j, e, hint); T[k] = R; S[k] = e - R @ self.head[k]; miss = max(miss, np.linalg.norm(e + R @ off - spot))
            # The forearm rolls part of the way with the fist, as a real one does.
            f = 'forearm.' + s; z = unit(e - j); x0 = T[f] @ g0; x1 = R @ g0; x0, x1 = unit(x0 - z * (x0 @ z)), unit(x1 - z * (x1 @ z)); q = np.arctan2(np.cross(x0, x1) @ z, x0 @ x1) * .6
            K = np.array([[0, -z[2], z[1]], [z[2], 0, -z[0]], [-z[1], z[0], 0]]); T[f] = (np.eye(3) + np.sin(q) * K + (1 - np.cos(q)) * K @ K) @ T[f]; S[f] = j - T[f] @ self.head[f]
        return T, S, miss

    def clip(self, name, seconds, keys, loop=False, layer=None, stand=None):
        """Every frame of a clip as (frames, bones, 3, 4) matrices from rest, in metres."""
        full = [(k[0], {**(stand or {}), **k[1]}, *k[2:]) for k in keys]
        tr = rig._tracks(full, seconds, loop, {k: self.head[k] for k in ('foot.L', 'foot.R')}); n = max(1, round(seconds * FPS)); out = []; worst = 0
        for f in range(n + 1):
            t = f / n * seconds; pose = rig._at(tr, t)
            if layer:
                for k, v in layer(t).items(): pose[k] = np.asarray(pose.get(k, self.head[k[3:]] if k.startswith('at:') else np.zeros(len(v))), float) + v
            T, S, miss = self.solve(pose); worst = max(worst, miss); out.append((T, S))
        if worst > .012: print(f'motion: {name}: a hand is {worst * 100:.1f} cm from its handle')
        self.trail(out, loop); M = np.zeros((n + 1, len(self.names), 3, 4))
        for f, (T, S) in enumerate(out):
            for i, k in enumerate(self.names): M[f, i, :, :3] = T[k]; M[f, i, :, 3] = S[k]
        if loop: M[-1] = M[0]
        return M

    def trail(self, frames, loop):
        """Springs: the free end of each hanging bone lags behind, swings through and settles."""
        dt = 1 / FPS / 4; state = {}; pull = np.zeros(3)
        for turn in range(3 if loop else 1):
            for f, (T, S) in enumerate(frames):
                if loop and turn and f == 0: continue
                for k, (freq, damp, wind) in self.swing.items():
                    p = self.parent[k]; ph = p if p not in self.swing else p; base = T[ph]; head = base @ self.head[k] + S[ph]; want = head + base @ (self.tail[k] - self.head[k]) * .35 + (self.tail[k] - self.head[k]) * .65
                    want = head + unit(want - head) * np.linalg.norm(self.tail[k] - self.head[k]); x, v = state.get(k, (want, np.zeros(3)))
                    gust = np.asarray(wind(f / FPS, len(frames) / FPS), float) if wind else pull; w = 2 * np.pi * freq
                    for _ in range(4): v = v + ((want + gust - x) * w * w - 2 * damp * w * v) * dt; x = x + v * dt
                    L = np.linalg.norm(self.tail[k] - self.head[k]); d = unit(x - head); x = head + d * L; state[k] = (x, v)
                    r0 = base @ unit(self.tail[k] - self.head[k]); T[k] = rig._between(r0, d) @ base; S[k] = head - T[k] @ self.head[k]

    def armature(self, scale):
        t = {k: (p, tuple(h * scale), tuple(q * scale)) for k, (p, h, q) in self.template.items()}; return rig.skeleton(t)

    def action(self, arm, name, M, scale, loop):
        """The matrices as a Blender action on the exported skeleton."""
        import bpy; from mathutils import Matrix
        rest = {b.name: np.array(b.matrix_local) for b in arm.data.bones}; vals = {k: np.zeros((len(M), 7)) for k in self.names}
        for f in range(len(M)):
            for i, k in enumerate(self.names):
                A = np.eye(4); A[:3] = M[f, i]; A[:3, 3] *= scale; p = self.parent[k]; B = np.eye(4)
                if p: B[:3] = M[f, self.names.index(p)]; B[:3, 3] *= scale
                loc, q, _ = Matrix(np.linalg.inv(B @ rest[k]) @ A @ rest[k]).decompose(); q = np.array(q)
                if f and q @ vals[k][f - 1, 3:] < 0: q = -q
                vals[k][f] = [*loc, *q]
        act = bpy.data.actions.new(name); act.use_fake_user = True; act['loop'] = loop; d = arm.animation_data_create(); d.action = act; d.action_slot = act.slots.new('OBJECT', arm.name)
        x = np.arange(len(M), dtype=float)
        for k, v in vals.items():
            for path, cols in (('location', range(3)), ('rotation_quaternion', range(3, 7))):
                for i, c in enumerate(cols):
                    fc = act.fcurve_ensure_for_datablock(arm, f'pose.bones["{k}"].{path}', index=i); fc.keyframe_points.add(len(M))
                    fc.keyframe_points.foreach_set('co', np.column_stack([x, v[:, c]]).reshape(-1)); fc.keyframe_points.foreach_set('interpolation', [1] * len(M)); fc.update()
        d.action = None; return act

def weights(ob, names):
    W = np.zeros((len(ob.data.vertices), len(names))); idx = {g.index: names.index(g.name) for g in ob.vertex_groups}
    for v in ob.data.vertices:
        for g in v.groups: W[v.index, idx[g.group]] = g.weight
    return W

def deform(P, W, M):
    """Points moved by one frame of matrices."""
    return np.einsum('vb,bij,vj->vi', W, M, np.concatenate([P, np.ones((len(P), 1))], 1))

def join(clips):
    """Clips hand over to idle, and start from it, with no jump: the last of the sway is eased into idle's first frame."""
    home = clips['idle'][0][0]
    def ease(M, f, w):
        X = M[f] * (1 - w) + home * w; U, _, Vt = np.linalg.svd(X[:, :, :3]); X[:, :, :3] = U @ Vt; M[f] = X
    for k in ('arrive', 'strike'):
        M = clips[k][0]; n = len(M) - 1
        for f in range(n + 1): ease(M, f, float(np.clip((f / n - .62) / .38, 0, 1) ** 2 * (3 - 2 * np.clip((f / n - .62) / .38, 0, 1))))
    for k in ('brace', 'strike'):
        for f, w in enumerate((1, .7, .35, .1)): ease(clips[k][0], f, w)
    return clips
