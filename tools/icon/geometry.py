"""Outlines made of lines and cubic curves, written as SVG path data.

Every mark in the game is built from these few shapes, so the SVG files and the
Swift code are made from the same numbers."""
from math import acos, atan2, ceil, cos, floor, hypot, pi, radians, sin, tan


def number(value):
    text = f"{value:.2f}".rstrip("0").rstrip(".")
    return "0" if text in ("-0", "") else text


class Outline:
    def __init__(self):
        self.commands = []

    def move(self, x, y):
        self.commands.append(("M", (x, y)))
        return self

    def line(self, x, y):
        self.commands.append(("L", (x, y)))
        return self

    def curve(self, x1, y1, x2, y2, x, y):
        self.commands.append(("C", (x1, y1, x2, y2, x, y)))
        return self

    def close(self):
        self.commands.append(("Z", ()))
        return self

    def arc(self, cx, cy, r, start, end):
        """From angle to angle in degrees, clockwise on screen when `end` is larger."""
        steps = max(1, ceil(abs(end - start) / 90 - 1e-9))
        step = radians(end - start) / steps
        handle = 4 / 3 * tan(step / 4) * r
        a = radians(start)
        for _ in range(steps):
            b = a + step
            self.curve(
                cx + r * cos(a) - handle * sin(a), cy + r * sin(a) + handle * cos(a),
                cx + r * cos(b) + handle * sin(b), cy + r * sin(b) - handle * cos(b),
                cx + r * cos(b), cy + r * sin(b))
            a = b
        return self

    def __add__(self, other):
        result = Outline()
        result.commands = self.commands + other.commands
        return result

    def mapped(self, change):
        result = Outline()
        for name, values in self.commands:
            points = []
            for i in range(0, len(values), 2):
                points += change(values[i], values[i + 1])
            result.commands.append((name, tuple(points)))
        return result

    def moved(self, dx, dy):
        return self.mapped(lambda x, y: (x + dx, y + dy))

    def scaled(self, k, cx=0, cy=0):
        return self.mapped(lambda x, y: (cx + (x - cx) * k, cy + (y - cy) * k))

    def turned(self, degrees, cx=50, cy=50):
        c, s = cos(radians(degrees)), sin(radians(degrees))
        return self.mapped(lambda x, y: (
            cx + (x - cx) * c - (y - cy) * s, cy + (x - cx) * s + (y - cy) * c))

    @property
    def data(self):
        return " ".join(
            " ".join([name] + [number(v) for v in values]) for name, values in self.commands)

    def loops(self, step=0.8):
        """Each closed loop as evenly spaced points, with the direction out of the shape."""
        result, points = [], []
        for name, values in self.commands:
            if name == "M":
                points = [values]
            elif name == "L" or name == "Z":
                (x0, y0), (x1, y1) = points[-1], points[0] if name == "Z" else values
                count = max(1, ceil(hypot(x1 - x0, y1 - y0) / step))
                points += [(x0 + (x1 - x0) * i / count, y0 + (y1 - y0) * i / count) for i in range(1, count + 1)]
            else:
                x0, y0 = points[-1]
                x1, y1, x2, y2, x3, y3 = values
                reach = hypot(x1 - x0, y1 - y0) + hypot(x2 - x1, y2 - y1) + hypot(x3 - x2, y3 - y2)
                count = max(2, ceil(reach / step))
                for i in range(1, count + 1):
                    t, u = i / count, 1 - i / count
                    k = u ** 3, 3 * u * u * t, 3 * u * t * t, t ** 3
                    points.append((
                        k[0] * x0 + k[1] * x1 + k[2] * x2 + k[3] * x3,
                        k[0] * y0 + k[1] * y1 + k[2] * y2 + k[3] * y3))
            if name == "Z":
                points = [p for i, p in enumerate(points[:-1]) if i == 0 or p != points[i - 1]]
                area = sum(
                    a[0] * b[1] - b[0] * a[1] for a, b in zip(points, points[1:] + points[:1]))
                result.append((points, area))
        outer = max(result, key=lambda loop: abs(loop[1]))[1]
        facing = 1 if outer > 0 else -1
        pairs = []
        for points, _ in result:
            pairs.append([])
            for i, p in enumerate(points):
                (ax, ay), (bx, by) = points[i - 1], points[(i + 1) % len(points)]
                k = hypot(bx - ax, by - ay) or 1
                pairs[-1].append((p, ((by - ay) / k * facing, (ax - bx) / k * facing)))
        return pairs

    def points(self):
        return [point for point, _ in max(self.loops(2), key=len)]


def inside(point, loop):
    x, y = point
    hit = False
    for (ax, ay), (bx, by) in zip(loop, loop[1:] + loop[:1]):
        if (ay > y) != (by > y) and x < (bx - ax) * (y - ay) / (by - ay) + ax:
            hit = not hit
    return hit


def thinned(points, tolerance=0.07):
    """The same line with only the points that matter."""
    if len(points) < 3:
        return points
    (ax, ay), (bx, by) = points[0], points[-1]
    k = hypot(bx - ax, by - ay)
    far, at = 0, 0
    for i, (x, y) in enumerate(points[1:-1], 1):
        off = abs((bx - ax) * (ay - y) - (ax - x) * (by - ay)) / k if k else hypot(x - ax, y - ay)
        if off > far:
            far, at = off, i
    if far <= tolerance:
        return [points[0], points[-1]]
    return thinned(points[:at + 1], tolerance)[:-1] + thinned(points[at:], tolerance)


def _outline(points):
    points = thinned(points + points[:1], 0.04)[:-1]
    return polygon(*points)


def beyond(outline, angle, offset, cx=50, cy=50):
    """The part of a simple shape past a straight cut, `offset` from (cx, cy) along `angle`."""
    ux, uy = cos(radians(angle)), sin(radians(angle))
    points = [p for p, _ in outline.loops(0.5)[0]]
    side = [(x - cx) * ux + (y - cy) * uy - offset for x, y in points]
    kept = []
    for i, (x, y) in enumerate(points):
        (px, py), before, here = points[i - 1], side[i - 1], side[i]
        if (before < 0) != (here < 0):
            t = before / (before - here)
            kept.append((px + (x - px) * t, py + (y - py) * t))
        if here >= 0:
            kept.append((x, y))
    return _outline(kept)


def behind(outline, front):
    """What shows of a simple convex shape that stands behind another."""
    back = [p for p, _ in outline.loops(0.25)[0]]
    cover = [p for p, _ in front.loops(0.25)[0]]
    hidden = [inside(p, cover) for p in back]
    start = next(i for i in range(len(back)) if hidden[i - 1] and not hidden[i])
    seen = []
    for k in range(len(back)):
        i = (start + k) % len(back)
        if hidden[i]:
            break
        seen.append(back[i])
    edge = [inside(p, back) for p in cover]
    start = next(i for i in range(len(cover)) if edge[i - 1] and not edge[i])
    inner = []
    for k in range(1, len(cover)):
        i = (start - k) % len(cover)
        if not edge[i]:
            break
        inner.append(cover[i])
    return _outline(seen + inner)


def noise(x, y):
    """Smooth value noise, 0...1."""
    def grid(i, j):
        h = (i * 374761393 + j * 668265263) & 0xFFFFFFFF
        h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
        return ((h ^ (h >> 16)) & 0xFFFF) / 0xFFFF
    i, j = floor(x), floor(y)
    u, v = x - i, y - j
    u, v = u * u * (3 - 2 * u), v * v * (3 - 2 * v)
    top = grid(i, j) * (1 - u) + grid(i + 1, j) * u
    bottom = grid(i, j + 1) * (1 - u) + grid(i + 1, j + 1) * u
    return top * (1 - v) + bottom * v


def disc(cx, cy, r):
    return Outline().move(cx + r, cy).arc(cx, cy, r, 0, 360).close()


def hole(cx, cy, r):
    """Wound the other way, so it cuts through whatever is round it."""
    return Outline().move(cx + r, cy).arc(cx, cy, r, 360, 0).close()


def ring(cx, cy, r, inner, dx=0.0, dy=0.0):
    return disc(cx, cy, r) + hole(cx + dx, cy + dy, inner)


def polygon(*points):
    outline = Outline().move(*points[0])
    for point in points[1:]:
        outline.line(*point)
    return outline.close()


def lune(cx, cy, r, bx, by, br):
    """The disc (cx, cy, r) without the disc (bx, by, br): a crescent with sharp horns."""
    d = hypot(bx - cx, by - cy)
    toward = atan2(by - cy, bx - cx)
    a = acos((d * d + r * r - br * br) / (2 * d * r))
    b = acos((d * d + br * br - r * r) / (2 * d * br))
    deg = 180 / pi
    outline = Outline().move(cx + r * cos(toward + a), cy + r * sin(toward + a))
    outline.arc(cx, cy, r, (toward + a) * deg, (toward - a) * deg + 360)
    outline.arc(bx, by, br, (toward + pi + b) * deg, (toward + pi - b) * deg)
    return outline.close()


def segment(cx, cy, r, angle, offset):
    """What is left of a disc beyond a straight cut, `offset` from the centre along `angle`."""
    half = acos(offset / r) * 180 / pi
    outline = Outline().move(
        cx + r * cos(radians(angle - half)), cy + r * sin(radians(angle - half)))
    return outline.arc(cx, cy, r, angle - half, angle + half).close()


def _smooth(points, tangents, outline):
    for i in range(len(points) - 1):
        (x0, y0), (x1, y1) = points[i], points[i + 1]
        (u0, v0), (u1, v1) = tangents[i], tangents[i + 1]
        outline.curve(x0 + u0 / 3, y0 + v0 / 3, x1 - u1 / 3, y1 - v1 / 3, x1, y1)


def blade(spine, width, knots=8, start_cut=0.0, end_cut=0.0):
    """A stroke along `spine(t)`, `width(t)` across, for t in 0...1.

    The cuts lean its ends, in units along the stroke, the way a chisel leaves them."""
    e = 1e-4

    def side(t, sign):
        t0, t1 = max(0, t - e), min(1, t + e)
        (ax, ay), (bx, by) = spine(t0), spine(t1)
        k = hypot(bx - ax, by - ay) or 1
        tx, ty = (bx - ax) / k, (by - ay) / k
        x, y = spine(t)
        w = width(t) / 2 * sign
        lean = sign * (start_cut * (1 - t) ** 3 + end_cut * t ** 3)
        return x - ty * w + tx * lean, y + tx * w + ty * lean

    def slope(t, sign, dt):
        t0, t1 = max(0, t - 1e-3), min(1, t + 1e-3)
        (ax, ay), (bx, by) = side(t0, sign), side(t1, sign)
        return (bx - ax) / (t1 - t0) * dt, (by - ay) / (t1 - t0) * dt

    ts = [i / knots for i in range(knots + 1)]
    left = [side(t, 1) for t in ts]
    right = [side(t, -1) for t in reversed(ts)]
    outline = Outline().move(*left[0])
    _smooth(left, [slope(t, 1, 1 / knots) for t in ts], outline)
    if hypot(left[-1][0] - right[0][0], left[-1][1] - right[0][1]) > 0.01:
        outline.line(*right[0])
    _smooth(right, [slope(t, -1, -1 / knots) for t in reversed(ts)], outline)
    return outline.close()


def sweep(cx, cy, r, start, end):
    """A circular spine for `blade`."""
    def at(t):
        a = radians(start + (end - start) * t)
        return cx + r * cos(a), cy + r * sin(a)
    return at
