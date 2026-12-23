#!/usr/bin/env python3
"""Checks every model and texture the game ships.

check.py                     everything in Dots/Models
check.py a.unit b.ktx ...    only these
check.py --sheet out.png a.unit   also draws the clips as one picture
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
TRIANGLES = (9900, 3300, 900)
# These never stand on the field, so they are finer, may reach past their square and have only the clips they are seen in.
ALONE = {"giant": ((40_000,), ("idle",))}
ALONE |= {f"lord-{n}": ((24_500, 3300, 900), ("idle", "cheer")) for n in ("obrem", "maurn", "veshrin", "ulvenne")}
MOST_BYTES = 120_000_000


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
    triangles, clips = ALONE.get(name, (TRIANGLES, tuple(CLIPS)))
    levels = len(triangles)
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
    return bad, notes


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
    if plain and os.path.basename(path) != "noise.ktx":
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


def main():
    args = sys.argv[1:]
    picture = None
    if "--sheet" in args:
        i = args.index("--sheet")
        picture = args[i + 1]
        del args[i:i + 2]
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
        # Props share one set, and so do ruins.
        sets = {"props" if n.startswith("prop-") else "arch" if n.startswith("arch-") else n[:-5] for n in names if n.endswith(".unit")}
        needed = [f"{name}_{kind}.ktx" for name in sorted(sets | {"ground", "mud"}) for kind in ("color", "normal", "orm")]
        for name in needed + ["sky.ktx"]:
            if name not in names:
                failed += 1
                print(f"FAIL {name} is missing")
        total = sum(os.path.getsize(p) for p in paths)
        print(f"{len(paths)} files, {total / 1e6:.1f} MB")
        failed += total > MOST_BYTES * 0.8
    if picture:
        sheet([p for p in paths if p.endswith(".unit")], picture)
    print("FAIL" if failed else "PASS")
    sys.exit(bool(failed))


if __name__ == "__main__":
    main()
