"""Hand-made motion: a few key poses for hips, feet, hands and spine; everything between is solved."""
import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.spatial.transform import Rotation as R

from mocap import continuous, curl, relax_fingers
from skel import FPS, solve_limb

PALM_REACH, PALM_DEPTH = 0.082, 0.030     # wrist to the middle of a closed fist


def keyed(v):
    """True for [(time, value), ...], false for a constant."""
    return isinstance(v, list) and isinstance(v[0], tuple)


def hand_axes(rig, s):
    h, m, pi, ix = (rig.P[rig.i[n + "_" + s]] for n in ("hand", "middle_01", "pinky_01", "index_01"))
    along = (m - h) / np.linalg.norm(m - h)
    across = ix - pi
    across -= along * across.dot(along)
    across /= np.linalg.norm(across)
    return along, np.cross(along, across) * (1 if s == "l" else -1)


def basis(along, palm):
    """[T,3] pairs to rotations that take +Y to along and +Z to palm."""
    a = along / np.linalg.norm(along, axis=-1, keepdims=True)
    p = palm - a * np.sum(palm * a, -1, keepdims=True)
    p /= np.linalg.norm(p, axis=-1, keepdims=True)
    return R.from_matrix(np.stack([np.cross(a, p), a, p], -1))


def animate(rig, seconds, keys, life=None, fist=(0, 0)):
    """keys: channel -> [(time, value)] or a constant. Channels, all in the clip's space:
    pel hips joint, hip hips turn (yaw, forward pitch, roll), sp spine and nk neck+head the same way in degrees,
    lf/rf ankle, lfr/rfr foot (yaw, toe-down pitch, roll), lk/rk knee direction, lh/rh wrist or, with lg/rg true, grip centre,
    lha/rha direction of the fingers, lhp/rhp direction of the palm, le/re elbow direction."""
    t = np.linspace(0, seconds, int(round(seconds * FPS)) + 1)
    T = len(t)

    def ch(name, default=None):
        v = keys.get(name, default)
        if keyed(v):
            x, y = np.array([a for a, _ in v], float), np.array([b for _, b in v], float)
            return PchipInterpolator(x, y, axis=0)(np.clip(t, x[0], x[-1]))
        return np.broadcast_to(np.array(v, float), (T, 3)).copy()
    eul = lambda v: R.from_euler("YXZ", v * [1, 1, 1], degrees=True)
    g = np.broadcast_to(rig.G, (T,) + rig.G.shape).copy()
    pel = ch("pel")
    turn = {}
    hip = eul(ch("hip", [0, 0, 0]))
    sp, nk = ch("sp", [0, 0, 0]), ch("nk", [0, 0, 0])
    acc = hip
    steps = {"pelvis": R.identity(T), "spine_01": eul(sp * 0.28), "spine_02": eul(sp * 0.36), "spine_03": eul(sp * 0.36), "neck_01": eul(nk * 0.4), "head": eul(nk * 0.6)}
    if life:
        for b, d in life.items(): steps[b] = steps[b] * R.from_rotvec(d[np.arange(T) % (len(d) - 1)])
    for k, n in enumerate(rig.names):
        if n in steps:
            acc = acc * steps[n]
            turn[n] = acc
        par = rig.names[rig.parent[k]] if rig.parent[k] >= 0 else None
        if n not in turn: turn[n] = turn[par] if par in turn else R.identity(T)
        g[:, k] = (turn[n] * R.from_quat(rig.G[k])).as_quat()
    q = rig.to_local(g)
    g, p = rig.fk(q, pel)
    err = {}
    for s, x in (("l", 1), ("r", -1)):
        goal = ch(s + "f")
        rot = eul(ch(s + "fr", [8 * x, 0, 0])) * R.from_quat(rig.G[rig.i["foot_" + s]])
        err[s + "f"] = solve_limb(rig, g, p, "thigh_" + s, "calf_" + s, "foot_" + s, goal, rot, ch(s + "k", [0.12 * x, 0.35, 1])).max()
        if s + "h" in keys:
            along, palm = hand_axes(rig, s)
            want = basis(ch(s + "ha", [0, -1, 0.1]), ch(s + "hp", [-x, 0, 0]))
            turnh = want * basis(along[None], palm[None])[0].inv()
            goal = ch(s + "h")
            if keys.get(s + "g"):
                goal = goal - turnh.apply(along * PALM_REACH + palm * PALM_DEPTH)
            err[s + "h"] = solve_limb(rig, g, p, "upperarm_" + s, "lowerarm_" + s, "hand_" + s, goal,
                                      turnh * R.from_quat(rig.G[rig.i["hand_" + s]]), ch(s + "e", [0.55 * x, -1, -0.35])).max()
    q = continuous(rig.to_local(g))
    relax_fingers(rig, q)
    for s, f in zip("lr", fist):
        if f:
            for n in ("index", "middle", "ring", "pinky"): curl(rig, q, s, n, 45 * f)
            curl(rig, q, s, "thumb", 22 * f)
    return q, pel, {k: round(float(v), 3) for k, v in err.items()}
