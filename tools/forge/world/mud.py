"""Makes the mud that lies over the paving.

    python3 mud.py <cache folder> <folder for the pictures>
"""
import sys

import numpy as np

from ground import write
from maps import Scan, blur, mix, noise, smoothstep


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


if __name__ == "__main__":
    cache, out = sys.argv[1:3]
    color, height, rough = make_mud(cache)
    write(out, "mud", color, height, rough, 30)
    print("mud albedo", color.mean((0, 1)).round(3))
