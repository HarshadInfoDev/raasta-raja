"""Clips for accidents and the people who help, added to the library that is already there (see README.md).
Usage: python3 accident.py <folder with the BVH files> <m1_driver.glb> <folder with old.json, old.bin from dump_library.gd> <out folder> [clips.pkl]
Falls and getting up end and begin in the poses of `lie` and `sit_hurt`; the person's origin is then under the hips."""
import json
import pickle
import sys

import numpy as np
from scipy.interpolate import PchipInterpolator
from scipy.spatial.transform import Rotation as R, Slerp

from mocap import bvh, close_loop, continuous, curl, cut_loop, face_forward, find_cycle, loop_on_ground, plant_feet, relax_fingers, retarget, turned
from poses import animate, basis, hand_axes, keyed
from preview import Body
from skel import FPS, Rig, solve_limb

SRC, RIG, OLD, OUT = sys.argv[1:5]
rig = Rig(RIG)
I = rig.i
ANK = rig.P[I["foot_l"]][1]
STAND = rig.hip[1]
H = STAND - 0.012
UP = np.array([0.0, 1, 0])
clips = {}

# ---- what is there already --------------------------------------------------------------------------------------

old = json.load(open(OLD + "/old.json"))
raw = np.fromfile(OLD + "/old.bin", "<f4").astype(float)


def have(name):
    """A finished clip as (q, pelvis) in model space."""
    o = old[name]; n = o["frames"]; at = o["offset"]
    q = np.broadcast_to(rig.rest_q, (n,) + rig.rest_q.shape).copy(); p = None
    for b in o["tracks"]:
        w = 3 if b == "hips" else 4
        v = raw[at:at + n * w].reshape(n, w); at += n * w
        if b == "hips": p = R.from_quat(rig.G[0]).apply(v) + rig.P[0]
        else: q[:, I[b]] = v
    return continuous(q), p


IDLE, IDLE_P = have("idle")


def life(k=1.0):
    q, _ = have("idle_2"); g, _ = rig.fk(q, None); out = {}
    for b, par, w in (("spine_01", "pelvis", 0.5), ("spine_03", "spine_01", 0.5), ("head", "spine_03", 0.6)):
        t = lambda n: R.from_quat(g[:, I[n]]) * R.from_quat(rig.G[I[n]]).inv()
        d = t(par).inv() * t(b)
        out[b] = np.clip((d.mean().inv() * d).as_rotvec() * w * k, -0.07, 0.07)
    return out


LIFE, CALM = life(), life(0.5)
S = (old["idle_2"]["frames"] - 1) / FPS
W = 2 * S

# ---- tools ------------------------------------------------------------------------------------------------------

root = R.from_quat(rig.rest_q[rig.parent[I["pelvis"]]])
body = Body(rig, RIG, 2)
thin = Rig(RIG.replace("m1_driver", "w4_office"))      # a shorter body: its arms reach the ground first
slim = Body(thin, RIG.replace("m1_driver", "w4_office"), 2)
main = np.array(rig.names)[body.j[np.arange(len(body.v)), body.w.argmax(1)]]
TRUNK = np.array([n.startswith(("pelvis", "spine", "neck", "head", "thigh", "clavicle")) for n in main])
ARMS = {s: np.array([n in ("lowerarm_" + s, "hand_" + s) for n in np.array(thin.names)[slim.j[np.arange(len(slim.v)), slim.w.argmax(1)]]]) for s in "lr"}
PART = {}
for s_ in "lr":
    PART["hand_" + s_] = np.array([n.endswith("_" + s_) and n.startswith(("hand", "index", "middle", "ring", "pinky", "thumb")) for n in main])
    PART["foot_" + s_] = np.array([n.endswith("_" + s_) and n.startswith(("foot", "ball")) for n in main])


def lowest(q, p, masks):
    g, pp = rig.fk(q, p)
    v = [body.skin(g[t], pp[t])[:, 1] for t in range(len(q))]
    return [np.array([x[m].min() for x in v]) for m in masks]


def arms_low(q, p):
    """The same for hands and forearms of the shorter body, which the game lifts by 2 cm when it lies."""
    k = thin.hip[1] / rig.hip[1]
    g, pp = thin.fk(q, thin.P[0] + (p - rig.P[0]) * k)
    v = [slim.skin(g[t], pp[t])[:, 1] for t in range(len(q))]
    return {"hand_" + s: np.array([x[m].min() for x in v]) + 0.02 for s, m in ARMS.items()}


def spin(q, p, yaw):
    """Turns the whole person around the origin; yaw in radians, one number or one a frame."""
    yaw = np.broadcast_to(yaw, len(q))
    r = R.from_rotvec(yaw[:, None] * UP)
    q = q.copy(); k = I["pelvis"]
    q[:, k] = (root.inv() * r * root * R.from_quat(q[:, k])).as_quat()
    return continuous(q), r.apply(p)


def smooth(v, w):
    k = np.hanning(2 * w + 3)[1:-1]
    return np.convolve(np.pad(v, w, "edge"), k / k.sum(), "valid")


def over(v, w=4):
    """Smooth curve that is never below v."""
    n = len(v)
    return smooth(np.array([v[max(0, i - w):i + w + 1].max() for i in range(n)]), w)


def settle(q, p, rest=None, skin=0.012):
    """The trunk rests on the ground in the frames `rest` (0 to 1 each) and never goes into it."""
    low, = lowest(q, p, [TRUNK])
    need = np.maximum(0, -skin - low)
    if rest is not None: need = need * (1 - rest) + (-skin - low) * rest
    p = p.copy(); p[:, 1] += smooth(need, 3) if rest is not None else over(need)
    return q, p


def touch(q, p, share=1.0):
    """Feet or trunk always touch the ground: a captured floor is never quite level. share 0 to 1 a frame."""
    low, = lowest(q, p, [~(PART["hand_l"] | PART["hand_r"])])
    p = p.copy(); p[:, 1] -= smooth(low * share, 3)
    return q, p


def clear(q, p, parts=("hand_l", "hand_r", "foot_l", "foot_r"), floor=0.0):
    """Hands and feet that would go into the ground come up to it."""
    for _ in range(3):
        lows = lowest(q, p, [PART[k] for k in parts])
        slimmer = arms_low(q, p)
        g, pp = rig.fk(q, p)
        for k, low in zip(parts, lows):
            if k in slimmer: low = np.minimum(low, slimmer[k])
            up = over(np.maximum(0, floor + (0.015 if k[0] == "h" else 0) - low), 3)
            if up.max() < 0.002: continue
            s = k[-1]; a, b = (("upperarm_", "lowerarm_") if k[0] == "h" else ("thigh_", "calf_"))
            solve_limb(rig, g, pp, a + s, b + s, k, pp[:, I[k]] + up[:, None] * UP)
        q = continuous(rig.to_local(g))
    return q, p


def warp(q, p, points):
    """points: [(time in the new clip, second in the capture)]; runs backwards too."""
    a = np.array(points, float); n = int(round(a[-1, 0] * FPS)) + 1
    f = np.clip(PchipInterpolator(a[:, 0], a[:, 1])(np.arange(n) / FPS) * FPS, 0, len(q) - 1)
    x = np.arange(len(q))
    out = np.stack([Slerp(x, R.from_quat(q[:, b]))(f).as_quat() for b in range(q.shape[1])], 1)
    return continuous(out), np.stack([np.interp(f, x, p[:, k]) for k in range(3)], 1)


def mix(q, p, q0, p0, w):
    """w 1 gives the pose q0, p0."""
    w = np.asarray(w, float)
    out = np.zeros_like(q)
    for b in range(q.shape[1]):
        x = R.from_quat(q[:, b]); out[:, b] = (x * R.from_rotvec((x.inv() * R.from_quat(q0[b])).as_rotvec() * w[:, None])).as_quat()
    return continuous(out), p * (1 - w)[:, None] + p0 * w[:, None]


def ease(t, a, b):
    u = np.clip((t - a) / (b - a), 0, 1)
    return u * u * (3 - 2 * u)


def feet(q, p):
    g, pp = rig.fk(q, p)
    return (pp[:, I["foot_l"]] + pp[:, I["foot_r"]]) / 2 * [1, 0, 1]


def heading(q, bone="pelvis"):
    g, _ = rig.fk(q, None)
    d = (R.from_quat(g[:, I[bone]]) * R.from_quat(rig.G[I[bone]]).inv()).apply([0, 0, 1])
    return np.arctan2(d[:, 0], d[:, 2])


def on_origin(q, p, shift, yaw, times):
    """Leaves the way across the ground to the person's origin; HumanAvatar moves it by the same curve."""
    e = ease(np.arange(len(q)) / FPS, *times)
    q, p = spin(q, p - np.array(shift) * e[:, None], 0.0)
    return spin(q, p, -np.radians(yaw) * e)


def put(name, q, p, loop, source, **facts):
    if loop: q, p = close_loop(q, p)
    clips[name] = (continuous(q), p, {"loop": loop, "source": source, **facts})
    print(f"{name}: {(len(q) - 1) / FPS:.2f} s", facts)


HAND = "hand-made, sway from CMU 137_28"


def around(v, T):
    """Keys of a loop go on before its start and after its end, so that the speed fits at the seam too."""
    return [(a - T, x) for a, x in v[:-1]] + v + [(a + T, x) for a, x in v[1:]] if keyed(v) and v[0][0] == 0 and v[-1][0] == T else v


def made(name, seconds, keys, loop, fist=(0, 0), calm=False, **facts):
    if loop: keys = {k: around(v, seconds) for k, v in keys.items()}
    q, p, err = animate(rig, seconds, keys, CALM if calm else LIFE, fist)
    bad = {k: v for k, v in err.items() if v > 0.01}
    if bad: print("   reach", name, bad)
    return q, p


def on_top(base, arms, seconds=None, extra=None, fist=(0, 0), sway=1.0):
    """Keeps a clip's legs and body and moves the arms by hand, see poses.animate for the names."""
    q, p = base
    n = len(q) - 1 if seconds is None else int(round(seconds * FPS))
    ids = np.arange(n + 1) % (len(q) - 1)
    q, p = q[ids].copy(), p[ids].copy()
    t = np.arange(n + 1) / FPS
    arms = {k: around(v, n / FPS) if k[1:] != "w" else v for k, v in arms.items()}; extra = {k: around(v, n / FPS) for k, v in (extra or {}).items()}
    ch = lambda v: PchipInterpolator([a for a, _ in v], np.array([b for _, b in v], float), axis=0)(np.clip(t, v[0][0], v[-1][0])) if keyed(v) else np.broadcast_to(np.array(v, float), (n + 1, 3))
    for b, share in (("spine_01", 0.28), ("spine_02", 0.36), ("spine_03", 0.36), ("neck_01", 0.4), ("head", 0.6)):
        v = extra.get("sp" if b[0] == "s" else "nk")
        if v is None: continue
        G = R.from_quat(rig.G[I[b]])
        q[:, I[b]] = (R.from_quat(q[:, I[b]]) * G.inv() * R.from_euler("YXZ", ch(v) * share, degrees=True) * G).as_quat()
    g, pp = rig.fk(q, p)
    for s in "lr":
        if s + "h" not in arms: continue
        along, palm = hand_axes(rig, s)
        want = basis(ch(arms[s + "ha"]), ch(arms[s + "hp"])) * basis(along[None], palm[None])[0].inv() * R.from_quat(rig.G[I["hand_" + s]])
        w = np.interp(t, *arms[s + "w"]) if s + "w" in arms else np.ones(n + 1)
        w = w * w * (3 - 2 * w)
        have_, at = R.from_quat(g[:, I["hand_" + s]]), pp[:, I["hand_" + s]].copy()
        rot = have_ * R.from_rotvec((have_.inv() * want).as_rotvec() * w[:, None])
        chest = pp[:, I["spine_03"]] - pp[:, I["spine_03"]].mean(0)
        # the way up is a curve in front of the body, not a line through it
        arc = np.sin(np.pi * w)[:, None] * [0, 0, 0.10]
        goal = at * (1 - w)[:, None] + (ch(arms[s + "h"]) + chest * sway) * w[:, None] + arc
        e = solve_limb(rig, g, pp, "upperarm_" + s, "lowerarm_" + s, "hand_" + s, goal, rot, None if s + "e" not in arms else ch(arms[s + "e"]))
        if (e * w).max() > 0.015: print("   reach", s + "h", round(float((e * w).max()), 3))
    q = continuous(rig.to_local(g))
    for s, a in zip("lr", fist):
        if a:
            for x in ("index", "middle", "ring", "pinky"): curl(rig, q, s, x, 45 * a)
            curl(rig, q, s, "thumb", 20 * a)
    return q, p


# ---- on the ground ----------------------------------------------------------------------------------------------

UPK = [0.05, 1, 0.25]
lie = made("lie", W, {
    "pel": [0, 0.11, 0], "hip": [0, -84, 0],
    "sp": [(0, [0, 6, 0]), (2.0, [2, 9, 2]), (4.2, [-2, 6, -1]), (6.0, [0, 8, 1]), (W, [0, 6, 0])],
    "nk": [(0, [4, 20, 0]), (1.1, [24, 24, 0]), (2.3, [22, 22, 0]), (3.4, [-8, 14, 0]), (4.6, [-26, 20, 0]), (5.9, [-16, 26, 0]), (W, [4, 20, 0])],
    "lf": [(0, [0.17, 0.075, 0.79]), (2.6, [0.17, 0.075, 0.78]), (3.6, [0.18, 0.075, 0.74]), (5.2, [0.18, 0.075, 0.75]), (W, [0.17, 0.075, 0.79])], "lfr": [18, -72, 0], "lk": [0.35, 1, 0],
    "rf": [-0.15, ANK, 0.57], "rfr": [-8, 0, 0], "rk": [(0, [-0.16, 1, 0.2]), (1.8, [-0.02, 1, 0.2]), (3.9, [-0.30, 1, 0.2]), (5.8, [-0.10, 1, 0.2]), (W, [-0.16, 1, 0.2])],
    "rh": [(0, [-0.10, 0.27, -0.12]), (2.0, [-0.08, 0.27, -0.14]), (4.4, [-0.12, 0.27, -0.10]), (W, [-0.10, 0.27, -0.12])], "rha": [1, 0.05, -0.15], "rhp": [0, -1, 0], "re": [-1, -0.35, 0.1],
    "lh": [(0, [0.40, 0.055, -0.04]), (1.4, [0.40, 0.055, -0.04]), (2.4, [0.32, 0.26, -0.18]), (3.2, [0.12, 0.33, -0.56]), (4.9, [0.11, 0.33, -0.57]), (5.8, [0.34, 0.24, -0.22]), (6.7, [0.40, 0.055, -0.04]), (W, [0.40, 0.055, -0.04])],
    "lha": [(0, [0.15, -0.05, 1]), (1.4, [0.15, -0.05, 1]), (2.4, [-0.4, 0.4, 0.3]), (3.2, [-1, 0.15, -0.35]), (4.9, [-1, 0.15, -0.35]), (5.8, [-0.2, 0.4, 0.5]), (6.7, [0.15, -0.05, 1]), (W, [0.15, -0.05, 1])],
    "lhp": [0, -1, 0], "le": [1, 0.35, 0.1]}, True, calm=True)
lie = clear(*settle(*lie, rest=np.ones(len(lie[0]))))
LIE, LIE_P = lie[0][0], lie[1][0]
put("lie", *lie, True, HAND, floor="lie")

bed = made("lie_stretcher", W, {
    "pel": [0, 0.11, 0], "hip": [0, -86, 0], "sp": [(0, [0, 3, 0]), (3.0, [1, 4, 0]), (W, [0, 3, 0])],
    "nk": [(0, [3, 9, 0]), (1.6, [16, 11, 0]), (3.0, [14, 9, 0]), (4.8, [-12, 10, 0]), (6.2, [-8, 8, 0]), (W, [3, 9, 0])],
    "lf": [0.10, 0.075, 0.82], "lfr": [12, -70, 0], "lk": [0.2, 1, 0], "rf": [(0, [-0.10, 0.075, 0.81]), (3.4, [-0.10, 0.075, 0.81]), (4.4, [-0.10, 0.075, 0.76]), (6.0, [-0.10, 0.075, 0.77]), (W, [-0.10, 0.075, 0.81])], "rfr": [-14, -70, 0], "rk": [-0.2, 1, 0],
    "rh": [(0, [-0.05, 0.265, -0.13]), (3.6, [-0.06, 0.27, -0.15]), (W, [-0.05, 0.265, -0.13])], "rha": [1, 0.05, 0.1], "rhp": [0, -1, 0], "re": [-1, -0.5, 0.1],
    "lh": [(0, [0.09, 0.275, 0.00]), (2.4, [0.09, 0.275, 0.00]), (3.2, [0.10, 0.30, -0.03]), (W, [0.09, 0.275, 0.00])], "lha": [-1, 0.05, 0.2], "lhp": [0, -1, 0], "le": [1, -0.5, 0.1]}, True, calm=True)
put("lie_stretcher", *clear(*settle(*bed, rest=np.ones(len(bed[0])))), True, HAND, floor="lie", seat=[0, 0, 0], seat_yaw=180)      # the head end of the bed is where the marker looks

hurt = made("sit_hurt", W, {
    "pel": [(0, [0, 0.12, 0]), (2.0, [0, 0.12, -0.004]), (W, [0, 0.12, 0])], "hip": [(0, [0, -16, 0]), (1.8, [0, -20, 0]), (3.4, [0, -14, 1]), (5.6, [0, -19, 0]), (W, [0, -16, 0])],
    "sp": [(0, [0, 34, 0]), (1.8, [3, 30, 0]), (3.4, [4, 38, 0]), (5.6, [-2, 32, 0]), (W, [0, 34, 0])],
    "nk": [(0, [4, 10, 0]), (1.2, [6, 14, 0]), (2.2, [-30, -14, 0]), (3.4, [-26, -10, 0]), (4.4, [6, 16, 0]), (5.4, [22, -8, 0]), (6.6, [12, 2, 0]), (W, [4, 10, 0])],
    "lf": [0.13, ANK, 0.52], "lfr": [6, 0, 0], "lk": [(0, [0.1, 1, 0.25]), (3.0, [0.03, 1, 0.25]), (W, [0.1, 1, 0.25])],
    "rf": [(0, [-0.20, 0.075, 0.77]), (3.4, [-0.20, 0.075, 0.77]), (4.3, [-0.20, 0.075, 0.73]), (6.3, [-0.20, 0.075, 0.74]), (W, [-0.20, 0.075, 0.77])], "rfr": [-20, -66, 0], "rk": [-0.3, 1, 0],
    "lh": [(0, [0.215, 0.395, 0.270]), (2.6, [0.205, 0.375, 0.300]), (5.0, [0.215, 0.395, 0.270]), (W, [0.215, 0.395, 0.270])], "lha": [-0.45, 0.25, 1], "lhp": [-0.9, -0.3, -0.3], "le": [1, -0.6, -0.6],
    "rh": [(0, [0.035, 0.375, 0.310]), (1.6, [0.035, 0.345, 0.340]), (3.2, [0.035, 0.385, 0.300]), (4.6, [0.035, 0.335, 0.350]), (W, [0.035, 0.375, 0.310])], "rha": [0.45, 0.1, 1], "rhp": [0.9, -0.35, -0.3], "re": [-1, -0.6, -0.5]}, True, (0.45, 0.45), calm=True)
hurt = clear(*settle(*hurt, rest=np.ones(len(hurt[0]))))
HURT, HURT_P = hurt[0][0], hurt[1][0]
put("sit_hurt", *hurt, True, HAND, floor="sit")


def capture(f, lower=0.0):
    q, p = retarget(rig, bvh(f"{SRC}/{f}.bvh"))
    return relax_fingers(rig, q), p - [0, lower, 0]


def stood(at, yaw=0.0):
    """The first pose of `idle` with its feet around a point."""
    q, p = spin(IDLE[:1], IDLE_P[:1], yaw)
    return q[0], p[0] - feet(q, p)[0] + np.asarray(at) * [1, 0, 1]


def fall(name, f, lower, points, yaw, times, rest, start_w, end_w, source, mirror=False):
    q, p = capture(f, lower)
    if mirror:
        from mocap import mirrored
        g, pp = rig.fk(q, p); g, p = mirrored(rig, g, p); q = continuous(rig.to_local(g))
    q, p = warp(q, p, points)
    q, p = spin(q, p, -heading(q[:1])[0]); p = p - feet(q, p)[0]
    n = len(q); t = np.arange(n) / FPS
    # swing the capture so that the person comes to lie exactly along `yaw`
    g, pp = rig.fk(q, p)
    d = pp[-1, I["pelvis"]] - pp[-1, I["head"]]
    off = (np.radians(yaw) - np.arctan2(d[0], d[2]) + np.pi) % (2 * np.pi) - np.pi
    e = ease(t, *times)
    q, p = spin(q, p, off * e)
    end = p[-1] * [1, 0, 1]
    ql, pl = spin(LIE[None], LIE_P[None], np.radians(yaw)); pl = pl + end
    q, p = settle(q, p, rest=ease(t, *rest))
    q0, p0 = stood([0, 0, 0])
    q, p = mix(q, p, q0, p0, 1 - ease(t, *start_w))
    q, p = mix(q, p, ql[0], pl[0], ease(t, *end_w))
    q, p = clear(*settle(*touch(q, p, 1 - ease(t, 1.0, 1.4))))
    q, p = mix(q, p, ql[0], pl[0], ease(t, t[-1] - 0.15, t[-1]))
    end = [round(float(x), 3) for x in end]
    q, p = on_origin(q, p, end, yaw, times)
    put(name, q, p, False, source, shift=end, shift_yaw=yaw, shift_time=list(times), floor="lie")


fall("fall_back", "140_08", 0.81, [(0, 5.75), (0.28, 5.0), (0.46, 4.5), (0.64, 3.9), (0.84, 3.2), (1.1, 2.5), (1.5, 1.8), (2.0, 1.1)], 0, (0.1, 1.0), (0.75, 0.95), (0.0, 0.32), (1.35, 2.0), "CMU 140_08 backwards and faster")
SIDE = [(0, 0.7), (0.24, 1.15), (0.46, 1.6), (0.66, 2.5), (0.86, 3.05), (1.15, 3.55), (1.55, 4.2), (2.0, 4.7)]
fall("fall_side_r", "113_08", 0.0, SIDE, 90, (0.15, 1.2), (0.72, 0.95), (0.0, 0.3), (1.35, 2.0), "CMU 113_08, faster")
fall("fall_side_l", "113_08", 0.0, SIDE, -90, (0.15, 1.2), (0.72, 0.95), (0.0, 0.3), (1.35, 2.0), "CMU 113_08 mirrored, faster", mirror=True)


def rise():
    q, p = capture("140_08", 0.81)
    g, pp = rig.fk(q, p)
    a = int(1.0 * FPS)
    d = pp[a, I["pelvis"]] - pp[a, I["head"]]
    return spin(q, p, -np.arctan2(d[0], d[2]))


CQ, CP = rise()
# lying to sitting with the knee held
q, p = warp(CQ, CP, [(0, 1.0), (0.5, 1.45), (1.2, 2.2), (1.9, 2.75), (2.3, 2.9)])
t = np.arange(len(q)) / FPS
p = p - p[-1] * [1, 0, 1]
q, p = settle(q, p, rest=np.ones(len(q)))
q, p = mix(q, p, LIE, LIE_P, 1 - ease(t, 0, 0.7))
q, p = mix(q, p, HURT, HURT_P, ease(t, 1.3, 2.3))
q, p = clear(*settle(q, p))
q, p = mix(*mix(q, p, LIE, LIE_P, 1 - ease(t, 0, 0.12)), HURT, HURT_P, ease(t, 2.15, 2.3))
put("sit_up", q, p, False, "CMU 140_08", floor="sit")

# sitting to standing
q, p = warp(CQ, CP, [(0, 2.75), (0.7, 3.35), (1.4, 4.0), (2.1, 4.7), (2.7, 5.3), (3.2, 5.75), (3.6, 6.0)])
n = len(q); t = np.arange(n) / FPS
p = p - p[0] * [1, 0, 1]
q, p = settle(q, p, rest=1 - ease(t, 0.5, 0.95))
q, p = mix(q, p, HURT, HURT_P, 1 - ease(t, 0.05, 0.85))
at = feet(q, p)[-1]; yaw = heading(q[-1:])[0]
q0, p0 = stood(at, yaw)
q, p = mix(q, p, q0, p0, ease(t, 2.3, 3.4))
q, p = clear(*settle(*touch(q, p, ease(t, 0.5, 0.95))))
q, p, st = plant_feet(rig, q, p, speed=0.45, height=0.05)
q, p = clear(q, p)
q, p = mix(q, p, HURT, HURT_P, 1 - ease(t, 0, 0.2))
at = [round(float(x), 3) for x in feet(q, p)[-1]]; yaw = round(float(np.degrees(yaw)), 1)
q, p = on_origin(q, p, at, yaw, (0.9, 2.3))
put("get_up", q, p, False, "CMU 140_08", shift=at, shift_yaw=yaw, shift_time=[0.9, 2.3], floor="sit")

# ---- moving -----------------------------------------------------------------------------------------------------


def gait(name, f, lo, hi, first=0, last=None):
    q, p = capture(f); q, p = face_forward(rig, q, p)
    cost, a, m = find_cycle(rig, q, p, lo, hi, first=first, last=last)
    q, p = cut_loop(q, p, a, m, 7)
    d = p[-1] - p[0]
    q, p = turned(rig, q, p, -np.arctan2(d[0], d[2]))
    v = np.array([0, 0, (p[-1] - p[0])[2] / (m / FPS)])
    p = p - v[None] * (np.arange(m + 1) / FPS)[:, None]
    q, p = close_loop(q, p)
    p = p - [p[:-1, 0].mean(), 0, p[:-1, 2].mean() - rig.hip[2]]
    q, p, st = loop_on_ground(rig, q, p, v, speed=max(0.5, 0.5 * v[2]), height=0.05)
    print(f"   cost {cost:.2f} from {a / FPS:.1f} s")
    put(name, q, p, True, f"CMU {f}", speed=round(float(v[2]), 3), stance=[round(float(st[s].mean()), 2) for s in "lr"])


gait("limp", "139_22", 0.8, 1.7, 60, 330)

FX = 0.105
b1, b2, b3 = 0.42, 0.70, 0.80
ARM = {"l": [0.21, 0.866, 0.03], "r": [-0.21, 0.866, 0.03]}
q, p = made("stumble", 1.9, {
    "pel": [(0, [0, H, 0]), (0.14, [0, H - 0.02, 0.10]), (0.34, [0.02, H - 0.07, 0.34]), (0.62, [-0.02, H - 0.10, 0.66]), (0.9, [0, H - 0.05, 0.80]), (1.3, [0, H, 0.78]), (1.9, [0, H, 0.78])],
    "hip": [(0, [0, 0, 0]), (0.2, [4, 12, 0]), (0.5, [-8, 20, 2]), (0.8, [4, 12, -1]), (1.4, [0, 0, 0])], "sp": [(0, [0, 2, 0]), (0.16, [-4, -6, 0]), (0.45, [8, 18, -3]), (0.75, [-6, 20, 2]), (1.4, [0, 4, 0]), (1.9, [0, 2, 0])],
    "nk": [(0, [0, 0, 0]), (0.18, [0, 10, 0]), (0.5, [0, -16, 0]), (0.9, [8, 4, 0]), (1.4, [14, 6, 0]), (1.9, [0, 0, 0])],
    "rf": [(0, [-FX, ANK, 0]), (0.08, [-FX, ANK, 0]), (0.21, [-FX, ANK + 0.09, 0.22]), (0.34, [-FX - 0.02, ANK, b1 + 0.08]), (0.78, [-FX - 0.02, ANK, b1 + 0.08]), (0.94, [-FX - 0.02, ANK + 0.06, 0.66]), (1.08, [-FX, ANK, b3]), (1.9, [-FX, ANK, b3])],
    "lf": [(0, [FX, ANK, 0]), (0.36, [FX, ANK, 0]), (0.50, [FX + 0.02, ANK + 0.10, 0.45]), (0.64, [FX + 0.03, ANK, b3 + 0.10]), (1.12, [FX + 0.03, ANK, b3 + 0.10]), (1.28, [FX + 0.01, ANK + 0.04, b3 + 0.05]), (1.42, [FX, ANK, b3 - 0.02]), (1.9, [FX, ANK, b3 - 0.02])],
    "lfr": [(0, [8, 0, 0]), (0.36, [8, 18, 0]), (0.55, [8, 8, 0]), (0.64, [10, 0, 0])], "rfr": [(0, [-8, 0, 0]), (0.2, [-8, 14, 0]), (0.34, [-10, 0, 0]), (0.78, [-10, 16, 0]), (1.08, [-8, 0, 0])],
    "lh": [(0, ARM["l"]), (0.2, [0.36, 1.05, 0.02]), (0.45, [0.42, 1.12, 0.55]), (0.75, [0.40, 0.98, 1.05]), (1.3, [0.22, 0.87, 0.84]), (1.9, [0.21, 0.866, 0.81])], "rh": [(0, ARM["r"]), (0.2, [-0.38, 1.08, 0.12]), (0.45, [-0.36, 1.05, 0.66]), (0.75, [-0.44, 1.10, 0.95]), (1.35, [-0.22, 0.87, 0.84]), (1.9, [-0.21, 0.866, 0.81])],
    "lha": [(0, [0, -1, 0.12]), (0.45, [0.5, -0.1, 1]), (0.8, [0.6, -0.2, 0.8]), (1.4, [0, -1, 0.12])], "rha": [(0, [0, -1, 0.12]), (0.45, [-0.5, -0.1, 1]), (0.8, [-0.7, 0, 0.7]), (1.4, [0, -1, 0.12])],
    "lhp": [(0, [-1, 0, 0]), (0.45, [0, -1, 0.3]), (1.4, [-1, 0, 0])], "rhp": [(0, [1, 0, 0]), (0.45, [0, -1, 0.3]), (1.4, [1, 0, 0])]}, False)
q, p, _ = plant_feet(rig, q, p, speed=0.35)
put("stumble", *on_origin(q, p, [0, 0, 0.79], 0, (0.05, 0.9)), False, HAND, shift=[0, 0, 0.79], shift_time=[0.05, 0.9])

GRIP = 0.85      # props/stretcher.glb stands with its handles at 0.81 m: lifted, its wheels clear the ground
grip = [0.27, GRIP, 0.05]


def handles(base):
    along, palm = [0, -0.12, 1], {"l": [-1, -0.25, 0], "r": [1, -0.25, 0]}
    arms = {}
    for s, x in (("l", 1), ("r", -1)):
        turn = basis(np.array([along], float), np.array([palm[s]], float))
        # wrist from the middle of the fist
        w = np.array([grip[0] * x, grip[1], grip[2]]) - turn.apply([0, 0.082, 0.030])[0]
        arms |= {s + "h": list(w), s + "ha": along, s + "hp": palm[s], s + "e": [0.6 * x, -0.3, -1]}
    return on_top(base, arms, fist=(0.95, 0.95), sway=0.0, extra={"sp": [0, -3, 0], "nk": [0, 3, 0]})


wf = old["walk"]["facts"]
put("carry", *handles(have("walk")), True, "arms hand-made on " + wf["source"], speed=wf["speed"], stance=wf["stance"], grip=grip)
put("carry_idle", *handles((IDLE, IDLE_P)), True, HAND, grip=grip)

# ---- standing ---------------------------------------------------------------------------------------------------


def stand(name, f, a, b, lo, hi, blend=14, **kw):
    q, p = capture(f); q, p = q[int(a * FPS):int(b * FPS)], p[int(a * FPS):int(b * FPS)]
    q, p = face_forward(rig, q, p)
    cost, s, m = find_cycle(rig, q, p, lo, hi, travel=False, first=blend)
    q, p = cut_loop(q, p, s, m, blend)
    q, p = turned(rig, q, p, 0.0); q, p = face_forward(rig, q, p)
    q, p = close_loop(q, p)
    p = p - (feet(q, p).mean(0) - [0, 0, rig.P[I["foot_l"]][2]])
    q, p, _ = loop_on_ground(rig, q, p, speed=0.3, height=0.045)
    print(f"   cost {cost:.2f} from {a + s / FPS:.1f} s")
    put(name, q, p, True, f"CMU {f}")


stand("argue", "80_48", 1.0, 9.3, 5.0, 7.2)
stand("wave_over", "14_25", 15.8, 19.6, 0.8, 1.4)

idle = (IDLE, IDLE_P)
put("shock", *on_top(idle, {"lh": [(0, [0.15, 1.55, 0.08]), (1.2, [0.145, 1.56, 0.07]), (2.2, [0.15, 1.54, 0.09]), (3.3, [0.15, 1.55, 0.08])], "lha": [-0.35, 0.9, -0.25], "lhp": [-1, -0.2, -0.1], "le": [1, -0.5, 0.35],
                            "rh": [(0, [-0.15, 1.55, 0.08]), (1.4, [-0.145, 1.57, 0.07]), (2.4, [-0.15, 1.55, 0.09]), (3.3, [-0.15, 1.55, 0.08])], "rha": [0.35, 0.9, -0.25], "rhp": [1, -0.2, -0.1], "re": [-1, -0.5, 0.35],
                            "lw": ([0, 0.05, 0.55, 2.7, 3.5], [0, 0, 1, 1, 0]), "rw": ([0, 0, 0.48, 2.85, 3.6], [0, 0, 1, 1, 0])}, S,
                     extra={"sp": [(0, [0, 0, 0]), (0.4, [0, -7, 0]), (1.4, [0, 6, 0]), (2.6, [0, 7, 0]), (S, [0, 0, 0])], "nk": [(0, [0, 0, 0]), (0.4, [0, -4, 0]), (1.2, [7, 6, 0]), (1.6, [-7, 7, 0]), (2.0, [7, 7, 0]), (2.6, [0, 6, 0]), (S, [0, 0, 0])]}), False, HAND)
put("point", *on_top(idle, {"rh": [(0, [-0.27, 1.38, 0.50]), (1.0, [-0.27, 1.39, 0.51]), (1.25, [-0.26, 1.37, 0.46]), (1.5, [-0.27, 1.39, 0.51]), (2.4, [-0.27, 1.37, 0.50])], "rha": [-0.12, 0.03, 1], "rhp": [0.35, -1, 0], "re": [-0.6, -1, 0], "rw": ([0, 0.05, 0.5, 2.0, 2.6], [0, 0, 1, 1, 0])}, 2.7,
                     extra={"sp": [(0, [0, 0, 0]), (0.5, [9, 4, 0]), (2.0, [9, 4, 0]), (2.7, [0, 0, 0])], "nk": [(0, [0, 0, 0]), (0.4, [-8, 0, 0]), (2.0, [-8, 0, 0]), (2.7, [0, 0, 0])]}), False, HAND)
q, p, f = clips["point"]
w = np.interp(np.arange(len(q)) / FPS, [0, 0.15, 0.45, 2.1, 2.6], [0, 0, 1, 1, 0])
for x, a in (("middle", 62), ("ring", 60), ("pinky", 56)):
    c = curl(rig, q.copy(), "r", x, a)
    for j in ("01", "02", "03"):
        k = I[f"{x}_{j}_r"]; A = R.from_quat(q[:, k]); q[:, k] = (A * R.from_rotvec((A.inv() * R.from_quat(c[:, k])).as_rotvec() * w[:, None])).as_quat()
pan = [(0, [-6, 2, 0]), (1.7, [7, 1, 0]), (3.0, [9, 3, 0]), (5.2, [-8, 1, 0]), (W, [-6, 2, 0])]
c_, s_ = np.cos, np.sin
rh = [(a, [-0.05 + 0.42 * s_(np.radians(v[0])), 1.40 + 0.01 * s_(a), 0.42 * c_(np.radians(v[0]))]) for a, v in pan[:-1]]; rh.append((W, rh[0][1]))
put("film_phone", *on_top(idle, {"rh": rh, "rha": [0.12, 1, 0.08], "rhp": [0.05, 0.08, -1], "re": [-0.7, -1, -0.1],
                                 "lh": [(a, [v[0] + 0.115, v[1] - 0.05, v[2] - 0.02]) for a, v in rh], "lha": [-0.62, 0.75, 0.15], "lhp": [-0.4, 0.3, -0.85], "le": [0.7, -1, -0.1]}, None, extra={"sp": pan, "nk": [0, -2, 0]}, fist=(0.35, 0.5)), True, HAND)
swing = [(k * S / 3 + d, v) for k in range(3) for d, v in ((0.0, [-0.52, 1.22 + 0.03 * (k == 1), 0.30]), (0.42, [-0.20, 1.34, 0.44 - 0.02 * k]), (0.72, [0.10, 1.28, 0.30]), (0.98, [-0.24, 1.18, 0.38]))] + [(S, [-0.52, 1.22, 0.30])]
turnh = [(k * S / 3 + d, v) for k in range(3) for d, v in ((0.0, [-0.8, 0.25, 0.5]), (0.42, [-0.1, 0.5, 1]), (0.72, [1, 0.3, 0.2]), (0.98, [0.2, 0.0, 1]))] + [(S, [-0.8, 0.25, 0.5])]
put("wave_on", *on_top(idle, {"rh": swing, "rha": turnh, "rhp": [(k * S / 3 + d, v) for k in range(3) for d, v in ((0.0, [0.6, 0.1, 0.8]), (0.42, [1, 0.1, 0]), (0.72, [0.1, 0.1, -1]), (0.98, [0.6, -0.8, 0]))] + [(S, [0.6, 0.1, 0.8])], "re": [-0.7, -1, 0],
                              "lh": [0.36, 1.10, 0.34], "lha": [0.55, 0.15, 0.8], "lhp": [0.1, -1, 0.3], "le": [0.8, -1, -0.2]}, S,
                       extra={"nk": [(0, [-26, 0, 0]), (0.9, [-10, 0, 0]), (1.7, [18, 0, 0]), (2.8, [-4, 0, 0]), (S, [-26, 0, 0])], "sp": [(0, [-6, 0, 0]), (0.7, [5, 1, 0]), (1.3, [-6, 0, 0]), (2.0, [5, 1, 0]), (2.6, [-6, 0, 0]), (3.3, [5, 1, 0]), (S, [-6, 0, 0])]}), True, HAND)
put("stop_hand", *on_top(idle, {"rh": [(0, [-0.24, 1.36, 0.47]), (0.55, [-0.24, 1.37, 0.49]), (1.4, [-0.24, 1.35, 0.47]), (2.6, [-0.24, 1.36, 0.48])], "rha": [0.02, 1, 0.12], "rhp": [0.05, -0.1, 1], "re": [-0.7, -1, 0], "rw": ([0, 0.05, 0.45, 2.3, 2.9], [0, 0, 1, 1, 0])}, 3.0,
                         extra={"sp": [(0, [0, 0, 0]), (0.45, [8, 3, 0]), (2.3, [8, 3, 0]), (3.0, [0, 0, 0])], "nk": [(0, [0, 0, 0]), (0.45, [-8, 0, 0]), (2.3, [-8, 0, 0]), (3.0, [0, 0, 0])]}), False, HAND)
rng = np.random.default_rng(3)
scribble = [(x, [-0.035 + 0.05 * ((x * 0.55) % 1), 1.135 + 0.008 * rng.uniform(-1, 1), 0.315 + 0.012 * rng.uniform(-1, 1)]) for x in np.arange(0, W - 0.9, 0.17)]
scribble = [(x, v if not 3.2 < x < 4.6 else [-0.07, 1.10, 0.30]) for x, v in scribble]; scribble.append((W, scribble[0][1]))
put("notebook", *on_top(idle, {"lh": [0.075, 1.07, 0.255], "lha": [-0.45, 0.35, 0.8], "lhp": [-0.05, 1, -0.45], "le": [0.7, -1, -0.2], "rh": scribble, "rha": [0.45, -0.35, 0.75], "rhp": [0.35, -1, -0.25], "re": [-0.8, -0.9, 0]}, None,
                        extra={"nk": [(0, [3, 26, 0]), (2.8, [3, 27, 0]), (3.4, [-4, 0, 0]), (4.4, [-4, 1, 0]), (5.1, [3, 26, 0]), (W, [3, 26, 0])], "sp": [0, 4, 0]}, fist=(0.3, 0.7)), True, HAND)
put("salute", *on_top(idle, {"rh": [-0.235, 1.545, 0.135], "rha": [0.62, 0.62, -0.12], "rhp": [0.35, -0.55, 0.75], "re": [-1, -0.25, 0.25], "rw": ([0, 0.05, 0.42, 1.25, 1.7], [0, 0, 1, 1, 0])}, 1.9,
                      extra={"sp": [(0, [0, 0, 0]), (0.4, [0, -4, 0]), (1.3, [0, -4, 0]), (1.9, [0, 0, 0])]}), False, HAND)

care = made("kneel_help", W, {
    "pel": [(0, [0, 0.455, 0]), (2.2, [0.01, 0.45, 0.02]), (4.6, [-0.01, 0.455, 0.01]), (W, [0, 0.455, 0])], "hip": [(0, [6, 24, 0]), (2.2, [2, 28, 0]), (4.6, [8, 25, 0]), (W, [6, 24, 0])],
    "sp": [(0, [0, 32, 0]), (2.2, [-6, 35, 0]), (4.6, [6, 30, 0]), (W, [0, 32, 0])], "nk": [(0, [0, 4, 0]), (2.4, [6, 8, 0]), (3.6, [-12, -12, 0]), (5.0, [-14, -10, 0]), (6.2, [2, 6, 0]), (W, [0, 4, 0])],
    "lf": [0.15, ANK, 0.32], "lfr": [8, 0, 0], "lk": [0.3, 0.4, 1], "rf": [-0.12, 0.155, -0.38], "rfr": [-4, 55, 0], "rk": [-0.12, -1, 0.75],
    "lh": [(0, [0.16, 0.36, 0.55]), (1.5, [0.14, 0.34, 0.58]), (3.4, [0.18, 0.35, 0.54]), (5.4, [0.13, 0.36, 0.57]), (W, [0.16, 0.36, 0.55])], "lha": [-0.25, -0.35, 1], "lhp": [-0.25, -1, -0.3], "le": [1, -0.3, -0.5],
    "rh": [(0, [-0.10, 0.35, 0.58]), (0.9, [-0.08, 0.40, 0.56]), (1.9, [-0.05, 0.33, 0.61]), (3.0, [-0.12, 0.36, 0.56]), (4.2, [-0.16, 0.45, 0.50]), (5.2, [-0.08, 0.35, 0.58]), (6.6, [-0.05, 0.38, 0.58]), (W, [-0.10, 0.35, 0.58])], "rha": [0.25, -0.35, 1], "rhp": [0.25, -1, -0.3], "re": [-1, -0.3, -0.5]}, True, (0.25, 0.3))
care = clear(*care)
put("kneel_help", *care, True, HAND, floor="kneel")

# ---- write ------------------------------------------------------------------------------------------------------

facts, blob, at = {}, [], 0
for n in sorted(clips):
    q, p, f = clips[n]
    assert np.isfinite(q).all() and np.isfinite(p).all(), n
    if f["loop"]: q[-1] = q[0]; p[-1] = p[0]
    local = R.from_quat(rig.G[0]).inv().apply(p - rig.P[0])
    a = np.concatenate([q[:, 1:].reshape(len(q), -1), local], 1).astype("<f4")
    facts[n] = {**f, "frames": len(q), "offset": at}
    blob.append(a.tobytes()); at += a.size
json.dump({"fps": FPS, "bones": rig.names[1:], "hips": float(STAND), "leg": float(rig.leg), "clips": facts}, open(OUT + "/clips.json", "w"), indent=1)
open(OUT + "/clips.bin", "wb").write(b"".join(blob))
print(len(facts), "new clips,", at * 4 // 1024, "KB")
pickle.dump({n: c for n, c in clips.items()}, open(sys.argv[5] if len(sys.argv) > 5 else OUT + "/clips.pkl", "wb"))
