"""The moving cells: smoke, flame and burst, from the gas simulation. Each yields its pictures as shape, heat, edge
and light from above."""
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates

from brush import CELL, step
from fluid import Gas, clumps, looked_at

INNER = 238  # the picture inside the cell's margin


def cell(channels, frame):
    """Fits the pictures into a cell. `frame`: middle up and right, and height, as shares of the simulated box."""
    out = []
    for v in channels:
        n = v.shape[0]
        up, right, tall = frame
        box = ((0.5 + right - tall / 2) * n, (0.5 - up - tall / 2) * n, (0.5 + right + tall / 2) * n, (0.5 - up + tall / 2) * n)
        small = Image.fromarray(v.astype(np.float32)).transform((INNER, INNER), Image.EXTENT, box, Image.BICUBIC)
        full = np.zeros((CELL, CELL), np.float32)
        full[9:9 + INNER, 9:9 + INNER] = np.asarray(small)
        out.append(np.clip(full, 0, 1))
    return out


LINE = np.abs((np.arange(CELL) + 0.5) / CELL * 2 - 1)
VIGNETTE = np.minimum.outer(step(0.93, 0.80, LINE), step(0.93, 0.80, LINE))


def dressed(cover, lit, fire, frame):
    """Shape, heat, edge, light. The edge is how deep in the cloud a point lies."""
    cover, lit, fire = cell((cover, lit, fire), frame)
    cover = cover * VIGNETTE
    deep = np.clip(gaussian_filter(cover, 5) * 0.7 + cover * 0.45, 0, 1)
    return cover, fire * VIGNETTE, deep * step(0, 0.10, cover), np.clip(lit, 0, 1)


def ball(at, radius, *middle):
    away = np.sqrt(sum((at[i] - middle[i]) ** 2 for i in range(3)))
    return np.clip((radius - away) / 0.02, 0, 1)


def smoke(size=192):
    """A puff that bursts out, folds over itself, and thins to shreds."""
    gas = Gas(size, size // 2, size)
    at, k = gas.share(), size / 192
    rng = np.random.default_rng(12)
    push = np.zeros_like(gas.speed)
    for i in range(44):
        # Evenly round a ball, like the seeds of a sunflower.
        high = 1 - (2 * i + 1) / 44
        way = np.array([high, np.sin(i * 2.4) * np.sqrt(1 - high**2), np.cos(i * 2.4) * np.sqrt(1 - high**2)])
        blob = ball(at, rng.uniform(0.026, 0.060), *(way * (0.040, 0.075, 0.098)[i % 3]))
        gas.smoke = np.maximum(gas.smoke, blob * rng.uniform(0.7, 1.2))
        push = np.where(blob > 0.5, way.reshape(3, 1, 1, 1) * rng.uniform(0.5, 1.3) * k, push)
    gas.smoke = (gas.smoke * np.clip(0.95 + 0.30 * clumps(gas.shape, 21, 5 * k), 0.2, 1.7)).astype(np.float32)
    eddies = np.stack([clumps(gas.shape, 31 + i, 7 * k) + 0.7 * clumps(gas.shape, 41 + i, 2.6 * k) for i in range(3)])
    gas.speed = (push + eddies * 1.05 * k * (gas.smoke > 0.02)).astype(np.float32)
    middle = np.exp(-(np.sqrt((at**2).sum(0)) / 0.09) ** 2).astype(np.float32)
    shown, steps = 0, [1, 2, 4, 6, 8, 11, 14, 17, 21, 25, 30, 35, 41, 47, 54, 62]
    for i in range(1, steps[-1] + 1):
        gas.heat = gas.smoke
        gas.step(lift=0.010 * k, swirl=0.42, grow=middle * 0.20 if i < 10 else None, drag=0.010)
        if i in steps:
            t = shown / 15
            cover, lit, _ = looked_at(gas.smoke, gas.smoke * 0, thick=(0.16 * (1 - t) ** 1.4 + 0.020) / k, shade=(0.20 * (1 - t) + 0.09) / k)
            yield dressed(cover, lit, cover * 0, (0.01 + 0.05 * t, 0, 0.42 + 0.30 * t**0.7))
            shown += 1


def flame(size=192):
    """A tongue of fire: it licks up, tears off its root and burns out."""
    gas = Gas(size, size // 2, size)
    at, k = gas.share(), size / 192
    start, end = 63, 92
    steps = np.rint(np.linspace(start, end, 16)).astype(int).tolist()
    for i in range(1, end + 1):
        life = 1 - step(66, 80, i)
        if life > 0:
            sway = 0.030 * np.sin(i * 0.31) + 0.014 * np.sin(i * 0.83)
            root = ball(at, 0.074 * (0.45 + 0.55 * life), -0.385, 0, sway)
            root = root * np.clip(1.0 + 0.55 * np.roll(clumps(gas.shape, 401, 5 * k), i * 2, 0), 0.1, 1.8)
            gas.heat = np.maximum(gas.heat, root.astype(np.float32))
            gas.speed[0] = np.maximum(gas.speed[0], root * 2.4 * k)
        gas.step(lift=0.36 * k, swirl=0.34, drag=0.045)
        gas.heat = np.clip(gas.heat * 0.985 - 0.021 - 0.012 * (1 - life) - 0.10 * step(0.22, 0.44, at[0]), 0, 2)
        # Fire that has left the picture must not come in again from below.
        gas.heat[int(size * 0.94):] = 0
        if i in steps:
            cover, lit, fire = looked_at(gas.heat**0.8, gas.heat**2, thick=0.15 / k, shade=0.02 / k, bright=0.065 / k)
            yield dressed(cover, lit, fire, (-0.08, 0, 0.80))


def burst(size=192):
    """The blast: a white ball that throws tongues of fire, tears open from the middle and leaves a shell of smoke.
    Gas alone never throws anything, so here streamers fly and drag their fire behind them, and turbulence tears it."""
    shape = (size, size // 2, size)
    k = size / 192
    at = np.stack(np.meshgrid(*(np.arange(n, dtype=np.float32) for n in shape), indexing="ij"))
    middle = np.array([(n - 1) / 2 for n in shape]).reshape(3, 1, 1, 1)
    r = np.sqrt((((at - middle) / size) ** 2).sum(0))
    rng = np.random.default_rng(68)
    count, bits = 150, 44
    way = rng.normal(size=(count, 3))
    way /= np.linalg.norm(way, axis=1, keepdims=True)
    # A few fly far, most don't. Neighbours fly together, so that it bursts in tongues and not in needles.
    leads = rng.normal(size=(15, 3))
    leads /= np.linalg.norm(leads, axis=1, keepdims=True)
    near = (way @ leads.T).max(1)
    far = 0.15 + 0.27 * np.clip((near - 0.80) / 0.20, 0, 1) ** 1.3 * rng.uniform(0.6, 1.0, count) + rng.uniform(0, 0.05, count)
    eddies = np.stack([clumps(shape, 71 + i, 9 * k) + 0.6 * clumps(shape, 81 + i, 3.2 * k) for i in range(3)])
    grain = clumps(shape, 91, 4.5 * k)
    for frame, t in enumerate((0.05, 0.12, 0.21, 0.32, 0.45, 0.60, 0.78, 1.0)):
        gone = 1 - np.exp(-4.6 * t)
        smoke, heat = np.zeros(shape, np.float32), np.zeros(shape, np.float32)
        share = np.linspace(0, 1, bits)
        for group, wide in enumerate((3.2, 5.0, 7.5)):
            mine = np.arange(count) % 3 == group
            # Each streamer reaches from where it began to break off to its head.
            along = far[mine, None] * gone * (0.35 * gone + (1 - 0.35 * gone) * share)
            spot = way[mine, None] * along[..., None] * np.array([1, 0.62, 1]) * size + middle.reshape(3)
            cells = np.clip(np.rint(spot).astype(int), 0, np.array(shape) - 1).reshape(-1, 3).T
            size_ = wide * k * (0.55 + 0.9 * t)
            weight = size_**3 / (along.shape[0] * 1.0) * 2.0
            drops, fires = np.zeros(shape, np.float32), np.zeros(shape, np.float32)
            full = np.broadcast_to(0.45 + 0.75 * np.sin(np.pi * share**0.8), along.shape).ravel()
            np.add.at(drops, tuple(cells), full * weight)
            np.add.at(fires, tuple(cells), full * weight * np.broadcast_to(1.15 - 0.55 * share, along.shape).ravel())
            smoke += gaussian_filter(drops, size_)
            heat += gaussian_filter(fires, size_)
        ball_ = np.clip((0.06 + 0.17 * gone - r) / 0.05, 0, 1) * np.clip((r - 0.20 * step(0.35, 1.0, t)) / 0.06, 0, 1)
        smoke, heat = smoke * 1.4 + ball_, heat * 1.4 + ball_
        tear = eddies * (1.2 + 7.0 * t**0.8) * k
        smoke, heat = (map_coordinates(v, at + tear, order=1) for v in (smoke, heat))
        torn = np.clip((np.clip(smoke, 0, 1.4) + 0.24 * grain - 0.34 - 0.24 * t) / 0.30, 0, 1)
        smoke = torn * np.clip(smoke, 0.3, 1.2)
        heat = torn * np.clip(heat - 1.25 * t**1.1 + 0.30 * grain * t, 0, 1.4)
        cover, lit, fire = looked_at(smoke, heat, thick=(0.26 - 0.17 * t) / k, shade=(0.13 - 0.06 * t) / k, bright=0.10 / k)
        yield dressed(cover, lit, fire, (0, 0, 0.92))


FILMS = dict(smoke=smoke, flame=flame, burst=burst)
