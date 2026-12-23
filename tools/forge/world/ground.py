"""Makes the paving: one seamless tile of 8 by 8 grid steps whose joints are the grid.

    python3 ground.py <cache folder> <folder for the pictures>

The slabs, their breaks, tilt and wear are laid out here; the stone itself comes from scans.
"""
import sys

import numpy as np

from maps import Scan, blur, linear, mix, noise, normal_map, occlusion, save, smoothstep, srgb

SIZE, STEPS = 2048, 8
STEP = SIZE // STEPS
RELIEF = 0.105 * STEP  # pixels between height 0 and height 1
SCANS = ["dark_rock", "rock_face_03", "rock_boulder_dry", "slate_floor_03", "damaged_concrete_floor", "stone_tiles_02",
         "rock_boulder_cracked"]
# How often each scan is used, and how strong its relief is.
SHARE = np.array([0.2, 0.17, 0.2, 0.16, 0.1, 0.09, 0.08])
FORCE = np.array([0.036, 0.034, 0.032, 0.03, 0.022, 0.034, 0.034])


def pieces(rng, kind):
    """Where the pieces of a slab lie, as shares of the slab."""
    if kind == "whole":
        return rng.uniform(0.4, 0.6, (1, 2))
    if kind in ("broken", "sunken"):
        return rng.uniform(0.1, 0.9, (rng.integers(2, 4), 2))
    return rng.uniform(0.02, 0.98, (rng.integers(5, 9), 2))


def make_slabs(cache):
    rng = np.random.default_rng(411)
    scans = [Scan(f"{cache}/{name}") for name in SCANS]
    warp = [noise(SIZE, 10 + i, 6, 40, 1.4) * 2.2 + noise(SIZE, 20 + i, 40, 400, 1.6) * 1.5 for i in range(2)]
    break_warp = [noise(SIZE, 30 + i, 8, 40, 1.6) * 15 + noise(SIZE, 40 + i, 40, 300, 1.9) * 2.2 for i in range(2)]
    chips = noise(SIZE, 50, 24, 160, 1.2)
    crack_width = noise(SIZE, 51, 12, 70, 1.2)

    height = np.zeros((SIZE, SIZE), np.float32)
    edge = np.zeros_like(height)   # pixels from the slab's rim, below 0 outside
    crack = np.zeros_like(height)  # pixels from the nearest break
    color = np.zeros((SIZE, SIZE, 3), np.float32)
    rough = np.zeros_like(height)
    lean = np.zeros((2, SIZE, SIZE), np.float32)  # how each piece tips, for the normals only
    flake = noise(SIZE, 52, 5, 45, 1.5), noise(SIZE, 53, 5, 45, 1.5)

    # Broken slabs, spread so that no two shattered ones touch.
    kinds = np.full((STEPS, STEPS), "whole", object)
    for row, column in np.ndindex(STEPS, STEPS):
        near = [kinds[(row + a) % STEPS, (column + b) % STEPS] for a in (-1, 0, 1) for b in (-1, 0, 1)]
        roll = rng.random()
        if roll < 0.17 and "shattered" not in near:
            kinds[row, column] = "shattered"
        elif roll < 0.24 and "sunken" not in near:
            kinds[row, column] = "sunken"
        elif roll < 0.48:
            kinds[row, column] = "broken"

    grid = np.arange(STEP, dtype=np.float32) + 0.5
    x, y = np.meshgrid(grid, grid)
    last = -1
    for row, column in np.ndindex(STEPS, STEPS):
        area = np.s_[row * STEP:(row + 1) * STEP, column * STEP:(column + 1) * STEP]
        kind = kinds[row, column]
        # The rim: four sides, each at its own distance from the grid line, on a slab laid a little askew.
        wx, wy = x + warp[0][area], y + warp[1][area]
        angle = rng.normal(0, 0.011)
        cx, cy = wx - STEP / 2, wy - STEP / 2
        px, py = cx * np.cos(angle) - cy * np.sin(angle), cx * np.sin(angle) + cy * np.cos(angle)
        inset = STEP / 2 - rng.uniform(4.5, 8.5, 4)
        sides = np.stack([inset[0] - px, inset[1] + px, inset[2] - py, inset[3] + py])
        rim = -10 * np.log(np.exp(-np.clip(sides, -60, 300) / 10).sum(0))  # soft minimum: rounded corners
        for corner in range(4):
            if rng.random() < 0.5:
                sx, sy = (1, 1, -1, -1)[corner], (1, -1, 1, -1)[corner]
                turn = rng.normal(0, 0.35)
                far = STEP * 0.707 - min(abs(rng.normal(0, 32)), 40) - 12
                along = (sx * cx * np.cos(turn) + sy * cy * np.cos(turn) + (sx * cy - sy * cx) * np.sin(turn)) * 0.707
                rim = np.minimum(rim, far - along + break_warp[0][area] * 0.35)
        bite = smoothstep(1.1, 2.6, chips[area]) * rng.uniform(4, 13)
        rim = rim - bite * smoothstep(40, 4, rim)

        # The breaks: borders between the pieces.
        seeds = pieces(rng, kind) * STEP
        bx, by = x + break_warp[0][area], y + break_warp[1][area]
        far2 = np.stack([(bx - sx) ** 2 + (by - sy) ** 2 for sx, sy in seeds])
        piece = far2.argmin(0)
        gap = np.full((STEP, STEP), 99, np.float32)
        nearest = np.take_along_axis(far2, piece[None], 0)[0]
        for i, seed in enumerate(seeds):
            apart = np.hypot(*(seeds[piece] - seed).transpose(2, 0, 1))
            to_border = np.where(piece == i, 99, (far2[i] - nearest) / np.maximum(2 * apart, 1))
            gap = np.minimum(gap, to_border)
        gap = gap - np.clip(0.7 + crack_width[area] * 1.5, -1, 4.5) * (1.6 if kind == "shattered" else 1)

        base = 0.86 + np.clip(rng.normal(0, 0.05), -0.1, 0.08) - {"shattered": 0.12, "sunken": 0.3}.get(kind, 0)
        tilt = rng.normal(0, 0.055, 2)
        top = base + (tilt[0] * cx + tilt[1] * cy) / STEP
        # Pieces have sunk and tipped on their own.
        sink = 0.075 if kind == "shattered" else 0.035
        for i, (sx, sy) in enumerate(seeds):
            tip = rng.normal(0, 0.1 if kind == "shattered" else 0.05, 2)
            top = top + np.where(piece == i, rng.normal(0, sink) + (tip[0] * (x - sx) + tip[1] * (y - sy)) / STEP, 0)
            for axis in range(2):
                lean[axis][area] += np.where(piece == i, tilt[axis] + tip[axis], 0)
        # Worn faces have lost thin sheets of stone.
        sheet = sum(smoothstep(t, t + 0.12, flake[k][area]) for k, t in ((0, rng.uniform(-0.2, 1.4)), (1, rng.uniform(0, 1.6))))
        top = top - sheet * 0.045

        pick = rng.choice(len(scans), p=SHARE)
        while pick == last:
            pick = rng.choice(len(scans), p=SHARE)
        last = pick
        scan = scans[pick]
        turn, zoom = rng.uniform(0, 2 * np.pi), rng.uniform(1.0, 1.35)
        move = rng.uniform(0, scan.size, 2)
        relief, tint, gloss = scan.sample((cx * np.cos(turn) - cy * np.sin(turn)) * zoom + move[0],
                                          (cx * np.sin(turn) + cy * np.cos(turn)) * zoom + move[1])
        stone = np.array([0.112, 0.113, 0.116]) * rng.uniform(0.72, 1.22)
        stone = stone * (1 + rng.normal(0, 1) * np.array([0.03, 0.004, -0.035]))
        grey = tint.mean(-1, keepdims=True)
        height[area] = top + relief * FORCE[pick]
        color[area] = stone * mix(grey, tint, 0.3) ** 1.1
        rough[area] = 0.72 + gloss * 0.6 + rng.uniform(-0.05, 0.05)
        edge[area], crack[area] = rim, gap
    return height, color, rough, edge, crack, lean


def scatter(height, edge, cover):
    """Presses chips of broken stone into the surface, most of them where dirt lies."""
    rng = np.random.default_rng(97)
    rough_shape = noise(SIZE, 98, 60, 500, 0.8)
    mask, tone = np.zeros_like(height), np.zeros_like(height)
    height = height.copy()
    crowd = noise(SIZE, 99, 3, 14, 1.0)
    placed = 0
    while placed < 2600:
        x, y = rng.uniform(0, SIZE, 2)
        at = int(y), int(x)
        if rng.random() > 0.12 + 0.6 * cover[at] + 0.35 * (edge[at] < 8) or crowd[at] < rng.normal(0.5, 0.6):
            continue
        radius = min(3 + rng.exponential(2.6), 15)
        if radius > 5.5 and edge[at] < 14:  # large chips would hide the grid
            continue
        placed += 1
        reach = int(radius * 1.8) + 2
        rows, columns = np.arange(at[0] - reach, at[0] + reach) % SIZE, np.arange(at[1] - reach, at[1] + reach) % SIZE
        area = np.ix_(rows, columns)
        dy, dx = np.mgrid[-reach:reach, -reach:reach]
        # Broken stone is flat on several sides: the smallest distance to a few planes.
        turns = np.sort(rng.uniform(0, 2 * np.pi, rng.integers(5, 8)))
        sides = np.stack([(dx * np.cos(t) + dy * np.sin(t)) / rng.uniform(0.65, 1.15) for t in turns]).max(0)
        inside = radius * 0.8 - sides + rough_shape[area] * 0.5
        shape = smoothstep(-0.7, 0.9, inside)
        rise = np.minimum(np.clip(inside, 0, None) * 0.045, 0.012 * radius) * rng.uniform(0.7, 1.1)
        tilt = rng.normal(0, 0.012, 2)
        height[area] = np.maximum(height[area], mix(height[area], height[at] + rise + (tilt[0] * dx + tilt[1] * dy), shape))
        mask[area] = np.maximum(mask[area], shape)
        tone[area] = mix(tone[area], rng.uniform(0.05, 0.15), shape)
    return height, mask, tone


def make_ground(cache):
    height, color, rough, edge, crack, lean = make_slabs(cache)
    mud = Scan(f"{cache}/brown_mud_03")
    grit = Scan(f"{cache}/rocks_ground_02")
    ys, xs = np.mgrid[0:SIZE, 0:SIZE].astype(np.float32)
    # Both scans repeat a whole number of times over the tile.
    mud_height, mud_color, _ = mud.sample(xs, ys)
    grit_height, grit_color, _ = grit.sample(xs + 300, ys + 700)

    # Worn, rounded rims; breaks are sharper and shallower than joints.
    rim = np.clip(edge / 15, 0, 1)
    stone = np.where(edge > 0, 1 - (1 - rim) ** 3, 0)
    split = np.clip(crack / 5, 0, 1)
    split = np.where(crack > 0, 1 - (1 - split) ** 2, 0)
    bed = 0.2 + mud_height * 0.022 + grit_height * 0.03
    paving = bed + (height - bed) * stone
    paving = paving - (paving - bed) * (1 - split) * 0.5

    # Old mud and ash settle where the paving is low, and stay lower along the joints.
    level = 0.68 + noise(SIZE, 70, 1.5, 7, 1.0) * 0.15 + noise(SIZE, 71, 8, 60, 1.2) * 0.05
    groove = blur(smoothstep(7, -3, edge), 3.5)
    silt = np.minimum(level, 0.98) + mud_height * 0.024 + grit_height * 0.02 - groove * 0.38
    cover = smoothstep(-0.03, 0.03, silt - paving)
    total = np.maximum(paving, mix(paving, silt, cover))
    total, pebble, pebble_tone = scatter(total, edge, cover)

    # Rims are rubbed pale, hollows hold dirt.
    lift = total - blur(total, 7)
    wear = smoothstep(0.015, 0.1, lift) * smoothstep(-0.7, 1.3, noise(SIZE, 72, 6, 120, 0.9))
    dirt = smoothstep(0.0, -0.09, lift)
    color = color * (1 + 0.6 * wear)[..., None]
    color = color * (1 - 0.55 * dirt)[..., None]
    soot = smoothstep(0.1, 1.9, noise(SIZE, 73, 2, 30, 1.1))
    color = color * (1 - 0.35 * soot)[..., None]
    ash = smoothstep(0.2, 1.7, noise(SIZE, 74, 3, 90, 0.9) - lift * 9) * 0.5
    color = mix(color, np.array([0.135, 0.133, 0.13]) * mud_color, (ash * stone)[..., None])

    joint = np.maximum(1 - stone, (1 - split) * 0.7)
    earth = np.array([0.021, 0.019, 0.017]) * mix(mud_color, grit_color, 0.5)
    color = mix(color, earth, smoothstep(0.15, 0.75, joint)[..., None])
    dust = smoothstep(-0.6, 1.9, noise(SIZE, 75, 3, 60, 1.0) + mud_height * 0.35)
    silt_color = mix(np.array([0.02, 0.0175, 0.0155]), np.array([0.108, 0.105, 0.101]), dust[..., None])
    silt_color = silt_color * mix(mud_color, grit_color, 0.5) * (1 - 0.62 * smoothstep(0.25, 0.8, groove))[..., None]
    color = mix(color, silt_color, cover[..., None])
    color = mix(color, pebble_tone[..., None] * np.array([1.02, 1, 0.97]) * mix(grit_color, 1, 0.4), pebble[..., None])

    rough = mix(rough - 0.09 * wear + 0.08 * ash, 0.95, smoothstep(0.1, 0.7, joint))
    rough = mix(rough, 0.86 + 0.08 * dust, cover)
    rough = mix(rough, 0.8, pebble)
    dry = (stone * (1 - cover) * 0.45)[None]
    return color, np.clip(total, 0, 1), np.clip(rough, 0.35, 1), lean * dry


def write(out, name, color, height, rough, relief, lean=(0, 0)):
    save(f"{out}/{name}_color.png", np.dstack([srgb(color), height]))
    save(f"{out}/{name}_normal.png", normal_map(height, relief, lean) * 0.5 + 0.5)
    save(f"{out}/{name}_orm.png", np.dstack([occlusion(height, relief), rough, np.zeros_like(rough)]))


if __name__ == "__main__":
    cache, out = sys.argv[1:3]
    color, height, rough, lean = make_ground(cache)
    write(out, "ground", color, height, rough, RELIEF, lean)
    print("mean albedo", color.mean((0, 1)).round(3), "height", np.percentile(height, [1, 25, 50, 99]).round(2))
