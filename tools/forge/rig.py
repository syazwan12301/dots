"""One skeleton, weights and clips for every fighter. Works without a window.

Blender's axes: z up, the figure faces -y, its left is +x. Poses turn bones about the figure's own axes, in degrees:
x tips the top of a bone forward (so a hanging arm swings back), y tips it to the figure's left, z turns it to its left.
"""
import json
import math

import bpy
import numpy as np
from mathutils import Matrix

FPS = 30


def reset():
    """An empty scene at the game's frame rate."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.fps = FPS
    scene.render.threads_mode, scene.render.threads = "FIXED", 2
    return scene


# MARK: - Skeletons

# Joints of a standing man 1 tall, arms slightly away from the body: (parent, head, tail). Left side only.
HUMANOID = {
    "root": (None, (0, 0, 0), (0, -0.1, 0)),
    "hips": ("root", (0, 0, 0.53), (0, 0, 0.60)),
    "spine": ("hips", (0, 0, 0.60), (0, 0, 0.70)),
    "chest": ("spine", (0, 0, 0.70), (0, 0.005, 0.82)),
    "neck": ("chest", (0, 0.005, 0.82), (0, -0.005, 0.87)),
    "head": ("neck", (0, -0.005, 0.87), (0, -0.01, 1.0)),
    "jaw": ("head", (0, -0.015, 0.89), (0, -0.06, 0.87)),
    "clavicle.L": ("chest", (0.015, -0.01, 0.805), (0.095, 0.005, 0.80)),
    "upper_arm.L": ("clavicle.L", (0.095, 0.005, 0.80), (0.175, 0.015, 0.64)),
    "forearm.L": ("upper_arm.L", (0.175, 0.015, 0.64), (0.235, -0.015, 0.495)),
    "hand.L": ("forearm.L", (0.235, -0.015, 0.495), (0.255, -0.03, 0.44)),
    "fingers.L": ("hand.L", (0.255, -0.03, 0.44), (0.265, -0.045, 0.39)),
    "thumb.L": ("hand.L", (0.238, -0.03, 0.475), (0.235, -0.06, 0.44)),
    "prop.L": ("hand.L", (0.25, -0.04, 0.445), (0.25, -0.14, 0.445)),
    "thigh.L": ("hips", (0.05, 0, 0.52), (0.055, -0.01, 0.285)),
    "shin.L": ("thigh.L", (0.055, -0.01, 0.285), (0.06, 0.015, 0.05)),
    "foot.L": ("shin.L", (0.06, 0.015, 0.05), (0.062, -0.06, 0.012)),
    "toes.L": ("foot.L", (0.062, -0.06, 0.012), (0.063, -0.10, 0.01)),
}

# The same names on four legs: the front legs are the arms. 0.6 tall at the shoulder, 1 long.
QUADRUPED = {
    "root": (None, (0, 0, 0), (0, -0.1, 0)),
    "hips": ("root", (0, 0.30, 0.52), (0, 0.18, 0.54)),
    "spine": ("hips", (0, 0.18, 0.54), (0, 0.0, 0.56)),
    "chest": ("spine", (0, 0.0, 0.56), (0, -0.20, 0.58)),
    "neck": ("chest", (0, -0.20, 0.58), (0, -0.34, 0.66)),
    "head": ("neck", (0, -0.34, 0.66), (0, -0.52, 0.62)),
    "jaw": ("head", (0, -0.36, 0.62), (0, -0.50, 0.56)),
    "clavicle.L": ("chest", (0.03, -0.12, 0.60), (0.10, -0.17, 0.52)),
    "upper_arm.L": ("clavicle.L", (0.10, -0.17, 0.52), (0.12, -0.10, 0.31)),
    "forearm.L": ("upper_arm.L", (0.12, -0.10, 0.31), (0.12, -0.17, 0.08)),
    "hand.L": ("forearm.L", (0.12, -0.17, 0.08), (0.12, -0.24, 0.02)),
    "fingers.L": ("hand.L", (0.12, -0.24, 0.02), (0.12, -0.29, 0.01)),
    "thigh.L": ("hips", (0.08, 0.28, 0.50), (0.12, 0.20, 0.30)),
    "shin.L": ("thigh.L", (0.12, 0.20, 0.30), (0.12, 0.34, 0.12)),
    "foot.L": ("shin.L", (0.12, 0.34, 0.12), (0.12, 0.28, 0.02)),
    "toes.L": ("foot.L", (0.12, 0.28, 0.02), (0.12, 0.22, 0.01)),
    "tail.1": ("hips", (0, 0.32, 0.52), (0, 0.48, 0.48)),
    "tail.2": ("tail.1", (0, 0.48, 0.48), (0, 0.64, 0.40)),
}


def skeleton(template, height=1.0, move=None, extra=None, leave_out=(), name="rig"):
    """Builds an armature. `move`: {bone: (head, tail)} or a function (x, y, z) -> (x, y, z), both in final units and for the
    left side; the right side mirrors it. `extra`: {bone: (parent, head, tail)}; one ending in .L gets a twin."""
    bones = {k: (p, tuple(np.array(h) * height), tuple(np.array(t) * height)) for k, (p, h, t) in template.items()}
    if callable(move):
        bones = {k: (p, tuple(move(*h)), tuple(move(*t))) for k, (p, h, t) in bones.items()}
    elif move:
        bones.update({k: (bones[k][0], *move[k]) for k in move})
    bones.update(extra or {})
    bones = {k: v for k, v in bones.items() if k not in leave_out}
    for k in [k for k in bones if k.endswith(".L")]:
        parent, head, tail = bones[k]
        other = parent[:-1] + "R" if parent and parent.endswith(".L") else parent
        bones[k[:-1] + "R"] = (other, (-head[0], *head[1:]), (-tail[0], *tail[1:]))
    if len(bones) > 40:
        raise ValueError(f"{len(bones)} bones; 40 is the most")

    data = bpy.data.armatures.new(name)
    ob = bpy.data.objects.new(name, data)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode="EDIT")
    made, waiting = {}, dict(bones)
    while waiting:
        ready = [k for k, (p, _, _) in waiting.items() if p is None or p in made]
        if not ready:
            raise ValueError(f"no parent for {list(waiting)}")
        for k in ready:
            parent, head, tail = waiting.pop(k)
            bone = made[k] = data.edit_bones.new(k)
            bone.head, bone.tail = head, tail
            bone.parent = made.get(parent)
    bpy.ops.object.mode_set(mode="OBJECT")
    for bone in ob.pose.bones:
        bone.rotation_mode = "QUATERNION"

    # Which limbs can reach for a spot, and which way each one bends when it is straight.
    limbs = {}
    for end, upper, lower, bend in (("foot", "thigh", "shin", -1), ("hand", "upper_arm", "forearm", 1)):
        for side in ".L", ".R":
            if end + side in made:
                limbs[end + side] = [upper + side, lower + side, bend]
    ob["limbs"] = json.dumps(limbs)
    ob["planted"] = json.dumps([k for k in limbs if k.startswith("foot") or "tail.1" in bones or template is QUADRUPED])
    return ob


# MARK: - Weights

def bind(ob, armature, skip=("root", "prop.L", "prop.R", "jaw"), smooth=1):
    """Soft weights from the bones near each part. `skip`: bones that must not pull at this mesh."""
    bones = [b for b in armature.data.bones if b.name not in skip]
    was = {b.name: b.use_deform for b in armature.data.bones}
    for b in armature.data.bones:
        b.use_deform = b.name not in skip
    ob.vertex_groups.clear()
    for other in bpy.context.selected_objects:
        other.select_set(False)
    ob.select_set(True)
    armature.select_set(True)
    bpy.context.view_layer.objects.active = armature
    try:
        bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    except RuntimeError:
        pass
    for b in armature.data.bones:
        b.use_deform = was[b.name]

    names = [b.name for b in bones]
    into = {g.index: names.index(g.name) for g in ob.vertex_groups if g.name in names}
    table = np.zeros((len(ob.data.vertices), len(names)))
    for v in ob.data.vertices:
        for g in v.groups:
            if g.group in into:
                table[v.index, into[g.group]] = g.weight
    # Blender's heat method gives up on parts that aren't closed. Distance does for those.
    lost = table.sum(1) < 0.05
    if lost.any():
        table[lost] = _near(ob, armature, bones)[lost]
        print(f"rig: {ob.name}: {int(lost.sum())} of {len(lost)} vertices weighted by distance")
    edges = np.empty(len(ob.data.edges) * 2, int)
    ob.data.edges.foreach_get("vertices", edges)
    a, b = edges.reshape(-1, 2).T
    for _ in range(smooth):
        total, count = table.copy(), np.ones(len(table))
        np.add.at(total, a, table[b])
        np.add.at(total, b, table[a])
        np.add.at(count, a, 1)
        np.add.at(count, b, 1)
        table = total / count[:, None]
    _store(ob, names, apart(names, table))
    if not any(m.type == "ARMATURE" for m in ob.modifiers):
        ob.modifiers.new("rig", "ARMATURE").object = armature
    return ob


def apart(names, table, stray=0.15):
    """An arm and a leg never share skin, but a hand that hangs beside a foot at rest pulls at it a little, and stretches it later."""
    arm, leg = (np.array([n.split(".")[0] in part for n in names]) for part in
                (("upper_arm", "forearm", "hand", "fingers", "thumb"), ("thigh", "shin", "foot", "toes")))
    table = np.array(table, float)
    a, b = table[:, arm].sum(1), table[:, leg].sum(1)
    table[np.ix_((a < b) & (a < stray), arm)] = 0
    table[np.ix_((b < a) & (b < stray), leg)] = 0
    return table


def _near(ob, armature, bones):
    co = np.array([ob.matrix_world @ v.co for v in ob.data.vertices])
    out = np.zeros((len(co), len(bones)))
    for i, bone in enumerate(bones):
        a, b = (np.array(armature.matrix_world @ p) for p in (bone.head_local, bone.tail_local))
        along = np.clip((co - a) @ (b - a) / max((b - a) @ (b - a), 1e-9), 0, 1)
        away = np.linalg.norm(co - (a + along[:, None] * (b - a)), axis=1)
        out[:, i] = 1 / (away + 0.004) ** 4
    return out / out.sum(1, keepdims=True)


def _store(ob, names, table):
    """Keeps the four strongest weights of each vertex."""
    order = np.argsort(-table, axis=1)[:, :4]
    top = np.take_along_axis(table, order, 1)
    top /= np.maximum(top.sum(1, keepdims=True), 1e-9)
    ob.vertex_groups.clear()
    groups = [ob.vertex_groups.new(name=n) for n in names]
    for v in range(len(table)):
        for k in range(order.shape[1]):
            if top[v, k] > 0.01:
                groups[order[v, k]].add([v], float(top[v, k]), "REPLACE")


def bind_rigid(ob, armature, bone):
    """The whole mesh follows one bone: helmets, plates, weapons, horns."""
    _store(ob, [bone], np.ones((len(ob.data.vertices), 1)))
    if not any(m.type == "ARMATURE" for m in ob.modifiers):
        ob.modifiers.new("rig", "ARMATURE").object = armature
    return ob


# MARK: - Clips

def _turn(degrees):
    x, y, z = (math.radians(a) for a in degrees)
    return np.array((Matrix.Rotation(z, 3, "Z") @ Matrix.Rotation(y, 3, "Y") @ Matrix.Rotation(x, 3, "X")))


def _between(a, b):
    """The shortest turn from one direction to another."""
    a, b = a / np.linalg.norm(a), b / np.linalg.norm(b)
    axis, c = np.cross(a, b), float(a @ b)
    if c < -0.9999:
        axis = np.cross(a, [1, 0, 0]) if abs(a[0]) < 0.9 else np.cross(a, [0, 1, 0])
        axis /= np.linalg.norm(axis)
        return 2 * np.outer(axis, axis) - np.eye(3)
    k = np.array([[0, -axis[2], axis[1]], [axis[2], 0, -axis[0]], [-axis[1], axis[0], 0]])
    return np.eye(3) + k + k @ k / (1 + c)


def _tracks(keys, seconds, loop, stand):
    """One smooth curve through the keys for each thing they move. No overshoot."""
    times = [k[0] for k in keys]
    if times[0] != 0 or any(b <= a for a, b in zip(times, times[1:])):
        raise ValueError("keys start at 0 and go forward in time")
    poses = [dict(k[1]) for k in keys]
    ease = [k[2] if len(k) > 2 else None for k in keys]
    if loop:
        if times[-1] < seconds:
            times.append(seconds)
            poses.append(dict(poses[0]))
            ease.append(None)
        poses[-1] = dict(poses[0])
    names = sorted({n for p in poses for n in p if not n.startswith("grip:")})
    times = np.array(times, float)
    out = {}
    for n in names:
        missing = stand.get(n[3:]) if n.startswith("at:") else (0, 0, 0)
        got = [p.get(n, missing) for p in poses]
        if any(g is None for g in got):
            raise ValueError(f"{n} must be in every key of the clip, or in none")
        v = np.array(got, float)
        slope = np.diff(v, axis=0) / np.diff(times)[:, None]
        tangent = np.zeros_like(v)
        if len(times) > 2:
            a, b = slope[:-1], slope[1:]
            with np.errstate(divide="ignore", invalid="ignore"):
                tangent[1:-1] = np.where(a * b > 0, 2 * a * b / (a + b), 0)
        if loop and len(times) > 1:
            a, b = slope[-1], slope[0]
            with np.errstate(divide="ignore", invalid="ignore"):
                tangent[0] = tangent[-1] = np.where(a * b > 0, 2 * a * b / (a + b), 0)
        out[n] = (v, tangent)
    return times, ease, out


# How a pose is reached, from 0 to 1. All start at 0 and end at 1; "over" and "settle" go past it on the way.
EASES = {
    "linear": lambda u: u,
    "in": lambda u: u**3,                       # gathers speed until the key: a blow
    "out": lambda u: 1 - (1 - u) ** 3,          # fast, then slows down into it: a landing, an exertion
    "whip": lambda u: u**5,                     # hangs, then is there almost at once: a heavy weapon, a jaw that snaps shut
    "burst": lambda u: 1 - (1 - u) ** 5,        # there almost at once, then creeps on: a roar that breaks out
    "heavy": lambda u: u * u * (3 - 2 * u) * (0.35 + 0.65 * u),      # something huge that is slow to get going and slow to stop
    "over": lambda u: 1 + 2.7 * (u - 1) ** 3 + 1.7 * (u - 1) ** 2,   # a tenth too far, and back
    "settle": lambda u: 1 - math.exp(-6 * u) * math.cos(9.5 * u) * (1 - u),  # swings about the pose and comes to rest
    "stay": lambda u: 0.0 if u < 1 else 1.0,    # doesn't move until the key
}


def _at(tracks, t):
    times, ease, curves = tracks
    i = int(np.clip(np.searchsorted(times, t, "right") - 1, 0, max(len(times) - 2, 0)))
    if len(times) == 1:
        return {n: v[0] for n, (v, _) in curves.items()}
    gap = times[i + 1] - times[i]
    u = min(max((t - times[i]) / gap, 0), 1)
    how = ease[i + 1]
    if how:
        w = EASES[how](u)
        return {n: v[i] + (v[i + 1] - v[i]) * w for n, (v, _) in curves.items()}
    h = (2 * u**3 - 3 * u**2 + 1, u**3 - 2 * u**2 + u, -2 * u**3 + 3 * u**2, u**3 - u**2)
    return {n: h[0] * v[i] + h[1] * gap * d[i] + h[2] * v[i + 1] + h[3] * gap * d[i + 1] for n, (v, d) in curves.items()}


# MARK: - Things to lay over a pose. Each returns a pose for a time, so they go into a clip's `layer`.

def layers(*parts):
    """Several of these at once: `layer=layers(breath(3.6), tremble(.4, 1.1))`."""
    def both(t):
        out = {}
        for part in parts:
            for n, v in part(t).items():
                out[n] = np.asarray(out.get(n, (0, 0, 0)), float) + v
        return out
    return both


def swell(t, start, end, rise=0.08, fall=0.25):
    """0, up to 1 at `start` (it takes `rise` seconds from there), 1 until `end`, then 0 again. For layers of your own."""
    up, down = (min(max(x, 0), 1) for x in ((t - start) / max(rise, 1e-6), (end + fall - t) / max(fall, 1e-6)))
    return up * up * (3 - 2 * up) * down * down * (3 - 2 * down)


def breath(every, depth=1.0, phase=0.0):
    """Chest, shoulders and head breathe, one after another. In a loop, `every` has to go into its length a whole number of
    times. Nothing alive holds quite still, so lay it over holds as well."""
    def pose(t):
        a, b, c = (depth * math.sin(math.tau * (t / every + phase) - lag) for lag in (0, 0.5, 0.9))
        return {"chest": (-1.7 * a, 0, 0), "spine": (-0.6 * a, 0, 0), "clavicle.L": (0, -2.2 * b, 0), "clavicle.R": (0, 2.2 * b, 0),
                "head": (1.3 * c, 0, 0), "move:hips": (0, 0, 0.004 * a)}
    return pose


def tremble(start, end, degrees=1.0, bones=("spine", "chest", "head", "forearm.L", "forearm.R"), hertz=9.0, rise=0.1, fall=0.25):
    """Strain: small quick shivers that no two bones share. `bones`: names, or {name: share of `degrees`}."""
    shares = bones if isinstance(bones, dict) else {n: 1.0 for n in bones}

    def pose(t):
        w = degrees * swell(t, start, end, rise, fall)
        if w <= 0:
            return {}
        # Three rates that never line up, all well under half the frame rate.
        wave = lambda i, j: sum(math.sin(math.tau * hertz * k * t + 2.4 * i + 1.7 * j + 5 * k) for k in (0.61, 0.83, 1.07)) / 2
        return {n: np.array([wave(i, 0), 0.6 * wave(i, 1), 0.8 * wave(i, 2)]) * w * share for i, (n, share) in enumerate(shares.items())}
    return pose


def voice(start, end, open=24.0, head=1.6, chest=1.0, hertz=8.0, rise=0.1):
    """A roar: the jaw breaks open at `start`, flutters with the voice, sags as the breath runs out and shuts after `end`. The
    head and chest shake with it. `open`: degrees; 0 for someone in a helmet."""
    def pose(t):
        w = swell(t, start - rise * 0.6, end, rise, 0.35)
        if w <= 0:
            return {}
        left = 1 - 0.3 * min(max((t - start) / max(end - start, 1e-6), 0), 1)
        a, b, c = (math.sin(math.tau * hertz * k * t + 2 * k) for k in (1, 0.79, 0.57))
        out = {"head": np.array([head * 0.6 * a, 0.3 * head * c, head * b]) * w, "chest": np.array([0.5 * b, 0, 0.3 * c]) * chest * w}
        if open:
            out["jaw"] = np.array([open * (left + 0.07 * a + 0.05 * b) * w, 0, 0])
        return out
    return pose


def spring(hertz=2.2, damping=0.35, stiff=0.0, wind=None):
    """How something hangs on behind, for a clip's `springs`: cloaks about 1.6 Hz, tails 2, spines and loose plates 5 to 8.
    `damping`: 0.15 swings for long, 1 doesn't swing. `stiff`: 0 hangs down like cloth, 1 keeps its direction on the body, like a
    spine or a held tail. `wind(t)`: a push (x, y, z), small numbers such as 0.02."""
    return {"hertz": hertz, "damping": damping, "stiff": stiff, "wind": wind}


def _trail(made, bones, springs, loop, floor):
    """The loose end of each springy bone lags behind, swings through and settles; the bones below come along."""
    head = {b.name: np.array(b.head_local) for b in bones}
    tail = {b.name: np.array(b.tail_local) for b in bones}
    parent = {b.name: b.parent.name if b.parent else None for b in bones}
    loose = [b.name for b in bones if b.name in springs or any(p.name in springs for p in b.parent_recursive)]
    # Each one's own turn against its parent, before anything swings.
    own = [{n: (turn[parent[n]].T if parent[n] else np.eye(3)) @ turn[n] for n in loose} for turn, _ in made]
    steps, state = 8, {}
    # A loop goes round until its swing repeats.
    for lap in range(4 if loop else 1):
        for f, (turn, shift) in enumerate(made):
            if loop and lap and not f:
                continue
            for n in loose:
                p = parent[n]
                base, spot = (turn[p], turn[p] @ head[n] + shift[p]) if p else (np.eye(3), head[n])
                keyed = base @ own[f][n]
                if n in springs:
                    how, bone = springs[n], tail[n] - head[n]
                    long = np.linalg.norm(bone)
                    # On its own it would point somewhere between where the body holds it and where it hung at rest.
                    want = keyed @ bone * (0.35 + 0.65 * how["stiff"]) + bone * 0.65 * (1 - how["stiff"])
                    want = spot + want / max(np.linalg.norm(want), 1e-9) * long
                    at, speed = state.get(n, (want, np.zeros(3)))
                    push = np.asarray(how["wind"](f / FPS), float) if how["wind"] else 0
                    w = math.tau * how["hertz"]
                    for _ in range(steps):
                        speed = speed + ((want + push - at) * w * w - 2 * how["damping"] * w * speed) / FPS / steps
                        at = at + speed / FPS / steps
                    way = (at - spot) / max(np.linalg.norm(at - spot), 1e-9)
                    if (spot + way * long)[2] < floor < spot[2]:
                        flat = math.sqrt(max(1 - ((floor - spot[2]) / long) ** 2, 0)) if spot[2] - floor < long else 0
                        across = way[:2] / max(np.linalg.norm(way[:2]), 1e-9)
                        way = np.array([*(across * flat), -math.sqrt(1 - flat**2)])
                        speed = speed * (0.6, 0.6, 0)
                    at = spot + way * long
                    state[n] = at, speed
                    keyed = _between(keyed @ bone, way) @ keyed
                turn[n], shift[n] = keyed, spot - keyed @ head[n]
    if loop:
        for n in loose:
            made[0][0][n], made[0][1][n] = made[-1][0][n], made[-1][1][n]


def _mixed(a, b, share):
    """Between two poses of a bone (place and quaternion)."""
    q = b[3:] if a[3:] @ b[3:] >= 0 else -b[3:]
    out = np.array([*(a[:3] * (1 - share) + b[:3] * share), *(a[3:] * (1 - share) + q * share)])
    out[3:] /= max(np.linalg.norm(out[3:]), 1e-9)
    return out


def first(action, last=False):
    """The pose an action starts with, for `begin` and `end` of another clip."""
    out = {}
    for curve in action.layers[0].strips[0].channelbags[0].fcurves:
        n, what = curve.data_path.split('"')[1], curve.data_path.rsplit(".", 1)[1]
        point = curve.keyframe_points[-1 if last else 0].co[1]
        out.setdefault(n, [0, 0, 0, 1, 0, 0, 0])[curve.array_index + (0 if what == "location" else 3)] = point
    return out


def last(action):
    return first(action, True)


def clip(armature, name, seconds, keys, loop=False, layer=None, planted=None, springs=None, delay=None, begin=None, end=None,
         blend=0.2, floor=0.012):
    """Makes an action. `keys`: [(seconds, pose) or (seconds, pose, ease)]; ease is how it gets there: None (smooth) or one of
    EASES. A pose is {bone: (x, y, z) degrees}; bones it leaves out are at rest. It may also have
      "move:<bone>": (x, y, z)            a shift, for root or hips
      "at:foot.L" or "at:hand.R": (x, y, z)  where the ankle or wrist is; the limb bends to reach it
      "grip:hand.L": ("prop.R", (x, y, z))   the wrist holds a spot, given at rest, that follows another bone
    Feet (and front paws) stand where they do at rest unless a pose says otherwise; `planted=()` lets them go. `layer(t)` returns a pose that is
    added on top, for breathing and swaying; in a loop make it repeat after `seconds`.
    `springs`: {bone: spring(…)}: bones that hang on behind; those below them come along. `floor`: they don't sink under this height.
    `delay`: {bone: seconds}: joints that follow late (hips, then chest, then head, then hands), so a movement runs through the body.
    `begin`, `end`: an action's `first(…)` or `last(…)` pose to start from and to end in exactly, eased over `blend` seconds."""
    limbs = json.loads(armature["limbs"])
    planted = json.loads(armature["planted"]) if planted is None else planted
    bones = list(armature.data.bones)
    rest = {b.name: np.array(b.matrix_local) for b in bones}
    head = {b.name: np.array(b.head_local) for b in bones}
    known = set(rest)
    for key in keys:
        for n in key[1]:
            if n.split(":")[-1] not in known:
                raise ValueError(f"{name}: there is no bone {n.split(':')[-1]}")
    tracks = _tracks(list(keys), seconds, loop, {n: head[n] for n in planted})
    grips = {n: v for k in keys for n, v in k[1].items() if n.startswith("grip:")}
    frames = max(1, round(seconds * FPS))
    delay, springs = delay or {}, springs or {}
    for n in [*delay, *springs]:
        if n not in known:
            raise ValueError(f"{name}: there is no bone {n}")
    made = []
    start_pose, end_pose = begin, end
    values = {b.name: np.zeros((frames + 1, 7)) for b in bones}

    for f in range(frames + 1):
        t = f / frames * seconds
        pose = _at(tracks, t)
        for n, late in delay.items():
            # Late ones catch up before the end.
            then = (t - late) % seconds if loop else max(t - late * min((seconds - t) / max(3 * late, 1e-6), 1), 0)
            pose.update({k: v for k, v in _at(tracks, then).items() if k in (n, "move:" + n)})
        if layer:
            for n, v in layer(t).items():
                pose[n] = np.asarray(pose.get(n, head[n[3:]] if n.startswith("at:") else (0, 0, 0)), float) + v
        # Each bone's turn and shift from rest, in the armature's space.
        turn, shift = {}, {}

        def follow(b, own=None):
            n, p = b.name, b.parent.name if b.parent else None
            base, spot = (turn[p], turn[p] @ head[n] + shift[p]) if p else (np.eye(3), head[n])
            turn[n] = base @ _turn(pose.get(n, (0, 0, 0))) if own is None else own
            shift[n] = spot + pose.get("move:" + n, np.zeros(3)) - turn[n] @ head[n]

        for b in bones:
            follow(b)
        targets = {n: head[n] for n in planted if n in limbs}
        targets.update({n[3:]: v for n, v in pose.items() if n.startswith("at:")})
        for n, (bone, spot) in grips.items():
            targets[n[5:]] = turn[bone] @ np.array(spot, float) + shift[bone]
        for end, target in targets.items():
            upper, lower, bend = limbs[end]
            a = turn[upper] @ head[upper] + shift[upper]
            knee, ankle = (turn[lower] @ head[lower] + shift[lower], turn[end] @ head[end] + shift[end])
            one, two = np.linalg.norm(knee - a), np.linalg.norm(ankle - knee)
            way = target - a
            far = min(max(np.linalg.norm(way), abs(one - two) * 1.01 + 1e-6), (one + two) * 0.9995)
            way = way / max(np.linalg.norm(way), 1e-9)
            # Bend where the limb bends already, or where such a limb should if it is nearly straight.
            side = (knee - a) - way * ((knee - a) @ way)
            body = turn[armature.data.bones[upper].parent.name] if armature.data.bones[upper].parent else np.eye(3)
            side = side / max(one, 1e-9) + 0.15 * (body @ np.array([0, bend, 0]))
            side -= way * (side @ way)
            side /= max(np.linalg.norm(side), 1e-9)
            along = (one**2 - two**2 + far**2) / (2 * far)
            joint = a + way * along + side * math.sqrt(max(one**2 - along**2, 0))
            goal = a + way * far
            own = _turn(pose.get(end, (0, 0, 0))) if end in planted or end.startswith("foot") else None
            first = _between(knee - a, joint - a) @ turn[upper]
            second = _between(ankle - knee, goal - joint) @ turn[lower]
            for b in bones:
                if b.name == upper:
                    follow(b, first)
                elif b.name == lower:
                    follow(b, second)
                elif b.name == end:
                    follow(b, own)
                elif b.parent and any(b.parent_recursive[k].name == upper for k in range(len(b.parent_recursive))):
                    follow(b)

        made.append((turn, shift))

    if springs:
        _trail(made, bones, springs, loop, floor)
    for f, (turn, shift) in enumerate(made):
        for b in bones:
            n, p = b.name, b.parent.name if b.parent else None
            full, above = np.eye(4), np.eye(4)
            full[:3, :3], full[:3, 3] = turn[n], shift[n]
            if p:
                above[:3, :3], above[:3, 3] = turn[p], shift[p]
            basis = Matrix(np.linalg.inv(above @ rest[n]) @ full @ rest[n])
            place, quaternion, _ = basis.decompose()
            q = np.array(quaternion)
            if f and q @ values[n][f - 1, 3:] < 0:
                q = -q
            values[n][f] = [*place, *q]
    if loop:
        for v in values.values():
            v[-1] = v[0]
    for pose, order in ((start_pose, range(frames + 1)), (end_pose, range(frames, -1, -1))):
        if pose:
            for i, f in enumerate(order):
                u = min(i / max(blend * FPS, 1), 1)
                for n, v in values.items():
                    v[f] = _mixed(v[f], np.asarray(pose[n], float), 1 - u * u * (3 - 2 * u))
    for v in values.values():
        for f in range(1, frames + 1):
            if v[f, 3:] @ v[f - 1, 3:] < 0:
                v[f, 3:] *= -1

    action = bpy.data.actions.new(name)
    action.use_fake_user = True
    action["loop"] = loop
    data = armature.animation_data_create()
    data.action = action
    data.action_slot = action.slots.new("OBJECT", armature.name)
    times = np.arange(frames + 1, dtype=float)
    for n, v in values.items():
        for path, columns in (("location", range(0, 3)), ("rotation_quaternion", range(3, 7))):
            for i, column in enumerate(columns):
                curve = action.fcurve_ensure_for_datablock(armature, f'pose.bones["{n}"].{path}', index=i)
                curve.keyframe_points.add(frames + 1)
                curve.keyframe_points.foreach_set("co", np.column_stack([times, v[:, column]]).reshape(-1))
                curve.keyframe_points.foreach_set("interpolation", [1] * (frames + 1))
                curve.update()
    data.action = None
    return action
