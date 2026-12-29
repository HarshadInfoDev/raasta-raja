"""Mesh helpers: decimation, cloth panels, texture atlas packing and rasterising."""
import bpy, math
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def tri(f, *corner):
    """Fans polygons into triangles. Extra arguments are per-corner lists that are split the same way."""
    T = []; O = [[] for _ in corner]; src = []
    for i, q in enumerate(f):
        for k in range(1, len(q) - 1):
            T.append((q[0], q[k], q[k + 1])); src.append(i)
            for o, c in zip(O, corner): o.append((c[i][0], c[i][k], c[i][k + 1]))
    return (np.array(T), np.array(src), *[np.array(o) for o in O])


def to_object(v, t, uv=None, part=None, name="m"):
    me = bpy.data.meshes.new(name); me.from_pydata([tuple(p) for p in v], [], [tuple(int(i) for i in q) for q in t]); o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o)
    if uv is not None: me.uv_layers.new(name="uv").data.foreach_set("uv", np.asarray(uv, float).reshape(-1))
    if part is not None: me.polygons.foreach_set("material_index", np.asarray(part, np.int32)); [me.materials.append(None) for _ in range(int(max(part)) + 1)]
    me.polygons.foreach_set("use_smooth", np.ones(len(me.polygons), bool)); me.update(); return o


def from_object(o):
    me = o.data; v = np.zeros(len(me.vertices) * 3); me.vertices.foreach_get("co", v); t = np.zeros(len(me.polygons) * 3, np.int32); me.loops.foreach_get("vertex_index", t)
    p = np.zeros(len(me.polygons), np.int32); me.polygons.foreach_get("material_index", p); uv = None
    if me.uv_layers: uv = np.zeros(len(t) * 2); me.uv_layers[0].data.foreach_get("uv", uv); uv = uv.reshape(-1, 3, 2)
    return v.reshape(-1, 3), t.reshape(-1, 3), uv, p


def components(t, n):
    from scipy.sparse import coo_matrix
    from scipy.sparse.csgraph import connected_components
    e = np.r_[t[:, [0, 1]], t[:, [1, 2]]]; return connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), shape=(n, n)), directed=False)[1]


def decimate(v, t, uv, part, target, keep=None):
    """keep: 0..1 per vertex, how much it must stay detailed."""
    if len(t) <= target: return v, t, uv, part
    o = to_object(v, t, uv, part); m = o.modifiers.new("d", "DECIMATE"); m.ratio = target / len(t); m.use_collapse_triangulate = True
    if keep is not None:
        g = o.vertex_groups.new(name="k")
        for i, k in enumerate(keep): g.add([i], float(1 - k), "REPLACE")
        m.vertex_group = "k"; m.vertex_group_factor = 6.0
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()); me = bpy.data.meshes.new_from_object(e); q = bpy.data.objects.new("q", me); r = from_object(q); bpy.data.objects.remove(q); bpy.data.objects.remove(o); return r


class Surface:
    """Reads vertex values of a detailed mesh at any point near it."""
    def __init__(s, v, t): s.v, s.t = v, t; s.b = BVHTree.FromPolygons([Vector(p) for p in v], [tuple(map(int, q)) for q in t])
    def __call__(s, p, *vals):
        I = np.zeros((len(p), 3), int); W = np.zeros((len(p), 3))
        for i, q in enumerate(p):
            c, _, k, _ = s.b.find_nearest(Vector(q)); a, b, d = s.v[s.t[k]]; e0, e1, e2 = b - a, d - a, np.array(c) - a
            d00, d01, d11, d20, d21 = e0 @ e0, e0 @ e1, e1 @ e1, e2 @ e0, e2 @ e1; n = d00 * d11 - d01 * d01
            y, z = ((d11 * d20 - d01 * d21) / n, (d00 * d21 - d01 * d20) / n) if n > 1e-18 else (0, 0); I[i] = s.t[k]; W[i] = np.clip([1 - y - z, y, z], 0, 1)
        W /= W.sum(1, keepdims=True); return [np.einsum("nk,nk...->n...", W, x[I]) for x in vals]


def normals(v, t):
    n = np.cross(v[t[:, 1]] - v[t[:, 0]], v[t[:, 2]] - v[t[:, 0]]); o = np.zeros_like(v)
    for k in range(3): np.add.at(o, t[:, k], n)
    return o / np.maximum(np.linalg.norm(o, axis=1, keepdims=True), 1e-12)


def unwrap(v, t, label, up):
    """Lays cloth panels flat in metres. Seams run where labels differ; `up` (per vertex) becomes the v direction."""
    o = to_object(v, t); me = o.data; f = {}
    for i, q in enumerate(t):
        for a, b in ((0, 1), (1, 2), (2, 0)): f.setdefault((min(q[a], q[b]), max(q[a], q[b])), []).append(i)
    for e in me.edges:
        k = f.get((min(e.vertices), max(e.vertices)), []); e.use_seam = bool(len(k) == 2 and label[k[0]] != label[k[1]])
    bpy.ops.object.select_all(action="DESELECT"); bpy.context.view_layer.objects.active = o; o.select_set(True); me.uv_layers.new(name="uv")
    bpy.ops.object.mode_set(mode="EDIT"); bpy.ops.mesh.select_all(action="SELECT"); bpy.ops.uv.unwrap(method="ANGLE_BASED", margin=0); bpy.ops.object.mode_set(mode="OBJECT")
    uv = from_object(o)[2]; bpy.data.objects.remove(o); L = islands(uv, t)
    for i in range(L.max() + 1):
        m = L == i; q = uv[m]; a3 = np.linalg.norm(np.cross(v[t[m, 1]] - v[t[m, 0]], v[t[m, 2]] - v[t[m, 0]]), axis=1).sum(); e1, e2 = q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]; a2 = np.abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]).sum()
        p = q.reshape(-1, 2); z = up[t[m]].reshape(-1); g = np.linalg.lstsq(np.c_[p, np.ones(len(p))], z, rcond=None)[0][:2]; g = g / max(np.linalg.norm(g), 1e-9); s = math.sqrt(a3 / max(a2, 1e-12))
        uv[m] = np.stack([q @ np.array([g[1], -g[0]]), q @ g], -1) * s
    return uv


def islands(uv, t):
    k = np.round(uv.reshape(-1, 2), 5); _, i = np.unique(np.c_[k, t.reshape(-1)], axis=0, return_inverse=True); i = i.reshape(-1, 3); c = components(i, i.max() + 1); _, l = np.unique(c[i[:, 0]], return_inverse=True); return l


def pack(rects, size, pad=5):
    """rects: (w, h) wanted, in any unit. Returns the common scale and for each (x, y, turned)."""
    order = sorted(range(len(rects)), key=lambda i: -max(rects[i])); lo, hi, best = 0.0, 1e6, None; hi = size / min(max(r) for r in rects)
    def fit(s):
        sky = [(0, 0, size)]; out = {}
        for i in order:
            w0, h0 = [int(math.ceil(k * s)) + 2 * pad for k in rects[i]]; b = None
            for turn in (0, 1):
                w, h = (h0, w0) if turn else (w0, h0)
                for j, (x, y, _) in enumerate(sky):
                    if x + w > size: continue
                    yy = 0; k = j; r = w
                    while r > 0 and k < len(sky): yy = max(yy, sky[k][1]); r -= sky[k][2]; k += 1
                    if yy + h <= size and (b is None or (yy + h, x) < b[:2]): b = (yy + h, x, yy, w, h, turn)
            if b is None: return None
            _, x, y, w, h, turn = b; out[i] = (x + pad, y + pad, turn); new = []
            for a, c, l in sky:
                if a + l <= x or a >= x + w: new.append((a, c, l)); continue
                if a < x: new.append((a, c, x - a))
                if a + l > x + w: new.append((x + w, c, a + l - x - w))
            sky = sorted(new + [(x, y + h, w)])
        return out
    lo, hi = 0.0, size / max(max(r) for r in rects)
    for _ in range(22):
        m = (lo + hi) / 2; r = fit(m)
        if r: lo, best = m, r
        else: hi = m
    return lo, [best[i] for i in range(len(rects))]


def raster(uv, vals, size):
    """uv: (T,3,2) in 0..1 with v up. vals: (T,3,k). Returns (size,size,k) and the triangle index, -1 where empty. Row 0 is the top."""
    out = np.zeros((size, size, vals.shape[2])); idx = np.full((size, size), -1); P = uv * size; P[..., 1] = size - P[..., 1]
    for i, (a, b, c) in enumerate(P):
        x0, y0 = np.floor(np.minimum(np.minimum(a, b), c) - .5).astype(int); x1, y1 = np.ceil(np.maximum(np.maximum(a, b), c) + .5).astype(int); x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, size), min(y1, size)
        d = (b[1] - c[1]) * (a[0] - c[0]) + (c[0] - b[0]) * (a[1] - c[1])
        if abs(d) < 1e-12 or x1 <= x0 or y1 <= y0: continue
        X, Y = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5); u = ((b[1] - c[1]) * (X - c[0]) + (c[0] - b[0]) * (Y - c[1])) / d; w = ((c[1] - a[1]) * (X - c[0]) + (a[0] - c[0]) * (Y - c[1])) / d; z = 1 - u - w
        m = (u > -.02) & (w > -.02) & (z > -.02)
        if m.any(): out[y0:y1, x0:x1][m] = np.stack([u, w, z], -1)[m] @ vals[i]; idx[y0:y1, x0:x1][m] = i
    return out, idx
