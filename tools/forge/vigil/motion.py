"""Poses and clips for figures in armour. The weapon leads: it is keyed in space, and each closed fist is turned so its
handle runs through it, then the arm bends to reach. Hanging cloth trails on springs. Curves come from ../rig.py.

A pose is {name: numbers}, in metres and degrees about the figure's own axes (x tips forward, y to its left, z turns left):
  "chest": (x, y, z)        a bone's turn; "move:hips": a shift
  "at:foot.L": (x, y, z)    where the ankle is; "foot.L" is then the foot's turn in space
  "weapon", "shield": (x, y, z, tip, lean, turn)   where the grip is, and its turn from upright
  "elbow.L", "knee.L": (x, y, z)   which way the joint points
  "flip.R": (degrees,)      rolls a fist about its forearm; 180 holds the handle the other way up
  "free.L": (0 to 1,)       lets go: the wrist is then at "at:hand.L", and "hand.L" turns it from the forearm's line
  "open.L": (0 to 1,)       straightens the fingers"""
import os, sys
import numpy as np
from mathutils import Matrix, Quaternion
sys.path.insert(1, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import rig
from kit import V, unit
import stature
from armour import SHOULDER, ELBOW, WRIST, HIP, KNEE, ANKLE, KNUCKLE, FINGER, hand_frame, grip_point

FPS = 30
BONES = {
    'root': (None, V(0, 0, 0), V(0, -.2, 0)), 'hips': ('root', V(0, 0, .93), V(0, 0, 1.03)), 'spine': ('hips', V(0, 0, 1.03), V(0, 0, 1.16)),
    'chest': ('spine', V(0, 0, 1.16), V(0, 0, 1.42)), 'neck': ('chest', V(0, 0, 1.42), V(0, -.01, 1.50)), 'head': ('neck', V(0, -.01, 1.50), V(0, -.03, 1.74)),
    'clavicle.L': ('chest', V(.04, .0, 1.385), SHOULDER), 'upper_arm.L': ('clavicle.L', SHOULDER, ELBOW), 'forearm.L': ('upper_arm.L', ELBOW, WRIST),
    'hand.L': ('forearm.L', WRIST, WRIST + .09 * unit(WRIST - ELBOW)), 'thigh.L': ('hips', HIP, KNEE), 'shin.L': ('thigh.L', KNEE, ANKLE), 'foot.L': ('shin.L', ANKLE, V(.235, -.11, .02)),
    'fingers.L': ('hand.L', KNUCKLE, FINGER), 'tips.L': ('fingers.L', FINGER, 2 * FINGER - KNUCKLE),
    'skirt.F': ('hips', V(0, -.15, .95), V(0, -.20, .50)), 'skirt.B': ('hips', V(0, .15, .95), V(0, .20, .50)),
}

# The body moves as a whip does: hips first, head last. Seconds ahead of the weapon and the feet, which keep the time.
SOLE = (V(.065, -.185, -.080), V(.015, -.195, -.080), V(-.01, .06, -.080))  # toes and heel from the ankle, which rises when the foot tips
EDGE = (V(0, -.09, -.81), V(.26, -.06, .35), V(-.26, -.06, .35))  # a shield's point and corners from its handle
LEAD = {'hips': .035, 'move:hips': .02, 'spine': .02, 'neck': -.02, 'head': -.04}
HANG = {'at:hand.L': V(.42, -.06, .92), 'at:hand.R': V(-.42, -.06, .92)}

def held(x, y, z, to, edge=(0, -1, 0)):
    """A weapon's key from the way it points and the way its edge (or a shield's face) looks: a place and a quaternion."""
    c = unit(V(*to)); b = V(*edge); b = -unit(b - c * (b @ c)); return (x, y, z, *Matrix(np.stack([np.cross(b, c), b, c], 1)).to_quaternion())

def curves(keys, seconds, loop, stand, turned):
    """Tracks for `at`. Whatever is in `turned` goes from key to key by the shortest turn, not axis by axis."""
    keys = [(k[0], dict(k[1]), *k[2:]) for k in keys]
    for w in turned:
        last = None
        for k in keys:
            q = np.array(k[1][w][3:] if len(k[1][w]) == 7 else Matrix(rig._turn(k[1][w][3:])).to_quaternion()); q = -q if last is not None and q @ last < 0 else q; last = q; k[1][w] = (*k[1][w][:3], *q)
    return rig._tracks(keys, seconds, loop, stand)

def at(tracks, t, seconds, loop, turned):
    """The pose at a time. Eases besides forge's: "snap" whips into the key, "over" shoots past it and comes back."""
    times, ease, tr = tracks; out = {}
    for n, (v, d) in tr.items():
        s = t + LEAD.get(n, 0) * (1 if loop else min(t / .10, 1)); s = s % seconds if loop else min(max(s, 0), seconds); i = int(np.clip(np.searchsorted(times, s, 'right') - 1, 0, max(len(times) - 2, 0)))
        if len(times) == 1: out[n] = v[0]; continue
        gap = times[i + 1] - times[i]; u = min(max((s - times[i]) / gap, 0), 1); how = ease[i + 1]
        if how is None: h = (2 * u**3 - 3 * u**2 + 1, u**3 - 2 * u**2 + u, -2 * u**3 + 3 * u**2, u**3 - u**2); x = h[0] * v[i] + h[1] * gap * d[i] + h[2] * v[i + 1] + h[3] * gap * d[i + 1]
        else:
            w = {'in': u**3, 'out': 1 - (1 - u)**3, 'linear': u, 'snap': u**5, 'over': 1 + 2.4 * (u - 1)**3 + 1.4 * (u - 1)**2}[how]; x = v[i] + (v[i + 1] - v[i]) * w
            if n in turned:  # a hand swings round the chest, not straight past it
                c = V(0, 0, 1.30); a, b = v[i][:3] - c, v[i + 1][:3] - c; la, lb = np.linalg.norm(a), np.linalg.norm(b)
                if la > .2 and lb > .2: x[:3] = c + unit(unit(a) * (1 - w) + unit(b) * w) * (la + (lb - la) * w)
        out[n] = x
    for n in turned: out[n] = (out[n][:3], np.array(Quaternion(unit(out[n][3:])).to_matrix()))
    return out

def shake(start, end, size=1.0):
    """A strained body trembles: a layer that fades in fast and out slowly."""
    def f(t):
        k = size * np.clip((t - start) / .05, 0, 1) * np.clip((end - t) / (.6 * (end - start)), 0, 1); a, b = np.sin(t * 71), np.sin(t * 53 + 1)
        return {'chest': (1.3 * k * a, 0, .9 * k * b), 'head': (1.6 * k * b, 0, 1.4 * k * a), 'weapon': (0, 0, .006 * k * b, 1.6 * k * a, 1.2 * k * b, 0)}
    return f

def spin(axis, a):
    x, y, z = unit(axis); K = np.array([[0, -z, y], [z, 0, -x], [-y, x, 0]]); return np.eye(3) + np.sin(a) * K + (1 - np.cos(a)) * K @ K

class Rig:
    """extra: more bones. holds: {'hand.R': ('weapon', place along the handle, +1 thumb up or -1 thumb down)}.
    grips: {'weapon': rest position of its handle, and the handle's direction}."""
    def __init__(self, extra, holds, grips, swing):
        b = {**BONES, **extra}
        for k in [k for k in b if k.endswith('.L')]:
            p, h, t = b[k]; f = V(-1, 1, 1); b[k[:-1] + 'R'] = (p[:-1] + 'R' if p and p.endswith('.L') else p, h * f, t * f)
        for k in b:
            if k not in grips and k.split('.')[0] not in ('rag', 'root', 'fingers', 'tips') and not k.endswith('.R'):
                p, h, t = b[k]; low = 'hand' if k.startswith('forearm') else k; b[k] = (p, stature.joint(k, h), stature.joint(low, t))
        for k in ('fingers.L', 'tips.L'): p, h, t = b[k]; b[k] = (p, stature.joint('hand', h), stature.joint('hand', t))
        for k in [k for k in b if k.endswith('.L')]: p, h, t = b[k]; q = b[k[:-1] + 'R']; b[k[:-1] + 'R'] = (q[0], h * V(-1, 1, 1), t * V(-1, 1, 1))
        self.names = []
        while len(self.names) < len(b): self.names += [k for k in b if k not in self.names and (b[k][0] is None or b[k][0] in self.names)]
        self.parent = {k: b[k][0] for k in b}; self.head = {k: b[k][1] for k in b}; self.tail = {k: b[k][2] for k in b}
        self.template = {k: v for k, v in b.items() if not k.endswith('.R')}; self.holds, self.grips, self.swing = holds, grips, swing; self.turned = [k for k in grips]
        M, o = hand_frame(); M = M / np.linalg.norm(M, axis=0); self.hand = {}
        for s, f in (('L', V(1, 1, 1)), ('R', V(-1, 1, 1))): self.hand['hand.' + s] = [M[:, 1] * f, M[:, 2] * f, (grip_point() - o) * f]

    def solve(self, pose):
        """Turn and shift of every bone from rest, and how far each fist is from the handle it holds."""
        T, S = {}, {}; miss = 0
        def follow(k, own=None):
            p = self.parent[k]; base, spot = (T[p], T[p] @ self.head[k] + S[p]) if p else (np.eye(3), self.head[k])
            if k in self.grips:
                g, T[k] = pose[k]; g = g + V(0, 0, stature.LIFT * np.clip((g[2] - .83) / .12, 0, 1)); S[k] = g - T[k] @ self.grips[k][0]
                if k == 'shield': S[k][2] -= min(0, *((g + T[k] @ p)[2] for p in EDGE))  # it stands or lies on the ground, never in it
                return
            T[k] = base @ rig._turn(pose.get(k, (0, 0, 0))) if own is None else own; S[k] = spot + pose.get('move:' + k, np.zeros(3)) - T[k] @ self.head[k]
        for k in self.names: follow(k)
        bent = {k: T[k].copy() for k in ('forearm.L', 'forearm.R')}; at = lambda k, x: T[k] @ x + S[k]
        def reach(up, lo, end, goal, hint):
            a = at(up, self.head[up]); one = np.linalg.norm(self.head[lo] - self.head[up]); two = np.linalg.norm(self.head[end] - self.head[lo])
            w = goal - a; far = np.clip(np.linalg.norm(w), abs(one - two) * 1.02, (one + two) * .998); w = unit(w); h = np.asarray(hint, float); h = unit(h - w * (h @ w))
            x = (one ** 2 - two ** 2 + far ** 2) / (2 * far); j = a + w * x + h * np.sqrt(max(one ** 2 - x ** 2, 0)); return a, j, a + w * far
        def aim(up, lo, a, j, e, hint):
            # Turn the whole bone frame: along the limb, and with its rest hinge facing the bend.
            for k, p, q, r0, r1 in ((up, a, j, self.head[up], self.head[lo]), (lo, j, e, self.head[lo], self.tail[lo])):
                z0, z1 = unit(r1 - r0), unit(q - p); own = rig._between(T[k] @ z0, z1) @ T[k]; T[k] = own; S[k] = p - own @ self.head[k]
        for s in 'LR':
            k = 'foot.' + s; T[k] = rig._turn(pose.get(k, (0, 0, 0))); sole = min((T[k] @ (p * V(1 if s == 'L' else -1, 1, 1)))[2] for p in SOLE); goal = np.asarray(pose.get('at:' + k, self.head[k]), float) + V(0, 0, (self.head[k][2] - ANKLE[2]) * ('at:' + k in pose)); goal[2] = max(goal[2], -sole); hint = pose.get('knee.' + s, (.28 if s == 'L' else -.28, -1, 0))
            a, j, e = reach('thigh.' + s, 'shin.' + s, k, goal, hint); aim('thigh.' + s, 'shin.' + s, a, j, e, hint)
            S[k] = e - T[k] @ self.head[k]
        led = set()
        for k, (what, along, sense) in self.holds.items():
            s = k[-1]; g0, d0, off = self.hand[k]; pos, axis = self.grips[what]; ax = T[what] @ axis; spot = at(what, pos) + ax * pose.get('slide:' + k, (along,))[0]
            hint = pose.get('elbow.' + s, (.5 if s == 'L' else -.5, .55, -1)); free = float(pose.get('free.' + s, (0,))[0]); roll = np.radians(pose.get('flip.' + s, (0,))[0]); d = unit(spot - at('upper_arm.' + s, self.head['upper_arm.' + s]))
            for _ in range(6):
                dd = unit(d - ax * (d @ ax)); g = ax * sense; g = g * np.cos(roll) + np.cross(dd, g) * np.sin(roll); R = np.stack([g, dd, np.cross(g, dd)], 1) @ np.stack([g0, d0, np.cross(g0, d0)], 1).T
                a, j, e = reach('upper_arm.' + s, 'forearm.' + s, k, spot - R @ off, hint); d = unit(e - j)
            if free > 0:
                a, j, own = reach('upper_arm.' + s, 'forearm.' + s, k, e * (1 - free) + np.asarray(pose.get('at:' + k, HANG['at:' + k]), float) * free, hint)
                loose = rig._between(bent['forearm.' + s] @ unit(self.head[k] - self.head['forearm.' + s]), unit(own - j)) @ bent['forearm.' + s] @ rig._turn(pose.get(k, (0, 0, 0)))
                U, _, Vt = np.linalg.svd(R * (1 - free) + loose * free); R = U @ Vt; e = own
            aim('upper_arm.' + s, 'forearm.' + s, a, j, e, hint); T[k] = R; S[k] = e - R @ self.head[k]; gap = e + R @ off - spot
            if free == 0 and what not in led: S[what] = S[what] + gap; led.add(what)  # out of reach: the weapon stays in the leading fist
            elif free == 0: miss = max(miss, np.linalg.norm(gap))
            # The forearm rolls part of the way with the fist, as a real one does.
            f = 'forearm.' + s; z = unit(e - j); x0 = T[f] @ g0; x1 = R @ g0; x0, x1 = unit(x0 - z * (x0 @ z)), unit(x1 - z * (x1 @ z)); q = np.arctan2(np.cross(x0, x1) @ z, x0 @ x1) * .6
            K = np.array([[0, -z[2], z[1]], [z[2], 0, -z[0]], [-z[1], z[0], 0]]); T[f] = (np.eye(3) + np.sin(q) * K + (1 - np.cos(q)) * K @ K) @ T[f]; S[f] = j - T[f] @ self.head[f]
        for s, m in (('L', 1), ('R', -1)):
            w = float(pose.get('open.' + s, (0,))[0]); axis = self.hand['hand.' + s][0] * m
            for k, a in (('fingers.' + s, 48), ('tips.' + s, 100)): follow(k); T[k] = T[self.parent[k]] @ spin(axis, np.radians(a * w)); S[k] = T[self.parent[k]] @ self.head[k] + S[self.parent[k]] - T[k] @ self.head[k]
        for k in self.names:
            if k == 'rag': follow(k)
        return T, S, miss

    def clip(self, name, seconds, keys, loop=False, layer=None, stand=None):
        """Every frame of a clip as (frames, bones, 3, 4) matrices from rest, in metres."""
        full = [(k[0], {**(stand or {}), **k[1]}, *k[2:]) for k in keys]
        tr = curves(full, seconds, loop, {k: self.head[k] for k in ('foot.L', 'foot.R')} | {k[3:]: v for k, v in HANG.items()}, self.turned); n = max(1, round(seconds * FPS)); out = []; worst = (0, 0)
        for f in range(n + 1):
            t = f / n * seconds; pose = at(tr, t, seconds, loop, self.turned)
            if layer:
                for k, v in layer(t).items():
                    if k in self.turned: pose[k] = (pose[k][0] + v[:3], rig._turn(v[3:]) @ pose[k][1]); continue
                    pose[k] = np.asarray(pose.get(k, self.head[k[3:]] if k.startswith('at:') else np.zeros(len(v))), float) + v
            T, S, miss = self.solve(pose); worst = max(worst, (miss, t)); out.append((T, S))
        if worst[0] > .012: print(f'motion: {name}: a hand is {worst[0] * 100:.1f} cm from its handle at {worst[1]:.2f} s')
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
                    want = head + unit(self.clear(k, want - head, T, ph)) * np.linalg.norm(self.tail[k] - self.head[k]); x, v = state.get(k, (want, np.zeros(3)))
                    gust = np.asarray(wind(f / FPS, len(frames) / FPS), float) if wind else pull; w = 2 * np.pi * freq
                    for _ in range(4): v = v + ((want + gust - x) * w * w - 2 * damp * w * v) * dt; x = x + v * dt
                    L = np.linalg.norm(self.tail[k] - self.head[k]); d = unit(self.clear(k, x - head, T, ph)); d = self.above(head, d, L, .01 if k == 'rag' else .08, .16 * k.startswith(('cloak', 'drape'))); x = head + d * L; state[k] = (x, v)
                    r0 = base @ unit(self.tail[k] - self.head[k]); T[k] = rig._between(r0, d) @ base; S[k] = head - T[k] @ self.head[k]

    def clear(self, k, d, T, parent):
        """Keeps hanging cloth off the body: a skirt goes out over a raised thigh, a cape stays behind the back."""
        kind = k.split('.')[0]
        if kind == 'skirt':
            B = T['hips']; q = B.T @ d; sign = -1 if k == 'skirt.F' else 1
            f = [np.arctan2(sign * u[1], -u[2]) for u in (B.T @ T['thigh.' + s] @ unit(self.head['shin.' + s] - self.head['thigh.' + s]) for s in 'LR')]
            least = (sum(f) / 2 + max(f)) / 2 + .10; now = np.arctan2(sign * q[1], -q[2])
            if now < least: n = np.hypot(q[1], q[2]); q = V(q[0], sign * n * np.sin(least), -n * np.cos(least))
            return B @ q
        if kind in ('cape', 'cloak'):
            B = T['chest']; q = B.T @ d; q[1] = max(q[1], .10 * np.linalg.norm(d)); return B @ q
        return d

    def above(self, head, d, L, floor, wide):
        """The free end lies on the ground instead of going through it."""
        low = (floor - head[2]) / L / 1.3  # the hem hangs lower than the bone, and a wide cloth's edges lower still when it lies
        low += wide * np.sqrt(max(1 - low * low, 0)) / L / 1.3 if low > -1 else 0
        if d[2] >= low: return d
        low = min(low, .6); flat = V(d[0], d[1], 0); flat = flat if np.linalg.norm(flat) > 1e-3 else V(0, 1, 0); return unit(flat) * np.sqrt(1 - low * low) + V(0, 0, low)

    def armature(self, scale):
        t = {k: (p, tuple(h * scale), tuple(q * scale)) for k, (p, h, q) in self.template.items()}; return rig.skeleton(t)

    def action(self, arm, name, M, scale, loop):
        """The matrices as a Blender action on the exported skeleton."""
        import bpy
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

def join(R, clips):
    """Keys begin and end in the stand, but cloth still swings there: it is eased into the way it hangs in idle. petrify and die
    keep their last pose, and wake starts in petrify's."""
    home = clips['idle'][0][0]; index = {k: i for i, k in enumerate(R.names)}
    def ease(M, f, w, to):
        for k in R.names:
            if k not in R.swing: continue
            i, p = index[k], index[R.parent[k]]; goal = M[f, p, :, :3] @ to[p, :, :3].T @ to[i, :, :3]; U, _, Vt = np.linalg.svd(M[f, i, :, :3] * (1 - w) + goal * w)
            head = M[f, p, :, :3] @ R.head[k] + M[f, p, :, 3]; M[f, i, :, :3] = U @ Vt; M[f, i, :, 3] = head - M[f, i, :, :3] @ R.head[k]
    for k, (M, loop) in clips.items():
        if loop: continue
        n = len(M) - 1; tail = min(.38 * n, 12)
        if k not in ('brace', 'petrify', 'die'):
            for f in range(n + 1): u = float(np.clip((f - n + tail) / tail, 0, 1)); ease(M, f, u * u * (3 - 2 * u), home)
        if k != 'arrive':
            for f, w in enumerate((1, .7, .35, .1)): ease(M, f, w, clips['petrify'][0][-1] if k == 'wake' else home)
    return clips
