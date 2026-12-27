#!/usr/bin/env python3
"""Checks every model and texture the game ships.

check.py                     everything in Dots/Models
check.py a.unit b.ktx ...    only these
check.py --sheet out.png a.unit   also draws all clips as one picture
check.py --strip roar out.png a.unit ...   draws 8 moments of one clip, large and at the size of play (--turn 40: from another side; --tilt 80: from low down;
                                           --at 0,.4,.7,.8: these moments)
"""
import glob
import json
import os
import struct
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from unitfile import Unit, from_octahedral, unpack_tangents

MODELS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../Dots/Models")
FIGHTERS = {"shieldbearer", "halberdier", "veteran", "ravener", "brute", "maw", "test"}
CLIPS = {"idle": (3, 4, True), "arrive": (0.7, 0.7, False), "brace": (0.4, 0.4, False), "strike": (0.6, 0.6, False), "cheer": (1, 4, True)}
HIT = 0.30
# Seconds, at least and at most, and when it strikes, speaks or falls.
ACTS = {"roar": (1.6, 1.6, 0.40), "cast": (1.1, 1.1, 0.40), "strike2": (0.8, 0.8, 0.40), "flinch": (0.5, 0.5, 0), "petrify": (0.9, 0.9, None),
        "wake": (1.0, 1.0, 0.25), "die": (1.1, 1.1, 0.70), "fidget": (2, 3, None)}
GREAT_ROAR = (2.5, 3, 0.80)
# How far these reach from the middle of the square. Others may touch 0.55, and should stay in 0.45.
WIDE = {"strike", "strike2", "roar", "cast", "wake", "die"}
WIDEST = 0.70
# How high the head may rise for a moment, horns and all, and how high a weapon.
TALLEST, RAISED = 1.50, 1.90
TRIANGLES = (9900, 3300, 900)
# These never stand on the field, so they are finer, may reach past their square and have only the clips they are seen in.
ALONE = {"giant": ((40_400, 12_000, 3_000), ("idle", "roar"))}
ALONE |= {f"lord-{n}": ((24_500, 3300, 900), ("idle", "cheer", "roar")) for n in ("obrem", "maurn", "veshrin", "ulvenne")}
# The giant's own clips: seconds, whether it loops, the clips whose first pose it starts and ends in, the lowest and highest it may go, and how far from
# the middle. Under the ice of the lake height 0 is the ice; on the Last Hill he fills 3 x 3 squares at 2.85 times his size, so 0.53 from the middle.
GIANT = {
    "iceSleep": (8, True, "iceSleep", "iceSleep", -1, 0.02, 0.8), "iceWake": (3.2, False, "iceSleep", "iceWatch", -1, 0.03, 0.8),
    "iceWatch": (6, True, "iceWatch", "iceWatch", -1, 0.03, 0.8), "iceBreak": (2.8, False, "iceWatch", None, -1, 0.30, 0.8),
    "hill": (6, True, "hill", "hill", -0.03, 1.0, 0.53), "climb": (4, False, None, "hill", -1.4, 1.1, 1.1),
    "hillRoar": (2.8, False, "hill", "hill", -0.04, 1.3, 0.62), "hillFlinch": (0.9, False, "hill", "hill", -0.03, 1.05, 0.53),
    "hillFlinchRight": (0.9, False, "hill", "hill", -0.03, 1.05, 0.53), "hillFall": (3.2, False, "hill", None, -0.03, 1.3, 0.62),
}
MOST_BYTES = 105_000_000
# These models share one set of textures.
SHARED = {"prop": "props", "arch": "arch", "debris": "debris", "slab": "ground"}


def open_length(p, tri):
    """How long the edges with a surface on one side only are, but for those at the foot of the model."""
    _, first, same = np.unique(np.round(p * 20000).astype(int), axis=0, return_index=True, return_inverse=True)
    p, tri = p[first], same.reshape(-1)[tri]
    edges = np.sort(np.concatenate([tri[:, [0, 1]], tri[:, [1, 2]], tri[:, [2, 0]]]), axis=1)
    edges, count = np.unique(edges, axis=0, return_counts=True)
    edges = edges[count == 1]
    a, b = p[edges[:, 0]], p[edges[:, 1]]
    return np.linalg.norm(a - b, axis=1)[np.maximum(a[:, 1], b[:, 1]) > 0.02].sum()


def check_unit(path):
    bad, notes = [], []
    unit = Unit(path)
    info, v = unit.info, unit.vertices
    name = os.path.basename(path)[:-5]
    if unit.indices.max(initial=0) >= len(v):
        return ["an index points past the last vertex"], notes
    for i in range(len(info["lods"])):
        l = info["lods"][i]
        if l["count"] % 3 or not l["count"]:
            bad.append(f"level {i} has {l['count']} indices")
        if i and l["maxHeightInPixels"] >= info["lods"][i - 1]["maxHeightInPixels"]:
            bad.append("levels of detail must go from large to small")
    triangles, clips = ALONE.get(name, (TRIANGLES, (*CLIPS, *ACTS)))
    levels = 1 if name.startswith("debris-") else len(triangles)
    if len(info["lods"]) != levels:
        bad.append(f"{len(info['lods'])} levels of detail instead of {levels}")
    if not np.isfinite(v["position"]).all() or not np.isfinite(v["uv"]).all():
        bad.append("a position or UV isn't a number")
    if (v["weights"].astype(int).sum(1) != 255).any():
        bad.append("weights don't add up to 255")
    n, (t, _) = from_octahedral(v["normal"] / 32767), unpack_tangents(v["tangent"])
    leaning = np.abs((n * t).sum(1)) > 0.2
    if leaning.mean() > 0.02:
        bad.append(f"{100 * leaning.mean():.0f}% of tangents aren't at right angles to the normal (check the UV map)")
    outside = ((v["uv"] < -0.001) | (v["uv"] > 1.001)).any(1).mean()
    if outside > 0 and name in FIGHTERS:
        bad.append(f"{100 * outside:.0f}% of UVs are outside the texture")
    tri = unit.triangles(0)
    p = v["position"].astype(float)
    face = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
    inside = ((face * n[tri].mean(1)).sum(1) < 0).mean()
    if inside > 0.05:
        bad.append(f"{100 * inside:.0f}% of triangles face the wrong way")
    holes = open_length(p, tri)
    if holes > 0.05:
        notes.append(f"{holes:.2f} of open edges above the ground; the game doesn't draw the back of a surface, so give thin parts two sides")
    if name.startswith("debris-"):
        size, count = np.ptp(p, axis=0).max(), len(tri)
        if not 0.95 < size < 1.05 or np.abs(p.max(0) + p.min(0)).max() > 0.1:
            bad.append(f"debris has to be 1 long, with its middle at 0; this is {size:.2f}")
        if not 60 <= count <= 200:
            bad.append(f"{count} triangles; debris has 60 to 200")
    if not unit.bones:
        return bad, notes

    counts = [l["count"] // 3 for l in info["lods"]]
    for i, (have, most) in enumerate(zip(counts, triangles)):
        if have > most:
            bad.append(f"level {i} has {have} triangles; {most} is the most")
    if len(unit.bones) > 40:
        bad.append(f"{len(unit.bones)} bones; 40 is the most")
    if v["bones"].max() >= len(unit.bones):
        bad.append("a vertex follows a bone that doesn't exist")
    turns = unit.skin.reshape(len(unit.skin), -1, 3, 4)[..., :3]
    if np.abs(np.linalg.det(turns) - 1).max() > 0.02:
        bad.append("a bone is scaled or mirrored")
    rest = p[np.unique(tri)]
    tall = np.ptp(rest[:, 1])
    if name in FIGHTERS and not 0.6 <= tall <= 1.27:
        bad.append(f"{tall:.2f} tall at rest")

    coarse = len(info["lods"]) - 1
    for clip, (least, most, loops) in CLIPS.items():
        if clip not in clips:
            continue
        if clip not in unit.clips:
            bad.append(f"no clip {clip}")
            continue
        c = unit.clips[clip]
        seconds = (c["count"] - 1) / c["fps"]
        if not least - 0.02 <= seconds <= most + 0.02:
            bad.append(f"{clip} lasts {seconds:.2f} s instead of {least}–{most} s" if least != most else f"{clip} lasts {seconds:.2f} s instead of {least} s")
        if bool(c["loop"]) != loops:
            bad.append(f"{clip} must {'loop' if loops else 'not loop'}")
        poses = [unit.posed(c["first"] + f, coarse) for f in range(c["count"])]
        low = np.array([q[:, 1].min() for q in poses])
        reach = np.array([np.hypot(q[:, 0], q[:, 2]).max() for q in poses])
        step = np.array([np.linalg.norm(b - a, axis=1).max() for a, b in zip(poses, poses[1:])])
        if loops and np.linalg.norm(poses[-1] - poses[0], axis=1).max() > 0.004:
            bad.append(f"{clip} doesn't end where it starts")
        if step.max(initial=0) < 0.0005:
            bad.append(f"{clip} doesn't move")
        if clip in ("idle", "brace", "cheer"):
            if low.min() < -0.03 or low.max() > 0.03:
                bad.append(f"{clip}: feet are between {low.min():.3f} and {low.max():.3f} above the ground")
            if reach.max() > 0.47 and name not in ALONE:
                (bad if reach.max() > 0.55 else notes).append(f"{clip} reaches {reach.max():.2f} from the middle; 0.45 is the most")
        if clip == "arrive":
            hit = round(HIT * c["fps"])
            if low[hit] > 0.03:
                bad.append(f"arrive: still {low[hit]:.2f} in the air at {HIT} s")
            if low[: hit - 1].max(initial=0) < 0.08 and step[:hit].max(initial=0) < 0.03:
                notes.append("arrive: nothing comes in before the feet hit")
        if clip == "strike":
            hit = round(HIT * c["fps"])
            if abs(int(np.argmax(step)) + 1 - hit) > 3:
                notes.append(f"strike: fastest at {(np.argmax(step) + 1) / c['fps']:.2f} s, but the blow should land at {HIT} s")
    start = [unit.posed(unit.clips[c]["first"], coarse) for c in ("idle", "arrive", "brace", "strike") if c in unit.clips]
    if "arrive" in unit.clips and "idle" in unit.clips:
        c = unit.clips["arrive"]
        jump = np.linalg.norm(unit.posed(c["first"] + c["count"] - 1, coarse) - start[0], axis=1).max()
        if jump > 0.12:
            notes.append(f"arrive ends {jump:.2f} away from where idle starts")
    missing = [clip for clip in ACTS if clip in clips and clip not in unit.clips]
    if missing:
        notes.append(f"no {' '.join(missing)} yet; the game plays another clip")
    for clip in ACTS:
        if clip in clips and clip in unit.clips:
            check_act(unit, clip, name in ALONE, coarse, bad, notes)
    if name == "giant":
        check_giant(unit, bad)
    return bad, notes


def check_giant(unit, bad):
    """Under the ice and on the Last Hill: how long, how far, and that one clip goes over into the next."""
    pose = lambda name, f: unit.posed(unit.clips[name]["first"] + f % unit.clips[name]["count"], 2)
    for clip, (seconds, loops, start, end, low, high, wide) in GIANT.items():
        if clip not in unit.clips:
            bad.append(f"no clip {clip}")
            continue
        c = unit.clips[clip]
        have = (c["count"] - 1) / c["fps"]
        if abs(have - seconds) > 0.02 or bool(c["loop"]) != loops:
            bad.append(f"{clip} lasts {have:.2f} s{' and loops' if c['loop'] else ''}; it should be {seconds} s{' and loop' if loops else ''}")
        poses = np.array([pose(clip, f) for f in range(c["count"])])
        if poses[..., 1].min() < low or poses[..., 1].max() > high:
            bad.append(f"{clip} is between {poses[..., 1].min():.2f} and {poses[..., 1].max():.2f} high; {low} to {high} is its room")
        reach = np.abs(poses[..., [0, 2]]).max()
        if reach > wide + 0.005:
            bad.append(f"{clip} reaches {reach:.2f} from the middle; {wide} is the most")
        for other, f, what in ((start, 0, "starts"), (end, -1, "ends")):
            if other and np.linalg.norm(poses[f] - pose(other, 0), axis=1).max() > 0.004:
                bad.append(f"{clip} {what} {np.linalg.norm(poses[f] - pose(other, 0), axis=1).max():.3f} away from where {other} starts")


def check_act(unit, clip, alone, level, bad, notes):
    """One of the performances: how long, when it strikes, how far it reaches, and that it leads from and to where it should."""
    c, (least, most, hit) = unit.clips[clip], GREAT_ROAR if alone and clip == "roar" else ACTS[clip]
    seconds = (c["count"] - 1) / c["fps"]
    if not least - 0.02 <= seconds <= most + 0.02:
        bad.append(f"{clip} lasts {seconds:.2f} s instead of {least}" + (f"–{most} s" if most > least else " s"))
    if c["loop"]:
        bad.append(f"{clip} must not loop")
    pose = lambda name, f: unit.posed(unit.clips[name]["first"] + f % unit.clips[name]["count"], level)
    poses = np.array([pose(clip, f) for f in range(c["count"])])
    far = lambda a, b: np.linalg.norm(a - b, axis=1).max()
    step = np.linalg.norm(np.diff(poses, axis=0), axis=2)
    if step.max(initial=0) < 0.0005:
        bad.append(f"{clip} doesn't move")
        return
    low, high = poses[:, :, 1].min(1), poses[:, :, 1].max(1)
    if low.min() < -0.04:
        bad.append(f"{clip} goes {-low.min():.2f} under the ground at {low.argmin() / c['fps']:.2f} s")
    if clip not in ("die", "wake") and low.max() > 0.03 + 0.15 * (clip in WIDE):
        bad.append(f"{clip}: {low.max():.2f} above the ground at {low.argmax() / c['fps']:.2f} s")
    if not alone:
        reach = np.hypot(poses[:, :, 0], poses[:, :, 2]).max(1)
        limit = WIDEST if clip in WIDE else 0.55
        if reach.max() > limit + 0.005:
            bad.append(f"{clip} reaches {reach.max():.2f} from the middle at {reach.argmax() / c['fps']:.2f} s; {limit} is the most")
        elif clip in ("petrify", "fidget") and reach[-1 if clip == "petrify" else slice(None)].max() > 0.47:
            notes.append(f"{clip} reaches {reach.max():.2f} from the middle; 0.45 is better")
        used = unit.vertices[np.unique(unit.triangles(level))]
        head = (used["weights"] * (used["bones"] == unit.bones.index("head"))).sum(1) > 127 if "head" in unit.bones else []
        for what, top, most in (("the head", poses[:, head, 1].max(1) if np.any(head) else high, TALLEST), ("all of it", high, RAISED)):
            if top.max() > most:
                bad.append(f"{clip}: {what} is {top.max():.2f} high at {top.argmax() / c['fps']:.2f} s; {most:.2f} is the most")
    if "idle" in unit.clips:
        home = pose("idle", 0)
        if clip not in ("flinch", "wake") and far(poses[0], home) > 0.02:
            notes.append(f"{clip} starts {far(poses[0], home):.2f} away from where idle does")
        if clip not in ("petrify", "die") and far(poses[-1], home) > 0.02:
            notes.append(f"{clip} ends {far(poses[-1], home):.2f} away from where idle starts")
    if clip == "wake" and "petrify" in unit.clips and far(poses[0], pose("petrify", -1)) > 0.006:
        bad.append(f"wake starts {far(poses[0], pose('petrify', -1)):.2f} away from petrify's last pose")
    # The time of the fastest parts, unless it is the way there or back that is fast.
    fast = np.sort(step, axis=1)[:, -max(3, step.shape[1] // 50):].mean(1)
    if clip in ("strike2", "cast", "wake"):
        near = fast[max(round((hit - 0.12) * c["fps"]), 0):round((hit + 0.12) * c["fps"]) + 1].max()
        if near < 0.75 * fast.max():
            notes.append(f"{clip}: fastest at {(fast.argmax() + 1) / c['fps']:.2f} s, but its moment is {hit} s")
    if clip == "flinch" and fast.argmax() / c["fps"] > 0.1:
        notes.append("flinch: the first tenth of a second has to be the fastest")
    if clip == "die":
        middle = poses[:, :, 1].mean(1)
        fallen = (middle[0] - middle[round(hit * c["fps"])]) / max(middle[0] - middle[-1], 1e-6)
        if middle[-1] > 0.6 * middle[0]:
            bad.append("die: it is still upright at the end")
        elif not 0.85 < fallen < 1.15:
            notes.append(f"die: {100 * fallen:.0f}% of the way down at {hit} s, when it should hit the ground")
    if clip == "roar" and "jaw" in unit.bones:
        # How far the jaw has turned against the head.
        rows = unit.skin[c["first"]:c["first"] + c["count"]].reshape(c["count"], -1, 3, 4)[..., :3]
        jaw = rows[:, unit.bones.index("head")].transpose(0, 2, 1) @ rows[:, unit.bones.index("jaw")]
        open = np.degrees(np.arccos(np.clip((np.trace(jaw[0].T @ jaw, axis1=1, axis2=2) - 1) / 2, -1, 1)))
        then = round(hit * c["fps"])
        if open.max() < 12:
            notes.append(f"roar: the jaw opens only {open.max():.0f} degrees")
        elif not open[max(then - 5, 0)] < 0.6 * open.max() < open[min(then + 5, len(open) - 1)] * 1.05:
            notes.append(f"roar: the jaw should open at {hit} s")


KTX = b"\xabKTX 11\xbb\r\n\x1a\n"
# glInternalFormat of the ASTC blocks we use, linear; sRGB is 0x20 more.
BLOCKS = {0x93B0: (4, 4), 0x93B2: (5, 5), 0x93B4: (6, 6), 0x93B7: (8, 8)}


def check_ktx(path):
    data = open(path, "rb").read()
    if data[:12] != KTX:
        return ["not a KTX 1 file"], []
    order, _, _, _, internal, base, w, h, depth, layers, faces, levels, extra = struct.unpack_from("<13I", data, 12)
    bad, notes, srgb = [], [], internal >= 0x93D0
    plain = internal == 0x8058
    block = (1, 1) if plain else BLOCKS.get(internal - 0x20 if srgb else internal)
    if order != 0x04030201 or not block:
        return [f"format {internal:#x} isn't one the game reads"], notes
    if plain and os.path.basename(path) != "fx_noise.ktx":
        bad.append("only noise may be uncompressed")
    color = path.endswith("_color.ktx")
    if color != srgb:
        bad.append("colours must be sRGB" if color else "only colours may be sRGB")
    if w != h * (2 if os.path.basename(path) == "sky.ktx" else 1) or w & (w - 1) or w > 2048:
        bad.append(f"{w} x {h} pixels")
    if levels != w.bit_length():
        bad.append(f"{levels} mipmaps instead of {w.bit_length()}")
    at = 64 + extra
    for i in range(levels):
        size = struct.unpack_from("<I", data, at)[0]
        a, b = max(1, w >> i), max(1, h >> i)
        if size != -(-a // block[0]) * -(-b // block[1]) * (4 if plain else 16):
            bad.append(f"mipmap {i} has the wrong size")
            break
        at += 4 + size
    if at != len(data) and not bad:
        bad.append("extra bytes at the end")
    return bad, notes


def sheet(paths, out, size=150):
    """A few frames of each clip, from the game's camera angle, as a picture."""
    from PIL import Image, ImageDraw

    shots = [("idle", 0), ("idle", 0.5), ("arrive", 0), ("arrive", 0.43), ("arrive", 0.6), ("brace", 1), ("strike", 0.28), ("strike", 0.5), ("cheer", 0)]
    page = Image.new("RGB", (size * len(shots), size * len(paths)), (40, 42, 46))
    tilt, turn = np.radians(38), np.radians(-28)
    look = np.array([[np.cos(turn), 0, np.sin(turn)], [0, 1, 0], [-np.sin(turn), 0, np.cos(turn)]])
    look = np.array([[1, 0, 0], [0, np.sin(tilt), -np.cos(tilt)], [0, np.cos(tilt), np.sin(tilt)]]) @ look
    for row, path in enumerate(paths):
        unit = Unit(path)
        tri = unit.triangles(0)
        for column, (name, part) in enumerate(shots if unit.bones else [("", 0)]):
            if unit.bones and name not in unit.clips:
                continue
            c = unit.clips.get(name)
            p = unit.posed(c["first"] + round(part * (c["count"] - 1)) if c else 0) @ look.T
            n = np.cross(p[tri[:, 1]] - p[tri[:, 0]], p[tri[:, 2]] - p[tri[:, 0]])
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
            light = 0.15 + 0.85 * np.clip(n @ np.array([-0.45, 0.65, 0.61]), 0, 1)
            seen = n[:, 2] > 0
            x, y = size * (0.5 + p[:, 0] / 1.7), size * (0.86 - p[:, 1] / 1.7)
            color, near = np.full((size, size), 0.16), np.full((size, size), -9.0)
            for t in np.nonzero(seen)[0]:
                a, b, d = tri[t]
                x0, x1 = int(max(min(x[a], x[b], x[d]), 0)), int(min(max(x[a], x[b], x[d]) + 1, size))
                y0, y1 = int(max(min(y[a], y[b], y[d]), 0)), int(min(max(y[a], y[b], y[d]) + 1, size))
                if x0 >= x1 or y0 >= y1:
                    continue
                area = (x[b] - x[a]) * (y[d] - y[a]) - (x[d] - x[a]) * (y[b] - y[a])
                if abs(area) < 1e-9:
                    continue
                gy, gx = np.mgrid[y0:y1, x0:x1] + 0.5
                u = ((gx - x[a]) * (y[d] - y[a]) - (x[d] - x[a]) * (gy - y[a])) / area
                w = ((x[b] - x[a]) * (gy - y[a]) - (gx - x[a]) * (y[b] - y[a])) / area
                z = p[a, 2] + u * (p[b, 2] - p[a, 2]) + w * (p[d, 2] - p[a, 2])
                hit = (u >= 0) & (w >= 0) & (u + w <= 1) & (z > near[y0:y1, x0:x1])
                near[y0:y1, x0:x1][hit], color[y0:y1, x0:x1][hit] = z[hit], light[t]
            tile = Image.fromarray((np.clip(color, 0, 1) ** 0.6 * 255).astype(np.uint8)).convert("RGB")
            ImageDraw.Draw(tile).text((4, 2), f"{os.path.basename(path)[:-5]} {name} {part:.0%}", fill=(230, 220, 190))
            page.paste(tile, (column * size, row * size))
    page.save(out)


def picture(path, frame, size, scale, turn=-28.0, foot=0.74, over=2, texture=None, tilt=38.0):
    """One frame, with its own colours and a shadow, from the game's camera. `scale`: pixels to a step of the grid."""
    unit = Unit(path) if isinstance(path, str) else path
    size, scale = size * over, scale * over
    tilt, turn = np.radians(tilt), np.radians(turn)
    spin = np.array([[np.cos(turn), 0, np.sin(turn)], [0, 1, 0], [-np.sin(turn), 0, np.cos(turn)]])
    # In play the camera looks down on the board, 38 degrees off the vertical.
    view = np.array([[1, 0, 0], [0, np.sin(tilt), -np.cos(tilt)], [0, np.cos(tilt), np.sin(tilt)]])
    body = unit.posed(frame) @ spin.T
    tri = unit.triangles(0 if scale > 120 or len(unit.info["lods"]) < 2 else 1)
    a, b, d = (body[tri[:, i]] for i in range(3))
    n = np.cross(b - a, d - a)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    sun = np.array([-0.58, 0.62, 0.53])
    ground, near = np.full((size, size, 3), (0.052, 0.052, 0.055)), np.full((size, size), -99.0)
    # The square, and the circle a fighter stays in.
    y, x = np.mgrid[0:size, 0:size]
    wx, wz = (x - size / 2) / scale, (y - size * foot) / scale / np.cos(tilt)
    away = np.hypot(wx, wz)
    ground[(np.abs(away - 0.45) < 1.2 / scale) | (np.abs(np.maximum(np.abs(wx), np.abs(wz)) - 0.5) < 0.8 / scale)] = 0.12

    def spread(p, q, o, every):
        """Points all over each triangle, close enough to leave no holes."""
        long = np.maximum(np.maximum(np.abs(p - q).max(1), np.abs(q - o).max(1)), np.abs(o - p).max(1))
        steps = np.clip(np.ceil(long * every), 1, 60).astype(int)
        for k in np.unique(steps):
            which = np.nonzero(steps == k)[0]
            i, j = np.nonzero(np.add.outer(np.arange(k + 1), np.arange(k + 1)) <= k)
            yield which, i / k, j / k

    def screen(p):
        v = p @ view.T
        return size / 2 + v[:, 0] * scale, size * foot - v[:, 1] * scale, v[:, 2]

    flat = [q - sun * (q[:, 1:2] / sun[1]) for q in (a, b, d)]
    sx = [np.stack(screen(q)[:2], 1) for q in flat]
    shade = np.zeros((size, size), bool)
    for which, u, w in spread(*sx, 1.3):
        p = sx[0][which][:, None] + (sx[1] - sx[0])[which][:, None] * u[:, None] + (sx[2] - sx[0])[which][:, None] * w[:, None]
        p = p.reshape(-1, 2).astype(int)
        p = p[((p >= 0) & (p < size)).all(1)]
        shade[p[:, 1], p[:, 0]] = True
    ground[shade] *= 0.35
    front = np.nonzero(n @ view[2] > 0)[0]
    s = [np.stack(screen(q[front]), 1) for q in (a, b, d)]
    uv = unit.vertices["uv"].astype(float)[tri[front]]
    light = 0.16 + 0.10 * (0.5 + 0.5 * n[front, 1]) + 1.15 * np.clip(n[front] @ sun, 0, 1)
    for which, u, w in spread(*(q[:, :2] for q in s), 1.3):
        mix = lambda c: (c[0][which][:, None] + (c[1] - c[0])[which][:, None] * u[:, None] + (c[2] - c[0])[which][:, None] * w[:, None]).reshape(-1, c[0].shape[1])
        p, l = mix(s), np.repeat(light[which], len(u))
        if texture is not None:
            t = mix([uv[:, i] for i in range(3)])
            side = texture.shape[0]
            c = texture[(t[:, 1] % 1 * side).astype(int) % side, (t[:, 0] % 1 * side).astype(int) % side]
            color = c[:, :3] * l[:, None] * 2.4 + c[:, 3:] * (1.0, 0.36, 0.08) * 1.3
        else:
            color = np.repeat(l[:, None] * 0.42, 3, 1)
        xy = p[:, :2].astype(int)
        ok = ((xy >= 0) & (xy < size)).all(1)
        xy, z, color = xy[ok], p[ok, 2], color[ok]
        order = np.argsort(z, kind="stable")
        xy, z, color = xy[order], z[order], color[order]
        # The last write to a pixel is the nearest of this batch.
        at = xy[:, 1] * size + xy[:, 0]
        _, last = np.unique(at[::-1], return_index=True)
        last = len(at) - 1 - last
        at, z, color = at[last], z[last], color[last]
        won = z > near.reshape(-1)[at]
        near.reshape(-1)[at[won]] = z[won]
        ground.reshape(-1, 3)[at[won]] = color[won]
    small = ground.reshape(size // over, over, size // over, over, 3).mean((1, 3))
    return ((1 - np.exp(-1.25 * small)) ** (1 / 2.2) * 255).astype(np.uint8)


def texture_of(path):
    """Colours and what glows, in linear light, or None."""
    from PIL import Image

    source = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../../assets/textures", os.path.basename(path)[:-5] + "_color.png")
    if not os.path.exists(source):
        return None
    # Apart from each other, or what doesn't glow would come out black.
    c = np.dstack([np.asarray(band.resize((512, 512), Image.BOX)) for band in Image.open(source).convert("RGBA").split()]) / 255
    return np.dstack([c[..., :3] ** 2.2, c[..., 3:]])


def strip(clip, paths, out, turn=-28.0, tilt=38.0, at=None):
    """8 moments of a clip for each model: large, and below them at the size of play."""
    from PIL import Image, ImageDraw

    page = Image.new("RGB", (1200, 750 * len(paths)), (12, 12, 13))
    draw = ImageDraw.Draw(page)
    for row, path in enumerate(paths):
        unit, texture = Unit(path), texture_of(path)
        if clip not in unit.clips:
            draw.text((8, 750 * row + 8), f"{os.path.basename(path)[:-5]} has no {clip}", fill=(230, 220, 190))
            continue
        c = unit.clips[clip]
        tall = max(1.0, unit.info["bounds"]["restMax"][1] / 1.25)
        for i in range(8):
            f = min(round(at[i % len(at)] * c["fps"]), c["count"] - 1) if at else round(i / 7 * (c["count"] - 1))
            for size, scale, x, y in ((300, 200 / tall, i % 4 * 300, i // 4 * 300), (150, 90, i * 150, 600)):
                page.paste(Image.fromarray(picture(unit, c["first"] + f, size, scale, turn, 0.74 if tilt < 60 else 0.9, texture=texture, tilt=tilt)), (x, 750 * row + y))
            draw.text((i % 4 * 300 + 6, 750 * row + i // 4 * 300 + 4), f"{os.path.basename(path)[:-5]} {clip} {f / c['fps']:.2f} s", fill=(230, 220, 190))
    page.save(out)


def main():
    args = sys.argv[1:]
    drawing, moments, turn, tilt = None, None, -28.0, 38.0
    if "--turn" in args:
        i = args.index("--turn")
        turn = float(args[i + 1])
        del args[i:i + 2]
    at = None
    if "--at" in args:
        i = args.index("--at")
        at = [float(x) for x in args[i + 1].split(",")]
        del args[i:i + 2]
    if "--tilt" in args:
        i = args.index("--tilt")
        tilt = float(args[i + 1])
        del args[i:i + 2]
    if "--sheet" in args:
        i = args.index("--sheet")
        drawing = args[i + 1]
        del args[i:i + 2]
    if "--strip" in args:
        i = args.index("--strip")
        moments = args[i + 1:i + 3]
        del args[i:i + 3]
    paths = args or sorted(glob.glob(MODELS + "/*"))
    failed = 0
    for path in paths:
        try:
            if path.endswith(".unit"):
                bad, notes = check_unit(path)
            elif path.endswith(".ktx"):
                bad, notes = check_ktx(path)
            else:
                bad, notes = ["the game doesn't read this kind of file"], []
        except (ValueError, KeyError, struct.error, json.JSONDecodeError) as error:
            bad, notes = [f"can't be read: {error}"], []
        failed += bool(bad)
        print(f"{'FAIL' if bad else 'ok  '} {os.path.basename(path)} ({os.path.getsize(path) // 1024} KB)")
        for line in bad:
            print(f"     {line}")
        for line in notes:
            print(f"     note: {line}")
    if not args:
        names = {os.path.basename(p) for p in paths}
        sets = {SHARED.get(n[:-5].split("-")[0], n[:-5]) for n in names if n.endswith(".unit")}
        needed = [f"{name}_{kind}.ktx" for name in sorted(sets | {"ground", "mud"}) for kind in ("color", "normal", "orm")]
        for name in needed + ["sky.ktx", "fx_noise.ktx", "fx_shapes.ktx"]:
            if name not in names:
                failed += 1
                print(f"FAIL {name} is missing")
        total = sum(os.path.getsize(p) for p in paths)
        print(f"{len(paths)} files, {total / 1e6:.1f} MB")
        failed += total > MOST_BYTES
    if drawing:
        sheet([p for p in paths if p.endswith(".unit")], drawing)
    if moments:
        strip(moments[0], [p for p in paths if p.endswith(".unit")], moments[1], turn, tilt, at)
    print("FAIL" if failed else "PASS")
    sys.exit(bool(failed))


if __name__ == "__main__":
    main()
