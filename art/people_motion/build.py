"""Makes every people clip. Usage: python3 build.py <folder with the source motion> <rig.glb> <out folder> [sheet.png]
Sources and licences: see README.md. Writes clips.json (facts) and clips.bin (rotations and hips), read by make_library.gd."""
import json
import sys

import numpy as np
from scipy.spatial.transform import Rotation as R

from mocap import (UE, DEF, bvh, close_loop, continuous, cut_loop, curl, face_forward, find_cycle, library, loop_on_ground, mirrored,
                   plant_feet, relax_fingers, retarget, turned)
from poses import animate, keyed
from skel import FPS, Rig, solve_limb

SRC, RIG, OUT = sys.argv[1], sys.argv[2], sys.argv[3]
UAL1 = SRC + "/ual1/Animation Library[Standard]/Godot/AnimationLibrary_Godot_Standard.glb"
UAL2 = SRC + "/ual2/Universal Animation Library 2 [Standard]/Unreal-Godot/UAL2_Standard.glb"
rig = Rig(RIG)
I = rig.i
ANK = rig.P[I["foot_l"]][1]            # ankle above the sole
STAND = rig.hip[1]
clips = {}


def put(name, q, pel, loop, source, **facts):
    clips[name] = (continuous(q), pel, {"loop": loop, "source": source, **facts})


def capture(f, a=0.0, b=None, mirror=False):
    q, p = retarget(rig, bvh(f"{SRC}/{f}.bvh"), a, b, mirror)
    return relax_fingers(rig, q), p


def bend(q, bone, yaw=0.0, pitch=0.0, roll=0.0):
    """Adds a constant turn to one bone, in the person's upright axes."""
    k = I[bone]
    loc = R.from_quat(rig.G[k]).inv() * R.from_euler("YXZ", [yaw, pitch, roll], degrees=True) * R.from_quat(rig.G[k])
    q = q.copy()
    q[:, k] = (R.from_quat(q[:, k]) * loc).as_quat()
    return q


def amplify(q, bone, by):
    k = I[bone]
    r = R.from_quat(q[:, k]); m = r.mean()
    q = q.copy(); q[:, k] = (m * R.from_rotvec((m.inv() * r).as_rotvec() * by)).as_quat()
    return q


def gait(name, f, lo, hi, first=0, last=None, edit=None, narrow=0.0, mirror=False, credit=None):
    q, p = capture(f, mirror=mirror)
    q, p = face_forward(rig, q, p)
    cost, a, n = find_cycle(rig, q, p, lo, hi, first=first, last=last)
    q, p = cut_loop(q, p, a, n, 7)
    d = p[-1] - p[0]
    q, p = turned(rig, q, p, -np.arctan2(d[0], d[2]))
    v = np.array([0, 0, (p[-1] - p[0])[2] / (n / FPS)])
    p = p - v[None] * (np.arange(n + 1) / FPS)[:, None]
    q, p = close_loop(q, p)
    p = p - [p[:-1, 0].mean(), 0, p[:-1, 2].mean() - rig.hip[2]]
    if edit: q = edit(q)
    if narrow:
        g, pp = rig.fk(q, p)
        for s, x in (("l", 1), ("r", -1)):
            solve_limb(rig, g, pp, "thigh_" + s, "calf_" + s, "foot_" + s, pp[:, I["foot_" + s]] - [narrow * x, 0, 0])
        q = rig.to_local(g)
    q, p, st = loop_on_ground(rig, q, p, v, speed=max(0.6, 0.5 * v[2]), height=0.05 if v[2] > 2.5 else 0.04)
    put(name, q, p, True, credit or f"CMU {f}", speed=round(float(v[2]), 3), stance=[round(float(st[s].mean()), 2) for s in "lr"])
    print(f"{name}: cost {cost:.2f}, {n / FPS:.2f} s, {v[2]:.2f} m/s, stance {clips[name][2]['stance']}")


def stand(name, f, a, b, lo, hi, edit=None, centre=True):
    q, p = capture(f, a, b)
    q, p = face_forward(rig, q, p)
    cost, s, n = find_cycle(rig, q, p, lo, hi, travel=False)
    q, p = cut_loop(q, p, s, n, 18)
    q, p = turned(rig, q, p, 0.0)
    q, p = face_forward(rig, q, p)
    q, p = close_loop(q, p)
    if edit: q = edit(q)
    if centre: q, p = centre_feet(q, p)
    q, p, _ = loop_on_ground(rig, q, p, speed=0.25, height=0.04)
    put(name, q, p, True, f"CMU {f}")
    print(f"{name}: cost {cost:.2f}, from {a + s / FPS:.1f} s, {n / FPS:.2f} s")


def centre_feet(q, p):
    g, pp = rig.fk(q, p)
    c = (pp[:, I["foot_l"]] + pp[:, I["foot_r"]]).mean(0) / 2
    return q, p - [c[0], 0, c[2] - rig.P[I["foot_l"]][2]]


def from_library(name, path, clip, loop, edit=None, centre=True, **facts):
    q, p = retarget(rig, library(path, clip, UE if path == UAL2 else DEF))
    if loop: q, p = close_loop(q, p)
    if edit: q = edit(q)
    if centre: q, p = centre_feet(q, p)
    if loop: q, p, _ = loop_on_ground(rig, q, p, speed=0.3, height=0.05)
    else: q, p, _ = plant_feet(rig, q, p, speed=0.35, height=0.04)
    put(name, q, p, loop, "Quaternius " + ("UAL2 " if path == UAL2 else "UAL1 ") + clip, **facts)


# ---- walking and running ---------------------------------------------------------------------------------------

gait("walk", "104_19", 0.95, 1.35)
gait("walk_f", "07_01", 0.9, 1.3, narrow=0.022, edit=lambda q: amplify(bend(bend(q, "upperarm_l", roll=-4), "upperarm_r", roll=4), "pelvis", 1.3))
gait("walk_old", "07_04", 1.0, 1.7, edit=lambda q: bend(bend(bend(amplify(amplify(q, "upperarm_l", 0.6), "upperarm_r", 0.6), "spine_01", pitch=7), "spine_03", pitch=9), "neck_01", pitch=-9))
gait("walk_fast", "07_12", 0.75, 1.1)
gait("run", "35_17", 0.55, 0.85)

# ---- standing --------------------------------------------------------------------------------------------------

stand("idle_2", "137_28", 17.8, 24.5, 3.9, 6.0, edit=lambda q: bend(bend(q, "neck_01", pitch=5), "head", pitch=6))
stand("idle_3", "137_23", 32.3, 37.6, 3.6, 5.0, edit=lambda q: bend(bend(q, "neck_01", pitch=13), "head", pitch=13))
from_library("idle_4", UAL2, "Idle_FoldArms_Loop", True)
from_library("talk", UAL1, "Idle_Talking_Loop", True)
from_library("call", UAL2, "Idle_TalkingPhone_Loop", True)


def life():
    """Small, slow, uneven sway of a real person who stands still: added to every hand-made clip."""
    q, _, _ = clips["idle_2"]
    g, _ = rig.fk(q, None)
    out = {}
    for b, par, k in (("spine_01", "pelvis", 0.5), ("spine_03", "spine_01", 0.5), ("head", "spine_03", 0.6)):
        t = lambda n: R.from_quat(g[:, I[n]]) * R.from_quat(rig.G[I[n]]).inv()
        d = t(par).inv() * t(b)
        out[b] = np.clip((d.mean().inv() * d).as_rotvec() * k, -0.07, 0.07)
    return out


LIFE = life()
SECONDS = (len(clips["idle_2"][0]) - 1) / FPS


def hand_made(name, seconds, keys, loop, fist=(0, 0), **facts):
    q, p, err = animate(rig, seconds, keys, LIFE, fist)
    if "start" in facts: q, p = on_a_path(q, p, facts)
    put(name, q, p, loop, "hand-made, sway from CMU 137_28", **facts)
    worst = max(err.values())
    print(f"{name}: {seconds:.2f} s, worst reach error {worst * 100:.1f} cm", {k: v for k, v in err.items() if v > 0.01} or "")


PATH = (0.08, 0.72)                    # the part of a climb in which the person's origin moves from the road to the seat


def on_a_path(q, p, f):
    """Takes the way from the road to the seat out of the hips and leaves it to the person's origin, so that the first
    and last pose stand and sit around the origin like every other clip. HumanAvatar moves the origin the same way."""
    u = np.clip((np.linspace(0, 1, len(q)) - PATH[0]) / (PATH[1] - PATH[0]), 0, 1)
    e = 1 - u * u * (3 - 2 * u)
    at, yaw = np.array(f["start"]) * e[:, None], R.from_rotvec(np.radians(f["start_yaw"]) * e[:, None] * [0, 1, 0])
    k = I["pelvis"]
    root = R.from_quat(rig.rest_q[rig.parent[k]])
    q = q.copy()
    q[:, k] = (root.inv() * yaw.inv() * root * R.from_quat(q[:, k])).as_quat()
    f["path"] = list(PATH)
    return continuous(q), yaw.inv().apply(p - at)


def on_top(name, base, arms, seconds=None, loop=True, extra=None, fist=(0, 0), **facts):
    """Keeps a clip's legs and body, moves the arms by hand. arms: the lh, rh ... channels of poses.animate."""
    from poses import basis, hand_axes, keyed
    from scipy.interpolate import PchipInterpolator
    q, p, f = clips[base]
    n = len(q) - 1 if seconds is None else int(seconds * FPS)
    ids = np.arange(n + 1) % (len(q) - 1) if seconds else np.arange(n + 1)
    q, p = q[ids].copy(), p[ids].copy()
    if extra: q = extra(q)
    t = np.arange(n + 1) / FPS
    ch = lambda v: PchipInterpolator([a for a, _ in v], np.array([b for _, b in v], float), axis=0)(np.clip(t, v[0][0], v[-1][0])) if keyed(v) else np.broadcast_to(np.array(v, float), (n + 1, 3))
    g, pp = rig.fk(q, p)
    for s, x in (("l", 1), ("r", -1)):
        if s + "h" not in arms: continue
        along, palm = hand_axes(rig, s)
        turn = basis(ch(arms[s + "ha"]), ch(arms[s + "hp"])) * basis(along[None], palm[None])[0].inv()
        want = turn * R.from_quat(rig.G[I["hand_" + s]])
        w = np.interp(t, *arms[s + "w"]) if s + "w" in arms else np.ones(n + 1)
        have, at = R.from_quat(g[:, I["hand_" + s]]), pp[:, I["hand_" + s]]
        rot = have * R.from_rotvec((have.inv() * want).as_rotvec() * w[:, None])
        # the hand moves with the chest, so it sways with the body
        chest = pp[:, I["spine_03"]] - pp[:, I["spine_03"]].mean(0)
        goal = at * (1 - w)[:, None] + (ch(arms[s + "h"]) + chest) * w[:, None]
        solve_limb(rig, g, pp, "upperarm_" + s, "lowerarm_" + s, "hand_" + s, goal, rot, None if s + "e" not in arms else ch(arms[s + "e"]))
    q = continuous(rig.to_local(g))
    for s, a in zip("lr", fist):
        if a:
            for x in ("index", "middle", "ring", "pinky"): curl(rig, q, s, x, 45 * a)
            curl(rig, q, s, "thumb", 20 * a)
    put(name, q, p, loop, f"arms hand-made on {f['source']}", **facts)


# relaxed standing: the weight goes over to one leg, stays, and comes back, never at even intervals
x0, x1, zz, kn = 0.012, -0.038, rig.hip[2], STAND - 0.014
W = 2 * SECONDS
hand_made("idle", W, {
    "pel": [(0, [x0, kn, zz]), (1.6, [x0 + 0.008, kn, zz + 0.004]), (2.7, [x1, kn - 0.006, zz]), (5.6, [x1 - 0.006, kn - 0.006, zz - 0.004]), (W - 0.7, [x0 - 0.002, kn, zz]), (W, [x0, kn, zz])],
    "hip": [(0, [2, 0, 1.2]), (1.6, [2, 0, 1.4]), (2.7, [-4, 1, -2.6]), (5.6, [-5, 1, -2.8]), (W - 0.7, [2, 0, 1.0]), (W, [2, 0, 1.2])],
    "sp": [(0, [0, 2, -1.2]), (1.8, [0, 2, -1.4]), (2.9, [2, 3, 2.4]), (5.8, [3, 3, 2.6]), (W - 0.5, [0, 2, -1.0]), (W, [0, 2, -1.2])],
    "nk": [(0, [0, 0, 0]), (2.0, [5, 1, 0]), (3.4, [-7, 2, 0]), (5.4, [-4, 0, 0]), (W, [0, 0, 0])],
    "lf": [0.112, ANK, 0.012], "rf": [-0.108, ANK, -0.02], "lfr": [13, 0, 0], "rfr": [-10, 0, 0],
    "lh": [(0, [0.232, 0.866, 0.035]), (2.7, [0.196, 0.858, 0.05]), (5.6, [0.192, 0.858, 0.048]), (W - 0.6, [0.232, 0.866, 0.035]), (W, [0.232, 0.866, 0.035])],
    "rh": [(0, [-0.205, 0.866, 0.02]), (2.7, [-0.262, 0.866, 0.03]), (5.6, [-0.268, 0.858, 0.032]), (W - 0.6, [-0.205, 0.866, 0.02]), (W, [-0.205, 0.866, 0.02])],
    "lha": [-0.06, -1, 0.16], "rha": [0.05, -1, 0.12], "lhp": [-1, 0, -0.25], "rhp": [1, 0, -0.3], "le": [0.5, -0.4, -1], "re": [-0.5, -0.4, -1]}, True)


on_top("phone", "idle", {"rh": [-0.07, 1.10, 0.30], "rha": [0.35, 0.75, 0.55], "rhp": [0.1, 0.55, -0.8], "re": [-0.55, -1, -0.2],
                         "lh": [0.10, 1.03, 0.27], "lha": [-0.75, 0.35, 0.5], "lhp": [-0.2, 0.75, -0.6], "le": [0.6, -1, -0.2]},
       extra=lambda q: bend(bend(q, "neck_01", pitch=14), "head", pitch=14), fist=(0.3, 0.55))
wt = [0, 0.45, 2.3, 2.9]
on_top("wave", "idle", {"rh": [(0, [-0.40, 1.46, 0.18])] + [(0.5 + 0.23 * k, [-0.40 + (0.06 if k % 2 else -0.08), 1.50, 0.18]) for k in range(8)] + [(2.9, [-0.38, 1.36, 0.2])],
                        "rha": [(0.5 + 0.23 * k, [0.42 if k % 2 else -0.30, 1, 0.05]) for k in range(8)], "rhp": [0, 0.0, 1], "re": [-0.8, -1, -0.1], "rw": (wt, [0, 1, 1, 0])},
       seconds=3.0, loop=False)
on_top("look_around", "idle", {}, seconds=4.0, loop=False)
q, p, f = clips["look_around"]
t = np.arange(len(q)) / FPS
yaw = np.interp(t, [0, 0.5, 0.9, 1.7, 2.3, 3.1, 3.7, 4], [0, -10, -52, -56, 38, 55, 8, 0])
yaw = np.convolve(np.pad(yaw, 5, "edge"), np.hanning(13)[1:-1] / np.hanning(13).sum(), "same")[5:-5]
for b, w in (("spine_03", 0.22), ("neck_01", 0.33), ("head", 0.45)):
    k = I[b]; G = R.from_quat(rig.G[k])
    q[:, k] = (R.from_quat(q[:, k]) * G.inv() * R.from_rotvec(np.radians(yaw * w)[:, None] * [0, 1, 0]) * G).as_quat()
clips["look_around"] = (q, p, f)


def turning(name, f, mirror=False):
    """One pair of steps of a real turn on the spot, made into a loop with a constant turning rate."""
    q, p = capture(f, mirror=mirror)
    q, p = face_forward(rig, q, p, slice(0, 10))
    g, _ = rig.fk(q, p)
    k = I["pelvis"]
    d = (R.from_quat(g[:, k]) * R.from_quat(rig.G[k]).inv()).apply([0, 0, 1])
    yaw = np.unwrap(np.arctan2(d[:, 0], d[:, 2]))
    rate = np.abs(np.gradient(np.convolve(yaw, np.ones(15) / 15, "same"), 1 / FPS))
    on = np.flatnonzero(rate > 0.6 * np.percentile(rate, 85))
    root = R.from_quat(rig.rest_q[rig.parent[k]])
    qq = q.copy(); qq[:, k] = (root.inv() * R.from_rotvec(-yaw[:, None] * [0, 1, 0]) * root * R.from_quat(q[:, k])).as_quat()
    cost, a, n = find_cycle(rig, continuous(qq), p * [0, 1, 0], 0.8, 1.9, travel=False, first=on[0], last=on[-1],
                            ok=lambda a, n: abs(yaw[a + n] - yaw[a]) / (n / FPS) > 0.8)
    w = (yaw[a + n] - yaw[a]) / (n / FPS)
    K = min(12, a)
    q2 = q[a - K:a + n + 1].copy()
    ang = yaw[a] + w * np.arange(-K, n + 1) / FPS
    q2[:, k] = (root.inv() * R.from_rotvec(-ang[:, None] * [0, 1, 0]) * root * R.from_quat(q2[:, k])).as_quat()
    pp = R.from_rotvec(-ang[:, None] * [0, 1, 0]).apply(p[a - K:a + n + 1] - p[a:a + n + 1].mean(0) * [1, 0, 1])
    q2, pp = cut_loop(q2, pp, K, n, K)
    q2, pp = close_loop(q2, pp)
    q2, pp = centre_feet(q2, pp)
    q2, pp, _ = loop_on_ground(rig, q2, pp, yaw_rate=w, speed=0.5, height=0.035)
    put(name, q2, pp, True, f"CMU {f}", turn=round(float(np.degrees(w)), 1))
    print(f"{name}: cost {cost:.2f}, {n / FPS:.2f} s, {np.degrees(w):.0f} deg/s")


turning("turn_a", "69_16")
turning("turn_b", "69_18")
for n in ("turn_a", "turn_b"):
    c = clips.pop(n)
    clips["turn_l" if c[2]["turn"] > 0 else "turn_r"] = c
if len([c for c in clips if c.startswith("turn_")]) == 1:
    have = [c for c in clips if c.startswith("turn_")][0]
    q, p, f = clips[have]
    g, _ = rig.fk(q, p)
    g, p2 = mirrored(rig, g, p)
    put("turn_r" if have == "turn_l" else "turn_l", rig.to_local(g), p2, True, f["source"] + " mirrored", turn=-f["turn"])

from_library("sit_down", UAL1, "Sitting_Enter", False, centre=False)
from_library("sit", UAL1, "Sitting_Idle_Loop", True, centre=False)
from_library("sit_talk", UAL1, "Sitting_Talking_Loop", True, centre=False)
from_library("stand_up", UAL1, "Sitting_Exit", False, centre=False)
from_library("pay", UAL1, "Interact", False)

# ---- stepping away: the person really moves; `shift` is where they end, `path` how far along it they are ----------

H = STAND - 0.012
FX = 0.105


def shifted(name, seconds, keys, shift, times, **kw):
    q, p, err = animate(rig, seconds, keys, LIFE, kw.pop("fist", (0, 0)))
    q, p, _ = plant_feet(rig, q, p, speed=0.35)
    t = np.arange(len(q)) / FPS
    u = np.clip((t - times[0]) / (times[1] - times[0]), 0, 1); u = u * u * (3 - 2 * u)
    p = p - np.array(shift)[None] * u[:, None]
    put(name, q, p, False, "hand-made, sway from CMU 137_28", shift=shift, shift_time=times)


ARMS = {"lh": [0.21, 0.866, 0.03], "rh": [-0.21, 0.866, 0.03], "lha": [0, -1, 0.12], "rha": [0, -1, 0.12]}
b = -0.40
shifted("startle", 1.7, {
    "pel": [(0, [0, H, 0]), (0.18, [0, H - 0.05, 0.0]), (0.42, [-0.03, H - 0.04, -0.20]), (0.72, [0.02, H - 0.03, b + 0.02]), (1.1, [0, H, b]), (1.7, [0, H, b])],
    "hip": [(0, [0, 0, 0]), (0.2, [0, -3, 0]), (0.5, [-7, -6, 0]), (1.1, [0, 0, 0])],
    "sp": [(0, [0, 2, 0]), (0.22, [4, -12, 0]), (0.6, [5, -7, 0]), (1.3, [0, 3, 0]), (1.7, [0, 2, 0])], "nk": [(0, [0, 0, 0]), (0.2, [0, 9, 0]), (0.8, [0, 5, 0]), (1.7, [0, 0, 0])],
    "rf": [(0, [-FX, ANK, 0]), (0.13, [-FX, ANK, 0]), (0.27, [-FX, ANK + 0.07, -0.20]), (0.42, [-FX - 0.02, ANK, b]), (1.7, [-FX - 0.02, ANK, b])],
    "lf": [(0, [FX, ANK, 0]), (0.45, [FX, ANK, 0]), (0.60, [FX, ANK + 0.06, b * 0.5]), (0.76, [FX, ANK, b - 0.03]), (1.7, [FX, ANK, b - 0.03])],
    "lh": [(0, [0.21, 0.866, 0.03]), (0.28, [0.22, 1.24, 0.16]), (0.7, [0.21, 1.20, b + 0.32]), (1.5, [0.21, 0.866, b + 0.03])],
    "rh": [(0, [-0.21, 0.866, 0.03]), (0.32, [-0.22, 1.18, 0.20]), (0.7, [-0.21, 1.12, b + 0.33]), (1.55, [-0.21, 0.866, b + 0.03])],
    "lha": [(0, [0, -1, 0.12]), (0.28, [0.1, 0.9, 0.5]), (0.8, [0.1, 0.7, 0.6]), (1.5, [0, -1, 0.12])], "rha": [(0, [0, -1, 0.12]), (0.32, [-0.1, 0.8, 0.6]), (0.8, [0, 0.5, 0.7]), (1.55, [0, -1, 0.12])],
    "lhp": [(0, [-1, 0, 0]), (0.28, [-0.2, -0.3, 1]), (0.8, [-0.2, -0.3, 1]), (1.5, [-1, 0, 0])], "rhp": [(0, [1, 0, 0]), (0.32, [0.2, -0.3, 1]), (0.8, [0.2, -0.3, 1]), (1.55, [1, 0, 0])]},
    [0, 0, b], [0.1, 0.8])


def side_step(name, x):
    m = 0.55 * x
    first, second = ("l", "r") if x > 0 else ("r", "l")
    a, c = FX * x, -FX * x
    shifted(name, 1.15, {
        "pel": [(0, [0, H, 0]), (0.2, [0.05 * x, H - 0.03, 0]), (0.5, [m * 0.6, H - 0.035, 0]), (0.8, [m, H - 0.01, 0]), (1.15, [m, H, 0])],
        "hip": [(0, [0, 0, 0]), (0.35, [12 * x, 3, -3 * x]), (1.0, [0, 0, 0])], "sp": [(0, [0, 2, 0]), (0.35, [-6 * x, 6, 4 * x]), (1.1, [0, 2, 0])], "nk": [(0, [0, 0, 0]), (0.25, [-14 * x, 3, 0]), (1.1, [0, 0, 0])],
        first + "f": [(0, [a, ANK, 0]), (0.08, [a, ANK, 0]), (0.25, [a + m * 0.55, ANK + 0.08, 0.02]), (0.42, [a + m, ANK, 0]), (1.15, [a + m, ANK, 0])],
        second + "f": [(0, [c, ANK, 0]), (0.45, [c, ANK, 0]), (0.62, [c + m * 0.5, ANK + 0.07, 0.03]), (0.80, [c + m, ANK, 0]), (1.15, [c + m, ANK, 0])],
        "lh": [(0, ARMS["lh"]), (0.35, [0.27 + m * 0.4, 0.90, 0.07]), (0.8, [0.21 + m, 0.865, 0.04]), (1.15, [0.21 + m, 0.866, 0.03])],
        "rh": [(0, ARMS["rh"]), (0.35, [-0.27 + m * 0.4, 0.90, 0.10]), (0.8, [-0.21 + m, 0.865, 0.04]), (1.15, [-0.21 + m, 0.866, 0.03])],
        "lha": ARMS["lha"], "rha": ARMS["rha"]}, [m, 0, 0], [0.05, 0.8])


side_step("step_aside_l", 1)
side_step("step_aside_r", -1)

# ---- on vehicles. The clip's floor is y = 0; `seat` is the point of the seat under the hips, so that
# HumanAvatar.sit_at() can put it on the vehicle's seat marker. Positions come from the three vehicle models. -------

HIP = 0.098                            # hip joint above a loaded seat
S = 1.0


def seat_keys(sp, lean, feet, foot=(8, 0, 0), knees=(0.12, 0.6, 1), hip_yaw=0.0, spine=0.0, neck=0.0, dz=0.0):
    f = np.array(feet, float)
    m = f * [-1, 1, 1] if f.ndim == 1 else None
    lf, rf = (f, m) if f.ndim == 1 else f
    return {"pel": [0, sp + HIP, dz], "hip": [hip_yaw, lean, 0], "sp": [0, spine, 0], "nk": [0, neck, 0], "lf": list(lf), "rf": list(rf),
            "lfr": list(foot), "rfr": [-foot[0], foot[1], -foot[2]], "lk": list(knees), "rk": [-knees[0], knees[1], knees[2]]}


def on_lap(sp, z=0.36, x=0.13, up=0.155):
    return {"lh": [x, sp + up, z], "rh": [-x - 0.01, sp + up - 0.005, z - 0.03], "lha": [-0.25, -0.12, 1], "rha": [0.3, -0.15, 1], "lhp": [0, -1, -0.1], "rhp": [0, -1, -0.1],
            "le": [0.7, -1, -0.5], "re": [-0.7, -1, -0.5]}


def grips(l, sp, along, palm, e=(0.8, -1, -0.2)):
    m = lambda v: [-v[0], v[1], v[2]]
    l = [l[0], l[1] + sp, l[2]]
    return {"lh": l, "rh": m(l), "lha": list(along), "rha": m(along), "lhp": list(palm), "rhp": m(palm), "lg": True, "rg": True, "le": list(e), "re": m(e)}


BAR = ((-0.18, -0.35, 1), (0, -1, -0.45))
AUTO_D, AUTO_P, BIKE_D, BIKE_P, CAR_D, CAR_P = 0.373, 0.375, 0.478, 0.46, 0.22, 0.22
hand_made("drive_auto", SECONDS, seat_keys(AUTO_D, -5, [0.17, ANK, 0.33], spine=17, neck=-9) | grips((0.334, 0.306, 0.434), AUTO_D, *BAR), True, (0.95, 0.95), seat=[0, AUTO_D, 0])
hand_made("sit_auto", SECONDS, seat_keys(AUTO_P, -24, [0.115, ANK, 0.40], spine=6, neck=12) | on_lap(AUTO_P, 0.21), True, (0.15, 0.2), seat=[0, AUTO_P, 0])
hand_made("drive_bike", SECONDS, seat_keys(BIKE_D, 2, [0.205, ANK, 0.12], foot=(12, 4, 0), knees=(0.2, 0.55, 1), spine=19, neck=-17) | grips((0.302, 0.174, 0.437), BIKE_D, *BAR), True, (0.95, 0.95), seat=[0, BIKE_D, 0])
hand_made("sit_bike", SECONDS, seat_keys(BIKE_P, 0, [0.20, ANK - 0.01, 0.10], foot=(14, 4, 0), knees=(0.34, 0.6, 1), spine=10, neck=-8) | on_lap(BIKE_P, 0.30, 0.17, 0.15), True, (0.15, 0.2), seat=[0, BIKE_P, 0])
hand_made("drive_car", SECONDS, seat_keys(CAR_D, -20, [[0.13, ANK, 0.60], [-0.10, ANK, 0.62]], foot=(6, -22, 0), spine=8, neck=11) | grips((0.177, 0.495, 0.334), CAR_D, (-0.12, 0.35, 1), (-1, 0.0, -0.12), (0.7, -1, -0.1)), True, (0.95, 0.95), seat=[0, CAR_D, 0])
hand_made("sit_car", SECONDS, seat_keys(CAR_P, -20, [0.115, ANK, 0.47], foot=(6, -8, 0), spine=6, neck=11) | on_lap(CAR_P, 0.23), True, (0.15, 0.2), seat=[0, CAR_P, 0])
SIDE = seat_keys(BIKE_P, 4, [0, 0, 0], hip_yaw=84, spine=6, neck=-4)
SIDE |= {"lf": [0.36, ANK - 0.03, -0.075], "rf": [0.375, ANK - 0.03, 0.055], "lfr": [80, 10, 0], "rfr": [86, 10, 0], "lk": [1, 0.75, -0.1], "rk": [1, 0.75, 0.1], "sp": [-16, 6, 0], "nk": [-24, -2, 0], "pel": [0.02, BIKE_P + HIP, 0],
         "lh": [0.33, BIKE_P + 0.165, -0.10], "lha": [1, -0.15, 0.35], "lhp": [0, -1, 0], "le": [-0.1, -1, -1], "rh": [0.30, BIKE_P + 0.17, 0.10], "rha": [1, -0.15, -0.3], "rhp": [0, -1, 0], "re": [-0.2, -1, 1]}
hand_made("sit_bike_side", SECONDS, SIDE, True, (0.15, 0.2), seat=[0, BIKE_P, 0])


def merge(end, keys, at):
    """Closes a movement on the exact pose of the seated loop it leads into."""
    out = {}
    for k in set(end) | set(keys):
        if k in ("lg", "rg"): continue
        v = keys.get(k)
        out[k] = end[k] if v is None else v + ([(at, list(end[k]))] if k in end else [])
    return out


def reverse(name, new, **facts):
    q, p, f = clips[name]
    put(new, q[::-1].copy(), p[::-1].copy(), False, f["source"], **{**{k: v for k, v in f.items() if k not in ("loop", "source")}, "off": True, **facts})


def climb_in(kind, sp, ground, x, z, end, head_low, floor_in, tall, T=2.2):
    """Into the back of an auto or a car from the kerb: inner foot first, duck, sit, pull the other foot in."""
    st = STAND + ground - 0.012
    y = ground + ANK
    keys = {
        "pel": [(0, [x, st, z]), (0.35, [x - 0.05, st - 0.01, z]), (0.75, [x * 0.62, st - 0.10, z - 0.02]), (1.15, [x * 0.22, sp + HIP + tall, z * 0.45]), (1.55, [0.0, sp + HIP + 0.02, 0.02])],
        "hip": [(0, [-70, 0, 0]), (0.4, [-60, 5, 0]), (0.8, [-52, 15, 4]), (1.2, [-26, 12, 0]), (1.7, [0, 0, 0])],
        "sp": [(0, [0, 3, 0]), (0.5, [4, 12, 0]), (0.9, [6, head_low, 0]), (1.3, [2, head_low * 0.7, 0])], "nk": [(0, [0, 2, 0]), (0.5, [8, 12, 0]), (0.95, [8, 2, 0]), (1.4, [0, 4, 0])],
        "rf": [(0, [x - 0.03, y, z + 0.10]), (0.15, [x - 0.03, y, z + 0.10]), (0.45, [x * 0.45, 0.20, z + 0.06]), (0.72, [-0.04, ANK, floor_in]), (1.45, [-0.06, ANK, floor_in])],
        "rfr": [(0, [-78, 0, 0]), (0.45, [-45, 12, 0]), (0.75, [-14, 0, 0])],
        "lf": [(0, [x + 0.02, y, z - 0.10]), (0.85, [x + 0.02, y, z - 0.10]), (1.18, [x * 0.70, y + 0.42, z + 0.10]), (1.5, [0.17, 0.17, floor_in + 0.02]), (1.75, [end["lf"][0], ANK, end["lf"][2]])],
        "lfr": [(0, [-62, 0, 0]), (0.8, [-50, 0, 0]), (1.0, [-30, 35, 0]), (1.4, [0, 12, 0]), (1.75, [8, 0, 0])],
        "lk": [(0, [-0.6, 0.35, 0.6]), (0.9, [-0.5, 0.35, 0.8]), (1.5, [0.2, 0.6, 1])], "rk": [(0, [-1, 0.35, 0.25]), (0.7, [-0.6, 0.5, 0.8])],
        "lh": [(0, [x + 0.06, ground + 0.80, z - 0.22]), (0.45, [x - 0.16, sp + 0.62, z + 0.33]), (0.95, [x - 0.18, sp + 0.60, z + 0.34]), (1.45, [0.28, sp + 0.30, 0.34])],
        "lha": [(0, [0, -1, 0.1]), (0.45, [-0.35, 0.3, 1]), (0.95, [-0.2, 0.3, 1]), (1.5, [-0.1, -0.2, 1])], "lhp": [(0, [0, 0, 1]), (0.45, [-1, 0, 0]), (0.95, [-1, 0, 0]), (1.6, [0, -1, 0])],
        "rh": [(0, [x - 0.05, ground + 0.80, z + 0.22]), (0.5, [x - 0.30, ground + 0.92, z + 0.20]), (0.95, [x * 0.2 - 0.16, sp + 0.25, 0.32]), (1.4, [-0.2, sp + 0.18, 0.25])],
        "rha": [(0, [0, -1, 0.1]), (0.6, [-0.3, -0.7, 0.6]), (1.2, [0, -0.6, 0.8])], "rhp": [(0, [0, 0, -1]), (0.6, [0.6, 0, -0.6]), (1.3, [0.3, -1, 0])]}
    hand_made(f"get_on_{kind}", T, merge(end, keys, T - 0.12), False, (0.35, 0.25), seat=[0, sp, 0], start=[round(x, 3), round(ground, 3), round(z, 3)], start_yaw=-70)
    reverse(f"get_on_{kind}", f"get_off_{kind}")


climb_in("auto", AUTO_P, AUTO_P - 0.728, 0.80, 0.36, seat_keys(AUTO_P, -24, [0.115, ANK, 0.40], spine=6, neck=12) | on_lap(AUTO_P, 0.21), 22, 0.40, 0.17)
climb_in("car", CAR_P, CAR_P - 0.50, 0.80, 0.30, seat_keys(CAR_P, -20, [0.115, ANK, 0.47], foot=(6, -8, 0), spine=6, neck=11) | on_lap(CAR_P, 0.23), 34, 0.45, 0.05)

G = BIKE_P - 0.832                     # the road, seen from the pillion seat
y, st = G + ANK, STAND + G - 0.012
ASTRIDE = seat_keys(BIKE_P, 0, [0.20, ANK - 0.01, 0.10], foot=(14, 4, 0), knees=(0.34, 0.6, 1), spine=10, neck=-8) | on_lap(BIKE_P, 0.30, 0.17, 0.15)
hand_made("get_on_bike", 2.1, merge(ASTRIDE, {
    "pel": [(0, [0.52, st, -0.02]), (0.35, [0.49, st + 0.0, 0.03]), (0.75, [0.33, BIKE_P + 0.36, 0.02]), (1.1, [0.16, BIKE_P + 0.33, 0.0]), (1.45, [0.03, BIKE_P + 0.20, 0.0]), (1.75, [0, BIKE_P + HIP, 0])],
    "hip": [(0, [-12, 0, 0]), (0.5, [-14, 10, 4]), (0.95, [-24, 26, 14]), (1.35, [-8, 14, 4]), (1.75, [0, 0, 0])],
    "sp": [(0, [0, 3, 0]), (0.6, [6, 12, 0]), (1.0, [10, 16, -6]), (1.5, [2, 14, 0])], "nk": [(0, [0, 2, 0]), (0.8, [10, 4, 0]), (1.5, [0, -6, 0])],
    "lf": [(0, [0.60, y, 0.02]), (0.12, [0.60, y, 0.02]), (0.35, [0.38, 0.02, 0.10]), (0.55, [0.24, ANK, 0.10]), (1.5, [0.23, ANK, 0.10])], "lfr": [(0, [0, 0, 0]), (0.5, [10, 4, 0])],
    "rf": [(0, [0.42, y, -0.06]), (0.55, [0.42, y, -0.07]), (0.80, [0.40, G + 0.42, -0.38]), (1.05, [0.10, BIKE_P + 0.26, -0.56]), (1.28, [-0.26, BIKE_P + 0.12, -0.36]), (1.55, [-0.33, 0.24, 0.0]), (1.85, [-0.20, ANK - 0.01, 0.10])],
    "rfr": [(0, [-6, 0, 0]), (0.62, [-6, 25, 0]), (1.05, [-35, 35, 0]), (1.4, [-20, 20, 0]), (1.8, [-14, 4, 0])],
    "rk": [(0, [-0.1, 0.35, 1]), (0.7, [-0.4, -0.1, 1]), (1.05, [-1, 0.3, 0.6]), (1.35, [-0.9, 0.6, 0.8]), (1.8, [-0.34, 0.6, 1])], "lk": [(0, [0.05, 0.35, 1]), (0.6, [0.25, 0.5, 1])],
    "lh": [(0, [0.76, G + 0.80, 0.0]), (0.45, [0.22, BIKE_P + 0.60, 0.36]), (1.45, [0.20, BIKE_P + 0.58, 0.34]), (1.8, [0.2, BIKE_P + 0.25, 0.32])],
    "lha": [(0, [0, -1, 0.12]), (0.45, [-0.2, 0.1, 1]), (1.45, [-0.1, 0.0, 1])], "lhp": [(0, [-1, 0, 0]), (0.45, [0, -1, 0]), (1.5, [0, -1, 0])],
    "rh": [(0, [0.30, G + 0.80, 0.0]), (0.5, [0.05, BIKE_P + 0.50, 0.30]), (0.95, [-0.10, BIKE_P + 0.56, 0.34]), (1.45, [-0.18, BIKE_P + 0.55, 0.33]), (1.8, [-0.2, BIKE_P + 0.25, 0.3])],
    "rha": [(0, [0, -1, 0.12]), (0.5, [0, 0.0, 1]), (1.45, [0.1, 0, 1])], "rhp": [(0, [1, 0, 0]), (0.5, [0, -1, 0]), (1.5, [0, -1, 0])]}, 2.0),
    False, (0.2, 0.2), seat=[0, BIKE_P, 0], start=[0.51, round(G, 3), -0.02], start_yaw=-12)
reverse("get_on_bike", "get_off_bike")
hand_made("get_on_bike_side", 1.9, merge(SIDE, {
    "pel": [(0, [0.40, st, 0]), (0.35, [0.37, st - 0.05, 0]), (0.7, [0.18, BIKE_P + 0.20, 0]), (1.0, [0.06, BIKE_P + 0.13, 0]), (1.3, [0.02, BIKE_P + HIP, 0])],
    "hip": [(0, [80, 0, 0]), (0.4, [80, 10, 0]), (0.8, [82, -4, 0]), (1.3, [84, 4, 0])], "sp": [(0, [0, 3, 0]), (0.4, [-6, 14, 0]), (0.9, [-10, 10, 0])], "nk": [(0, [0, 2, 0]), (0.6, [-14, 4, 0])],
    "lf": [(0, [0.42, y, -0.10]), (0.62, [0.42, y, -0.10]), (0.95, [0.46, G + 0.22, -0.09]), (1.4, [0.37, ANK - 0.03, -0.075])], "rf": [(0, [0.42, y, 0.10]), (0.75, [0.42, y, 0.09]), (1.1, [0.48, G + 0.24, 0.07]), (1.55, [0.375, ANK - 0.03, 0.055])],
    "lfr": [(0, [80, 0, 0]), (0.62, [80, 0, 0]), (0.85, [80, 30, 0]), (1.4, [80, 10, 0])], "rfr": [(0, [80, 0, 0]), (0.75, [82, 0, 0]), (1.0, [84, 28, 0]), (1.55, [86, 10, 0])],
    "lh": [(0, [0.40, G + 0.80, -0.22]), (0.4, [0.12, BIKE_P + 0.10, -0.20]), (0.95, [0.08, BIKE_P + 0.06, -0.20]), (1.5, [0.33, BIKE_P + 0.165, -0.10])], "rh": [(0, [0.40, G + 0.80, 0.22]), (0.45, [0.06, BIKE_P + 0.45, 0.33]), (1.1, [0.04, BIKE_P + 0.44, 0.33]), (1.6, [0.30, BIKE_P + 0.17, 0.10])],
    "lha": [(0, [0.1, -1, 0]), (0.4, [-0.3, -0.8, -0.2]), (0.95, [-0.3, -0.8, -0.2]), (1.5, [1, -0.15, 0.35])], "rha": [(0, [0.1, -1, 0]), (0.45, [-0.5, 0.1, 0.8]), (1.1, [-0.5, 0.1, 0.8]), (1.6, [1, -0.15, -0.3])],
    "lhp": [(0, [0, 0, 1]), (0.4, [-0.8, 0, 0.5]), (1.5, [0, -1, 0])], "rhp": [(0, [0, 0, -1]), (0.45, [0, -1, 0])]}, 1.75),
    False, (0.2, 0.2), seat=[0, BIKE_P, 0], start=[0.41, round(G, 3), 0.0], start_yaw=80)
reverse("get_on_bike_side", "get_off_bike_side")
# leaning forward to show the driver a phone or hand over money, from the back seat of an auto or a car
for kind, sp, lap in (("auto", AUTO_P, 0.40), ("car", CAR_P, 0.47)):
    end = seat_keys(sp, -22, [0.115, ANK, lap], spine=6, neck=12) | on_lap(sp, 0.22)
    r0, a0, p0 = end["rh"], end["rha"], end["rhp"]
    hand_made(f"pay_{kind}", 2.8, end | {"hip": [(0, end["hip"]), (0.7, [6, 8, 0]), (1.9, [6, 8, 0]), (2.7, end["hip"])], "sp": [(0, [0, 6, 0]), (0.7, [14, 18, 0]), (1.9, [14, 18, 0]), (2.7, [0, 6, 0])], "nk": [(0, [0, 12, 0]), (0.7, [0, -8, 0]), (1.9, [0, -8, 0]), (2.7, [0, 12, 0])],
        "rh": [(0, r0), (0.75, [-0.08, sp + 0.55, 0.66]), (1.8, [-0.08, sp + 0.56, 0.67]), (2.7, r0)], "rha": [(0, a0), (0.75, [0.05, 0.45, 1]), (1.8, [0.05, 0.45, 1]), (2.7, a0)], "rhp": [(0, p0), (0.75, [0.25, 1, -0.3]), (1.8, [0.25, 1, -0.3]), (2.7, p0)]}, False, (0.15, 0.4), seat=[0, sp, 0])

# ---- write -----------------------------------------------------------------------------------------------------

order = sorted(clips)
facts, blob, at = {}, [], 0
bones = rig.names[1:]
for n in order:
    q, p, f = clips[n]
    assert np.isfinite(q).all() and np.isfinite(p).all(), n
    if f["loop"]: q[-1] = q[0]; p[-1] = p[0]
    local = R.from_quat(rig.G[0]).inv().apply(p - rig.P[0])      # hips as the root bone sees them
    a = np.concatenate([q[:, 1:].reshape(len(q), -1), local], 1).astype("<f4")
    facts[n] = {**f, "frames": len(q), "offset": at}
    blob.append(a.tobytes()); at += a.size
json.dump({"fps": FPS, "bones": bones, "hips": float(STAND), "leg": float(rig.leg), "clips": facts}, open(OUT + "/clips.json", "w"), indent=1)
open(OUT + "/clips.bin", "wb").write(b"".join(blob))
print(len(order), "clips,", sum(f["frames"] for f in facts.values()), "frames,", at * 4 // 1024, "KB")
if len(sys.argv) > 4:
    import pickle
    pickle.dump({n: (clips[n][0], clips[n][1]) for n in order}, open(sys.argv[4], "wb"))
