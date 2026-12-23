"""Turns a rendered EXR file into a picture: a low sun in smoke behind it all, mist, bloom,
a filmic curve and grain."""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter


def read(path):
    """Linear light, coverage and the distance of every pixel, from such a file."""
    data = Path(path).read_bytes()
    at, names, types, box = 8, [], [], None
    while data[at]:
        end = data.index(0, at)
        name, at = data[at:end], end + 1
        at = data.index(0, at) + 1
        size, at = int.from_bytes(data[at:at + 4], "little"), at + 4
        value, at = data[at:at + size], at + size
        if name == b"dataWindow":
            box = np.frombuffer(value, "<i4")
        if name == b"channels":
            k = 0
            while value[k]:
                end = value.index(0, k)
                names.append(value[k:end].decode())
                types.append(int.from_bytes(value[end + 1:end + 5], "little"))
                k = end + 17
    if any(kind != 2 for kind in types):
        raise ValueError("expected 32-bit floats")
    width, height = box[2] - box[0] + 1, box[3] - box[1] + 1
    start = at + 1 + 8 * height
    rows = np.frombuffer(data, np.uint8, height * (8 + 4 * width * len(names)), start).reshape(height, -1)
    planes = rows[:, 8:].copy().view("<f4").reshape(height, len(names), width)

    def plane(ending):
        return planes[:, next(i for i, n in enumerate(names) if n.endswith(ending))]

    light = np.stack([plane(f"Combined.{c}") for c in "RGB"], 2)
    return light.astype(np.float64), plane("Combined.A").astype(np.float64), plane("Depth.Z").astype(np.float64)


def encode(x):
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - 0.055)


def drift(height, width, seed=11):
    """Long bands of smoke, 0...1."""
    rng, total = np.random.default_rng(seed), np.zeros((height, width))
    for size, share in ((0.09, 1.0), (0.04, 0.55), (0.018, 0.30), (0.008, 0.16)):
        # Drawn at a fixed grain, so every size of picture gets the same smoke.
        rows, columns = int(3 / size), int(3 / size * width / height / 4.5)
        field = Image.fromarray(rng.normal(0, 1, (rows, columns)).astype(np.float32))
        total += share * np.asarray(field.resize((width, height), Image.BICUBIC))
    low, high = np.percentile(total, (3, 97))
    return np.clip((total - low) / (high - low), 0, 1)


def finish(light, cover, distance, mist=0.0, haze=(0.26, 0.026, 0.005), sun=(0.5, 0.3, 0.16), power=5.0, spread=1.6,
           breath=None, exposure=1.0, bloom=0.08, grain=0.012):
    """A low sun in mist behind it all, then bloom, a filmic curve and grain.

    `sun`: centre and radius, as shares of the picture's width, height and height.
    `breath`: the same for the glow behind the soldier, its strength, and how far off it starts."""
    height, width, _ = light.shape
    y, x = np.mgrid[0:height, 0:width]
    far = np.hypot((x / width - sun[0]) * width / height, y / height - sun[1]) / sun[2]
    air = np.array(haze) * (0.035 + 0.9 * np.exp(-(far / spread) ** 2) + 0.30 * np.exp(-far / spread / 1.6))[..., None]
    smoke = drift(height, width)
    air = air * (0.72 + 0.56 * smoke)[..., None]
    disc = np.clip((1.015 - far) / 0.035, 0, 1)
    disc = disc * disc * (3 - 2 * disc) * (0.60 + 0.40 * np.sqrt(np.clip(1 - far ** 2, 0, 1)))
    # Smoke lies thicker across its lower half.
    low = np.clip((y / height - sun[1]) / sun[2] * 0.5 + 0.5, 0, 1)
    disc = disc * (1 - np.clip(0.15 + 1.0 * low ** 1.3, 0, 1) * (0.30 + 0.70 * smoke) * 0.95)
    behind = air + disc[..., None] * power * np.array((1.0, 0.115, 0.010)) * (1 + 0.8 * np.exp(-far ** 2 * 2.5))[..., None]
    cover = np.clip(cover, 0, 1)[..., None]
    near = np.where(distance < 200, distance, 0)
    thick = (1 - np.exp(-near * mist))[..., None]
    light = light * (1 - thick) + air * thick * cover + behind * (1 - cover)
    if breath:
        # Burning breath hangs between the soldier and the monster, so he stands dark against it.
        across, down, reach, strength, start = breath
        near = np.hypot((x / width - across) * width / height, (y / height - down) * 0.8) / reach
        glow = np.exp(-near ** 2 * 1.4) * (0.65 + 0.35 * smoke) * strength
        behind = np.clip((np.where(cover[..., 0] > 0.5, distance, 200) - start) / 0.5, 0, 1)
        behind = gaussian_filter(behind, height / 1600)
        light = light + (glow * behind)[..., None] * np.array((1.0, 0.165, 0.02))
    light = light * exposure
    glow = sum(
        share * gaussian_filter(np.minimum(light, 14), (size * height, size * height, 0))
        for size, share in ((0.004, 0.35), (0.014, 0.30), (0.045, 0.22), (0.13, 0.13)))
    light = light * (1 - bloom) + glow * bloom
    edge = np.hypot((x - width / 2) / width, (y - height / 2) / height) / 0.7071
    light = light * (1 - 0.30 * edge ** 2.4)[..., None]
    curve = np.clip(light * (2.51 * light + 0.03) / (light * (2.43 * light + 0.59) + 0.14), 0, 1)
    picture = encode(curve)
    dust = np.random.default_rng(7).normal(0, grain, (height, width, 1))
    return np.clip(picture + dust * (0.4 + picture.mean(2, keepdims=True)), 0, 1)


def save(picture, path):
    Image.fromarray((picture * 255 + 0.5).astype(np.uint8)).save(path, optimize=True)
