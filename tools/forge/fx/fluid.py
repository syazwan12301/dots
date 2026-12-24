"""A small gas simulation: smoke and fire in a box, and what they look like from the front with light from above.
(Blender's own, Mantaflow, doesn't run in its Python module.)

Grids run up, away from us, and to the right. Lengths are cells, times are steps."""
import numpy as np
from scipy import fft
from scipy.ndimage import gaussian_filter, map_coordinates


class Gas:
    def __init__(self, tall, deep, wide):
        self.shape = (tall, deep, wide)
        self.at = np.stack(np.meshgrid(*(np.arange(n, dtype=np.float32) for n in self.shape), indexing="ij"))
        self.speed = np.zeros((3, *self.shape), np.float32)
        self.smoke = np.zeros(self.shape, np.float32)
        self.heat = np.zeros(self.shape, np.float32)
        k = [fft.fftfreq(tall), fft.fftfreq(deep), fft.rfftfreq(wide)]
        self.k = np.stack(np.meshgrid(*(v.astype(np.float32) for v in k), indexing="ij")) * 2 * np.pi
        self.kk = (self.k**2).sum(0)
        self.kk[0, 0, 0] = 1

    def share(self):
        """Places as shares of the width, 0 in the middle, up, away and right."""
        middle = np.array([(n - 1) / 2 for n in self.shape], np.float32).reshape(3, 1, 1, 1)
        return (self.at - middle) / self.shape[2]

    def carried(self, field, back):
        """The field moved along, by looking back to where each bit came from and then forth again to mend the blur."""
        there = map_coordinates(field, back, order=1, mode="constant")
        again = map_coordinates(there, 2 * self.at - back, order=1, mode="constant")
        mended = there + 0.5 * (field - again)
        # Never beyond what was near, or it would ring.
        near = map_coordinates(field, np.rint(back), order=0, mode="constant")
        low, high = np.minimum(near, there) * 0.8, np.maximum(near, there) * 1.15
        return np.clip(mended, low, high)

    def step(self, lift=0.0, swirl=0.0, grow=None, drag=0.0, wind=None):
        u = self.speed
        u[0] += lift * self.heat
        if wind is not None:
            u += wind
        if swirl:
            # Gives back the small eddies that the grid swallows.
            d = lambda f, axis: (np.roll(f, -1, axis) - np.roll(f, 1, axis)) * 0.5
            w = np.stack([d(u[2], 1) - d(u[1], 2), d(u[0], 2) - d(u[2], 0), d(u[1], 0) - d(u[0], 1)])
            size = np.sqrt((w**2).sum(0))
            slope = np.stack([d(size, axis) for axis in range(3)])
            slope /= np.sqrt((slope**2).sum(0)) + 1e-5
            u += swirl * np.stack([slope[1] * w[2] - slope[2] * w[1], slope[2] * w[0] - slope[0] * w[2], slope[0] * w[1] - slope[1] * w[0]])
        # Gas can't be squeezed: take away whatever flows in or out of a point, except where it is meant to expand.
        wave = fft.rfftn(u, axes=(1, 2, 3), workers=2)
        out = (self.k * wave).sum(0)
        if grow is not None:
            out = out + 1j * fft.rfftn(grow, workers=2)
        u = fft.irfftn(wave - self.k * out / self.kk, self.shape, axes=(1, 2, 3), workers=2).astype(np.float32) * (1 - drag)
        back = self.at - u
        self.speed = np.stack([map_coordinates(u[i], back, order=1, mode="constant") for i in range(3)])
        self.smoke = self.carried(self.smoke, back)
        self.heat = self.carried(self.heat, back)


def looked_at(smoke, heat, thick=0.05, shade=0.045, bright=0.05):
    """Opacity, light from above and fire, seen from the front."""
    smoke = gaussian_filter(smoke, 0.6)
    above = np.cumsum(gaussian_filter(smoke, 0.8)[::-1], 0)[::-1]
    sun = np.exp(-shade * above)
    # Light that has bounced about inside: softer, and never quite gone.
    near = np.exp(-shade * 0.35 * (above + 3 * gaussian_filter(smoke, 5)))
    light = 0.76 * sun + 0.24 * near
    hides = 1 - np.exp(-thick * smoke)
    left = np.cumprod(np.concatenate([np.ones_like(hides[:, :1]), 1 - hides[:, :-1]], 1), 1)
    cover = (left * hides).sum(1)
    lit = (left * hides * light).sum(1) / np.maximum(cover, 1e-3)
    fire = 1 - np.exp(-bright * (left * heat).sum(1))
    return cover[::-1], lit[::-1], fire[::-1]


def clumps(shape, seed, size, sharp=1.0):
    """Lumpy numbers around 0 to break up what would be too even."""
    rng = np.random.default_rng(seed)
    total = 0
    for k in (1, 0.5, 0.25):
        v = gaussian_filter(rng.normal(size=shape).astype(np.float32), size * k, mode="wrap")
        total = total + v / v.std() * k**0.8
    return total * sharp
