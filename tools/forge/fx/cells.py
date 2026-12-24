"""The still cells of the effects atlas. Each function gives (shape, heat, edge), all from 0 to 1.

- shape: how much of it is there.
- heat: where it is hottest.
- edge: what goes last when it is eaten away. Marks on the ground hold the order in which they are drawn
  instead, from the middle outwards, so running the erosion backwards writes them into the stone.

Whatever flies points right. Whatever stands points up."""
import numpy as np
from scipy import ndimage

from brush import (
    A, MARGIN, N, R, X, Y, bounds, fbm, inside, lattice, polygon, ridge, soft, step, turned)


def solid(mask, roundness=0.10):
    """Heat and edge of a flat shape: hottest where it is thickest."""
    deep = inside(mask > 0.5)
    return np.clip(deep / roundness, 0, 1), np.clip(deep / max(deep.max(), 1e-6), 0, 1) ** 0.6


# MARK: Lights

def glow():
    v = np.clip(1 - R / 0.94, 0, 1)
    return v**2.6, np.exp(-((R / 0.16) ** 2)), v


def spark():
    """A dart of white-hot metal: round head on the right, thin tail."""
    u = np.clip((X + 0.90) / 1.80, 0, 1)
    half = 0.17 * u**1.5 * np.sqrt(np.clip(1 - ((u - 0.86) / 0.14).clip(0) ** 2, 0, 1)) + 1e-4
    core = np.exp(-((Y / half) ** 2) * 1.4) * step(0, 0.25, u) * (u < 1)
    halo = np.exp(-((Y / (half * 2.6 + 0.02)) ** 2)) * u**1.5 * step(1, 0.93, u)
    shape = np.clip(core + 0.35 * halo, 0, 1)
    return shape, np.exp(-((Y / (half * 0.55)) ** 2)) * step(0.35, 0.9, u) * (u < 1), shape * (0.25 + 0.75 * u)


def flare():
    """The star of light where steel meets steel: one long uneven ray, a shorter one across, and splinters."""
    rng = np.random.default_rng(5)
    shape, heat = np.exp(-((R / 0.10) ** 1.4)), np.exp(-((R / 0.07) ** 2))
    rays = [(0.05, 0.92, 0.030), (np.pi + 0.05, 0.84, 0.030), (np.pi / 2 + 0.05, 0.52, 0.022), (-np.pi / 2 + 0.05, 0.44, 0.022)]
    rays += [(rng.uniform(0, 2 * np.pi), rng.uniform(0.18, 0.46), rng.uniform(0.006, 0.013)) for _ in range(13)]
    for angle, length, width in rays:
        x, y = turned(angle)
        along = np.clip(1 - x / length, 0, 1) * (x > 0)
        ray = np.exp(-np.abs(y) / (width * along + 1e-4)) * along**0.7
        shape = np.maximum(shape, ray)
        heat = np.maximum(heat, ray**1.6 * along * 0.9)
    return np.clip(shape + 0.10 * np.exp(-((R / 0.34) ** 2)), 0, 1), heat, np.clip(shape, 0, 1) * step(0.95, 0, R)


def streak():
    """Speed: a bundle of fibres that thins out to the left."""
    u = np.clip((X + 0.92) / 1.84, 0, 1)
    fibre = ridge(X * 0.9 + 3, Y * 16, 21, 3)
    half = 0.46 * np.sin(np.pi * u**1.35) ** 0.8 * (0.35 + 0.65 * u) + 1e-4
    across = np.clip(1 - np.abs(Y) / half, 0, 1)
    shape = across**0.7 * step(0.30, 0.78, fibre + across * 0.42) * step(0, 0.12, u)
    heat = np.exp(-((Y / (half * 0.24)) ** 2)) * step(0.2, 0.8, u) * step(1, 0.9, u)
    shape = np.clip(np.maximum(shape * 0.85, heat), 0, 1)
    return shape, heat, shape * (0.3 + 0.7 * u)


def ring():
    """A wave of force: a hard front and torn threads dragged behind it."""
    warp = (fbm(np.cos(A) * 2.2 + 9, np.sin(A) * 2.2 + 9, 31, 3) - 0.5) * 0.06
    r = R + warp
    front = step(0.90, 0.865, r)
    back = np.clip((r - 0.36) / 0.51, 0, 1)
    fibre = ridge(np.cos(A) * 7 + R * 0.8 + 9, np.sin(A) * 7 + 9, 33, 4)
    body = front * step(0.42, 1.05, back**1.5 + fibre * 0.62)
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
    light = np.clip(0.5 + (body - np.roll(body, N // 16, 0)) * 2.2 + (n - 0.5) * 0.7, 0, 1)
    return step(0, 0.85, body) * (0.6 + 0.4 * n) * bounds(), light, np.clip(body * 1.2, 0, 1)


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
    return shape, heat, np.clip(shape * (0.2 + 0.8 * u), 0, 1)


# MARK: Blows

def slash_body(thick, seed, rough):
    """A straight strip, bent by the game: the blade's edge is the top, and it cuts to the right."""
    u, v = np.clip((X + 0.94) / 1.88, 0, 1), np.clip((0.90 - Y) / 1.80, 0, 1)
    width = thick * np.sin(np.pi * np.clip(u, 0, 1) ** 1.9) ** 0.72 * (0.30 + 0.70 * u) + 1e-4
    lean = 0.10 * (1 - u) ** 2 + 0.16 * step(0.86, 1.0, u) ** 2
    d = (v - lean) / width  # 0 on the blade's edge, 1 on the inner side
    fibre = ridge(u * 1.6 + 3, (v - lean) * rough + 3, seed, 4)
    coarse = fbm(u * 2.2 + 7, (v - lean) * rough * 0.35 + 7, seed + 9, 3)
    torn = d * 0.62 + (1 - u) ** 1.7 * 0.95
    body = step(-0.012, 0.012, d) * step(0.0, 0.10, fibre * 0.62 + coarse * 0.66 - torn + 0.04) * step(1.05, 0.98, d)
    body = body * step(0, 0.03, u) * step(1, 0.985, u)
    hot = np.exp(-(((d - 0.07) / 0.07) ** 2)) + 0.55 * np.exp(-d.clip(0) / 0.22) * fibre
    shape = body * np.clip(0.34 + 0.50 * fibre + 0.75 * np.exp(-d.clip(0) / 0.25), 0, 1)
    return shape, np.clip(hot * step(0.12, 0.70, u), 0, 1) * body, np.clip(body * (0.25 + 0.75 * u) * (1.05 - 0.75 * d) * (0.55 + 0.45 * fibre), 0, 1)


def slash():
    return slash_body(0.90, 111, 13)


def slashThin():
    return slash_body(0.34, 121, 26)


def gash(x0, y0, x1, y1, bend, width, seed):
    """One claw's cut from top to bottom, deepest a third of the way down."""
    dx, dy = x1 - x0, y1 - y0
    length = np.hypot(dx, dy)
    t = ((X - x0) * dx + (Y - y0) * dy) / length**2
    side = ((X - x0) * dy - (Y - y0) * dx) / length - bend * np.sin(np.pi * np.clip(t, 0, 1))
    u = np.clip(t, 0, 1)
    half = width * np.sin(np.pi * u**0.62) ** 0.85 + 1e-4
    rag = (fbm(u * 9 + seed, side * 5 + seed, seed, 4) - 0.5) * 0.9 * (0.35 + u)
    d = np.abs(side) / half + rag
    fibre = ridge(u * 2 + seed, side * 22 + 4, seed + 3, 3)
    body = step(1.0, 0.80, d) * (t > 0) * (t < 1) * step(0.0, 0.2, fibre + 1.0 - u * 0.9)
    hot = np.exp(-(((side / half) / 0.34) ** 2)) * body * step(1, 0.75, u)
    return body * np.clip(0.55 + 0.45 * fibre + hot, 0, 1), hot, body * (1 - u * 0.8) * np.clip(1.1 - d, 0, 1)


def claw():
    """Three deep rakes and a shallow fourth, side by side but not alike."""
    cuts = [gash(-0.36, 0.86, -0.80, -0.52, -0.10, 0.066, 131), gash(0.02, 0.90, -0.42, -0.84, -0.12, 0.092, 137),
            gash(0.40, 0.84, 0.02, -0.80, -0.11, 0.080, 143), gash(0.74, 0.62, 0.48, -0.44, -0.07, 0.044, 149)]
    return tuple(np.max([cut[i] for cut in cuts], axis=0) for i in range(3))


def fang():
    """One tooth of the jaw that closes on Devour: root below, tip above, grooved and chipped."""
    u = np.clip((Y + 0.90) / 1.80, 0, 1)
    spine = -0.20 + 0.52 * u**2.1
    half = 0.36 * (1 - u) ** 0.80 * (1 + 0.16 * np.exp(-(((u - 0.10) / 0.07) ** 2))) + 1e-4
    chip = (fbm(X * 7 + 5, Y * 7 + 5, 151, 4) - 0.5) * 0.16
    side = (X - spine) / half
    body = step(1.0, 0.94, np.abs(side) + chip * step(0.05, 0.5, 1 - u)) * (u > 0.004) * (u < 0.998)
    groove = ridge(side * 2.4 + 6, u * 0.9 + 6, 153, 3)
    form = np.clip(0.30 + 0.55 * np.sqrt(np.clip(1 - (side + 0.35) ** 2 * 0.62, 0, 1)) + 0.30 * (groove - 0.5), 0, 1)
    hot = np.exp(-(((side - 0.86) / 0.16) ** 2)) * step(0, 0.35, u) + 0.8 * step(0.80, 1.0, u) + step(0.62, 0.78, groove) * step(0.55, 0, u) * 0.7
    return body * form, np.clip(hot, 0, 1) * body, body * np.clip(0.25 + 0.75 * (1 - np.abs(side)), 0, 1) * (1 - 0.65 * u)


# MARK: Marks on the ground

def grown(seed, mains, reach, width, kinks, branches, rings=0):
    """A fracture that grows from the middle: tips wander, fork at the angles stone forks at, and stop where they meet
    an older crack. Gives the cracks and the length of the way to each point."""
    from PIL import Image, ImageDraw

    rng = np.random.default_rng(seed)
    image, when = Image.new("L", (N, N)), Image.new("F", (N, N))
    pen, clock = ImageDraw.Draw(image), ImageDraw.Draw(when)
    taken = np.zeros((128, 128), int)
    place = lambda x, y: ((x + 1) / 2 * N, (1 - y) / 2 * N)
    tips, name = [], 0
    for i in range(mains):
        angle = (i + rng.uniform(-0.30, 0.30)) / mains * 2 * np.pi
        name += 1
        tips.append([0.0, 0.0, angle, angle, width * rng.uniform(0.7, 1.15), 0.0, reach * rng.uniform(0.62, 1.0), name])
    order = 0
    while order < len(tips):
        x, y, heading, aim, wide, run, limit, me = tips[order]
        order += 1
        first = run
        while run < limit:
            length = rng.uniform(0.018, 0.060)
            if rng.random() < kinks:
                heading = aim + rng.choice([-1, 1]) * rng.uniform(0.35, 0.85)
            else:
                heading += (aim - heading) * 0.45 + rng.normal(0, 0.16)
            to = x + np.cos(heading) * length, y + np.sin(heading) * length
            if max(abs(to[0]), abs(to[1])) > 1 - MARGIN * 1.6:
                break
            cell = int((to[1] + 1) * 64), int((to[0] + 1) * 64)
            met = taken[cell] not in (0, me) and run - first > 0.06
            share = 1 - (run / limit) ** 1.4
            thick = max(wide * (0.12 + 0.88 * share) * rng.uniform(0.62, 1.25), 0.0035)
            nx, ny = -np.sin(heading) * thick / 2, np.cos(heading) * thick / 2
            before = max(wide * (0.12 + 0.88 * (1 - (max(run - length, 0) / limit) ** 1.4)), 0.0035) / 2
            px, py = -np.sin(heading) * before, np.cos(heading) * before
            quad = [place(x + px, y + py), place(to[0] + nx, to[1] + ny), place(to[0] - nx, to[1] - ny), place(x - px, y - py)]
            pen.polygon(quad, fill=255)
            clock.line([place(x, y), place(*to)], fill=1 + run + length, width=int(max(thick * 1.6, 0.03) * N / 2))
            taken[cell] = taken[cell] or me
            run += length
            x, y = to
            if met:
                break
            if rng.random() < branches and run < limit * 0.8:
                side = rng.choice([-1, 1]) * rng.uniform(0.55, 1.15)
                name += 1
                tips.append([x, y, heading + side, aim + side * 0.8, wide * rng.uniform(0.42, 0.72), run, min(limit, run + (limit - run) * rng.uniform(0.35, 0.85)), name])
    for i in range(rings):
        # Where the slab gives way, short cracks run across from one long one to the next.
        r, a, end = rng.uniform(0.22, 0.74), rng.uniform(0, 6.28), rng.uniform(0.35, 1.0)
        points = [(r * (1 + rng.normal(0, 0.05)), a + end * j / 7) for j in range(8)]
        line = [place(np.cos(t) * q, np.sin(t) * q) for q, t in points]
        pen.line(line, fill=255, width=max(int(width * rng.uniform(0.16, 0.42) * N / 2), 3))
        clock.line(line, fill=1 + r * 1.15, width=int(0.03 * N / 2))
    return np.asarray(image, float) / 255, np.asarray(when, float)


def fracture(seed, **shape):
    mask, when = grown(seed, **shape)
    # Broken stone has rough lips: push the picture about a little, and knock off chips.
    dx, dy = ((fbm(X * 13 + s, Y * 13 + s, seed + s, 3) - 0.5) * 0.030 * N / 2 for s in (3, 13))
    rows, columns = np.mgrid[0:N, 0:N]
    mask = ndimage.map_coordinates(mask, [rows + dy, columns + dx], order=1)
    deep = inside(mask > 0.5)
    near = ndimage.distance_transform_edt(when == 0, return_distances=False, return_indices=True)
    arrived = when[near[0], near[1]] - 1
    limit = shape["reach"]
    share = np.clip(1 - arrived / limit, 0, 1)
    heat = np.clip(deep / 0.012, 0, 1) * (0.25 + 0.75 * share)
    around = np.exp(-ndimage.distance_transform_edt(mask < 0.5) * 2 / N / 0.020) * 0.22 * share
    return np.clip(mask + around, 0, 1) * bounds(), heat * mask, np.clip(share, 0.02, 1) ** 0.8


def crack():
    return fracture(162, mains=7, reach=1.02, width=0.052, kinks=0.24, branches=0.17)


def crackWide():
    return fracture(177, mains=11, reach=1.22, width=0.044, kinks=0.20, branches=0.24, rings=9)


def scorch():
    """What a blast leaves: burnt black in the middle, soot thrown outwards in tongues."""
    c, s = np.cos(A), np.sin(A)
    tongue = ridge(c * 4.5 + 9 + R * 0.5, s * 4.5 + 9, 181, 4)
    long = fbm(c * 1.6 + 6, s * 1.6 + 6, 185, 2)
    limit = 0.44 + 0.62 * (long - 0.32) + 0.34 * (tongue - 0.45)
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
    return np.clip(mask * wear + halo * (mask < 0.5), 0, 1) * bounds(), np.clip(deep / 0.016, 0, 1) * mask * wear, order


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
    half = 0.150 * np.sin(np.pi * np.clip(0.10 + t * 0.90, 0, 1)) ** 0.7 * (1 - 0.35 * t)
    across = a * R
    blade = step(-0.004, 0.004, half - np.abs(across)) * (R > 0.27) * (R < 0.715)
    strokes.append(blade * (1 - step(-0.004, 0.004, half * 0.36 - np.abs(across + half * 0.30)) * (t > 0.10) * (t < 0.82)))
    a2 = (A + bend * 1.1 + part) % part - part / 2
    strokes.append(step(-0.004, 0.004, 0.018 * (1 - t) - np.abs(a2 * R)) * (R > 0.33) * (R < 0.70))
    spike, side, number = about(16, 0.1)
    reach = np.where(number % 2 == 0, 0.245, 0.195)
    core = (np.abs(side) < (reach - spike).clip(0) * 0.62) * (R > 0.105)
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


# MARK: Cells that repeat

def veil():
    """A curtain of light for columns and domes. It repeats both ways; the shader lets it fade upwards."""
    x, y = (X + 1) * 4, (Y + 1) * 0.5  # 8 bumps round, 1 up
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
    x = (X + 2) % 2 - 1
    ends = lambda centre, half, tall: np.hypot(np.maximum(np.abs((X - centre + 1) % 2 - 1) - half, 0), Y / tall)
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
    crack=crack, crackWide=crackWide, scorch=scorch, rune=rune, wheel=wheel, seal=seal, claw=claw, fang=fang,
    slash=slash, slashThin=slashThin, petal=petal, shard=shard, feather=feather, veil=veil, chain=chain, wisp=wisp)
