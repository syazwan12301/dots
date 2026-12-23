"""Turns a list of parts into a textured game mesh, and renders previews of it."""
import os, sys
import numpy as np
import bpy
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom
from kit import V, unit, normals, layout, assemble, raster, bleed
import paint

def mesh(name, verts, faces, uv=None, smooth=True):
    me = bpy.data.meshes.new(name); faces = np.asarray(faces, np.int32); k = faces.shape[1]
    me.vertices.add(len(verts)); me.vertices.foreach_set('co', np.asarray(verts, 'f').ravel())
    me.loops.add(faces.size); me.loops.foreach_set('vertex_index', faces.ravel())
    me.polygons.add(len(faces)); me.polygons.foreach_set('loop_start', np.arange(0, faces.size, k, dtype=np.int32))
    me.update(calc_edges=True)
    if smooth: me.shade_smooth()
    if uv is not None: me.uv_layers.new(name='UVMap').uv.foreach_set('vector', np.asarray(uv, 'f').ravel())
    ob = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(ob); return ob

def cycles(samples, threads=2):
    s = bpy.context.scene; s.render.engine = 'CYCLES'; s.cycles.device = 'CPU'; s.cycles.samples = samples
    s.render.threads_mode = 'FIXED'; s.render.threads = threads; s.cycles.use_denoising = True
    s.cycles.use_adaptive_sampling = True; s.cycles.max_bounces = 4; return s

def fresh():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def turn(img, p): return img.swapaxes(0, 1) if p.box[4] else img

def occlusion(parts, surf, side, reach=.08, samples=24, step=2):
    """Occlusion at rest, one value per texel (rows run up). It reaches only 8 cm, and loose cloth is lit apart from the
    armour: what touches at rest moves away in a pose, and must not leave its shadow behind."""
    fresh(); s = cycles(samples); s.world = bpy.data.worlds.new('w'); s.world.light_settings.distance = reach
    Vs, Fs, U, Vm, Fm = [], [], [], [], []; n = nm = 0
    for p, P in zip(parts, surf):
        x, y, w, h, t = p.box; st = step; h0, w0 = P.shape[:2]
        r, c = np.unique(np.r_[0:h0:st, h0 - 1]), np.unique(np.r_[0:w0:st, w0 - 1]); G = P[r][:, c]
        i = np.arange(len(r) * len(c)).reshape(len(r), len(c)); q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
        if p.flip: q = q[:, ::-1]
        su, sv = np.meshgrid((c + .5) / w0, (r + .5) / h0)
        uv = np.stack([x + sv * h, y + su * w] if t else [x + su * w, y + sv * h], -1).reshape(-1, 2) / side
        g = G.reshape(-1, 3) + V(4 * p.look.get('apart', 0), 0, 0); Vs.append(g); Fs.append(q + n); U.append(uv[q]); n += len(g)
        if p.mirror: Vm.append(g * V(-1, 1, 1)); Fm.append(q[:, ::-1] + nm); nm += len(g)
    ob = mesh('high', np.concatenate(Vs), np.concatenate(Fs), np.concatenate(U))
    if Vm: mesh('other', np.concatenate(Vm), np.concatenate(Fm))
    mesh('floor', [(-2, -2, -.01), (2, -2, -.01), (2, 2, -.01), (-2, 2, -.01)], [(0, 1, 2, 3)])
    im = bpy.data.images.new('ao', side, side, float_buffer=True); im.colorspace_settings.name = 'Non-Color'
    mat = bpy.data.materials.new('m'); mat.use_nodes = True; node = mat.node_tree.nodes.new('ShaderNodeTexImage'); node.image = im
    mat.node_tree.nodes.active = node; ob.data.materials.append(mat)
    bpy.context.view_layer.objects.active = ob; ob.select_set(True)
    s.render.bake.margin = 4; bpy.ops.object.bake(type='AO')
    a = np.empty(side * side * 4, 'f'); im.pixels.foreach_get(a); return a.reshape(side, side, 4)[..., 0].astype(float)

def srgb(x): return np.where(x <= .0031308, x * 12.92, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055)

def bake(name, parts, out, side=1024, over=2, emissive=None, samples=24):
    """Writes <name>_color, _normal and _orm, and returns the welded game mesh."""
    k = layout(parts, side); print(f'{name}: {k:.0f} texels per metre')
    fine = []
    for p in parts:
        x, y, w, h, t = p.box; m = {}
        # The material's own relief is added inside the part's detail, so masks exist before painting.
        P, H, m = p.fine(w * over, h * over); H2 = paint.relief(p, m)
        N0 = m['N0']; P = P + N0 * (H2 * (m['past'] <= 0) if np.ndim(H2) else 0)[..., None] if np.ndim(H2) else P
        fine.append((P, m))
    ao = occlusion(parts, [f[0] for f in fine], side, samples=samples, step=over)
    verts, tris, uv, weights, own, tag = assemble(parts, side); print(f'{name}: {len(tris)} triangles')
    # Tangents come from Blender, the same ones the exporter writes.
    fresh(); ob, back = weld(name, verts, tris, uv, weights); me = ob.data; me.calc_tangents(uvmap='UVMap')
    L = len(me.loops); T, N, S = np.empty(L * 3, 'f'), np.empty(L * 3, 'f'), np.empty(L, 'f')
    me.loops.foreach_get('tangent', T); me.loops.foreach_get('normal', N); me.loops.foreach_get('bitangent_sign', S)
    U = np.empty(L * 2, 'f'); me.uv_layers[0].uv.foreach_get('vector', U)
    data = np.concatenate([N.reshape(-1, 3), T.reshape(-1, 3), S[:, None]], 1).reshape(-1, 3, 7).astype(float)
    mine = own[back]; low, hit = raster(U.reshape(-1, 3, 2)[mine].astype(float), data[mine], side)
    C, O, NM = np.zeros((side, side, 3)), np.zeros((side, side, 3)), np.zeros((side, side, 3)); NM[..., 2] = 1; done = np.zeros((side, side), bool)
    down = lambda a: a.reshape(a.shape[0] // over, over, a.shape[1] // over, over, -1).mean((1, 3))
    for p, (P, m) in zip(parts, fine):
        x, y, w, h, t = p.box; sl = np.s_[y:y + (w if t else h), x:x + (h if t else w)]
        Np = normals(P, p.flip); a = turn(ao[sl], p); a = zoom(a, over, order=1, grid_mode=True, mode='nearest')
        a = np.clip(gaussian_filter(a, over * .7), 0, 1); d = p.width / P.shape[1]
        curv = 0
        for r, g in ((1.0, .5), (3.0, .5)):
            Nb = np.stack([gaussian_filter(Np[..., i], r * over) for i in range(3)], -1); Pb = np.stack([gaussian_filter(P[..., i], r * over) for i in range(3)], -1)
            cu = 0
            for ax in (0, 1):
                dP, dN = np.gradient(Pb, axis=ax), np.gradient(Nb, axis=ax); cu = cu + (dN * dP).sum(-1) / np.maximum((dP * dP).sum(-1), 1e-10)
            curv = curv + g * np.clip(cu * .010 * r ** .5, -1.5, 1.5)
        c, rough, metalness = paint.paint(p, P, Np, curv, a, m)
        n = unit(down(Np)); l = low[sl] if not t else low[sl].swapaxes(0, 1)
        ln, lt, ls = unit(l[..., :3]), l[..., 3:6], np.where(l[..., 6] < 0, -1, 1); lt = unit(lt - ln * (lt * ln).sum(-1, keepdims=True)); lb = np.cross(ln, lt) * ls[..., None]
        nt = np.stack([(n * lt).sum(-1), (n * lb).sum(-1), (n * ln).sum(-1)], -1); nt[..., 2] = np.maximum(nt[..., 2], .08); nt = unit(nt)
        nt[(l[..., :3] ** 2).sum(-1) < .1] = (0, 0, 1)
        C[sl] = turn(down(c), p); NM[sl] = turn(nt, p); O[sl] = turn(np.concatenate([down(a), down(rough), down(metalness)], -1), p); done[sl] = True
    # Wool and mail let a little light through at the very edge of a cavity; keep some floor under the occlusion.
    O[..., 0] = np.clip(O[..., 0] * .92 + .08, 0, 1)
    os.makedirs(out, exist_ok=True)
    def save(a, suffix): Image.fromarray((np.clip(bleed(a, done), 0, 1) * 255 + .5).astype(np.uint8)[::-1]).save(f'{out}/{name}_{suffix}.png')
    alpha = np.zeros((side, side, 1)) if emissive is None else emissive
    save(np.concatenate([srgb(C), alpha], -1), 'color'); save(NM * .5 + .5, 'normal'); save(O, 'orm')
    return ob

def weld(name, verts, tris, uv, weights):
    """Joins vertices that share a place and a set of weights, so shading runs across texture seams."""
    bones = sorted({b for _, _, w in weights for b in w}); W = np.zeros((len(verts), len(bones)))
    for i, n, w in weights:
        for b, x in w.items(): W[i:i + n, bones.index(b)] = x
    ids = np.concatenate([np.full(n, k) for k, (_, n, _) in enumerate(weights)])
    key = np.concatenate([np.round(verts * 5000).astype(np.int64), ids[:, None]], 1)
    _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); t = inv[tris]
    good = (t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2]); keep = np.nonzero(good)[0]
    ob = mesh(name, verts[first], t[good], uv[good]); W = W[first]
    # Four bones at most, summing to one.
    order = np.argsort(-W, 1)[:, 4:]; np.put_along_axis(W, order, 0, 1); W /= W.sum(1, keepdims=True)
    for j, b in enumerate(bones):
        g = ob.vertex_groups.new(name=b); w = W[:, j]
        for i in np.nonzero(w > 1e-3)[0]: g.add([int(i)], float(w[i]), 'REPLACE')
    ob['bones'] = bones; ob.data.attributes.new('part', 'INT', 'FACE'); return ob, keep

# ---------------------------------------------------------------- previews

def material(name, folder):
    m = bpy.data.materials.new(name); m.use_nodes = True; t = m.node_tree; b = t.nodes['Principled BSDF']
    def img(s, data):
        n = t.nodes.new('ShaderNodeTexImage'); n.image = bpy.data.images.load(f'{folder}/{name}_{s}.png'); n.image.alpha_mode = 'CHANNEL_PACKED'
        if data: n.image.colorspace_settings.name = 'Non-Color'
        return n
    c, o, n = img('color', False), img('orm', True), img('normal', True); sep = t.nodes.new('ShaderNodeSeparateColor'); nm = t.nodes.new('ShaderNodeNormalMap')
    t.links.new(c.outputs[0], b.inputs['Base Color']); t.links.new(o.outputs[0], sep.inputs[0]); t.links.new(sep.outputs[1], b.inputs['Roughness'])
    t.links.new(sep.outputs[2], b.inputs['Metallic']); t.links.new(n.outputs[0], nm.inputs['Color']); t.links.new(nm.outputs[0], b.inputs['Normal'])
    m.use_backface_culling = True; return m

def stage(sun=3.2):
    """Low sun under cloud and a cold sky, close to the game's light."""
    from mathutils import Vector
    s = cycles(24); s.view_settings.view_transform = 'AgX'; s.view_settings.look = 'AgX - Medium High Contrast'
    w = bpy.data.worlds.new('sky'); s.world = w; w.use_nodes = True; t = w.node_tree
    e = t.nodes.new('ShaderNodeTexEnvironment'); e.image = bpy.data.images.load(f'{paint.SOURCES}/overcast_soil_puresky.hdr'); t.links.new(e.outputs[0], t.nodes['Background'].inputs[0]); t.nodes['Background'].inputs[1].default_value = .75
    l = bpy.data.lights.new('sun', 'SUN'); l.energy = sun; l.angle = .03; l.color = (1, .82, .62); o = bpy.data.objects.new('sun', l); bpy.context.collection.objects.link(o)
    o.rotation_euler = Vector((-.62, .35, -.62)).to_track_quat('-Z', 'Y').to_euler()
    f = mesh('ground', [(-9, -9, 0), (9, -9, 0), (9, 9, 0), (-9, 9, 0)], [(0, 1, 2, 3)]); m = bpy.data.materials.new('ground'); m.use_nodes = True
    m.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (.045, .043, .042, 1); m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = .8; f.data.materials.append(m)

def shoot(path, azimuth, tilt, dist, look=(0, 0, .88), lens=70, size=(420, 560), samples=24):
    """tilt: degrees from vertical (90 = level). azimuth 0 = in front."""
    from mathutils import Vector
    s = cycles(samples); c = bpy.data.cameras.new('c'); c.lens = lens; o = bpy.data.objects.new('c', c); bpy.context.collection.objects.link(o)
    a, t = np.radians(azimuth), np.radians(tilt); d = Vector((np.sin(a) * np.sin(t), -np.cos(a) * np.sin(t), np.cos(t)))
    o.location = Vector(look) + d * dist; o.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler(); s.camera = o
    s.render.resolution_x, s.render.resolution_y = size; s.render.filepath = path; s.render.image_settings.file_format = 'PNG'; bpy.ops.render.render(write_still=True)
    return Image.open(path).convert('RGB')

def sheet(path, shots):
    """Renders several views side by side."""
    ims = [shoot(path + '.tmp.png', **k) for k in shots]; H = max(i.height for i in ims); r = Image.new('RGB', (sum(i.width for i in ims), H), (20, 21, 24)); x = 0
    for i in ims: r.paste(i, (x, 0)); x += i.width
    r.save(path); os.remove(path + '.tmp.png')
