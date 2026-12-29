"""Skin weights computed from the anatomy (so cloth and skin under it always move together)."""
import numpy as np
from sdf import *
from anatomy import NAMES

IX = {n: i for i, n in enumerate(NAMES)}


def weights(b, part, p):
    n = len(p); W = np.zeros((n, len(NAMES)), F)
    x, y, z = p.T
    q = b.fold(p); ax = q[:, 0]
    R = x > 0
    kind = part.bones[0] if part.bones else None

    def put(name, w):
        """w for a bone, already side-aware when the name has no side."""
        if name in IX: W[:, IX[name]] += w
        else:
            W[:, IX[name + 'R']] += w * R; W[:, IX[name + 'L']] += w * ~R

    if kind == 'head':
        W[:, IX['Head']] = 1; return W
    if kind == 'pony':
        W[:, IX['Head']] = smoothstep(1.30, 1.44, z) * .45 + .55
        W[:, IX['Neck']] = 1 - W[:, IX['Head']]; return W
    if kind == 'chest':
        W[:, IX['Chest']] = 1; return W
    if kind == 'forearm':
        put('ForeArm', np.ones(n, F)); return W
    if kind == 'braid':
        h = smoothstep(1.46, 1.55, z); c = smoothstep(1.10, 1.24, z)
        W[:, IX['Head']] = h; W[:, IX['Chest']] = (1 - h) * (.35 + .65 * c); W[:, IX['Spine']] = (1 - h) * .65 * (1 - c); return W

    # arms ------------------------------------------------------------
    s0 = b.sh[0] - .026
    if part.name == 'hands':
        arm = np.ones(n, F)
    elif kind == 'torso' or part.name in ('head', 'hair', 'bottom', 'sari', 'shoes'):
        arm = np.zeros(n, F)
    else:
        arm = smoothstep(-.042, .040, ax - s0 - .20 * (1.36 - z))
    te = (q - b.el) @ ((b.ad + b.fd) / np.linalg.norm(b.ad + b.fd))
    fore = smoothstep(-.045, .045, te)
    th = q - b.wr
    t, w, m = th @ b.fd / b.hs, th @ b.hf / b.hs, th @ b.hn / b.hs
    hand = smoothstep(-.026, .018, t)
    h = np.stack([t, w, m], 1)
    dth = path(h, [(.022, .024, .008), (.044, .040, .013), (.066, .050, .018), (.092, .055, .023)], .012)
    dpl = np.minimum(path(h, [(.0, .018, 0), (.080, .029, 0), (.165, .029, .010)], .012), path(h, [(.0, -.01, 0), (.08, -.01, 0), (.165, -.01, .01)], .018))
    thumb = smoothstep(.007, -.007, dth - dpl) * (t > .0) * smoothstep(.015, .04, t + (w - .024))
    tb = smoothstep(-.008, .008, (h - V(.060, .048, .017)) @ (V(.55, .8, .2) / 1.0))
    fa = smoothstep(.080, .100, t) * (1 - thumb); fb = smoothstep(.124, .140, t)
    put('UpperArm', arm * (1 - fore)); put('ForeArm', arm * fore * (1 - hand))
    put('Hand', arm * hand * (1 - thumb) * (1 - fa)); put('FingersA', arm * hand * fa * (1 - fb)); put('FingersB', arm * hand * fa * fb)
    put('ThumbA', arm * hand * thumb * (1 - tb)); put('ThumbB', arm * hand * thumb * tb)

    # legs ------------------------------------------------------------
    rest = 1 - arm
    front = smoothstep(-.09, .07, y)
    leg = smoothstep(.945, .785, z - .055 * front) if part.name != 'shoes' else np.ones(n, F)
    if part.name in ('head', 'hair', 'hands'): leg = np.zeros(n, F)
    sw = np.where(z > .80, np.interp(z, [.80, .92], [.030, .075]), .030).astype(F)
    if part.skirt or part.name in ('pallu', 'dupatta'):
        sw = np.interp(z, [.0, .50, .80, .95], [.13, .11, .10, .10]).astype(F)
    if part.name == 'shoes': sw = np.full(n, .001, F)
    rt = smoothstep(-1, 1, x / sw)
    knee_w = .075 if part.skirt else .055
    sh = smoothstep(b.kn[2] + knee_w, b.kn[2] - knee_w, z)
    ft = np.zeros(n, F); toe = np.zeros(n, F)
    if kind == 'foot':
        ft = smoothstep(b.an[2] + .045, b.an[2] + .000, z - .35 * np.maximum(y, 0))
        toe = smoothstep(b.toe[1] - .022, b.toe[1] + .022, y)
    for side, sd in (('R', rt), ('L', 1 - rt)):
        k = rest * leg * sd
        W[:, IX['Thigh' + side]] += k * (1 - sh)
        W[:, IX['Shin' + side]] += k * sh * (1 - ft)
        W[:, IX['Foot' + side]] += k * sh * ft * (1 - toe)
        W[:, IX['Toe' + side]] += k * sh * ft * toe
    # trunk -----------------------------------------------------------
    tr = rest * (1 - leg)
    sp = smoothstep(.985, 1.090, z); ch = smoothstep(1.120, 1.250, z)
    if part.name in ('head', 'hair'):
        nk = smoothstep(1.425, 1.465, z)
        lo = np.interp(y, [-.07, .0, .06], [1.480, 1.468, 1.450]).astype(F); hi = np.interp(y, [-.07, .0, .06], [1.545, 1.505, 1.480]).astype(F)
        hd = smoothstep(0, 1, (z - lo) / (hi - lo))
        if part.name == 'hair': nk = np.ones(n, F); hd = np.maximum(hd, smoothstep(1.47, 1.52, z))
    else:
        nk = smoothstep(1.432, 1.485, z) * smoothstep(.085, .065, np.abs(x)) * .75; hd = np.zeros(n, F)
    clav = smoothstep(.02, s0 - .01, ax) * smoothstep(1.24, 1.38, z) * .62 * (1 - nk)
    if kind == 'torso': clav = clav * .8
    if part.name in ('head', 'hair', 'bottom', 'sari', 'shoes'): clav = np.zeros(n, F)
    W[:, IX['Hips']] += tr * (1 - sp); W[:, IX['Spine']] += tr * sp * (1 - ch)
    c = tr * sp * ch * (1 - nk)
    put('Clavicle', c * clav); W[:, IX['Chest']] += c * (1 - clav)
    c = tr * sp * ch * nk
    W[:, IX['Neck']] += c * (1 - hd); W[:, IX['Head']] += c * hd
    return W


def top4(W):
    i = np.argsort(-W, axis=1)[:, :4]
    w = np.take_along_axis(W, i, 1); w[w < .004] = 0
    w /= w.sum(1, keepdims=True); i = np.where(w > 0, i, 0)
    return i, w
