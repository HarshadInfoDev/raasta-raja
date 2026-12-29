"""Small signed-distance toolkit (numpy only) used to sculpt the people.
Blender axes: +X = the person's right, +Y = front, +Z = up. Metres."""
import numpy as np

F = np.float32


def V(*a):
    return np.array(a, dtype=F)


def smin(a, b, k):
    if k <= 0:
        return np.minimum(a, b)
    h = np.maximum(k - np.abs(a - b), 0) / k
    return np.minimum(a, b) - h * h * k * 0.25


def smax(a, b, k):
    return -smin(-a, -b, k)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def length(q):
    return np.sqrt(np.einsum('ij,ij->i', q, q))


def sphere(p, c, r):
    return length(p - V(*c)) - r


def ellipsoid(p, c, r):
    q = p - V(*c)
    r = V(*r)
    k0 = length(q / r)
    k1 = length(q / (r * r))
    return k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)


def capsule(p, a, b, ra, rb=None):
    rb = ra if rb is None else rb
    a = V(*a); b = V(*b)
    ab = b - a
    t = np.clip(((p - a) @ ab) / float(ab @ ab), 0, 1)
    return length(p - a - t[:, None] * ab) - (ra + (rb - ra) * t)


def path(p, pts, r, k=0.0):
    """Capsule chain; pts = [(x,y,z,r?)...]."""
    d = None
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        c = capsule(p, a[:3], b[:3], a[3] if len(a) > 3 else r, b[3] if len(b) > 3 else r)
        d = c if d is None else smin(d, c, k)
    return d


def box(p, c, h, r=0.01, R=None):
    q = p - V(*c)
    if R is not None:
        q = q @ np.asarray(R, F)
    q = np.abs(q) - (V(*h) - r)
    return length(np.maximum(q, 0)) + np.minimum(q.max(axis=1), 0) - r


def spline(xs, ys, n=96):
    """Smooth (monotone-ish Catmull-Rom) table over xs; returns uniform samples."""
    xs = np.asarray(xs, float); ys = np.asarray(ys, float)
    m = np.zeros_like(ys)
    d = np.diff(ys, axis=0) / np.diff(xs)[:, None]
    m[1:-1] = (d[1:] + d[:-1]) * 0.5
    m[0] = d[0]; m[-1] = d[-1]
    t = np.linspace(xs[0], xs[-1], n)
    i = np.clip(np.searchsorted(xs, t, side='right') - 1, 0, len(xs) - 2)
    h = (xs[i + 1] - xs[i])[:, None]
    u = ((t - xs[i])[:, None]) / h
    u2 = u * u; u3 = u2 * u
    return t, ((2 * u3 - 3 * u2 + 1) * ys[i] + (u3 - 2 * u2 + u) * h * m[i]
               + (-2 * u3 + 3 * u2) * ys[i + 1] + (u3 - u2) * h * m[i + 1])


class Loft:
    """Tube along A->B with superelliptic sections.
    rows: (t in metres along the axis, side half width, front, back, front offset)"""

    def __init__(self, A, B, front, rows, n=2.2):
        self.A = V(*A)
        ax = V(*B) - self.A
        self.L = float(np.linalg.norm(ax))
        self.ax = ax / self.L
        f = V(*front)
        f = f - self.ax * float(f @ self.ax)
        self.f = f / np.linalg.norm(f)
        self.s = np.cross(self.f, self.ax)
        rows = np.asarray(rows, float)
        self.t, self.tab = spline(rows[:, 0], rows[:, 1:])
        self.n = n

    def local(self, p):
        q = p - self.A
        return q @ self.ax, q @ self.s, q @ self.f

    def __call__(self, p, grow=0.0, cap=0.02, disp=None):
        t, x, y = self.local(p)
        tc = np.clip(t, self.t[0], self.t[-1])
        c = [np.interp(tc, self.t, self.tab[:, i]).astype(F) for i in range(4)]
        y = y - c[3]
        a = c[0] + grow
        b = np.where(y > 0, c[1], c[2]) + grow
        q = np.sqrt(x * x + y * y) + 1e-6
        r = (np.abs(x / a) ** self.n + np.abs(y / b) ** self.n) ** (1.0 / self.n) + 1e-6
        d = q * (1 - 1 / r)
        d = np.maximum(d, -np.minimum(a, b))
        if disp is not None:
            d = d - disp(t, np.arctan2(x, y))
        e = np.maximum(self.t[0] - t, t - self.t[-1])
        return smax(d, e, cap) if cap >= 0 else d


def _hash(i, seed):
    v = np.sin(i[..., 0] * 127.1 + i[..., 1] * 311.7 + i[..., 2] * 74.7 + seed * 19.19) * 43758.5453
    return v - np.floor(v)


def noise(p, scale, seed=0):
    """Value noise in -1..1. scale may be a 3-tuple (features per metre)."""
    q = (np.asarray(p, np.float64) * np.asarray(scale, np.float64))
    i = np.floor(q); f = q - i
    f = f * f * f * (f * (f * 6 - 15) + 10)
    out = 0
    for a in (0, 1):
        for b in (0, 1):
            for c in (0, 1):
                w = (f[:, 0] if a else 1 - f[:, 0]) * (f[:, 1] if b else 1 - f[:, 1]) * (f[:, 2] if c else 1 - f[:, 2])
                out = out + w * _hash(i + np.array([a, b, c]), seed)
    return (out * 2 - 1).astype(F)


def gradient(f, p, e=0.0015):
    """Tetrahedron normal of an implicit function."""
    k = np.array([[1, -1, -1], [-1, -1, 1], [-1, 1, -1], [1, 1, 1]], F)
    n = np.zeros_like(p)
    for o in k:
        n += f(p + o * e)[:, None] * o
    return n / np.maximum(length(n), 1e-9)[:, None]


def mesh(f, lo, hi, h, B=8):
    """Surface nets on a block-sparse grid. Returns verts, quads (outward)."""
    lo = np.asarray(lo, F); hi = np.asarray(hi, F)
    nb = np.ceil((hi - lo) / (h * B)).astype(int)
    g = np.stack(np.meshgrid(*[np.arange(n) for n in nb], indexing='ij'), -1).reshape(-1, 3)
    cen = lo + (g + 0.5) * h * B
    dc = f(cen.astype(F))
    near = np.abs(dc) < h * B * 1.6 + 0.006
    dims = nb * B
    grid = np.repeat(np.repeat(np.repeat(np.where(dc < 0, -1, 1).reshape(nb).astype(F), B, 0), B, 1), B, 2)
    loc = np.stack(np.meshgrid(*[np.arange(B)] * 3, indexing='ij'), -1).reshape(-1, 3)
    blk = g[near]
    for s in range(0, len(blk), 400):
        ij = (blk[s:s + 400, None, :] * B + loc[None]).reshape(-1, 3)
        v = f((lo + ij * h).astype(F))
        grid[ij[:, 0], ij[:, 1], ij[:, 2]] = v
    ins = grid < 0
    c = np.zeros(dims - 1, np.int8)
    for a in (0, 1):
        for b in (0, 1):
            for d in (0, 1):
                c += ins[a:dims[0] - 1 + a, b:dims[1] - 1 + b, d:dims[2] - 1 + d]
    cells = np.argwhere((c > 0) & (c < 8))
    idx = -np.ones(dims - 1, np.int64)
    idx[cells[:, 0], cells[:, 1], cells[:, 2]] = np.arange(len(cells))
    acc = np.zeros((len(cells), 3)); cnt = np.zeros(len(cells))
    for ax in range(3):
        o = [i for i in range(3) if i != ax]
        for a in (0, 1):
            for b in (0, 1):
                p0 = cells.copy(); p0[:, o[0]] += a; p0[:, o[1]] += b
                p1 = p0.copy(); p1[:, ax] += 1
                v0 = grid[tuple(p0.T)]; v1 = grid[tuple(p1.T)]
                m = (v0 < 0) != (v1 < 0)
                t = v0[m] / (v0[m] - v1[m])
                q = p0[m].astype(float); q[:, ax] += t
                acc[m] += q; cnt[m] += 1
    verts = lo + acc / cnt[:, None] * h
    quads = []
    for ax in range(3):
        u, w = (ax + 1) % 3, (ax + 2) % 3
        s0 = [slice(1, dims[i] - 1) for i in range(3)]
        s1 = list(s0); s1[ax] = slice(2, dims[ax])
        a0 = ins[tuple(s0)]; a1 = ins[tuple(s1)]
        e = np.argwhere(a0 != a1) + 1
        flip = ~a0[tuple((e - 1).T)]
        def at(du, dw):
            q = e.copy(); q[:, u] -= du; q[:, w] -= dw
            return idx[tuple(q.T)]
        q = np.stack([at(1, 1), at(0, 1), at(0, 0), at(1, 0)], 1)
        q[flip] = q[flip][:, ::-1]
        quads.append(q)
    quads = np.concatenate(quads)
    quads = quads[(quads >= 0).all(1)]
    # one Newton step onto the surface
    v = verts.astype(F)
    n = gradient(f, v, h * 0.5)
    v = v - n * np.clip(f(v), -h, h)[:, None] * 0.8
    return v, quads
