#!/usr/bin/env python3
"""Packs assets/textures/<name>_{color,normal,orm}.png into ASTC textures in KTX files, with mipmaps.
Also noise.png, detail.png, sky.png, fx_shapes.png and fx_noise.png, which hold plain numbers and not a material.

pack.py            all that changed
pack.py brute maw  only these
pack.py fx         the textures of the effects
Needs: pip install astc-encoder-py==0.1.12 texture2ddecoder==1.0.6 (and archspec, which the first one uses)
"""
import glob
import os
import struct
import sys

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
SOURCES = os.path.join(HERE, "../../assets/textures")
MODELS = os.path.join(HERE, "../../Dots/Models")
BLOCK = {"color": 5, "normal": 4, "orm": 6, "noise": 0, "detail": 4, "sky": 4, "shapes": 4}
# Not sets of three, and named without an ending. Noise has four channels that have nothing in common, which ASTC
# can't do well, so it isn't compressed.
SINGLE = ("noise", "detail", "sky", "fx_shapes", "fx_noise")
FORMATS = {0: 0x8058, 4: 0x93B0, 5: 0x93B2, 6: 0x93B4}
KTX = b"\xabKTX 11\xbb\r\n\x1a\n"
RGB, RGBA = 0x1907, 0x1908


def to_linear(c):
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def to_srgb(c):
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * np.maximum(c, 1e-6) ** (1 / 2.4) - 0.055)


def halved(a):
    h, w = a.shape[:2]
    down, across = min(h, 2), min(w, 2)
    return a.reshape(h // down, down, w // across, across, -1).mean((1, 3))


def levels(kind, picture, normals=None):
    """The picture and its mipmaps as bytes."""
    a = picture.astype(float) / 255
    if kind == "color":
        rgb = to_linear(a[..., :3])
        mask = a[..., 3:]
        while True:
            yield np.dstack([to_srgb(rgb), mask])
            if len(rgb) == 1:
                return
            rgb, mask = halved(rgb), halved(mask)
    if kind == "sky":
        # Holds square roots of light. The smaller ones get their own dither, or the dark sky would show bands.
        light, random = a**2, np.random.default_rng(1)
        yield a
        while max(light.shape[:2]) > 1:
            light = halved(light)
            yield np.sqrt(light) + random.uniform(-0.5, 0.5, light.shape) / 255
        return
    # Averages of unit normals get shorter where the surface is rough at a finer scale.
    n = None if normals is None else normals[..., :3].astype(float) / 127.5 - 1
    if n is not None:
        n = n / np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6)
    while True:
        if kind == "normal":
            yield n / np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-6) / 2 + 0.5
        elif n is not None and n.shape == a[..., :3].shape:
            # What the mipmap loses in bumps it gets back as roughness, or distant metal would sparkle.
            short = np.clip(np.linalg.norm(n, axis=2), 0.05, 1)
            spread = np.minimum((1 - short**2) / (short * (3 - short**2)), 0.2)
            out = a.copy()
            out[..., 1] = np.clip(a[..., 1] ** 4 + spread, 0, 1) ** 0.25
            yield out
        else:
            yield a
        size = len(n) if kind == "normal" else len(a)
        if size == 1:
            return
        a = halved(a)
        n = None if n is None else halved(n)


def compress(kind, picture, srgb, block):
    from astc_encoder import ASTCConfig, ASTCContext, ASTCImage, ASTCProfile, ASTCSwizzle, ASTCType

    h, w = picture.shape[:2]
    data = picture if picture.shape[2] == 4 else np.dstack([picture, np.full((h, w), 255, np.uint8)])
    if not block:
        return data.tobytes()
    swizzle = "rgba" if kind in ("color", "shapes") else "rgb1"
    context = ASTCContext(ASTCConfig(ASTCProfile.LDR_SRGB if srgb else ASTCProfile.LDR, block, block, 1, 90), 2)
    return context.compress(ASTCImage(ASTCType.U8, w, h, 1, data.tobytes()), ASTCSwizzle.from_str(swizzle))


def pack(source, out):
    kind = os.path.basename(source)[:-4].rsplit("_", 1)[-1]
    block, srgb = BLOCK[kind], kind == "color"
    image = Image.open(source)
    picture = np.array(image.convert("RGBA" if srgb or kind == "shapes" or not block else "RGB"))
    if srgb and "A" not in image.getbands():
        picture[..., 3] = 0
    h, w = picture.shape[:2]
    if w != h * (2 if kind == "sky" else 1) or w & (w - 1):
        raise ValueError(f"{source} is {w} x {h}; it has to be square (the sky twice as wide as high) and a power of two")
    normals = None
    if kind in ("normal", "orm"):
        beside = source.rsplit("_", 1)[0] + "_normal.png"
        if os.path.exists(beside):
            normals = np.array(Image.open(beside).convert("RGB"))
    body, count, first = b"", 0, None
    for level in levels(kind, picture, normals):
        data = compress(kind, (np.clip(level, 0, 1) * 255 + 0.5).astype(np.uint8), srgb, block)
        first = first or data
        body += struct.pack("<I", len(data)) + data
        count += 1
    note = b"KTXorientation\0S=r,T=d\0"
    pairs = struct.pack("<I", len(note)) + note + b"\0" * (-len(note) % 4)
    head = KTX + struct.pack("<13I", 0x04030201, 0 if block else 0x1401, 1, 0 if block else RGBA,
                             FORMATS[block] + (0x20 if srgb else 0), RGBA if srgb or kind == "shapes" or not block else RGB, w, h, 0, 0, 1, count, len(pairs))
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    with open(out, "wb") as f:
        f.write(head + pairs + body)
    # Look at it with another decoder than the one that made it.
    if block:
        import texture2ddecoder
        first = np.frombuffer(texture2ddecoder.decode_astc(first, w, h, block, block), np.uint8).reshape(h, w, 4)[..., [2, 1, 0, 3]].tobytes()
    back = np.frombuffer(first, np.uint8).reshape(h, w, 4)
    error = np.mean((back[..., :3].astype(float) - picture[..., :3]) ** 2)
    quality = 99 if error == 0 else 10 * np.log10(255**2 / error)
    print(f"{os.path.basename(out)}: {w}, {f'{block}x{block}' if block else 'uncompressed'}, {count} mipmaps, {os.path.getsize(out) // 1024} KB, {quality:.1f} dB")
    return quality


def main():
    names, weak = set(sys.argv[1:]), []
    for source in sorted(glob.glob(SOURCES + "/*.png")):
        stem = os.path.basename(source)[:-4]
        name, _, kind = stem.rpartition("_")
        if stem in SINGLE:
            name = name or stem
        elif not name or kind not in BLOCK or kind in SINGLE:
            continue
        out = os.path.join(MODELS, stem + ".ktx")
        if names and name not in names:
            continue
        if not names and os.path.exists(out) and os.path.getmtime(out) >= os.path.getmtime(source):
            continue
        if pack(source, out) < 30:
            weak.append(stem)
    if weak:
        print("Look at these, they lost a lot:", ", ".join(weak))


if __name__ == "__main__":
    main()
