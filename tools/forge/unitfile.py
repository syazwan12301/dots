"""The .unit file: reads and writes it. docs/DESIGN.md has the contract. Needs only numpy.

Offsets in the JSON count from the start of the blob. Triangles are counterclockwise from the front.
"""
import json
import struct

import numpy as np

VERTEX = np.dtype([
    ("position", "<f4", 3), ("normal", "<i2", 2), ("tangent", "<i2", 2),
    ("uv", "<f2", 2), ("bones", "u1", 4), ("weights", "u1", 4)])
assert VERTEX.itemsize == 32


def octahedral(vectors):
    """Unit vectors as two numbers from -1 to 1."""
    v = np.asarray(vectors, float)
    v = v / np.maximum(np.abs(v).sum(1, keepdims=True), 1e-12)
    folded = (1 - np.abs(v[:, [1, 0]])) * np.where(v[:, :2] >= 0, 1, -1)
    return np.where(v[:, 2:] < 0, folded, v[:, :2])


def from_octahedral(packed):
    p = np.asarray(packed, float)
    z = 1 - np.abs(p).sum(1)
    fold = np.maximum(-z, 0)[:, None]
    v = np.column_stack([p - np.where(p >= 0, fold, -fold), z])
    return v / np.linalg.norm(v, axis=1, keepdims=True)


def pack_tangents(tangents, signs):
    """The lowest bit of y is 1 where the bitangent is -cross(normal, tangent)."""
    q = np.rint(octahedral(tangents) * 32767).astype(np.int16)
    q[:, 1] = (q[:, 1] & ~1) | (np.asarray(signs) < 0)
    return q


def unpack_tangents(packed):
    return from_octahedral(packed / 32767), np.where(packed[:, 1] & 1, -1, 1)


def pack_weights(bones, weights):
    """The four strongest bones of each vertex, as bytes that add up to exactly 255."""
    bones, weights = np.asarray(bones), np.asarray(weights, float)
    if weights.shape[1] < 4:
        extra = 4 - weights.shape[1]
        bones, weights = np.pad(bones, ((0, 0), (0, extra))), np.pad(weights, ((0, 0), (0, extra)))
    order = np.argsort(-weights, axis=1, kind="stable")[:, :4]
    bones, weights = np.take_along_axis(bones, order, 1), np.take_along_axis(weights, order, 1)
    total = weights.sum(1, keepdims=True)
    weights = np.where(total > 1e-6, weights / np.maximum(total, 1e-6), [1, 0, 0, 0])
    small = np.rint(weights * 255).astype(int)
    small[:, 0] += 255 - small.sum(1)
    return np.where(small > 0, bones, 0).astype(np.uint8), small.astype(np.uint8)


def write(path, vertices, lods, bones=(), parents=(), skin=None, clips=None, bounds=None, sockets=None):
    """lods: [(index array, maxHeightInPixels)], detailed first. skin: float array [frame, bone * 3 + row, 4]."""
    vertices = np.asarray(vertices, VERTEX)
    indices = np.concatenate([np.asarray(i).reshape(-1) for i, _ in lods])
    small = len(vertices) <= 65536
    blob = bytearray(vertices.tobytes())

    def add(data):
        blob.extend(b"\0" * (-len(blob) % 16))
        start = len(blob)
        blob.extend(data)
        return start

    index_offset = add(indices.astype("<u2" if small else "<u4").tobytes())
    info = {"vertexCount": len(vertices), "vertexOffset": 0, "indexOffset": index_offset, "indexSize": 2 if small else 4}
    first, info["lods"] = 0, []
    for index, height in lods:
        info["lods"].append({"first": first, "count": int(np.size(index)), "maxHeightInPixels": int(height)})
        first += int(np.size(index))
    info["bones"], info["parents"] = list(bones), [int(p) for p in parents]
    if skin is not None:
        info["skinOffset"] = add(np.asarray(skin, "<f2").tobytes())
        info["skinFrames"] = len(skin)
    info["clips"] = clips or {}
    info["bounds"] = {k: [round(float(x), 5) for x in v] for k, v in bounds.items()}
    info["sockets"] = sockets or {}
    text = json.dumps(info, separators=(",", ":")).encode()
    head = b"UNT1" + struct.pack("<I", len(text)) + text
    with open(path, "wb") as f:
        f.write(head + b"\0" * (-len(head) % 16) + bytes(blob))
    return info


class Unit:
    """A .unit file, unpacked."""

    def __init__(self, path):
        data = open(path, "rb").read()
        if data[:4] != b"UNT1":
            raise ValueError(f"{path} is not a .unit file")
        size = struct.unpack_from("<I", data, 4)[0]
        self.info = info = json.loads(data[8:8 + size])
        start = (8 + size + 15) // 16 * 16
        self.size = len(data)
        self.vertices = np.frombuffer(data, VERTEX, info["vertexCount"], start + info["vertexOffset"])
        count = max(l["first"] + l["count"] for l in info["lods"])
        kind = "<u2" if info["indexSize"] == 2 else "<u4"
        self.indices = np.frombuffer(data, kind, count, start + info["indexOffset"]).astype(int)
        self.bones, self.clips = info["bones"], info["clips"]
        self.skin = None
        if self.bones:
            frames = max(c["first"] + c["count"] for c in self.clips.values())
            rows = len(self.bones) * 3
            self.skin = np.frombuffer(data, "<f2", frames * rows * 4, start + info["skinOffset"]).reshape(frames, rows, 4).astype(float)

    def triangles(self, lod=0):
        l = self.info["lods"][lod]
        return self.indices[l["first"]:l["first"] + l["count"]].reshape(-1, 3)

    def posed(self, frame, lod=None):
        """Vertex positions in one skin frame; all of them, or only those one level of detail uses."""
        used = slice(None) if lod is None else np.unique(self.triangles(lod))
        v = self.vertices[used]
        p = v["position"].astype(float)
        if self.skin is None:
            return p
        m = self.skin[frame].reshape(-1, 3, 4)[v["bones"]]
        weights = v["weights"][..., None, None] / 255
        m = (m * weights).sum(1)
        return np.einsum("nij,nj->ni", m[:, :, :3], p) + m[:, :, 3]
