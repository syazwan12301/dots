"""The fine layer of the sculpt, and its colours: cracked hide, worn bone, soot, ash, and heat in the cracks."""
import sys, time
import numpy as np
from sculpt import *


def finish(m, seed=1, clean=None, veins=None, crackle=1.0, scale=1.0, light=1.0, warmth=1.0):
    """Refines the mesh, carves the small forms and paints. clean(p): 0–1, where the hide stays smoother (belly, inside of limbs);
    veins(p): where thin burning cracks spread by themselves (what the game's camera sees: back and shoulders); scale: size of the small forms;
    light: how pale the bone is; warmth: how hot everything burns."""
    hot, pale = m.pop('hot'), m.pop('pale'); m = refine(m); v, f = m['v'], m['f']
    S = Smoother(len(v), f); n = normals(v, f)
    v = S(v, 1)
    bone = np.clip(S(np.maximum(m['bone'], m['tooth']), 1), 0, 1); tooth = np.clip(S(m['tooth'], 1), 0, 1); inner = np.clip(S(m['inner'], 1), 0, 1)
    hide = np.clip(1 - bone - inner, 0, 1); bone_only = np.clip(bone - tooth, 0, 1)
    from scipy.spatial import cKDTree
    halo = np.zeros(len(v), 'f4')     # how close a fissure is, by its own reach
    for r in np.unique(np.round(hot[:, 3], 3)):
        q = hot[np.abs(hot[:, 3] - r) < 6e-4, :3]
        d, _ = cKDTree(q).query(v, workers=2, distance_upper_bound=float(r) * 3.5)
        halo = np.maximum(halo, np.where(np.isfinite(d), np.exp(-(np.minimum(d, 9) / r) ** 1.3), 0))
    tip = np.zeros(len(v), 'f4')
    for q in pale: tip = np.maximum(tip, 1 - np.linalg.norm(v - q[:3], axis=1) / q[3])
    vein = veins(v) if veins else np.zeros(len(v))
    bend = lambda a, b, k: ((S(v, b) - S(v, a)) * n).sum(1) * k     # > 0 in hollows
    w = v / scale; k = scale
    warp = np.stack([fbm_at(w, 9.0, seed + 50 + c, 3) for c in range(3)], 1)
    patch = fbm_at(w, 6.0, seed + 9, 3)
    smooth_skin = clean(v) if clean else np.zeros(len(v))
    tough = np.clip(.50 + 1.4 * patch + .25 * n[:, 2] + .7 * halo - .75 * smooth_skin, 0, 1).astype('f4')

    q = w + .022 * warp
    e1, r1 = cells_at(q, 15.0, seed + 1); e2, r2 = cells_at(w + .007 * warp + .003 * fbm_at(w, 60, seed + 3, 2)[:, None], 40.0, seed + 11); e3, _ = cells_at(w, 105.0, seed + 21)
    c1 = 1 - smoothstep(.0004, .0055, e1 + .0018 * fbm_at(w, 90, seed + 5, 2)); c2 = 1 - smoothstep(.0002, .0034, e2); c3 = 1 - smoothstep(0, .0016, e3)
    split = smoothstep(.18, .75, np.maximum(halo, .55 * vein) + .45 * patch) * crackle       # big cracks gather round the fissures
    fibre = 1 - np.abs(fbm_at(w * (1, 1, .45), 55, seed + 31, 3)) * 2.2
    move = hide * (-.0052 * c1 * split + tough * (-.0018 * c2 + .0013 * (r2 - .5) * (1 - c2)) - .0007 * c3 * (.4 + .6 * tough) + .0024 * (1 - tough) * fibre)
    b1, _ = cells_at(w + .012 * warp, 24.0, seed + 41); grain = fbm_at(w, 130, seed + 45, 3); pit = smoothstep(.28, .5, fbm_at(w, 70, seed + 47, 3))
    seam = (1 - smoothstep(0, .0018, b1)) * smoothstep(-.05, .25, fbm_at(w, 11, seed + 49, 2))
    move += bone_only * (-.0026 * seam + .0011 * grain - .0018 * pit) + tooth * .0004 * grain
    move += inner * .002 * fbm_at(w, 60, seed + 61, 3)
    move *= k
    v = (v + n * move[:, None]).astype('f4'); n = normals(v, f)

    fine = np.clip(bend(1, 6, 900.), -1, 1); wide = np.clip(bend(4, 40, 260.), -1, 1)
    cavity = np.clip(.55 * fine + .75 * wide, -1, 1)
    low, high = np.clip(cavity, 0, 1), np.clip(-cavity, 0, 1)
    tone = fbm_at(w, 13, seed + 71, 4); fleck = fbm_at(w, 85, seed + 73, 3)
    mix = lambda a, b, t: a + (np.asarray(b) - a) * np.clip(t, 0, 1)[:, None]

    hidec = np.tile([.027, .023, .0215], (len(v), 1))                                     # char, nearly black
    hidec = mix(hidec, [.056, .034, .025], .5 + 1.2 * tone)                                # old burnt brown
    hidec = mix(hidec, [.150, .132, .120], .85 * high + .35 * (r2 - .5) * tough)           # worn ridges
    ash = smoothstep(.45, .95, n[:, 2] + .5 * tone) * (1 - low)
    hidec = mix(hidec, [.165, .160, .157], .42 * ash * (.7 + fleck))
    hidec = mix(hidec, [.060, .011, .006], .40 * halo ** 1.5 * hide)                              # hide that has been too close to the heat
    hidec = mix(hidec, [.006, .005, .005], .85 * np.maximum(low, tough * c2 * .45))
    base = np.clip(1 - S(bone, 45), 0, 1)                                                  # bone where it leaves the hide
    bonec = np.tile([.165, .130, .090], (len(v), 1))
    bonec = mix(bonec, [.25, .205, .150], high * .9 + .3 * fleck)
    bonec = mix(bonec, [.50, .43, .32], .9 * smoothstep(.0, .85, tip + .15 * tone))
    bonec = mix(bonec, [.085, .058, .038], (.45 + 1.2 * tone) * (1 - tip))
    bonec = mix(bonec, [.026, .019, .015], np.maximum(.95 * smoothstep(.18, .62, base), np.maximum(low * .95, np.maximum(seam * .8, pit * .5))))
    bonec = np.clip(bonec * (1 + (light - 1) * (1 - .8 * smoothstep(.18, .62, base))[:, None]), 0, .55)
    toothc = mix(np.tile([.40, .325, .215], (len(v), 1)), [.16, .085, .045], .9 * smoothstep(.2, .7, base) + .5 * low)
    col = hidec * hide[:, None] + bonec * bone_only[:, None] + toothc * tooth[:, None] + np.array([.030, .010, .007]) * inner[:, None]
    # heat: the fissures' own depth, then the finest cracks near them
    h = np.maximum(m['heat'], 0); h = S(h, 2) * np.where(inner > .2, 1.1, .75)
    thin = 1 - smoothstep(.0002, .0036, e1 + .0018 * fbm_at(w, 90, seed + 5, 2))
    crust = np.clip(.24 + .84 * np.maximum(c2, c1), 0, 1); h = np.where(inner > .2, h * np.maximum(crust, smoothstep(.80, 1.02, h + .22 * fbm_at(w, 30, seed + 83, 3))), h)      # inside, too, only cracks burn; the deepest places burn whole
    ember = thin * np.maximum(smoothstep(.40, .90, halo + .25 * patch) * .70, vein * smoothstep(.02, .32, patch + .25 * halo) * .60) + c2 * tough * smoothstep(.62, 1.0, halo) * .35
    h = np.clip(np.maximum(h, hide * ember) * (1 + .8 * fbm_at(w, 38, seed + 81, 3)), 0, 1)
    h = np.maximum(h, .05 * halo ** 2 * hide)
    h *= warmth
    rough = .74 * hide - .20 * hide * high + .10 * hide * ash + bone_only * (.52 + .16 * tone + .2 * low) + tooth * .30 + inner * .9
    occ = np.clip((1 - .5 * low) * (.15 + .85 * np.clip(S(m['open'], 2), 0, 1)), 0, 1)
    return {'v': v, 'f': f, 'color': np.clip(col, 0, 1).astype('f4'), 'orm': np.stack([occ, np.clip(rough, .2, 1), np.zeros(len(v))], 1).astype('f4'), 'heat': h.astype('f4')}


def main(build, **a):
    """<out.npz> [voxel] [--raw]"""
    t = time.time(); vox = float(sys.argv[2]) if len(sys.argv) > 2 else .004
    m = build(vox); low = m.pop('low'); np.savez(sys.argv[1].replace('.npz', '-low.npz'), **low)
    if '--raw' not in sys.argv: m = finish(m, **a)
    np.savez(sys.argv[1], **m); print(len(m['v']), 'vertices', m['v'].min(0).round(3), m['v'].max(0).round(3), round(time.time() - t), 's')
