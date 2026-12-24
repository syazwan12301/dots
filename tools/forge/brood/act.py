"""Acting for the monsters. Turns a few key poses into every frame, with what a body adds by itself: loose parts drag behind and swing on,
stone climbs from the feet, and a fallen body lies on the ground."""
import numpy as np

FPS = 30


def smooth(a, b, t):
    u = np.clip((t - a) / (b - a), 0, 1); return u * u * (3 - 2 * u)


def swell(a, b, c, d):
    """0 before a, 1 from b to c, 0 after d."""
    return lambda t: smooth(a, b, t) * (1 - smooth(c, d, t))


class Stage:
    """`home` is added to every pose. `loose`: {bone: (swings a second, damping, drag, bones it hangs from)}."""

    def __init__(self, rig, arm, home, loose):
        self.rig, self.arm, self.home, self.loose, self.mesh = rig, arm, {k: np.array(v, float) for k, v in home.items()}, loose, None
        self.trunk = ('hips', 'spine', 'chest', 'clavicle.L', 'clavicle.R')      # what a fallen body lies on

    def play(self, name, seconds, keys, loop=False, layer=None, freeze=None, free=(), floor=None):
        """`layer(t)` is added on top. `freeze`: {bone: when it is stone}; the keys end at the last of them. `free`: loose parts that the keys hold in
        this clip. `floor`: from this moment the body lies on the ground."""
        frames = round(seconds * FPS); times = np.arange(frames + 1) / frames * seconds
        tracks = self.rig._tracks(keys, seconds, loop, {})
        value = {n: np.array([self.rig._at(tracks, t)[n] for t in times]) for n in tracks[2]}
        if freeze:
            last = max(freeze.values())
            for n in value:
                end = freeze.get(n.split(':')[-1], last)
                value[n] = np.array([self.rig._at(tracks, min(t * last / end, last))[n] if end > 0 else value[n][0] for t in times])
        for n, (hz, damp, drag, hangs) in self.loose.items():
            if n in value and n not in free and not freeze: value[n] = self._swing(value[n], sum(value[h] for h in hangs), hz, damp, drag, loop)
        for i, t in enumerate(times):
            for n, v in (layer(t) if layer else {}).items():
                if freeze and n in freeze: v = np.array(v) * (1 - smooth(freeze[n] - .08, freeze[n], t))
                value[n][i] = value[n][i] + v
        for n, v in self.home.items(): value[n] = value[n] + v
        make = lambda: self.rig.clip(self.arm, name, seconds, [(t, {n: v[i] for n, v in value.items()}, 'linear') for i, t in enumerate(times)], loop=loop)
        action = make()
        if floor is not None:
            if self.mesh is None: raise ValueError(f'{name} needs the body to lie on the ground: use finish.py --nobake, not reclip.py')
            # the trunk comes to lie on the ground; paws and hands only never go into it
            for _ in range(5):
                low = self._lowest(action); trunk = np.minimum(low.pop('move:hips'), low.pop('under') + .025); lies = times >= floor
                value['move:hips'][:, 2] -= np.where(lies, trunk + .004, np.minimum(trunk + .004, 0))
                for n in low.keys() & value.keys(): value[n][:, 2] -= np.minimum(low[n] + .004, 0)
                self.rig.bpy.data.actions.remove(action); action = make()
        elif self.mesh is not None and 'at:hand.L' not in value:
            for _ in range(4):      # a fist that meets the ground holds the body up
                low = self._lowest(action); under = np.minimum(np.minimum(low['at:hand.L'], low['at:hand.R']) + .004, 0)
                if under.min() > -.006: break
                value['move:hips'][:, 2] -= under; self.rig.bpy.data.actions.remove(action); action = make()
        return action

    def _swing(self, v, hangs, hz, damp, drag, loop):
        """A spring that follows the keys: late when they start, past them when they stop."""
        n = len(v); lead = np.gradient(hangs, 1 / FPS, axis=0); goal = v - drag * lead; w = 2 * np.pi * hz; x, s, out = goal[0].copy() if loop else v[0].copy(), np.zeros(3), []
        for turn in range(3 if loop else 1):
            out = []
            for i in range(n):
                out.append(x.copy()); a = goal[i]; b = goal[min(i + 1, n - 1)]
                for k in range(8):
                    s += (w * w * (a + (b - a) * k / 8 - x) - 2 * damp * w * s) / (FPS * 8); x = x + s / (FPS * 8)
            if loop: x = out[-1].copy()
        out = np.array(out)
        if loop: out[-1] = out[0]; return out
        end = smooth(.72 * n, n - 1, np.arange(n))[:, None]; return out * (1 - end) + v * end

    def _lowest(self, action):
        """Height of the lowest corner in each frame, of the trunk and of every limb that reaches for a spot."""
        bpy, arm = self.rig.bpy, self.arm; o = self.mesh
        if not hasattr(self, 'skin'):
            names = [g.name for g in o.vertex_groups]; t = np.zeros((len(o.data.vertices), len(names)))
            for p in o.data.vertices:
                for g in p.groups: t[p.index, g.group] = g.weight
            most = np.array(names)[t.argmax(1)]; part = {'at:' + e + k: np.isin(most, [b + k for b in bones]) for e, bones in (('hand', ('forearm', 'hand', 'fingers')), ('foot', ('shin', 'foot', 'toes'))) for k in ('.L', '.R')}
            part['move:hips'] = np.isin(most, self.trunk); part['under'] = np.isin(most, ('upper_arm.L', 'upper_arm.R', 'thigh.L', 'thigh.R'))
            self.skin = names, t / np.maximum(t.sum(1, keepdims=True), 1e-9), np.array([(*p.co, 1) for p in o.data.vertices]), [np.linalg.inv(np.array(arm.data.bones[b].matrix_local)) for b in names], part
        names, t, co, rest, part = self.skin; d = arm.animation_data_create(); d.action = action; d.action_slot = action.slots[0]; out = {n: [] for n in part}
        for f in range(int(action.frame_range[1]) + 1):
            bpy.context.scene.frame_set(f)
            up = np.stack([(np.array(arm.pose.bones[b].matrix) @ r)[2] for b, r in zip(names, rest)]); z = ((co @ up.T) * t).sum(1)
            for n, v in part.items(): out[n].append(z[v].min())
        d.action = None; return {n: np.array(v) for n, v in out.items()}
