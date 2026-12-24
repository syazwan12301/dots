"""Four noises that repeat, one in each channel: soft cloud, cells, streaks and cracks."""
import numpy as np
from scipy import ndimage

SIZE = 512


def waves(slope, seed, stretch=(1, 1)):
    """Cloud made of waves, so it repeats by itself. A steeper slope is smoother."""
    rng = np.random.default_rng(seed)
    fy, fx = np.meshgrid(np.fft.fftfreq(SIZE) * SIZE, np.fft.fftfreq(SIZE) * SIZE, indexing="ij")
    f = np.hypot(fy * stretch[1], fx * stretch[0])
    f[0, 0] = 1
    size = f ** -slope * (f > 2.5) * np.exp(-((f / 90) ** 2))
    return np.fft.ifft2(np.fft.fft2(rng.normal(size=(SIZE, SIZE))) * size).real


def even(v):
    """Spreads the values so that each occurs as often as any other: eaten away at a share, that share is gone."""
    order = np.argsort(np.argsort(v.ravel()))
    return (order / (v.size - 1)).reshape(v.shape)


def points(count, seed):
    """Distances to the nearest and the second nearest of some points, repeating."""
    from scipy.spatial import cKDTree

    p = np.random.default_rng(seed).uniform(0, SIZE, (count, 2))
    y, x = np.mgrid[0:SIZE, 0:SIZE]
    d, _ = cKDTree(p, boxsize=SIZE).query(np.dstack([y, x]).reshape(-1, 2), k=2)
    return d[:, 0].reshape(SIZE, SIZE), d[:, 1].reshape(SIZE, SIZE)


def noise():
    soft = even(waves(1.75, 1))
    cells = 0
    for count, share, seed in ((60, 1.0, 2), (260, 0.5, 3), (1000, 0.22, 4)):
        near, _ = points(count, seed)
        cells = cells + share * near * np.sqrt(count)
    streaky = even(waves(1.35, 5, (0.16, 1.0)))
    cracked = 0
    rows, columns = np.mgrid[0:SIZE, 0:SIZE]
    dy, dx = waves(1.6, 8), waves(1.6, 9)
    for count, share, seed in ((46, 1.0, 6), (190, 0.6, 7)):
        near, next_ = points(count, seed)
        line = np.exp(-(next_ - near) / 5.0)
        shifted = [rows + dy / dy.std() * 5, columns + dx / dx.std() * 5]
        cracked = np.maximum(cracked, share * ndimage.map_coordinates(line, shifted, order=1, mode="grid-wrap"))
    channels = [soft, 1 - even(cells), streaky, np.clip(cracked, 0, 1)]
    return (np.dstack(channels) * 255 + 0.5).astype(np.uint8)
