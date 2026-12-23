"""Grades the rendered icon three ways, for the light, dark and tinted Home Screens.

    python3 tools/icon/scene.py icon monster.npz icon.png 1024 1024 96
    python3 tools/icon/appicon.py icon.png.exr"""
import json
import sys
from pathlib import Path

import numpy as np

from picture import finish, read, save

FOLDER = Path(__file__).resolve().parents[2] / "Dots/Assets.xcassets/AppIcon.appiconset"
SUN = dict(mist=0.010, sun=(0.5, 0.25, 0.19), spread=1.7)
HAZE = np.array((0.26, 0.026, 0.005))


def breath(strength):
    return 0.5, 0.745, 0.16, strength, 6.0


def main(path):
    frame = read(path)
    if frame[0].shape[:2] != (1024, 1024):
        raise SystemExit("the icon must be 1024 x 1024")
    light = finish(*frame, **SUN, haze=HAZE * 0.75, power=1.6, breath=breath(0.95), exposure=1.12)
    dark = finish(*frame, **SUN, haze=HAZE * 0.22, power=0.8, breath=breath(0.6), exposure=1.05)
    # The system colours this one itself, so only light and dark count: the sky goes nearly
    # black, and the horns stand against a brighter sun.
    tinted = finish(*frame, **SUN, haze=HAZE * 0.35, power=2.2, breath=breath(1.3), exposure=1.35)
    tinted = np.repeat((tinted @ np.array((0.42, 0.43, 0.15)))[..., None], 3, 2)
    images = []
    for name, picture, look in (("AppIcon", light, None), ("AppIcon-Dark", dark, "dark"), ("AppIcon-Tinted", tinted, "tinted")):
        save(np.clip(picture, 0, 1), FOLDER / f"{name}.png")
        entry = {"filename": f"{name}.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}
        if look:
            entry["appearances"] = [{"appearance": "luminosity", "value": look}]
        images.append(entry)
    (FOLDER / "Contents.json").write_text(
        json.dumps({"images": images, "info": {"author": "xcode", "version": 1}}, indent=2) + "\n")


if __name__ == "__main__":
    main(sys.argv[1])
