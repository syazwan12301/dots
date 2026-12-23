"""The nine skill sigils and the wordmark, as numbers.

A sigil is always one stone, or several, divided by cuts of the same width, in a box
100 units wide. Nothing is outlined, so all nine keep one weight."""
from functools import reduce
from math import acos, asin, cos, degrees, pi, radians, sin

from geometry import Outline, blade, disc, hole, lune, polygon, ring, segment, sweep


def joined(outlines):
    return reduce(lambda a, b: a + b, outlines)


def lens(cx, cy, half, above, below):
    """A thin stone seen from the side: two shallow arcs meeting in points."""
    def arc(height):
        r = (half * half + height * height) / (2 * height)
        return r, degrees(asin(half / r))

    top, a = arc(above)
    bottom, b = arc(below)
    outline = Outline().move(cx - half, cy)
    outline.arc(cx, cy - above + top, top, -90 - a, -90 + a)
    outline.arc(cx, cy + below - bottom, bottom, 90 - b, 90 + b)
    return outline.close()


def polar(r, angle):
    return 50 + r * cos(radians(angle)), 50 + r * sin(radians(angle))


def nail(cx, top, bottom, wide, narrow):
    """A wedge cut wound against the disc, so it is cut out of it."""
    return polygon(
        (cx - wide / 2, top), (cx - narrow / 2, bottom), (cx + narrow / 2, bottom),
        (cx + wide / 2, top))


def clone():
    """Four stones coming out from behind one."""
    corners = [(x, y) for x in (22, 78) for y in (22, 78)]
    return disc(50, 50, 20.5) + joined(lune(x, y, 18, 50, 50, 26.5) for x, y in corners)


def devour():
    """A stone closing round a smaller one."""
    return lune(49, 51.5, 45, 65, 35.5, 24) + disc(67, 33.5, 15.5)


def ghost():
    """A hollow stone risen off the floor, over its own fading shadow."""
    return ring(50, 34, 30, 16.5, 0, -1.5) + lens(50, 71, 44, 1, 12) + lens(50, 88.5, 25, 1, 8.5)


def double():
    """A second stone right behind the first."""
    return disc(38, 60, 32) + lune(60, 38, 34, 38, 60, 38)


def bomb():
    """A stone blown apart from its middle."""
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
    """Two blades sweeping clockwise round a stone."""
    return disc(50, 50, 14) + joined(
        blade(sweep(50, 50, 35.5, a, a + 156), lambda t: 23 * t) for a in (-108, 72))


def bounty():
    """A stone cut with a tally of three."""
    return disc(50, 50, 45) + joined(nail(x, 28, 72, 10, 4) for x in (31, 50, 69))


def suicide():
    """A stone letting go of a part of itself."""
    return segment(45, 43, 40, 217, -13) + segment(55, 57, 40, 37, 20)


SIGILS = {
    "clone": clone(), "devour": devour(), "ghost": ghost(), "double": double(), "bomb": bomb(),
    "wall": wall(), "twist": twist(), "bounty": bounty(), "suicide": suicide()}


# The wordmark. Baseline 200, x-height 100, ascender 30.

def spline(*pieces):
    """Cubic pieces end to end, as one spine for `blade`."""
    def at(t):
        i = min(int(t * len(pieces)), len(pieces) - 1)
        u = t * len(pieces) - i
        p = pieces[i]
        k = ((1 - u) ** 3, 3 * u * (1 - u) ** 2, 3 * u * u * (1 - u), u ** 3)
        return tuple(sum(w * q[axis] for w, q in zip(k, p)) for axis in (0, 1))
    return at


def flared(top, bottom, middle, slack=0.0):
    """A stem that narrows a little at its waist, as cut letters do."""
    def width(t):
        waist = 4 * (t - 0.5) ** 2
        end = top if t < 0.5 else bottom
        return middle + (end - middle) * waist ** 1.6
    return width


def letter_d():
    bowl = ring(52, 150, 53, 42.5, 4.5, 0)
    stem = blade(lambda t: (103, 27 + 174 * t), flared(20, 19, 14), 8, start_cut=-5)
    return bowl, stem


def letter_o():
    return ring(52, 150, 53, 43.5, 2.5, 3)


def letter_t():
    spine = spline(
        ((40, 64), (40, 90), (40, 120), (40, 150)), ((40, 150), (40, 184), (50, 201), (80, 191)))
    stem = blade(spine, lambda t: 15 + 3 * (1 - t) ** 6 - 9 * max(0, (t - 0.55) / 0.45) ** 1.5, 12, start_cut=-4.5)
    bar = polygon((8, 112), (22, 101.5), (78, 101.5), (75, 112))
    return stem, bar


def letter_s():
    upper = (
        ((71, 112), (63, 104.5), (54, 101.5), (45, 101.5)),
        ((45, 101.5), (28, 101.5), (18, 111), (18, 125)),
        ((18, 125), (18, 140), (31, 145), (45, 150)))
    lower = (
        ((45, 150), (60, 155.5), (74, 161), (74, 175.5)),
        ((74, 175.5), (74, 190), (62, 198.5), (45, 198.5)),
        ((45, 198.5), (33, 198.5), (22, 194), (13, 185)))

    def width(t):
        spine = max(0, cos((t - 0.5) * pi * 2)) ** 1.4
        return 9.5 + 7.5 * spine + 1.6 * sin(pi * min(1, abs(2 * t - 1) * 1.5)) ** 2 + 5 * abs(2 * t - 1) ** 7
    return blade(spline(*upper, *lower), width, 24)


def wordmark():
    """The letters, the eclipse that stands for the "o", and the box round them all."""
    letters, eclipse, x = [], None, 0
    for parts, advance in ((letter_d(), 139), (None, 122), (letter_t(), 93), ((letter_s(),), 82)):
        if parts is None:
            eclipse = letter_o().moved(x, 0)
        else:
            letters += [part.moved(x, 0) for part in parts]
        x += advance
    return letters, eclipse, (-3, 18, 441, 207)
