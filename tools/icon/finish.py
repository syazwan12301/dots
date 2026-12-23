"""Turns a rendered frame of linear light into a picture: bloom, tone curve, grain."""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter


def load(path, width, height):
    return np.fromfile(path, np.float32).reshape(height, width, 3)


def curve(x):
    """A filmic shoulder (the usual ACES fit), so bright light rolls off to white."""
    return np.clip((x * (2.51 * x + 0.03)) / (x * (2.43 * x + 0.59) + 0.14), 0, 1)


def encode(x):
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - 0.055)


def finish(light, exposure=1.0, bloom=0.10, grain=0.010, vignette=0.25, seed=7):
    height, width, _ = light.shape
    light = light * exposure
    glow = np.zeros_like(light)
    bright = np.minimum(light, 12)
    for size, share in ((0.004, 0.40), (0.014, 0.30), (0.045, 0.20), (0.13, 0.10)):
        glow += share * gaussian_filter(bright, (size * height, size * height, 0))
    light = light * (1 - bloom) + glow * bloom
    y, x = np.mgrid[0:height, 0:width]
    far = np.hypot((x - width / 2) / width, (y - height / 2) / height) / 0.7071
    light *= (1 - vignette * far ** 2.4)[..., None]
    picture = encode(curve(light))
    dust = np.random.default_rng(seed).normal(0, grain, (height, width, 1))
    return np.clip(picture + dust * (0.4 + picture.mean(2, keepdims=True)), 0, 1)


def save(picture, path):
    Image.fromarray((picture * 255 + 0.5).astype(np.uint8), "RGB").save(path, optimize=True)
