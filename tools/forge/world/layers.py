"""Makes the mud layer, the fine stone detail and the packed noise.

    python3 layers.py <cache folder> <folder for the pictures>
"""
import sys

import numpy as np

from ground import write
from maps import Scan, blur, mix, noise, normal_map, save, smoothstep


def make_mud(cache, size=1024):
    """Pale ash lying over wet black mud, with grit pressed into it. Made to cover 4 by 4 steps."""
    mud, burned, grit = (Scan(f"{cache}/{name}", size) for name in ("brown_mud_03", "burned_ground_01", "rocks_ground_02"))
    swell = noise(size, 200, 2, 9, 1.2)
    height = 0.5 + swell * 0.09 + mud.height * 0.05 + grit.height * 0.035 + burned.height * 0.02
    # Ash gathers in soft drifts, thin on the crests.
    drift = smoothstep(-1.1, 2.0, noise(size, 201, 2, 60, 1.0) - swell * 0.3 - mud.height * 0.55 - burned.height * 0.2)
    height = mix(height, blur(height, 5) + 0.035 + grit.height * 0.008, drift * 0.75)
    black = np.array([0.026, 0.023, 0.021]) * mix(mud.color, burned.color, 0.4)
    ash = np.array([0.098, 0.095, 0.092]) * mix(burned.color, grit.color, 0.6) ** 0.6
    color = mix(black, ash, (drift * 0.85)[..., None])
    color = color * (1 - 0.45 * smoothstep(0, -0.05, height - blur(height, 6)))[..., None]
    rough = np.clip(mix(0.62 + mud.rough * 0.7, 0.95, drift), 0.4, 1)
    return color, np.clip(height, 0, 1), rough


def make_detail(cache, size=512):
    """Fine grain of stone for close views: normal in r and g, height in b, mean 0.5."""
    height = Scan(f"{cache}/rock_boulder_dry", size, 10).height * 0.7 + Scan(f"{cache}/damaged_concrete_floor", size, 10).height * 0.3
    normal = normal_map(height, 1.3) * 0.5 + 0.5
    return np.dstack([normal[..., 0], normal[..., 1], 0.5 + height * 0.14])


def even(image):
    """The same picture with every brightness equally common, so a threshold t covers a share t of it."""
    order = np.empty(image.size, np.float32)
    order[np.argsort(image, axis=None)] = np.linspace(0, 1, image.size, dtype=np.float32)
    return order.reshape(image.shape)


def cracks(size, count, seed):
    """Pixels to the nearest line of a seamless net of jagged cracks."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32)
    x = x + noise(size, seed + 1, 3, 20, 1.5) * 9 + noise(size, seed + 2, 20, 200, 1.6) * 2.5
    y = y + noise(size, seed + 3, 3, 20, 1.5) * 9 + noise(size, seed + 4, 20, 200, 1.6) * 2.5
    wrap = lambda d: (d + size / 2) % size - size / 2
    far = np.sort([np.hypot(wrap(x - a), wrap(y - b)) for a, b in rng.uniform(0, size, (count, 2))], 0)
    return (far[1] - far[0]) / 2 * 1.5 ** noise(size, seed + 5, 3, 25, 1.3)


def make_noise(size=512):
    """r: soft clouds. g: billowing smoke. b: thin veins, bright at the vein. a: fine grain."""
    billow = sum(np.abs(noise(size, 300 + i, 2 * 2 ** i, 5 * 2 ** i, 1)) / 1.8 ** i for i in range(5))
    veins = np.minimum(cracks(size, 12, 310), cracks(size, 45, 340) * 1.8 + 2.5)
    return np.dstack([even(noise(size, 320, 2, 200, 1.6)), even(-billow), np.exp(-veins / 2.6), even(noise(size, 330, 40, 256, 0.3))])


if __name__ == "__main__":
    cache, out = sys.argv[1:3]
    color, height, rough = make_mud(cache)
    write(out, "mud", color, height, rough, 30)
    save(f"{out}/detail.png", make_detail(cache))
    save(f"{out}/noise.png", make_noise())
    print("mud albedo", color.mean((0, 1)).round(3))
