"""Builds the atlas every effect is made of, and its noise.

    python3 tools/forge/fx/build.py [cell ...]

With names, only those cells are drawn again. Then: python3 tools/forge/pack.py fx
Writes assets/textures/fx_shapes.png and fx_noise.png, and Dots/Effects/atlas.json."""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

from brush import CELL, small
from cells import STILL
from films import FILMS
from noise import noise

ROOT = Path(__file__).resolve().parents[3]
SHAPES = ROOT / "assets/textures/fx_shapes.png"
# Eight cells a row, from the top left.
PLACES = dict(
    glow=0, spark=1, dust=2, ember=3, flare=4, streak=5, ring=6, ringThin=7,
    crack=8, crackWide=9, scorch=10, rune=11, wheel=12, seal=13, claw=14, fang=15,
    smoke=16, flame=32, burst=48,
    slash=56, slashThin=57, petal=58, shard=59, feather=60, veil=61, chain=62, wisp=63)
TILES = ("veil", "chain")  # these fill their cell to its edges
LIT = ("dust", "smoke")  # here g is light from above, not heat


def main(names):
    if names and SHAPES.exists():
        sheet = np.array(Image.open(SHAPES).convert("RGB"))
    else:
        sheet, names = np.zeros((8 * CELL, 8 * CELL, 3), np.uint8), names or list(PLACES)

    def put(cell, channels):
        row, column = divmod(cell, 8)
        picture = np.dstack([small(c) if c.shape[0] > CELL else c for c in channels])
        sheet[row * CELL:(row + 1) * CELL, column * CELL:(column + 1) * CELL] = (np.clip(picture, 0, 1) * 255 + 0.5).astype(np.uint8)

    for name in names:
        if name in FILMS:
            for i, channels in enumerate(FILMS[name]()):
                put(PLACES[name] + i, channels)
        elif name in STILL:
            put(PLACES[name], STILL[name]())
    Image.fromarray(sheet).save(SHAPES, optimize=True)
    if len(names) == len(PLACES) or "noise" in names:
        Image.fromarray(noise()).save(ROOT / "assets/textures/fx_noise.png")
    counts = {"smoke": 16, "flame": 16, "burst": 8}
    atlas = {}
    for name, cell in PLACES.items():
        atlas[name] = {"cell": cell}
        if name in counts:
            atlas[name]["frames"] = counts[name]
        if name in TILES:
            atlas[name]["tile"] = True
        if name in LIT:
            atlas[name]["lit"] = True
    lines = ",\n".join(f'  "{name}": {json.dumps(about)}' for name, about in atlas.items())
    (ROOT / "Dots/Effects/atlas.json").write_text('{"cells": {\n' + lines + "\n}}\n")


if __name__ == "__main__":
    main(sys.argv[1:])
