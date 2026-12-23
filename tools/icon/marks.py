"""The skill sigils, the crests and the wordmark, as numbers.

A sigil is one solid mass, or several, divided by cuts of the same width, in a box 100
units wide. Each has its own silhouette, so it can be told in a glance. Nothing is outlined, so all nine keep one weight."""
from functools import reduce
from math import cos, hypot, pi, radians, sin

from geometry import (
    Outline, behind, blade, disc, inside, lune, noise, polygon, ring, sweep,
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


def figure(cx, top, height, cut=0.0):
    """One fighter of either side, cloaked, seen from the front."""
    k = height / 90
    head = disc(cx, top + 14 * k, 14 * k)
    body = Outline().move(0, 30 + cut).curve(14, 30 + cut, 24, 36 + cut, 25, 50 + cut).line(29, 90)
    body.line(-29, 90).line(-25, 50 + cut).curve(-24, 36 + cut, -14, 30 + cut, 0, 30 + cut).close()
    return head + body.scaled(k).moved(cx, top)


def clone():
    """One fighter, and four small ones raised at its corners."""
    small = [(x, y) for x in (13, 87) for y in (6, 62)]
    return figure(50, 4, 92, cut=3) + joined(figure(x, y, 32) for x, y in small)


def devour():
    """Something large closing round something small."""
    return lune(49, 51.5, 45, 65, 35.5, 24) + disc(67, 33.5, 15.5)


def ghost():
    """A helm with nobody in it, made of flame."""
    flame = Outline().move(52, 1).curve(57, 15, 73, 21, 73, 37).curve(79, 32, 82, 26, 81, 17)
    flame.curve(94, 32, 97, 51, 91, 68).curve(85, 85, 70, 97, 50, 97).curve(30, 97, 15, 85, 9, 68)
    flame.curve(4, 52, 8, 38, 19, 27).curve(19, 34, 22, 39, 28, 41).curve(28, 25, 48, 21, 52, 1).close()
    visor = polygon(
        (55.5, 87), (55.5, 68), (75, 62), (77, 49), (50, 56), (23, 49), (25, 62), (44.5, 68), (44.5, 87))
    return flame + visor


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
    """A helm splitting in two, one half falling away."""
    left = Outline().move(43, 5).curve(23, 8, 12, 24, 12, 46).line(16, 88).line(39, 95).line(39, 61)
    left.line(21, 55).line(20, 43).line(41, 48).line(50, 37).line(39, 27).line(47, 16).close()
    right = Outline().move(53, 5).curve(76, 7, 86, 24, 86, 46).line(82, 88).line(56, 95).line(56, 61)
    right.line(76, 55).line(78, 43).line(48.5, 49).line(57.5, 38).line(46.5, 28).line(54.5, 16).close()
    return left + right.turned(9, 82, 88).moved(4, 5)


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


def letter_V():
    left = blade(
        spline(((9, 40), (26, 94), (44, 148), (62, 203))), lambda t: 23 - 9 * t ** 0.7 - 3 * t ** 6, 8,
        start_cut=-3.8, end_cut=-2)
    right = blade(
        spline(((113, 40), (96, 94), (80, 148), (62, 203))), lambda t: 17 - 6 * t ** 0.7, 8,
        start_cut=2.8, end_cut=2)
    return [left, right], 121


def letter_B():
    def lobe(top, bottom, reach, wide):
        middle = (top + bottom) / 2
        h, k = (bottom - top) / 2 * 0.56, reach - 48
        spine = spline(
            ((12, top + 1.5), (26, top + 0.5), (38, top), (48, top)),
            ((48, top), (48 + k * 0.62, top), (reach, middle - h), (reach, middle)),
            ((reach, middle), (reach, middle + h), (48 + k * 0.62, bottom), (48, bottom)),
            ((48, bottom), (38, bottom), (26, bottom - 0.5), (12, bottom - 1)))
        return blade(spine, lambda t: 9.5 + wide * sin(pi * t) ** 2.4, 20)
    return [stem(18, 40.6, head=23, foot=24, waist=18, cut=0), lobe(45.5, 114, 82, 9), lobe(114, 196, 95, 11)], 104


def letter_d():
    return [bowl(), stem(103, 25, foot=22)], 114


def letter_r():
    ear = blade(
        spline(((12, 150), (15, 124), (30, 104), (60, 106))), lambda t: 7 + 11 * t ** 1.6, 10, end_cut=3)
    return [stem(12, 98, head=21, foot=21), ear], 62


def letter_o():
    return [ring(52, 150, 53.5, 41, 2.5, 3)], 104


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


def lozenge(cx, cy, half, height):
    return polygon((cx, cy - height), (cx + half, cy), (cx, cy + height), (cx - half, cy))


# Where a letter is chipped, by its place in the title, in its own units.
CHIPS = {"V": [(30, 100, 9, 4)], "l": [(2, 84, 8, 3.6)], "B": [(7, 168, 9, 4.5)], "last d": [(112, 78, 9, 4)]}
SPACE = 25


def word(text, chips=True):
    """The letters in bone, the ring in the g, and the width."""
    letters, rings, x = [], [], 0
    make = {
        "V": letter_V, "i": letter_i, "g": letter_g, "l": letter_l, "a": letter_a, "n": letter_n,
        "d": letter_d, "B": letter_B, "r": letter_r, "o": letter_o}
    for index, name in enumerate(text):
        parts, width = make[name]()
        parts = [part.moved(x, 0) for part in parts]
        loop = [bowl().moved(x, 0)] if name == "g" else []
        key = "last d" if name == "d" and index == len(text) - 1 else name
        struck = [(cx + x, *rest) for cx, *rest in CHIPS.get(key, [])] if chips else []
        letters += worn(parts, loop, struck)
        if name == "i":
            letters.append(lozenge(x + 10, 68, 10, 13))
        rings += worn(loop)
        x += width + SPACE + {"V": -19, "g": -6, "r": -13, "o": -3}.get(name, 0)
    return letters, rings, x - SPACE


def eyes():
    """The two o's of Brood hold a slit of fire each."""
    first = 104 + SPACE + 62 + SPACE - 13
    second = first + 104 + SPACE - 3
    return [lozenge(x + 53.5, 151, 7.5, 24) for x in (first, second)]


def wordmark():
    """The whole title on one line: letters, ring, eyes, the small "and", and the box."""
    vigil, rings, width = word("Vigil")
    small, _, narrow = word("and", chips=False)
    brood, _, wide = word("Brood")
    k, gap = 0.44, 42
    small = [part.scaled(k, 0, 200).moved(width + gap, 0) for part in small]
    start = width + gap * 2 + narrow * k
    return (
        vigil + [part.moved(start, 0) for part in brood], rings,
        [eye.moved(start, 0) for eye in eyes()], small, (-4, 18, start + wide + 3, 262))
