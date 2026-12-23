"""The shieldbearer: visored helm, full worn plate, mail and a long wool coat, arming sword, tall shield."""
import numpy as np
from kit import *
from armour import *
import cloth, stature

deg = np.degrees

def skull(top=1.752, tail=.050):
    """The bowl of the helm: a keel from brow to nape, and a tail that sweeps out behind."""
    rim = curve([0, 55, 100, 140, 180], [1.612, 1.606, 1.582, 1.530, 1.500])
    def f(u, v):
        q = np.radians(mix(-180, 180, u)); a = v * np.pi / 2; r = np.cos(a) ** .62; z0 = rim(np.abs(deg(q)))
        s, c = np.sin(q), np.cos(q); back = smooth(75, 180, np.abs(deg(q))); t = (1 - v)
        d = np.where(c > 0, .168, .140) * c * r + -tail * back * smooth(.45, 0, v) ** 1.5; x = .117 * spow(s, .92) * r
        ridge = .027 * np.exp(-(x / .017) ** 2) * smooth(.02, .4, v)
        z = z0 + (top - z0) * np.sin(a) ** .92 + ridge * np.sin(a) + .010 * bump(d + .05, .06) * np.sin(a)
        return np.stack([x, -.045 - d * (1 + ridge * 2.2), z], -1)
    return f

BIG = 1.14  # helmets are drawn a little large
def larger(form, c=V(0, -.045, 1.50), k=BIG): return lambda u, v: c + (form(u, v) - c) * k

def helm():
    f = larger(skull())
    def d(p, u, v, P, e, m):
        q = np.abs(u - .5) * 360; band = smooth(.030, .027, e) * smooth(112, 106, q); m['bronze'] = band * smooth(.0065, .0085, np.abs(e - .015) + .004)
        tail = np.clip(1 - v / .26, 0, 1) * smooth(110, 125, q); H = .0022 * band + .0045 * ((tail * 3) % 1) * (tail > 0) * (tail < 1)
        H = H + .0022 * bump(np.abs(P[..., 0]) - .040 * np.cos(np.pi * v / 2) ** .3 - .012, .005) * smooth(.12, .3, v) * smooth(.93, .7, v)
        m['bronze'] = np.clip(band, 0, 1) * (np.abs(e - .015) < .0095)
        return H + rivets(m, P, along(p, .5 + np.array([-100, -78, -54, -30, 30, 54, 78, 100]) / 360, np.full(8, .055)), .005, .003, 'steel')
    yield plate('helm', f, 20, [0, .08, .2, .34, .5, .66, .82, 1], 'head', d, rim=(0, 0, .006, 0), density=1.35, look={'mud': 0, 'rust': .45})
    top = lambda q: 1.628 - .010 * smooth(40, 100, np.abs(deg(q))); low = lambda q: 1.478 + .030 * smooth(15, 100, np.abs(deg(q)))
    v = torso(curve([1.47, 1.53, 1.58, 1.64], [.104, .120, .125, .124]), curve([1.47, 1.53, 1.58, 1.64], [.150, .166, .172, .170]), lambda z: .1 + 0 * z, lambda z: -.045 + 0 * z,
              (-104, 104), (low, top), keel=curve([1.47, 1.52, 1.555, 1.60, 1.64], [.034, .084, .078, .034, .014]), kw=.46, p=.95); v = larger(v)
    def vis(p, u, v, P, e, m):
        q = (u - .5) * 208; a = np.abs(q); z = 1.50 + (P[..., 2] - 1.50) / BIG; line = 1.6015 - .010 * smooth(10, 70, a)
        slit = smooth(.0100, .0082, np.abs(z - line)) * smooth(68, 64, a); m['dark'] = slit
        H = .0052 * bump(np.abs(z - line) - .0135, .0042) * smooth(72, 64, a) - .013 * slit
        for j, zz in enumerate((1.557, 1.541, 1.525, 1.509)):
            for k in range(4 - (j == 3)):
                c = 17 + 9.5 * k + 4.7 * (j % 2); hole = np.clip(1 - ((a - c) / 2.1) ** 2 - ((z - zz + .0004 * (a - 17)) / .0052) ** 2, 0, 1) ** .4
                m['dark'] = np.maximum(m['dark'], smooth(.1, .5, hole)); H = H - .008 * hole
        return H + groove(e - .012, .002, .0015)
    yield plate('visor', v, 18, 7, 'head', vis, border=(.007, None), rim=(.010,) * 4, density=1.45, look={'mud': 0, 'dirt': .10, 'rust': .4})
    n = V(1, 0, 0); c = V(.1440, -.028, 1.605)
    def disc(u, v):
        q = u * 2 * np.pi; r = .025 * (1 - v); return c + np.stack([.012 * np.sqrt(np.clip(1 - (1 - v) ** 2, 0, 1)) + 0 * q, np.cos(q) * r, np.sin(q) * r], -1)
    def boss(p, u, v, P, e, m): m['bronze'] = smooth(.62, .56, v); return .0022 * np.abs(np.sin(u * np.pi * 6)) * (v < .5) + .002 * smooth(.6, .7, v)
    yield Part('pivot', disc, 8, [0, .5, 1], 'steel', 'head', rim=(0, 0, .006, 0), detail=boss, mirror=True, density=1.2)
    chin = torso(curve([1.36, 1.43, 1.53], [.168, .118, .110]), curve([1.36, 1.43, 1.53], [.158, .142, .168]), lambda z: .1 + 0 * z, lambda z: -.035 + 0 * z, (-100, 100),
                 (lambda q: 1.352 + .050 * smooth(20, 100, np.abs(deg(q))), 1.528), keel=curve([1.36, 1.43, 1.53], [.010, .022, .034]), kw=.35)
    yield plate('bevor', chin, 14, 5, blend('chest', 'head', (0, 0, 1.38), (0, 0, 1.52)), lambda p, u, v, P, e, m: groove(v - .30 + .1 * np.abs(u - .5), .016, .003) + .003 * bump(v - .35 + .1 * np.abs(u - .5), .03),
                border=(.008, None), rivet=([.12, .3, .7, .88], [.12, .10, .10, .12]), look={'mud': 0})

def legs_solid():
    out = []
    for s in (1, -1):
        for a, b, rr in ((HIP + V(.01, 0, .02), KNEE, [.108, .102, .090, .092]), (KNEE + V(0, 0, .05), ANKLE, [.100, .090, .080, .074])):
            P, f = cloth.solid(limb(a, b, (0, -1, 0), rr, rr, rr)); out.append((P * V(s, 1, 1), f if s > 0 else f[:, ::-1]))
    return out

def ragged(seed, n, deep):
    """Where the hem is torn away: long bites between threads that held, as a share of the length."""
    r = np.random.default_rng(seed); c, w, d = r.uniform(0, 1, n), r.uniform(.012, .05, n), r.uniform(.3, 1, n) * deep
    def cut(u):
        x = np.zeros_like(u)
        for a, b, k in zip(c, w, d): x = np.maximum(x, k * np.clip(1 - np.abs(u - a) / b, 0, 1) ** .7)
        return x + .10 * deep * (fbm(np.stack([u * 40, 0 * u, 0 * u + seed], -1), 1, 3, seed) - .2)
    return cut

def torn(form, cut, hold=.45):
    """The torn hem moves only the rows below `hold`; above it they stay level, so what is stitched there stays whole."""
    return lambda u, v: form(u, np.where(v < .25, mix(np.minimum(cut(u), hold - .04), hold, v / .25), mix(hold, 1, (v - .25) / .75)))
def big_folds(crests, depth, top=.92):
    """A few deep folds that fall from the shoulders, lean a little and open towards the hem. crests: (place, width, share)."""
    def h(u, v):
        t = 1 - v; out = 0
        for c, w, k in crests: x = (u - c - .05 * (c - .5) * t) / (w * (.75 + .5 * t)); out = out + k * np.exp(-np.abs(x) ** 1.7)
        return depth * smooth(1 - top, .85, t) * out
    return h
def worn(p, u, v, m, h):
    """Dust on the crests, and a pale fringe where the hem tore."""
    top = h(u, v) / max(h(np.linspace(0, 1, 60), np.zeros(60)).max(), 1e-6)
    m['fade'] = np.maximum(.75 * smooth(.25, .95, top), smooth(.030, .006, m['b'] + .012 * (fbm(m['base'], 60, 2, 3) - .5)))
TORN = [0, .09, .25]  # the rows of the game mesh that carry the tears

def hem(p, u, v, P, e, m):
    """Heavy wool: a stitched edge where it isn't torn, fine wrinkles across the folds."""
    return .0045 * (fbm(P * V(1, 1, .45), 34, 3, p.seed) - .5) + .0016 * bump(e - .010, .003) * (v > .3)

def coat():
    """The wool coat below the mail: open in front for the stride, long and torn behind."""
    h, w = 40, 150; v, u = np.meshgrid(np.linspace(0, 1, h), np.linspace(0, 1, w), indexing='ij')
    q = np.radians(mix(24, 336, u)); low = .47 - .15 * smooth(60, 180, np.degrees(np.minimum(q, 2 * np.pi - q)))
    base = torso(wide(W, -.002), wide(F, -.002), wide(B, -.002), C, (24, 336), (.45, .86))(u, 1 - v); base[..., 2] = mix(.86, low, v)
    r = np.random.default_rng(11); k = np.cumsum(r.uniform(.5, 1.7, 12)); k = np.interp(u, np.linspace(0, 1, 12), (k - k[0]) / (k[-1] - k[0])); ph = k * 10 * 2 * np.pi
    n = np.stack([np.sin(q), -np.cos(q), 0 * q], -1); tn = np.stack([np.cos(q), np.sin(q), 0 * q], -1)
    grid = base + n * ((np.sin(ph) * .5 + .42) * mix(.014, .075, v ** .8))[..., None] + tn * (np.cos(ph) * mix(.006, .022, v))[..., None]
    G = cloth.drape('coat', grid, np.where(v < .02, 1.0, 0), legs_solid(), frames=55, soften=(.8, 1.4), bend=1.6, mass=.5)[::-1]
    form, cut = sheet(G), ragged(3, 17, .30)
    yield Part('coat', torn(form, cut), 40, TORN + [.5, .75, 1], 'wool', skirt_skin, rim=(.004, .004, .004, 0), detail=hem, density=.58, lining=.005, look={'mud': 1.3, 'apart': 1}, flip=False)

def tabard():
    """A strip of the company's cloth over the faulds, front and back, tucked under the belt."""
    for name, s, long in (('tabard', -1, .40), ('tabardback', 1, .33)):
        h, w = 46, 34; v, u = np.meshgrid(np.linspace(0, 1, h), np.linspace(-1, 1, w), indexing='ij'); half = mix(.088, .125, v)
        z = mix(1.050, long, v); d = (F if s < 0 else B)(np.maximum(z, .62)) + .020 + .030 * v; x = u * half
        y = -.015 + s * (d * np.sqrt(np.clip(1 - (x / .30) ** 2, 0, 1)) + .016 * v * np.sin(u * 7.5 + 1.1 * s) + .010 * v * np.sin(u * 13 + 2))
        P, q = cloth.solid(torso(wide(W, .012), wide(F, .012), wide(B, .012), C, (-180, 180), (.72, 1.04)), 36, 10)
        G = cloth.drape(name, np.stack([x, y, z], -1), np.where(v < .03, 1.0, 0), [(P, q)] + legs_solid(), frames=50, soften=(1, 1.6), bend=1.2, mass=.45)[::-1]
        if s > 0: G = G[:, ::-1]
        form, cut = sheet(G), ragged(8 + s, 6, .26); skin = skirt_skin
        def d2(p, u, v, P, e, m):
            m['face'] = np.zeros_like(u); return hem(p, u, v, P, e, m) + .0014 * bump(e - .020, .004)
        yield Part(name, torn(form, cut), 8, TORN + [.42, .6, .8, 1], 'wool', skin, rim=(.004,) * 3 + (0,), detail=d2, density=.85, lining=.005, look={'mud': 1.1, 'apart': 1, 'tone': (.030, .033, .042)}, flip=False)

def sign(p, P, c, r, m, w=.011):
    """The Vigil's broken ring, stitched in pale thread, half worn off."""
    x, z = P[..., 0] - c[0], P[..., 2] - c[2]; R = np.hypot(x, z); a = np.degrees(np.arctan2(x, z)); m['sign'] = smooth(w + .002, w - .002, np.abs(R - r)) * smooth(15, 18, np.abs(a - 38)); return .0015 * m['sign']

def cape():
    """What is left of a short cape: hung from the throat, torn, trailing behind the shoulders."""
    h, w = 44, 60; v, u = np.meshgrid(np.linspace(0, 1, h), np.linspace(-1, 1, w), indexing='ij'); q = u * np.radians(mix(105, 62, v ** .6))
    r = mix(.135, .285, v ** .55) + .022 * v ** .6 * np.sin(u * 11 + .8)
    grid = np.stack([np.sin(q) * r, -.02 + np.cos(q) * r + .015, mix(1.452, .80, v) - .035 * (1 - np.cos(q)) * (1 - v)], -1)
    P1, f1 = cloth.solid(torso(wide(W, .006), F, wide(B, .012), C, (-180, 180), (.90, 1.45)), 36, 16); hit = [(P1, f1)]
    for s in (1, -1):
        P, f = cloth.solid(sweep([V(.078, .01, 1.385), V(.176, .01, 1.352), V(.262, .012, 1.190)], [V(.118, 0, 1.485), V(.262, 0, 1.475), V(.365, .008, 1.236)], [.110, .160, .105], (-125, 125))); hit.append((P * V(s, 1, 1), f if s > 0 else f[:, ::-1]))
    G = cloth.drape('cape', grid, np.where(v < .03, 1.0, 0), hit, frames=55, soften=(1.2, 2.4), bend=1.0, mass=.45)[::-1][:, ::-1]
    form, cut = sheet(G), ragged(21, 9, .42)
    def skin(P):
        t = smooth(1.40, 1.22, P[:, 2]); b = smooth(1.18, .98, P[:, 2]); return {'chest': 1 - t, 'cape.1': t * (1 - b), 'cape.2': t * b}
    big = big_folds(((.24, .11, 1), (.76, .13, .85)), .045)
    def detail(p, u, v, P, e, m): worn(p, u, v, m, big); return hem(p, u, v, P, e, m) + sign(p, P, V(0, 0, 1.225), .088, m, .013)
    yield Part('cape', raised(torn(form, cut), big), 22, TORN + [.4, .55, .7, .85, 1], 'wool', skin, rim=(.004,) * 4, detail=detail, density=.72, lining=.005, look={'mud': .5, 'apart': 1, 'tone': (.026, .026, .030)}, flip=False)

def scarf():
    """Cloth wound round the throat, over the gorget and the straps."""
    def f(u, v):
        q = 2 * np.pi * u; t = v * 2 * np.pi; r = V(.138, .150); w = .030 + .008 * np.sin(q * 2 + 1) + .006 * np.sin(q * 5)
        c = np.stack([np.sin(q) * r[0], -np.cos(q) * r[1] - .012, 1.425 + .012 * np.cos(q * 1) - .028 * np.cos(q) ** 3], -1); o = np.stack([np.sin(q), -np.cos(q), 0 * q], -1)
        return c + o * (np.cos(t) * w * .8)[..., None] + V(0, 0, 1) * (np.sin(t) * w * 1.05)[..., None]
    def wraps(p, u, v, P, e, m): return .010 * np.abs(np.sin(v * np.pi * 5 + 1.2 * np.sin(u * 13) + u * 4)) ** .6 + .006 * (fbm(P, 30, 3, 5) - .5)
    yield Part('scarf', f, 18, 6, 'wool', 'chest', rim=(0,) * 4, detail=wraps, density=.8, look={'mud': 0, 'apart': 1, 'tone': (.026, .024, .024)})

# ---------------------------------------------------------------- arms: built upright, +z up the blade, edge towards -y

SWORD, SHIELD = V(-1.1, 0, .30), V(1.1, 0, 0)  # they rest beside the figure, so neither shades the other

def sword(blade=.88, width=.048, arm=.125, low=.075, o=SWORD, rows=(0, .3, .6, .86, .95, 1)):
    """arm: half the guard. low: how far the grip runs below the leading hand."""
    L = blade
    wd = curve([0, .05, .55, .86, .95, 1], [width, width * .98, width * .80, width * .60, width * .36, .001]); th = curve([0, .5, 1], [.0085, .0072, .002])
    def f(u, v):
        q = u * 2 * np.pi; c, s = np.cos(q), np.sin(q)
        k = np.abs(c) + np.abs(s); return o + np.stack([s / k * th(v), -c / k * wd(v), .085 + v * L], -1)
    def d(p, u, v, P, e, m):
        y = np.abs(P[..., 1] - o[1]) / width; m['pale'] = smooth(.60, .78, np.abs(P[..., 1] - o[1]) / np.maximum(wd(v), 1e-4)) * .8
        return -.0026 * smooth(.30, .20, y) * smooth(.70, .62, v) - .0012 * np.clip(fbm(P, 60, 3, 8) - .62, 0, 1) * 8 * smooth(.7, 1, y)
    yield Part('blade', f, [0, .25, .5, .75, 1], rows, 'steel', 'weapon', rim=(0,) * 4, detail=d, density=.95, look={'rust': .5, 'mud': 0})
    k = arm / .125
    g = tube([o + V(0, -.125 * k, .098), o + V(0, -.118 * k, .090), o + V(0, -.05, .076), o + V(0, 0, .073), o + V(0, .05, .076), o + V(0, .118 * k, .090), o + V(0, .125 * k, .098)],
             [.001, .0125, .0105, .0145, .0105, .0125, .001], up=(1, 0, 0), p=.8)
    yield Part('guard', g, 6, [0, .08, .3, .5, .7, .92, 1], 'steel', 'weapon', rim=(0,) * 4, look={'tone': (.40, .26, .13), 'mud': 0, 'rust': .1})
    gr = tube([o + V(0, 0, -low), o, o + V(0, 0, .072)], [V(.0125, .0150), V(.0135, .0175), V(.0135, .0165)], up=(0, 1, 0))
    yield Part('grip', gr, 6, 3, 'leather', 'weapon', rim=(0,) * 4, detail=lambda p, u, v, P, e, m: .0018 * np.abs(np.sin((v * (low + .072) * 88 + u) * np.pi)) ** .5, look={'tone': (.035, .020, .013), 'mud': 0})
    def pom(u, v):
        q = u * 2 * np.pi; a = v * np.pi; r = .031 * np.sin(a) ** .55; return o + V(0, 0, -low - .028) + np.stack([-np.cos(a) * .016, np.cos(q) * r, np.sin(q) * r], -1)
    def ring(p, u, v, P, e, m): r = np.hypot(P[..., 1] - o[1], P[..., 2] - o[2] + low + .028); m['bronze'] = smooth(.004, .002, np.abs(r - .018)); return .002 * m['bronze']
    yield Part('pommel', pom, 10, [0, .2, .5, .8, 1], 'steel', 'weapon', rim=(0,) * 4, detail=ring, look={'mud': 0})

def shield(H=1.17, half=.322):
    o = SHIELD; r = .95
    w = curve([0, .02, .10, .25, .45, .65, 1], [.022, .055, .125, .205, .262, .285, .272])
    def outer(u, v):
        x = (2 * u - 1) * w(v) * half / .285; a = x / r; edge = .030 * (1 - (2 * u - 1) ** 2) * smooth(.8, 1, v)
        z = .03 + v * H + edge; y = -r * np.cos(a) + r + .055 * (v - .55) ** 2 - .010 * np.exp(-(x / .20) ** 2)
        return o + np.stack([r * np.sin(a), y, z], -1)
    c = V(0, .03 + .655 * H)
    def d(p, u, v, P, e, m):
        x, z = P[..., 0] - o[0], P[..., 2] - c[1]; R = np.hypot(x, z); ang = np.degrees(np.arctan2(x, z))
        rimw = smooth(.026, .0235, e); m['steel'] = rimw
        gap = smooth(15, 17, np.abs(ang - 38) + 1.5 * np.sin(R * 400)); ring = smooth(  .0195, .0175, np.abs(R - .165)) * gap; m['pale'] = ring
        worn = fbm(P, 7, 4, 77); m['face'] = 1.0 - rimw; m['worn'] = .16 * (worn - .42) + .10 * smooth(.35, .0, v)
        plank = np.abs(((x + .5) / .082) % 1 - .5); H_ = -.0022 * smooth(.47, .495, plank) * (1 - rimw) + .0052 * rimw + .0068 * ring
        a, b = m['a'], m['b']; cut = scratches(x, z, 12, 26, (.06, .22), .0024, -.9); m['cut2'] = cut; m['worn'] = m['worn'] + cut * .6
        pts = along(p, [.08, .08, .08, .92, .92, .92, .30, .70, .5, .15, .85, .22, .78], [.42, .60, .80, .42, .60, .80, .975, .975, .975, .22, .22, .975, .975])
        for t in (62, 105, 150, 195, 240, 285, 330, 15): pts.append(p.form(np.array(.5 + .165 * np.sin(np.radians(t)) / (2 * w(.655))), np.array(.655 + .165 * np.cos(np.radians(t)) / H)))
        return H_ - .0045 * cut * (1 - .7 * ring) - .002 * bump(np.abs(R - .165) - .0195, .003) * (1 - rimw) + rivets(m, P, pts, .0075, .0042, 'steel')
    yield Part('shield', outer, 10, [0, .04, .12, .25, .4, .55, .7, .85, 1], 'wood', 'shield', rim=(.011,) * 4, round=.004, detail=d, density=.92, look={'mud': .9}, flip=None)
    inner = lambda u, v: outer(u, v) + V(0, .010, 0)
    def b(p, u, v, P, e, m):
        x, z = P[..., 0] - o[0], P[..., 2]; m['steel'] = smooth(.018, .016, e); plank = np.abs(((x + .5) / .082) % 1 - .5); s = 0
        for zz, t in ((.70, .3), (.95, -.2)): q = smooth(.021, .018, np.abs(z - zz - t * x)); m['hide'] = np.maximum(m.get('hide', 0), q); s = s + .004 * q
        bar = smooth(.030, .027, np.abs(z - .45)) + smooth(.030, .027, np.abs(z - 1.08)); return s + .006 * bar - .0022 * smooth(.47, .495, plank) + .003 * m['steel']
    yield Part('shieldback', inner, 8, [0, .04, .12, .25, .5, .75, 1], 'wood', 'shield', rim=(0,) * 4, detail=b, density=.36, flip=True)
    h = tube([o + V(-.085, .010, .840), o + V(-.075, .070, .840), o + V(0, .092, .840), o + V(.075, .070, .840), o + V(.085, .010, .840)], [.011, .012, .013, .012, .011], up=(0, 0, 1))
    yield Part('handle', h, 5, 4, 'leather', 'shield', rim=(0,) * 4)

def parts():
    out = []
    for g in (helm(), gorget(), cuirass(), faulds(), belt(), tassets(), mail(.745), coat(), tabard(), scarf(), cape(), pauldron(1.15), arm(), gauntlet(), leg(), sword(), shield()): out += list(g)
    return stature.apply(out)

# ---------------------------------------------------------------- performance

def breeze(k):
    """A light wind from the left; it repeats with the clip."""
    return lambda t, T: (-k * (.6 + .5 * np.sin(2 * np.pi * t / T)), k * (.7 + .7 * np.sin(4 * np.pi * t / T + 1)), 0)

def rig():
    from motion import Rig
    return Rig(extra={'cape.1': ('chest', V(0, .14, 1.42), V(0, .20, 1.14)), 'cape.2': ('cape.1', V(0, .20, 1.14), V(0, .23, .84)), 'weapon': ('root', SWORD, SWORD + V(0, 0, .9)), 'shield': ('root', SHIELD + V(0, .092, .840), SHIELD + V(0, .092, 1.12))},
               holds={'hand.R': ('weapon', 0, 1), 'hand.L': ('shield', 0, 1)},
               grips={'weapon': (SWORD, V(0, 0, 1)), 'shield': (SHIELD + V(0, .092, .840), V(-1, 0, 0))},
               swing={'skirt.F': (1.9, .32, None), 'skirt.B': (1.7, .30, None), 'cape.1': (1.6, .34, breeze(.012)), 'cape.2': (1.3, .26, breeze(.035))})

STAND = {'hips': (3, 0, -20), 'move:hips': (0, .005, -.040), 'spine': (3, 0, 5), 'chest': (4, 0, 7), 'neck': (2, 0, 3), 'head': (3, 0, 6), 'clavicle.L': (0, 0, 0), 'clavicle.R': (0, 0, 0),
         'at:foot.L': (.150, -.150, .085), 'foot.L': (0, 0, 8), 'at:foot.R': (-.205, .165, .085), 'foot.R': (0, 0, -22),
         'weapon': (-.395, -.150, 1.045, 4, -13, 12), 'shield': (.225, -.345, .955, -3, 0, 14), 'elbow.R': (-.75, .7, -.8), 'elbow.L': (.9, .5, -.7)}

def clips(R):
    from motion import join
    s = lambda **k: {**STAND, **{a.replace('_', ':') if a.startswith(('at_', 'move_')) else a: v for a, v in k.items()}}
    p = lambda base, d: {**base, **d}
    tau = 2 * np.pi
    def breathe(t, T=4.0):
        a = np.sin(tau * t / T); b = np.sin(tau * t / T - .7)
        return {'chest': (-1.5 * a, 0, 0), 'move:hips': (.004 * np.sin(tau * t / T), 0, .0035 * a), 'clavicle.L': (0, -1.5 * a, 0), 'clavicle.R': (0, 1.5 * a, 0),
                'weapon': (0, 0, .008 * b, .8 * b, 0, 0), 'shield': (0, 0, .006 * b, .5 * b, 0, 0)}
    look = p(STAND, {'head': (4, 0, 24), 'neck': (2, 0, 8), 'chest': (4, 0, 10), 'move:hips': (.012, .005, -.044)})
    away = p(STAND, {'head': (2, 0, -12), 'move:hips': (-.012, .008, -.040), 'weapon': (-.395, -.150, 1.035, 6, -11, 12)})
    idle = R.clip('idle', 4, [(0, STAND), (1.2, look), (1.9, look), (3.0, away)], True, breathe)

    # Strides in out of the air, lands low behind the shield, and rises.
    air = p(STAND, {'hips': (14, 0, -30), 'move:hips': (0, .42, .50), 'spine': (8, 0, 4), 'chest': (10, 0, 6), 'head': (-14, 0, 14), 'at:foot.L': (.13, -.02, .72), 'foot.L': (-24, 0, 4), 'at:foot.R': (-.17, .74, .60), 'foot.R': (48, 0, -14),
                    'weapon': (-.47, .34, 1.62, -52, -18, 10), 'shield': (.23, .06, 1.50, -14, 0, 18)})
    touch = p(STAND, {'hips': (12, 0, -22), 'move:hips': (0, -.015, -.075), 'chest': (10, 0, 6), 'weapon': (-.43, -.02, 1.12, -14, -16, 10), 'shield': (.225, -.36, .950, -4, 0, 14)})
    sunk = p(STAND, {'hips': (21, 0, -18), 'move:hips': (0, -.035, -.215), 'spine': (9, 0, 5), 'chest': (12, 0, 7), 'head': (-12, 0, 6), 'weapon': (-.42, -.13, .90, 24, -20, 10), 'shield': (.205, -.405, .820, -7, 0, 12)})
    arrive = R.clip('arrive', .7, [(0, air), (.30, touch, 'in'), (.40, sunk, 'out'), (.70, STAND)])

    # Drives the shield into the ground and sights along the sword over its rim.
    lift = p(STAND, {'move:hips': (0, .012, -.030), 'shield': (.205, -.35, 1.00, -6, 0, 10), 'weapon': (-.37, .03, 1.24, 22, -10, 8), 'chest': (0, 0, 4)})
    set_ = p(STAND, {'hips': (16, 0, -26), 'move:hips': (.020, -.055, -.150), 'spine': (8, 0, 6), 'chest': (10, 0, 6), 'neck': (0, 0, 6), 'head': (-10, 0, 12), 'at:foot.R': (-.215, .245, .085), 'at:foot.L': (.15, -.17, .085),
                     'shield': (.150, -.415, .815, -9, 0, 6), 'weapon': (-.350, -.130, 1.110, 20, -15, 8), 'elbow.R': (-1, .6, -.3)})
    brace = R.clip('brace', .4, [(0, STAND), (.13, lift, 'out'), (.27, set_, 'in'), (.40, p(set_, {'move:hips': (.020, -.050, -.158)}), 'out')])

    # Opens the shield, cuts down from the shoulder with the whole back, recovers.
    wind = p(STAND, {'hips': (-3, 0, -36), 'move:hips': (0, .050, -.050), 'spine': (-4, 0, -8), 'chest': (-7, 0, -12), 'head': (4, 0, 34), 'shield': (.265, -.330, .985, -6, 6, 26), 'weapon': (-.330, .125, 1.560, -58, -14, -6), 'elbow.R': (-1, .3, .2)})
    hit = p(STAND, {'hips': (15, 0, 4), 'move:hips': (-.010, -.100, -.105), 'spine': (10, 0, 10), 'chest': (13, 0, 14), 'neck': (-4, 0, -6), 'head': (-10, 0, -10), 'shield': (.330, -.230, .880, -2, 8, 44), 'weapon': (-.150, -.545, 1.130, 93, 6, -4), 'elbow.R': (-.8, .3, -.8)})
    past = p(hit, {'hips': (17, 0, 9), 'move:hips': (-.010, -.105, -.125), 'weapon': (-.070, -.510, .900, 124, 16, -6), 'chest': (15, 0, 19)})
    strike = R.clip('strike', .6, [(0, STAND), (.17, wind, 'out'), (.30, hit, 'in'), (.37, past, 'out'), (.60, STAND)])

    up = p(STAND, {'hips': (-3, 0, -10), 'move:hips': (0, .005, -.020), 'spine': (-4, 0, 2), 'chest': (-7, 4, -2), 'head': (-14, 0, 6), 'clavicle.R': (0, 14, 0), 'weapon': (-.330, -.060, 1.760, 2, -6, 8), 'elbow.R': (-1, .1, 0), 'shield': (.265, -.320, .985, -5, 4, 24)})
    down = p(up, {'move:hips': (0, .000, -.065), 'chest': (0, 2, 0), 'spine': (2, 0, 2), 'head': (-8, 0, 8), 'weapon': (-.360, -.110, 1.560, 10, -8, 8), 'shield': (.255, -.330, .930, -3, 3, 22)})
    cheer = R.clip('cheer', 2, [(0, up), (.42, down), (1.0, up), (1.42, down)], True, lambda t: breathe(t, 2))
    return join({'idle': (idle, True), 'arrive': (arrive, False), 'brace': (brace, False), 'strike': (strike, False), 'cheer': (cheer, True)})
