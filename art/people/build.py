"""Stage 2: dresses the raw person, reduces it to three detail levels, bakes one texture set and writes the GLB.
Usage: python3 build.py <raw folder> <output folder> <work folder> <id> [...]   Texture size: 1024."""
import json, math, os, sys, time
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import bpy
import numpy as np
from PIL import Image
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from scipy.ndimage import distance_transform_edt, gaussian_filter
from scipy.spatial import cKDTree
import fabric as F
import garments as G
import hair as Hr
import meshes as Q
import mpfb
from spec import BY_ID

SIZE = 1024
UNDER = ("trousers", "jeans", "pyjama", "salwar", "leggings", "blouse")
## Triangles for each piece on the near level. The body is split into its visible parts.
BUDGET = dict(head=2900, arm=520, foot=170, other=90, shirt=1750, tee=1450, kurta=1900, kameez=1900, kurti=1850, blouse=650, trousers=900, jeans=900, pyjama=900, salwar=950, leggings=650,
              saree=1500, pallu=720, dupatta=720, sandals=300, shoes=620, hair=1500, cap=1250, eyes=170, brows=150, lashes=170, beard=420, moustache=130, topi=560, belt=240)
DENSITY = dict(head=2.1, arm=.95, foot=.8, other=.5, shoes=.75, sandals=.6, eyes=2.6, brows=1.5, lashes=1.1, hair=.95, cap=1.0, beard=1.2, moustache=1.9, saree=.56, pallu=.66, dupatta=.60, topi=.9, belt=.6)


class Piece:
    def __init__(s, name, kind, v, f, w, uv=None, part=None, tex=None, layer=0, edge=None, shapes=None, **k):
        s.name, s.kind, s.v, s.w, s.tex, s.layer, s.info = name, kind, np.asarray(v, float), w, tex or {}, layer, k
        s.f = f; s.part = np.zeros(len(f), int) if part is None else np.asarray(part); s.uv = uv; s.edge = np.ones(len(v)) if edge is None else np.asarray(edge, float); s.shapes = shapes or {}


def corners(f, uv2, wrap=None):
    """Per-vertex map to per-corner map; repairs faces that cross the seam of a round map."""
    o = []
    for q in f:
        c = uv2[q].copy()
        if wrap and np.ptp(c[:, 0]) > wrap / 2: c[:, 0] = np.where(c[:, 0] < c[:, 0].max() - wrap / 2, c[:, 0] + wrap, c[:, 0])
        o.append(c)
    return o


def hidden(P, v, f, cover, reach=.05, margin=2):
    """Faces that lie under other cloth, except a rim of `margin` rings that stays for movement."""
    n = Q.normals(v, np.array([q[:3] for q in f])); bad = np.zeros(len(v), bool)
    for i, p in enumerate(v):
        o = Vector(p); d = Vector(n[i]); h = cover.ray_cast(o + d * .0004, d, reach if np.isscalar(reach) else reach[i]); bad[i] = h[0] is not None
    for _ in range(margin):
        s = np.zeros(len(v), bool)
        for q in f:
            if not all(bad[i] for i in q): s[list(q)] = True
        bad &= ~s
    return np.array([all(bad[i] for i in q) for q in f])


def dress(raw):
    P = raw["P"]; B = G.Body(raw); D = raw["D"]; out = []; tops = []; nb = len(B.bones)
    for n, d in D.items():
        if n.startswith("shoes") or "flat" in n:
            B.wear(d["v"], d["f"]); out.append(Piece(n, "shoes", d["v"], d["f"], d["w"], d["uv"], tex=raw["tex"][n]))
    names = [w for w, _ in P["wear"]]; tuck = any(o.get("tuck") for _, o in P["wear"]); pants_open = any(w in ("shirt", "tee", "kurta", "kameez", "kurti") for w in names) and not tuck
    def order(q): return (q[0] in ("belt", "topi"), q[0] == "sandals", q[0] in ("dupatta", "saree"), (q[0] in UNDER) if tuck else (q[0] not in UNDER))
    for w, o in sorted(P["wear"], key=order):
        if w in D: continue
        o = dict(o, over=tuck); t = time.time()
        try: g = G.make(B, w, o)
        except RuntimeError as e: print("  retry", w, e); o["frames"] = 10; g = G.make(B, w, o)
        if w == "saree": uv = corners(g["f"], g["uv2"], .17 * 2 * math.pi)
        elif w in ("topi", "belt"): uv = corners(g["f"], g["uv2"], {"topi": .20, "belt": .30}[w] * math.pi)
        elif "uv2" in g: uv = corners(g["f"], g["uv2"])
        else: uv = None
        p = Piece(w, "sandals" if w == "sandals" else w, g["v"], g["f"], g["w"], uv, g.get("part"), edge=g.get("edge"), opt=o, rim=g.get("rim"), length=g.get("length"), grid=g.get("grid"))
        if w == "saree":      # the skirt and the hanging end are reduced in different ways
            k = p.part > 0; q = Piece("saree", "pallu", p.v, [a for a, z in zip(p.f, k) if z], p.w, [a for a, z in zip(uv, k) if z], p.part[k], edge=p.edge, opt=o, length=p.info["length"], grid=p.info["grid"]); out.append(q); p.f = [a for a, z in zip(p.f, k) if not z]; p.uv = [a for a, z in zip(uv, k) if not z]; p.part = p.part[~k]; p.info["grid"] = None
        out.append(p)
        if w not in ("sandals", "topi", "belt"): B.wear(g["v"], g["f"])
        print("  made", w, len(g["f"]), "%.1f s" % (time.time() - t), flush=True)
    ## Hair and face hair.
    st, col, _ = P["hair"]
    if "topi" in names and "hair" in D: d = D["hair"]; lim = G.hat_line(B); ok = [d["v"][q][:, 2].min() < lim(d["v"][q][:, 1].mean()) + .010 for q in d["f"]]; d["v"] = G.under_cap(B, d["v"]); d["f"] = [q for q, k in zip(d["f"], ok) if k]; d["uv"] = [q for q, k in zip(d["uv"], ok) if k]
    if "hair" in D:
        d = D["hair"]
        if P["sex"] == "m":      # no long sideburns
            ez = D["eyes"]["v"][:, 2].mean(); c = [d["v"][q].mean(0) for q in d["f"]]; ok = [not (q[2] < ez - .016 * B.h / 1.7 and q[1] < B.at["head"][1] + .008) for q in c]; d["f"] = [q for q, k in zip(d["f"], ok) if k]; d["uv"] = [q for q, k in zip(d["uv"], ok) if k]
        out.append(Piece("hair", "hair", d["v"], d["f"], d["w"], d["uv"], tex=raw["tex"]["hair"], layer=1))
    else: g = Hr.style(B, st); out.append(Piece("cap", "cap", g["v"], g["f"], g["w"], corners(g["f"], g["uv2"] * [.9, .30] if False else g["uv2"], 1.0), g["part"], layer=1, edge=g["edge"]))
    if "topi" in names and out[-1].kind == "cap":      # nothing of the hair stands above the edge of a cap
        q = out[-1]; lim = G.hat_line(B); ok = [q.v[a][:, 2].min() < lim(q.v[a][:, 1].mean()) + .010 for a in q.f]; q.v = G.under_cap(B, q.v); q.f = [a for a, k in zip(q.f, ok) if k]; q.uv = [a for a, k in zip(q.uv, ok) if k]; q.part = q.part[np.array(ok)]
    d = D["eyes"]; out.append(Piece("eyes", "eyes", d["v"], d["f"], d["w"], d["uv"], tex=raw["tex"]["eyes"]))
    ## The skin that can be seen.
    b = D["body"]; vis = [i for i, q in enumerate(b["f"]) if max(q) < 13380]; f = [b["f"][i] for i in vis]; uv = [b["uv"][i] for i in vis]; V, W = b["v"][:13380], b["w"][:13380]
    cov = BVHTree.FromPolygons([Vector(p) for p in B.under_v], B.under_f); long_ = any(q.kind in ("saree", "kameez", "kurta", "kurti") for q in out); leg = W[:, [i for i, k in enumerate(B.bones) if k.startswith(("thigh", "calf", "pelvis"))]].sum(1)
    h = hidden(P, V, f, cov, np.where((leg > .6) & long_, .45, .05)); hd = B.bones.index("head")
    f = [q for q, k in zip(f, h) if not k]; uv = [q for q, k in zip(uv, h) if not k]; t, _ = Q.tri(f); c = Q.components(t, len(V)); label = {}
    for i in np.unique(c[t[:, 0]]):
        m = c == i; z = W[m].sum(0); k = B.bones[z.argmax()]
        size = (c[t[:, 0]] == i).sum()
        label[i] = "head" if z[hd] > 200 else "arm" if k.startswith(("lowerarm", "hand", "upperarm", "thumb", "index", "middle", "ring", "pinky")) and size > 200 else "foot" if k.startswith(("foot", "ball")) and size > 100 else "other" if size > 60 and "hand" not in k else None
    for i, k in label.items():
        if k is None: continue
        s = [j for j, q in enumerate(f) if c[q[0]] == i]
        out.append(Piece("body", k, V, [f[j] for j in s], W, [uv[j] for j in s], tex=raw["tex"]["body"], shapes={n: q[:13380] for n, q in b["shapes"].items()} if k == "head" else None))
    long_ = any(q.kind in ("kameez", "kurta", "kurti") for q in out)
    for p in out:      # inner cloth below outer cloth goes too
        if p.kind in UNDER or (tuck and p.kind == "shirt"):
            o = [q for q in out if q is not p and q.layer == 0 and q.kind not in ("shoes", "sandals", "body", "head", "arm", "foot", "other", "eyes") and q.name != p.name]
            if not o: continue
            n = 0; v = []; ff = []
            for q in o: v.append(q.v); ff += [[i + n for i in z] for z in q.f]; n += len(q.v)
            k = hidden(P, p.v, p.f, BVHTree.FromPolygons([Vector(a) for a in np.concatenate(v)], ff), .13 if not long_ else .32, 3); p.f = [a for a, z in zip(p.f, k) if not z]; p.part = p.part[~k]
            if p.uv is not None: p.uv = [a for a, z in zip(p.uv, k) if not z]
    return B, out


def compact(p):
    u = sorted({i for q in p.f for i in q}); m = {i: k for k, i in enumerate(u)}; p.f = [[m[i] for i in q] for q in p.f]; p.v, p.w, p.edge = p.v[u], p.w[u], p.edge[u]; p.shapes = {k: s[u] for k, s in p.shapes.items()}


def panel_labels(B, p, v, t):
    """Which cloth panel a triangle belongs to, as a tailor would cut it."""
    c = v[t].mean(1); w = p.lowsurf(c, p.w)[0] if len(c) else np.zeros((0, len(B.bones))); names = B.bones; arm = [i for i, n in enumerate(names) if n.startswith(("upperarm", "lowerarm", "hand"))]; L = np.zeros(len(t), int); a = w[:, arm].sum(1)
    legs = p.kind in ("trousers", "jeans", "pyjama", "salwar", "leggings"); mid = {}
    for i, q in enumerate(c):
        s = "l" if q[0] > 0 else "r"
        if a[i] > .5 and not legs:
            u, l, h = B.at["upperarm_" + s], B.at["lowerarm_" + s], B.at["hand_" + s]; e = (u, l) if abs(q[0]) < abs(l[0]) else (l, h); k = (abs(q[0]) - abs(e[0][0])) / max(abs(e[1][0]) - abs(e[0][0]), 1e-6); y = e[0][1] + (e[1][1] - e[0][1]) * k
            L[i] = 2 + (s == "r") * 2 + (q[1] > y)
        elif legs and q[2] < B.crotch + .02:
            u, l, h = B.at["thigh_" + s], B.at["calf_" + s], B.at["foot_" + s]; e = (u, l) if q[2] > l[2] else (l, h); k = (e[0][2] - q[2]) / (e[0][2] - e[1][2]); y = e[0][1] + (e[1][1] - e[0][1]) * k; L[i] = 10 + (s == "r") * 2 + (q[1] > y)
        else:
            z = round(q[2] / .02) * .02
            if z not in mid: mid[z] = B.section(min(max(z, .08), B.at["clavicle_l"][2]))[0][1]
            L[i] = (q[1] > mid[z]) + ((10 + (s == "r") * 2) if legs else 0)
    return L + 100 * (p.lowpart > 0)


def reduce(B, p, target, unwrap=True):
    keep = None
    if p.info.get("grid"): return regrid(p, *BAND[0])
    if p.kind == "head":
        hz = B.at["head"][2]; c = p.v; k = (c[:, 1] < B.at["head"][1] - .02) & (c[:, 2] > B.mouth - .03) & (c[:, 2] < B.mouth + .10); e = p.shapes["blink"]; m = np.linalg.norm(e, axis=1)
        eye = cKDTree(p.v[m > .12 * m.max()]).query(p.v)[0] < .016; lip = (np.abs(c[:, 2] - B.mouth) < .014) & (np.abs(c[:, 0]) < .034) & (c[:, 1] < c[(np.abs(c[:, 2] - B.mouth) < .02)][:, 1].min() + .030)
        keep = np.where(eye | lip, .93, np.where(k, .62, .12))
    t, src, uv = Q.tri(p.f, p.uv) if p.uv is not None else (*Q.tri(p.f), None)
    v, t, uv, part = Q.decimate(p.v, t, uv, p.part[src], target, keep); return v, t, uv, part


def regrid(p, rows, cols):
    """A cloth band stays a clean grid on every detail level, so its borders stay straight."""
    n, m = p.info["grid"]; I, J = np.linspace(0, n - 1, rows).round().astype(int), np.linspace(0, m - 1, cols).round().astype(int); one = n * m; k = np.array([[i * m + j for j in J] for i in I]); f = [(k[i, j], k[i, j + 1], k[i + 1, j + 1], k[i + 1, j]) for i in range(rows - 1) for j in range(cols - 1)]
    flat = {}
    for q, c in zip(p.f, p.uv): flat.update({a: tuple(b) for a, b in zip(q, c)})
    flip = tuple(p.f[0]) != (0, 1, m + 1, m); f = [q[::-1] for q in f] if flip else f; f = f + [tuple(a + one for a in q[::-1]) for q in f]; t, src, uv = Q.tri(f, [[flat[a] for a in q] for q in f]); u, inv = np.unique(t, return_inverse=True)
    return p.v[u], inv.reshape(-1, 3), uv, np.where(src < len(f) // 2, 1, 3)


def lookup(tex, uv):
    h, w = tex.shape[:2]; x = np.mod(uv[..., 0], 1) * w - .5; y = (1 - np.mod(uv[..., 1], 1)) * h - .5; x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int); a, b = (x - x0)[..., None], (y - y0)[..., None]
    g = lambda i, j: tex[np.clip(j, 0, h - 1), np.mod(i, w)]; return (g(x0, y0) * (1 - a) + g(x0 + 1, y0) * a) * (1 - b) + (g(x0, y0 + 1) * (1 - a) + g(x0 + 1, y0 + 1) * a) * b


def load(path, texel_ratio=1.0):
    im = Image.open(path).convert("RGBA"); k = max(1.0, texel_ratio)
    if k > 1.05: im = im.resize((max(4, int(im.width / k)), max(4, int(im.height / k))), Image.LANCZOS)
    return np.asarray(im, float) / 255


def build(id, rawdir, out, work):
    T0 = time.time(); P = BY_ID[id]; raw = np.load(f"{rawdir}/{id}.npy", allow_pickle=True).item(); raw["P"] = P
    bpy.ops.wm.read_factory_settings(use_empty=True); raw["tex"]["eyes"] = dict(diffus=f"{mpfb.ASSETS}/eyes/materials/brown_eye.png"); print("PERSON", id, flush=True)
    cache = f"{work}/{id}.dressed.npy"
    if os.path.exists(cache) and os.environ.get("REUSE"): B, pieces = None, None; pieces = np.load(cache, allow_pickle=True).item()["p"]; B = G.Body(raw)
    else: B, pieces = dress(raw); np.save(cache, dict(p=pieces), allow_pickle=True)
    for p in pieces: compact(p)
    ## Near level first: it owns the texture layout. The other levels are reduced from it and keep its map.
    low = []
    for p in pieces:
        t0, _ = Q.tri(p.f); p.hisurf = p.lowsurf = Q.Surface(p.v, t0); p.hit = t0; v, t, uv, part = reduce(B, p, BUDGET[p.kind]); p.lowpart = part
        if uv is None:
            p.label = panel_labels(B, p, v, t); up = v[:, 2] - .35 * 0; z = p.lowsurf(v, p.w)[0]; arm = z[:, [i for i, n in enumerate(B.bones) if n.startswith(("upperarm", "lowerarm", "hand"))]].sum(1)
            up = np.where(arm > .5, -np.abs(v[:, 0]) * 1.4, v[:, 2]) if p.kind not in ("trousers", "jeans", "pyjama", "salwar", "leggings") else v[:, 2]; uv = Q.unwrap(v, t, p.label, up)
        p.lod = [dict(v=v, t=t, src=uv, part=part)]; low.append(p)
    ## Atlas: one rectangle for each island, bigger for the face than for a trouser leg.
    rects = []; own = []
    for p in low:
        L = p.lod[0]; I = Q.islands(L["src"], L["t"]); L["isl"] = I; p.place = {}; a = np.linalg.norm(np.cross(L["v"][L["t"][:, 1]] - L["v"][L["t"][:, 0]], L["v"][L["t"][:, 2]] - L["v"][L["t"][:, 0]]), axis=1); e1, e2 = L["src"][:, 1] - L["src"][:, 0], L["src"][:, 2] - L["src"][:, 0]; b = np.abs(e1[:, 0] * e2[:, 1] - e1[:, 1] * e2[:, 0]); seen = []
        for i in range(I.max() + 1):
            m = I == i; q = L["src"][m].reshape(-1, 2); lo, hi = q.min(0), q.max(0)
            if (hi - lo).min() < 1e-6 or b[m].sum() < 1e-12: p.place[i] = None; continue
            j = next((r for r, l_, h_ in seen if np.abs(np.r_[lo - l_, hi - h_]).max() < .02 * (hi - lo).max()), None)
            if j is None: k = math.sqrt(a[m].sum() / b[m].sum()) * DENSITY.get(p.kind, .52) * (.22 if p.kind == "head" and a[m].sum() < .25 * a.sum() else 1); j = len(rects); rects.append(((hi - lo)[0] * k, (hi - lo)[1] * k)); own.append((p, i, lo, k)); seen.append((j, lo, hi))
            p.place[i] = j
    s, pos = Q.pack(rects, SIZE); used = sum(r[0] * r[1] for r in rects) * s * s / SIZE ** 2; print("  atlas: %d islands, %.0f px per metre on the face, %.0f%% used" % (len(rects), s * DENSITY["head"], used * 100))
    def to_atlas(p, uv, isl):
        o = np.zeros_like(uv)
        for i in np.unique(isl):
            j = p.place.get(i); m = isl == i
            if j is None: continue
            _, _, l0, k = own[j]; x, y, turn = pos[j]; q = (uv[m] - l0) * k * s
            if turn: q = np.stack([q[..., 1], rects[j][0] * s - q[..., 0]], -1)
            o[m] = np.stack([(x + q[..., 0]) / SIZE, 1 - (y + (rects[j][1 if not turn else 0] * s - q[..., 1])) / SIZE], -1)
        return o
    for p in low: L = p.lod[0]; L["uv"] = to_atlas(p, L["src"], L["isl"]); p.atlas = to_atlas; p.ppm = s * DENSITY.get(p.kind, .52)
    h = next(p for p in low if p.kind == "head"); hp = next(p for p in low if p.kind in ("hair", "cap")); ht, _ = Q.tri(hp.f); hb = BVHTree.FromPolygons([Vector(q) for q in hp.v], [tuple(map(int, q)) for q in ht]); hn = Q.normals(h.v, h.hit)
    ta = load(hp.tex["diffus"], 1.5) if hp.tex else None; _, _, huv = Q.tri(hp.f, hp.uv)
    def covered(q, n):      # is there solid hair above this spot, not only the clear part of a hair card?
        r = hb.ray_cast(Vector(q) - Vector(n) * .010, Vector(n), .045)
        if r[0] is None: return 0.0
        k = hp.v[ht[r[2]]]; e = np.linalg.lstsq(np.c_[k[1] - k[0], k[2] - k[0]], np.array(r[0]) - k[0], rcond=None)[0]; b = np.array([1 - e.sum(), *e])
        return float(b @ hp.edge[ht[r[2]]]) if ta is None else float(lookup(ta, (b @ huv[r[2]])[None])[0, 3])
    B.covered = covered
    normal, ao = bake(low, work, id); paint(B, P, raw, low, normal, ao, out, id)
    levels(B, low); export(B, P, low, out, id)
    for p in low: p.hisurf = p.lowsurf = p.atlas = None
    print("  done in %.0f s" % (time.time() - T0), flush=True)


def bake(low, work, id):
    """Cycles: folds of the detailed mesh as a normal map, and ambient occlusion of the whole dressed person."""
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 1; sc.cycles.use_denoising = False; imgs = []
    for n in ("normal", "ao"): i = bpy.data.images.new(n, SIZE, SIZE, alpha=False, float_buffer=True); i.colorspace_settings.name = "Non-Color"; i.generated_color = (.5, .5, 1, 1) if n == "normal" else (1, 1, 1, 1); imgs.append(i)
    mat = bpy.data.materials.new("bake"); nt = mat.node_tree; node = nt.nodes.new("ShaderNodeTexImage"); nt.nodes.active = node
    objs = []; b = sc.render.bake
    for p in low:
        L = p.lod[0]; m = L["part"] != 3; o = Q.to_object(L["v"], L["t"][m], L["uv"][m], name="low_" + p.name); o.data.materials.append(mat); objs.append(o)
    node.image = imgs[0]; b.margin = 0; b.use_clear = False
    for p, o in zip(low, objs):
        if p.kind in ("eyes", "brows", "lashes", "hair", "beard", "moustache", "cap"): continue
        for q in objs: q.hide_render = q is not o
        hi = Q.to_object(p.v, p.hit, name="hi"); bpy.ops.object.select_all(action="DESELECT"); hi.select_set(True); o.select_set(True); bpy.context.view_layer.objects.active = o
        b.use_selected_to_active = True; b.cage_extrusion = .006 if p.kind in ("head", "arm", "foot") else .012; b.max_ray_distance = .03; bpy.ops.object.bake(type="NORMAL"); bpy.data.objects.remove(hi)
    node.image = imgs[1]; b.use_selected_to_active = False; sc.cycles.samples = 24; w = bpy.data.worlds.new("w"); sc.world = w; w.light_settings.distance = .16
    for q in objs: q.hide_render = False
    ## Transparent hair cards would darken the face as solid sheets, so they stay out.
    for p, o in zip(low, objs):
        if p.kind in ("lashes", "hair", "beard"): o.hide_render = True
    bpy.ops.object.select_all(action="DESELECT")
    for p, o in zip(low, objs):
        if p.kind in ("lashes", "hair", "beard"): continue
        o.select_set(True); bpy.context.view_layer.objects.active = o
    bpy.ops.object.bake(type="AO"); r = []
    for i in imgs: q = np.zeros(SIZE * SIZE * 4, np.float32); i.pixels.foreach_get(q); r.append(q.reshape(SIZE, SIZE, 4)[::-1, :, :3].astype(float))
    for o in objs: bpy.data.objects.remove(o)
    return r


def smoothstep(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def paint(B, P, raw, low, normal, ao, out, id):
    """Fills the texture set. albedo: rgb colour, alpha = how much the game may tint (cloth, skin) or coverage (hair). nr: normal xy, roughness."""
    H = B.h / 1.7; alb = np.zeros((SIZE, SIZE, 3)) + .4; alpha = np.zeros((SIZE, SIZE)); rough = np.full((SIZE, SIZE), .85); height = np.zeros((SIZE, SIZE)); hk = np.zeros((SIZE, SIZE)); full = np.zeros((SIZE, SIZE), bool); fold = full.copy(); hc = F.HAIR[P["hair"][1]]; warm = ao[..., 0]
    warm = np.where(np.isfinite(warm), warm, 1)
    for p in low:
        L = p.lod[0]; v, t = L["v"], L["t"]; n = Q.normals(v, t); e = p.hisurf(v, p.edge)[0]; mask_t = np.array([p.place.get(i) is not None for i in L["isl"]]) & (L["part"] != 3)
        vals = np.concatenate([v[t], n[t], L["src"], e[t][..., None], np.repeat(L["part"][:, None, None], 3, 1).astype(float)], -1)[mask_t]
        A, idx = Q.raster(L["uv"][mask_t], vals, SIZE); m = idx >= 0
        if not m.any(): continue
        full |= m; pos, nrm, suv, ed, part = A[m][:, :3], A[m][:, 3:6], A[m][:, 6:8], A[m][:, 8], np.round(A[m][:, 9]); x, y, z = pos.T; o = warm[m]; col = None; al = np.zeros(m.sum()); ro = np.full(m.sum(), .85); hg = np.zeros(m.sum()); k_ao = .75
        k = p.kind; opt = p.info.get("opt", {})
        if k in ("head", "arm", "foot", "other"):
            raw["mask"] = np.nonzero(m); raw["ppm"] = p.ppm; col, ro, hg = skin(B, P, raw, p, pos, nrm, suv, H, hc); k_ao = .55; scale = 26 if P['age'] > 55 else 13
        elif k == "eyes":
            tx = load(p.tex["diffus"], 4); col = lookup(tx, suv)[:, :3]; g = col.mean(1); white = smoothstep(.50, .75, g) * (col.std(1) < .12); col = np.where(white[:, None] > .2, col * [.90, .875, .845], np.clip(col.mean(1) * 3.6, 0, 1.5)[:, None] ** 1.2 * [.42, .27, .17]); ro[:] = .12; k_ao = .50
        elif k in ("brows", "lashes", "hair", "beard"):
            tx = load(p.tex["diffus"], 1.5); c = lookup(tx, suv); al = c[:, 3]; g = c[:, :3].mean(1); g = g / max(np.average(g, weights=al + 1e-6), 1e-3); hcol = hc if k in ("hair",) else (F.HAIR["black"] if not P.get("grey") else F.HAIR["grey"] if k in ("brows", "beard") else F.HAIR["black"])
            col = F.srgb(F.lin(hcol) * (np.clip(g, .35, 2.4) ** (1.15 if k == "hair" else .8))[:, None]); ro[:] = .56; k_ao = .6
            if k == "hair": col, hg, _ = grey_mix(P, col, suv * .4, hg); hg = g; 
            if k == "brows": al = al
            if k == "lashes": al = al * .85
            scale = 5
        elif k in ("cap", "moustache"): col, al, ro, hg = combed(B, P, p, pos, suv, ed, part, hc, H); k_ao = .65; scale = 9
        elif k == "shoes":
            tx = load(p.tex["diffus"], 3); col = lookup(tx, suv)[:, :3]; ro[:] = .48; k_ao = .8
            if "flat" in p.name: col = np.clip(col * .55 + F.LEATHER["tan"] * .35, 0, 1)
        elif k == "sandals":
            le = F.LEATHER[opt["leather"]]; q = 1 + .10 * F.noise(x, y, .02, 7) + .06 * F.noise(x, y, .006, 8); col = le * q[:, None]; foot = (part == 2); col = np.where(foot[:, None], np.clip(le * 1.25 + .05, 0, 1) * q[:, None], col); ro[:] = .58
        else: col, al, ro, hg = cloth(B, P, p, pos, nrm, suv, ed, part, opt, H); o = np.where((part == 1) & (k in ("pallu", "dupatta")), .94, o); k_ao = .80; scale = 14; fold |= m
        if k not in ('head', 'body', 'eyes', 'hair', 'cap', 'moustache'): o = np.maximum(o, .60)      # cloth lies on cloth: without a floor the folds bake black
        col = col * (1 - k_ao * (1 - o))[:, None]; alb[m] = np.clip(col, 0, 1); alpha[m] = al; rough[m] = ro; height[m] = hg; hk[m] = locals().get("scale", 10) if k != "eyes" else 0
    ## Fine relief from the painted height.
    dy, dx = np.gradient(gaussian_filter(height, .5)); inner = distance_transform_edt(full) > 1.5; d = np.stack([-dx, dy], -1) * (hk * inner * .02)[..., None]
    n = normal[..., :2] * 2 - 1; n = n * np.where(fold, 1.7, 1.0)[..., None]; bad = ~np.isfinite(n).all(-1) | (np.abs(n).max(-1) > .95); n[bad] = 0; n = np.clip(n + d, -.9, .9); nr = np.concatenate([n * .5 + .5, rough[..., None]], -1)
    _, (i, j) = distance_transform_edt(~full, return_indices=True); alb, nr = alb[i, j], nr[i, j]; far = distance_transform_edt(~full) > 6; alpha = np.where(full, alpha, np.where(far, 0, alpha[i, j]))
    im = lambda a, q: Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save(f"{out}/{id}_{q}.webp", quality=92, method=6, exact=True)
    im(np.concatenate([alb, alpha[..., None]], -1), "albedo"); im(nr, "nr")


def grey_mix(P, col, uv, hg):
    if P["hair"][1] == "salt": q = F.step(F.noise(uv[:, 0], uv[:, 1] * .05, .004, 21) * .8 - .35, .5); col = F.mix(col, F.C(176, 172, 168), q * .75)
    return col, hg, None


def skin(B, P, raw, p, pos, nrm, suv, H, hc):
    x, y, z = pos.T; key = "skinref"; full = load(p.tex["diffus"], 1.0)
    if key not in raw:      # average colour of cheeks and forehead on the source photo
        b = full[int(.40 * full.shape[0]):int(.62 * full.shape[0]), int(.80 * full.shape[1]):int(.95 * full.shape[1]), :3].reshape(-1, 3); q = b.mean(1); raw[key] = F.lin(b[(q > np.quantile(q, .35)) & (q < np.quantile(q, .9))]).mean(0)
    k = max(1.0, full.shape[0] / 2048 * (1.0 if p.kind == "head" else 1.6)); tx = load(p.tex["diffus"], k)[..., :3]; c = lookup(tx, suv); tone = F.lin(np.array(P["tone"]) / 255.0)
    if p.kind in ("arm", "foot"): tone = tone * .92
    col = F.skin_tone(c, raw[key], tone); g = c.mean(1); u, w = suv.T; f1 = F.noise(u, w, .0022, 31); f2 = F.noise(u, w, .011, 32); ro = np.full(len(x), .56); hg = g * 6 + f1 * .35
    if p.kind != "head": return np.clip(col * (1 + .05 * f2[:, None]), 0, 1), ro + .06, hg
    e = p.shapes["blink"]; eye = p.v[np.linalg.norm(e, axis=1) > .3 * np.linalg.norm(e, axis=1).max()]; de = cKDTree(eye).query(pos)[0]; lin = F.lin(col)
    lin = lin * (1 + .020 * f2 + .025 * F.noise(u, w, .03, 33))[:, None]
    lin = lin * (1 - .16 * np.exp(-(de / .013) ** 2))[:, None]      # a little darker around the eyes
    front = y < B.at["head"][1] - .015 * H
    lip = np.exp(-((z - B.mouth) / (.0085 * H)) ** 2) * smoothstep(.030 * H, .020 * H, np.abs(x)) * front * smoothstep(0, .02, (c[:, 0] - c[:, 1]) - (raw[key][0] ** .4545 - raw[key][1] ** .4545) * .8)
    lin = F.mix(lin, lin * ([.84, .72, .70] if P["sex"] == "m" else [1.02, .60, .62]), lip * .8); ro = ro - .10 * lip
    nose = np.exp(-(np.abs(x) / (.016 * H)) ** 2) * front * (z > B.mouth + .012 * H); ro = ro - .07 * nose - .03 * F.noise(u, w, .02, 34)
    ## Beard shadow: jaw, chin and upper lip, never the cheeks or lips.
    if P.get("stubble") or P.get("beard"):
        s = max(P.get("stubble", 0), 1.0 if P.get("beard") else 0); line = B.mouth + .004 * H + np.maximum(0, np.abs(x) - .030 * H) * 1.05 + .010 * H * (np.abs(x) < .032 * H); zone = smoothstep(.012 * H, -.008 * H, z - line) * smoothstep(B.mouth - .105 * H, B.mouth - .070 * H, z) * (1 - lip) * (y < B.at["head"][1] + .03 * H)
        dots = np.clip(.5 + .8 * F.noise(u, w * .6, .0014, 35), 0, 1); shade = F.lin(hc if P.get("grey") else F.HAIR["black"]); full_ = 1.0 if P.get("beard") else 0.0; lin = F.mix(lin, shade * 1.6 + lin * (.25 - .20 * full_), zone * s * ((.30 + .30 * full_) + (.55 - .15 * full_) * dots)); hg = hg + zone * full_ * dots * 3; ro = ro + .15 * zone * full_
    ## A moustache is painted too: short hair lies flat, and a lump of geometry looks like teeth. Strands run down and outwards.
    if P.get("moustache"):
        hw, ht, drop = Hr.MOUSTACHE[P["moustache"]]; hw, ht, drop = hw * H, ht * H, drop * H; tip = p.v[(np.abs(p.v[:, 0]) < .004) & (p.v[:, 2] < B.at["head"][2] + .07)]; tip = tip[tip[:, 1].argmin()]; q = np.clip(np.abs(x) / hw, 0, 1.4); zc = B.mouth + (tip[2] - B.mouth) * .44 - .0070 * H * q ** 1.7 + drop * q; h_ = ht * (1 - np.clip(q, 0, 1) ** 2.2 * .75) * (.70 + .30 * np.minimum(1, q * 6)) / 2
        hair_, bump, a_ = F.strands(x * (1 - .5 * q) - np.sign(x) * (z - zc) * .6, z, F.HAIR["grey"] * 1.25 if P["hair"][1] == "white" else F.HAIR["black"] * 1.15, .0016, .02, 41); e = (np.abs(z - zc) - h_) + .0022 * F.noise(x * 1.0, z * .3, .0022, 44); cov = smoothstep(.0016, -.0022, e) * smoothstep(1.06, .90, q + .06 * F.noise(z, x * .2, .003, 45)) * front * (1 - lip * .8); lin = F.mix(lin, F.lin(hair_) + lin * .05, cov * .96); ro = ro + .12 * cov; hg = hg + bump * cov * 1.6
    ## The lash line darkens the edge of the lids; loose lash cards clump into spikes at this size.
    ey = B.raw["D"]["eyes"]["v"]
    for sg in (1, -1): m_ = ey[ey[:, 0] * sg > 0]; c0 = (m_.min(0) + m_.max(0)) / 2; rad = (m_[:, 0].max() - m_[:, 0].min()) / 2; d_ = np.linalg.norm(pos - c0, axis=1) - rad; k_ = smoothstep(.0030, .0008, d_) * (np.abs(x - c0[0]) < rad * 1.25) * front; up_ = smoothstep(-.002, .002, z - c0[2]); lin = lin * (1 - k_ * (.86 * up_ + (.45 if P["sex"] == "f" else .22) * (1 - up_)))[:, None]
    ## Eyebrows are painted into the skin: each spot looks outwards and takes what the eyebrow mesh shows there.
    bd = B.raw["D"]["brows"]; bt, _, buv = Q.tri(bd["f"], bd["uv"]); bb = BVHTree.FromPolygons([Vector(q) for q in bd["v"]], [tuple(map(int, q)) for q in bt]); tb = load(B.raw["tex"]["brows"]["diffus"], 1.5); lo, hi = bd["v"].min(0) - .004, bd["v"].max(0) + .004; cand = np.nonzero(((pos > lo) & (pos < hi + [0, .02, 0])).all(1))[0]; cov = np.zeros(len(x))
    for i in cand:
        h = bb.ray_cast(Vector(pos[i]) - Vector(nrm[i]) * .004, Vector(nrm[i]), .02)
        if h[0] is None: continue
        q = bd["v"][bt[h[2]]]; A_ = np.c_[q[1] - q[0], q[2] - q[0]]; s_, t_ = np.linalg.lstsq(A_, np.array(h[0]) - q[0], rcond=None)[0]; cov[i] = lookup(tb, (buv[h[2]][0] * (1 - s_ - t_) + buv[h[2]][1] * s_ + buv[h[2]][2] * t_)[None])[0, 3]
    lin = F.mix(lin, F.lin(F.HAIR["grey"] * .85 if P.get("grey") and P["sex"] == "m" else F.HAIR["black"]) * 1.25 + lin * .04, np.clip(cov * (1.02 if P["sex"] == "m" else .92), 0, .94))
    ## Hair roots on the scalp so that no bald gap shows at the hairline.
    ix = np.nonzero(z > B.mouth + .025 * H)[0]; img = np.zeros((SIZE, SIZE)); my, mx = raw["mask"]; img[my[ix], mx[ix]] = [B.covered(pos[i], nrm[i]) for i in ix]; own = np.zeros((SIZE, SIZE)); own[my, mx] = 1
    px = .0075 * raw["ppm"]; r = (gaussian_filter(img, px) / np.maximum(gaussian_filter(own, px), .05))[my, mx]; r = smoothstep(.05, .85, r + .14 * F.noise(u, w, .003, 36)); lin = F.mix(lin, F.lin(hc) * 1.2 + .004, r * (.90 if not P.get("grey") else .6))
    if P["sex"] == "f" and any(w == "topi" for w, _ in P["wear"]):      # hair combed back from the temples, seen below a cap
        yc = B.section(G.hat_line(B)(0), .010)[0][1]; ez = ey[:, 2].mean(); q = smoothstep(-.004 * H, .010 * H, z - ez - .10 * (yc - .05 * H - y)) * smoothstep(-.056 * H, -.044 * H, y - yc + .0035 * F.noise(u, w, .003, 47)) * (np.abs(x) < .0745 * H); lin = F.mix(lin, F.lin(hc) * 1.2 + .004, q * .92)
    if P.get("bindi"):
        c0 = np.array([0, z.max() * 0 + B.mouth + .083 * H]); d = np.hypot(x, z - c0[1]); lin = F.mix(lin, np.tile(F.lin(np.array(P["bindi"]) / 255.0), (len(x), 1)), smoothstep(.0052, .0040, d) * front)
    if P["hair"][0] in ("bun",) and P["age"] > 35 and P["sex"] == "f": pass
    return F.srgb(lin), ro, hg


def combed(B, P, p, pos, suv, ed, part, hc, H):
    x, y, z = pos.T; k = p.kind; n = len(x); al = np.ones(n); ro = np.full(n, .60)
    if k == "moustache":
        g = 0.0; c, h, a = F.strands(suv[:, 0] * .02, suv[:, 1] * .012, F.HAIR["grey" if P["hair"][1] == "white" else "black"], .0030, .03, 41); c = F.mix(c, np.tile(np.array(P["tone"]) / 255.0 * .55, (n, 1)), .28 * (1 - ed)); al = np.clip(ed * 1.35 + (a - .5) * 1.1 - .22, 0, 1); return c, al, ro + .16, h * 2
    u, v = suv.T; cap = part == 0; cu = np.where(cap, u * .62, u * .13); cv = np.where(cap, v * .30, v); c, h, a = F.strands(cu, cv, hc, .0020, .13, 42, .5 if P["hair"][1] == "salt" else 0)
    al = np.where(cap, np.clip(ed * 1.9 + (a - .5) * .9 - .40, 0, 1), 1.0)
    st = P["hair"][0]
    if st == "plait":
        s = .034 * H; q = v / s; ph = np.mod(u * 2 + np.floor(q * 2) * .5, 1); weave = np.abs(ph - .5) * 2; gap = np.abs(np.mod(q * 2 + (np.mod(u * 2, 1) - .5) * .9, 1) - .5) * 2; k_ = .45 + .75 * smoothstep(0, .45, gap); c = np.where(cap[:, None], c, c * k_[:, None]); h = np.where(cap, h, h + gap * 3)
        tie = (~cap) & (v > .345 * H) & (v < .358 * H); c = np.where(tie[:, None], F.C(150, 26, 48), c)
    if st == "bun": sp = np.mod(u + v / .05, 1); q = .70 + .45 * np.sin(sp * 2 * math.pi) ** 2; c = np.where(cap[:, None], c, c * q[:, None]); h = np.where(cap, h, h + q * 2)
    ## Centre parting: a thin line of skin from the forehead to the crown.
    top = B.v[:13380, 2].max(); line = smoothstep(.0022, .0010, np.abs(x + .0008 * F.noise(z * 0, y, .01, 43))) * cap * (y < B.at["head"][1] + .035 * H) * (z > top - .085 * H); tone = np.array(P["tone"]) / 255.0; c = F.mix(c, np.tile(tone * .85, (n, 1)), line * .8); near = smoothstep(.010, .001, np.abs(x)) * cap * (y < B.at["head"][1] + .035 * H); c = c * (1 - .22 * near)[:, None]
    ro = ro - .05; return np.clip(c, 0, 1), al, ro, h


def cloth(B, P, p, pos, nrm, suv, ed, part, opt, H):
    x, y, z = pos.T; k = p.kind; name = opt["fabric"]; border = None; u, v = suv.T
    if k == "saree": border = (ed, u)
    if k in ("dupatta", "pallu"): border = (ed, v)
    c, al, ro = F.fabric(name, u, v, border); hg = F.noise(u, v, .0035, 51) * .5 + F.noise(u, v, .02, 52) * .5; rim = p.info.get("rim")
    d = cKDTree(rim).query(pos)[0] if rim is not None and len(rim) else np.full(len(x), 9.0); front = nrm[:, 1] < -.1; dark = lambda c, w, a: c * (1 - a * np.clip(w, 0, 1))[:, None]
    stitch = lambda q, at: smoothstep(.0022, .0008, np.abs(q - at))
    if k in ("shirt", "tee", "kurta", "trousers", "jeans", "pyjama"): s = stitch(d, .014 if k != "tee" else .018); c = dark(c, s, .30); hg = hg - s * 2
    if k in ("shirt", "kurta") and True:
        lo = -1 if k == "shirt" else B.chest - .02 * H; f = front & (z > lo) & (part == 0); s = stitch(np.abs(x), .017) * f; c = dark(c, s, .34); hg = hg - s * 3; e = smoothstep(.0020, .0004, np.abs(x - .017)) * f; c = dark(c, e, .35)
        step_ = .083 * H if k == "shirt" else .050 * H; zb = np.mod(z - B.chest, step_) - step_ / 2; b = np.hypot(x - .001, zb); q = smoothstep(.0058, .0046, b) * f; bc = F.C(222, 214, 200) if k == "shirt" else F.C(206, 176, 104); c = F.mix(dark(c, smoothstep(.0085, .0050, b) * f, .3), np.tile(bc * .92, (len(x), 1)), q); hg = hg + q * 5; al = al * (1 - q)
        if k == "kurta": q = smoothstep(.0025, .0012, np.abs(np.abs(x) - .024)) * f; c = F.mix(c, np.tile(bc, (len(x), 1)), q * .5)
    if k == "shirt" and opt.get("pockets"):
        for i in range(opt["pockets"]):
            cx = (.088 if i == 0 else -.088) * H; w, t0, t1 = .046 * H, B.chest + .072 * H, B.chest - .045 * H; q = np.maximum(np.abs(x - cx) - w, np.maximum(z - t0, t1 + np.abs(x - cx) * .22 - z)); f = front & (part == 0); s = smoothstep(.0024, .0008, np.abs(q)) * f; c = dark(c, s, .42); hg = hg - s * 3; c = dark(c, smoothstep(.006, 0, q) * (q > 0) * f, .15)
            if name == "khaki": fl = np.maximum(np.abs(x - cx) - w, np.maximum(z - t0, t0 - .030 * H - np.abs(x - cx) * -.10 - z)); s = smoothstep(.0024, .0008, np.abs(fl)) * f; c = dark(c, s, .45); q = smoothstep(.0055, .004, np.hypot(x - cx, z - (t0 - .022 * H))) * f; c = F.mix(c, np.tile(F.C(150, 126, 84), (len(x), 1)), q)
    if k == "topi": band, peak = part == 1, part == 2; c = np.where(band[:, None], F.C(44, 40, 38), c); c = np.where(peak[:, None], F.C(26, 25, 26), c); ro = np.where(peak, .28, ro); b = np.maximum(np.abs(x) - .016, np.abs(z - z[band].mean() - .012 * H) - .013) if band.any() else x * 0 + 9; g = smoothstep(.001, -.001, b) * front * (~peak); c = F.mix(c, np.tile(F.C(196, 170, 96), (len(x), 1)), g); ro = np.where(g > .5, .35, ro)
    if k == "belt": c = F.LEATHER["brown"] * .62 * (1 + .10 * F.noise(u, v, .01, 7))[:, None]; ro = ro * 0 + .42; bk = part == 1; c = np.where(bk[:, None], F.C(176, 148, 82), c); ro = np.where(bk, .28, ro); al = al * 0
    if opt.get("duty"): c, ro, al = insignia(B, opt["duty"], c, ro, al, pos, nrm, H, front & (part == 0))
    if k in ("kameez", "kurti"):
        w = .016 * H if k == "kurti" else .022 * H; tc = {"rose_print": F.C(44, 128, 132), "mustard_block": F.C(116, 28, 34)}[name]; q = smoothstep(w + .001, w - .001, d); c = F.mix(c, np.tile(tc, (len(x), 1)), q); g = smoothstep(.0022, .001, np.abs(d - w)) + smoothstep(.0018, .0008, np.abs(d - w * .45)) * .8; c = F.mix(c, np.tile(F.C(232, 196, 116), (len(x), 1)), g)
        f = front & (z > B.chest - .01 * H) & (part == 0); q = smoothstep(.013, .011, np.abs(x)) * f; c = F.mix(c, np.tile(tc, (len(x), 1)), q * .9); b = np.hypot(x, np.mod(z, .024) - .012); c = F.mix(c, np.tile(F.C(236, 206, 130), (len(x), 1)), smoothstep(.0045, .003, b) * f); al = al * 0
    if k in ("trousers", "jeans"):
        f = front & (z > B.crotch) & (z < B.waist - .03); s = stitch(x, .012) * f; c = dark(c, s, .35)
        for sg in (1, -1): q = np.abs((x * sg - .115 * H) - (z - (B.crotch + .115 * H)) * .45); s = smoothstep(.0022, .0008, q) * f * (z > B.crotch + .06 * H) * (z < B.crotch + .17 * H) * (x * sg > 0); c = dark(c, s, .4); hg = hg - s * 2
        if k == "jeans": leg = np.exp(-((z - (B.crotch - .12)) / .16) ** 2) * (nrm[:, 1] < -.5); kn = np.exp(-((z - B.at["calf_l"][2]) / .06) ** 2) * (nrm[:, 1] < -.5); c = F.mix(c, np.tile(F.C(150, 170, 196) if name == "denim" else F.C(86, 94, 118), (len(x), 1)), (leg * .30 + kn * .20) * (1 + .3 * F.noise(u, v, .012, 61))); s = stitch(d, .012); c = F.mix(c, np.tile(F.C(176, 126, 70), (len(x), 1)), s * .5)
        if opt.get("belt") or opt.get("over"): q = smoothstep(.034, .032, d) * (z > B.waist - .08); c = F.mix(c, np.tile(F.C(44, 32, 26), (len(x), 1)), q); al = al * (1 - q); ro = np.where(q > .5, .45, ro); b = np.maximum(np.abs(x) - .020, np.abs(d - .017) - .014); g = smoothstep(.0035, .0015, np.abs(b)) * (z > B.waist - .08) * front; c = F.mix(c, np.tile(F.C(196, 190, 178), (len(x), 1)), g); ro = np.where(g > .5, .3, ro)
    if k == "blouse": q = smoothstep(.013, .011, d); c = F.mix(c, np.tile(F.C(200, 152, 60), (len(x), 1)), q * (name != "white")); al = al * (1 - q * (name != "white"))
    if k == "tee": q = smoothstep(.017, .015, d) * (z > B.chest + .05); c = dark(c, q, .10)
    return np.clip(c, 0, 1), al, ro, hg


def star(a, b, r):
    """1 inside a six-armed star of our own, radius r."""
    t = np.arctan2(b, a); d = np.hypot(a, b); m = np.zeros(len(a))
    for i in range(3): q = np.pi / 2 + i * np.pi / 3; u, v = a * np.cos(q) + b * np.sin(q), -a * np.sin(q) + b * np.cos(q); m = np.maximum(m, smoothstep(.0008, -.0008, np.maximum(np.abs(v) - r * .19, np.abs(u) - r)))
    return m


def insignia(B, duty, c, ro, al, pos, nrm, H, front):
    """Plain patches, invented for this game: they stand for no real force or service."""
    x, y, z = pos.T; n = len(x); put = lambda c, col, w: F.mix(c, np.tile(F.C(*col), (n, 1)), w); sh, el = B.at["upperarm_l"], B.at["lowerarm_l"]; k = (np.abs(x) - sh[0]) / max(el[0] - sh[0], 1e-6); ln = np.linalg.norm(el - sh); out = np.sign(x) * nrm[:, 0] > .45; yc = sh[1] + (el[1] - sh[1]) * k; top = B.chest + .072 * H
    if duty == "police":
        a = np.maximum(np.abs(np.abs(x) - sh[0] * .70) - .050 * H, np.abs(y - sh[1] - .006) - .021 * H); q = smoothstep(.0008, -.0008, a) * (nrm[:, 2] > .25) * (z > B.at["clavicle_l"][2] - .02); c = put(c, (40, 44, 78), q); e = np.minimum(np.abs(np.abs(x) - sh[0] * .82), np.abs(np.abs(x) - sh[0] * .94)); c = put(c, (222, 206, 160), smoothstep(.0036, .0024, e) * q)
        d = np.maximum(np.abs(y - yc) * 1.15, np.abs((k - .42) * ln)); q = out * (np.abs(x) > sh[0]) * smoothstep(.0255, .0245, d + np.maximum(0, (k - .42) * ln) * .0); c = put(c, (40, 44, 78), q); c = put(c, (222, 206, 160), q * smoothstep(.0190, .0200, d)); c = put(c, (190, 44, 40), q * smoothstep(.0085, .0075, np.hypot(y - yc, (k - .42) * ln)))
        a = np.maximum(np.abs(x + .088 * H) - .034 * H, np.abs(z - top - .012 * H) - .0075 * H); q = smoothstep(.0008, -.0008, a) * front; c = put(c, (24, 24, 28), q); c = put(c, (226, 224, 214), q * (np.abs(z - top - .012 * H) < .0014) * (np.abs(x + .088 * H) < .024 * H)); ro = np.where(q > .5, .3, ro)
        t = np.clip((x - .066 * H) / (.040 * H), 0, 1); cord = np.abs(z - (top - .026 * H + .150 * H * t ** 1.6)) / np.sqrt(1 + (6 * t ** .6) ** 2); q = smoothstep(.0034, .0024, cord) * front * (x > .064 * H) * (x < .110 * H); c = put(c, (40, 44, 78), q)
    else:
        for z0 in (B.chest - .085 * H,): d = np.abs(z - z0); q = smoothstep(.0275, .0265, d) * (k < .15); c = put(c, (72, 92, 132), q); g = smoothstep(.0190, .0180, d) * (k < .15); c = put(c, (214, 218, 220), g); ro = np.where(g > .5, .35, ro); al = al * (1 - q)
        q = star(x - .084 * H, z - B.chest - .040 * H, .028 * H) * front; c = put(c, (190, 34, 36), q); q = star(x, z - B.chest - .055 * H, .062 * H) * (nrm[:, 1] > .2) * (k < .3); c = put(c, (190, 34, 36), q)
        d = np.hypot(y - yc, (k - .42) * ln); q = out * (np.abs(x) > sh[0]); c = put(c, (238, 240, 240), q * smoothstep(.0255, .0245, d)); c = put(c, (190, 34, 36), q * star(y - yc, (k - .42) * ln, .019))
        a = np.maximum(np.abs(x + .084 * H) - .030 * H, np.abs(z - B.chest - .046 * H) - .010 * H); q = smoothstep(.0008, -.0008, a) * front; c = put(c, (238, 240, 240), q); c = put(c, (60, 70, 96), q * (np.abs(z - B.chest - .046 * H) < .0018 * H) * (np.abs(x + .084 * H) < .022 * H))
    return c, ro, al


BAND = [(31, 7), (13, 4), (7, 3)]      # rows and columns of a pallu or dupatta on each level
LOD1 = dict(head=820, arm=130, foot=50, other=30, hair=360, cap=330, eyes=44, brows=36, lashes=0, beard=120, moustache=30, shoes=130, sandals=90, saree=460, topi=170, belt=72)
LOD2 = dict(head=150, arm=34, foot=14, other=12, hair=90, cap=90, eyes=0, brows=0, lashes=0, beard=30, moustache=8, shoes=36, sandals=24, saree=190, topi=56, belt=30)


def levels(B, low):
    for p in low:
        L = p.lod[0]; keep = None
        if p.kind == "head": c = L["v"]; keep = np.where((c[:, 1] < B.at["head"][1] - .03) & (c[:, 2] > B.mouth - .04), .7, .15)
        for i, (tab, f) in enumerate(((LOD1, .30), (LOD2, .10))):
            if p.info.get("grid"): v, t, src, part = regrid(p, *BAND[i + 1]); p.lod.append(dict(v=v, t=t, uv=p.atlas(p, src, Q.islands(src, t) * 0 + 0), part=part)); continue
            n = tab.get(p.kind, int(BUDGET[p.kind] * f)); p.lod.append(None if n == 0 else dict(zip(("v", "t", "uv", "part"), Q.decimate(L["v"], L["t"], L["uv"], L["part"], n, keep))))


ZONE = {"shirt", "tee", "kurta", "kameez", "kurti", "blouse", "trousers", "jeans", "pyjama", "salwar", "leggings", "saree", "dupatta"}


def export(B, P, low, out, id):
    """One GLB: a shared skeleton with meshes LOD0, LOD1 and LOD2. Surface 0 is solid, surface 1 is hair."""
    bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; raw = B.raw; bones, par, M, Ln = raw["bones"], raw["parent"], raw["M"].copy(), raw["L"]
    lift = -min(p.lod[0]["v"][:, 2].min() for p in low); arm = bpy.data.armatures.new("Skeleton"); rig = bpy.data.objects.new("Rig", arm); sc.collection.objects.link(rig); bpy.context.view_layer.objects.active = rig; bpy.ops.object.mode_set(mode="EDIT")
    for i, n in enumerate(bones):
        b = arm.edit_bones.new(n); b.head = (0, 0, 0); b.tail = (0, max(Ln[i], .01), 0); m = M[i].copy(); m[2, 3] += lift if n != "Root" else 0; b.matrix = Matrix(m.tolist()); b.length = max(Ln[i], .01)
        if par[i] >= 0: b.parent = arm.edit_bones[bones[par[i]]]
    bpy.ops.object.mode_set(mode="OBJECT"); mats = [bpy.data.materials.new(n) for n in ("Solid", "Hair")]; info = dict(tris=[], surfaces=[]); wear = dict(P["wear"])
    for lod in range(3):
        V, T, U, W, MI, Z, S = [], [], [], [], [], [], {}; n = 0
        for p in sorted(low, key=lambda q: q.layer):
            L = p.lod[lod]
            if L is None or not len(L["t"]): continue
            v = L["v"]; w = p.hisurf(v, p.w)[0]; top = np.argsort(-w, 1)[:, 4:]; np.put_along_axis(w, top, 0, 1); w = np.where(w < .01, 0, w); w /= w.sum(1, keepdims=True); V.append(v + [0, 0, lift]); T.append(L["t"] + n); U.append(L["uv"]); W.append(w); MI += [p.layer] * len(L["t"])
            opt = wear.get(p.name, {}); zone = 0 if p.name not in ZONE else (1 if opt.get("zone") == "A" else 2); Z += [zone] * len(v)
            for k in ("blink", "mouth_open", "smile"):
                if lod == 0:
                    d = np.zeros((len(v), 3)); h = next(q for q in low if q.kind == "head")
                    if p.kind == "head": d = p.hisurf(v, p.shapes[k])[0]
                    elif p.kind in ("lashes", "moustache", "beard"): d = h.hisurf(v, h.shapes[k])[0]
                    S.setdefault(k, []).append(d)
            n += len(v)
        V, T, U, W = np.concatenate(V), np.concatenate(T), np.concatenate(U), np.concatenate(W); o = Q.to_object(V, T, U, MI, f"LOD{lod}"); me = o.data; me.materials.clear(); [me.materials.append(m) for m in mats]; me.polygons.foreach_set("material_index", np.array(MI, np.int32))
        c = me.color_attributes.new("zone", "BYTE_COLOR", "POINT"); z = np.array(Z); q = np.stack([z == 1, z == 2, z * 0, z * 0 + 1], 1).astype(np.float32); c.data.foreach_set("color", q.reshape(-1)); me.color_attributes.render_color_index = 0
        for i, b in enumerate(bones):
            g = o.vertex_groups.new(name=b); r = np.nonzero(W[:, i] > 0)[0]
            for j in r: g.add([int(j)], float(W[j, i]), "REPLACE")
        if S:
            o.shape_key_add(name="Basis")
            for k, d in S.items(): s = o.shape_key_add(name=k); s.data.foreach_set("co", (V + np.concatenate(d)).reshape(-1)); s.value = 0
        o.parent = rig; o.modifiers.new("a", "ARMATURE").object = rig; info["tris"].append(len(T)); info["surfaces"].append(len(set(MI)))
    path = f"{out}/{id}.glb"
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", export_yup=True, export_tangents=True, export_animations=False, export_morph=True, export_morph_normal=False, export_skins=True, export_def_bones=False, export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_image_format="NONE", export_influence_nb=4)
    info.update(looks=P.get("looks", [[[1, 1, 1], [1, 1, 1]]]), id=id, sex=P["sex"], age=P["age"], height=P["height"], wear=[w for w, _ in P["wear"]], hair=P["hair"][0], hip=round(float(B.at["pelvis"][2] + lift), 4), eye=round(float(raw["D"]["eyes"]["v"][:, 2].mean() + lift), 4))
    if P.get("duty"): info["duty"] = P["duty"]
    f = f"{out}/people.json"; d = json.load(open(f)) if os.path.exists(f) else {}; d[id] = info; json.dump(dict(sorted(d.items(), key=lambda q: ("duty" in q[1], q[0]))), open(f, "w"), indent=1); print("  triangles", info["tris"], "glb %.2f MB" % (os.path.getsize(path) / 1e6), "webp %.2f MB" % (sum(os.path.getsize(f"{out}/{id}_{q}.webp") for q in ("albedo", "nr")) / 1e6))


if __name__ == "__main__":
    for d in sys.argv[2:4]: os.makedirs(d, exist_ok=True)
    for i in sys.argv[4:]: build(i, sys.argv[1], sys.argv[2], sys.argv[3])
