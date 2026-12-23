"""Metal, mail, leather, wool and wood: fine relief and colour, worked out for every texel."""
import json, os, urllib.request
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates
from kit import CACHE, V, mix, smooth, bump, fbm, cells, scratches, unit

SOURCES = os.path.join(CACHE, 'polyhaven')  # CC0; fetched once, listed in docs/CREDITS.md
_pictures = {}

def fetch(name):
    """Downloads one 1k picture from Poly Haven, unless it is here already. `name` is <asset>_<map>."""
    path = f'{SOURCES}/{name}.jpg'
    if os.path.exists(path): return
    asset, kind = name.rsplit('_', 1); get = lambda url: urllib.request.urlopen(urllib.request.Request(url, headers={'User-Agent': 'texture-fetch/1.0'}), timeout=60).read()
    data = get(json.loads(get(f'https://api.polyhaven.com/files/{asset}'))[kind]['1k']['jpg']['url']); os.makedirs(SOURCES, exist_ok=True)
    with open(path, 'wb') as f: f.write(data)

def picture(name, a, b, size, channel=None):
    """A tiling photograph sampled over metres, scaled so its mean is 1."""
    if name not in _pictures:
        fetch(name)
        im = np.asarray(Image.open(f'{SOURCES}/{name}.jpg').convert('RGB'), float) / 255
        im = im ** 2.2 if 'Diffuse' in name or 'coll' in name else im
        _pictures[name] = im / im.mean((0, 1))
    im = _pictures[name]; h, w = im.shape[:2]; c = np.stack([b / size * h, a / size * w])
    if channel is not None: return map_coordinates(im[..., channel], c, order=1, mode='grid-wrap')
    return np.stack([map_coordinates(im[..., k], c, order=1, mode='grid-wrap') for k in range(3)], -1)

def rings(a, b, pitch=.0165):
    """Riveted mail: overlapping rings, each row leaning the other way. Height 0 to 1."""
    x, y = a / pitch, b / (pitch * .62); best = np.zeros(a.shape)
    jy = np.floor(y)
    for dj in (-1, 0, 1, 2):
        j = jy + dj; off = (j % 2) * .5; ix = np.floor(x - off)
        for di in (0, 1):
            cx = ix + di + off; dx, dy = x - cx, (y - j) * .62; lean = np.where(j % 2 > 0, 1, -1)
            r = np.hypot(dx, dy); wire = np.clip(1 - ((r - .46) / .17) ** 2, 0, 1) ** .5
            best = np.maximum(best, wire * (.68 + .5 * lean * dy + .25 * dx * lean))
    return np.clip(best, 0, 1)

def relief(p, m):
    """Height in metres that belongs to the material itself."""
    P, a, b, s = m['base'], m['a'], m['b'], p.seed
    if p.mat == 'steel':
        k = p.look.get('wear', 1)
        big = (fbm(P + s, 17, 2, s) - .5) * .0032 * k; ham = (fbm(P, 75, 2, s + 1) - .5) * .0009
        f1, _ = cells(P + s, 11, s + 2); dent = -np.clip(.30 - f1, 0, 1) ** 1.5 * .013 * k
        m['cut'] = scratches(a, b, s, int(p.Lu * p.Lv * 700 * k) + 2)
        return big + ham + dent - m['cut'] * .0005
    if p.mat == 'mail':
        m['ring'] = rings(a, b, p.look.get('pitch', .0165)); return m['ring'] * .0042 + (fbm(P, 14, 3, s) - .5) * .004
    if p.mat == 'leather':
        g = picture('brown_leather_Displacement', a, b, .22, 0); m['grain'] = g
        return (g - 1) * .0011 + (fbm(P, 30, 3, s) - .5) * .0016
    if p.mat == 'wool':
        g = picture('rough_linen_Displacement', a, b, .16, 0); m['grain'] = g
        return (g - 1) * .0012 + (fbm(P, 26, 4, s) - .5) * .0022
    if p.mat == 'wood':
        g = picture('dark_wood_Displacement', b, a, .55, 0); m['grain'] = g
        return (g - 1) * .002
    return 0

STEEL, BRONZE = V(.53, .545, .57), V(.300, .185, .090)
RUST, SOOT, MUD = V(.115, .047, .019), V(.022, .021, .021), V(.036, .029, .023)

def metal(tone, P, m, up, curv, ao, s, k, dirt=0.0):
    """Old steel: polished where hands and blows rub it, black and brown where water sits."""
    n1, n2, n3 = fbm(P + s, 9, 4, s + 20), fbm(P, 38, 4, s + 21), fbm(P, 140, 2, s + 22)
    streak = fbm(P * V(1, 1, .16) + s, 55, 3, s + 23)  # rain draws dirt down the plates
    grime = smooth(.48, .92, np.minimum(1 - ao, .55) * 1.1 + (n1 - .5) * .8 + (streak - .5) * .7 + np.clip(-curv, 0, 1) * 1.1 - .12 * np.clip(up, 0, 1) + dirt)
    edge = smooth(.16, .70, np.clip(curv, 0, 2) + (n2 - .5) * .5)
    c = tone * (.94 + .45 * (n1 - .5) + .40 * (n2 - .5) + .25 * (streak - .5))[..., None]
    c = mix(c, np.minimum(tone * 1.5, .86), (edge * .85)[..., None]); c = mix(c, SOOT * 2.0, (grime * .82)[..., None])
    rough = .47 + .22 * (n2 - .5) + .14 * (n1 - .5) + .08 * (n3 - .5); rough = mix(rough, .37, edge * .7); rough = mix(rough, .80, grime)
    metalness = 1 - .45 * grime
    rust = smooth(.61, .75, n2 * .5 + n1 * .3 + streak * .2 + grime * .18 - edge * .3) * k
    c = mix(c, RUST * (.6 + 1.0 * n3)[..., None], (rust * .72)[..., None]); rough = mix(rough, .9, rust); metalness = metalness * (1 - .85 * rust)
    if 'cut' in m: c = mix(c, np.minimum(tone * 1.4, .85), (m['cut'] * .6)[..., None]); rough = mix(rough, .4, m['cut'] * .6)
    return c, rough, metalness

def paint(p, P, N, curv, ao, m):
    """Colour (linear), roughness and metalness of every texel of a part."""
    s, up = p.seed, N[..., 2]; n = fbm(P + s, 12, 4, s + 40); f = fbm(P, 60, 3, s + 41); shape = P.shape[:2]
    # Plate is brightest at the head and shoulders, where the camera looks, and dulls towards the ground.
    low = .24 * smooth(1.25, .45, P[..., 2]) * (p.skin != 'weapon')
    if p.mat == 'steel':
        c, r, k = metal(V(*p.look.get('tone', STEEL)), P, m, up, curv, ao, s, p.look.get('rust', .7), low + p.look.get('dirt', 0))
    elif p.mat == 'mail':
        g = m['ring']; c, r, k = metal(STEEL * .74, P, {}, up, curv * .3, np.clip(ao * (.35 + .75 * g), 0, 1), s, .8)
        c = c * (.12 + .95 * smooth(.15, .85, g))[..., None]; r = mix(.85, .54, g); k = k * smooth(.1, .4, g)
    elif p.mat == 'leather':
        t = V(*p.look.get('tone', (.082, .046, .026)))
        c = t * mix(1, picture('brown_leather_Diffuse', m['a'], m['b'], .22), .7) * (.6 + .8 * n)[..., None]
        c = mix(c, t * 2.6, (smooth(.2, .9, curv + (f - .5)) * .5)[..., None]); r = .62 + .3 * (f - .5) - .12 * smooth(.2, .8, curv); k = np.zeros(shape)
    elif p.mat == 'wool':
        t = V(*p.look.get('tone', (.021, .024, .031)))
        c = t * mix(1, picture('rough_linen_Diffuse', m['a'], m['b'], .16), .6) * (.55 + .9 * n)[..., None]
        fade = smooth(.0, .9, curv * .8 + (n - .45)); c = mix(c, t * 2.3 + V(.010, .009, .007), (fade * .55)[..., None])
        r = .90 + .1 * (f - .5); k = np.zeros(shape)
        if 'fade' in m: c = mix(c, t * 3.2 + V(.050, .045, .038), (np.clip(m['fade'], 0, 1) * (.55 + .5 * n))[..., None])  # sun and dust on the crests of folds and the frayed hem
    elif p.mat == 'wood':
        t = V(*p.look.get('tone', (.075, .050, .031)))
        c = t * mix(1, picture('dark_wood_Diffuse', m['b'], m['a'], .55), .9) * (.7 + .6 * n)[..., None]
        c = mix(c, t * 2.2, (smooth(.25, .9, curv + (f - .5) * .6) * .5)[..., None]); r = .72 + .3 * (f - .5); k = np.zeros(shape)
    def lay(mask, cc, rr, kk):
        nonlocal c, r, k
        q = np.clip(mask, 0, 1); c = mix(c, cc, q[..., None]); r = mix(r, rr, q); k = mix(k, kk, q)
    if 'face' in m:  # painted linen over a shield's planks, flaking off
        chip = smooth(.60, .68, f * .45 + n * .35 + np.clip(curv, 0, 1) * .35 + m.get('worn', 0)); t = V(*p.look.get('paint', (.020, .024, .032)))
        cc = t * (.65 + .8 * n)[..., None] * mix(1, picture('rough_linen_Diffuse', m['a'], m['b'], .2), .5)
        lay(m['face'] * (1 - chip), cc, .74 + .2 * (f - .5), 0)
    if 'cloth' in m: lay(m['cloth'], V(.02, .022, .028) * (.6 + .8 * n)[..., None], .9, 0)
    if 'hide' in m: lay(m['hide'], V(.066, .037, .021) * (.55 + .9 * n)[..., None], .62 + .25 * (f - .5), 0)
    if 'steel' in m: lay(m['steel'], *metal(STEEL, P, m, up, curv, ao, s, .5))
    if 'pale' in m: lay(m['pale'], *metal(V(.70, .68, .62), P, m, up, curv, np.clip(ao + .2, 0, 1), s, .1))
    if 'bronze' in m: lay(m['bronze'] * (1 - .85 * smooth(.50, .62, f * .5 + n * .5 + .10 * np.clip(curv, 0, 1))), *metal(BRONZE, P, m, up, curv, ao, s, 0))
    if 'sign' in m: lay(m['sign'] * smooth(.66, .52, f * .55 + n * .45), V(.40, .37, .31) * (.7 + .6 * f)[..., None], .88, 0)
    if 'dark' in m: lay(m['dark'], V(.0025, .0025, .003), .95, 0)
    if p.mat == 'steel' and p.skin != 'weapon': c = c * mix(.62, 1, smooth(.35, 1.25, P[..., 2]))[..., None]
    # Creases hold dirt; the road climbs up from the feet.
    c = c * mix(1, .55, smooth(.1, 1, -curv))[..., None]
    mud = smooth(.44, .02, P[..., 2] + (n - .5) * .34 + (f - .5) * .12) * p.look.get('mud', 1) + .22 * smooth(.62, .8, n) * smooth(.7, .2, P[..., 2])
    c = mix(c, MUD * (.55 + .9 * f)[..., None], (np.clip(mud, 0, 1) * .85)[..., None]); r = mix(r, .88, np.clip(mud, 0, 1)); k = k * (1 - .9 * np.clip(mud, 0, 1))
    return np.clip(c, 0, 1), np.clip(r, .12, 1), np.clip(k, 0, 1)
