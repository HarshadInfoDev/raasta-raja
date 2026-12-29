"""Skeleton maths for the people clips. Space: metres, Y up, the person faces +Z, their left is +X (glTF).
Rotations are scipy Rotation objects or xyzw arrays. A clip is (quats[T,B,4] local, pelvis[T,3])."""
import json
import struct

import numpy as np
from scipy.spatial.transform import Rotation as R

FPS = 30


def read_glb(path):
    d = open(path, "rb").read()
    n = struct.unpack("<I", d[12:16])[0]
    return json.loads(d[20:20 + n]), d[28 + n:]


def accessor(j, b, i):
    a = j["accessors"][i]
    v = j["bufferViews"][a["bufferView"]]
    kind = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}[a["componentType"]]
    w = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}[a["type"]]
    o = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    size = np.dtype(kind).itemsize * w
    step = v.get("byteStride", size)
    if step == size:
        out = np.frombuffer(b, kind, a["count"] * w, o).reshape(-1, w)
    else:
        out = np.stack([np.frombuffer(b, kind, w, o + k * step) for k in range(a["count"])])
    return out.astype(float) / (np.iinfo(kind).max if a.get("normalized") else 1.0)


class Rig:
    """Rest pose of a skinned GLB. Bone order: parents first."""

    def __init__(self, path):
        j, _ = read_glb(path)
        nodes = j["nodes"]
        parent = {c: i for i, x in enumerate(nodes) for c in x.get("children", [])}
        joints = set(j["skins"][0]["joints"])
        order = []

        def visit(i):
            if i in joints:
                order.append(i)
            for c in nodes[i].get("children", []):
                visit(c)
        for i in range(len(nodes)):
            if i not in parent:
                visit(i)
        self.names = [nodes[i]["name"] for i in order]
        self.i = {n: k for k, n in enumerate(self.names)}
        at = {n: k for k, n in enumerate(order)}
        self.parent = [at.get(parent.get(i, -1), -1) for i in order]
        self.rest_q = np.array([nodes[i].get("rotation", [0, 0, 0, 1]) for i in order], float)
        self.rest_t = np.array([nodes[i].get("translation", [0, 0, 0]) for i in order], float)
        self.G, self.P = self.fk(self.rest_q[None], None)
        self.G, self.P = self.G[0], self.P[0]
        p = self.P
        self.leg = np.linalg.norm(p[self.i["calf_l"]] - p[self.i["thigh_l"]]) + np.linalg.norm(p[self.i["foot_l"]] - p[self.i["calf_l"]])
        self.hip = p[self.i["pelvis"]].copy()
        # points of the sole in the space of the foot and the ball: heel, ball, tip
        self.sole = {}
        for s in "lr":
            f, b = self.i["foot_" + s], self.i["ball_" + s]
            ank, ball = p[f], p[b]
            fwd = ball - ank
            fwd[1] = 0
            fwd /= np.linalg.norm(fwd)
            heel = np.array([ank[0], 0, ank[2]]) - fwd * 0.055
            bl = np.array([ball[0], 0, ball[2]])
            tip = bl + fwd * 0.062
            self.sole[s] = [(f, R.from_quat(self.G[f]).inv().apply(heel - ank)), (f, R.from_quat(self.G[f]).inv().apply(bl - ank)),
                            (b, R.from_quat(self.G[b]).inv().apply(tip - ball))]

    def fk(self, q, pelvis):
        """Local quats [T,B,4] and pelvis positions (model space, root at the origin) to global quats and positions."""
        T = len(q)
        g = np.zeros((T, len(self.names), 4))
        p = np.zeros((T, len(self.names), 3))
        for k, par in enumerate(self.parent):
            if par < 0:
                g[:, k] = q[:, k]
                p[:, k] = self.rest_t[k]
                continue
            pr = R.from_quat(g[:, par])
            g[:, k] = (pr * R.from_quat(q[:, k])).as_quat()
            p[:, k] = p[:, par] + pr.apply(np.broadcast_to(self.rest_t[k], (T, 3)))
            if self.names[k] == "pelvis" and pelvis is not None:
                p[:, k] = pelvis
        return g, p

    def to_local(self, g):
        q = np.zeros_like(g)
        for k, par in enumerate(self.parent):
            q[:, k] = g[:, k] if par < 0 else (R.from_quat(g[:, par]).inv() * R.from_quat(g[:, k])).as_quat()
        return q

    def sole_points(self, g, p, s):
        """[T,3 points,3]"""
        return np.stack([p[:, b] + R.from_quat(g[:, b]).apply(o) for b, o in self.sole[s]], 1)


def between(a, b):
    """Shortest rotations taking directions a to b, [N,3] each."""
    a = a / np.linalg.norm(a, axis=-1, keepdims=True)
    b = b / np.linalg.norm(b, axis=-1, keepdims=True)
    c = np.cross(a, b)
    w = 1.0 + np.sum(a * b, -1, keepdims=True)
    q = np.concatenate([c, w], -1)
    bad = w[..., 0] < 1e-6
    if np.any(bad):
        q[bad] = [1, 0, 0, 0]
    return R.from_quat(q)


def solve_limb(rig, g, p, up, lo, end, goal, goal_rot=None, pole=None, moved=()):
    """Two-bone IK over all frames, in place. Keeps the bend side of the pose, or uses `pole` [T,3] directions."""
    a, b, c = rig.i[up], rig.i[lo], rig.i[end]
    A, B, C = p[:, a].copy(), p[:, b].copy(), p[:, c].copy()
    l1, l2 = np.linalg.norm(B - A, axis=1), np.linalg.norm(C - B, axis=1)
    to = goal - A
    d = np.linalg.norm(to, axis=1)
    dc = np.clip(d, np.abs(l1 - l2) + 0.004, (l1 + l2) * 0.9985)
    u = to / np.maximum(d, 1e-6)[:, None]
    side = (B - A) if pole is None else np.broadcast_to(pole, A.shape)
    side = side - u * np.sum(side * u, 1)[:, None]
    side /= np.maximum(np.linalg.norm(side, axis=1), 1e-6)[:, None]
    cos = (l1 ** 2 + dc ** 2 - l2 ** 2) / (2 * l1 * dc)
    nb = A + (u * cos[:, None] + side * np.sqrt(np.maximum(0, 1 - cos ** 2))[:, None]) * l1[:, None]
    nc = A + u * dc[:, None]
    q1 = between(B - A, nb - A)
    q2 = between(C - B, nc - nb)
    old_end = R.from_quat(g[:, c].copy())
    g[:, a] = (q1 * R.from_quat(g[:, a])).as_quat()
    g[:, b] = (q2 * R.from_quat(g[:, b])).as_quat()
    new_end = old_end if goal_rot is None else goal_rot
    turn = new_end * old_end.inv()
    p[:, b], p[:, c] = nb, nc
    for k in range(len(rig.names)):          # everything below the end joint follows it
        q = k
        while q > c:
            q = rig.parent[q]
        if q == c and k != c:
            p[:, k] = nc + turn.apply(p[:, k] - C)
            g[:, k] = (turn * R.from_quat(g[:, k])).as_quat()
    g[:, c] = new_end.as_quat()
    return np.linalg.norm(goal - nc, axis=1)


def continuous(q):
    """Same rotation, no sign flips along time."""
    q = q.copy()
    for t in range(1, len(q)):
        f = np.sum(q[t] * q[t - 1], -1) < 0
        q[t][f] *= -1
    return q
