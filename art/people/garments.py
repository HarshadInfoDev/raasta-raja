"""Cuts clothes out of the person's own body shape, lets them hang, and drapes them with Blender's cloth solver.
Every garment is a dict: v (n,3), f (list), w (n,bones), part ids per face, named in PARTS for texturing."""
import bmesh, bpy, math
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from scipy.spatial import ConvexHull, cKDTree

TIGHTS = (15328, 18002)


class Body:
    """Measurements and lookups on the raw body. Blender axes: z up, the person looks along -y, their left is +x."""
    def __init__(s, raw):
        s.raw = raw; b = raw["D"]["body"]; s.v = b["v"]; s.w = b["w"]; s.bones = raw["bones"]; s.M = raw["M"]
        s.at = {n: s.M[i, :3, 3] for i, n in enumerate(s.bones)}
        s.h = s.v[:13380, 2].max(); a = s.at
        s.skin_f = [f for f in b["f"] if max(f) < 13380]
        s.skin = BVHTree.FromPolygons([Vector(p) for p in s.v[:13380]], s.skin_f)
        k = s.v[:13380]; leg = k[(np.abs(k[:, 0]) < .012) & (k[:, 2] < a["pelvis"][2] + .05) & (k[:, 2] > .3 * s.h)]
        mo = np.linalg.norm(b["shapes"]["mouth_open"][:13380], axis=1); m_ = k[(np.abs(k[:, 0]) < .004) & (mo > .55 * mo.max())]
        m_ = m_[m_[:, 1] < m_[:, 1].min() + .012]; raw["mouth_z"] = s.mouth = m_[:, 2].max(); s.crotch = leg[:, 2].min(); s.waist = a["spine_01"][2] + .035 * s.h / 1.7; s.hip = s.crotch + .055 * s.h / 1.7
        s.chest = a["spine_03"][2]; s.neck = a["neck_01"]
        arm = {s.bones.index(n) for n in s.bones if n.endswith(("_l", "_r")) and not n.startswith(("thigh", "calf", "foot", "ball", "clavicle"))}
        s.armw = s.w[:, sorted(arm)].sum(1); s.under = None; s._layers = []

    def wear(s, v, f):
        """Later clothes stay outside this one."""
        s._layers.append((v, f)); n = 0; V = []; F = []
        for a, b in s._layers: V.append(a); F += [[i + n for i in q] for q in b]; n += len(a)
        s.under_v, s.under_f = np.concatenate(V), F; s.under = BVHTree.FromPolygons([Vector(p) for p in s.under_v], F)

    def section(s, z, d=.012, legs=True):
        """Convex outline of the body without arms at height z: function angle -> radius, and its centre."""
        k = s.v[:13380]; q = k[(np.abs(k[:, 2] - z) < d) & (s.armw[:13380] < .3)][:, :2]
        if len(q) < 6: return s.section(z, d * 2)
        q = q[ConvexHull(q).vertices]; c = np.array([0.0, (q[:, 1].min() + q[:, 1].max()) / 2])
        q = q - c; n = np.roll(q, -1, 0)
        def r(t):
            d_ = np.stack([np.cos(t), np.sin(t)], -1); e = n - q
            den = d_[..., 0:1] * e[:, 1] - d_[..., 1:2] * e[:, 0]
            u = (q[:, 0] * e[:, 1] - q[:, 1] * e[:, 0]) / np.where(np.abs(den) < 1e-9, 1e-9, den); m = (q[:, 0] * d_[..., 1:2] - q[:, 1] * d_[..., 0:1]) / np.where(np.abs(den) < 1e-9, 1e-9, den)
            return np.where((u > 0) & (m > -1e-6) & (m < 1 + 1e-6), u, 0).max(-1)
        return c, r


def to_bm(v, f, w=None):
    bm = bmesh.new(); d = bm.verts.layers.deform.verify(); L = [bm.verts.new(p) for p in v]; bm.verts.ensure_lookup_table()
    for q in f:
        try: bm.faces.new([L[i] for i in q])
        except ValueError: pass
    if w is not None:
        for i, q in enumerate(L):
            for j in np.nonzero(w[i] > .004)[0]: q[d][int(j)] = float(w[i, j])
    return bm


def from_bm(bm, nb):
    bm.verts.index_update(); d = bm.verts.layers.deform.verify()
    v = np.array([q.co[:] for q in bm.verts]); w = np.zeros((len(v), nb))
    for i, q in enumerate(bm.verts):
        for j, k in q[d].items(): w[i, j] = k
    f = [[q.index for q in g.verts] for g in bm.faces]
    return dict(v=v, f=f, w=w / np.maximum(w.sum(1, keepdims=True), 1e-9), part=np.array([g.material_index for g in bm.faces]))


def tights(B, keep):
    a, b = TIGHTS; F = [q for q in B.raw["D"]["body"]["f"] if min(q) >= a and max(q) < b]
    F = [q for q in F if keep(B.v[q].mean(0), B.armw[q].mean())]
    ids = sorted({i for q in F for i in q}); m = {i: k for k, i in enumerate(ids)}
    return to_bm(B.v[ids], [[m[i] for i in q] for q in F], B.w[ids])


def cut(bm, co, no, only=None):
    """Removes what lies on the positive side of a plane, with a clean edge."""
    fs = [f for f in bm.faces if only is None or only(f.calc_center_median())]
    g = set(fs)
    for f in fs: g.update(f.edges); g.update(f.verts)
    bmesh.ops.bisect_plane(bm, geom=list(g), plane_co=co, plane_no=no, clear_outer=True, dist=1e-5)
    bmesh.ops.delete(bm, geom=[q for q in bm.verts if not q.link_faces], context="VERTS")


def carve(bm, fn):
    """Removes everything where fn(point) > 0, with a clean edge along fn = 0."""
    val = {q: fn(q.co) for q in bm.verts}
    for q, k in val.items():
        if abs(k) < 1e-4: val[q] = -1e-4
    new = []
    for e in [e for e in bm.edges if val[e.verts[0]] * val[e.verts[1]] < 0]:
        a, b = e.verts; _, u = bmesh.utils.edge_split(e, a, val[a] / (val[a] - val[b])); val[u] = 0.0; new.append(u)
    bmesh.ops.connect_verts(bm, verts=new)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if sum(val.get(q, 0) for q in f.verts) > 0], context="FACES")
    bmesh.ops.delete(bm, geom=[q for q in bm.verts if not q.link_faces], context="VERTS")


def loops(bm):
    """Boundary loops as ordered vertex lists."""
    es = {e for e in bm.edges if e.is_boundary}; out = []
    while es:
        e = es.pop(); L = [e.verts[0], e.verts[1]]
        while True:
            n = next((q for q in L[-1].link_edges if q in es), None)
            if n is None: break
            es.discard(n); q = n.other_vert(L[-1])
            if q is L[0]: break
            L.append(q)
        out.append(L)
    return out


def sleeves(B, bm, t):
    """Cuts both sleeves at fraction t of the arm (0.5 elbow, 1 wrist)."""
    for s, sx in (("l", 1), ("r", -1)):
        u, l, h = B.at["upperarm_" + s], B.at["lowerarm_" + s], B.at["hand_" + s]
        p, d = (u + (l - u) * t * 2, l - u) if t < .5 else (l + (h - l) * (t - .5) * 2 * .97, h - l)
        cut(bm, Vector(p), Vector(d / np.linalg.norm(d)), lambda c, sx=sx: c.x * sx > abs(B.at["upperarm_l"][0]) * 1.02)


def hang(B, bm, d, fit, top=None, arm=.012):
    """Lifts the cloth off the skin and lets the trunk part fall straight from the chest instead of following the waist."""
    bm.normal_update(); top = top or B.chest; c, r = B.section(top); memo = {}
    def sec(z):
        z = round(z / .008) * .008
        if z not in memo: memo[z] = B.section(z)
        return memo[z]
    dl = bm.verts.layers.deform.verify(); ai = {i for i, n in enumerate(B.bones) if n.startswith(("upperarm", "lowerarm", "hand"))}
    for q in bm.verts:
        n = q.normal.copy(); a = sum(k for j, k in q[dl].items() if j in ai)
        q.co += n * (d * (1 - a) + arm * a)
        if q.co.z < top and a < .3:
            cz, _ = sec(max(q.co.z, B.crotch)); x, y = q.co.x, q.co.y - cz[1]; t = math.atan2(y, x)
            want = max(float(r(np.array(t))) * fit, float(_(np.array(t))) + d); k = min((top - q.co.z) / .12, 1.0) * (1 - a / .3); have = math.hypot(x, y)
            if want > have: s_ = have + (want - have) * k; q.co.x = math.cos(t) * s_; q.co.y = math.sin(t) * s_ + cz[1]


def skirt(B, bm, bottom, flare, gap, step=.035, pleat=None, split=None, calf=True):
    """Continues the lowest open edge downwards as a tube that always clears both legs."""
    L = min(loops(bm), key=lambda l: sum(q.co.z for q in l) / len(l)); dl = bm.verts.layers.deform.verify()
    z0 = sum(q.co.z for q in L) / len(L); n = max(2, int(round((z0 - bottom) / step))); ring = L
    c0, rh = B.section(z0); th = [math.atan2(q.co.y - c0[1], q.co.x) for q in L]
    r0 = [max(math.hypot(q.co.x, q.co.y - c0[1]), float(rh(np.array(t))) + gap * .7) for q, t in zip(L, th)]
    ix = {k: B.bones.index(k) for k in ("pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r")}; knee = B.at["calf_l"][2]
    for i in range(1, n + 1):
        z = z0 + (bottom - z0) * i / n; c, r = B.section(max(z, .05)); cy = c0[1] + (c[1] - c0[1]) * min(1, i / n * 2); new = []
        for j, q in enumerate(L):
            t = th[j]; R = max(r0[j] + flare * (z0 - z), float(r(np.array(t))) + gap)
            if pleat: R += pleat(t, (z0 - z) / (z0 - bottom))
            u = bm.verts.new((math.cos(t) * R, math.sin(t) * R + cy, z)); new.append(u)
            side = 1 / (1 + math.exp(-u.co.x / .024)); g = min(1.0, (z0 - z) / .11 + .45)
            lo = min(max((knee + .06 - z) / .14, 0), .75) if calf else 0
            for a, k in (("pelvis", 1 - g), ("thigh_l", g * side * (1 - lo)), ("thigh_r", g * (1 - side) * (1 - lo)), ("calf_l", g * side * lo), ("calf_r", g * (1 - side) * lo)):
                if k > .004: u[dl][ix[a]] = k
        for j in range(len(L)):
            k = (j + 1) % len(L)
            if split and split((th[j] + th[k]) / 2, z): continue
            bm.faces.new((ring[j], ring[k], new[k], new[j]))
        ring = new
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)


def hem(bm, inset=.006, up=.014, skip=lambda l: False):
    """Turns open edges inwards so that cloth has a visible thickness."""
    bm.normal_update()
    for L in loops(bm):
        if skip(L): continue
        c = sum((q.co for q in L), Vector()) / len(L); n = [q.normal.copy() for q in L]; dl = bm.verts.layers.deform.verify()
        inner = [sum((e.other_vert(q).co - q.co for e in q.link_edges if not e.is_boundary), Vector()) for q in L]; prev = L
        for a, b in ((inset, 0.0), (inset, up)):
            new = []
            for q, m, i in zip(L, n, inner):
                u = bm.verts.new(q.co - m * a + (i.normalized() * b if i.length > 0 else Vector()))
                for j, k in q[dl].items(): u[dl][j] = k
                new.append(u)
            for j in range(len(L)):
                k = (j + 1) % len(L)
                e = bm.edges.get((L[j], L[k]))
                if e is None: continue
                fw = next((f for f in e.link_faces), None); order = (prev[j], prev[k], new[k], new[j])
                if fw is not None and prev is L:
                    ls = [q for q in fw.verts]; flip = ls[(ls.index(L[j]) + 1) % len(ls)] is L[k]
                    hem.flip = flip
                try: bm.faces.new(order[::-1] if hem.flip else order)
                except ValueError: pass
            prev = new


def collar(B, bm, stand=.028, fall=.031, point=.007):
    """A shirt collar on the neck edge, open at the front. A negative fall makes a plain stand-up band."""
    L = max(loops(bm), key=lambda l: sum(q.co.z for q in l) / len(l)); c = sum((q.co for q in L), Vector()) / len(L); dl = bm.verts.layers.deform.verify()
    P = sorted(L, key=lambda q: math.atan2(q.co.x - c.x, (q.co.y - c.y))); rows = []      # starts and ends at the front (-y)
    def near_neck(p, o, gap):
        h = B.skin.ray_cast(Vector((0, B.neck[1] + (p.z - B.neck[2]) * -.25, p.z)) + o * .16, -o, .16); return h[0] + o * gap if h[0] is not None else p
    for q in P:
        o = Vector((q.co.x - c.x, q.co.y - c.y, 0)).normalized(); fr = max(0.0, -o.y); f = max(0.0, (fr - .70) / .30); side = Vector((math.copysign(1, q.co.x - c.x), 0, 0))
        a = q.co.copy(); b = near_neck(a + Vector((0, 0, stand * (1 - .40 * f))), o, .005); r = [a, b]
        if fall > 0: t = b + o * .006 + Vector((0, 0, .001)); m = t + o * .007 + Vector((0, 0, -fall * .5)); e = t + o * (.009 + .004 * f) + Vector((0, 0, -fall - point * f)) + side * .007 * f; r += [t, m, e]
        else: r += [b + o * .004]
        vs = []
        for x in r:
            u = bm.verts.new(x)
            for j, k in q[dl].items(): u[dl][j] = k
            vs.append(u)
        rows.append((vs, o))
    fs = []
    for (x, o), (y, _) in zip(rows, rows[1:]):
        for i in range(len(x) - 1): fs.append(bm.faces.new((x[i], x[i + 1], y[i + 1], y[i])))
    ## What matters is that the visible outside looks outwards: the fall of a shirt collar, or the band itself.
    k = sum(f.normal.dot(o) for f, o in ((fs[i * (len(rows[0][0]) - 1) + (len(rows[0][0]) - 2 if fall > 0 else 0)], rows[i][1]) for i in range(len(rows) - 1)) if f.normal_update() is None)
    if k < 0: bmesh.ops.reverse_faces(bm, faces=fs)
    for f in fs: f.material_index = 1
    return fs


def subdivide(bm, n=1):
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=n, use_grid_fill=True, smooth=0.6)


def push_out(B, v, gap, extra=None):
    """Keeps points at least `gap` outside the skin (and outside an optional second surface)."""
    v = v.copy()
    for t, g in ((B.skin, gap), (B.under, max(.007, gap * .55)), (extra, .004)):
        if t is None: continue
        for i, p in enumerate(v):
            c, n, _, d = t.find_nearest(Vector(p))
            if c is None: continue
            s = (Vector(p) - c).dot(n)
            if s < g and d < (.09 if t is B.skin else .035): v[i] = p + np.array(n) * (g - s)
    return v


def drape(B, g, frames=26, stiff=8.0, pin=None, gap=.004, shrink=-.07, quality=4):
    """Short cloth simulation against the body. `pin` is a weight per vertex that holds it in place."""
    sc = bpy.context.scene
    cv, cf = B.v[:13380], B.skin_f
    if B.under is not None: cf = cf + [[i + len(cv) for i in q] for q in B.under_f]; cv = np.r_[cv, B.under_v]
    bm = to_bm(cv, cf); me = bpy.data.meshes.new("col"); bm.to_mesh(me); col = bpy.data.objects.new("col", me); sc.collection.objects.link(col)
    m = col.modifiers.new("c", "COLLISION"); col.collision.thickness_outer = gap; col.collision.cloth_friction = 12
    me = bpy.data.meshes.new("cl"); bm = to_bm(g["v"], g["f"]); bm.to_mesh(me); o = bpy.data.objects.new("cl", me); sc.collection.objects.link(o)
    if pin is not None:
        q = o.vertex_groups.new(name="pin")
        for i, k in enumerate(pin):
            if k > 0: q.add([i], float(k), "REPLACE")
    c = o.modifiers.new("cl", "CLOTH"); s = c.settings; s.quality = quality; s.mass = .25; s.tension_stiffness = s.compression_stiffness = s.shear_stiffness = stiff
    s.bending_stiffness = .35; s.air_damping = 2.5; s.tension_damping = s.compression_damping = 12; s.shrink_min = shrink
    if pin is not None: s.vertex_group_mass = "pin"; s.pin_stiffness = 1.0
    c.collision_settings.distance_min = .003; c.collision_settings.collision_quality = 3; c.collision_settings.use_self_collision = False
    c.point_cache.frame_start = 1; c.point_cache.frame_end = frames; sc.frame_start = 1; sc.frame_end = frames
    for i in range(1, frames + 1): sc.frame_set(i)
    e = o.evaluated_get(bpy.context.evaluated_depsgraph_get()); q = np.zeros(len(g["v"]) * 3); e.data.vertices.foreach_get("co", q); q = q.reshape(-1, 3)
    bpy.data.objects.remove(o); bpy.data.objects.remove(col); sc.frame_set(1)
    if not np.isfinite(q).all() or np.abs(q - g["v"]).max() > .35: raise RuntimeError("cloth went wild: %.2f m" % np.abs(q - g["v"]).max())
    g["v"] = push_out(B, q, gap * .8)
    return g


def strip(B, path, width, across, n=44, m=9, gap=.012, ripple=0.0, waves=4, extra=None, loft=None, ends=False):
    """A cloth band laid along points on the body. path: (n,3) control points, width and across are per control point."""
    from scipy.interpolate import make_interp_spline
    path, across = np.array(path, float), np.array(across, float); s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]; u = np.linspace(0, s[-1], n)
    k = min(3, len(path) - 1); P = make_interp_spline(s, path, k)(u); A = make_interp_spline(s, across, k)(u); A /= np.linalg.norm(A, axis=1, keepdims=True); W = np.interp(u, s, width)
    q = np.linspace(-.5, .5, m); V = P[:, None] + A[:, None] * (q[None, :, None] * W[:, None, None]); T = np.gradient(P, axis=0); N = np.cross(T, A); N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    V = V.reshape(-1, 3); V = push_out(B, V, gap, extra)
    ## Pleats run along the band: small waves across the width, away from the body.
    r = np.array([(Vector(p) - B.skin.find_nearest(Vector(p))[0]).normalized()[:] for p in V]); wave = np.tile(.5 + .5 * np.cos(q * 2 * np.pi * waves), n)
    V = V + r * (ripple * wave)[:, None]
    if loft is not None: V = V + loft(np.repeat(u / s[-1], m), np.tile(q, n))
    f = [[i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j] for i in range(n - 1) for j in range(m - 1)]
    uv = np.stack([np.tile(q, n) * np.repeat(W, m), np.repeat(u, m)], 1)
    a, b = Vector(V[f[len(f) // 2][0]]), B.skin.find_nearest(Vector(V[f[len(f) // 2][0]]))[0]
    x = V[f[len(f) // 2]]; nn = np.cross(x[1] - x[0], x[2] - x[0])
    if np.dot(nn, np.array(a - b)) < 0: f = [q_[::-1] for q_ in f]
    for _ in range(4):
        G = V.reshape(n, m, 3); A_ = G.copy(); A_[1:-1] = (G[:-2] + G[2:] + 2 * G[1:-1]) / 4
        V = push_out(B, A_.reshape(-1, 3), gap * .7, extra)
    return dict(v=V, f=f, uv2=uv, length=s[-1], grid=(n, m), edge=np.minimum((.5 - np.abs(np.tile(q, n))) * np.repeat(W, m), np.minimum(np.repeat(u, m) + (9 if not ends else 0), s[-1] - np.repeat(u, m))))


def two_sided(g, t=.0025):
    """Adds the back of a band as its own faces."""
    n = len(g["v"]); g["part"] = np.r_[np.ones(len(g["f"]), int), np.full(len(g["f"]), 3)]; bm = to_bm(g["v"], g["f"]); bm.normal_update(); N = np.array([q.normal[:] for q in bm.verts])
    g["f"] = g["f"] + [[i + n for i in q[::-1]] for q in g["f"]]; g["v"] = np.r_[g["v"], g["v"] - N * t]
    for k in ("uv2", "w", "edge"):
        if k in g: g[k] = np.r_[g[k], g[k]]
    return g


def nearest_weights(B, v, lo=0, hi=18722, arms=True):
    i = np.arange(lo, hi)
    if not arms: i = i[B.armw[i] < .15]
    d, k = cKDTree(B.v[i]).query(v, k=6); q = 1 / np.maximum(d, 1e-4) ** 2; q /= q.sum(1, keepdims=True)
    w = np.einsum("nk,nkb->nb", q, B.w[i][k]); return w / np.maximum(w.sum(1, keepdims=True), 1e-9)


# ---- the clothes ----

def make(B, name, o):
    nb = len(B.bones); H = B.h / 1.7; top = B.neck[2] + .035 * H
    upper = lambda lo: (lambda c, a: c[2] > lo - .03)
    if name in ("shirt", "tee", "kurta", "kameez", "kurti", "blouse"):
        long_ = name in ("kurta", "kameez", "kurti"); woman = B.raw["P"]["sex"] == "f"
        low = B.chest - (.055 if B.raw["P"]["sex"] == "f" else 0) * H if name == "blouse" else B.hip
        bm = tights(B, upper(low)); cut(bm, Vector((0, 0, low)), Vector((0, 0, -1)), lambda c: abs(c.x) < .30 * H)
        sleeves(B, bm, o.get("sleeve", .30))
        ## Neck opening: lower at the front.
        dip = {"shirt": .030, "tee": .035, "kurta": .012, "kameez": .075, "kurti": .055, "blouse": .085}[name] * H
        rx = {"blouse": .088, "kameez": .085, "kurti": .080, "tee": .078}.get(name, .066) * H; base = B.neck[2] + (.010 if name in ("shirt", "kurta") else -.006) * H; ny = B.neck[1]
        carve(bm, lambda p: p.z - base + (dip * math.sqrt(max(0.0, 1 - (p.x / rx) ** 2)) * min(1.0, max(0.0, (ny - p.y) / .035)) if p.y < ny else 0) if abs(p.x) < .2 * H else -1.0)
        tight = name == "blouse"
        hang(B, bm, .005 if tight else .013, 0 if tight else (o.get("fit") or (.92 if woman else .95)), arm=.004 if tight else (.010 if woman else .015))
        if o.get("tuck"): pass
        elif name in ("shirt", "tee"): skirt(B, bm, B.hip - (.035 if name == "shirt" else .035) * H, .02, .016, .025)
        elif long_:
            end = B.hip - (B.hip - .02) * o["length"]
            skirt(B, bm, end, .16 if woman else .09, .020, .035, calf=False)
        subdivide(bm); g = from_bm(bm, nb); g["v"] = push_out(B, g["v"], .004)
        if not tight:
            up = np.clip((g["v"][:, 2] - (B.at["clavicle_l"][2] - .045 * H)) / (.05 * H), 0, 1)
            if o.get("tuck"): up = np.maximum(up, np.clip((B.waist - .01 - g["v"][:, 2]) / .03, 0, 1))
            g = drape(B, g, o.get("frames", 24), pin=np.minimum(up, 1) * .98, shrink=-.02 if long_ else -.07)
        bm = to_bm(g["v"], g["f"], g["w"]); smooth(bm, 1); tidy(bm); rim = np.array([q.co[:] for l in loops(bm) for q in l])
        hem(bm, skip=lambda l: sum(q.co.z for q in l) / len(l) > top - .06 * H and abs(sum(q.co.x for q in l) / len(l)) < .05)
        if o.get("collar"): collar(B, bm)
        elif name == "kurta": collar(B, bm, .030, -.024, 0)      # a stand-up band
        else: hem(bm, .004, .010, skip=lambda l: abs(sum(q.co.x for q in l) / len(l)) > .05 or sum(q.co.z for q in l) / len(l) < top - .09 * H)
        return dict(from_bm(bm, nb), rim=rim)
    if name in ("trousers", "jeans", "pyjama", "salwar", "leggings"):
        wz = B.waist + (.012 if name != "jeans" else -.012) * H if o.get("over") else B.hip + .045 * H
        bm = tights(B, lambda c, a: a < .3 and c[2] < wz + .04); cut(bm, Vector((0, 0, wz)), Vector((0, 0, 1)))
        end = {"leggings": .075, "salwar": .055, "pyjama": .050}.get(name, .042) * H; cut(bm, Vector((0, 0, end)), Vector((0, 0, -1)))
        d, knee, foot = {"trousers": (.008, 1.0, .92), "jeans": (.005, .88, .84), "pyjama": (.012, 1.10, 1.0), "salwar": (.020, 1.55, 1.05), "leggings": (.0025, 0, 0)}[name]
        bm.normal_update(); K = {s: [B.at[b + s] for b in ("thigh_", "calf_", "foot_")] for s in "lr"}; thigh = .078 * H * (1 + .35 * (B.raw["P"]["weight"] - .5))
        for q in bm.verts: q.co += q.normal * d
        for q in bm.verts:
            s = "l" if q.co.x > 0 else "r"; a, k, f = K[s]; z = q.co.z
            if z > B.crotch - .02 or knee == 0: continue
            e = (a, k) if z > k[2] else (k, f); t = np.clip((e[0][2] - z) / (e[0][2] - e[1][2]), 0, 1.3); c = e[0] + (e[1] - e[0]) * t
            x, y = q.co.x - c[0], q.co.y - c[1]; have = math.hypot(x, y)
            want = np.interp(z, [f[2], k[2], B.crotch], [thigh * foot, thigh * knee, thigh * 1.05]) * min((B.crotch - .02 - z) / .15, 1.0)
            if name == "salwar": want *= 1 - .52 * max(0, (.13 * H - z) / (.08 * H))
            if want > have: q.co.x = c[0] + x / have * want; q.co.y = c[1] + y / have * want
        subdivide(bm); g = from_bm(bm, nb)
        if name != "leggings":
            g["v"] = push_out(B, g["v"], .004); z = g["v"][:, 2]
            hold = np.clip((z - (wz - .05)) / .04, 0, 1) * .98
            if name == "salwar": hold = np.maximum(hold, np.clip((.085 * H - z) / .02, 0, 1) * .98)
            else: hold = np.maximum(hold, np.clip((.07 * H - z) / .04, 0, 1) * .6)
            g = drape(B, g, 22, pin=hold)
        bm = to_bm(g["v"], g["f"], g["w"]); smooth(bm, 1); tidy(bm); rim = np.array([q.co[:] for l in loops(bm) for q in l])
        hem(bm, skip=lambda l: not o.get("over") and l[0].co.z > B.hip); return dict(from_bm(bm, nb), rim=rim)
    if name == "saree": return saree(B)
    if name == "dupatta": return dupatta(B, o)
    if name == "sandals": return sandals(B)
    if name == "topi": return topi(B)
    if name == "belt": return belt(B)
    raise KeyError(name)


def smooth(bm, n):
    for _ in range(n): bmesh.ops.smooth_vert(bm, verts=[q for q in bm.verts if not q.is_boundary], factor=.35, use_axis_x=True, use_axis_y=True, use_axis_z=True)


def tidy(bm, n=8):
    """Evens out open edges, which the cloth solver leaves ragged."""
    for L in loops(bm):
        for _ in range(n):
            P = [q.co.copy() for q in L]
            for i, q in enumerate(L): q.co = P[i] * .4 + (P[i - 1] + P[(i + 1) % len(L)]) * .3


def tube_uv(v, c): return np.stack([np.arctan2(v[:, 0], -(v[:, 1] - c)) * .17, v[:, 2]], 1)


def saree(B):
    H = B.h / 1.7; nb = len(B.bones); wz = B.waist - .005 * H
    bm = tights(B, lambda c, a: a < .3 and B.hip - .04 < c[2] < wz + .05); cut(bm, Vector((0, 0, wz)), Vector((0, 0, 1))); cut(bm, Vector((0, 0, B.hip)), Vector((0, 0, -1)))
    bm.normal_update()
    for q in bm.verts: q.co += q.normal * .010
    front = lambda t: math.exp(-((t + math.pi / 2 - .22) / .42) ** 2)      # the pleats sit at the front, a little to the left
    pleat = lambda t, k: front(t) * (.014 + .030 * k) * (.5 + .5 * math.sin((t + math.pi / 2) * 26)) * min(1, k * 4) + .010 * k * math.sin(t * 5 + 1.3) * (1 - front(t))
    subdivide(bm); skirt(B, bm, .022 * H, .045, .016, .045, pleat); smooth(bm, 1); hem(bm, .004, .012); low = from_bm(bm, nb); low["uv2"] = tube_uv(low["v"], 0.0)
    ## Pallu: from the right hip across the chest, over the left shoulder, hanging down the back.
    a = B.at; sh = a["upperarm_l"]; ch = B.chest; c0, r0 = B.section(wz); c1, r1 = B.section((wz + ch) / 2); c2, r2 = B.section(ch); c3, r3 = B.section(B.hip)
    at = lambda c, r, t, z, k=1.0: np.array([math.cos(t) * float(r(np.array(t))) * k, math.sin(t) * float(r(np.array(t))) * k + c[1], z]); D = math.radians
    top = np.array([sh[0] * .62, sh[1] - .005, sh[2] + .055 * H])
    path = [at(c3, r3, D(20), B.hip + .06 * H), at(c3, r3, D(100), B.hip + .06 * H), at(c0, r0, D(180), wz - .035 * H), at(c0, r0, D(228), wz + .035 * H), at(c1, r1, D(260), (wz + ch) / 2 + .035 * H),
            at(c2, r2, D(286), ch + .012 * H), at(c2, r2, D(302), ch + .095 * H, .95), top, at(c2, r2, D(58), ch + .080 * H, .98), at(c1, r1, D(64), (wz + ch) / 2, 1.03), at(c3, r3, D(66), B.hip + .03 * H, 1.12), at(c3, r3, D(66), B.hip - .28 * H, 1.22)]
    z = np.array([0, 0, 1.0]); acr = [z, z, z, (.30, .1, .94), (.45, -.1, .88), (.62, -.2, .74), (.85, -.15, .45), (1, .05, -.25), (.95, -.1, .3), (1, 0, .05), (1, 0, 0), (1, 0, 0)]
    wid = [.16, .17, .24, .34, .38, .36, .27, .160, .20, .25, .28, .30]; wid = [k * H for k in wid]
    s = strip(B, path, wid, acr, n=61, m=13, gap=.016, ripple=.007, waves=4)
    s["w"] = nearest_weights(B, s["v"], 15328, 18002, arms=False)
    ## The hanging end follows the back and hip, not one leg.
    pe, sp = B.bones.index("pelvis"), B.bones.index("spine_01"); k = np.clip((B.waist - s["v"][:, 2]) / .12, 0, 1)[:, None] * (s["v"][:, 1:2] > 0.02); q = np.zeros_like(s["w"]); q[:, pe] = .85; q[:, sp] = .15; s["w"] = s["w"] * (1 - k) + q * k
    s = two_sided(s); n = len(low["v"])
    return dict(v=np.r_[low["v"], s["v"]], f=low["f"] + [[i + n for i in q] for q in s["f"]], w=np.r_[low["w"], s["w"]], uv2=np.r_[low["uv2"], s["uv2"]], edge=np.r_[low["v"][:, 2] - low["v"][:, 2].min(), s["edge"]],
                part=np.r_[np.zeros(len(low["f"]), int), s["part"]], length=s["length"], grid=s["grid"])


def dupatta(B, o):
    H = B.h / 1.7; a = B.at; ch = B.chest; c2, r2 = B.section(ch); c1, r1 = B.section((B.waist + ch) / 2); sh = a["upperarm_l"]; D = math.radians; f = o.get("_over")
    at = lambda c, r, t, z, k=1.0: np.array([math.cos(t) * float(r(np.array(t))) * k, math.sin(t) * float(r(np.array(t))) * k + c[1], z])
    L = [at(c1, r1, D(62), B.waist - .03 * H, 1.14), at(c1, r1, D(62), (B.waist + ch) / 2, 1.10), at(c2, r2, D(60), ch + .06 * H, 1.02), np.array([sh[0] * .60, sh[1] - .002, sh[2] + .058 * H]), at(c2, r2, D(308), ch + .105 * H, .96), at(c2, r2, D(292), ch + .045 * H, 1.04)]
    R = [p * [-1, 1, 1] for p in L[::-1]]; path = L + [at(c2, r2, D(270), ch + .018 * H, 1.06)] + R
    x = (1, 0, 0); acr = [x, x, (.95, 0, .2), (1, .1, -.3), (.8, -.1, .6), (.35, -.2, .9), (0, -.25, .97), (-.35, -.2, .9), (-.8, -.1, .6), (-1, .1, -.3), (-.95, 0, .2), (-1, 0, 0), (-1, 0, 0)]
    wid = [k * H for k in (.17, .16, .13, .10, .11, .11, .11, .11, .11, .10, .13, .16, .17)]
    s = strip(B, path, wid, acr, n=61, m=13, gap=.022, ripple=.008, waves=4, extra=f, ends=True); s["w"] = nearest_weights(B, s["v"], 15328, 18002, arms=False); s = two_sided(s); s["width"] = max(wid); return s


def hat_line(B):
    """Height of the lower edge of a cap as a function of y: above the brow in front, lower at the back."""
    ez = B.raw["D"]["eyes"]["v"][:, 2].mean(); H = B.h / 1.7; c, _ = B.section(ez + .050 * H); return lambda y: ez + .046 * H - (y - c[1]) * .16


def head_ring(B, t):
    H = B.h / 1.7; line = hat_line(B); _, r = B.section(line(0) + .012 * H, .010); R = r(t); return (R + np.roll(R, 1) + np.roll(R, -1)) / 3


def under_cap(B, v):
    """Hair that would stand out of the cap lies flat inside it."""
    H = B.h / 1.7; line = hat_line(B); c, _ = B.section(line(0) + .012 * H, .010); t = np.linspace(-np.pi, np.pi, 33); R = head_ring(B, t[:-1]); R = np.r_[R, R[0]] + .007 * H; v = v.copy(); a = np.arctan2(v[:, 1] - c[1], v[:, 0]); d = np.hypot(v[:, 0], v[:, 1] - c[1]); lim = line(v[:, 1]); up = v[:, 2] > lim - .004 * H
    k = np.where(up, np.minimum(1, np.interp(a, t, R) / np.maximum(d, 1e-6)), 1); v[:, 0] *= k; v[:, 1] = c[1] + (v[:, 1] - c[1]) * k; v[:, 2] = np.where(up, np.minimum(v[:, 2], lim + .045 * H), v[:, 2]); return v


def belt(B, n=36):
    """A leather belt over the waistband. Part 1 is the buckle."""
    H = B.h / 1.7; z0 = B.waist - .013 * H; c, r = B.section(z0); t = np.linspace(-np.pi, np.pi, n, endpoint=False); R = r(t)
    for i, a in enumerate(t):
        d = Vector((math.cos(a), math.sin(a), 0))
        for dz in (-.018, -.009, 0, .009, .018):
            h = B.under.ray_cast(Vector((0, c[1], z0 + dz * H)) + d * .5, -d, .5)
            if h[0] is not None: R[i] = max(R[i], .5 - h[3])
    R = np.maximum(R, np.maximum(np.roll(R, 1), np.roll(R, -1)) - .002); R = (np.roll(R, 1) + np.roll(R, -1) + 2 * R) / 4; V = []; uv = []
    for k, (d, z) in enumerate(((-.003, -.020), (.006, -.019), (.006, .019), (-.003, .020))): q = R + d * H; V.append(np.stack([np.cos(t) * q, np.sin(t) * q + c[1], np.full(n, z0 + z * H)], 1)); uv.append(np.stack([t * .15, np.full(n, k * .014)], 1))
    f = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j] for i in range(3) for j in range(n)]; V = np.concatenate(V); uv = np.concatenate(uv); part = [0] * len(f)
    y = c[1] - np.interp(-np.pi / 2, t, R) - .0095 * H; b = len(V); bx = [(-.026, -.023), (.026, -.023), (.026, .023), (-.026, .023)]; V = np.r_[V, [[x * H, y, z0 + z * H] for x, z in bx], [[x * H * 1.05, y + .008, z0 + z * H * 1.05] for x, z in bx]]; uv = np.r_[uv, [[.6 + x, .1 + z] for x, z in bx], [[.6 + x * 1.2, .1 + z * 1.2] for x, z in bx]]
    f += [[b, b + 1, b + 2, b + 3]] + [[b + i, b + 4 + i, b + 4 + (i + 1) % 4, b + (i + 1) % 4] for i in range(4)]; part += [1] * 5; return dict(v=V, f=f, w=nearest_weights(B, V, arms=False), part=np.array(part), uv2=uv)


def topi(B, n=32):
    """A plain peaked cap: band, flared crown and a short peak. Part 0 cloth, 1 band, 2 peak."""
    H = B.h / 1.7; line = hat_line(B); c, r = B.section(line(0) + .012 * H, .010); t = np.linspace(-np.pi, np.pi, n, endpoint=False); R = head_ring(B, t) + .013 * H
    rows = [(-.006, 1.0, .010), (.0, 1.0, .0), (.002, 1.0, .040), (.022, 1.0, .060), (.025, 1.0, .068), (.012, 1.0, .078), (-.012, .62, .084), (-.02, .25, .086)]; V = []; uv = []; s = 0.0; last = None
    for d, k, z in rows:
        q = (R + d * H) * k; x, y = np.cos(t) * q, np.sin(t) * q + c[1]; fr = np.clip(-np.sin(t), 0, 1) * (z > .05) * .014 * H; P = np.stack([x, y, line(y) + z * H + fr], 1); s += 0 if last is None else np.linalg.norm(P - last, axis=1).mean(); last = P; V.append(P); uv.append(np.stack([t * .10, np.full(n, s)], 1))
    m = len(rows); f = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j] for i in range(m - 1) for j in range(n)]; part = [1 if i == 1 else 0 for i in range(m - 1) for j in range(n)]
    V = np.concatenate(V + [[[0, V[-1][:, 1].mean(), V[-1][:, 2].mean() + .001]]]); uv = np.concatenate(uv + [[[0, s + .02]]]); f += [[(m - 1) * n + j, (m - 1) * n + (j + 1) % n, len(V) - 1] for j in range(n)]; part += [0] * n
    ## The peak: a crescent in front (-y), turned down.
    a = np.linspace(-np.pi / 2 - 1.12, -np.pi / 2 + 1.12, 15); base = np.interp(a, np.r_[t, np.pi], np.r_[R, R[0]]); b = len(V); P = []; U = []
    for k, dz, dn in ((-.002, .004, 0), (.5, -.010, 0), (1.0, -.026, 0), (1.0, -.029, 0), (.5, -.014, 0), (-.002, .000, 0)):
        w = .058 * H * np.maximum(0, np.cos((a + np.pi / 2) / 1.12 * np.pi / 2)) ** .55; q = base + w * k; x, y = np.cos(a) * q, np.sin(a) * q + c[1]; P.append(np.stack([x, y, line(np.sin(a) * base + c[1]) + dz * H * (w / (.058 * H) if k > 0 else 1)], 1)); U.append(np.stack([.75 + a * .10, np.full(15, .05 + .05 * len(U))], 1))
    V = np.r_[V, np.concatenate(P)]; uv = np.r_[uv, np.concatenate(U)]; g = [[b + i * 15 + j, b + (i + 1) * 15 + j, b + (i + 1) * 15 + j + 1, b + i * 15 + j + 1] for i in range(5) for j in range(14)]; f += g; part += [2] * len(g)
    v = np.array(V); ctr = np.array([0, c[1], line(c[1]) + .04]); q = f[n * 3]; nn = np.cross(v[q[1]] - v[q[0]], v[q[2]] - v[q[0]])
    if nn @ (v[q].mean(0) - ctr) < 0: f[:-len(g)] = [z[::-1] for z in f[:-len(g)]]
    q = f[-len(g) + 7]; nn = np.cross(v[q[1]] - v[q[0]], v[q[2]] - v[q[0]])
    if nn[2] < 0: f[-len(g):] = [z[::-1] for z in f[-len(g):]]
    w = np.zeros((len(v), len(B.bones))); w[:, B.bones.index("head")] = 1; return dict(v=v, f=f, w=w, part=np.array(part), uv2=uv)


def sandals(B):
    """A sole shaped by the foot outline, with a toe strap and a cross strap."""
    out = dict(v=[], f=[], w=[], part=[]); n = 0
    for s in "lr":
        fb, bb = B.bones.index("foot_" + s), B.bones.index("ball_" + s); k = B.v[:13380]; m = (B.w[:13380, fb] + B.w[:13380, bb] > .5) & (k[:, 2] < .030); q = k[m]
        h = q[ConvexHull(q[:, :2]).vertices][:, :2]; c = h.mean(0); t = np.linspace(0, 2 * np.pi, 25)[:-1]; e = np.roll(h, -1, 0) - h
        R = []
        for a in t:
            d = np.array([math.cos(a), math.sin(a)]); den = d[0] * e[:, 1] - d[1] * e[:, 0]; den = np.where(np.abs(den) < 1e-9, 1e-9, den); p = h - c
            u = (p[:, 0] * e[:, 1] - p[:, 1] * e[:, 0]) / den; w = (p[:, 0] * d[1] - p[:, 1] * d[0]) / den; R.append(u[(u > 0) & (w > -1e-6) & (w < 1 + 1e-6)].max())
        R = np.array(R) + .006; ring = lambda r, z: np.c_[c[0] + np.cos(t) * r, c[1] + np.sin(t) * r, np.full(24, z)]
        lift = .016      # the whole foot is raised by the sole later, in build.py
        V = np.r_[ring(R - .003, -lift), ring(R, -lift + .004), ring(R, -.002), ring(R - .004, .001), [[c[0], c[1], -lift]], [[c[0], c[1], .001]]]; F = []
        for r in range(3): F += [[r * 24 + i, r * 24 + (i + 1) % 24, (r + 1) * 24 + (i + 1) % 24, (r + 1) * 24 + i] for i in range(24)]
        F += [[96, (i + 1) % 24, i] for i in range(24)] + [[97, 72 + i, 72 + (i + 1) % 24] for i in range(24)]; pt = [0] * 72 + [0] * 24 + [2] * 24
        ## Straps are bands over the top of the foot.
        toe = q[:, 1].min(); heel = q[:, 1].max(); ln = heel - toe
        for y0, w_, tilt in ((toe + ln * .26, .030, .012), (toe + ln * .47, .026, -.010)):
            nn = 11; P = []
            for i in range(nn):
                a = math.pi * i / (nn - 1)
                for j in (-.5, .5):
                    y = y0 + j * w_ + tilt * math.cos(a) * (1 if s == "l" else -1); o_ = Vector((c[0] + math.cos(a) * .12, y, .012 + math.sin(a) * .14)); d = Vector((c[0], y, .012)) - o_
                    hit = B.skin.ray_cast(o_, d.normalized(), .2); P.append(np.array(hit[0]) + np.array(hit[1]) * .0028 if hit[0] is not None else np.array(d + o_))
            b = len(V); V = np.r_[V, P]; g = [[b + 2 * i, b + 2 * i + 1, b + 2 * i + 3, b + 2 * i + 2] for i in range(nn - 1)]
            x = V[g[5]]; 
            if np.cross(x[1] - x[0], x[2] - x[0])[2] < 0: g = [z[::-1] for z in g]
            F += g; pt += [1] * len(g)
        W = np.zeros((len(V), len(B.bones))); k_ = np.clip((V[:, 1] - (toe + ln * .30)) / (ln * .10), 0, 1); W[:, fb] = k_; W[:, bb] = 1 - k_
        out["v"].append(V); out["f"] += [[i + n for i in z] for z in F]; out["w"].append(W); out["part"] += pt; n += len(V)
    return dict(v=np.concatenate(out["v"]), f=out["f"], w=np.concatenate(out["w"]), part=np.array(out["part"]))
