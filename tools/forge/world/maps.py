"""Seamless image maths shared by the battlefield scripts. Every map wraps round at its edges."""
import numpy as np
from PIL import Image
from scipy import ndimage

Image.MAX_IMAGE_PIXELS = None


def linear(srgb):
    return np.where(srgb <= 0.04045, srgb / 12.92, ((srgb + 0.055) / 1.055) ** 2.4)


def srgb(value):
    value = np.clip(value, 0, 1)
    return np.where(value <= 0.0031308, value * 12.92, 1.055 * value ** (1 / 2.4) - 0.055)


def smoothstep(low, high, x):
    t = np.clip((x - low) / (high - low), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    return a + (b - a) * t


def blur(image, sigma):
    """Gaussian blur that wraps."""
    if image.ndim == 3:
        return np.stack([blur(image[..., i], sigma) for i in range(image.shape[2])], -1)
    return ndimage.gaussian_filter(image, sigma, mode="wrap", truncate=3).astype(np.float32)


def noise(size, seed, low, high, slope=1.0):
    """Seamless noise with waves between `low` and `high` per tile, mean 0 and deviation 1."""
    rng = np.random.default_rng(seed)
    fx = np.fft.rfftfreq(size) * size
    fy = np.fft.fftfreq(size) * size
    f = np.hypot(fy[:, None], fx[None, :])
    power = np.where((f >= low) & (f <= high), 1 / np.maximum(f, 1) ** (slope + 0.0), 0)
    spectrum = np.fft.rfft2(rng.standard_normal((size, size))) * power
    out = np.fft.irfft2(spectrum, s=(size, size))
    return ((out - out.mean()) / out.std()).astype(np.float32)


def load(path, size=None):
    """An image as floats from 0 to 1, optionally resized."""
    image = Image.open(path)
    if image.mode.startswith("I"):
        data = np.asarray(image, np.float32) / 65535
        if size:
            data = np.asarray(Image.fromarray(data).resize((size, size), Image.Resampling.BOX))
        return data
    image = image.convert("RGB")
    if size:
        image = image.resize((size, size), Image.Resampling.BOX)
    return np.asarray(image, np.float32) / 255


def normal_map(height, relief, lean=(0, 0)):
    """Tangent space normals, green up (OpenGL). `relief`: how many pixels high a height of 1 is. `lean`: slopes to add."""
    dx = (np.roll(height, -1, 1) - np.roll(height, 1, 1)) * relief / 2 + lean[0]
    dy = (np.roll(height, -1, 0) - np.roll(height, 1, 0)) * relief / 2 + lean[1]
    n = np.stack([-dx, dy, np.ones_like(dx)], -1)
    return n / np.linalg.norm(n, axis=-1, keepdims=True)


def occlusion(height, relief, radii=(3, 8, 20)):
    """How open the sky is above each point, from how far it lies below its surroundings."""
    dark = sum(np.maximum(0, blur(height, r) - height) * relief / r for r in radii) / len(radii)
    return np.clip(1 / (1 + 2.2 * dark), 0, 1)


def save(path, data):
    data = np.clip(data, 0, 1)
    Image.fromarray((data * 255 + 0.5).astype(np.uint8)).save(path, optimize=False, compress_level=6)


class Scan:
    """A photo scan split into relief, colour and roughness, each relative to its own local average."""

    def __init__(self, folder, size=1024, spread=60):
        import glob
        find = lambda label: load(glob.glob(f"{folder}/{label}.*")[0], size)
        flat = lambda image: image[..., 0] if image.ndim == 3 else image
        height = flat(find("height"))
        height = height - blur(height, spread)
        # The normal map holds finer detail than the height map: rebuild that from its slopes.
        n = find("normal") * 2 - 1
        fine = integrate(-n[..., 0] / np.maximum(n[..., 2], 0.2), n[..., 1] / np.maximum(n[..., 2], 0.2))
        fine = fine - blur(fine, spread)
        self.height = np.clip(height / height.std() * 0.4 + fine / fine.std() * 0.6, -3.5, 3.5)
        color = linear(find("color")).astype(np.float32)
        self.color = np.clip(color / np.maximum(blur(color, spread * 1.5), 1e-3), 0, 3)
        rough = flat(find("rough"))
        self.rough = rough - blur(rough, spread)
        self.size = size

    def sample(self, x, y):
        """Relief, colour and roughness at pixel positions."""
        at = np.stack([np.ravel(y), np.ravel(x)])
        read = lambda image: ndimage.map_coordinates(image, at, order=1, mode="grid-wrap").reshape(np.shape(x))
        color = np.stack([read(self.color[..., i]) for i in range(3)], -1)
        return read(self.height), color, read(self.rough)


def integrate(dx, dy):
    """The seamless surface whose slopes are nearest to dx, dy (pixels per pixel)."""
    h, w = dx.shape
    kx = np.fft.rfftfreq(w)[None, :] * 2 * np.pi
    ky = np.fft.fftfreq(h)[:, None] * 2 * np.pi
    k2 = kx * kx + ky * ky
    k2[0, 0] = 1
    spectrum = (-1j * kx * np.fft.rfft2(dx) - 1j * ky * np.fft.rfft2(dy)) / k2
    spectrum[0, 0] = 0
    return np.fft.irfft2(spectrum, s=(h, w)).astype(np.float32)
