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
        return depth * smooth(1 - top, .75, t) * out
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
    """What is left of a short cape: it lies flat between the shoulder blades and folds at either side, torn below."""
    hang = lambda z: B(z) + .034 + .075 * smooth(1.30, .82, z)
    side = lambda z: mix(.205, .150, smooth(1.30, 1.45, z))
    sheet_ = torso(side, F, hang, C, (112, 248), (lambda q: .84 + .05 * np.cos(q * 3), 1.462)); big = big_folds(((.15, .085, 1), (.87, .10, .9)), .060); cut = ragged(21, 9, .42)
    def skin(P):
        t = smooth(1.40, 1.22, P[:, 2]); b = smooth(1.18, .98, P[:, 2]); return {'chest': 1 - t, 'cape.1': t * (1 - b), 'cape.2': t * b}
    def detail(p, u, v, P, e, m): worn(p, u, v, m, big); return hem(p, u, v, P, e, m) + sign(p, P, V(0, 0, 1.215), .092, m, .013)
    yield Part('cape', raised(torn(sheet_, cut), big), 24, TORN + [.4, .55, .7, .85, 1], 'wool', skin, rim=(.004,) * 4, detail=detail, density=.72, lining=.005, look={'mud': .5, 'apart': 1, 'tone': (.030, .030, .035)})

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
         'weapon': (-.395, -.150, 1.045, -11, -7, 75), 'shield': (.225, -.345, .955, -3, 0, 14), 'elbow.R': (-.75, .7, -.8), 'elbow.L': (.9, .5, -.7)}

# What a clip may change about the hands and knees; a key that moves one needs it in all.
HANDS = {'free.L': (0,), 'free.R': (0,), 'open.L': (0,), 'open.R': (0,), 'hand.L': (0, 0, 0), 'hand.R': (0, 0, 0), 'flip.L': (0,), 'flip.R': (0,), 'slide:hand.R': (0,), 'at:hand.L': (.45, -.10, .95), 'at:hand.R': (-.45, -.10, .95), 'knee.L': (.28, -1, 0), 'knee.R': (-.28, -1, 0)}

def clips(R):
    from motion import held, join, shake
    s = lambda **k: {**STAND, **{a.replace('_', ':') if a.startswith(('at_', 'move_')) else a: v for a, v in k.items()}}
    p = lambda base, d: {**base, **d}
    tau = 2 * np.pi
    def breathe(t, T=4.0):
        a = np.sin(tau * t / T); b = np.sin(tau * t / T - .7)
        return {'chest': (-1.5 * a, 0, 0), 'move:hips': (.004 * np.sin(tau * t / T), 0, .0035 * a), 'clavicle.L': (0, -1.5 * a, 0), 'clavicle.R': (0, 1.5 * a, 0),
                'weapon': (0, 0, .008 * b, .8 * b, 0, 0), 'shield': (0, 0, .006 * b, .5 * b, 0, 0)}
    look = p(STAND, {'head': (4, 0, 24), 'neck': (2, 0, 8), 'chest': (4, 0, 10), 'move:hips': (.012, .005, -.044)})
    away = p(STAND, {'head': (2, 0, -12), 'move:hips': (-.012, .008, -.040), 'weapon': (-.395, -.150, 1.035, -9, -6, 75)})
    idle = R.clip('idle', 4, [(0, STAND), (1.2, look), (1.9, look), (3.0, away)], True, breathe)

    # Leaps in with the sword up, hangs for a moment, and comes down with all his weight behind the shield.
    air = p(STAND, {'hips': (4, 0, -34), 'move:hips': (0, .40, .60), 'spine': (-6, 0, -4), 'chest': (-10, 0, -12), 'head': (6, 0, 26), 'at:foot.L': (.15, -.06, .86), 'foot.L': (-20, 0, 4), 'at:foot.R': (-.20, .82, .72), 'foot.R': (60, 0, -14),
                    'weapon': held(-.36, .42, 2.10, (-.1, .75, .65), (0, -.6, .8)), 'shield': held(.26, .02, 1.72, (0, .2, 1), (.2, -1, .2)), 'elbow.R': (-1, .3, .2)})
    hang = p(air, {'move:hips': (0, .27, .56), 'hips': (10, 0, -32), 'weapon': held(-.36, .30, 2.12, (-.1, .60, .8), (0, -.8, .6)), 'shield': held(.25, -.12, 1.66, (0, .1, 1), (.2, -1, .1))})
    touch = p(STAND, {'hips': (16, 0, -20), 'move:hips': (0, -.03, -.09), 'spine': (8, 0, 2), 'chest': (10, 0, 4), 'head': (-10, 0, 10), 'weapon': held(-.46, -.30, 1.30, (-.35, -.65, .60), (0, -.7, -.7)), 'shield': held(.200, -.46, .93, (0, -.05, 1), (.1, -1, 0))})
    sunk = p(STAND, {'hips': (32, 0, -14), 'move:hips': (0, -.06, -.36), 'spine': (12, 0, 4), 'chest': (14, 0, 8), 'neck': (-6, 0, 0), 'head': (-22, 0, 4), 'at:foot.R': (-.225, .230, .10), 'foot.R': (24, 0, -22),
                     'weapon': held(-.60, .06, .66, (-.60, .72, .22), (-.3, -.3, -.9)), 'shield': held(.150, -.50, .800, (0, .10, 1), (.1, -1, .1)), 'elbow.R': (-1, .5, .2)})
    arrive = R.clip('arrive', .7, [(0, air), (.13, hang, 'out'), (.30, touch, 'in'), (.37, sunk, 'out'), (.46, p(sunk, {'move:hips': (0, -.055, -.345), 'head': (-26, 0, 8)})), (.70, STAND)])

    # Drives the shield into the ground and sights along the sword over its rim.
    lift = p(STAND, {'move:hips': (0, .030, -.020), 'shield': (.205, -.35, 1.06, -6, 0, 10), 'weapon': (-.37, .03, 1.24, 22, -10, 8), 'chest': (-5, 0, 0)})
    set_ = p(STAND, {'hips': (16, 0, -26), 'move:hips': (.020, -.055, -.150), 'spine': (8, 0, 6), 'chest': (10, 0, 6), 'neck': (0, 0, 6), 'head': (-10, 0, 12), 'at:foot.R': (-.215, .245, .085), 'at:foot.L': (.15, -.17, .085),
                     'shield': (.150, -.415, .815, -9, 0, 6), 'weapon': (-.350, -.130, 1.110, -9, -23, 75), 'elbow.R': (-1, .6, -.3)})
    brace = R.clip('brace', .4, [(0, STAND), (.13, lift, 'out'), (.25, set_, 'in'), (.40, p(set_, {'move:hips': (.020, -.050, -.165)}), 'out')])

    # Coils behind the shield with the sword down his back, steps in, and cuts with hips, back and arm.
    wind = p(STAND, {'hips': (-8, 0, -48), 'move:hips': (-.02, .10, -.07), 'spine': (-8, 0, -12), 'chest': (-14, 0, -18), 'neck': (4, 0, 14), 'head': (8, 0, 40), 'clavicle.R': (0, 14, 0), 'shield': held(.24, -.46, 1.10, (0, .15, 1), (.35, -1, 0)),
                     'weapon': held(-.36, .24, 1.62, (.25, .85, -.10), (0, .2, 1)), 'elbow.R': (-1, .1, .5)})
    hit = p(STAND, {'hips': (20, 0, 16), 'move:hips': (0, -.20, -.18), 'spine': (12, 0, 12), 'chest': (15, 0, 16), 'neck': (-6, 0, -10), 'head': (-14, 0, -16), 'at:foot.L': (.170, -.360, .085), 'at:foot.R': (-.205, .190, .12), 'foot.R': (30, 0, -10),
                    'shield': held(.44, -.12, .98, (.2, .15, 1), (.9, -.5, 0)), 'weapon': held(-.08, -.66, 1.14, (.02, -1, -.05), (.05, 0, -1)), 'elbow.R': (-.8, .3, -.8)})
    past = p(hit, {'hips': (25, 0, 26), 'move:hips': (.02, -.215, -.215), 'chest': (19, 0, 24), 'weapon': held(.14, -.56, .84, (.60, -.70, -.40), (.4, 0, -.9)), 'shield': held(.50, -.02, .94, (.25, .2, 1), (1, -.25, 0))})
    strike = R.clip('strike', .6, [(0, STAND), (.13, wind, 'out'), (.19, p(wind, {'move:hips': (-.02, .11, -.085)})), (.30, hit, 'snap'), (.36, past, 'out'), (.43, p(past, {'move:hips': (.02, -.21, -.21)})), (.60, STAND)])

    # The second blow: the whole man goes in behind the shield.
    coil = p(STAND, {'hips': (4, 0, 24), 'move:hips': (.03, .12, -.13), 'spine': (6, 0, 14), 'chest': (8, 0, 22), 'neck': (0, 0, -14), 'head': (-6, 0, -34), 'shield': held(.46, .04, 1.10, (0, .15, 1), (.55, -.85, 0)), 'weapon': held(-.34, -.44, 1.10, (-.3, -.35, .9), (0, -1, 0)), 'elbow.L': (1, .8, -.2)})
    bash = p(STAND, {'hips': (24, 0, -46), 'move:hips': (0, -.27, -.17), 'spine': (10, 0, -10), 'chest': (10, 0, -18), 'neck': (-4, 0, 14), 'head': (-14, 0, 36), 'at:foot.L': (.150, -.440, .085), 'at:foot.R': (-.205, .200, .13), 'foot.R': (36, 0, -16),
                     'shield': held(.06, -.80, 1.14, (0, -.32, 1), (0, -1, -.25)), 'weapon': held(-.52, .30, 1.16, (-.32, .40, .86), (-1, 0, -.4)), 'elbow.R': (-1, .5, .2)})
    shove = p(bash, {'move:hips': (0, -.30, -.19), 'shield': held(.04, -.84, 1.20, (0, -.05, 1), (0, -1, .1))})
    strike2 = R.clip('strike2', .8, [(0, STAND), (.18, coil, 'out'), (.27, p(coil, {'move:hips': (.03, .135, -.155)})), (.40, bash, 'snap'), (.47, shove, 'out'), (.56, p(shove, {'move:hips': (0, -.29, -.18)})), (.80, STAND)])

    # Sword on shield, twice; the second blow folds him, and the shout throws him open.
    wide = {'at:foot.L': (.225, -.190, .085), 'foot.L': (0, 0, 16), 'at:foot.R': (-.265, .150, .085), 'foot.R': (0, 0, -32)}
    beat = p(STAND, wide | {'hips': (8, 0, -8), 'move:hips': (0, -.02, -.10), 'spine': (8, 0, 2), 'chest': (10, 0, 8), 'head': (-4, 0, 0), 'shield': held(.17, -.42, 1.06, (0, -.05, 1), (0, -1, 0)), 'weapon': held(-.19, -.56, 1.22, (.80, .10, .55), (0, -1, 0)), 'elbow.R': (-1, .2, 0)})
    away_ = p(beat, {'hips': (0, 0, -14), 'move:hips': (0, .01, -.05), 'chest': (-2, 0, -6), 'weapon': held(-.44, -.46, 1.36, (.05, -.35, .95), (0, -1, 0)), 'shield': held(.20, -.36, 1.05, (0, .05, 1), (0, -1, 0))})
    fold = p(beat, {'hips': (20, 0, -4), 'move:hips': (0, .02, -.24), 'spine': (16, 0, 2), 'chest': (22, 0, 8), 'neck': (10, 0, 0), 'head': (18, 0, 0), 'shield': held(.16, -.46, .94, (0, -.12, 1), (0, -1, 0)), 'weapon': held(-.20, -.58, 1.04, (.80, .06, .50), (0, -1, 0))})
    shout = p(STAND, wide | {'hips': (-10, 0, -4), 'move:hips': (0, -.09, -.06), 'spine': (-12, 0, 0), 'chest': (-22, 0, 0), 'neck': (-10, 0, 0), 'head': (-26, 0, 0), 'clavicle.L': (0, -12, 0), 'clavicle.R': (0, 12, 0),
                             'weapon': held(-.66, .02, 1.58, (-.42, .12, .9), (-1, .2, -.4)), 'shield': held(.60, .00, 1.30, (.30, .10, .95), (.62, -.78, .1)), 'elbow.R': (-.6, .6, -1), 'elbow.L': (.6, .6, -1)})
    spent = p(shout, {'hips': (2, 0, -4), 'move:hips': (0, -.12, -.12), 'spine': (-2, 0, 0), 'chest': (-8, 0, 0), 'neck': (-4, 0, 0), 'head': (-22, 0, 0), 'weapon': held(-.64, .00, 1.46, (-.50, .02, .86), (-1, .2, -.5)), 'shield': held(.58, -.04, 1.20, (.24, .10, .97), (.55, -.84, .1))})
    roar = R.clip('roar', 1.6, [(0, STAND), (.06, away_, 'out'), (.13, beat, 'in'), (.19, away_, 'out'), (.27, fold, 'in'), (.40, shout, 'over'), (.62, p(shout, {'move:hips': (0, -.10, -.07)})), (1.1, spent), (1.6, STAND)], False,
                  shake(.38, 1.1))

    # Heaves the shield up on his toes and drives it into the stone.
    dip = p(STAND, {'hips': (12, 0, -14), 'move:hips': (0, .03, -.17), 'spine': (8, 0, 0), 'chest': (10, 0, 0), 'head': (6, 0, 4), 'shield': held(.21, -.34, .88, (0, -.1, 1), (0, -1, 0)), 'weapon': held(-.44, -.05, .98, (-.35, .35, .85), (0, -1, 0))})
    heave = p(STAND, {'hips': (-8, 0, -16), 'move:hips': (0, .00, .035), 'spine': (-10, 0, 0), 'chest': (-18, 0, 4), 'neck': (-6, 0, 0), 'head': (-14, 0, 6), 'at:foot.L': (.150, -.150, .125), 'foot.L': (24, 0, 8), 'at:foot.R': (-.205, .165, .125), 'foot.R': (24, 0, -22),
                      'shield': held(.10, -.36, 1.66, (0, .25, 1), (0, -1, .25)), 'weapon': held(-.56, .14, 1.30, (-.36, .28, .89), (-1, 0, -.4)), 'elbow.R': (-1, .5, 0), 'elbow.L': (1, -.3, 0)})
    slam = p(STAND, {'hips': (24, 0, -30), 'move:hips': (0, -.04, -.37), 'spine': (10, 0, 4), 'chest': (12, 0, 4), 'neck': (0, 0, 8), 'head': (8, 0, 14), 'at:foot.L': (.200, -.250, .085), 'at:foot.R': (-.225, .330, .13), 'foot.R': (46, 0, -14),
                     'shield': held(.10, -.68, .790, (0, .22, 1), (0, -1, .22)), 'weapon': held(-.50, .40, 1.24, (-.26, .42, .87), (-1, 0, -.3)), 'elbow.R': (-1, .3, .5)})
    glare = p(slam, {'move:hips': (0, -.03, -.34), 'neck': (-6, 0, 8), 'head': (-24, 0, 14), 'weapon': held(-.50, .38, 1.30, (-.26, .36, .90), (-1, 0, -.3))})
    cast = R.clip('cast', 1.1, [(0, STAND), (.10, dip, 'out'), (.25, heave, 'out'), (.30, p(heave, {'move:hips': (0, .015, .045)})), (.40, slam, 'snap'), (.52, glare, 'out'), (.74, p(glare, {'move:hips': (0, -.03, -.33)})), (1.1, STAND)], False, shake(.40, .60, 1.4))

    # Struck: the head goes last and comes back last.
    knocked = p(STAND, {'hips': (-14, 0, -40), 'move:hips': (-.02, .13, -.07), 'spine': (-10, 0, -8), 'chest': (-16, 0, -14), 'neck': (-8, 0, 0), 'head': (-20, 0, 26), 'shield': held(.36, -.20, 1.14, (.35, .30, 1), (.7, -.8, .1)), 'weapon': held(-.50, .02, 1.14, (-.38, .06, .92), (-1, 0, -.4))})
    reel = p(STAND, {'hips': (16, 0, -14), 'move:hips': (0, .05, -.14), 'spine': (10, 0, 4), 'chest': (12, 0, 6), 'head': (10, 0, 0), 'shield': held(.20, -.38, .93, (0, -.05, 1), (.1, -1, 0))})
    flinch = R.clip('flinch', .5, [(0, STAND), (.075, knocked, 'out'), (.25, reel), (.50, STAND)])

    # The stone has his feet. He looks, pulls, twists away, and is caught reaching for the light, the shield already too heavy.
    look_ = p(STAND, {'hips': (20, 0, -20), 'move:hips': (0, .06, -.12), 'spine': (14, 0, 0), 'chest': (14, 0, 0), 'neck': (14, 0, 0), 'head': (24, 0, 4), 'shield': held(.36, -.22, 1.06, (.3, .2, 1), (.7, -.7, 0)), 'weapon': held(-.48, -.10, 1.02, (-.34, -.05, .94), (-1, 0, -.3))})
    pull = p(STAND, {'hips': (6, 16, 6), 'move:hips': (.09, -.06, -.11), 'spine': (4, 10, 10), 'chest': (4, 10, 14), 'head': (10, 6, -10), 'shield': held(.56, -.20, 1.04, (.4, 0, 1), (.8, -.6, 0)), 'weapon': held(-.36, -.34, 1.30, (-.24, -.10, .96), (-1, 0, -.3))})
    caught = {'at:foot.L': (.250, -.270, .085), 'foot.L': (0, 0, 4), 'at:foot.R': (-.270, .290, .100), 'foot.R': (18, 0, -46), 'knee.R': (-.7, -1, 0)}
    look_, pull = p(look_, caught), p(pull, caught)
    statue = p(STAND, caught | {'hips': (2, -12, -34), 'move:hips': (.085, -.130, -.225), 'spine': (-14, -12, -10), 'chest': (-20, -14, -14), 'neck': (-8, -8, -4), 'head': (-26, -12, -14), 'clavicle.R': (0, 24, 0), 'clavicle.L': (0, 10, 0),
                       'shield': held(.52, -.30, .790, (.14, .26, .95), (.35, -.92, .2)), 'weapon': held(-.44, .10, 1.86, (-.38, .20, .90), (-1, .2, -.4)), 'elbow.R': (-1, -.1, -.3), 'elbow.L': (.9, .7, -.2)})
    petrify = R.clip('petrify', .9, [(0, p(STAND, {'knee.R': (-.28, -1, 0)})), (.14, look_, 'out'), (.36, pull), (.50, p(pull, {'hips': (12, 10, 0), 'move:hips': (.07, -.03, -.17), 'head': (18, 0, -6)})), (.76, statue, 'out'), (.90, statue)], False, shake(.14, .66, 1.2))

    # Strains, breaks out with everything at once, and stands there getting his breath.
    strain = p(statue, {'hips': (12, -6, -30), 'move:hips': (.06, -.09, -.29), 'chest': (-6, -8, -10), 'head': (-10, -4, -6), 'weapon': held(-.40, -.06, 1.54, (-.30, .06, .95), (-1, .1, -.3))})
    burst = p(STAND, caught | {'knee.R': (-.28, -1, 0)} | {'hips': (-4, 0, -10), 'move:hips': (0, -.12, -.10), 'spine': (-10, 0, 0), 'chest': (-18, 0, 4), 'neck': (-4, 0, 0), 'head': (-14, 0, 4), 'weapon': held(-.66, -.06, 1.34, (-.48, -.05, .87), (-1, .2, -.6)), 'shield': held(.60, -.18, 1.14, (.35, .1, .93), (.75, -.65, .1)), 'elbow.R': (-.6, .8, -.6)})
    pant = p(STAND, {'knee.R': (-.28, -1, 0), 'hips': (24, 0, -16), 'move:hips': (0, .02, -.18), 'spine': (14, 0, 2), 'chest': (16, 0, 4), 'neck': (8, 0, 0), 'head': (14, 0, 0), 'shield': held(.20, -.42, .84, (0, 0, 1), (.1, -1, 0)), 'weapon': held(-.44, -.24, .92, (-.4, -.5, .75), (0, -1, 0))})
    wake = R.clip('wake', 1.0, [(0, statue), (.17, strain), (.25, burst, 'snap'), (.36, p(burst, {'move:hips': (0, -.135, -.12)}), 'out'), (.60, pant), (1.0, p(STAND, {'knee.R': (-.28, -1, 0)}))], False, shake(.0, .24, 1.0))

    # Down on his knees behind the shield, holding on to it; then it falls, and he with it.
    kneel = {'at:foot.L': (.150, .400, .100), 'foot.L': (74, 0, 4), 'at:foot.R': (-.170, .420, .100), 'foot.R': (74, 0, -6), 'knee.L': (.2, -1, -.3), 'knee.R': (-.2, -1, -.3)}
    stand0 = p(STAND, {'free.R': (0,), 'open.R': (0,), 'at:hand.R': (-.42, -.10, .70), 'hand.R': (0, 0, 0), 'knee.L': (.28, -1, 0), 'knee.R': (-.28, -1, 0)})
    jolt = p(stand0, {k: knocked[k] for k in ('hips', 'move:hips', 'spine', 'chest', 'neck', 'head', 'shield', 'weapon')})
    down_ = p(stand0, kneel | {'hips': (16, 0, -8), 'move:hips': (.02, .00, -.415), 'spine': (14, 0, 2), 'chest': (18, 0, 4), 'neck': (14, 0, 0), 'head': (26, 0, 8), 'shield': held(.10, -.56, .800, (.05, .06, 1), (0, -1, 0)), 'weapon': held(-.46, -.24, .60, (-.2, .72, -.62), (0, .3, 1)), 'elbow.R': (-.8, .8, -.2)})
    sag = p(down_, {'hips': (22, 4, -6), 'move:hips': (.02, -.03, -.430), 'chest': (22, 4, 6), 'head': (32, 0, 14), 'shield': held(.11, -.60, .790, (.05, .00, 1), (0, -1, 0)), 'weapon': held(-.48, -.30, .44, (-.2, .87, -.41), (0, .3, 1)), 'open.R': (.4,), 'at:hand.R': (-.42, -.22, .52)})
    fallen = p(down_, {'hips': (66, 4, -4), 'move:hips': (.03, -.22, -.545), 'spine': (12, 0, 4), 'chest': (8, 0, 8), 'neck': (-8, 0, 10), 'head': (-10, -18, 44), 'shield': held(.13, -.74, .165, (.10, -1, .02), (0, -.02, -1)), 'free.R': (1,), 'open.R': (.75,), 'at:hand.R': (-.44, -.80, .12), 'hand.R': (-40, 0, 0), 'elbow.R': (-1, .2, .25),
                       'weapon': held(-.58, -.36, .030, (-.12, .99, 0), (1, .1, 0)), 'at:foot.L': (.170, .480, .090), 'at:foot.R': (-.190, .500, .090), 'foot.L': (84, 0, 10), 'foot.R': (84, 0, -14)})
    bump_ = p(fallen, {'move:hips': (.03, -.225, -.515), 'chest': (4, 0, 8), 'head': (-20, -14, 40), 'at:hand.R': (-.45, -.81, .18), 'weapon': held(-.58, -.36, .085, (-.12, .99, -.05), (1, .1, 0))})
    drop = p(down_, {'hips': (4, 0, -22), 'move:hips': (.01, .07, -.20), 'chest': (2, 0, -4), 'head': (6, 0, 14), 'at:foot.L': (.150, .06, .100), 'at:foot.R': (-.185, .30, .100), 'foot.L': (30, 0, 4), 'shield': held(.22, -.44, .92, (.12, .16, 1), (.2, -1, 0)), 'weapon': held(-.46, -.04, .92, (-.12, .52, .84), (0, -.85, .5))})
    die = R.clip('die', 1.1, [(0, stand0), (.08, jolt, 'out'), (.20, drop), (.33, down_), (.48, sag), (.70, fallen, 'in'), (.77, bump_, 'out'), (.85, fallen, 'in'), (1.1, fallen)])

    # Rests the shield, lays the sword on his shoulder and rolls his neck, then knocks twice on the rim and takes it up again.
    rest = p(STAND, {'hips': (0, 4, -8), 'move:hips': (.035, .02, -.035), 'spine': (0, 2, 4), 'chest': (0, 0, 8), 'head': (4, 0, -16), 'shield': held(.24, -.36, .800, (.05, .04, 1), (.2, -1, 0))})
    easy = p(rest, {'hips': (-2, 5, -12), 'move:hips': (.050, .02, -.045), 'chest': (-4, 0, 2), 'neck': (2, 8, 0), 'head': (2, 12, -34), 'clavicle.R': (0, 10, 0), 'weapon': held(-.33, -.24, 1.26, (-.03, .66, .75), (0, -.75, .66)), 'elbow.R': (-1, .2, -.8)})
    over_ = p(easy, {'neck': (6, -8, 6), 'head': (10, -12, 26), 'clavicle.L': (0, -10, 0), 'clavicle.R': (0, 0, 0), 'move:hips': (.040, .02, -.040)})
    tap = p(rest, {'hips': (6, 0, -2), 'chest': (6, 0, 16), 'head': (10, 0, 16), 'weapon': held(-.02, -.42, 1.33, (-.45, -.15, .88), (0, -1, 0)), 'elbow.R': (-1, .2, .1)}); off = p(tap, {'weapon': held(-.08, -.40, 1.45, (-.40, -.10, .9), (0, -1, 0)), 'chest': (4, 0, 14)})
    fidget = R.clip('fidget', 2.8, [(0, STAND), (.28, rest), (.58, easy), (.86, easy), (1.20, over_), (1.34, over_), (1.52, off), (1.60, tap, 'in'), (1.74, off, 'out'), (1.84, tap, 'in'), (2.05, p(tap, {'head': (-4, 0, 30)})), (2.35, p(rest, {'head': (0, 0, 10)})), (2.8, STAND)], False, breathe)

    up = p(STAND, {'hips': (-6, 0, -14), 'move:hips': (0, -.03, .015), 'spine': (-8, 0, 2), 'chest': (-14, 6, -4), 'neck': (-4, 0, 0), 'head': (-18, 0, 10), 'clavicle.R': (0, 20, 0), 'at:foot.R': (-.205, .165, .115), 'foot.R': (20, 0, -22),
                   'weapon': held(-.300, -.060, 1.92, (-.10, -.05, 1), (-1, -.25, 0)), 'elbow.R': (-1, .1, 0), 'shield': held(.42, -.22, 1.16, (.18, .08, 1), (.5, -.85, 0))})
    down = p(STAND, {'hips': (10, 0, -20), 'move:hips': (0, .01, -.13), 'spine': (6, 0, 2), 'chest': (8, 0, 2), 'head': (-10, 0, 10), 'weapon': held(-.400, -.200, 1.36, (-.18, -.10, 1), (-1, -.25, 0)), 'shield': held(.26, -.34, .96, (.05, 0, 1), (.25, -1, 0)), 'elbow.R': (-1, .4, -.5)})
    down = p(down, {'move:hips': (0, .02, -.19), 'hips': (16, 0, -20)})
    both = p(up, {'chest': (-18, -4, 6), 'head': (-22, 0, -8), 'clavicle.L': (0, -14, 0), 'shield': held(.40, -.12, 1.58, (.12, .22, 1), (.40, -.9, .25)), 'weapon': held(-.40, -.04, 1.88, (-.28, -.02, .96), (-1, -.25, -.3)), 'elbow.L': (1, .3, -.4)})
    cheer = R.clip('cheer', 2, [(0, up), (.22, p(up, {'move:hips': (0, -.03, .005)})), (.50, down), (.60, down), (.80, both, 'over'), (1.14, p(both, {'move:hips': (0, -.03, .000)})), (1.48, down), (1.60, down), (1.82, up, 'over')], True, lambda t: breathe(t, 2))
    C = {'idle': idle, 'arrive': arrive, 'brace': brace, 'strike': strike, 'cheer': cheer, 'roar': roar, 'cast': cast, 'strike2': strike2, 'flinch': flinch, 'petrify': petrify, 'wake': wake, 'die': die, 'fidget': fidget}
    return join(R, {k: (M, k in ('idle', 'cheer')) for k, M in C.items()})
