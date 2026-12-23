"""The nine skill sigils and the wordmark, as numbers.

A sigil is one solid mass, or several, divided by cuts of the same width, in a box 100
units wide. A shield stands for one fighter of either side. Nothing is outlined, so all nine keep one weight."""
from functools import reduce
from math import cos, hypot, pi, radians, sin

from geometry import (
    Outline, behind, beyond, blade, disc, inside, lune, noise, polygon, ring, sweep,
    thinned)


def joined(outlines):
    return reduce(lambda a, b: a + b, outlines)


def polar(r, angle):
    return 50 + r * cos(radians(angle)), 50 + r * sin(radians(angle))


def nail(cx, top, bottom, wide, narrow):
    """A wedge cut wound against the disc, so it is cut out of it."""
    return polygon(
        (cx - wide / 2, top), (cx - narrow / 2, bottom), (cx + narrow / 2, bottom),
        (cx + wide / 2, top))


def shield(cx, cy, height, width=None):
    """One fighter of either side."""
    w, h = (width or height * 0.8) / 2, height / 2
    outline = Outline().move(cx, cy - h).line(cx + w, cy - h * 0.72)
    outline.curve(cx + w * 1.04, cy + h * 0.10, cx + w * 0.72, cy + h * 0.62, cx, cy + h)
    return outline.curve(
        cx - w * 0.72, cy + h * 0.62, cx - w * 1.04, cy + h * 0.10, cx - w, cy - h * 0.72).close()


def clone():
    """Four fighters raised from behind one."""
    cover = shield(50, 50.5, 69, 57)
    corners = [(x, y) for x in (22, 78) for y in (23.5, 77)]
    return shield(50, 50, 54) + joined(behind(shield(x, y, 44, 38), cover) for x, y in corners)


def devour():
    """Something large closing round something small."""
    return lune(49, 51.5, 45, 65, 35.5, 24) + disc(67, 33.5, 15.5)


def ghost():
    """A fighter only half there: solid at the head, gone at the feet."""
    whole = shield(50, 50, 94, 80)
    head = beyond(whole, -90, -1)
    slices = [(7, 17), (24, 31), (38.5, 43)]
    return head + joined(beyond(beyond(whole, 90, top), -90, -bottom) for top, bottom in slices)


def double():
    """A second fighter right behind the first."""
    front = shield(35, 56, 80)
    return front + behind(shield(66, 44, 80), shield(35, 55.5, 94))


def bomb():
    """Ground blown apart from its middle."""
    shards = [
        # angle, start, end, outer radii at the start, middle and end, tip
        (0, -21, 22, 46, 49, 44, 15), (52, -21, 21, 44, 47, 48, 17),
        (103, -20, 21, 48, 46, 45, 15), (154, -21, 21, 44, 48, 47, 16),
        (205, -21, 22, 47, 47, 44, 15), (257, -21, 20, 45, 49, 47, 17),
        (308, -20, 21, 47, 46, 46, 15)]
    return joined(
        polygon(
            polar(first, angle + start), polar(middle, angle + (start + end) * 0.5 + 6),
            polar(last, angle + end), polar(tip, angle))
        for angle, start, end, first, middle, last, tip in shards)


def wall():
    """A standing pillar: one face lit, one turned away."""
    return (
        polygon((20, 20), (54, 5), (54, 94), (16, 94))
        + polygon((61, 8), (80, 19.5), (84, 94), (61, 94)))


def twist():
    """Two blades sweeping clockwise round a point."""
    return disc(50, 50, 14) + joined(
        blade(sweep(50, 50, 35.5, a, a + 156), lambda t: 23 * t) for a in (-108, 72))


def bounty():
    """A coin cut with a tally of three."""
    return disc(50, 50, 45) + joined(nail(x, 28, 72, 10, 4) for x in (31, 50, 69))


def suicide():
    """A fighter letting go of a part of itself."""
    whole = shield(50, 50, 92)
    return beyond(whole, 217, -12).moved(-3, -3) + beyond(whole, 37, 12.5).moved(5, 5)


SIGILS = {
    "clone": clone(), "devour": devour(), "ghost": ghost(), "double": double(), "bomb": bomb(),
    "wall": wall(), "twist": twist(), "bounty": bounty(), "suicide": suicide()}


# The two crests, in the same box.

def vigil():
    """A spear point standing in a ring it has broken open."""
    start, end, r, inner = -64, 244, 45, 35.5
    circle = Outline().move(50 + r * cos(radians(start)), 52 + r * sin(radians(start)))
    circle.arc(50, 52, r, start, end)
    circle.line(50 + inner * cos(radians(end)), 52 + inner * sin(radians(end)))
    circle.arc(50, 52, inner, end, start).close()
    return circle + polygon((50, 1), (66, 40), (50, 80), (34, 40))


def brood():
    """Horns and a jaw, closed round a throat of fire."""
    outline = Outline().move(50, 63).curve(63, 63, 72, 53, 72, 41).curve(82, 36, 86.5, 21, 83, 2)
    outline.curve(103, 18, 104, 48, 87, 63).curve(85, 77, 79, 89, 70, 98).line(65, 78).line(50, 83)
    outline.line(35, 78).line(30, 98).curve(21, 89, 15, 77, 13, 63).curve(-4, 48, -3, 18, 17, 2)
    return outline.curve(13.5, 21, 18, 36, 28, 41).curve(28, 53, 37, 63, 50, 63).close()


CRESTS = {"vigil": vigil(), "brood": brood(), "core": disc(50, 38, 14.5)}


# The wordmark. Baseline 200, x-height 100 units, ascender at 27, capital at 40.

def spline(*pieces):
    """Cubic pieces end to end, as one spine for `blade`."""
    def at(t):
        i = min(int(t * len(pieces)), len(pieces) - 1)
        u = t * len(pieces) - i
        p = pieces[i]
        k = ((1 - u) ** 3, 3 * u * (1 - u) ** 2, 3 * u * u * (1 - u), u ** 3)
        return tuple(sum(w * q[axis] for w, q in zip(k, p)) for axis in (0, 1))
    return at


def stem(x, top, bottom=201, head=21, foot=22, waist=16, cut=-5):
    """An upright that narrows at its waist, its head cut on a slant, as in stone."""
    def width(t):
        return waist + ((head if t < 0.5 else foot) - waist) * (4 * (t - 0.5) ** 2) ** 1.6
    return blade(lambda t: (x, top + (bottom - top) * t), width, 8, start_cut=cut)


def bowl():
    return ring(52, 150, 53.5, 41, 4.5, 0)


def letter_R():
    spine = spline(
        ((12, 46), (30, 45), (46, 44), (60, 44)), ((60, 44), (84, 44), (97, 60), (97, 81)),
        ((97, 81), (97, 104), (82, 121), (57, 122)), ((57, 122), (43, 122), (30, 121), (16, 120)))
    top = blade(spine, lambda t: 10 + 10 * sin(pi * t) ** 2.2, 20)
    leg = blade(
        spline(((52, 118), (70, 140), (90, 172), (117, 200))), lambda t: 15 + 7 * t ** 2, 8,
        end_cut=-11)
    return [stem(18, 40.6, head=23, foot=24, waist=18, cut=0), top, leg], 134


def letter_i():
    return [stem(10, 99, head=21, foot=21)], 20


def letter_n():
    spine = spline(
        ((12, 146), (14, 120), (30, 103), (51, 103)), ((51, 103), (72, 103), (83, 118), (83, 142)),
        ((83, 142), (83, 160), (83, 180), (83, 201)))
    arch = blade(spine, lambda t: 8 + 9 * min(1, t / 0.55) ** 1.5 + 5 * max(0, (t - 0.6) / 0.4) ** 2.6, 16)
    return [stem(12, 98, head=21, foot=21), arch], 95


def letter_g():
    spine = spline(
        ((103, 99), (103, 130), (103, 165), (103, 195)), ((103, 195), (103, 228), (88, 250), (54, 250)),
        ((54, 250), (38, 250), (23, 245), (11, 234)))
    tail = blade(
        spine, lambda t: 21 - 5 * min(1, t / 0.2) - 4 * sin(pi * max(0, t - 0.3) / 0.7) ** 2 + 4 * t ** 6,
        18, start_cut=-5)
    return [tail], 113


def letter_f():
    spine = spline(
        ((84, 41), (76, 34), (69, 31.5), (62, 31.5)), ((62, 31.5), (42, 31.5), (34, 48), (34, 74)),
        ((34, 74), (34, 116), (34, 158), (34, 201)))
    hook = blade(spine, lambda t: 10 + 7 * min(1, t / 0.5) ** 1.5 + 7 * (1 - t) ** 9 + 5 * max(0, (t - 0.6) / 0.4) ** 2.6, 18)
    return [hook, polygon((1, 113), (15, 101.5), (70, 101.5), (67, 113))], 74


def letter_a():
    return [bowl(), stem(103, 98, head=21, foot=21)], 113


def letter_l():
    return [stem(10, 25)], 20


def worn(parts, extra=(), chips=()):
    """Edges rubbed soft by age, and chips as (x, y, reach, depth). Only ever takes away."""
    result = []
    for part in parts:
        others = [other.points() for other in (*parts, *extra) if other is not part]
        outline = Outline()
        for loop in part.loops():
            total, kept = 0.0, []
            for (x, y), (nx, ny) in loop:
                buried = any(inside((x + nx * 3, y + ny * 3), other) for other in others)
                rub = 0 if buried else 0.5 * noise(x * 0.05, y * 0.05)
                chip = 0 if buried else max(
                    (depth * max(0, 1 - hypot(x - cx, (y - cy) * 0.8) / reach) for cx, cy, reach, depth in chips),
                    default=0)
                depth = rub + chip
                kept.append((x - nx * depth, y - ny * depth))
            outline.move(*kept[0])
            for point in thinned(kept)[1:]:
                outline.line(*point)
            outline.close()
        result.append(outline)
    return result


def spark():
    """The point over the i: an ember, cut as a lozenge."""
    return polygon((10, 57), (20.5, 69), (10, 81), (-0.5, 69))


# Where each letter is chipped, in its own units.
CHIPS = {0: [(7, 172, 9, 4.5)], 2: [(76, 172, 8, 3.6)], 6: [(2, 84, 8, 3.6)], 7: [(18, 160, 9, 4)]}


def wordmark():
    """The letters, the ring in the g, the ember over the i, and the box round them all."""
    letters, extras, x = [], {}, 0
    spacing = 25
    for index, (name, (parts, width)) in enumerate((
            ("R", letter_R()), ("i", letter_i()), ("n", letter_n()), ("g", letter_g()),
            ("f", letter_f()), ("a", letter_a()), ("l", letter_l()), ("l", letter_l()))):
        chips = [(cx + x, *rest) for cx, *rest in CHIPS.get(index, [])]
        letters += worn(
            [part.moved(x, 0) for part in parts], [bowl().moved(x, 0)] if name == "g" else [], chips)
        if name == "i":
            extras["ember"] = spark().moved(x, 0)
        if name == "g":
            extras["ring"] = worn([bowl().moved(x, 0)], chips=[(x + 14, 188, 9, 4)])[0]
        x += width + spacing + {"R": -14, "n": -2, "g": -9, "f": -12}.get(name, 0)
    return letters, extras["ring"], extras["ember"], (0, 18, x - spacing + 2, 262)
