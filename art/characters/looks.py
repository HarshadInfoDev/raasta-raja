"""Six everyday looks. Each look = list of Part(name, zones, implicit function, bounds, budgets, paint)."""
import numpy as np
from sdf import *
from anatomy import Body, HEAD_C

SKIN, HAIR, TOP, BOTTOM, SHOES, ACCENT, EXTRA, FHAIR = range(8)   # shader colour zones (FHAIR stays under a helmet)


class Part:
    def __init__(s, name, zone, f, lo, hi, h, tris, lod, paint=None, zone2=None, uv=1.0, bones=None, skirt=False, sym=True, hide=.006):
        s.name, s.zone, s.f, s.lo, s.hi, s.h, s.tris, s.lod = name, zone, f, lo, hi, h, tris, lod
        s.paint, s.zone2, s.uv, s.bones, s.skirt, s.sym, s.hide = paint, zone if zone2 is None else zone2, uv, bones, skirt, sym, hide


class Px:
    """What a paint function fills in: rgb multiplier, tint strength, second-zone mix, roughness."""
    def __init__(s, n):
        s.skin = None; s.rgb = np.ones((n, 3), F); s.tint = np.ones(n, F); s.z2 = np.zeros(n, F); s.rough = np.full(n, .85, F)

    def put(s, m, rgb, tint=0.0):
        # Dark paint goes in as a strong darkening of the zone colour: switching the tint off there
        # would leave a pale fringe wherever the two are filtered together (lashes, brows, belts).
        if tint == 0.0 and max(rgb) < .13: rgb, tint = tuple(min(c * 2.0, .30) for c in rgb), 1.0
        m = np.clip(m, 0, 1)[:, None]
        s.rgb = s.rgb * (1 - m) + V(*rgb) * m
        s.tint = s.tint * (1 - m[:, 0]) + tint * m[:, 0]

    def mul(s, m, k):
        s.rgb *= 1 - np.clip(m, 0, 1)[:, None] * (1 - V(*np.broadcast_to(k, 3)))


def band(x, c, w, soft=.0006):
    return 1 - smoothstep(w - soft, w + soft, np.abs(x - c))


# ------------------------------------------------------------------ head
def head_part(b, style):
    m = b.sex == 'm'
    seed = style.get('seed', 1)

    def f(p):
        d = b.head(p)
        return smax(d, 1.425 - p[:, 2], .004)

    def paint(p, n, px):
        q = p - HEAD_C
        x, y, z = q.T
        ax = np.abs(x)
        front = smoothstep(.02, .045, y)
        px.rough[:] = .55
        # warmth and tone
        px.mul(np.exp(-((ax - .042) ** 2 + (z + .030) ** 2) / .00040) * front * .55, (1.02, .84, .80))
        px.mul(np.exp(-(ax ** 2 + (z + .036) ** 2) / .00012) * front * .5, (1.0, .86, .82))
        px.mul(np.exp(-((ax - .076) ** 2) / .0001) * band(z, 0, .035, .01) * (1 - front) * .5, (1.0, .84, .80))
        px.mul(smoothstep(.0, .05, z) * front * .20, (1.08, 1.06, 1.04))
        # eye hollow
        px.mul(np.exp(-((ax - .029) ** 2 / .00030 + (z - .002) ** 2 / .00012)) * front * .42, (.70, .60, .58))
        if m and style.get('stubble', .35) > 0:
            s = smoothstep(-.020, -.050, z + .25 * np.maximum(ax - .045, 0)) * smoothstep(-.03, .02, y) * smoothstep(-.135, -.110, z)
            s *= 1 - np.exp(-((ax / .030) ** 2 + ((z + .068) / .010) ** 2)) * .9
            s *= .8 + .2 * noise(p, 900, 3)
            px.mul(s * style.get('stubble', .35), (.58, .60, .64))
        # lips
        w = .0245 if m else .0235
        t = np.clip(ax / w, 0, 1)
        top = -.0688 + (.0078 if m else .0092) * (1 - t ** 1.7) * (1 - .22 * np.exp(-(ax / .0045) ** 2))
        bot = -.0692 - (.0092 if m else .0110) * (1 - t ** 2.2)
        lip = smoothstep(-.0008, .0010, top - z) * smoothstep(-.0010, .0012, z - bot) * (ax < w) * (y > .05)
        px.mul(lip * (.75 if m else .9), (.86, .56, .54) if m else (.97, .64, .62))
        px.rough -= lip * .15
        px.mul(band(z, -.0690 + .0010 * t * t, .0007, .0007) * (ax < w * 1.03) * (y > .05), (.35, .22, .20))
        px.mul(np.exp(-((ax - w) ** 2 + (z + .0692) ** 2) / .000006) * (y > .05) * .5, (.6, .5, .5))
        px.mul(np.exp(-(((ax - .0062) / .0032) ** 2 + ((z + .0470) / .0022) ** 2)) * (y > .07) * .8, (.28, .17, .15))  # nostril
        # eyes
        u = (ax - .0312); L = .0152
        tt = np.clip(u / L, -1, 1)
        vu = .0068 * (1 - np.abs(tt) ** 2.1) + .0010 * tt
        vl = -.0050 * (1 - np.abs(tt) ** 2.3) + .0010 * tt
        inside = (np.abs(u) < L) * (y > .045)
        e = smoothstep(-.0003, .0004, vu - z) * smoothstep(-.0003, .0004, z - vl) * inside
        px.put(e, (.74, .71, .67))
        px.rough = px.rough * (1 - e) + .18 * e
        px.mul(e * smoothstep(.0035, .0, vu - z) * .55, (.45, .40, .40))
        px.mul(e * smoothstep(.55, 1.0, np.abs(tt)) * .45, (.75, .55, .52))
        r = np.sqrt(u * u + (z - .0009) ** 2)
        ir = (1 - smoothstep(.0055, .0061, r)) * e
        ring = smoothstep(.0038, .0060, r)
        c = np.array([.20, .105, .055]) * (1 - ring[:, None] * .75)
        px.rgb = px.rgb * (1 - ir[:, None]) + c.astype(F) * ir[:, None]
        px.put((1 - smoothstep(.0022, .0027, r)) * e, (.012, .010, .012))
        g = np.sqrt((x - np.sign(x) * .0312 - .0017) ** 2 + (z - .0031) ** 2)
        px.put((1 - smoothstep(.0009, .0014, g)) * e, (1, 1, 1))
        lash = np.exp(-((z - vu - .0003) / (.0010 if m else .0014)) ** 2) * (np.abs(u) < L * 1.04) * (y > .045)
        px.put(lash * .95, (.03, .02, .02))
        if not m:
            wing = np.exp(-((z - .0010 - (u - L) * .45) / .0009) ** 2) * (u > L * .92) * (u < L * 1.22) * (y > .04)
            px.put(wing * .85, (.03, .02, .02))
        low = np.exp(-((z - vl + .0002) / .0007) ** 2) * (np.abs(u) < L) * (y > .045)
        px.put(low * (.35 if m else .75), (.06, .035, .03))
        crease = np.exp(-((z - vu - .0036) / .0008) ** 2) * (np.abs(tt) < .95) * (y > .045)
        px.mul(crease * .55, (.45, .34, .32))
        # brows
        bu = ax - .0310
        k = np.clip((bu + .0170) / .0370, 0, 1)
        bc = .0168 + .0062 * np.sin(np.clip(k * 1.25, 0, 1) * np.pi / 1.55) - .0065 * np.maximum(k - .62, 0) ** 1.1 * 1.6
        th = (.0040 if m else .0025) * (1 - .72 * k ** 1.6) + .0003
        hair = .82 + .30 * noise(np.stack([ax + z * .8, y * 0, z], 1), (1500, 1, 350), 5)
        br = (1 - smoothstep(th * .55, th * 1.15, np.abs(z - bc))) * smoothstep(-.0185, -.0120, bu) * (1 - smoothstep(.0175, .0205, bu)) * (y > .02)
        px.put(np.clip(br * hair, 0, 1) * .92, (.035, .026, .022))
        if style.get('bindi'):
            r = np.sqrt(x * x + (z - .0250) ** 2)
            px.put((1 - smoothstep(.0030, .0036, r)) * (y > .05), style['bindi'])
        # scalp shading at the hairline so the hair does not look like a cap
        hz = hairline(q, m)
        px.put(smoothstep(-.013, .002, z - hz + .002 * noise(p, 500, 7)) * .80, (.055, .040, .035))
        px.mul(smoothstep(-.105, -.135, z) * .35, (.72, .62, .60))   # shade under the chin
    return Part('head', SKIN, f, (-.13, -.16, 1.41), (.13, .14, 1.76), .002, 1330 if m else 1250, 200, paint, uv=2.35)


def hairline(q, m):
    """Height of the hair edge around the head."""
    a = np.abs(np.arctan2(q[:, 0], q[:, 1] + .013))
    if m:
        return np.interp(a, [0, .55, .95, 1.15, 1.32, 1.50, 1.62, 1.95, 2.25, 2.7, 3.15],
                         [.074, .077, .058, .026, -.014, -.018, .030, .026, -.030, -.060, -.064]).astype(F)
    return np.interp(a, [0, .5, .9, 1.2, 1.45, 1.8, 2.1, 2.5, 3.15],
                     [.070, .058, .028, -.010, -.024, -.026, -.050, -.078, -.082]).astype(F)


def hair_part(b, style):
    m = b.sex == 'm'
    vol = style.get('vol', .012)
    side = style.get('side', 1)

    def cap(p):
        q = p - HEAD_C
        x, y, z = q.T
        g = vol * ((.10 if m else .35) + (.95 if m else .55) * smoothstep(-.02, .09, z)) + (.0022 if m else .003)
        if m:
            g = g + style.get('quiff', .008) * np.exp(-((y - .055) / .035) ** 2 - ((x - side * .012) / .045) ** 2) * smoothstep(.05, .09, z)
            part = np.exp(-((x + side * .032 + .004 * np.sin(y * 40)) / .0035) ** 2) * smoothstep(.06, .09, z) * smoothstep(-.03, .02, y)
        else:
            g = g + .004 * np.exp(-((np.abs(x) - .03) / .02) ** 2)
            part = np.exp(-(x / .0030) ** 2) * smoothstep(.04, .07, z) * smoothstep(-.06, -.01, y)
        # strands
        ang = np.arctan2(x, z - .02) if not m else np.arctan2(y + .02, z - .01) * .6 + x * 6 * side
        st = noise(np.stack([ang, y * .15, z * .12], 1), (26, 10, 10), 2) * .0011 + noise(np.stack([ang, y * .1, z * .1], 1), (70, 10, 10), 4) * .0005
        d = b.skull(p) - g + part * .005 - st
        d = smin(d, b.head(p, ears=False, neck=False) - g * .55, .01)     # follow temples and nape
        hz = hairline(q, m)
        hz = hz + .0022 * noise(np.stack([np.arctan2(x, y), x * 0, x * 0], 1), (22, 1, 1), 8)
        d = smax(d, (hz - z) * .62, .009)
        # keep the ears free
        s = b.fold(p) - HEAD_C
        if m:
            d = smax(d, -ellipsoid(s, (.084, -.012, -.002), (.017, .021, .031)), .006)
        return d

    kind = style.get('hair', 'short')

    def f(p):
        d = cap(p)
        if kind == 'bun':
            q = p - HEAD_C
            c = V(0, -.112, .034)
            a = q - c
            tw = np.arctan2(a[:, 0], a[:, 2]); r = length(a)
            bun = ellipsoid(a, (0, 0, 0), (.054, .043, .052)) - .0020 * np.sin(tw * 2 + r * 260)
            d = smin(d, bun, .010)
            ring = np.sqrt((np.sqrt(a[:, 0] ** 2 + a[:, 2] ** 2) - .050) ** 2 + (a[:, 1] - .018) ** 2) - .0095   # string of jasmine
            d = smin(d, ring - .0018 * np.cos(tw * 18), .002)
        if kind == 'braid': d = smin(d, ellipsoid(p, (.022, -.100, 1.545), (.034, .028, .030)), .02)
        if kind == 'pony': d = smin(d, ellipsoid(p, (0, -.098, 1.672), (.030, .028, .028)), .02)
        return d

    def paint(p, n, px):
        q = p - HEAD_C
        x, y, z = q.T
        px.rough[:] = .50
        ang = np.arctan2(x, z - .02) if not m else np.arctan2(y + .02, z - .01) * .6 + x * 6 * side
        s = noise(np.stack([ang, y * .15, z * .12], 1), (60, 10, 10), 2) * .5 + noise(np.stack([ang, y * .1, z * .1], 1), (160, 10, 10), 4) * .5
        px.rgb *= (1.0 + .38 * s)[:, None]
        px.mul(smoothstep(.012, .0, z - hairline(q, m)) * .3, .75)
        if kind == 'bun':
            a = q - V(0, -.112, .034)
            g_ = np.sqrt((np.sqrt(a[:, 0] ** 2 + a[:, 2] ** 2) - .050) ** 2 + (a[:, 1] - .018) ** 2) < .0125
            px.put(g_ * 1.0, (.93, .91, .84))

    hi = (.13, .12, 1.76); lo = (-.13, -.20, 1.46)
    out = [Part('hair', HAIR, f, lo, hi,   .0028, 470 if m else 430, 95, paint, sym=False, uv=1.1, hide=.004)]

    def strand_paint(p, n, px):
        px.rough[:] = .5
        px.rgb *= (1 + .3 * noise(p, (300, 300, 40), 4))[:, None]

    if kind == 'braid':
        # worn over the right shoulder, resting on the clothes
        raw = [(.030, -.100, 1.540, .021), (.066, -.070, 1.480, .021), (.088, -.010, 1.440, .020), (.092, .050, 1.400, .020), (.088, .100, 1.320, .019), (.080, .130, 1.230, .017), (.074, .130, 1.140, .014), (.070, .125, 1.085, .011)]
        pts = []
        for i, (x_, y_, z_, r_) in enumerate(raw):
            c = np.array([[x_, y_, z_]], F)
            for _ in range(12):
                if i: c = c + gradient(style['over'], c, .004) * (r_ * .85 - style['over'](c))[:, None] * .7
            pts.append((*[float(v) for v in c[0]], r_))
        pz = np.array([q_[2] for q_ in pts])[::-1]; px_ = np.array([q_[0] for q_ in pts])[::-1]; py_ = np.array([q_[1] for q_ in pts])[::-1]
        order = np.argsort(pz); pz, px_, py_ = pz[order], px_[order], py_[order]
        side_ = lambda p: p[:, 0] - np.interp(p[:, 2], pz, px_)

        def g(p):
            z = p[:, 2]
            ph = (1.6 - z) * 2 * np.pi / .052
            w = .0035 * np.abs(np.sin(ph * .5 + np.where(side_(p) > 0, np.pi / 2, 0)))
            d = path(p, pts, .02, .02) - w + .003 * np.exp(-(side_(p) / .003) ** 2)
            return smin(d, ellipsoid(p, (pts[-1][0], pts[-1][1], pts[-1][2] - .035), (.010, .009, .036)), .008)

        def gp(p, n, px):
            strand_paint(p, n, px)
            z = p[:, 2]
            ph = (1.6 - z) * 2 * np.pi / .052
            px.mul(1 - np.abs(np.sin(ph * .5 + np.where(side_(p) > 0, np.pi / 2, 0))) ** .5, .45)
            px.put(band(z, pts[-1][2] + .004, .009), (.62, .10, .16))
        out.append(Part('braid', FHAIR, g, (-.02, -.16, .99), (.17, .23, 1.60), .003, 170, 40, gp, bones=('braid',), sym=False))
    if kind == 'pony':
        pts = [(0, -.112, 1.685, .016), (0, -.150, 1.700, .024), (0, -.178, 1.655, .030), (.004, -.184, 1.57, .030), (.008, -.176, 1.49, .023), (.012, -.166, 1.42, .006)]

        def g(p):
            a = np.arctan2(p[:, 0], p[:, 1] + .15)
            return path(p, pts, .02, .02) - .0016 * noise(np.stack([a, p[:, 2] * .3, p[:, 2] * 0], 1), (5, 10, 1), 3)

        def gp(p, n, px):
            strand_paint(p, n, px)
            px.put((length(p - V(0, -.122, 1.690)) < .0215) * 1.0, (.55, .10, .16))
        out.append(Part('pony', HAIR, g, (-.06, -.23, 1.39), (.06, -.08, 1.74), .003, 170, 40, gp, bones=('pony',), sym=False))
    if style.get('moustache'):
        def g(p):
            q = b.fold(p) - HEAD_C; x, z = q[:, 0], q[:, 2]
            k = np.clip(x / .034, 0, 1)
            zc = -.0568 - .0100 * k ** 1.8
            th = .0052 * (1 - .15 * np.exp(-(x / .004) ** 2)) * (1 - .80 * smoothstep(.55, 1.0, k)) + .0003
            reg = smax(np.abs(z - zc) - th, x - .033, .003)
            d = smax(np.abs(b.head(p, ears=False, neck=False)) - .0034 * (1 - .5 * k), reg, .004)
            return smax(d, .055 - q[:, 1], .002) - .0004 * noise(p, (900, 200, 200), 6)

        def gp(p, n, px):
            px.rgb *= (.95 + .35 * noise(p, (900, 200, 200), 6))[:, None]
        out.append(Part('moustache', FHAIR, g, (-.045, .045, 1.515), (.045, .115, 1.565), .0012, 100, 24, gp, bones=('head',), hide=.004))
    return out


# ------------------------------------------------------------------ hands and feet
def hands_part(b, start, bangles=None, watch=False):
    """Skin of the forearm from `start` (0 = elbow) plus the hand."""
    def f(p):
        q = b.fold(p)
        t = (q - b.el) @ b.fd
        d = b.forearm_hand(p)
        if start < 0: d = smin(d, b.ua(q), .014)
        return smax(d, start - np.where(t < 0, (q - b.el) @ b.ad, t), .003)

    def paint(p, n, px):
        px.rough[:] = .58
        q = (b.fold(p) - b.wr) / b.hs
        t, w, m = q @ b.fd, q @ b.hf, q @ b.hn
        nail = 0
        for w1, L in ((.0290, .071), (.0098, .081), (-.0088, .075), (-.0255, .059)):
            nail = np.maximum(nail, np.exp(-(((t - .092 - L * .92) / .0060) ** 4 + ((w - w1) / .0050) ** 4)) * (m < .0165))
        px.mul(nail * .7, (1.12, .92, .90))
        kn = np.exp(-((t - .088) / .008) ** 2) + np.exp(-((t - .124) / .006) ** 2)
        px.mul(kn * (m < .004) * .22, (.78, .66, .62))
        nn = n * np.where(p[:, :1] < 0, V(-1, 1, 1), V(1, 1, 1))
        palm = smoothstep(.1, .8, nn @ b.hn) * smoothstep(-.01, .03, t)
        px.mul(palm * .55, (1.22, 1.06, 1.02))
        for w0 in (.0198, .0003, -.0185):
            px.mul(np.exp(-((w - w0) / .0013) ** 2) * smoothstep(.088, .098, t) * .5, (.55, .42, .40))
    parts = [Part('hands', SKIN, f, (-.78, -.09, .70), (.78, .12, 1.36), .0030, (720 if start > .1 else 800) if b.sex == 'm' else (700 if start > 0 else 760), 130, paint, uv=1.25)]
    if bangles:
        def g(p):
            q = b.fold(p); t = (q - b.wr) @ b.fd
            a = q - (b.wr - b.fd * .0385); h = a @ b.fd
            r = np.sqrt(((a @ b.hf) / 1.10) ** 2 + (a @ b.hn) ** 2)
            d = smax(np.abs(r - .0290) - .0034, np.abs(h) - .0125, .004) - .0010 * np.cos(h / .0083 * 2 * np.pi)
            return d

        def gp(p, n, px):
            t = (b.fold(p) - b.wr) @ b.fd
            px.put(np.ones(len(p)), (.80, .55, .16)); px.rough[:] = .3
            px.put(band(t, -.0385, .0042, .0006), bangles); px.mul(np.maximum(band(t, -.0343, .0007), band(t, -.0427, .0007)), .4)
        parts.append(Part('bangles', ACCENT, g, (-.62, -.05, .95), (.62, .07, 1.10), .0022, 150, 0, gp, bones=('forearm',), hide=.012))
    if watch:
        def g(p):
            q = p - b.wr * V(-1, 1, 1); fd = b.fd * V(-1, 1, 1); hn = b.hn * V(-1, 1, 1)
            h = q @ fd + .024
            r = np.sqrt(((q @ (b.hf * V(-1, 1, 1))) / 1.16) ** 2 + (q @ hn) ** 2)
            d = smax(np.abs(r - .0262) - .0022, np.abs(h) - .009, .002)
            c = b.wr * V(-1, 1, 1) - fd * .024 - hn * .0285
            a = p - c
            k = smax(length(a - (a @ hn)[:, None] * hn) - .0165, np.abs(a @ hn) - .0042, .002)
            return smin(d, k, .002)

        def gp(p, n, px):
            hn = b.hn * V(-1, 1, 1)
            c = b.wr * V(-1, 1, 1) - b.fd * V(-1, 1, 1) * .024
            px.put(np.ones(len(p)), (.05, .045, .045)); px.rough[:] = .4
            a = p - c; r = length(a - (a @ hn)[:, None] * hn)
            face = ((a @ hn) < -.030)
            px.put(face * (r < .0165), (.62, .62, .64)); px.put(face * (r < .0130), (.90, .90, .86))
        parts.append(Part('watch', ACCENT, g, (-.62, -.06, .95), (-.44, .07, 1.10), .0020, 110, 0, gp, bones=('forearm',), sym=False, hide=.02))
    return parts


def shoe_part(b, kind):
    def sole(p, d):
        return d

    def f(p):
        q = b.fold(p)
        if kind == 'oxford':
            d = b.foot(p, .006)
            d = smax(d, p[:, 2] - .115, .01)
            h = np.where(q[:, 1] < -.01, 0.0, .004) * smoothstep(-.02, .0, q[:, 1])
            return smax(d, h - p[:, 2], .002)
        if kind == 'sneaker':
            d = b.foot(p, .009)
            base = Loft((b.an[0] + .004, -.092, .014), (b.an[0] + .013, .204, .014), (0, 0, 1),
                        [(0, .026, .014, .014, 0), (.04, .041, .015, .014, 0), (.11, .043, .015, .014, 0), (.19, .055, .014, .014, 0),
                         (.25, .049, .014, .014, 0), (.296, .026, .013, .013, .002)], n=3.0)
            d = smin(d, base(q, cap=.012), .003)
            return smax(smax(d, p[:, 2] - .112, .01), -p[:, 2], .002)
        # flats: jutti / sandal over a bare foot
        d = b.foot(p, .001)
        return smax(d, -p[:, 2], .002)

    def paint(p, n, px):
        q = b.fold(p)
        x = q[:, 0] - b.an[0] - .008; y = q[:, 1]; z = q[:, 2]
        if kind == 'oxford':
            px.rough[:] = .38
            px.mul(smoothstep(.016, .013, z), .35)
            px.mul(band(z, .0165, .0010, .001), .4)
            px.mul(band(y, .125 - 3 * x * x * 8, .0012, .001) * (z > .02), .5)
            for i in range(4):
                px.mul(band(y, .050 + i * .014, .0022, .001) * (np.abs(x) < .013) * (z > .035), .35)
        elif kind == 'sneaker':
            px.put(smoothstep(.0290, .0275, z), (.86, .85, .82))
            px.put(band(z, .021, .0011), (.35, .35, .38))
            px.put(smoothstep(.0035, .0025, z), (.2, .2, .2))
            px.put(smoothstep(.150, .153, y - x * x * 9) * (z > .028) * (z < .05) * .9, (.84, .83, .80))
            for i in range(5):
                px.put(band(y, .038 + i * .015, .0028, .0008) * (np.abs(x) < .016) * (z > .045) * (n[:, 2] > .3), (.9, .9, .88))
            px.z2 = band(y - (z - .05) * .7, .0, .006) * (np.abs(x) > .02) * (z > .032) * (z < .075)
        else:
            up = 1 - smoothstep(.0, .0012, z - np.interp(y, [-.09, -.05, .0, .06, .095, .115, .20], [.060, .044, .030, .031, .040, .080, .09]).astype(F))
            px.z2 = 1 - up
            px.rough = np.where(up > .5, .7, .58).astype(F)
            px.mul(smoothstep(.0070, .0060, z), .35)
            edge = np.abs(z - np.interp(y, [-.09, -.05, .0, .06, .095, .115, .20], [.060, .044, .030, .031, .040, .080, .09])) < .0030
            px.put(edge * 1.0, (.78, .56, .20))
            nn = np.exp(-((y - .135) / .012) ** 2 - (x / .012) ** 2) * (z > .03)
            px.put(nn * .9, (.80, .58, .22))
    return Part('shoes', SHOES, f, (-.18, -.12, -.01), (.18, .23, .15), .0028, 400 if kind != 'flat' else 340, 80, paint, zone2=SKIN if kind == 'flat' else ACCENT, uv=.9, bones=('foot',), hide=.012)


# ------------------------------------------------------------------ cloth helpers
def creases(p, amt, seed=0):
    """Soft irregular diagonal folds."""
    w = p + .02 * np.stack([noise(p, 9, seed + 1), noise(p, 9, seed + 2), noise(p, 9, seed + 3)], 1)
    a = noise(np.stack([w[:, 0] + w[:, 2] * .55, w[:, 1], w[:, 2] - w[:, 0] * .5], 1), (9, 8, 30), seed)
    c = noise(np.stack([w[:, 0] - w[:, 2] * .6, w[:, 1], w[:, 2] + w[:, 0] * .55], 1), (8, 9, 27), seed + 5)
    return amt * (1 - 1.6 * np.minimum(np.abs(a), .62)) * .6 + amt * (1 - 1.6 * np.minimum(np.abs(c), .62)) * .4 - amt * .4


def weave(p, px, s=.03):
    px.rgb *= (1 + s * noise(p, 700, 11))[:, None]


class Sleeve:
    """Cloth tube round the arm, from the shoulder to `end` metres down the arm."""
    def __init__(s, b, end, grow, flare, seed=0):
        s.b, s.end, s.grow, s.flare, s.seed = b, end, grow, flare, seed

    def t(s, p):
        q = s.b.fold(p)
        t = (q - s.b.sh) @ s.b.ad
        u = .285 + (q - s.b.el) @ s.b.fd
        return np.where(t < .285, t, np.maximum(u, .285)).astype(F)

    def __call__(s, p):
        t = s.t(p)
        q = s.b.fold(p)
        g = s.grow + s.flare * smoothstep(.02, s.end, t)
        near_elbow = np.exp(-((t - .285) / .05) ** 2)
        cr = .0022 + .0030 * near_elbow
        ph = noise(np.stack([t, (q[:, 1]) * .25, q[:, 2] * 0], 1), (48, 20, 1), s.seed)
        d = s.b.arm(p, g) - cr * ph * smoothstep(.03, .10, t)
        return smax(d, t - s.end, .003)


def collar(b, p, h=.034, open_=.018):
    """Shirt collar: a stand hugging the neck and two pointed leaves."""
    q = b.fold(p)
    nk = b.neck(p, .0065)
    z = p[:, 2]; y = p[:, 1]
    base = 1.440 - .30 * (y + .03)
    d = smax(np.abs(nk - .004) - .0028, np.abs(z - base - h * .5) - h * .5, .003)
    d = smax(d, -(capsule(p, (0, .05, 1.47 - .02), (0, .08, 1.40), open_, open_ * .3)), .003)
    # leaf
    A = V(.013, .052, 1.434); B = V(.048, .070, 1.386); C = V(.064, .012, 1.450)
    n = np.cross(B - A, C - A); n /= np.linalg.norm(n)
    if n[1] < 0: n = -n
    h_ = (q - A) @ n
    def edge(P, Q, R):
        e = Q - P; m = np.cross(e, n); m /= np.linalg.norm(m)
        if (R - P) @ m > 0: m = -m
        return (q - P) @ m
    tri = np.maximum(np.maximum(edge(A, B, C), edge(B, C, A)), edge(C, A, B))
    leaf = smax(np.abs(h_ - .004 + 9 * (q[:, 0] - .036) ** 2) - .0034, tri - .004, .003)
    return smin(d, leaf, .004)


# ------------------------------------------------------------------ upper garments
def shirt_part(b, style):
    """Half or full sleeve shirt, tucked (belt) or worn out."""
    out = style.get('hem', .80); tuck = style.get('tuck', False)
    sl = Sleeve(b, style.get('sleeve', .20), .0085, style.get('flare', .012), 21)
    hw = .162 if b.sex == 'm' else .168
    rows = [(0, hw, .124, .128, 0), (.10, hw * .985, .123, .122, 0), (.20, hw * .955, .126, .112, 0), (.32, hw * .945, .126, .110, 0),
            (.44, hw * .965, .124, .118, -.004), (.52, hw * .90, .108, .116, -.010), (.58, hw * .70, .078, .098, -.012)]
    if not tuck: rows[0] = (0, hw * 1.185, .134, .138, 0); rows[1] = (.10, hw * 1.09, .129, .130, 0)
    body = Loft((0, 0, .80), (0, 0, 1.5), (0, 1, 0), rows, n=2.35)
    tee = style.get('tee')
    khaki = style.get('khaki')
    kurti = style.get('kurti')

    def cloth(p):
        z = p[:, 2]
        g = b.torso(p, .010)
        lo = body(p, 0, cap=-1) if not kurti else b.torso(p, .013)
        d = smin(g, smax(lo, z - 1.36, .05), .02)
        if tuck:
            d = d - .006 * np.exp(-((z - 1.035) / .030) ** 2) + .017 * smoothstep(1.018, .996, z)
        else:
            d = d - (.016 * smoothstep(1.02, out, z) if kurti else 0)
        d = d - creases(p, .0034, 31) * smoothstep(1.44, 1.36, z)
        a = np.arctan2(p[:, 0], p[:, 1])
        d = d - .0028 * noise(np.stack([a, z * .10, z * 0], 1), (4.2, 18, 1), 9) * smoothstep(1.20, 1.0, z)
        return d

    def f(p):
        z = p[:, 2]
        d = smin(cloth(p), sl(p), .045)
        if out < .98 and not tuck:
            hem = out + (.014 * np.exp(-((np.abs(p[:, 0]) - .17) / .05) ** 2) if not tee else 0)
        else:
            hem = .972
        d = smax(d, hem - z, .003)
        if tee:
            d = smax(d, -b.neck(p, -.012), .003)
            nk = smax(np.abs(b.neck(p, .007)) - .004, np.abs(z - 1.440 + .42 * (p[:, 1] + .03)) - .009, .003)
            d = smin(d, nk, .006)
        else:
            d = smax(d, -b.neck(p, -.012), .004)
            d = smin(d, collar(b, p), .003)
        d = smax(d, z - 1.485, .003)
        q = p
        if not tee and not kurti:
            pl = smoothstep(.0175, .0155, np.abs(q[:, 0])) * (q[:, 1] > .03)
            d = d - .0014 * pl
        if style.get('pocket', not tee):
            s = np.maximum(np.abs(q[:, 0] + .082) - .043, np.abs(z - 1.275) - .048)
            d = d - .0016 * smoothstep(.001, -.001, s) * (q[:, 1] > .03)
            if khaki:
                s2 = np.maximum(np.abs(q[:, 0] - .082) - .043, np.abs(z - 1.275) - .048)
                d = d - .0016 * smoothstep(.001, -.001, s2) * (q[:, 1] > .03)
                fl = np.maximum(np.abs(np.abs(q[:, 0]) - .082) - .045, np.abs(z - 1.316 + .25 * np.abs(np.abs(np.abs(q[:, 0]) - .082))) - .013)
                d = d - .0018 * smoothstep(.001, -.001, fl) * (q[:, 1] > .03)
        return d

    def paint(p, n, px):
        x, y, z = p.T
        weave(p, px)
        t = sl.t(p)
        on = (y > .03) & (np.abs(n[:, 1]) > .3) & (t < .06)
        if not tee and not kurti:
            px.mul(band(np.abs(x), .0165, .0008) * on * (z < 1.43), .62)
            for i in range(7):
                zc = 1.405 - i * .082
                r = np.sqrt(x * x + (z - zc) ** 2)
                px.put((1 - smoothstep(.0046, .0052, r)) * on, (.80, .78, .72) if not khaki else (.35, .25, .14))
                px.mul(band(r, .0054, .0008) * on, .5)
        px.mul(band(t, sl.end - .020, .0008) * (np.abs(x) > .2), .62)
        if out < .98 and not tuck:
            px.mul(band(z, out + .018, .0008), .7)
        if style.get('pocket', not tee):
            for s in ((-1, 1) if khaki else (-1,)):
                u = np.maximum(np.abs(x - s * .082) - .043, np.abs(z - 1.275) - .048)
                px.mul(band(u, 0, .0010) * on, .55); px.mul(band(u, -.004, .0005) * on, .75)
                if khaki:
                    r = np.sqrt((x - s * .082) ** 2 + (z - 1.310) ** 2)
                    px.put((1 - smoothstep(.0040, .0046, r)) * on, (.35, .25, .14))
                    fl = np.maximum(np.abs(x - s * .082) - .045, np.abs(z - 1.316 + .25 * np.abs(np.abs(x - s * .082))) - .013)
                    px.mul(band(fl, 0, .0010) * on, .55)
        pat = style.get('pattern')
        if pat == 'check':
            u = np.where(t > .05, t, x); v = np.where(t > .05, y, z)
            a = np.maximum(band(np.mod(u, .034), .017, .0016), band(np.mod(v, .034), .017, .0016))
            c = np.maximum(band(np.mod(u, .034), .0045, .0007), band(np.mod(v, .034), .0045, .0007))
            px.z2 = np.maximum(a * .55, c * .40)
        elif pat == 'chest':       # broad band across the chest and a small print
            px.z2 = band(z, 1.270, .042) * (t < .04) * 1.0
            px.put((band(z, 1.316, .0022) + band(z, 1.224, .0022)) * (t < .04), (.93, .91, .86))
        elif pat == 'block':       # small block-print buti
            g = .052
            i = np.floor(z / g); u = np.mod(np.arctan2(x, y + .01) * .16 + .5 * g * np.mod(i, 2), g) - g / 2; v = np.mod(z, g) - g / 2
            r = np.sqrt(u * u + v * v); a = np.arctan2(u, v)
            px.z2 = (r < .0085 * (.72 + .28 * np.cos(a * 5))) * (t < .04) * 1.0
            px.z2 = np.maximum(px.z2, band(z, out + .022, .012) * .95)
            px.z2 = np.maximum(px.z2, band(t, sl.end - .014, .009) * (np.abs(x) > .15))
        if tuck:
            px.mul(smoothstep(1.0, .985, z) * .5, .5)
        if tee or kurti:
            px.mul(band(b.neck(p, .007), 0, .0062) * band(z, 1.440 - .42 * (y + .03), .0100, .002) * .3, .75)
    lo = (-.52, -.20, out - .03 if not tuck else .95); hi = (.52, .22, 1.50)
    return Part('top', TOP, f, lo, hi, .0042, style.get('tris', 1000), 270, paint, zone2=ACCENT, uv=.95, skirt=out < .85, sym=False, hide=.010)


def tunic_part(b, style):
    """Kurta or kameez: sleeves, body and slit skirt to the knee as one garment."""
    m = b.sex == 'm'
    hem = style.get('hem', .50)
    sl = Sleeve(b, style.get('sleeve', .50), .0090 if m else .0085, style.get('flare', .010), 41)
    if m:
        rows = [(-.46, .212, .150, .150, 0), (-.30, .204, .142, .146, 0), (-.12, .192, .134, .140, 0), (0, .184, .130, .136, 0), (.10, .178, .126, .126, 0), (.20, .172, .126, .114, 0),
                (.32, .158, .126, .111, 0), (.44, .154, .123, .118, -.004), (.52, .140, .108, .116, -.010), (.58, .115, .080, .100, -.012)]
    else:
        rows = [(-.46, .236, .158, .160, 0), (-.30, .222, .148, .154, 0), (-.12, .202, .132, .146, 0), (0, .190, .118, .138, 0), (.10, .180, .112, .130, 0), (.20, .154, .110, .106, 0),
                (.28, .140, .106, .092, 0), (.36, .143, .108, .094, 0), (.44, .147, .118, .100, -.004), (.52, .134, .102, .102, -.010), (.58, .100, .074, .092, -.012)]
    body = Loft((0, 0, .80), (0, 0, 1.5), (0, 1, 0), rows, n=2.4)
    if style.get('pants_only_skirt'):
        pass

    def folds(p):
        z = p[:, 2]; a = np.arctan2(p[:, 0], p[:, 1] + .0)
        k = smoothstep(1.02, hem, z)
        w = a + .15 * noise(p, 6, 3)
        return (.0025 + .012 * k) * noise(np.stack([w, z * .12, z * 0], 1), (3.6, 10, 1), 12) + .0045 * k * np.sin(w * 11 + 1.5 * noise(p, 5, 4))

    def slit(p):
        """0 at the slit line, metres away from it."""
        return np.abs(p[:, 1] + .004)

    def f(p):
        z = p[:, 2]
        d = smin(b.torso(p, .0105), smax(body(p, 0, cap=-1), z - 1.36, .05), .02)
        d = d - folds(p) - creases(p, .0032, 33) * smoothstep(1.44, 1.36, z) * smoothstep(.85, 1.0, z)
        d = d + .008 * np.exp(-(slit(p) / .008) ** 2) * smoothstep(.80, .72, z)
        d = smin(d, sl(p), .042)
        d = smax(d, hem - z, .004)
        # hollow the hem so the legs come out of a tube, not a plug
        if m:
            nk = smax(np.abs(b.neck(p, .0095)) - .0036, np.abs(z - 1.452 + .28 * (p[:, 1] + .03)) - .018, .003)
            d = smax(d, -b.neck(p, -.012), .003)
            d = smin(d, nk, .005)
            d = d - .0016 * smoothstep(.021, .019, np.abs(p[:, 0])) * (p[:, 1] > .03) * smoothstep(1.13, 1.135, z)
        else:
            d = smax(d, -b.neck(p, -.012), .003)
        return smax(d, z - 1.485, .003)

    def paint(p, n, px):
        x, y, z = p.T
        weave(p, px)
        t = sl.t(p)
        on = (y > .03) * (t < .05)
        px.mul(np.exp(-(slit(p) / .006) ** 2) * (z < .79), .35)
        if m:
            px.mul(band(np.abs(x), .0205, .0009) * on * (z > 1.13) * (z < 1.435), .6)
            px.mul(band(z, 1.131, .0010) * (np.abs(x) < .021) * on, .6)
            px.z2 = np.maximum(band(np.abs(x), .0165, .0016), 0) * on * (z > 1.135) * (z < 1.45)
            v = np.mod(z, .014) - .007
            px.z2 = np.maximum(px.z2, (np.sqrt((np.abs(x) - .0095) ** 2 + v * v) < .0026) * on * (z > 1.14) * (z < 1.44))
            for i in range(4):
                r = np.sqrt(x * x + (z - 1.415 + i * .066) ** 2)
                px.put((1 - smoothstep(.0042, .0048, r)) * on, (.82, .70, .42))
            nk = band(z, 1.452 - .28 * (y + .03), .019, .001) * (np.abs(b.neck(p, .008)) < .007)
            px.z2 = np.maximum(px.z2, nk * band(np.mod(np.arctan2(x, y) * 9, 1), .5, .22, .05) * .8)
            px.mul(band(z, hem + .022, .0010), .7)
            px.mul(band(t, sl.end - .030, .0010) * (np.abs(x) > .2), .7)
        else:
            # round neck with skin showing, yoke embroidery, printed buti and border
            e = np.sqrt((x / .064) ** 2 + ((z - 1.452) / .078) ** 2)
            fr = (y > -.02)
            skin = (1 - smoothstep(.985, 1.0, e)) * fr
            skin = np.maximum(skin, (z > 1.440) * (b.neck(p, .010) < .004) * 1.0)
            g = .046
            i = np.floor(z / g)
            u = np.mod(np.arctan2(x, y + .01) * .17 + .5 * g * np.mod(i, 2), g) - g / 2
            u = np.where(t > .05, np.mod(y + .5 * g * np.mod(np.floor(t / g), 2), g) - g / 2, u)
            v = np.where(t > .05, np.mod(t, g), np.mod(z, g)) - g / 2
            r = np.sqrt(u * u + v * v); a = np.arctan2(u, v)
            buti = (r < .0070 * (.65 + .35 * np.cos(a * 4))) * (z < 1.30) * 1.0
            gold = np.maximum(band(e, 1.07, .05, .01) * fr, band(e, 1.24, .02, .008) * fr * band(np.mod(np.arctan2(x, z - 1.452) * 7, 1), .5, .33, .05))
            gold = np.maximum(gold, band(z, hem + .030, .020) * (.72 + .28 * band(np.mod(np.arctan2(x, y) * 7, 1), .5, .22, .04)))
            gold = np.maximum(gold, band(z, hem + .060, .0026))
            gold = np.maximum(gold, band(t, sl.end - .018, .014) * (np.abs(x) > .15))
            gold = np.maximum(gold, buti * .85)
            px.z2 = gold * (1 - skin)
            sk = skin[:, None]
            px.skin = skin
    return Part('top', TOP, f, (-.62, -.24, hem - .03), (.62, .24, 1.50), .0046, style.get('tris', 1250), 320 if m else 200, paint, zone2=ACCENT, uv=.95, skirt=True, sym=False, hide=.010)


# ------------------------------------------------------------------ lower garments
def trousers_part(b, style):
    top = style.get('top', 1.0); belt = style.get('belt', False)
    kind = style.get('cut', 'straight')
    hx, kx, ax = b.hip[0], b.kn[0], b.an[0]
    T = {  # half width, front, back along the leg from hip height .895 downwards
        'straight': [(0, .088, .100, .112, 0), (.12, .087, .095, .096, 0), (.24, .078, .084, .083, 0), (.41, .070, .074, .074, 0), (.60, .067, .066, .078, 0), (.75, .066, .070, .074, 0), (.845, .066, .078, .072, 0)],
        'jeans': [(0, .088, .098, .110, 0), (.12, .085, .092, .093, 0), (.24, .073, .080, .078, 0), (.41, .062, .070, .064, 0), (.52, .061, .056, .071, 0), (.62, .056, .050, .064, 0), (.75, .049, .047, .052, 0), (.830, .050, .052, .052, 0)],
        'salwar': [(0, .092, .104, .114, 0), (.12, .092, .102, .104, 0), (.24, .088, .096, .098, 0), (.41, .083, .090, .092, 0), (.56, .078, .080, .088, 0), (.68, .070, .068, .076, 0), (.76, .054, .055, .058, 0), (.800, .046, .047, .049, 0), (.830, .048, .050, .052, 0)],
    }[kind]
    leg = Loft((hx, 0, .895), (ax, -.012, .895 - T[-1][0]), (0, 1, 0), T, n=2.15)
    bottom = .895 - T[-1][0]
    slim = style.get('slim', 0.0)
    amp = {'straight': .0040, 'jeans': .0038, 'salwar': .0085}[kind]

    def f(p):
        q = b.fold(p); z = p[:, 2]
        a = np.arctan2(q[:, 0] - hx, q[:, 1])
        kn = np.exp(-((z - .47) / .07) ** 2); an = np.exp(-((z - bottom - .05) / .05) ** 2); cr = np.exp(-((z - .84) / .06) ** 2) * (q[:, 1] > 0)
        w = noise(np.stack([a * .16 + z * .18, z + .10 * np.sin(a), p[:, 0] * 0 + (p[:, 0] > 0)], 1), (9, 34, 1), 51)
        fold = amp * w * (.30 + .9 * kn + 1.0 * an + .9 * cr)
        if kind == 'salwar':
            fold = fold * .5 + .0062 * np.sin(a * 9 + 2 * noise(p, 7, 5)) * smoothstep(.95, .3, z) + .002 * np.sin(a * 17) * smoothstep(.16, .11, z)
        if kind == 'straight':   # pressed crease
            fold = fold + .0045 * np.exp(-(a / .10) ** 2) * smoothstep(.95, .75, z)
        d = leg(q, 0, cap=.004) - fold + slim * smoothstep(.45, .65, z)
        up = b.torso(p, .010 - slim)
        up = smax(up, .835 - z, .05)
        d = smin(d, up, .035)
        # crotch depth
        d = smin(d, ellipsoid(p, (0, .000, .862), (.050, .092, .050)), .05)
        d = smax(d, z - top, .003)
        if belt:
            d = d - .0022 * band(z, top - .018, .014, .007)
        return d

    def paint(p, n, px):
        x, y, z = p.T; ax_ = np.abs(x)
        weave(p, px, .035 if kind != 'jeans' else .07)
        a = np.arctan2(ax_ - hx, y)
        px.mul(band(np.abs(a) - np.pi / 2, 0, .012, .012) * (z < .93) * .5, .72)     # side seams
        px.mul(band(x, 0, .0009) * (z < 1.0) * (z > .80) * .6, .6)
        if kind == 'jeans':
            fade = np.exp(-((ax_ - hx) / .045) ** 2) * (y > 0) * (.8 * np.exp(-((z - .68) / .13) ** 2) + .35 * np.exp(-((z - .40) / .08) ** 2)) + .35 * np.exp(-((ax_ - hx) / .05) ** 2) * (y < 0) * np.exp(-((z - .86) / .08) ** 2)
            px.rgb *= (1 + .38 * fade)[:, None]
            px.put(band(np.abs(a) - np.pi / 2, .03, .006, .006) * (z < .93) * .35, (.72, .50, .25))
            px.put(band(z, bottom + .018, .0010) * .7, (.72, .50, .25))
            pk = np.maximum(np.abs(ax_ - .085) - .050, np.abs(z - .905) - .055 + .25 * np.abs(ax_ - .085))
            px.put(band(pk, 0, .0012) * (y < -.03) * .6, (.72, .50, .25)); px.mul(band(pk, .001, .002) * (y < -.03), .7)
        if belt:
            m = band(z, top - .018, .0165, .0006)
            px.put(m, (.055, .036, .028)); px.rough = px.rough * (1 - m) + .4 * m
            bk = np.maximum(np.abs(x) - .019, np.abs(z - top + .018) - .014) * -1
            fr = (y > .05)
            px.put(smoothstep(-.0004, .0004, bk) * fr, (.66, .62, .52)); px.put(smoothstep(.0036, .0044, bk) * fr, (.10, .06, .045))
            for s in (-.10, .10, -.05):
                pass
            pk = np.abs((ax_ - .128) * .85 + (z - .93) * .35)
            px.mul(band(pk, 0, .0014) * (y > .02) * (z < top - .035) * (z > .86) * .8, .5)
        if kind == 'salwar':
            px.z2 = band(z, bottom + .018, .012)
    return Part('bottom', BOTTOM, f, (-.24, -.20, bottom - .02), (.24, .20, top + .02), .0045, style.get('tris', 820), style.get('lod', 215), paint, zone2=ACCENT, uv=.8, sym=False, hide=.012)


def sari_parts(b):
    rows = [(0, .186, .148, .168, .010), (.10, .188, .142, .166, .006), (.25, .190, .134, .164, 0), (.45, .194, .130, .160, 0), (.65, .198, .128, .152, 0), (.78, .200, .124, .146, 0),
            (.86, .194, .118, .140, 0), (.93, .184, .114, .128, 0), (.98, .164, .110, .108, 0), (1.02, .150, .108, .094, 0)]
    hem = .030
    sk = Loft((0, 0, hem), (0, 0, 1.05), (0, 1, 0), rows, n=2.2)

    def skirt(p):
        z = p[:, 2]
        a = np.arctan2(p[:, 0] - .02, p[:, 1])
        dn = smoothstep(1.00, .10, z)
        g = np.exp(-(a / (.30 + .16 * dn)) ** 4)               # pleats fan out in front
        w = a / (.62 + .38 * dn)
        pl = .5 + .5 * np.cos(w * 8 * 2 * np.pi)
        pleat = (.0025 + .0060 * dn) * (pl - .5) * g
        sway = (.0035 + .0060 * dn) * noise(np.stack([a + z * .55, z * .25, z * 0], 1), (3.4, 9, 1), 61) * (1 - g)
        drape = .0040 * noise(np.stack([z * 1.0 + a * .13, a * .1, a * 0], 1), (19, 8, 1), 62) * (1 - g) * smoothstep(.25, .6, z)
        return smax(sk(p, 0, cap=.004) - pleat - sway - drape, hem - z, .004)

    sl = Sleeve(b, .155, .0070, .004, 71)

    def blouse(p):
        z = p[:, 2]
        d = b.torso(p, .0080) - creases(p, .0025, 35)
        d = smin(d, sl(p), .035)
        return smax(smax(smax(d, -b.neck(p, -.012), .003), z - 1.48, .003), .97 - z, .003)

    def blouse_paint(p, n, px):
        x, y, z = p.T
        weave(p, px)
        t = sl.t(p)
        e = np.sqrt((x / .070) ** 2 + ((z - 1.452) / .070) ** 2)
        eb = np.sqrt((x / .075) ** 2 + ((z - 1.452) / .105) ** 2)
        e = np.where(y > -.02, e, eb)
        px.skin = np.maximum(1 - smoothstep(.985, 1.0, e), (z > 1.438) * (b.neck(p, .010) < .004))
        px.z2 = np.maximum(band(e, 1.06, .05, .01), band(t, .142, .012) * (np.abs(x) > .12))

    def skirt_paint(p, n, px):
        x, y, z = p.T
        weave(p, px)
        a = np.arctan2(x - .02, y)
        bd = band(z, hem + .036, .034)
        mot = band(np.mod(a * 9, 1), .5, .20, .05) * band(z, hem + .036, .014, .002)
        px.z2 = bd * (1 - .75 * mot)
        px.z2 = np.maximum(px.z2, band(z, hem + .082, .0030))
        g = .075
        i = np.floor(z / g)
        u = np.mod(a * .19 + .5 * g * np.mod(i, 2), g) - g / 2; v = np.mod(z, g) - g / 2
        px.z2 = np.maximum(px.z2, (np.abs(u) + np.abs(v) * .7 < .0062) * (z > .15) * .9)
        dn = smoothstep(1.00, .10, z)
        w = a / (.62 + .38 * dn); pl = .5 + .5 * np.cos(w * 8 * 2 * np.pi)
        px.mul(np.exp(-(a / (.30 + .16 * dn)) ** 4) * smoothstep(.75, .0, pl) * .80, .46)

    # pallu: across the front from the right hip to the left shoulder, then down the back
    A = V(.125, 0, 1.000); B = V(-.098, 0, 1.435)
    e = (B - A) / np.linalg.norm(B - A); nn = V(e[2], 0, -e[0])      # nn points to upper right in x,z

    def bandc(p):
        """(signed distance across the front band / half width, metres along)"""
        r = p - A
        s = r @ e; c = r @ nn
        L = float(np.linalg.norm(B - A))
        up = np.interp(s, [-.10, 0, .20, .36, L], [.080, .080, .078, .062, .048]).astype(F)
        dn = np.interp(s, [-.10, 0, .12, .28, .40, L], [.200, .200, .205, .150, .070, .050]).astype(F)
        return np.where(c > 0, c - up, -c - dn), s, c, up, dn

    def under(p):
        return smin(smin(b.torso(p, .010), sl(p) - .001, .035), sk(p, .004, cap=.004), .02)

    HB = .800

    def pallu(p):
        x, y, z = p.T
        c, s, cc, up, dn = bandc(p)
        pf = .0062 * np.sin((cc / (up + dn)) * 2 * np.pi * 3.5 + 1.2 * noise(p, 6, 6)) * smoothstep(.05, .35, s) + .0020 * noise(p, (12, 12, 26), 7)
        fr = smax(c, -.03 - y, .02)
        fr = smax(fr, (.992 + .10 * np.maximum(-x, 0)) - z, .01)
        xb = -.098 + .020 * smoothstep(1.40, 1.0, z)
        wb = .056 + .040 * smoothstep(1.42, 1.05, z)
        pb = .0060 * np.sin((x - xb) / wb * 7.5 + .8 * noise(p, 5, 8))
        bk = smax(smax(np.abs(x - xb) - wb, y - .02, .02), HB - z, .004)
        reg = smin(fr, bk, .02)
        off = (.0085 + np.where(y > -.02, pf, pb)) * np.where(y > -.02, .25 + .75 * smoothstep(.99, 1.06, z), 1)
        sh = np.abs(under(p) - off - .0055) - .0050
        return smax(sh, reg, .004)

    def pallu_paint(p, n, px):
        x, y, z = p.T
        weave(p, px)
        c, s, cc, up, dn = bandc(p)
        xb = -.098 + .020 * smoothstep(1.40, 1.0, z); wb = .056 + .040 * smoothstep(1.42, 1.05, z)
        f_ = y > -.02
        edge = np.where(f_, -c, wb - np.abs(x - xb))
        px.z2 = 1 - smoothstep(.017, .018, edge)
        px.z2 = np.maximum(px.z2, band(edge, .023, .0014))
        end = (~f_) * (z < HB + .13)
        px.z2 = np.maximum(px.z2, end * (band(z, HB + .028, .026) + band(z, HB + .075, .010) + band(z, HB + .105, .004)))
        g = .060; u = np.mod(x + z * .3, g) - g / 2; v = np.mod(z - x * .3, g) - g / 2
        px.z2 = np.clip(np.maximum(px.z2, (np.abs(u) + np.abs(v) * .7 < .0055) * .9), 0, 1)
        px.mul((n @ V(0, 1, 0) * np.where(f_, 1, -1) < -.3) * .5, .6)
    return [Part('sari', BOTTOM, skirt, (-.27, -.24, 0), (.27, .24, 1.06), .0044, 900, 190, skirt_paint, zone2=ACCENT, uv=.9, skirt=True, sym=False, hide=.010),
            Part('blouse', TOP, blouse, (-.42, -.18, .95), (.42, .20, 1.47), .0042, 480, 150, blouse_paint, zone2=ACCENT, uv=.95, sym=False, hide=.012),
            Part('pallu', BOTTOM, pallu, (-.26, -.22, HB - .03), (.26, .22, 1.50), .0030, 520, 110, pallu_paint, zone2=ACCENT, uv=.95, sym=False, hide=.004)]


def dupatta_part(b, top_f):
    """Scarf: a U across the chest with both ends hanging behind the shoulders."""
    HB = .82

    def f(p):
        q = b.fold(p); x, y, z = q.T
        # front U: centre line drops from shoulder (.105,1.43) to chest (0,1.285)
        zc = 1.288 + 6.6 * x ** 2 + 480 * x ** 4 * .9
        w = .046 + .010 * np.exp(-(x / .05) ** 2)
        slope = 13.2 * x + 1728 * x ** 3
        dist = (z - zc) / np.sqrt(1 + slope ** 2)
        fr = smax(np.abs(dist) - w * (1 - .35 * smoothstep(.05, .12, x)), -.02 - y, .02)
        fr = smax(fr, x - .150, .01)
        xb = .100 + .012 * smoothstep(1.4, .9, z); wb = .044 + .014 * smoothstep(1.42, 1.0, z)
        bk = smax(smax(np.abs(x - xb) - wb, y - .02, .02), HB - z, .004)
        reg = smin(fr, bk, .015)
        ff = .0055 * np.sin(dist / w * 6.5 + .8 * noise(p, 7, 3))
        fb = .0055 * np.sin((x - xb) / wb * 6.5 + .7 * noise(p, 5, 9))
        off = .0080 + np.where(y > -.02, ff, fb)
        return smax(np.abs(top_f(p) - off - .0055) - .0050, reg, .004)

    def paint(p, n, px):
        q = b.fold(p); x, y, z = q.T
        weave(p, px)
        fr = y > -.02
        zc = 1.288 + 6.6 * x ** 2 + 432 * x ** 4
        w = (.046 + .010 * np.exp(-(x / .05) ** 2)) * (1 - .35 * smoothstep(.05, .12, x))
        dist = (z - zc) / np.sqrt(1 + (13.2 * x + 1728 * x ** 3) ** 2)
        xb = .100 + .012 * smoothstep(1.4, .9, z); wb = .044 + .014 * smoothstep(1.42, 1.0, z)
        e = np.where(fr, w - np.abs(dist), wb - np.abs(x - xb))
        px.z2 = band(e, .008, .0042, .001)
        px.z2 = np.maximum(px.z2, (~fr) * (band(z, HB + .025, .020) + band(z, HB + .062, .004)))
        px.z2 = np.clip(px.z2, 0, 1)
    return Part('dupatta', ACCENT, f, (-.20, -.21, HB - .03), (.20, .22, 1.50), .0030, 500, 110, paint, zone2=TOP, uv=.95, sym=False, hide=.004)


def backpack_parts(b, top_f):
    def bag(p):
        x, y, z = p.T
        r = box(p, (0, -.205, 1.195), (.142, .072, .205), .055)
        r = r - .010 * np.exp(-((z - 1.12) / .12) ** 2 - (x / .10) ** 2) * (y < -.2)
        pk = box(p, (0, -.272, 1.105), (.108, .030, .092), .028)
        r = smin(r, pk, .006)
        r = smin(r, path(p, [(-.03, -.165, 1.392), (-.022, -.165, 1.425), (.022, -.165, 1.425), (.03, -.165, 1.392)], .006, .004), .004)
        return r - .0018 * noise(p, (14, 14, 22), 4)

    def straps(p):
        q = b.fold(p); x, y, z = q.T
        xb = .098 + .012 * smoothstep(1.35, 1.1, z)
        reg = smax(np.abs(x - xb) - .026, 1.075 - z, .01)
        sh = np.abs(top_f(p) - .0065) - .0060
        d = smax(sh, reg, .006)
        d = smax(d, -.16 - y, .004)
        # lower webbing back to the bag
        return smin(d, path(q, [(.112, .100, 1.085, .008), (.150, .055, 1.030, .007), (.160, -.05, 1.010, .007), (.128, -.150, 1.030, .007)], .008, .006), .008)

    def bp(p, n, px):
        x, y, z = p.T
        weave(p, px, .05)
        r = box(p, (0, -.205, 1.195), (.142, .072, .205), .055)
        px.put(band(y, -.200, .0035, .001) * (np.abs(x) > .06) * (z > 1.05), (.10, .10, .11))
        px.put(band(y, -.200, .0035, .001) * (z > 1.36), (.10, .10, .11))
        px.put(band(z, 1.172, .0030, .001) * (y < -.27) * (np.abs(x) < .10), (.10, .10, .11))
        px.put((np.abs(x - .06) < .004) * (np.abs(z - 1.158) < .014) * (y < -.27), (.75, .75, .74))
        px.z2 = np.maximum(band(z, 1.02, .022, .001), (np.sqrt(x * x + (z - 1.105) ** 2) < .024) * 1.0) * (y < -.27)

    def sp(p, n, px):
        q = b.fold(p); x, y, z = q.T
        weave(p, px, .05); px.rgb *= .82
        xb = .098 + .012 * smoothstep(1.35, 1.1, z)
        px.mul(band(np.abs(x - xb), .021, .0010), .5)
        px.put(band(z, 1.115, .010) * (y > 0), (.08, .08, .09))
    return [Part('bag', EXTRA, bag, (-.17, -.33, .97), (.17, -.10, 1.45), .005, 240, 70, bp, zone2=ACCENT, uv=.8, bones=('chest',), sym=False, hide=.012),
            Part('straps', EXTRA, straps, (-.20, -.19, .98), (.20, .20, 1.48), .0040, 260, 60, sp, uv=.8, bones=('torso',), sym=False, hide=.005)]


def helmet_parts(b):
    def shell(p, g=0.0):
        q = p - HEAD_C
        d = ellipsoid(q, (0, -.012, .026), (.1060 + g, .1300 + g, .1170 + g))
        d = smin(d, ellipsoid(q, (0, -.030, -.030), (.1020 + g, .1080 + g, .0820 + g)), .03)
        return d

    def face(p):
        q = b.fold(p) - HEAD_C
        x, y, z = q.T
        # opening in side view: from brow down past the jaw
        a = smax(z - .046 - .10 * (y - .07), .012 + .10 * (z + .03) - y, .03)
        return a

    def f(p):
        q = b.fold(p) - HEAD_C
        x, y, z = q.T
        d = shell(p)
        d = smax(d, -(shell(p, -.018)), .004)
        d = smax(d, -face(p), .006)
        d = smax(d, -.082 - z + .12 * (y + .05), .008)
        rim = smax(np.abs(shell(p) + .004) - .006, np.abs(face(p)) - .006, .003)
        rim = smax(rim, -.080 - z + .12 * (y + .05), .004)
        d = smin(d, rim, .003)
        # peak
        pk = smax(np.abs(z - .060 + .22 * (y - .10) + 3.2 * x * x) - .0035, ellipsoid(q, (0, .098, .055), (.092, .068, .05)), .004)
        pk = smax(pk, -shell(p, -.006), .003)
        d = smin(d, pk, .008)
        # chin strap
        s = path(q, [(.086, .008, -.050), (.066, .020, -.092), (.030, .040, -.124), (0, .048, -.130)], .0065, .004)
        return smin(d, s, .002)

    def paint(p, n, px):
        q = b.fold(p) - HEAD_C
        x, y, z = q.T
        px.rough[:] = .28
        rim = (np.abs(face(p)) < .0085) | (-.080 - z + .12 * (y + .05) > -.012)
        px.put(rim * 1.0, (.05, .05, .055)); px.rough[rim] = .7
        inner = shell(p) < -.012
        px.put(inner * 1.0, (.07, .07, .08)); px.rough[inner] = .9
        st = (z < -.05) & (shell(p, -.012) < 0) & (y > .0)
        px.put(st * 1.0, (.06, .06, .07))
        o = ~rim & ~inner
        px.z2 = (band(x, 0, .017) + band(x, .024, .0025)) * o * (z > .03) * (y < .09)
        k = np.sqrt((y + .010) ** 2 + (z - .012) ** 2)
        px.put(o * (x > .07) * (1 - smoothstep(.0105, .0115, k)), (.25, .25, .27))
    return [Part('helmet', TOP, f, (-.15, -.18, 1.44), (.15, .19, 1.78), .0032, 620, 0, paint, zone2=ACCENT, uv=1, bones=('head',), sym=False)]


def make(look):
    m = Body('m'); w = Body('f')
    if look == 'shirt':
        return m, [head_part(m, dict(stubble=.30)), *hair_part(m, dict(vol=.013, side=1, quiff=.010)), shirt_part(m, dict(tuck=True, sleeve=.205, flare=.013, tris=960)),
                   trousers_part(m, dict(top=1.005, belt=True)), *hands_part(m, -.115, watch=True), shoe_part(m, 'oxford')]
    if look == 'kurta':
        return m, [head_part(m, dict(stubble=.55)), *hair_part(m, dict(vol=.010, side=-1, quiff=.004, moustache=True)), tunic_part(m, dict(hem=.52, sleeve=.505, flare=.006)),
                   trousers_part(m, dict(top=.80, cut='straight', slim=.012, tris=560, lod=150)), *hands_part(m, .185), shoe_part(m, 'flat')]
    if look == 'salwar':
        t = tunic_part(w, dict(hem=.49, sleeve=.40, flare=.004, tris=990))
        dp = dupatta_part(w, t.f)
        return w, [head_part(w, dict(bindi=(.45, .03, .06))), *hair_part(w, dict(vol=.014, hair='braid', over=lambda p: np.minimum(t.f(p), dp.f(p)))), t, trousers_part(w, dict(top=.78, cut='salwar', slim=.014, tris=460, lod=150)),
                   dp, *hands_part(w, .085, bangles=(.55, .05, .10)), shoe_part(w, 'flat')]
    if look == 'sari':
        return w, [head_part(w, dict(bindi=(.55, .03, .05))), *hair_part(w, dict(vol=.014, hair='bun')), *sari_parts(w), *hands_part(w, -.150, bangles=(.10, .35, .20)), shoe_part(w, 'flat')]
    if look == 'student':
        t = shirt_part(w, dict(tee=True, kurti=True, hem=.84, sleeve=.190, flare=.009, pattern='chest', pocket=False, tris=820))
        return w, [head_part(w, {}), *hair_part(w, dict(vol=.014, hair='pony')), t, trousers_part(w, dict(top=.90, cut='jeans', slim=.008, tris=590, lod=190)),
                   *backpack_parts(w, t.f), *hands_part(w, -.120), shoe_part(w, 'sneaker')]
    if look == 'driver':
        return m, [head_part(m, dict(stubble=.75)), *hair_part(m, dict(vol=.008, side=1, quiff=.003, moustache=True)), shirt_part(m, dict(khaki=True, hem=.80, sleeve=.215, flare=.014, tris=1060)),
                   trousers_part(m, dict(top=.86, cut='straight', slim=.006, tris=640)), *hands_part(m, -.105, watch=True), shoe_part(m, 'oxford')]
    raise KeyError(look)


LOOKS = ['shirt', 'kurta', 'salwar', 'sari', 'student', 'driver']
