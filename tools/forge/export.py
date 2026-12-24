"""Writes .unit files from Blender objects. Blender's axes (z up, the figure facing -y) become the game's (y up, facing +z)."""
import os
import sys

import bpy
import numpy as np
from mathutils import Matrix

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import unitfile

# x stays, Blender's z is up, and -y is forward.
TO_GAME = np.array([[1, 0, 0], [0, 0, 1], [0, -1, 0]], float)
FRAME_RATE = 30
UNIT_LODS = [(9000, 100_000), (3000, 220), (800, 80)]
PROP_LODS = [(1500, 100_000), (500, 160), (150, 60)]
CLIP_ORDER = ["idle", "arrive", "brace", "strike", "cheer", "roar", "cast", "strike2", "flinch", "petrify", "wake", "die", "fidget"]
LOOPS = {"idle", "cheer"}


def _joined(objects, armature, bones):
    """One mesh in world space at rest, with modifiers applied and a vertex group for each bone."""
    if armature:
        armature.data.pose_position = "REST"
    bpy.context.view_layer.update()
    graph = bpy.context.evaluated_depsgraph_get()
    corners, faces, uvs, smooth, normals, weights, start = [], [], [], [], [], [], 0
    for ob in objects:
        # The armature moves the figure later, in the game.
        hidden = [(m, m.show_viewport) for m in ob.modifiers if m.type == "ARMATURE"]
        for m, _ in hidden:
            m.show_viewport = False
        graph.update()
        ev = ob.evaluated_get(graph)
        mesh = ev.to_mesh(preserve_all_data_layers=True, depsgraph=graph)
        if not mesh.uv_layers.active:
            raise ValueError(f"{ob.name} has no UV map")
        world = ob.matrix_world
        flips = world.determinant() < 0
        n = len(mesh.vertices)
        co = np.empty(n * 3)
        mesh.vertices.foreach_get("co", co)
        w = np.array(world)
        corners.append(co.reshape(-1, 3) @ w[:3, :3].T + w[:3, 3])
        mesh.calc_loop_triangles()
        tris = mesh.loop_triangles
        loops, verts = np.empty(len(tris) * 3, int), np.empty(len(tris) * 3, int)
        tris.foreach_get("loops", loops)
        tris.foreach_get("vertices", verts)
        uv = np.empty(len(mesh.loops) * 2)
        mesh.uv_layers.active.data.foreach_get("uv", uv)
        nor = np.empty(len(mesh.loops) * 3)
        mesh.corner_normals.foreach_get("vector", nor)
        nor = nor.reshape(-1, 3) @ np.linalg.inv(w[:3, :3])
        order = np.arange(len(loops)).reshape(-1, 3)
        if flips:
            order = order[:, ::-1]
        order = order.reshape(-1)
        faces.append(verts[order] + start)
        uvs.append(uv.reshape(-1, 2)[loops[order]])
        normals.append(nor[loops[order]])
        table = np.zeros((n, len(bones)))
        if bones:
            rigid = ob.parent_bone if ob.parent == armature and ob.parent_type == "BONE" else ob.get("bone")
            if rigid:
                table[:, bones.index(rigid)] = 1
            else:
                into = {g.index: bones.index(g.name) for g in ob.vertex_groups if g.name in bones}
                for v in mesh.vertices:
                    for g in v.groups:
                        if g.group in into:
                            table[v.index, into[g.group]] = g.weight
                lost = int((table.sum(1) < 1e-6).sum())
                if lost:
                    raise ValueError(f"{ob.name}: {lost} vertices follow no bone")
        weights.append(table)
        ev.to_mesh_clear()
        for m, shown in hidden:
            m.show_viewport = shown
        start += n
    if armature:
        armature.data.pose_position = "POSE"
    faces, uvs, normals = np.concatenate(faces), np.concatenate(uvs), np.concatenate(normals)
    mesh = bpy.data.meshes.new("forge")
    mesh.from_pydata(np.concatenate(corners).tolist(), [], faces.reshape(-1, 3).tolist())
    mesh.uv_layers.new(name="uv").data.foreach_set("uv", uvs.reshape(-1))
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    normals /= np.maximum(np.linalg.norm(normals, axis=1, keepdims=True), 1e-9)
    mesh.normals_split_custom_set(normals.tolist())
    ob = bpy.data.objects.new("forge", mesh)
    bpy.context.scene.collection.objects.link(ob)
    table = np.concatenate(weights)
    for i, name in enumerate(bones):
        group = ob.vertex_groups.new(name=name)
        for v in np.nonzero(table[:, i] > 0.001)[0]:
            group.add([int(v)], float(table[v, i]), "REPLACE")
    return ob


def _level(ob, triangles, bones):
    """The mesh reduced to a number of triangles, as vertices and indices for the file."""
    have = len(ob.data.polygons)
    if triangles < have:
        modifier = ob.modifiers.new("reduce", "DECIMATE")
        modifier.ratio = triangles / have
        modifier.use_collapse_triangulate = True
    graph = bpy.context.evaluated_depsgraph_get()
    graph.update()
    ev = ob.evaluated_get(graph)
    mesh = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=graph)
    ob.modifiers.clear()
    mesh.calc_tangents(uvmap=mesh.uv_layers[0].name)
    n = len(mesh.loops)
    if n != len(mesh.polygons) * 3:
        raise ValueError("the reduced mesh has faces that aren't triangles")

    def read(items, name, width):
        out = np.empty(n * width)
        items.foreach_get(name, out)
        return out.reshape(-1, width)

    corner = read(mesh.loops, "vertex_index", 1).astype(int)[:, 0]
    normal, tangent = read(mesh.loops, "normal", 3), read(mesh.loops, "tangent", 3)
    sign, uv = read(mesh.loops, "bitangent_sign", 1)[:, 0], read(mesh.uv_layers[0].data, "uv", 2)
    co = np.empty(len(mesh.vertices) * 3)
    mesh.vertices.foreach_get("co", co)
    table = np.zeros((len(mesh.vertices), max(1, len(bones))))
    for v in mesh.vertices:
        for g in v.groups:
            table[v.index, g.group] = g.weight
    if not bones:
        table[:, 0] = 1
    order = np.argsort(-table, axis=1)[:, :4]
    joints, weights = unitfile.pack_weights(order, np.take_along_axis(table, order, 1))

    out = np.zeros(n, unitfile.VERTEX)
    out["position"] = (co.reshape(-1, 3) @ TO_GAME.T)[corner]
    out["normal"] = np.rint(unitfile.octahedral(normal @ TO_GAME.T) * 32767)
    out["tangent"] = unitfile.pack_tangents(tangent @ TO_GAME.T, sign)
    # Row 0 of a texture is its top, but Blender counts v from the bottom.
    out["uv"] = np.column_stack([uv[:, 0], 1 - uv[:, 1]])
    out["bones"], out["weights"] = joints[corner], weights[corner]
    vertices, index = np.unique(out, return_inverse=True)
    index = index.reshape(-1, 3)
    # Triangles squashed to nothing by the reduction.
    index = index[(index[:, 0] != index[:, 1]) & (index[:, 1] != index[:, 2]) & (index[:, 0] != index[:, 2])]
    index = _in_cache_order(index, len(vertices))
    first = np.unique(index.reshape(-1), return_index=True)
    kept = first[0][np.argsort(first[1])]
    renumber = np.zeros(len(vertices), int)
    renumber[kept] = np.arange(len(kept))
    bpy.data.meshes.remove(mesh)
    return vertices[kept], renumber[index]


def _in_cache_order(index, count, size=20):
    """Orders triangles so that the GPU reuses the vertices it has just worked out (Tipsify)."""
    around = [[] for _ in range(count)]
    for t, tri in enumerate(index.tolist()):
        for v in tri:
            around[v].append(t)
    live, stamp, done, out = [len(a) for a in around], [0] * count, [False] * len(index), []
    time, dead, cursor, fan = size + 1, [], 0, 0
    tris = index.tolist()
    while fan >= 0:
        near = []
        for t in around[fan]:
            if done[t]:
                continue
            done[t] = True
            out.append(tris[t])
            for v in tris[t]:
                near.append(v)
                dead.append(v)
                live[v] -= 1
                if time - stamp[v] > size:
                    stamp[v] = time
                    time += 1
        best, fan = -1, -1
        for v in near:
            if live[v] > 0:
                age = time - stamp[v]
                score = age if age + 2 * live[v] <= size else 0
                if score > best:
                    best, fan = score, v
        while fan < 0 and dead:
            v = dead.pop()
            if live[v] > 0:
                fan = v
        while fan < 0 and cursor < count:
            if live[cursor] > 0:
                fan = cursor
            cursor += 1
    return np.array(out, int).reshape(-1, 3)


def _skin(armature, bones, actions):
    """Every frame of every clip: [frame, bone * 3 + row, 4], from the rest pose to the pose, in the game's axes."""
    scene, rows, clips = bpy.context.scene, [], {}
    turn = np.eye(4)
    turn[:3, :3] = TO_GAME
    place = np.array(armature.matrix_world)
    rest = {b: np.linalg.inv(place @ np.array(armature.data.bones[b].matrix_local)) for b in bones}
    for name in sorted(actions, key=lambda n: (CLIP_ORDER.index(n) if n in CLIP_ORDER else 99, n)):
        action = actions[name]
        for bone in armature.pose.bones:
            bone.matrix_basis = Matrix.Identity(4)
        data = armature.animation_data_create()
        data.action = action
        data.action_slot = action.slots[0]
        start, end = (int(round(x)) for x in action.frame_range)
        first = len(rows)
        for frame in range(start, end + 1):
            scene.frame_set(frame)
            posed = armature.evaluated_get(bpy.context.evaluated_depsgraph_get())
            line = [turn @ place @ np.array(posed.pose.bones[b].matrix) @ rest[b] @ turn.T for b in bones]
            rows.append(np.concatenate([m[:3] for m in line]))
        loops = action.get("loop", name in LOOPS)
        clips[name] = {"first": first, "count": len(rows) - first, "fps": scene.render.fps, "loop": bool(loops)}
    armature.animation_data.action = None
    return np.array(rows), clips


def _export(objects, armature, actions, out, lods, scale, sockets):
    bones = [b.name for b in armature.data.bones] if armature else []
    parents = [bones.index(b.parent.name) if b.parent else -1 for b in armature.data.bones] if armature else []
    if len(bones) > 40:
        raise ValueError(f"{len(bones)} bones; 40 is the most")
    base = _joined(objects, armature, bones)
    vertices, levels, start = [], [], 0
    for triangles, height in lods:
        v, index = _level(base, triangles, bones)
        vertices.append(v)
        levels.append((index + start, height))
        start += len(v)
    bpy.data.meshes.remove(base.data)
    vertices = np.concatenate(vertices)
    vertices["position"] *= scale
    skin = clips = None
    if armature:
        skin, clips = _skin(armature, bones, actions)
        skin[:, :, 3] *= scale
    points = {}
    for name, (bone, spot) in (sockets or {}).items():
        points[name] = {"bone": bones.index(bone) if bone else -1,
                        "position": [round(float(x), 5) for x in TO_GAME @ np.array(spot, float) * scale]}
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    low, high = vertices["position"].min(0), vertices["position"].max(0)
    unitfile.write(out, vertices, levels, bones, parents, skin, clips, {"min": low, "max": high}, points)
    if armature:
        unitfile.write(out, vertices, levels, bones, parents, skin, clips, _room(out, low, high), points)
    counts = "/".join(str(len(i)) for i, _ in levels)
    frames = f", {len(bones)} bones, {len(skin)} frames" if armature else ""
    print(f"forge: {out}: {counts} triangles, {len(vertices)} vertices{frames}, {os.path.getsize(out) // 1024} KB")
    return out


def _room(path, low, high):
    """Room for every pose, so the game knows when none of it is in view."""
    unit = unitfile.Unit(path)
    poses = [unit.posed(f, len(unit.info["lods"]) - 1) for f in range(len(unit.skin))]
    return {"min": np.min([p.min(0) for p in poses] + [low], 0), "max": np.max([p.max(0) for p in poses] + [high], 0),
            "restMin": low, "restMax": high}


def reclip(path, armature, actions, scale=1.0):
    """Puts new clips into a finished .unit, in seconds: the mesh stays as it is, and so do clips that `actions` doesn't name.
    `armature` has to be the skeleton the model was exported with."""
    unit = unitfile.Unit(path)
    info = unit.info
    bones = [b.name for b in armature.data.bones]
    if bones != info["bones"]:
        raise ValueError(f"{path} was made with another skeleton")
    skin, clips = _skin(armature, bones, dict(actions))
    skin[:, :, 3] *= scale
    old = unit.skin.reshape(len(unit.skin), -1, 4)
    pieces = {n: (old[c["first"]:c["first"] + c["count"]], c) for n, c in unit.clips.items()}
    pieces.update({n: (skin[c["first"]:c["first"] + c["count"]], c) for n, c in clips.items()})
    rows, table = [], {}
    for n in sorted(pieces, key=lambda n: (CLIP_ORDER.index(n) if n in CLIP_ORDER else 99, n)):
        part, c = pieces[n]
        table[n] = {**c, "first": sum(len(x) for x in rows)}
        rows.append(part)
    levels = [(unit.triangles(i), l["maxHeightInPixels"]) for i, l in enumerate(info["lods"])]
    low, high = (np.array(info["bounds"][k]) for k in ("restMin", "restMax"))
    keep = lambda box: unitfile.write(path, unit.vertices, levels, bones, info["parents"], np.concatenate(rows), table, box, info["sockets"])
    keep(info["bounds"])
    keep(_room(path, low, high))
    print(f"forge: {path}: {', '.join(clips)} renewed; {len(table)} clips, {sum(len(x) for x in rows)} frames, {os.path.getsize(path) // 1024} KB")


def export_unit(objects, armature, actions, out, lods=UNIT_LODS, scale=1.0, sockets=None):
    """A fighter. `objects`: its meshes, each with a UV map and with vertex groups named like bones (or `ob["bone"]` for
    a rigid part). `actions`: {clip name: action}. `sockets`: {name: (bone, spot in Blender's world at rest)}."""
    return _export(list(objects), armature, dict(actions), out, lods, scale, sockets)


def export_prop(objects, out, lods=PROP_LODS, scale=1.0, sockets=None):
    """Something that stands still."""
    return _export(list(objects), None, {}, out, lods, scale, sockets)
