"""Grades a storm sky cold with a low warm break, and reduces it for the game.

    python3 sky.py <cache folder> <folder for the results> [preview picture]

sky.png: 1024 x 512, whole sphere. Colour = 10 * rgb * rgb, with rgb read as plain (not sRGB) numbers from 0 to 1.
u = 0.5 is the break in the cloud (the sun's side), u grows to its right, v = 0 is straight up.
sky.json: ambient light as nine spherical harmonics, already folded with the cosine: light = sum(c[i] * basis[i](normal)).
"""
import json
import sys

import numpy as np
from PIL import Image

from maps import blur, mix, noise, smoothstep, srgb

SOURCE = "overcast_soil_puresky"
WIDTH, HEIGHT = 1024, 512
PEAK = 10


def read_hdr(path):
    """A Radiance picture as linear floats."""
    data = open(path, "rb").read()
    at = data.index(b"\n\n") + 2
    end = data.index(b"\n", at)
    _, height, _, width = data[at:end].split()
    height, width = int(height), int(width)
    raw, at = np.frombuffer(data, np.uint8), end + 1
    out = np.empty((height, 4, width), np.uint8)
    for row in range(height):
        at += 4
        for channel in range(4):
            x = 0
            while x < width:
                count = int(raw[at])
                if count > 128:
                    out[row, channel, x:x + count - 128] = raw[at + 1]
                    x, at = x + count - 128, at + 2
                else:
                    out[row, channel, x:x + count] = raw[at + 1:at + 1 + count]
                    x, at = x + count, at + 1 + count
    out = out.transpose(0, 2, 1).astype(np.float32)
    return out[..., :3] * np.exp2(out[..., 3:] - 136)


def directions():
    v, u = np.mgrid[0:HEIGHT, 0:WIDTH]
    up, round_ = np.pi * (v + 0.5) / HEIGHT, 2 * np.pi * ((u + 0.5) / WIDTH - 0.5)
    # The break in the cloud is towards +z; +x is to its left when you face it, as in the game's axes.
    return np.stack([-np.sin(up) * np.sin(round_), np.cos(up), np.sin(up) * np.cos(round_)], -1), np.sin(up)


def grade(sky):
    sky = sky.reshape(HEIGHT, sky.shape[0] // HEIGHT, WIDTH, -1, 3).mean((1, 3))
    way, _ = directions()
    # Turn the brightest warm place on the horizon to the middle.
    band = blur(sky, 6)[int(HEIGHT * 0.42):int(HEIGHT * 0.5)].mean(0)
    warm = np.convolve(np.tile(band[:, 0] / band[:, 2], 3), np.ones(40) / 40, "same")[WIDTH:2 * WIDTH]
    sky = np.roll(sky, WIDTH // 2 - int(warm.argmax()), 1)
    light = sky.mean(-1)
    light = light / np.median(light[:HEIGHT // 2])
    light = light ** 1.35  # heavier clouds
    height = way[..., 1]
    side = way[..., 2]
    cold = np.array([0.62, 0.8, 1.12])
    color = light[..., None] * mix(cold, np.array([0.9, 0.95, 1.05]), smoothstep(0.7, 2.2, light)[..., None])
    color = color * mix(0.55, 1.0, smoothstep(0.7, 0.05, height))[..., None]
    # The break: a long low slit of the last sun, seen through the lowest clouds.
    ragged = noise(WIDTH, 5, 3, 60, 1.4)[:HEIGHT] * 0.018
    slit = np.exp(-((height + ragged - 0.075) / 0.04) ** 2) * smoothstep(0.62, 1.0, side) * smoothstep(0.35, 1.3, light + 0.35)
    halo = np.exp(-np.abs(height - 0.06) / 0.16) * smoothstep(0.2, 1.0, side) ** 2
    color = color + slit[..., None] * np.array([7.5, 3.3, 1.15]) + halo[..., None] * np.array([0.62, 0.3, 0.14]) * light[..., None]
    # Below the horizon: mist, then dark ground, so that fill from below stays low.
    mist = blur(color[HEIGHT // 2 - 6:HEIGHT // 2 - 5].repeat(HEIGHT, 0), 25)
    ground = np.array([0.05, 0.052, 0.056])
    under = mix(mist * 0.8, ground, smoothstep(0.0, -0.3, height)[..., None])
    return mix(color, under, smoothstep(0.012, -0.03, height)[..., None]).astype(np.float32)


def harmonics(sky):
    """Nine coefficients a colour for light arriving at a surface, divided by pi (so 1 = a white sky of 1)."""
    way, area = directions()
    x, y, z = way[..., 0], way[..., 1], way[..., 2]
    basis = [np.full_like(x, 0.282095), 0.488603 * y, 0.488603 * z, 0.488603 * x, 1.092548 * x * y, 1.092548 * y * z,
             0.315392 * (3 * z * z - 1), 1.092548 * x * z, 0.546274 * (x * x - y * y)]
    weight = area * (np.pi / HEIGHT) * (2 * np.pi / WIDTH)
    bands = [1.0] + [2 / 3] * 3 + [0.25] * 5
    return [[round(float((sky[..., c] * b * weight).sum() * k), 5) for c in range(3)] for b, k in zip(basis, bands)]


if __name__ == "__main__":
    cache, out = sys.argv[1:3]
    sky = grade(read_hdr(f"{cache}/{SOURCE}/{SOURCE}.hdr"))
    packed = np.sqrt(np.clip(sky / PEAK, 0, 1)) * 255 + np.random.default_rng(1).uniform(0, 1, sky.shape)  # dithered
    Image.fromarray(np.clip(packed, 0, 255).astype(np.uint8)).save(f"{out}/sky.png")
    names = ["1", "y", "z", "x", "xy", "yz", "3zz-1", "xz", "xx-yy"]
    with open(f"{out}/sky.json", "w") as file:
        json.dump({"order": names, "factors": [0.282095] + [0.488603] * 3 + [1.092548] * 2 + [0.315392, 1.092548, 0.546274],
                   "coefficients": harmonics(sky)}, file, indent=1)
    print("brightest", sky.max((0, 1)).round(2), "mean", sky[:HEIGHT // 2].mean((0, 1)).round(3))
    if len(sys.argv) > 3:
        shown = sky * 0.55
        shown = shown * (1 + shown / 9) / (1 + shown)
        Image.fromarray((srgb(shown) * 255).astype(np.uint8)).save(sys.argv[3])
