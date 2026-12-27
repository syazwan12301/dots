#!/usr/bin/env python3
"""Makes a finished model's coarser levels of detail anew, and the small parts its module adds afterwards. Textures stay as they are.

    nice python3 relod.py giant

The first level stays as it is, vertex for vertex. A module says how fine the others are in LODS, and may have `parts(level)`:
[(corners, triangles, bone, uv)] in Blender's axes, each following one bone, such as eyelids. All clips are made anew too."""
import os
import subprocess
import sys

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)


def object_of(name, corners, faces, uv, table, bones, normals=None):
    import bpy

    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(corners.tolist(), [], faces.tolist())
    mesh.uv_layers.new(name="uv").data.foreach_set("uv", uv.reshape(-1))
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    if normals is not None:
        mesh.normals_split_custom_set(normals.tolist())
    ob = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(ob)
    for i, bone in enumerate(bones):
        group = ob.vertex_groups.new(name=bone)
        for v in np.nonzero(table[:, i] > 0.001)[0]:
            group.add([int(v)], float(table[v, i]), "REPLACE")
    return ob


def main(name):
    import export
    import reclip
    import unitfile

    path = os.path.join(HERE, "../../Dots/Models", name + ".unit")
    unit = unitfile.Unit(path)
    armature, actions = reclip.clips_of(name, None)
    beast = sys.modules[name]
    bones = [b.name for b in armature.data.bones]
    parents = [bones.index(b.parent.name) if b.parent else -1 for b in armature.data.bones]
    added = [i for i, b in enumerate(unit.bones) if b in getattr(beast, "ADDED", ())]

    # The first level, without what an earlier run has added.
    tri, old = unit.triangles(0), unit.vertices
    tri = tri[~np.isin(old["bones"][tri[:, 0], 0], added)]
    used = np.unique(tri)
    fine = old[used].copy()
    renumber = np.zeros(len(old), int)
    renumber[used] = np.arange(len(used))
    tri = renumber[tri]
    fine["bones"] = np.array([bones.index(b) if b in bones else 0 for b in unit.bones])[fine["bones"]] * (fine["weights"] > 0)

    turn = export.TO_GAME
    place = fine["position"].astype(float) @ turn
    _, first, same = np.unique(np.round(place * 1e6).astype(np.int64), axis=0, return_index=True, return_inverse=True)
    same = same.reshape(-1)
    table = np.zeros((len(first), len(bones)))
    for k in range(4):
        np.add.at(table, (np.arange(len(first)), fine["bones"][first, k]), fine["weights"][first, k] / 255)
    uv = fine["uv"].astype(float)[tri].reshape(-1, 2)
    uv[:, 1] = 1 - uv[:, 1]
    normals = unitfile.from_octahedral(fine["normal"] / 32767)[tri].reshape(-1, 3) @ turn
    faces = same[tri]
    whole = (faces[:, 0] != faces[:, 1]) & (faces[:, 1] != faces[:, 2]) & (faces[:, 0] != faces[:, 2])
    body = object_of("body", place[first], faces[whole], uv.reshape(-1, 3, 2)[whole], table, bones, normals.reshape(-1, 3, 3)[whole].reshape(-1, 3))

    vertices, levels, start = [], [], 0
    for i, (triangles, height) in enumerate(beast.LODS):
        pieces = [(fine, tri)]
        more = beast.parts(i) if hasattr(beast, "parts") else []
        if i:
            pieces = [export._level(body, triangles - sum(len(p[1]) for p in more), bones)]
        for corners, shape, bone, spots in more:
            alone = np.zeros((len(corners), len(bones)))
            alone[:, bones.index(bone)] = 1
            ob = object_of(bone, np.asarray(corners), np.asarray(shape), np.asarray(spots)[np.asarray(shape)], alone, bones)
            pieces.append(export._level(ob, 10**9, bones))
        index, low = [], start
        for v, t in pieces:
            vertices.append(v)
            index.append(t + start)
            start += len(v)
        levels.append((np.concatenate(index), height))
        print(f"forge: level {i}: {len(levels[-1][0])} triangles, {start - low} vertices")
    vertices = np.concatenate(vertices)
    skin, clips = export._skin(armature, bones, actions)
    low, high = vertices["position"].min(0), vertices["position"].max(0)
    keep = lambda box: unitfile.write(path, vertices, levels, bones, parents, skin, clips, box, {
        n: {**s, "bone": bones.index(unit.bones[s["bone"]])} for n, s in unit.info["sockets"].items()})
    keep({"min": low, "max": high})
    keep(export._room(path, low, high))
    print(f"forge: {path}: {len(bones)} bones, {len(skin)} frames, {os.path.getsize(path) // 1024} KB")


if __name__ == "__main__":
    main(sys.argv[1])
    sys.exit(subprocess.run([sys.executable, os.path.join(HERE, "check.py"), os.path.join(HERE, "../../Dots/Models", sys.argv[1] + ".unit")]).returncode)
