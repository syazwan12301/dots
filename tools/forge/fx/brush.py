"""What the cells are drawn with: noise, distances and soft steps on a square of numbers.

A cell is drawn four times too large and then averaged, so that its edges are clean. Coordinates run
from -1 to 1, x to the right and y up."""
import numpy as np
from scipy import ndimage

CELL, OVER = 256, 4
N = CELL * OVER
MARGIN = 10 / CELL * 2  # empty border, as a share of the half width, so that mipmaps don't mix neighbours
_line = (np.arange(N) + 0.5) / N * 2 - 1
X, Y = np.meshgrid(_line, -_line)
R, A = np.hypot(X, Y), np.arctan2(Y, X)


def step(low, high, v):
    t = np.clip((v - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def lattice(x, y, seed, period=0):
    """Smooth noise from 0 to 1 with one bump a unit. With a period it repeats."""
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = x - xi, y - yi
    fx, fy = fx * fx * fx * (fx * (fx * 6 - 15) + 10), fy * fy * fy * (fy * (fy * 6 - 15) + 10)
    turn = np.random.default_rng(seed).uniform(0, 2 * np.pi, (256, 256))

    def corner(i, j):
        a, b = xi + i, yi + j
        if period:
            a, b = a % period, b % period
        t = turn[b % 256, a % 256]
        return np.cos(t) * (x - xi - i) + np.sin(t) * (y - yi - j)

    low = corner(0, 0) * (1 - fx) + corner(1, 0) * fx
    high = corner(0, 1) * (1 - fx) + corner(1, 1) * fx
    return np.clip((low * (1 - fy) + high * fy) * 0.75 + 0.5, 0, 1)


def fbm(x, y, seed, octaves=5, fall=0.5, period=0):
    total, weight, share = 0, 0, 1.0
    for i in range(octaves):
        k = 2**i
        total = total + share * lattice(x * k, y * k, seed + i, period * k)
        weight += share
        share *= fall
    return total / weight


def ridge(x, y, seed, octaves=4, period=0):
    """Noise with sharp crests, like torn fibres."""
    total, weight, share = 0, 0, 1.0
    for i in range(octaves):
        k = 2**i
        total = total + share * (1 - np.abs(lattice(x * k, y * k, seed + i, period * k) * 2 - 1)) ** 2
        weight += share
        share *= 0.5
    return total / weight


def inside(mask):
    """How far each point of a shape lies from its edge, in cell halves."""
    return ndimage.distance_transform_edt(mask) * 2 / N


def soft(v, size):
    """Blurs by `size` cell halves."""
    return ndimage.gaussian_filter(v, size * N / 2)


def bounds():
    """1 inside the margin and 0 on the border."""
    away = 1 - np.maximum(np.abs(X), np.abs(Y))
    return step(MARGIN * 0.55, MARGIN * 1.6, away)


def polygon(*points):
    """A filled shape with soft edges, from corners in cell coordinates."""
    from PIL import Image, ImageDraw

    image = Image.new("L", (N, N))
    ImageDraw.Draw(image).polygon([((x + 1) / 2 * N, (1 - y) / 2 * N) for x, y in points], fill=255)
    return np.asarray(image, float) / 255


def turned(angle):
    """X and Y as seen after turning the paper by `angle` radians."""
    c, s = np.cos(angle), np.sin(angle)
    return X * c + Y * s, -X * s + Y * c


def small(v):
    return v.reshape(CELL, OVER, CELL, OVER).mean((1, 3))
