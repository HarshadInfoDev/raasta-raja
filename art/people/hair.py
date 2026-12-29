"""Hair that the asset packs do not have: combed-back hair with a centre parting, bun, plait and ponytail, and moustaches.
The hair cap follows the head itself. Strands are drawn along lines that meet at the tie point, as real combed hair does."""
import math
import numpy as np
from mathutils import Vector


def cap(B, tie, grow=.007):
    """Hair on the scalp. uv2: u across the strands, v along them (0 at the hairline, 1 at the tie). edge: 0 at the hairline .. 1 inside."""
    k = B.v[:13380]; hd = B.bones.index("head"); H = B.h / 1.7; top = k[:, 2].max(); a = B.at["head"]
    ear = k[(np.abs(k[:, 0]) > np.abs(k[:, 0][k[:, 2] > a[2] + .02]).max() - .004) & (k[:, 2] > a[2])]; ec = np.array([np.abs(ear[:, 0]).mean(), ear[:, 1].mean(), ear[:, 2].mean()])
    face = k[(k[:, 2] > a[2]) & (np.abs(k[:, 0]) < .02)][:, 1].min()
    ## The hairline as a height for every direction around the head: high at the forehead, in front of the ear, low at the nape.
    def line(x, y):
        t = abs(math.atan2(x, -(y - ec[1]))) / math.pi       # 0 front, .5 ear, 1 back
        return float(np.interp(t, [0, .15, .27, .37, .44, .50, .56, .66, 1.0], [top - .040 * H, top - .045 * H, top - .070 * H, ec[2] + .036 * H, ec[2] + .012 * H, ec[2] + .040 * H, ec[2] + .012 * H, ec[2] - .038 * H, ec[2] - .062 * H]))
    d = np.array([p[2] - line(p[0], p[1]) for p in k]); sel = d > -.014
    F = [f for f in B.skin_f if all(sel[i] for i in f) and B.w[f, hd].mean() > .35]
    ids = sorted({i for f in F for i in f}); m = {i: j for j, i in enumerate(ids)}
    from garments import to_bm, from_bm, subdivide, carve
    bm = to_bm(k[ids], [[m[i] for i in f] for f in F], B.w[ids]); bm.normal_update()
    ear_l = ec
    for q in bm.verts:
        s = q.co.z - line(q.co.x, q.co.y); r = min(1.0, max(0.0, (s + .002) / .045)); q.co += q.normal * (.0012 + grow * r)
        if abs(abs(q.co.x) - ear_l[0]) < .02 and abs(q.co.y - ear_l[1]) < .035 and q.co.z < ear_l[2] + .03: q.co.x = math.copysign(min(abs(q.co.x), ear_l[0] - .012), q.co.x)
    g = from_bm(bm, len(B.bones)); v = g["v"]; T = np.array(tie); r = v - T; w = np.array([0, 1.0, .25]); w /= np.linalg.norm(w)
    ## Angle around the tie point gives the strand, distance gives the position on it.
    x = r[:, 0]; z = r @ np.cross([1.0, 0, 0], w); ang = np.arctan2(x, z); L = np.linalg.norm(r, axis=1)
    g["uv2"] = np.stack([ang / (2 * math.pi), L / .30], 1)
    g["edge"] = np.array([np.clip((p[2] - line(p[0], p[1]) + .012) / .022, 0, 1) for p in v]); g["part"] = np.zeros(len(g["f"]), int)
    return g


def lathe(points, radii, n, bone_w, squash=1.0):
    """Tube along points. uv2: u around, v along."""
    P = np.array(points, float); T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True); V = []; uv = []
    s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
    for p, t, r, q in zip(P, T, radii, s):
        a = np.cross(t, [1.0, 0, 0]); a /= max(np.linalg.norm(a), 1e-9); b = np.cross(t, a)
        for i in range(n + 1): u = 2 * math.pi * i / n; V.append(p + (a * math.cos(u) * squash + b * math.sin(u)) * r); uv.append((i / n, q))
    f = [[i * (n + 1) + j, i * (n + 1) + j + 1, (i + 1) * (n + 1) + j + 1, (i + 1) * (n + 1) + j] for i in range(len(P) - 1) for j in range(n)]
    V = np.array(V); x = V[f[0]]; o = x.mean(0) - P[0]
    if np.dot(np.cross(x[1] - x[0], x[2] - x[0]), o) < 0: f = [q[::-1] for q in f]
    return dict(v=V, f=f, w=bone_w(V), uv2=np.array(uv), part=np.ones(len(f), int), edge=np.ones(len(V)))


def join(gs):
    n = 0; o = dict(v=[], f=[], w=[], uv2=[], part=[], edge=[])
    for g in gs:
        o["f"] += [[i + n for i in q] for q in g["f"]]; n += len(g["v"])
        for k in ("v", "w", "uv2", "part", "edge"): o[k].append(g[k])
    return {k: (np.concatenate(a) if k != "f" else a) for k, a in o.items()}


def style(B, name):
    H = B.h / 1.7; k = B.v[:13380]; hd = B.bones.index("head"); m = B.w[:13380, hd] > .6; top = k[:, 2].max(); a = B.at["head"]; nb = len(B.bones)
    zt = a[2] + {"bun": .052, "plait": .020, "ponytail": .085}[name] * H
    back = k[m & (np.abs(k[:, 2] - zt) < .012) & (np.abs(k[:, 0]) < .02)]; tie = np.array([0, back[:, 1].max() + .004, zt])
    c = cap(B, tie); on = lambda bs: (lambda V: np.tile(np.eye(nb)[[B.bones.index(q) for q in bs]].mean(0), (len(V), 1)))
    if name == "bun":
        r = .037 * H; t = np.linspace(0.02, math.pi - .02, 9); pts = [tie + np.array([0, .012 + r * .62 * (1 - math.cos(u)), 0]) for u in t]
        return join([c, lathe(pts, [math.sin(u) * r * 1.05 for u in t], 14, on(["head"]))])
    ## Plait and ponytail hang behind the neck and then lie on the back.
    n = 26 if name == "plait" else 14; L = (.40 if name == "plait" else .27) * H; P = []; z = tie[2]; y = tie[1] + .012; tr = B.v[:18002]
    for i in range(n):
        q = tr[(np.abs(tr[:, 2] - z) < .014) & (np.abs(tr[:, 0]) < .05)]; yb = q[:, 1].max() + .030
        if B.under is not None:
            hit = B.under.ray_cast(Vector((0, .6, z)), Vector((0, -1, 0)))
            if hit[0] is not None: yb = max(yb, hit[0].y + .018)
        if name == "ponytail": yb += .022 * math.sin(min(1, i / (n - 1) * 1.6) * math.pi)
        y = max(y * .55 + yb * .45, yb); P.append([0, y, z]); z -= L / (n - 1) * (1 if i > 1 or name == "plait" else .5)
    if name == "plait": rad = [(.0165 - .006 * i / n) * H * (1 + .20 * abs(math.sin(i * math.pi / 2.0))) for i in range(n)]; rad[-1] *= .4; rad[-3] *= .55; rad[0] *= .7
    else: rad = [np.interp(i / (n - 1), [0, .15, .5, 1], [.014, .028, .031, .006]) * H for i in range(n)]
    def bw(V):
        w = np.zeros((len(V), nb)); zs = V[:, 2]; ks = [("head", tie[2]), ("neck_01", B.at["neck_01"][2] + .02), ("spine_03", B.at["spine_03"][2] + .06), ("spine_02", B.at["spine_02"][2])]
        for j, (b, _) in enumerate(ks): w[:, B.bones.index(b)] = np.interp(-zs, [-q[1] for q in ks], np.eye(4)[j])
        return w
    return join([c, lathe(P, rad, 10 if name == "plait" else 12, bw, 1.0 if name == "plait" else .62)])


MOUSTACHE = {"chevron": (.029, .0095, .0026, 0.0), "walrus": (.033, .0125, .0036, -.004)}


def moustache(B, kind):
    """A shaped patch between nose and upper lip that follows the skin."""
    H = B.h / 1.7; hw, ht, th, droop = [q * H for q in MOUSTACHE[kind]]; k = B.v[:13380]; c = k[(np.abs(k[:, 0]) < .004) & (B.w[:13380, B.bones.index("head")] > .5)]; c = c[c[:, 2] < B.at["head"][2] + .07]
    tip = c[c[:, 1].argmin()]                       # tip of the nose
    lo = B.raw["D"]["body"]["shapes"]["mouth_open"]; lip = k[np.linalg.norm(lo[:13380], axis=1) > .5 * np.linalg.norm(lo[:13380], axis=1).max()]
    mz = B.raw["mouth_z"]; z0 = mz + (tip[2] - mz) * .42; n, m = 17, 5; V = []; uv = []
    for i in range(n):
        x = -hw + 2 * hw * i / (n - 1); q = abs(x) / hw; h = ht * (1 - q ** 2.2 * .72) * (.72 + .28 * min(1, q * 6))
        for j in range(m):
            z = z0 - .0065 * H * q ** 1.7 + droop * q - h * (j / (m - 1) - .42); o = Vector((x, tip[1] - .05, z)); r = B.skin.ray_cast(o, Vector((-x * 1.5, 1, 0)).normalized())
            p = np.array(r[0] if r[0] is not None else (x, tip[1] + .02, z)); e = math.sin(math.pi * j / (m - 1)) ** .6 * (1 - q ** 4) if 0 < j < m - 1 else 0
            V.append(p + np.array([0, -1.0, 0]) * (.0004 + th * e)); uv.append((x / .02 + (j / (m - 1)) * np.sign(x) * .25, j / (m - 1)))
    f = [[i * m + j, i * m + j + 1, (i + 1) * m + j + 1, (i + 1) * m + j] for i in range(n - 1) for j in range(m - 1)]
    V = np.array(V); x = V[f[20]]
    if np.cross(x[1] - x[0], x[2] - x[0])[1] > 0: f = [q[::-1] for q in f]
    w = np.tile(np.eye(len(B.bones))[B.bones.index("head")], (len(V), 1)); e = np.array([min(1, 3.2 * min(j, m - 1 - j) / (m - 1) + .0) * min(1, (n - 1) / 2 * (1 - abs(2 * i / (n - 1) - 1)) / 1.5) for i in range(n) for j in range(m)])
    return dict(v=V, f=f, w=w, uv2=np.array(uv), part=np.full(len(f), 2), edge=e)
