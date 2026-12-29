"""Builds every person: sculpt -> hide covered skin -> decimate -> unwrap -> bake -> skin -> animate -> .glb
usage: build.py [look ...] [--anim-only]      output: game/assets/characters"""
import os, sys, time, pickle
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import bpy
from sdf import *
import looks as K, rig, glb, clips
from anatomy import NAMES, HEAD_C

OUT = os.path.join(HERE, '../../game/assets/characters'); CACHE = '/home/claude/run/chr_cache'
os.makedirs(OUT, exist_ok=True); os.makedirs(CACHE, exist_ok=True)


def activate(o):
    for x in bpy.context.view_layer.objects: x.select_set(False)
    o.select_set(True); bpy.context.view_layer.objects.active = o


def low(part, v, quads, target, dens):
    """Quadric collapse to `target` triangles; dens 0..1 keeps more detail."""
    me = bpy.data.meshes.new(part.name); me.from_pydata(v.tolist(), [], quads.tolist())
    o = bpy.data.objects.new(part.name, me); bpy.context.scene.collection.objects.link(o); activate(o)
    tris = len(quads) * 2
    if dens is not None:
        g = o.vertex_groups.new(name='d')
        lv = np.round((1 - dens) * 10).astype(int)
        for k in np.unique(lv): g.add(np.where(lv == k)[0].tolist(), float(k) / 10, 'REPLACE')
    ratio = target / tris
    for step in range(6):      # the collapse overshoots a little, so home in
        m = o.modifiers.new('d', 'DECIMATE'); m.ratio = min(1, ratio); m.use_collapse_triangulate = True
        if part.sym: m.use_symmetry = True; m.symmetry_axis = 'X'
        if dens is not None: m.vertex_group = 'd'; m.vertex_group_factor = 1.0
        e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()); em = e.to_mesh()
        n = sum(len(p.vertices) - 2 for p in em.polygons)
        if abs(n - target) <= max(6, target * .03) or step == 5:
            break
        e.to_mesh_clear(); o.modifiers.clear(); ratio *= (target / max(n, 1)) ** .9
    nm = bpy.data.meshes.new_from_object(e); o.modifiers.clear(); o.data = nm; o.vertex_groups.clear()
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.mesh.quads_convert_to_tris(); bpy.ops.mesh.delete_loose(); bpy.ops.object.mode_set(mode='OBJECT')
    return o


def unwrap(o, part):
    me = o.data
    if not me.uv_layers: me.uv_layers.new(name='uv')
    if part.name == 'head':
        co = np.empty(len(me.vertices) * 3, F); me.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
        L = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', L)
        a = np.arctan2(co[:, 0], co[:, 1] + .03)[L].reshape(-1, 3)
        a = np.where((a.max(1) - a.min(1) > np.pi)[:, None] & (a < 0), a + 2 * np.pi, a)
        uv = np.stack([a.ravel() * .085, co[L][:, 2] * 1.0 + .25 * np.maximum(0, .02 - np.abs(co[L][:, 2] - 1.55))], 1)
        me.uv_layers[0].data.foreach_set('uv', uv.astype(F).ravel())
        return
    activate(o); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=np.radians(72), island_margin=0.0, area_weight=.2, scale_to_bounds=False)
    bpy.ops.object.mode_set(mode='OBJECT')


def arrays(o):
    me = o.data
    co = np.empty(len(me.vertices) * 3, F); me.vertices.foreach_get('co', co); co = co.reshape(-1, 3)
    L = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', L)
    uv = np.empty(len(me.loops) * 2, F); me.uv_layers[0].data.foreach_get('uv', uv)
    return co, L.reshape(-1, 3), uv.reshape(-1, 3, 2)


def set_uv(o, uv): o.data.uv_layers[0].data.foreach_set('uv', uv.astype(F).ravel())


def pack(objs, parts, margin):
    """Give each part its texel density, then pack all islands in one square."""
    for o, p in zip(objs, parts):
        co, t, uv = arrays(o)
        a3 = np.linalg.norm(np.cross(co[t[:, 1]] - co[t[:, 0]], co[t[:, 2]] - co[t[:, 0]]), axis=1).sum()
        e1, e2 = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
        a2 = np.abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]).sum()
        set_uv(o, uv * np.sqrt(a3 / a2) * p.uv * .5)
    for x in bpy.context.view_layer.objects: x.select_set(False)
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.select_all(action='SELECT')
    bpy.ops.uv.pack_islands(rotate=True, rotate_method='ANY', scale=True, margin_method='FRACTION', margin=margin, shape_method='CONCAVE')
    bpy.ops.object.mode_set(mode='OBJECT')


def raster(uv, size):
    """uv (T,3,2) -> per texel triangle id and barycentrics."""
    tid = -np.ones((size, size), np.int32); bc = np.zeros((size, size, 3), F)
    P = uv * size - .5
    for k in range(len(P)):
        a, b, c = P[k]
        x0, y0 = np.maximum(np.floor(P[k].min(0)).astype(int), 0); x1, y1 = np.minimum(np.ceil(P[k].max(0)).astype(int) + 1, size)
        if x1 <= x0 or y1 <= y0: continue
        X, Y = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1))
        d = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if abs(d) < 1e-9: continue
        w1 = ((X - a[0]) * (c[1] - a[1]) - (Y - a[1]) * (c[0] - a[0])) / d
        w2 = ((b[0] - a[0]) * (Y - a[1]) - (b[1] - a[1]) * (X - a[0])) / d
        w0 = 1 - w1 - w2
        m = (w0 >= -.02) & (w1 >= -.02) & (w2 >= -.02)
        s = tid[y0:y1, x0:x1]; m &= s < 0
        s[m] = k; bc[y0:y1, x0:x1][m] = np.stack([w0, w1, w2], -1)[m]
    return tid, bc


def dilate(im, mask, n):
    for _ in range(n):
        acc = np.zeros_like(im); cnt = np.zeros(mask.shape, F)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            m = np.roll(mask, (dy, dx), (0, 1)); acc += np.roll(im, (dy, dx), (0, 1)) * m[..., None]; cnt += m
        new = ~mask & (cnt > 0); im[new] = acc[new] / cnt[new][:, None]; mask = mask | new
    return im, mask


class Occlusion:
    """Distance to the whole figure on a coarse grid, sampled along normals."""
    def __init__(s, parts, h=.010):
        s.lo = V(-.80, -.36, -.06); s.h = h
        n = np.ceil((V(.80, .30, 1.80) - s.lo) / h).astype(int); s.n = n
        g = np.stack(np.meshgrid(*[np.arange(k) for k in n], indexing='ij'), -1).reshape(-1, 3)
        p = (s.lo + g * h).astype(F); d = np.full(len(p), .3, F)
        for q in parts:
            m = ((p > V(*q.lo) - .10) & (p < V(*q.hi) + .10)).all(1)
            d[m] = np.minimum(d[m], q.f(p[m]))
        d = np.minimum(d, p[:, 2] + .02)       # the ground
        s.g = d.reshape(n)

    def d(s, p):
        q = np.clip((p - s.lo) / s.h, 0, s.n - 1.001); i = q.astype(int); f = q - i; o = 0
        for a in (0, 1):
            for b in (0, 1):
                for c in (0, 1):
                    o = o + s.g[i[:, 0] + a, i[:, 1] + b, i[:, 2] + c] * (f[:, 0] if a else 1 - f[:, 0]) * (f[:, 1] if b else 1 - f[:, 1]) * (f[:, 2] if c else 1 - f[:, 2])
        return o

    def __call__(s, p, n):
        o = 0
        for h, w in ((.012, .9), (.03, .7), (.07, .55), (.13, .35)):
            o = o + w * np.clip((h - s.d(p + n * h)) / h, 0, 1)
        return np.clip(1 - o * .62, .12, 1).astype(F)


def bake(b, objs, parts, size, occ, skinned=True):
    A1 = np.zeros((size, size, 4), F); A2 = np.zeros((size, size, 4), F); A2[..., :2] = .5; mask = np.zeros((size, size), bool)
    A1[..., :3] = .5; A1[..., 3] = 1
    M = {k: [] for k in ('v', 'n', 't', 'uv', 'c', 'j', 'w', 'i')}; off = 0; stat = {}
    for o, part in zip(objs, parts):
        co, tri, uv = arrays(o)
        for _ in range(2):                                   # sit the vertices on the sculpt
            g0 = gradient(part.f, co, .002); co = co - g0 * np.clip(part.f(co), -.004, .004)[:, None] * .8
        n = gradient(part.f, co, .0045 if part.h > .0025 else .003)
        # facing safety: agree with the faces around each vertex
        fn = np.cross(co[tri[:, 1]] - co[tri[:, 0]], co[tri[:, 2]] - co[tri[:, 0]]); vn = np.zeros_like(co)
        for k in range(3): np.add.at(vn, tri[:, k], fn)
        vn /= np.maximum(length(vn), 1e-12)[:, None]
        bad = np.einsum('ij,ij->i', n, vn) < .45; n[bad] = vn[bad]
        key = np.concatenate([tri.reshape(-1, 1).astype(np.float64), np.round(uv.reshape(-1, 2) * 16384)], 1)
        _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.ravel()
        src = tri.ravel()[first]; vv, nn, uu = co[src], n[src], uv.reshape(-1, 2)[first]; T3 = inv.reshape(-1, 3)
        # tangents, V measured upwards in Blender uv
        e1, e2 = vv[T3[:, 1]] - vv[T3[:, 0]], vv[T3[:, 2]] - vv[T3[:, 0]]; d1, d2 = uu[T3[:, 1]] - uu[T3[:, 0]], uu[T3[:, 2]] - uu[T3[:, 0]]
        det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]; det = np.where(np.abs(det) < 1e-12, 1e-12, det)
        tg = (e1 * d2[:, 1:2] - e2 * d1[:, 1:2]) * np.sign(det)[:, None]; bt = (e2 * d1[:, :1] - e1 * d2[:, :1]) * np.sign(det)[:, None]
        ta = np.zeros_like(vv); ba = np.zeros_like(vv)
        for k in range(3): np.add.at(ta, T3[:, k], tg); np.add.at(ba, T3[:, k], bt)
        ta -= nn * np.einsum('ij,ij->i', ta, nn)[:, None]; l = length(ta)
        ta = np.where(l[:, None] > 1e-12, ta / np.maximum(l, 1e-12)[:, None], np.cross(nn, V(.3, .8, .5)))
        ta /= np.maximum(length(ta), 1e-9)[:, None]
        w = np.where(np.einsum('ij,ij->i', np.cross(nn, ta), ba) < 0, -1., 1.).astype(F)
        # texels
        tid, bc = raster(uv, size); Y, X = np.where(tid >= 0); k = tid[Y, X]; bb = bc[Y, X]
        mix = lambda a: np.einsum('ij,ijk->ik', bb, a[T3[k]])
        p = mix(vv).astype(F); N = mix(nn); N /= np.maximum(length(N), 1e-9)[:, None]; N = N.astype(F)
        q = p.copy()
        for _ in range(3): q = q - N * np.clip(part.f(q), -.004, .004)[:, None] * .8
        far = length(q - p) > .010; q[far] = p[far]
        s = gradient(part.f, q, max(.0011, .13 / size)); s = np.where((np.einsum('ij,ij->i', s, N) < .15)[:, None], N, s)
        T = mix(ta); T -= N * np.einsum('ij,ij->i', T, N)[:, None]; T /= np.maximum(length(T), 1e-9)[:, None]
        B = np.cross(N, T) * w[T3[k][:, 0]][:, None]
        nx, ny = np.einsum('ij,ij->i', s, T), np.einsum('ij,ij->i', s, B)
        px = K.Px(len(q)); px.skin = None
        if part.paint: part.paint(q, s, px)
        ao = occ(q, s) if occ else np.ones(len(q), F)
        z2, zone2 = px.z2, part.zone2
        if part.name == 'sari': ao = np.maximum(ao, .68)      # pleats are finer than the occlusion grid
        mixz = np.clip(z2, 0, 1) * .5           # 0 .. .5 second zone, .5 .. 1 bare skin through a neckline
        if px.skin is not None: mixz = mixz * (1 - px.skin) + px.skin
        A1[Y, X, :3] = np.clip(px.rgb * .5, 0, 1)             # stored at half, so a tint may brighten to 2x
        A1[Y, X, 3] = np.clip(px.tint, 0, 1)
        A2[Y, X, 0] = nx * .5 + .5; A2[Y, X, 1] = ny * .5 + .5; A2[Y, X, 2] = np.clip(ao, 0, 1); A2[Y, X, 3] = mixz
        mask[Y, X] = True
        c = np.zeros((len(vv), 4)); c[:, 0] = part.zone * 32; c[:, 1] = zone2 * 32; c[:, 2] = np.clip(np.median(px.rough), 0, 1) * 255; c[:, 3] = 255
        M['v'].append(vv); M['n'].append(nn); M['t'].append(np.concatenate([ta, w[:, None]], 1)); M['uv'].append(np.stack([uu[:, 0], 1 - uu[:, 1]], 1)); M['c'].append(c)
        if skinned:
            j, ww = rig.top4(rig.weights(b, part, vv)); M['j'].append(j); M['w'].append(ww)
        M['i'].append(T3 + off); off += len(vv); stat[part.name] = len(T3)
    A = np.concatenate([A1, A2], 2); A, _ = dilate(A, mask, 8 if size > 700 else 5)
    m = {k: np.concatenate(v) for k, v in M.items() if v}
    return m, A[::-1, :, :4], A[::-1, :, 4:], stat, mask.mean()


def density(part, v):
    """1 = keep triangles here (face, joints), 0 = free to simplify."""
    d = np.full(len(v), .35, F); x, y, z = v.T
    if part.name == 'head':
        q = v - HEAD_C
        d = .10 + .55 * smoothstep(.02, .05, q[:, 1]) * (np.abs(q[:, 0]) < .055) * (q[:, 2] > -.115) * (q[:, 2] < .035)
        d = np.maximum(d, .75 * np.exp(-((np.abs(q[:, 0]) - .031) / .020) ** 2 - (q[:, 2] / .013) ** 2) * (q[:, 1] > .03))
        d = np.maximum(d, .75 * np.exp(-(q[:, 0] / .028) ** 2 - ((q[:, 2] + .068) / .014) ** 2) * (q[:, 1] > .03))
        d = np.maximum(d, .55 * np.exp(-(q[:, 0] / .02) ** 2 - ((q[:, 2] + .036) / .016) ** 2) * (q[:, 1] > .05))
        return d.astype(F)
    if part.name == 'hands':
        return np.full(len(v), .35, F)
    d = np.maximum(d, .60 * np.exp(-((z - .48) / .06) ** 2)) if part.name == 'bottom' else d
    return d.astype(F)


def hidden(b, part, parts, v):
    h = np.zeros(len(v), bool)
    if part.name in ('hair', 'braid', 'pony', 'moustache', 'bangles', 'watch', 'shoes', 'pallu', 'dupatta', 'bag', 'straps', 'helmet'):
        if part.name not in ('hair', 'shoes', 'straps'): return h
    for q in parts:
        if q is part or q.name in ('bangles', 'watch', 'pallu', 'dupatta', 'straps', 'moustache', 'pony', 'braid'): continue
        if q.name == 'hair' and part.name == 'head' or q.name not in ('hair',):
            if part.name == 'hair' and q.name != 'head': continue
            f = q.f
            m = f(v) < -(q.hide if part.name != 'hair' else .010)
            if q.name in ('top', 'blouse', 'bottom', 'sari'):
                m &= f(v - V(0, 0, .055)) < -q.hide * .5
                s = b.ad * .035; r = np.where(v[:, :1] < 0, V(-1, 1, 1), V(1, 1, 1)) * s
                m &= f((v + r).astype(F)) < -q.hide * .5
            h |= m
    return h


def model(b, parts, size, key, occ, skinned=True):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    objs = []; P = []
    for part in parts:
        target = part.tris if key == 'hi' else part.lod
        if target <= 0: continue
        v, q = mesh(part.f, part.lo, part.hi, part.h)
        h = hidden(b, part, parts, v)
        q = q[~h[q].all(1)]
        used = np.unique(q); mp = -np.ones(len(v), np.int64); mp[used] = np.arange(len(used)); v = v[used]; q = mp[q]
        o = low(part, v, q, target, density(part, v)); unwrap(o, part); objs.append(o); P.append(part)
    pack(objs, P, .004 if size > 700 else .007)
    return bake(b, objs, P, size, occ, skinned)


def build(look, anim_only=False):
    t = time.time(); b, parts = K.make(look); path = f'{CACHE}/{look}.pkl'
    if not anim_only:
        occ = Occlusion(parts)
        hi = model(b, parts, 1024, 'hi', occ); lo = model(b, parts, 512, 'lo', occ)
        for tag, m in (('', hi), ('_lod', lo)):
            glb.png(f'{OUT}/{look}{tag}_color.png', m[1]); glb.png(f'{OUT}/{look}{tag}_data.png', m[2])
        pickle.dump((hi[0], lo[0]), open(path, 'wb'))
        for m, s, lbl in ((hi, 1024, 'full'), (lo, 512, 'lod')):
            print(f"{look:8s} {lbl:4s} {len(m[0]['i']):5d} tris {len(m[0]['v']):5d} verts, atlas use {m[4]:.0%}  {m[3]}", flush=True)
    hi, lo = pickle.load(open(path, 'rb'))
    g = glb.Glb(); g.rig(b.J, b.scale)
    for name, m in (('Full', hi), ('Lod', lo)): g.mesh(name, dict(m, v=m['v'] * b.scale))
    for c in clips.all_clips(b, look): g.clip(*c)
    g.save(f'{OUT}/{look}.glb'); imports(look); info(look, b, len(hi['i']), len(lo['i'])); print(f'{look} done in {time.time() - t:.0f}s', flush=True)


TEX = '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="res://assets/characters/%s"\n\n[params]\n\ncompress/mode=2\ncompress/high_quality=true\ncompress/normal_map=2\nmipmaps/generate=true\ndetect_3d/compress_to=0\n'
SCN = '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[deps]\n\nsource_file="res://assets/characters/%s"\n\n[params]\n\nmeshes/generate_lods=false\nmeshes/create_shadow_meshes=true\nmeshes/light_baking=0\nanimation/fps=30\nanimation/trimming=false\n'


def imports(name):
    for f in (f'{name}_color.png', f'{name}_data.png', f'{name}_lod_color.png', f'{name}_lod_data.png', f'{name}.glb'):
        p = f'{OUT}/{f}'
        if os.path.exists(p) and not os.path.exists(p + '.import'): open(p + '.import', 'w').write((SCN if f.endswith('glb') else TEX) % f)


def info(look, b, hi, lo):
    """Numbers the Person script needs, in Godot axes."""
    import json
    p = f'{OUT}/people.json'; d = json.load(open(p)) if os.path.exists(p) else {}
    g = lambda v: [round(float(x), 5) for x in glb.ax(np.asarray(v, F))]
    d[look] = dict(sex=b.sex, height=round(1.72 * b.scale, 3), walk_speed=clips.SPEED, triangles=hi, triangles_lod=lo, head_scale=b.scale,
                   hand_dir=g(b.fd), palm=g(b.hn), hand_scale=b.hs * b.scale, seats={k: g(v) for k, v in clips.seats(b, look).items()})
    json.dump(d, open(p, 'w'), indent=1, sort_keys=True)


def helmet():
    from anatomy import Body
    b = Body('m'); parts = K.helmet_parts(b); occ = Occlusion([K.head_part(b, {})] + parts)
    m = model(b, parts, 512, 'hi', occ, False)
    glb.png(f'{OUT}/helmet_color.png', m[1]); glb.png(f'{OUT}/helmet_data.png', m[2])
    g = glb.Glb(); g.mesh('Helmet', dict(m[0], v=m[0]['v'] - b.J['Head']), False); g.save(f'{OUT}/helmet.glb'); imports('helmet')
    print('helmet', len(m[0]['i']), 'tris')


if __name__ == '__main__':
    os.dup2(os.open(os.devnull, os.O_WRONLY), 2)
    a = [x for x in sys.argv[1:] if not x.startswith('-')]
    for l in (a or K.LOOKS + ['helmet']):
        helmet() if l == 'helmet' else build(l, '--anim-only' in sys.argv)
