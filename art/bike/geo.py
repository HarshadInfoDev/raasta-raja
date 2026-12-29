"""Small mesh kit used by build.py. Every primitive returns (verts, faces, face_uvs) with UVs in metres."""
import math
import numpy as np
from mathutils import Vector, Matrix

V = lambda *a: np.array(a, float)


def crom(pts, k=6, closed=False):
    """Catmull-Rom (centripetal-ish uniform) resample, k steps a span."""
    P = [np.array(p, float) for p in pts]
    n = len(P)
    out = []
    spans = n if closed else n - 1
    for i in range(spans):
        if closed:
            a, b, c, d = P[(i - 1) % n], P[i], P[(i + 1) % n], P[(i + 2) % n]
        else:
            b, c = P[i], P[i + 1]
            a = P[i - 1] if i > 0 else 2 * b - c
            d = P[i + 2] if i + 2 < n else 2 * c - b
        for s in range(k):
            t = s / k
            out.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t
                              + (3 * b - a - 3 * c + d) * t ** 3))
    if not closed:
        out.append(P[-1])
    return out


def bspline_closed(pts, k=4):
    """Smooth closed 2D outline from control points (approximating cubic B-spline)."""
    P = [np.array(p, float) for p in pts]
    n = len(P)
    out = []
    for i in range(n):
        a, b, c, d = P[(i - 1) % n], P[i], P[(i + 1) % n], P[(i + 2) % n]
        for s in range(k):
            t = s / k
            out.append(((1 - t) ** 3 * a + (3 * t ** 3 - 6 * t * t + 4) * b
                        + (-3 * t ** 3 + 3 * t * t + 3 * t + 1) * c + t ** 3 * d) / 6)
    return out


def _basis(n, ts):
    """Clamped cubic B-spline basis, n control points."""
    p = min(3, n - 1)
    kn = np.concatenate([np.zeros(p), np.linspace(0, 1, n - p + 1), np.ones(p)])
    B = np.zeros((len(ts), n))
    for r, t in enumerate(ts):
        t = min(max(t, 0), 1 - 1e-9)
        N = [1.0 if kn[i] <= t < kn[i + 1] else 0.0 for i in range(len(kn) - 1)]
        for d in range(1, p + 1):
            N = [((t - kn[i]) / (kn[i + d] - kn[i]) * N[i] if kn[i + d] > kn[i] else 0)
                 + ((kn[i + d + 1] - t) / (kn[i + d + 1] - kn[i + 1]) * N[i + 1] if kn[i + d + 1] > kn[i + 1] else 0)
                 for i in range(len(N) - 1)]
        B[r] = N
    return B


class Surf:
    """Clamped bicubic B-spline surface from a control net [u][v]."""
    def __init__(self, net):
        self.c = np.array(net, float)

    def at(self, us, vs):
        return np.einsum('ui,vj,ijk->uvk', _basis(self.c.shape[0], us), _basis(self.c.shape[1], vs), self.c)

    def p(self, u, v):
        return self.at([u], [v])[0, 0]

    def n(self, u, v):
        e = 1e-3
        a = self.p(min(u + e, 1), v) - self.p(max(u - e, 0), v)
        b = self.p(u, min(v + e, 1)) - self.p(u, max(v - e, 0))
        m = np.cross(a, b)
        return m / (np.linalg.norm(m) + 1e-12)


def grid(P, cu=False, cv=False, cap0=False, cap1=False):
    """P[u][v] points -> quads. cu/cv close the grid, cap0/cap1 put an ngon on the u ends."""
    P = np.array(P, float)
    nu, nv = P.shape[:2]
    verts = P.reshape(-1, 3)
    du = np.linalg.norm(np.diff(np.concatenate([P, P[:1]], 0), axis=0), axis=2).mean(1)
    dv = np.linalg.norm(np.diff(np.concatenate([P, P[:, :1]], 1), axis=1), axis=2).mean(0)
    U = np.concatenate([[0], np.cumsum(du)])
    W = np.concatenate([[0], np.cumsum(dv)])
    F, T = [], []
    for i in range(nu if cu else nu - 1):
        for j in range(nv if cv else nv - 1):
            i2, j2 = (i + 1) % nu, (j + 1) % nv
            F.append((i * nv + j, i2 * nv + j, i2 * nv + j2, i * nv + j2))
            T.append(((U[i], W[j]), (U[i + 1], W[j]), (U[i + 1], W[j + 1]), (U[i], W[j + 1])))
    for on, i, rev in ((cap0, 0, False), (cap1, nu - 1, True)):
        if on:
            idx = list(range(nv))
            if rev: idx = idx[::-1]
            c = P[i].mean(0)
            F.append(tuple(i * nv + j for j in idx))
            T.append(tuple((np.linalg.norm(P[i, j] - c) * math.cos(j / nv * 6.283),
                            np.linalg.norm(P[i, j] - c) * math.sin(j / nv * 6.283)) for j in idx))
    return verts, F, T


def frames(path, up=None):
    P = np.array(path, float)
    T = np.gradient(P, axis=0)
    T /= np.linalg.norm(T, axis=1)[:, None]
    t0 = T[0]
    r = np.array(up, float) if up is not None else (V(0, 0, 1) if abs(t0[2]) < 0.9 else V(1, 0, 0))
    r = r - t0 * r.dot(t0); r /= np.linalg.norm(r)
    out = []
    for t in T:
        r = r - t * r.dot(t); r /= np.linalg.norm(r)
        out.append((r.copy(), np.cross(t, r)))
    return P, T, out


def keep(P, tol, closed):
    """Ramer-Douglas-Peucker: indices of the path points worth keeping."""
    P = np.array(P, float); n = len(P)
    def rec(a, b):
        if b - a < 2: return []
        d = P[b] - P[a]; L = np.linalg.norm(d) + 1e-12
        t = np.clip(((P[a + 1:b] - P[a]) @ d) / L ** 2, 0, 1)
        e = np.linalg.norm(P[a + 1:b] - P[a] - t[:, None] * d, axis=1); i = int(e.argmax())
        return [] if e[i] < tol else rec(a, a + 1 + i) + [a + 1 + i] + rec(a + 1 + i, b)
    if closed:
        m = n // 2
        return [0] + rec(0, m) + [m] + [i for i in rec(m, n - 1)] + [n - 1]
    return [0] + rec(0, n - 1) + [n - 1]


def segs(r, n):
    return min(n, 4 if r < .0045 else 5 if r < .0065 else 6 if r < .0100 else 7 if r < .0150 else 8 if r < .0212 else 10 if r < .026 else 99)


def tube(path, r, n=8, closed=False, caps=True, up=None, flat=1.0, tol=None):
    """Swept round (or flattened) tube; r scalar or one value a point."""
    path = list(path)
    if np.isscalar(r):
        ii = keep(path, tol or max(.0009, r * .13), closed); path = [path[i] for i in ii]
    n = segs(r if np.isscalar(r) else max(r), n)
    if closed:
        path = list(path)
        P = np.array(path, float)
        T = np.roll(P, -1, 0) - np.roll(P, 1, 0)
        T /= np.linalg.norm(T, axis=1)[:, None]
        rr = V(0, 0, 1); fr = []
        for _ in range(2):
            fr = []
            for t in T:
                rr = rr - t * rr.dot(t); rr /= np.linalg.norm(rr)
                fr.append((rr.copy(), np.cross(t, rr)))
    else:
        P, T, fr = frames(path, up)
    R = np.full(len(P), r, float) if np.isscalar(r) else np.array(r, float)
    g = []
    for p, (a, b), q in zip(P, fr, R):
        g.append([p + q * (math.cos(k / n * math.tau) * a * flat + math.sin(k / n * math.tau) * b) for k in range(n)])
    return (*grid(g, cu=closed, cv=True, cap0=caps and not closed, cap1=caps and not closed), min(82, 360 / n + 5))


def lathe(prof, origin=(0, 0, 0), axis=(1, 0, 0), n=16, closed=False, a0=0.0):
    """prof [(t along axis, r)], capped at both ends unless closed (ring profile)."""
    o, ax = np.array(origin, float), np.array(axis, float)
    hexa = n == 6                              # six sides on purpose: a nut, keep it faceted
    n = min(n, max(6, segs(max(q for _, q in prof), n)))
    ax /= np.linalg.norm(ax)
    r = V(0, 0, 1) if abs(ax[2]) < 0.9 else V(0, 1, 0)
    r = r - ax * r.dot(ax); r /= np.linalg.norm(r)
    s = np.cross(ax, r)
    g = [[o + ax * t + q * (math.cos(a0 + k / n * math.tau) * r + math.sin(a0 + k / n * math.tau) * s)
          for k in range(n)] for t, q in prof]
    p = grid(g, cu=closed, cv=True, cap0=not closed, cap1=not closed)
    return p if hexa else (*p, min(66, 360 / n + 5))


def inset(o, d):
    """Offset a closed 2D outline inwards by d (outline any winding)."""
    P = np.array(o, float)
    A = 0.5 * np.sum(P[:, 0] * np.roll(P[:, 1], -1) - np.roll(P[:, 0], -1) * P[:, 1])
    e1 = P - np.roll(P, 1, 0); e2 = np.roll(P, -1, 0) - P
    e1 /= np.linalg.norm(e1, axis=1)[:, None] + 1e-12; e2 /= np.linalg.norm(e2, axis=1)[:, None] + 1e-12
    n1 = np.stack([-e1[:, 1], e1[:, 0]], 1); n2 = np.stack([-e2[:, 1], e2[:, 0]], 1)
    m = n1 + n2; m /= np.linalg.norm(m, axis=1)[:, None] + 1e-12
    k = np.clip((m * n1).sum(1), 0.5, 1)
    return P + np.sign(A) * m * (d / k)[:, None]


def panel(outline, rings, fn, scale=False):
    """Stack of inset outlines. rings [(inset, height)], fn(a, b, h) -> xyz. Capped both ends."""
    P = np.array(outline, float)
    c = P.mean(0)
    g, uv = [], []
    for d, h in rings:
        Q = c + (P - c) * (1 - d) if scale else inset(P, d)
        g.append([fn(q[0], q[1], h) for q in Q]); uv.append(Q)
    n = len(P)
    g = np.array(g, float)
    verts = g.reshape(-1, 3)
    F, T = [], []
    for i in range(len(rings) - 1):
        for j in range(n):
            j2 = (j + 1) % n
            F.append((i * n + j, (i + 1) * n + j, (i + 1) * n + j2, i * n + j2))
            dh = abs(rings[i + 1][1] - rings[i][1])
            T.append((tuple(uv[i][j]), tuple(uv[i + 1][j] + dh), tuple(uv[i + 1][j2] + dh), tuple(uv[i][j2])))
    F.append(tuple(range(n))); T.append(tuple(map(tuple, uv[0])))
    k = (len(rings) - 1) * n
    F.append(tuple(k + j for j in reversed(range(n)))); T.append(tuple(tuple(uv[-1][j]) for j in reversed(range(n))))
    return verts, F, T


def rrect(w, h, r, k=2, cx=0, cy=0):
    out = []
    for sx, sy, a in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for i in range(k + 1):
            t = math.radians(a + 90 * i / k)
            out.append((cx + sx * (w / 2 - r) + r * math.cos(t), cy + sy * (h / 2 - r) + r * math.sin(t)))
    return out


def circle(r, n, cx=0, cy=0, a0=0):
    return [(cx + r * math.cos(a0 + i / n * math.tau), cy + r * math.sin(a0 + i / n * math.tau)) for i in range(n)]


def box(c, s, bev=0.003, rot=None, r=None, k=2):
    """Rounded box: s = (x, y, z) size, rounded in the plane of the two last axes, bevelled along x."""
    c = np.array(c, float)
    M = np.array(rot.to_3x3()) if rot is not None else np.eye(3)
    k = 1 if max(s[1], s[2]) < .053 else k
    o = rrect(s[1], s[2], r if r is not None else min(s[1], s[2]) * 0.22, k)
    h = s[0] / 2
    return panel(o, [(bev, -h), (0, -h + bev), (0, h - bev), (bev, h)], lambda a, b, x: c + M @ V(x, a, b))


def loft(sections, cap=True):
    return grid(sections, cv=True, cap0=cap, cap1=cap)


def mirx(prim):
    v, f, t = prim[:3]
    v = np.array(v, float).copy(); v[:, 0] *= -1
    return (v, [tuple(reversed(q)) for q in f], [tuple(reversed(q)) for q in t], *prim[3:])


def mov(prim, M):
    v, f, t = prim[:3]
    A = np.array(M)
    return (np.array(v) @ A[:3, :3].T + A[:3, 3], f, t, *prim[3:])


def bolt(p, axis, r=0.006, h=0.005):
    v, f, t = lathe([(-0.001, r), (h, r * .92)], p, axis, 6)
    return v, f[:-2] + f[-1:], t[:-2] + t[-1:]


def helix(a, b, r, wire, turns, per=10, n=4):
    a, b = np.array(a, float), np.array(b, float)
    ax = (b - a); L = np.linalg.norm(ax); ax /= L
    u = np.cross(ax, V(1, 0, 0)); u /= np.linalg.norm(u); w = np.cross(ax, u)
    m = int(turns * per)
    pts = [a + ax * L * i / m + r * (math.cos(i / per * math.tau) * u + math.sin(i / per * math.tau) * w) for i in range(m + 1)]
    return tube(pts, [wire] * len(pts), n, caps=False)
