"""The still cells of the effects atlas. Each function gives (shape, heat, edge) and sometimes (alpha), all from 0 to 1.

- shape: how much of it is there.
- heat: where it is hottest.
- edge: what goes last when it is eaten away. Marks on the ground hold the order in which they are drawn
  instead, from the middle outwards, so running the erosion backwards writes them into the stone.
- alpha: for marks on the ground the distance to their lip, 0.5 on it, so that they stay sharp at any size.
  For smoke and dust light from above.

Whatever flies or stands points up. A slash is a straight strip: its edge is the top, and it cuts to the right."""
import numpy as np
from scipy import ndimage

from brush import (
    A, MARGIN, N, R, X, Y, bounds, fbm, inside, lattice, polygon, ridge, soft, step, turned)


def lip(mask):
    """How far it is to the edge of a mark: 0.5 on it, and 0 or 1 eight texels away."""
    away = ndimage.distance_transform_edt(mask <= 0.5) - ndimage.distance_transform_edt(mask > 0.5)
    return np.clip(0.5 - away / N * 2 / 0.125, 0, 1)


def solid(mask, roundness=0.10):
    """Heat and edge of a flat shape: hottest where it is thickest."""
    deep = inside(mask > 0.5)
    return np.clip(deep / roundness, 0, 1), np.clip(deep / max(deep.max(), 1e-6), 0, 1) ** 0.6


def upwards(v):
    """Drawn as if it flew to the right, which is easier to think of, and then stood up."""
    return tuple(np.rot90(c) for c in v)


def bristles(v, u, seed, count):
    """The hairs of a brush: each has its own strength, and where it starts and runs dry."""
    hair = lattice(v * count, 0.5 + u * 0.7, seed)
    tuft = lattice(v * count * 0.22, 3.5 + u * 0.4, seed + 1)
    fine = lattice(v * count * 3.1, 6.5 + u * 1.1, seed + 2)
    return np.clip((hair * 0.45 + tuft * 0.35 + fine * 0.20 - 0.5) * 2.1 + 0.5, 0, 1)


# MARK: Lights

def glow():
    v = np.clip(1 - R / 0.94, 0, 1)
    return v**2.6, np.exp(-((R / 0.16) ** 2)), v


def spark():
    """A dart of white-hot metal: a round head, and a tail that cools."""
    u = np.clip((X + 0.92) / 1.84, 0, 1)
    head = np.sqrt(np.clip(1 - ((u - 0.90) / 0.10).clip(0) ** 2, 0, 1))
    half = (0.012 + 0.135 * u**2.6) * head + 1e-4
    core = np.exp(-((Y / half) ** 2) * 1.3) * step(0, 0.30, u) * (head > 0)
    halo = 0.42 * np.exp(-np.hypot((X - 0.62) / 0.30, Y / 0.13) ** 1.5) * bounds()
    shape = np.clip(core * (0.35 + 0.65 * u) + halo, 0, 1)
    heat = np.exp(-((Y / (half * 0.6)) ** 2)) * step(0.45, 0.92, u) * (head > 0)
    return upwards((shape, heat, shape * (0.2 + 0.8 * u)))


def flare():
    """The flash of a hard blow: a torn white core, and splinters of light with no order to them. None has a partner
    opposite and none lies level or upright, or it would be a star."""
    c, q = np.cos(A), np.sin(A)
    ragged = R * (1 + 1.1 * (ridge(c * 2.3 + 5, q * 2.3 + 5, 51, 3) - 0.45))
    shape, heat = np.exp(-((ragged / 0.10) ** 1.4)), np.exp(-((ragged / 0.07) ** 2))
    # Degrees, where it begins and ends, half its width, how far its line misses the middle, strength.
    splinters = [(24, 0.02, 0.84, 0.046, 0.012, 1.0), (39, 0.07, 0.40, 0.066, -0.020, 0.95), (52, 0.03, 0.66, 0.022, 0.016, 0.85),
                 (71, 0.16, 0.36, 0.024, -0.020, 0.75), (13, 0.10, 0.52, 0.018, -0.024, 0.75), (118, 0.03, 0.21, 0.040, 0.012, 0.85),
                 (156, 0.05, 0.32, 0.028, -0.014, 0.80), (197, 0.03, 0.17, 0.030, 0.008, 0.75), (236, 0.03, 0.27, 0.044, -0.010, 0.85),
                 (319, 0.03, 0.58, 0.036, 0.018, 0.95), (334, 0.05, 0.29, 0.054, -0.014, 0.90),
                 # Broken off, and a little out of line with where they came from.
                 (29, 0.60, 0.80, 0.022, -0.050, 0.80), (57, 0.70, 0.83, 0.017, 0.040, 0.65), (163, 0.42, 0.54, 0.015, 0.035, 0.60),
                 (312, 0.62, 0.74, 0.018, -0.040, 0.65)]
    for degrees, start, end, wide, miss, power in splinters:
        x, y = turned(np.radians(degrees))
        t = np.clip((x - start) / (end - start), 0, 1)
        # Thickest a fifth of the way out, then a long point, with one side straighter than the other.
        half = wide * np.minimum(t / 0.20, 1) ** 0.6 * (1 - t) ** 0.8 + 1e-4
        off = (y - miss * np.clip(x / 0.3, 0, 1)) / np.where(y > miss, half, half * 0.6)
        light = np.exp(-np.abs(off) ** 1.7) * (t > 0) * (t < 1) * power * (1 - 0.55 * t)
        shape, heat = np.maximum(shape, light), np.maximum(heat, light**1.5 * (1 - 0.7 * t))
    shape = np.clip(shape + 0.10 * np.exp(-((R / 0.34) ** 2)), 0, 1) * bounds()
    return shape, heat, np.clip(shape, 0, 1) * step(0.95, 0, R)


def streak():
    """Speed: threads of light drawn out behind one bright one."""
    u = np.clip((X + 0.94) / 1.88, 0, 1)
    shape = heat = 0
    rng = np.random.default_rng(22)
    threads = [(0.0, 0.0, 1.0, 0.060, 1.0)]
    for i in range(17):
        off = rng.normal(0, 0.15)
        length = rng.uniform(0.40, 0.92) * (1 - 0.8 * abs(off))
        end = rng.uniform(0.62, 0.97) - abs(off) * 0.5
        threads.append((off, max(end - length, 0.02), end, rng.uniform(0.006, 0.017), rng.uniform(0.30, 0.85)))
    for off, start, end, wide, power in threads:
        t = np.clip((u - start) / (end - start), 0, 1)
        # Thin tail, full three quarters along, sharp tip.
        half = wide * np.sin(np.pi * t**2.0) ** 0.9 + 1e-4
        y = Y - off * (0.55 + 0.45 * u) - 0.012 * np.sin(u * 7 + off * 40)
        line = np.exp(-((y / half) ** 2) * 1.2) * (t > 0) * (t < 1) * step(0, 0.25, t)
        shape, heat = np.maximum(shape, line * power), np.maximum(heat, line**2 * power**2 * step(0.35, 0.85, t))
    veil_ = 0.22 * np.exp(-((Y / (0.05 + 0.20 * u)) ** 2)) * np.sin(np.pi * u**1.6).clip(0)
    return upwards((np.clip(shape + veil_, 0, 1), heat, np.clip(shape + veil_, 0, 1) * (0.25 + 0.75 * u)))


def ring():
    """A wave of force: a hard front and torn threads dragged behind it."""
    warp = (fbm(np.cos(A) * 2.2 + 9, np.sin(A) * 2.2 + 9, 31, 3) - 0.5) * 0.02
    r = R + warp
    front = step(0.90, 0.865, r)
    back = np.clip((r - 0.40) / 0.47, 0, 1)
    fibre = ridge(np.cos(A) * 11 + R * 0.6 + 9, np.sin(A) * 11 + 9, 33, 4)
    body = front * step(0.62, 1.25, back**1.8 * 0.9 + fibre * 0.70)
    lip = np.exp(-(((r - 0.858) / 0.022) ** 2))
    return np.clip(body * 0.85 + lip, 0, 1), np.clip(lip + 0.35 * body * back**4, 0, 1), back * front * (0.45 + 0.55 * fibre)


def ringThin():
    """One line of light, struck by hand: it swells and thins."""
    swell = fbm(np.cos(A) * 1.6 + 5, np.sin(A) * 1.6 + 5, 41, 3)
    width = 0.008 + 0.022 * step(0.35, 0.72, swell)
    r = np.abs(R - 0.855 + (swell - 0.5) * 0.025)
    line = np.exp(-((r / width) ** 2) * 1.2)
    return np.clip(line + 0.20 * np.exp(-r / 0.035), 0, 1) * bounds(), np.exp(-((r / width) ** 2) * 4), line * (0.25 + 0.75 * step(0.35, 0.70, swell))


# MARK: Small matter

def dust():
    n = fbm(X * 1.7 + 4, Y * 1.7 + 4, 51, 5)
    body = np.clip(1 - R / (0.52 + 0.62 * (n - 0.35)), 0, 1)
    above = np.cumsum(body * (0.4 + 1.2 * n), 0) / N * 2
    light = np.clip(1.05 * np.exp(-2.6 * above) + (n - 0.5) * 0.8, 0.05, 0.99)
    return step(0, 0.85, body) * (0.6 + 0.4 * n) * bounds(), body * 0, np.clip(body * 1.2, 0, 1), light


def ember():
    """A burning chip: a torn crust round a hot heart."""
    r = R * (1 + 0.55 * (fbm(np.cos(A) * 1.3 + 7, np.sin(A) * 1.3 + 7, 61, 2) - 0.5)) * (1 + 0.28 * np.cos(A * 2 + 0.6))
    n = fbm(X * 4 + 3, Y * 4 + 3, 62, 4)
    body = step(0.50, 0.44, r + (n - 0.5) * 0.16)
    heat = np.clip(step(0.46, 0.05, r) * 0.75 + step(0.50, 0.64, n) * 0.6, 0, 1) * body
    return np.clip(body * (0.45 + 0.55 * heat) + 0.18 * np.exp(-((R / 0.50) ** 2)) * bounds(), 0, 1), heat, body * step(0.5, 0, r)


def shard():
    """A splinter of stone or light with flat faces."""
    corners = [(-0.10, 0.90), (0.20, 0.46), (0.33, -0.06), (0.16, -0.60), (-0.05, -0.88), (-0.27, -0.42), (-0.30, 0.18)]
    ribs = [(-0.10, 0.90), (0.02, 0.30), (0.07, -0.22), (-0.05, -0.88)]
    whole = polygon(*corners)
    left = polygon(*ribs, (-0.27, -0.42), (-0.30, 0.18))
    low = polygon((0.02, 0.30), (0.33, -0.06), (0.16, -0.60), (-0.05, -0.88), (0.07, -0.22))
    grain = fbm(X * 6 + 9, Y * 2 + 9, 71, 4)
    shade = 0.52 + 0.40 * left + 0.16 * low * (1 - left) + (grain - 0.5) * 0.25
    crease = soft(np.abs(ndimage.sobel(left * 2 + low)) > 0.4, 0.006) * whole
    rim = np.clip(1 - inside(whole > 0.5) / 0.035, 0, 1) * whole * (0.4 + 0.6 * left)
    return whole * np.clip(shade, 0, 1), np.clip(crease * 1.5 + rim * 0.8, 0, 1), solid(whole)[1]


def petal():
    """A blade of light, bent like a leaf in a gust."""
    u = np.clip((Y + 0.90) / 1.80, 0, 1)
    x = X - 0.30 * np.sin(u * 2.5 - 0.4) + 0.14
    half = 0.34 * np.sin(np.pi * u**0.72) ** 1.15 + 1e-4
    side = x / half
    fibre = ridge(side * 2.6 + 4, u * 1.3 + 4, 81, 3)
    body = step(1.0, 0.90, np.abs(side)) * (u > 0) * (u < 1)
    shape = body * np.clip(0.42 + 0.45 * fibre + 0.35 * step(-0.2, -1, side), 0, 1)
    vein = np.exp(-(((side + 0.12) / 0.09) ** 2)) * step(1, 0.6, u)
    heat = body * np.clip(vein + np.exp(-(((side + 0.93) / 0.10) ** 2)), 0, 1)
    return np.clip(shape + heat * 0.5, 0, 1) * body, heat, body * np.clip(1 - np.abs(side), 0, 1) ** 0.6 * (0.35 + 0.65 * np.sin(np.pi * u))


def feather():
    """A feather of ash: barbs on a bent quill, split in places."""
    u = np.clip((Y + 0.88) / 1.76, 0, 1)
    bend = 0.22 * (u - 0.35) ** 2 - 0.05
    x = X - bend
    vane = step(0.13, 0.24, u)
    left, right = 0.25 * np.sin(np.pi * np.clip(u * 0.96, 0, 1) ** 0.6) ** 0.8, 0.17 * np.sin(np.pi * np.clip(u * 0.98, 0, 1) ** 0.7) ** 0.8
    half = np.where(x < 0, left, right) * vane + 1e-4
    slant = u - np.abs(x) * 1.15
    barb = 0.5 + 0.5 * np.sin(slant * 175 + 2.2 * np.sin(slant * 23))
    split = step(0.60, 0.70, lattice(slant * 9 + np.where(x < 0, 3, 17), np.where(x < 0, 0.5, 5.5) + 0 * x, 91)) * step(0.15, 0.6, np.abs(x) / half)
    body = step(1.0, 0.86, np.abs(x) / half + 0.10 * barb) * (1 - split)
    quill = np.exp(-((x / (0.016 * (1.15 - u))) ** 2)) * step(0, 0.02, u) * step(1, 0.96, u)
    body, quill = (part * (np.abs(Y) < 0.89) for part in (body, quill))
    shape = np.clip(body * (0.45 + 0.40 * barb) + quill, 0, 1)
    return shape, np.clip(quill + body * 0.35 * step(0.6, 1, np.abs(x) / half), 0, 1), np.clip(body * (1 - np.abs(x) / half) + quill, 0, 1) * (1 - 0.4 * u)


def wisp():
    """A soul on its way: a bright head on the right and two veils that trail behind it."""
    u = np.clip((X + 0.92) / 1.78, 0, 1)
    shape = heat = 0
    for bend, width, seed, power in ((0.20, 0.15, 101, 1.0), (-0.24, 0.11, 104, 0.8), (0.02, 0.20, 107, 0.7)):
        back = (1 - u) ** 1.2
        y = Y - bend * np.sin(u * 4.4 + bend * 9) * back * 1.6 - (fbm(X * 1.6 + 8, Y * 0.4 + 8, seed, 3) - 0.5) * 0.55 * back
        half = width * (0.12 + u**1.1) * step(1.02, 0.86, u) + 1e-3
        fibre = 0.45 + 0.75 * ridge(X * 1.1 + 5, (y / half) * 1.5 + 5, seed + 1, 3)
        strand = np.exp(-((y / half) ** 2) * 1.3) * step(0, 0.35, u) * fibre
        shape, heat = np.maximum(shape, strand * power), heat + strand**2 * step(0.55, 0.95, u) * power
    head = np.exp(-(((X - 0.64) / 0.20) ** 2 + (Y / 0.15) ** 2) * 1.5)
    shape, heat = np.clip(shape + head, 0, 1) * bounds(), np.clip(head**1.6 + heat * 0.35, 0, 1) * bounds()
    return upwards((shape, heat, np.clip(shape * (0.2 + 0.8 * u), 0, 1)))


# MARK: Blows

def slash_body(reach, seed, hairs):
    """The geometry bends the strip and tapers both ends, so this fills it, and only tears it."""
    u, v = np.clip((X + 0.97) / 1.94, 0, 1), np.clip((0.95 - Y) / 1.90, -0.1, 1)
    v = v + 0.018 * np.sin(u * 5.0 + seed) * v  # no ruled lines
    hair = bristles(v, u, seed, hairs)
    d = v / reach
    # How dry the brush is here: towards the tail, and towards the inner side.
    dry = 1.12 * (1 - u) ** 1.35 * (0.62 + 0.80 * d) + 0.80 * np.clip(d, 0, 2) ** 1.5
    wet = hair * 0.80 + 0.44 - dry
    body = step(0.0, 0.16, wet) * step(-0.004, 0.010, v)
    # The front is torn as well, but short.
    front = 1.0 - 0.10 * lattice(v * hairs * 0.8, 0.5 + 0 * u, seed + 5) - 0.10 * d
    body = body * step(front + 0.004, front - 0.012, u) * step(0.0, 0.05, u)
    keen = np.exp(-((v / (0.030 + 0.030 * u)) ** 2)) * step(0.05, 0.45, u)
    inner = np.exp(-(((wet - 0.10) / 0.07) ** 2)) * step(0.35, 0.9, u) * 0.55
    glow_ = np.exp(-d / 0.30) * hair
    shape = body * np.clip(0.18 + 0.62 * hair**1.3 + 0.55 * glow_ + keen, 0, 1)
    heat = body * np.clip(keen + 0.55 * glow_ * step(0.3, 0.9, u) + inner * hair, 0, 1)
    edge = body * np.clip(wet * 0.95, 0.03, 1) * (0.30 + 0.70 * u)
    return shape, heat, edge


def slash():
    return slash_body(0.98, 111, 26)


def slashThin():
    return slash_body(0.40, 121, 40)


def facets(x, stretch, count, seed):
    """Flat planes of random tilt, as stone breaks: the light each one gets."""
    rng = np.random.default_rng(seed)
    seeds = np.c_[rng.uniform(-0.7, 0.7, count), rng.uniform(-1, 1, count)]
    away = np.stack([np.hypot((x - a) * stretch, Y - b) for a, b in seeds])
    return rng.uniform(0.12, 0.88, count)[np.argmin(away, 0)]


def hot_crack(x, points, wide):
    """A crack along the points that thins as it goes."""
    near = np.full_like(X, 9.0)
    length = len(points) - 1
    for k, ((ax, ay), (bx, by)) in enumerate(zip(points[:-1], points[1:])):
        dx, dy = bx - ax, by - ay
        t = np.clip(((x - ax) * dx + (Y - ay) * dy) / (dx * dx + dy * dy), 0, 1)
        near = np.minimum(near, np.hypot(x - ax - dx * t, Y - ay - dy * t) / (wide * (1.05 - 0.75 * (k + t) / length)))
    return step(1.0, 0.55, near)


def fang():
    """One tooth of the jaw that closes on prey: broken black slag, snapped in steps, with the fire showing at its
    edges and in a few cracks. Big forms only, as it is seen small and nine at a time."""
    u = np.clip((Y + 0.90) / 1.80, 0, 1)
    spine = -0.14 + 0.62 * u**2.0

    def profile(steps, seed):
        # Straight runs between corners, and ledges where a piece broke off.
        rng = np.random.default_rng(seed)
        at = np.linspace(0, 1, 15) + np.r_[0, rng.uniform(-0.022, 0.022, 13), 0]
        out = 0.70 * (1 - at) ** 0.86 + np.r_[0, rng.uniform(-0.034, 0.034, 13) * (1.1 - at[1:-1]), 0]
        width_ = np.interp(u, at, out)
        for ledge, deep in steps:
            slope = np.clip((u - ledge) / 0.30, 0, 1)
            width_ = width_ - np.where(u > ledge, deep * (1 - slope), 0) + np.where(u <= ledge, deep * 0.45 * np.clip(1 - (ledge - u) / 0.12, 0, 1), 0)
        return np.maximum(width_, 0)

    left, right = profile(((0.24, 0.11), (0.52, 0.09), (0.77, 0.05)), 151), profile(((0.36, 0.10), (0.64, 0.07)), 158)
    x = X - spine
    mask = (x > -left) & (x < right) & (Y > -0.90) & (Y < 0.90)
    deep = ndimage.distance_transform_edt(np.pad(mask, ((0, N // 4), (0, 0)), mode="edge"))[:N] / N * 2  # the base has no edge

    plane = facets(x, 1.5, 22, 155)
    light = np.clip(plane + 0.22 * (x < 0) - 0.10 + 0.5 * step(0.10, 0.0, deep) * (x < 0) - 0.25 * step(0.10, 0.0, deep) * (x > 0), 0.05, 0.98)

    # Each comes in from an edge, kinks and forks. None runs along the tooth.
    cracks = np.max([
        hot_crack(x, [(-0.62, -0.42), (-0.36, -0.30), (-0.20, -0.40), (0.06, -0.22), (0.20, -0.27)], 0.034),
        hot_crack(x, [(-0.20, -0.40), (-0.12, -0.60), (0.03, -0.66)], 0.022),
        hot_crack(x, [(0.52, -0.20), (0.33, -0.02), (0.14, 0.00), (-0.02, 0.14)], 0.030),
        hot_crack(x, [(0.14, 0.00), (0.08, -0.12)], 0.018),
        hot_crack(x, [(-0.38, 0.12), (-0.18, 0.24), (-0.08, 0.19), (0.08, 0.36)], 0.026),
        hot_crack(x, [(-0.08, 0.19), (0.01, 0.10)], 0.015),
        hot_crack(x, [(0.20, 0.48), (0.06, 0.54), (-0.02, 0.50)], 0.020)], axis=0)
    rim = step(0.050, 0.016, deep) * step(0.03, 0.16, u) + step(0.86, 0.97, u)
    heat = np.clip(rim + cracks * step(0.05, 0.14, u), 0, 1) * mask
    side = np.where(x < 0, -x / (left + 1e-4), x / (right + 1e-4))
    edge = mask * np.clip(0.25 + 0.75 * (1 - side), 0, 1) * (1 - 0.65 * u)
    return mask * 0.86, heat, edge, light * mask + 0.5 * (1 - mask)


def husk():
    """Half the stone shell of a figure that is torn in two: half a head, a shoulder and the cloak on the left, and the
    break on the right, a little hollow. Thick and blunt all over."""
    from scipy.interpolate import PchipInterpolator

    y = np.clip(Y, -0.90, 0.90)
    skin = PchipInterpolator([-0.90, -0.84, -0.55, -0.15, 0.10, 0.20, 0.27, 0.33, 0.42, 0.58, 0.72, 0.83, 0.90],
                             [-0.20, -0.26, -0.33, -0.44, -0.54, -0.51, -0.38, -0.14, -0.05, -0.13, -0.10, 0.02, 0.19])(y)
    corner = np.array([(-0.90, 0.30), (-0.76, 0.37), (-0.70, 0.27), (-0.50, 0.31), (-0.44, 0.19), (-0.24, 0.23), (-0.12, 0.13), (0.02, 0.26),
                       (0.08, 0.19), (0.26, 0.28), (0.33, 0.37), (0.44, 0.28), (0.58, 0.40), (0.66, 0.33), (0.80, 0.44), (0.90, 0.38)])
    broken = np.interp(y, *corner.T)
    mask = (X > skin) & (X < broken) & (np.abs(Y) < 0.90)
    deep = ndimage.distance_transform_edt(np.pad(mask, ((0, N // 4), (0, 0)), mode="edge"))[:N] / N * 2
    # The wall of the shell shows along the break, then its shadowed hollow.
    wall = 0.075 + 0.030 * np.interp(y, corner[:, 0] + 0.05, np.arange(len(corner)) % 3 - 1.0)
    into = broken - X
    face = step(wall + 0.008, wall - 0.008, into)
    round_ = np.clip((X - skin) / (broken - skin + 1e-3), 0, 1)
    # It bends away from the light below the shoulder and below the chin.
    slope = np.gradient(ndimage.gaussian_filter1d(skin[:, 0], 12)) * -1
    top = np.clip(0.5 - slope[:, None] * 0.25, 0.1, 0.9) * (1 - round_) + 0.5 * round_
    light = 0.50 * facets(X, 1.3, 26, 164) + 0.72 * top - 0.12 + 0.34 * step(0.10, 0.0, deep) * (into > 0.2) * step(-0.35, 0.05, Y)
    light = light * (1 - 0.55 * step(0.30, 0.09, into)) * (1 - face) + face * (0.55 + 0.35 * facets(X, 0.5, 40, 167))
    cracks = np.max([hot_crack(X, [(0.17, -0.10), (0.02, -0.02), (-0.08, -0.12), (-0.26, -0.04)], 0.028),
                     hot_crack(X, [(-0.08, -0.12), (-0.12, -0.28)], 0.017),
                     hot_crack(X, [(0.34, 0.50), (0.22, 0.55), (0.14, 0.48)], 0.022),
                     hot_crack(X, [(0.28, -0.56), (0.12, -0.50), (0.04, -0.60)], 0.022)], axis=0)
    heat = np.clip(step(0.052, 0.014, into) + cracks, 0, 1) * mask
    edge = mask * np.clip(0.06 + 0.94 * into / 0.80, 0.03, 1) ** 0.9
    return mask * 0.95, heat, edge, np.clip(light, 0.05, 0.98) * mask + 0.5 * (1 - mask)


# MARK: Marks on the ground

def fracture(seed, plates, ends, reach, width, closed):
    """Stone breaks along the shortest way out: straight runs, sharp kinks, and forks that thin as they divide.
    The seams between random plates are the ways it could take. Cracks to a few far ends share their ways, and the
    more ends a stretch leads to, the wider it stands."""
    from PIL import Image, ImageDraw
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import dijkstra
    from scipy.spatial import Voronoi

    rng = np.random.default_rng(seed)
    angle, far = rng.uniform(0, 2 * np.pi, plates), 1.5 * rng.uniform(0, 1, plates) ** 0.72
    seams = Voronoi(np.c_[np.cos(angle) * far, np.sin(angle) * far])
    points = seams.vertices
    pairs = np.array([p for p in seams.ridge_vertices if -1 not in p])
    pairs = pairs[(np.abs(points[pairs]).max((1, 2)) < 1 - MARGIN * 1.5)]
    long = np.linalg.norm(points[pairs[:, 0]] - points[pairs[:, 1]], axis=1)
    effort = long * rng.uniform(0.75, 1.5, len(long))
    ways = coo_matrix((effort, pairs.T), shape=(len(points),) * 2).tocsr()
    middle = int(np.argmin(np.hypot(*points.T) + (np.bincount(pairs.ravel(), minlength=len(points)) == 0) * 9))
    points = points - points[middle] * np.clip(1 - np.hypot(*points.T) / 0.5, 0, 1)[:, None]
    cost, before = dijkstra(ways, directed=False, indices=middle, return_predecessors=True)
    r = np.hypot(*points.T)

    load = {}
    for i in range(ends):
        # Ends spread round the middle, near and far in turn.
        aim, want = (i + rng.uniform(-0.35, 0.35)) / ends * 2 * np.pi, reach * (1.0 if i % 2 else rng.uniform(0.45, 0.8))
        miss = np.hypot(points[:, 0] - np.cos(aim) * want, points[:, 1] - np.sin(aim) * want)
        at = int(np.argmin(np.where(np.isfinite(cost), miss, 9)))
        while at != middle and before[at] >= 0:
            load[(before[at], at)] = load.get((before[at], at), 0) + 1
            at = before[at]
    # Near the middle whole plates come loose.
    for a, b in pairs:
        if max(r[a], r[b]) < closed * rng.uniform(0.5, 1.1) and (a, b) not in load and (b, a) not in load:
            load[(a, b) if r[a] < r[b] else (b, a)] = 0.35

    image, when = Image.new("L", (N, N)), Image.new("F", (N, N))
    pen, clock = ImageDraw.Draw(image), ImageDraw.Draw(when)
    place = lambda p: ((p[0] + 1) / 2 * N, (1 - p[1]) / 2 * N)
    wide = lambda ends_, r_: max(width * min(ends_, 9) ** 0.55 * np.clip(1.08 - r_ / (reach * 1.05), 0.10, 1), 0.007)
    for (a, b), ends_ in load.items():
        p, q = points[a], points[b]
        away = np.array([p[1] - q[1], q[0] - p[0]]) / (np.hypot(*(q - p)) + 1e-9)
        # A long run is never one straight line: it steps aside once or twice.
        bits = max(int(np.hypot(*(q - p)) / 0.055), 1)
        line = [p + (q - p) * i / bits + away * (rng.normal(0, 0.010) if 0 < i < bits else 0) for i in range(bits + 1)]
        half = [wide(ends_, np.hypot(*c)) / 2 * (rng.uniform(0.55, 1.35) if 0 < i < bits else 1) for i, c in enumerate(line)]
        pen.polygon([place(c + away * h) for c, h in zip(line, half)] + [place(c - away * h) for c, h in zip(line[::-1], half[::-1])], fill=255)
        for c, h in ((line[0], half[0]), (line[-1], half[-1])):
            pen.regular_polygon((*place(c), max(h * N / 2, 1.5)), 5, rotation=rng.uniform(0, 72), fill=255)
        for i in range(bits):
            clock.line([place(line[i]), place(line[i + 1])], fill=float(1 + np.hypot(*line[i + 1])), width=int(0.045 * N / 2))
    # Chips knocked out of the lips, sharp cornered.
    for a, b in list(load):
        if rng.random() < 0.45:
            c = points[a] + (points[b] - points[a]) * rng.uniform(0.2, 0.8)
            size = width * rng.uniform(0.35, 0.8) * np.clip(1.1 - np.hypot(*c) / reach, 0.15, 1)
            turn_, corner = rng.uniform(0, 6.28), rng.normal(0, width * 0.35, 2)
            pen.polygon([place(c + corner + size * k * np.array([np.cos(turn_ + j), np.sin(turn_ + j)])) for j, k in ((0, 1.2), (2.2, 0.8), (4.0, 0.7))], fill=255)

    dx, dy = ((fbm(X * 24 + s, Y * 24 + s, seed + s, 2) - 0.5) * 0.010 * N / 2 for s in (3, 13))
    rows, columns = np.mgrid[0:N, 0:N]
    mask = ndimage.map_coordinates(np.asarray(image, float) / 255, [rows + dy, columns + dx], order=1)
    deep = inside(mask > 0.5)
    when = np.asarray(when, float)
    near = ndimage.distance_transform_edt(when == 0, return_distances=False, return_indices=True)
    share = np.clip(1 - (when[near[0], near[1]] - 1) / (reach * 1.05), 0, 1)
    heat = np.clip(deep / 0.014, 0, 1) * (0.25 + 0.75 * share)
    around = np.exp(-ndimage.distance_transform_edt(mask < 0.5) * 2 / N / 0.020) * 0.22 * share
    return np.clip(mask + around, 0, 1) * bounds(), heat * mask, np.clip(share, 0.02, 1) ** 0.8, lip(mask)


def crack():
    return fracture(163, plates=420, ends=17, reach=0.95, width=0.026, closed=0.10)


def crackWide():
    return fracture(178, plates=300, ends=34, reach=1.0, width=0.024, closed=0.62)


def scorch():
    """What a blast leaves: burnt black in the middle, soot thrown outwards in tongues."""
    c, s = np.cos(A), np.sin(A)
    tongue = ridge(c * 5.5 + 9 + R * 0.5, s * 5.5 + 9, 183, 4)
    long = fbm(c * 3.1 + 6, s * 3.1 + 6, 186, 3)
    limit = 0.62 + 0.34 * (long - 0.40) + 0.50 * (tongue - 0.45)
    grain = fbm(X * 9 + 4, Y * 9 + 4, 187, 4)
    body = step(0, 0.42, limit - R + (grain - 0.5) * 0.20)
    heat = np.clip(ridge(X * 3.2 + 5, Y * 3.2 + 5, 189, 4) * 1.5 - 0.72, 0, 1) * step(0.50, 0.10, R)
    return body * (0.72 + 0.28 * grain) * step(0.95, 0.80, R), heat, np.clip((limit - R) / 0.6, 0, 1)


# The mason's marks: every stroke is a wedge cut in stone.

def carve(strokes, order, seed):
    """Rough lips, a deep middle and a few chips, as a chisel leaves them."""
    mask = np.clip(np.max(strokes, axis=0), 0, 1)
    rows, columns = np.mgrid[0:N, 0:N]
    dx, dy = ((fbm(X * 10 + s, Y * 10 + s, seed + s, 4) - 0.5) * 0.020 * N / 2 for s in (2, 12))
    mask = ndimage.map_coordinates(mask, [rows + dy, columns + dx], order=1)
    chips = step(0.655, 0.675, fbm(X * 16 + 7, Y * 16 + 7, seed + 20, 3))
    near = soft(mask, 0.012)
    mask = np.clip(mask + chips * step(0.18, 0.40, near) - 0.8 * chips * step(0.9, 0.7, near) * mask, 0, 1)
    deep = inside(mask > 0.5)
    wear = 0.74 + 0.26 * step(0.32, 0.60, fbm(X * 3 + 3, Y * 3 + 3, seed + 30, 4))
    halo = np.exp(-ndimage.distance_transform_edt(mask < 0.5) * 2 / N / 0.022) * 0.16
    return np.clip(mask * wear + halo * (mask < 0.5), 0, 1) * bounds(), np.clip(deep / 0.016, 0, 1) * mask * wear, order, lip(mask)


def arc(r, width, gaps=0, open_=0.0, turn=0.0):
    """A ring as wide as `width`, with `gaps` openings of `open_` radians, their ends cut square."""
    band = step(width / 2 + 0.003, width / 2 - 0.003, np.abs(R - r))
    if gaps:
        part = 2 * np.pi / gaps
        away = np.abs((A - turn + part / 2) % part - part / 2) * R
        band = band * step(open_ * r / 2 - 0.003, open_ * r / 2 + 0.003, away)
    return band


def about(count, turn=0.0):
    """Coordinates inside one of `count` equal sectors: along the radius, and across it. Also the sector's number."""
    part = 2 * np.pi / count
    k = np.round((A - turn) / part)
    a = A - turn - k * part
    return R * np.cos(a), R * np.sin(a), k.astype(int) % count


def wedge(along, across, start, end, wide, narrow=0.0):
    """A chisel stroke: wide at `start`, narrow at `end`."""
    t = (along - start) / (end - start)
    half = wide / 2 + (narrow - wide) / 2 * np.clip(t, 0, 1)
    return step(-0.004, 0.004, half - np.abs(across)) * (t > 0) * (t < 1)


def lozenge(along, across, middle, tall, wide):
    return step(1.03, 0.97, np.abs(along - middle) / tall + np.abs(across) / wide)


def rune():
    """The Vigil's circle: a ring that four spear points have broken open, and the tallies of a watch between them."""
    along, across, _ = about(4, np.pi / 2)
    strokes = [arc(0.860, 0.050, 4, 0.30, np.pi / 2), arc(0.790, 0.014, 4, 0.36, np.pi / 2), arc(0.470, 0.030, 4, 0.42, np.pi / 4)]
    # A spear point has a hollow down its middle.
    point = np.maximum(wedge(along, across, 0.70, 0.945, 0.150), wedge(-along, across, -0.70, -0.565, 0.150))
    strokes.append(point * (1 - wedge(along, across, 0.62, 0.90, 0.030)))
    tick, side, number = about(48, np.pi / 2 + np.pi / 48)
    k = number % 12
    middle = (k >= 1) & (k <= 10)
    tall = np.isin(k, (1, 5, 6, 10))
    strokes.append(wedge(tick, side, 0.735, 0.600, 0.036, 0.008) * (middle & tall))
    strokes.append(wedge(tick, side, 0.735, 0.665, 0.030, 0.006) * (middle & ~tall))
    strokes.append(lozenge(tick, side, 0.628, 0.024, 0.018) * np.isin(k, (3, 8)))
    along, across, _ = about(4, np.pi / 4)
    strokes += [lozenge(along, across, 0.470, 0.060, 0.032), wedge(along, across, 0.415, 0.300, 0.034, 0.004)]
    strokes.append(arc(0.560, 0.010, 4, 0.30, np.pi / 2))
    return carve(strokes, np.clip(1.02 - R, 0.03, 1), 191)


def wheel():
    """The wheel of Twist: four scythes run clockwise from a jagged hub to a toothed rim."""
    strokes = [arc(0.905, 0.026), arc(0.735, 0.016)]
    tooth, side, _ = about(32)
    strokes.append(wedge(tooth, side + (tooth - 0.75) * 0.62, 0.750, 0.895, 0.082, 0.012))
    # The scythes: a point's angle, minus the bend its radius asks for.
    bend = (R - 0.26) * 2.05
    part = np.pi / 2
    a = (A + bend + part / 2) % part - part / 2
    t = np.clip((R - 0.27) / 0.44, 0, 1)
    half = 0.200 * np.sin(np.pi * np.clip(0.10 + t * 0.90, 0, 1)) ** 0.7 * (1 - 0.35 * t)
    across = a * R
    blade = step(-0.004, 0.004, half - np.abs(across)) * (R > 0.27) * (R < 0.715)
    strokes.append(blade * (1 - step(-0.004, 0.004, half * 0.36 - np.abs(across + half * 0.30)) * (t > 0.10) * (t < 0.82)))
    a2 = (A + bend * 1.1 + part) % part - part / 2
    strokes.append(step(-0.004, 0.004, 0.018 * (1 - t) - np.abs(a2 * R)) * (R > 0.33) * (R < 0.70))
    spike, side, number = about(11, 0.1)
    reach = 0.19 + 0.12 * ((number * 7 % 11) / 10)
    core = (np.abs(side - (spike - 0.12) * 0.25) < (reach - spike).clip(0) * 0.42) * (R > 0.105)
    strokes.append(np.maximum(core, arc(0.118, 0.030)) * 1.0)
    return carve(strokes, np.clip(1.02 - R, 0.03, 1), 201)


def seal():
    """The brand of a bounty: three claw marks inside a collar of teeth."""
    strokes = [arc(0.885, 0.034), arc(0.640, 0.044, 3, 0.20, -np.pi / 2)]
    tooth, side, number = about(24, np.pi / 24)
    strokes.append(wedge(tooth, side, 0.870, np.where(number % 2, 0.715, 0.765), 0.120, 0.004))
    for x, top, foot, wide in ((-0.250, 0.300, -0.330, 0.115), (0.0, 0.420, -0.450, 0.135), (0.250, 0.300, -0.330, 0.115)):
        t = np.clip((top - Y) / (top - foot), 0, 1)
        half = wide / 2 * (1 - t) ** 0.75 * step(-0.01, 0.16, t) ** 0.6
        strokes.append(step(-0.004, 0.004, half - np.abs(X - x - 0.055 * (t - 0.4) ** 2)) * (Y < top) * (Y > foot))
    along, across, _ = about(3, -np.pi / 2)
    strokes.append(lozenge(along, across, 0.640, 0.055, 0.040))
    return carve(strokes, np.clip(1.02 - R, 0.03, 1), 211)


# MARK: Cells that repeat, within the part of the cell that the shader reads

ACROSS, UP = X / 0.968, Y / 0.968


def veil():
    """A curtain of light for columns and domes. It repeats both ways; the shader lets it fade upwards."""
    x, y = (ACROSS + 1) * 4, (UP + 1) * 0.5  # 8 bumps round, 1 up
    fine = lambda k, seed: 1 - np.abs(repeat(x * k, y * 2, 8 * k, 2, seed) * 2 - 1)
    folds = repeat(x * 0.5, y * 1, 4, 1, 221)
    rays = fine(1, 223) * 0.5 + fine(2, 224) * 0.3 + fine(4, 225) * 0.2
    v = np.clip((rays * 0.75 + folds * 0.55 - 0.42) / 0.62, 0, 1)
    return v**1.25, step(0.62, 0.95, v), v


def repeat(x, y, across, up, seed):
    """Smooth noise that repeats after `across` and `up` units."""
    xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
    fx, fy = step(0, 1, x - xi), step(0, 1, y - yi)
    value = np.random.default_rng(seed).uniform(0, 1, (up, across))
    at = lambda i, j: value[(yi + j) % up, (xi + i) % across]
    return (at(0, 0) * (1 - fx) + at(1, 0) * fx) * (1 - fy) + (at(0, 1) * (1 - fx) + at(1, 1) * fx) * fy


def chain():
    """Two links of a chain, one flat and one on edge. It repeats sideways, along a beam."""
    x = (ACROSS + 2) % 2 - 1
    ends = lambda centre, half, tall: np.hypot(np.maximum(np.abs((ACROSS - centre + 1) % 2 - 1) - half, 0), Y / tall)
    flat = np.abs(ends(0.0, 0.34, 1.35) - 0.30)
    edge = np.hypot(np.maximum(np.abs(np.abs(x) - 1) - 0.40, 0) * 1.1, Y)
    link, bar = step(0.105, 0.085, flat), step(0.125, 0.105, edge)
    over = bar * (np.abs(x) > 0.36)
    mask = np.maximum(link, bar)
    round_ = np.where(over > 0.5, np.sqrt(np.clip(1 - (edge / 0.125) ** 2, 0, 1)), np.sqrt(np.clip(1 - (flat / 0.105) ** 2, 0, 1)))
    lit = np.clip(0.30 + 0.55 * round_ + 0.35 * np.clip(Y * 2.2, -0.6, 1) * (1 - over) + 0.25 * over * (Y > 0), 0, 1)
    gap = np.clip(np.abs(flat - 0.105) / 0.030, 0.25, 1) * over + (1 - over)
    return mask * lit * np.where(over > 0.5, 1, gap), mask * round_**6 * step(-0.1, 0.2, Y + 0.05), mask * round_


STILL = dict(
    glow=glow, spark=spark, dust=dust, ember=ember, flare=flare, streak=streak, ring=ring, ringThin=ringThin,
    crack=crack, crackWide=crackWide, scorch=scorch, rune=rune, wheel=wheel, seal=seal, husk=husk, fang=fang,
    slash=slash, slashThin=slashThin, petal=petal, shard=shard, feather=feather, veil=veil, chain=chain, wisp=wisp)
