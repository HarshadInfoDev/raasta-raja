"""Reads free motion data (CMU captures as BVH, Quaternius libraries as GLB) and puts it on our rig."""
import numpy as np
from scipy.spatial.transform import Rotation as R, Slerp

from skel import FPS, accessor, between, continuous, read_glb, solve_limb

CMU = {"pelvis": "Hips", "spine_01": "LowerBack", "spine_02": "Spine", "spine_03": "Spine1", "neck_01": "Neck1", "head": "Head"}
UE = {n: n for n in ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01"]} | {"head": "Head"}
DEF = {"pelvis": "DEF-hips", "spine_01": "DEF-spine.001", "spine_02": "DEF-spine.002", "spine_03": "DEF-spine.003", "neck_01": "DEF-neck", "head": "DEF-head"}
for s, S, D in [("l", "Left", "L"), ("r", "Right", "R")]:
    CMU |= {"clavicle_" + s: S + "Shoulder", "upperarm_" + s: S + "Arm", "lowerarm_" + s: S + "ForeArm", "hand_" + s: S + "Hand",
            "thigh_" + s: S + "UpLeg", "calf_" + s: S + "Leg", "foot_" + s: S + "Foot", "ball_" + s: S + "ToeBase"}
    for a, b in [("clavicle", "shoulder"), ("upperarm", "upper_arm"), ("lowerarm", "forearm"), ("hand", "hand"), ("thigh", "thigh"), ("calf", "shin"), ("foot", "foot"), ("ball", "toe")]:
        UE[f"{a}_{s}"] = f"{a}_{s}"
        DEF[f"{a}_{s}"] = f"DEF-{b}.{D}"
    for f in ["index", "middle", "ring", "pinky", "thumb"]:
        for k in "123":
            UE[f"{f}_0{k}_{s}"] = f"{f}_0{k}_{s}"
            DEF[f"{f}_0{k}_{s}"] = f"DEF-{'' if f == 'thumb' else 'f_'}{f}.0{k}.{D}"
NEXT = {"clavicle": "upperarm", "upperarm": "lowerarm", "lowerarm": "hand", "thigh": "calf", "calf": "foot"}


class Source:
    """names, global rotations [T,B,3x3 as Rotation list], positions [T,B,3], reference pose, frames per second"""

    def __init__(self, names, rot, pos, ref_rot, ref_pos, fps, mapping):
        self.i = {n: k for k, n in enumerate(names)}
        self.rot, self.pos, self.ref_rot, self.ref_pos, self.fps, self.map = rot, pos, ref_rot, ref_pos, fps, mapping

    def has(self, bone):
        return bone in self.map and self.map[bone] in self.i

    def k(self, bone):
        return self.i[self.map[bone]]


def bvh(path):
    names, parent, offset, chans, stack = [], [], [], [], []
    lines = iter(open(path).read().splitlines())
    for l in lines:
        w = l.split()
        if not w:
            continue
        if w[0] in ("ROOT", "JOINT"):
            names.append(w[1]); parent.append(stack[-1] if stack else -1); offset.append(None); chans.append([])
            cur = len(names) - 1
        elif w[0] == "End":
            cur = -2
        elif w[0] == "{":
            stack.append(cur)
        elif w[0] == "}":
            stack.pop()
        elif w[0] == "OFFSET" and stack[-1] >= 0:
            offset[stack[-1]] = [float(x) for x in w[1:]]
        elif w[0] == "CHANNELS":
            chans[stack[-1]] = w[2:]
        elif w[0] == "Frame":
            dt = float(w[2]); break
    data = np.array([[float(x) for x in l.split()] for l in lines if l.strip()])
    T = len(data)
    rot, pos = np.zeros((T, len(names), 4)), np.zeros((T, len(names), 3))
    c = 0
    for k in range(len(names)):
        ch = chans[k]
        v = data[:, c:c + len(ch)]; c += len(ch)
        ang = [x for x in ch if "rotation" in x]
        q = R.from_euler("".join(x[0] for x in ang), v[:, [ch.index(x) for x in ang]], degrees=True)   # intrinsic
        if parent[k] < 0:
            pos[:, k] = v[:, [ch.index(a + "position") for a in "XYZ"]]
            rot[:, k] = q.as_quat()
        else:
            pr = R.from_quat(rot[:, parent[k]])
            rot[:, k] = (pr * q).as_quat()
            pos[:, k] = pos[:, parent[k]] + pr.apply(np.broadcast_to(offset[k], (T, 3)))
    s = Source(names, rot[1:], pos[1:], rot[0], pos[0], 1.0 / dt, CMU)
    return s


_glb = {}


def library(path, clip, mapping):
    if path not in _glb:
        _glb[path] = read_glb(path)
    j, b = _glb[path]
    nodes = j["nodes"]
    parent = {c: i for i, x in enumerate(nodes) for c in x.get("children", [])}

    def frames(name):
        an = [a for a in j["animations"] if a["name"] == name][0]
        end = max(j["accessors"][s["input"]]["max"][0] for s in an["samplers"])
        T = int(round(end * FPS)) + 1
        t = np.linspace(0, end, T)
        q = np.array([[x.get("rotation", [0, 0, 0, 1]) for x in nodes]] * T, float)
        p = np.array([[x.get("translation", [0, 0, 0]) for x in nodes]] * T, float)
        for ch in an["channels"]:
            s = an["samplers"][ch["sampler"]]
            k, v = accessor(j, b, s["input"])[:, 0], accessor(j, b, s["output"])
            n = ch["target"]["node"]
            if ch["target"]["path"] == "rotation":
                q[:, n] = R.from_quat(v).as_quat()[0] if len(k) < 2 else Slerp(k, R.from_quat(v))(np.clip(t, k[0], k[-1])).as_quat()
            elif ch["target"]["path"] == "translation":
                p[:, n] = np.stack([np.interp(t, k, v[:, a]) for a in range(3)], 1)
        G, P = np.zeros_like(q), np.zeros_like(p)

        def walk(i, par):
            if par is None:
                G[:, i], P[:, i] = q[:, i], p[:, i]
            else:
                r = R.from_quat(G[:, par])
                G[:, i], P[:, i] = (r * R.from_quat(q[:, i])).as_quat(), P[:, par] + r.apply(p[:, i])
            for c in nodes[i].get("children", []):
                walk(c, i)
        for i in range(len(nodes)):
            if i not in parent:
                walk(i, None)
        return G, P
    rG, rP = frames("A_TPose")
    G, P = frames(clip)
    return Source([x.get("name", "") for x in nodes], G, P, rG[0], rP[0], FPS, mapping)


def retarget(rig, src, start=0.0, end=None, mirror=False):
    """Global turn of each source bone since its reference pose, applied to our rig in the same reference pose."""
    end = end if end is not None else (len(src.rot) - 1) / src.fps
    t = np.arange(start, end + 1e-6, 1.0 / FPS)
    f0 = np.clip(t * src.fps, 0, len(src.rot) - 1.001)
    lo = f0.astype(int); w = f0 - lo
    pos = src.pos[lo] * (1 - w)[:, None, None] + src.pos[lo + 1] * w[:, None, None]
    T = len(t)

    def turn(k):
        a, b = R.from_quat(src.rot[lo, k]), R.from_quat(src.rot[lo + 1, k])
        q = a * R.from_rotvec((a.inv() * b).as_rotvec() * w[:, None])
        return q * R.from_quat(src.ref_rot[k]).inv()

    def ref_dir(b):
        a, s = b.rsplit("_", 1)
        if a in NEXT:
            return src.ref_pos[src.k(NEXT[a] + "_" + s)] - src.ref_pos[src.k(b)]
        return None
    upper, fore = {}, {}
    g = np.zeros((T, len(rig.names), 4))
    for k, n in enumerate(rig.names):
        par = rig.parent[k]
        if n == "Root":
            g[:, k] = rig.G[k]
        elif src.has(n):
            align = R.identity()
            d = ref_dir(n) if n[-2:] in ("_l", "_r") else None
            a, _, s = n.rpartition("_")
            if d is not None:
                own = rig.P[rig.i[NEXT[a] + "_" + s]] - rig.P[k]
                if a == "lowerarm":     # follow the upper arm's alignment first, so the forearm keeps its natural twist
                    first = upper[s]
                    align = between(first.apply(own)[None], d[None])[0] * first
                else:
                    align = between(own[None], d[None])[0]
                if a == "upperarm":
                    upper[s] = align
                if a == "clavicle":
                    align = R.identity()
            elif a == "hand" or any(a.startswith(f) for f in ("index", "middle", "ring", "pinky", "thumb")):
                align = fore[s]
            if a == "lowerarm":
                fore[s] = align
            g[:, k] = (turn(src.k(n)) * align * R.from_quat(rig.G[k])).as_quat()
        else:
            g[:, k] = (R.from_quat(g[:, par]) * R.from_quat(rig.rest_q[k])).as_quat()
    hip = src.k("pelvis")
    sl = sum(np.linalg.norm(src.ref_pos[src.k(b + "_l")] - src.ref_pos[src.k(a + "_l")]) for a, b in [("thigh", "calf"), ("calf", "foot")])
    scale = rig.leg / sl
    # hips above the ankles: the leg length ratio places them, our own ankle height is added back
    ground = src.ref_pos[src.k("foot_l")][1]
    pel = pos[:, hip] * scale
    hip_off = rig.hip[1] - rig.P[rig.i["thigh_l"]][1]
    src_off = (src.ref_pos[hip][1] - src.ref_pos[src.k("thigh_l")][1]) * scale
    pel[:, 1] = (pos[:, hip][:, 1] - ground) * scale - src_off + hip_off + rig.P[rig.i["foot_l"]][1]
    if mirror:
        g, pel = mirrored(rig, g, pel)
    q = continuous(rig.to_local(g))
    return q, pel


def mirrored(rig, g, pel):
    m = np.zeros_like(g)
    for k, n in enumerate(rig.names):
        o = rig.i[n[:-2] + {"_l": "_r", "_r": "_l"}[n[-2:]]] if n[-2:] in ("_l", "_r") else k
        d = R.from_quat(g[:, o]) * R.from_quat(rig.G[o]).inv()
        x = d.as_quat() * [1, -1, -1, 1]
        m[:, k] = (R.from_quat(x) * R.from_quat(rig.G[k])).as_quat()
    return m, pel * [-1, 1, 1]


def face_forward(rig, q, pel, frames=None):
    """Turns the clip so that the pelvis looks along +Z on average and starts above the origin."""
    g, _ = rig.fk(q, pel)
    d = (R.from_quat(g[:, rig.i["pelvis"]]) * R.from_quat(rig.G[rig.i["pelvis"]]).inv()).apply([0, 0, 1])
    d = d[frames].mean(0) if frames is not None else d.mean(0)
    return turned(rig, q, pel, -np.arctan2(d[0], d[2]))


def turned(rig, q, pel, yaw):
    y = R.from_rotvec([0, yaw, 0])
    k = rig.i["pelvis"]
    root = R.from_quat(rig.rest_q[rig.parent[k]])
    q = q.copy()
    q[:, k] = (root.inv() * y * root * R.from_quat(q[:, k])).as_quat()
    c = pel[0] * [1, 0, 1]
    return continuous(q), y.apply(pel - c)


def close_loop(q, pel, drift=None):
    """Spreads the small difference between last and first frame over the clip. The last frame equals the first."""
    T = len(q)
    k = np.linspace(0, 1, T)
    q = continuous(q)
    out = np.zeros_like(q)
    for b in range(q.shape[1]):
        d = (R.from_quat(q[0, b]) * R.from_quat(q[-1, b]).inv()).as_rotvec()
        out[:, b] = (R.from_rotvec(d[None] * k[:, None]) * R.from_quat(q[:, b])).as_quat()
    e = pel[0] - pel[-1] + (drift if drift is not None else 0)
    return continuous(out), pel + e[None] * k[:, None]


def cut_loop(q, pel, a, n, blend):
    """Cuts frames a to a+n. The last frames turn into the ones that came before a, so pose and speed both match."""
    K = min(blend, a, n // 2)
    q2, p2 = continuous(q[a - K:a + n + 1]), pel[a - K:a + n + 1].copy()
    gone = p2[-1] - p2[K]
    for i in range(1, K + 1):
        w = i / K; w = w * w * (3 - 2 * w)
        x, y = R.from_quat(q2[n + i]), R.from_quat(q2[i])
        q2[n + i] = (x * R.from_rotvec((x.inv() * y).as_rotvec() * w)).as_quat()
        p2[n + i] = p2[n + i] * (1 - w) + (p2[i] + gone) * w
    return continuous(q2[K:]), p2[K:]


def pose_gap(q, a, b):
    d = np.clip(np.abs(np.sum(q[a] * q[b], -1)), 0, 1)
    return 2 * np.arccos(d)


CORE = ["pelvis", "spine_02", "spine_03", "head", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r"]


def find_cycle(rig, q, pel, lo_s, hi_s, skip=0.25, travel=True, first=0, last=None, ok=None):
    """Best (start, length) of a repeating stretch: same pose, same speed of change, straight and level."""
    ids = [rig.i[b] for b in CORE]
    x = q[:, ids]
    last = len(q) if last is None else last
    best = (1e9, 0, 0)
    for L in range(int(lo_s * FPS), int(hi_s * FPS) + 1):
        for a in range(max(1, first), last - L - 2):
            if ok and not ok(a, L): continue
            c = pose_gap(x, a, a + L).sum() + 0.5 * (pose_gap(x, a - 1, a + L - 1).sum() + pose_gap(x, a + 1, a + L + 1).sum())
            c += 6 * abs(pel[a, 1] - pel[a + L, 1])
            if travel:      # straight: the middle of the path lies on the line between the ends
                d = pel[a + L] - pel[a]
                n = np.hypot(d[0], d[2])
                if n < 0.3: continue
                m = pel[a + L // 2] - pel[a]
                c += 4 * abs(d[0] * m[2] - d[2] * m[0]) / n
            else:
                c += 5 * np.hypot(*(pel[a + L] - pel[a])[[0, 2]])
            c /= 1 + (0 if travel else 0.12 * L / FPS)
            if c < best[0]: best = (c, a, L)
    return best


def plant_feet(rig, q, pel, height=0.028, speed=0.55, force=None):
    """Stops sliding. The clip is in world space (the person really travels). While a sole point is down it stays
    where it is; between contacts the correction eases over. force: stance masks to use instead of finding them."""
    dt = 1.0 / FPS
    g, p = rig.fk(q, pel)
    N = len(q)
    level = {s: np.percentile(rig.sole_points(g, p, s)[:, :, 1].min(1), 25) for s in "lr"}
    base = min(level.values())
    pel = pel - [0, base, 0]
    p[:, 1:] -= [0, base, 0]
    stance, goals = {}, {}
    for s in "lr":
        pts = rig.sole_points(g, p, s)
        vel = np.gradient(pts, dt, axis=0)
        h = pts[:, :, 1] - (level[s] - base)      # each foot against its own floor: captures are a little uneven
        k = h.argmin(1)
        v = vel[np.arange(N), k]
        pace = np.hypot(v[:, 0], v[:, 2])
        # the second part catches the rolling off over the toes, which captures often show a few centimetres too high
        down = _tidy(((h.min(1) < height) & (pace < speed)) | ((h.min(1) < 0.075) & (pace < 0.28))) if force is None else force[s]
        corr = np.zeros((N, 3))
        for a, b in _runs(down):
            off = np.zeros((b, 3))
            for m in range(1, b):
                off[m] = off[m - 1] - (pts[a + m, k[a + m]] - pts[a + m - 1, k[a + m]])
            off[:, 1] = 0
            off -= off.mean(0)
            corr[a:a + b] = off
            corr[a:a + b, 1] = -pts[a:a + b, :, 1].min(1)
        for a, b in _runs(~down):
            if b == N: break
            pa = corr[a - 1] if a > 0 else corr[a + b]
            pb = corr[a + b] if a + b < N else pa
            u = (np.arange(b) + 1) / (b + 1)
            u = (u * u * (3 - 2 * u))[:, None]
            corr[a:a + b] = pa * (1 - u) + pb * u
            # a swinging foot clears the road
            over = 0.022 * np.sqrt(np.sin(np.pi * (np.arange(b) + 1) / (b + 1)))
            corr[a:a + b, 1] += np.maximum(0, over - (pts[a:a + b, :, 1].min(1) + corr[a:a + b, 1]))
        goal = p[:, rig.i["foot_" + s]] + corr
        goals[s], stance[s] = goal, down
    # where a planted foot is out of reach the hips come down to it, smoothly
    drop = np.zeros(N)
    for s in "lr":
        hip, d = p[:, rig.i["thigh_" + s]], goals[s]
        flat = np.hypot(hip[:, 0] - d[:, 0], hip[:, 2] - d[:, 2])
        need = hip[:, 1] - d[:, 1] - np.sqrt(np.maximum(0, (0.992 * rig.leg) ** 2 - flat ** 2))
        drop = np.maximum(drop, np.where(stance[s], need, need - 0.02))
    w = 5
    drop = np.array([drop[max(0, i - w):i + w + 1].max() for i in range(N)])
    k = np.hanning(2 * w + 3)[1:-1]
    drop = np.convolve(np.pad(drop, w, "edge"), k / k.sum(), "valid")
    pel = pel - np.outer(drop, [0, 1, 0])
    p[:, 1:] -= np.outer(drop, [0, 1, 0])[:, None]
    for s in "lr":
        solve_limb(rig, g, p, "thigh_" + s, "calf_" + s, "foot_" + s, goals[s])
    return continuous(rig.to_local(g)), pel, stance


def _runs(mask):
    e = np.flatnonzero(np.diff(np.concatenate([[0], mask.astype(int), [0]])))
    return [(a, b - a) for a, b in zip(e[::2], e[1::2])]


def _tidy(m):
    m = m.copy()
    for flag, least in [(False, 3), (True, 4)]:      # short gaps closed, then short contacts dropped
        for a, b in _runs(m == flag):
            if b < least and b < len(m): m[a:a + b] = not flag
    return m


def travel(q, pel, rig, vel, yaw_rate=0.0, sign=1.0):
    """Adds (or removes, sign -1) steady travel: velocity in the person's own frame and a turn, both around the origin."""
    t = np.arange(len(q)) / FPS
    k = rig.i["pelvis"]
    root = R.from_quat(rig.rest_q[rig.parent[k]])
    if yaw_rate:
        y = R.from_rotvec((yaw_rate * t * sign)[:, None] * [0, 1, 0])
        q = q.copy()
        q[:, k] = (root.inv() * y * root * R.from_quat(q[:, k])).as_quat()
        pel = y.apply(pel)
    return continuous(q), pel + np.asarray(vel)[None] * t[:, None] * sign


def loop_on_ground(rig, q, pel, vel=(0, 0, 0), yaw_rate=0.0, **kw):
    """q, pel: one closed in-place cycle, last frame equal to the first. Plants the feet over three cycles, keeps the middle."""
    n = len(q) - 1
    q3, p3 = np.concatenate([q[:-1]] * 3 + [q[-1:]]), np.concatenate([pel[:-1]] * 3 + [pel[-1:]])
    q3, p3 = travel(q3, p3, rig, vel, yaw_rate)
    q3, p3, st = plant_feet(rig, q3, p3, **kw)
    q3, p3 = travel(q3, p3, rig, vel, yaw_rate, -1.0)
    return q3[n:2 * n + 1], p3[n:2 * n + 1], {s: m[n:2 * n + 1] for s, m in st.items()}


def relax_fingers(rig, q, amount=1.0):
    """Captures have no fingers: a loosely curled hand, each finger a little different."""
    for s in "lr":
        for f, c in [("index", 14), ("middle", 20), ("ring", 25), ("pinky", 28), ("thumb", 8)]:
            curl(rig, q, s, f, c * amount)
    return q


def curl(rig, q, s, finger, degrees, only=None):
    """Bends a finger towards the palm. The axis comes from the rest pose, so it works for any roll."""
    h, m1, p1, i1 = (rig.P[rig.i[n + "_" + s]] for n in ("hand", "middle_01", "pinky_01", "index_01"))
    along = m1 - h; along /= np.linalg.norm(along)
    across = i1 - p1; across -= along * across.dot(along); across /= np.linalg.norm(across)
    palm = np.cross(along, across) * (1 if s == "l" else -1)
    for n in ("01", "02", "03"):
        if only and n not in only: continue
        k = rig.i[f"{finger}_{n}_{s}"]
        axis = np.cross(along, palm) if finger != "thumb" else np.cross(across, palm) * 0.4 + np.cross(along, palm)
        axis /= np.linalg.norm(axis)
        loc = R.from_quat(rig.G[k]).inv().apply(axis)
        q[:, k] = (R.from_quat(q[:, k]) * R.from_rotvec(loc * np.radians(degrees))).as_quat()
    return q
