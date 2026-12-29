"""Animation: poses are described by where hands, feet and hips go, limbs are solved, so feet never slide."""
import numpy as np
from anatomy import BONES, NAMES

FPS = 30
SPEED = 1.20            # ground speed of `walk`, metres per second at Person scale 1
PAR = dict(BONES)
X, Y, Z = np.eye(3)
D = np.pi / 180


def rot(axis, deg):
    a = np.asarray(axis, float); a = a / np.linalg.norm(a); t = deg * D
    K = np.array([[0, -a[2], a[1]], [a[2], 0, -a[0]], [-a[1], a[0], 0]])
    return np.eye(3) + np.sin(t) * K + (1 - np.cos(t)) * K @ K


Rx = lambda d: rot(X, d)      # + leans back / lifts toes
Ry = lambda d: rot(Y, d)      # + tips towards the right side
Rz = lambda d: rot(Z, d)      # + turns to the left


def unit(v): v = np.asarray(v, float); return v / np.linalg.norm(v)


def frame(d, h):
    """Orthonormal frame from a direction and a rough hinge axis."""
    d = unit(d); h = np.asarray(h, float); h = unit(h - d * (h @ d)); return np.stack([d, h, np.cross(d, h)], 1)


def quat(R):
    m = R; t = np.trace(m)
    if t > 0: s = np.sqrt(t + 1) * 2; q = [(m[2, 1] - m[1, 2]) / s, (m[0, 2] - m[2, 0]) / s, (m[1, 0] - m[0, 1]) / s, .25 * s]
    else:
        i = int(np.argmax(np.diag(m))); j, k = (i + 1) % 3, (i + 2) % 3; s = np.sqrt(max(1e-12, 1 + m[i, i] - m[j, j] - m[k, k])) * 2
        q = [0, 0, 0, 0]; q[i] = .25 * s; q[3] = (m[k, j] - m[j, k]) / s; q[j] = (m[j, i] + m[i, j]) / s; q[k] = (m[k, i] + m[i, k]) / s
    return unit(q)


class Pose:
    def __init__(s, b):
        s.b, s.J = b, b.J; s.R = {n: np.eye(3) for n in NAMES}; s.hips = b.J['Hips'].astype(float).copy()

    def pos(s, name):
        chain = []; n = name
        while n: chain.append(n); n = PAR[n]
        chain.reverse(); p = s.hips.copy()
        for a, c in zip(chain[:-1], chain[1:]): p = p + s.R[a] @ (s.J[c] - s.J[a])
        return p

    def trunk(s, hips=np.eye(3), spine=np.eye(3), chest=np.eye(3), neck=np.eye(3), head=np.eye(3), shrug=(0, 0), fwd=(0, 0)):
        """Rotations are given in world terms relative to the hips' heading, accumulated upwards."""
        R = s.R; R['Hips'] = hips; R['Spine'] = hips @ spine; R['Chest'] = R['Spine'] @ chest; R['Neck'] = R['Chest'] @ neck; R['Head'] = R['Neck'] @ head
        for i, (S, g) in enumerate((('L', -1), ('R', 1))): R['Clavicle' + S] = R['Chest'] @ Ry(-g * shrug[i]) @ Rz(g * fwd[i])

    @staticmethod
    def two(a, t, l1, l2, pole):
        """Directions of two links from a to t, the joint bending towards pole."""
        d = t - a; L = np.clip(np.linalg.norm(d), abs(l1 - l2) + 1e-3, (l1 + l2) * .9995); u = unit(d)
        c = (l1 * l1 + L * L - l2 * l2) / (2 * l1 * L); p = unit(pole - u * (np.asarray(pole) @ u))
        d1 = u * c + p * np.sqrt(max(0, 1 - c * c)); d2 = (u * L - d1 * l1) / l2
        return d1, unit(d2), np.cross(u, p)

    def leg(s, S, ankle, foot, pole, toe=0.0):
        J = s.J; h, k, a = J['Thigh' + S], J['Shin' + S], J['Foot' + S]
        d1, d2, hg = s.two(s.pos('Thigh' + S), np.asarray(ankle, float), np.linalg.norm(k - h), np.linalg.norm(a - k), np.asarray(pole, float))
        h0 = np.cross(unit(a - h), Y)
        s.R['Thigh' + S] = frame(d1, hg) @ frame(k - h, h0).T; s.R['Shin' + S] = frame(d2, hg) @ frame(a - k, h0).T
        s.R['Foot' + S] = foot; s.R['Toe' + S] = foot @ Rx(toe)

    def arm(s, S, wrist, pole, fingers, palm, curl=(12, 18), thumb=(0, 0), upper=None, fore=None):
        """wrist target, or explicit upper/forearm directions. fingers, palm: world directions of the hand."""
        J = s.J; g = -1 if S == 'L' else 1; u, e, w = J['UpperArm' + S], J['ForeArm' + S], J['Hand' + S]
        if upper is None:
            d1, d2, hg = s.two(s.pos('UpperArm' + S), np.asarray(wrist, float), np.linalg.norm(e - u), np.linalg.norm(w - e), np.asarray(pole, float))
        else:
            d1, d2 = unit(upper), unit(fore); hg = np.cross(d1, d2); hg = -hg if np.linalg.norm(hg) > .08 else np.cross(d1, np.asarray(pole, float))
        # rest hinge: elbow points backwards
        h0 = np.cross(unit(w - u), -Y)
        R1 = frame(d1, hg) @ frame(e - u, h0).T; R2 = frame(d2, hg) @ frame(w - e, h0).T
        fd = s.b.fd * np.array([g, 1, 1.]); hn = s.b.hn * np.array([g, 1, 1.])
        RH = frame(fingers, palm) @ frame(fd, hn).T
        # share the forearm twist so the wrist does not wring
        rel = R2.T @ RH; ax = unit(w - e); q = quat(rel); tw = 2 * np.arctan2(q[:3] @ ax, q[3]); tw = (tw + np.pi) % (2 * np.pi) - np.pi
        s.R['UpperArm' + S] = R1 @ rot(e - u, tw / D * .12); s.R['ForeArm' + S] = R2 @ rot(ax, tw / D * .55); s.R['Hand' + S] = RH
        side = np.cross(fd, hn)      # finger hinge
        F = lambda a: rot(side, a)
        s.R['FingersA' + S] = RH @ F(curl[0]); s.R['FingersB' + S] = RH @ F(curl[0] + curl[1])
        s.R['ThumbA' + S] = RH @ F(thumb[0]) @ rot(fd, -g * thumb[1]); s.R['ThumbB' + S] = s.R['ThumbA' + S] @ F(thumb[0] * .8)

    def out(s):
        q = {}
        for n in NAMES: q[n] = quat(s.R[n] if PAR[n] is None else s.R[PAR[n]].T @ s.R[n])
        return q, s.hips.copy()


def bake(b, name, dur, fn):
    n = int(round(dur * FPS)); T = np.arange(n + 1) / FPS * dur / (n / FPS); qs = {k: [] for k in NAMES}; hp = []
    for i in range(n + 1):
        q, h = fn((i % n) / n if n else 0).out()
        for k in NAMES:
            if qs[k] and q[k] @ qs[k][-1] < 0: q[k] = -q[k]
            qs[k].append(q[k])
        hp.append(h * b.scale)
    Q = {}
    for k in NAMES:
        a = np.array(qs[k])
        if np.abs(a - a[0]).max() < 1e-5: a = a[[0, -1]] if False else a
        Q[k] = a
    return name, T, Q, np.array(hp)


S1 = lambda t, k=1, ph=0.0: np.sin(2 * np.pi * (k * t + ph))
C1 = lambda t, k=1, ph=0.0: np.cos(2 * np.pi * (k * t + ph))


def bump(t, a, b_, soft=.06):
    """1 between a and b_ with smooth shoulders."""
    s = lambda e0, e1, x: (lambda u: u * u * (3 - 2 * u))(np.clip((x - e0) / (e1 - e0), 0, 1))
    return s(a, a + soft, t) * (1 - s(b_ - soft, b_, t))


def all_clips(b, look):
    J = b.J; m = b.sex == 'm'; sari = look == 'sari'
    sc = b.scale
    shx, hipx = float(b.sh[0]), float(b.hip[0])
    outw = .240 if m else .252                # where relaxed hands clear the clothes
    if look == 'student': outw = .238

    def relaxed(p, S, swing=0.0, bend=14.0, out=None):
        """Arm hanging; swing degrees forward."""
        g = -1 if S == 'L' else 1; o = (out or outw) - shx
        C = Rz(0) @ p.R['Chest']; hd = C @ Y; hd = unit([hd[0], hd[1], 0]); rt = np.array([hd[1], -hd[0], 0])
        a = swing * D; e = (swing + bend) * D
        lat = o / .52
        up = -Z * np.cos(a) + hd * np.sin(a) + rt * g * lat * 1.15
        fo = -Z * np.cos(e) + hd * np.sin(e) + rt * g * lat * .55
        f = unit(fo + hd * .10 - Z * .12)
        p.arm(S, None, -hd, f, unit(-rt * g * .93 - hd * .30), (16, 24), (8, 0), up, fo)

    def stand(p, feet=.0, yaw=9):
        for S, g in (('L', -1), ('R', 1)):
            x = hipx * .98 + .004 + feet
            F = Rz(-g * yaw)
            # turn the foot about the ankle and keep the sole flat
            p.leg(S, [g * x, J['FootR'][1] + (.012 if S == 'L' else -.012), J['FootR'][2]], F, unit([g * .16, 1, 0]))

    def idle(t, phone=False, wave=False):
        p = Pose(b); br = S1(t, 2); sh = S1(t)
        p.hips = p.hips + [.014 * sh, .002 * S1(t, 1, .2), -.0085 - .003 * sh * sh]
        look_ = 14 * bump(t, .18, .42, .08) - 11 * bump(t, .60, .82, .08)
        if phone or wave: look_ = 4 * S1(t)
        nod = 2 * S1(t, 2, .3) if phone else 0
        p.trunk(Ry(1.2 * sh) @ Rz(1.2 * S1(t, 1, .1)), Ry(-1.0 * sh) @ Rx(-1.0 + .5 * br), Ry(-.8 * sh) @ Rx(2.0 + .9 * br), Rx(-3) @ Rz(look_ * .4), Rz(look_ * .6) @ Rx(1.5 + nod - 1.5 * bump(t, .18, .42, .08)),
                (.8 * br, .8 * br))
        stand(p)
        relaxed(p, 'L', -1 + 1.2 * S1(t, 1, .15), 15 + 1.5 * br)
        if not phone and not wave: relaxed(p, 'R', 0 + 1.2 * S1(t, 1, .4), 17 + 1.5 * br)
        return p

    def phone(t):
        p = idle(t, phone=True)
        p.R['Head'] = p.R['Head'] @ Ry(5)
        p.R['ClavicleR'] = p.R['Chest'] @ Ry(-5) @ Rz(5)
        H, h = p.pos('Head'), p.R['Head']
        ear = H + h @ (np.array([.076, -.004, 1.594]) - J['Head'])
        # palm towards the ear, fingers up and back
        f = h @ unit([.10, -.34, .92]); n = h @ unit([-.90, .30, .12])
        w = ear - f * .088 * b.hs - n * .048 + h @ np.array([0, .006, -.004])
        p.arm('R', w, unit([.55, .35, -1]), f, n, (22, 40), (24, 18))
        return p

    def wave(t):
        p = idle(t, wave=True)
        s = S1(t, 2); c = S1(t, 2, -.10)
        p.R['Chest'] = p.R['Chest'] @ Ry(-2.5); p.R['Neck'] = p.R['Chest'] @ Rx(-2); p.R['Head'] = p.R['Neck'] @ Ry(3) @ Rx(4)
        p.R['ClavicleR'] = p.R['Chest'] @ Ry(-13); p.R['ClavicleL'] = p.R['Chest'] @ Ry(0)
        relaxed(p, 'L', -1, 15)
        up = unit([.80 + .02 * s, .42, .03 + .03 * s]); a = (13 + 19 * s) * D
        fo = unit([np.sin(a), .20, np.cos(a)])
        a2 = (11 + 25 * c) * D
        p.arm('R', None, -Z, unit([np.sin(a2), .08, np.cos(a2)]), unit([0, 1, -.08]), (3, 5), (-6, 0), up, fo)
        return p

    # ------------------------------------------------------------ walk
    cyc = {'sari': .90, 'salwar': .98, 'student': .98}.get(look, 1.04)
    v = SPEED / sc; stride = v * cyc; ST = .62
    ball = J['ToeR'] - J['FootR']; ball = np.array([0, ball[1], ball[2]])     # the toe joint itself, so the flat toes stay put
    tip = np.array([0, .185 - J['ToeR'][1], -J['ToeR'][2]])
    heel = np.array([0, -.052, -J['FootR'][2]])
    y0 = stride * (.236 if not sari else .232)

    def strike(ph):  # toe-up angle after contact
        return 17 * max(0, 1 - ph / .095) ** 1.5 if not sari else 11 * max(0, 1 - ph / .095) ** 1.5

    def push(ph):    # heel lift before toe-off
        u = np.clip((ph - .36) / (ST - .36), 0, 1); return -(56 if not sari else 48) * u ** 1.9

    def planted(ph):
        base = np.array([0, y0 - stride * ph, J['FootR'][2]])
        if ph < .095: a = strike(ph); return base + heel - Rx(a) @ heel, a
        a = push(ph); return base + ball - Rx(a) @ ball, a

    e = 1e-3
    pA, aA = planted(ST); vA = (pA - planted(ST - e)[0]) / e; dA = (aA - planted(ST - e)[1]) / e
    pB, aB = planted(0); vB = (planted(e)[0] - pB) / e; dB = (planted(e)[1] - aB) / e

    def footpath(ph):
        ph = ph % 1
        if ph <= ST:
            q, a = planted(ph); return q, a, (-a if a < 0 else 0)
        L = 1 - ST; u = (ph - ST) / L; h00 = 2 * u ** 3 - 3 * u ** 2 + 1; h10 = u ** 3 - 2 * u ** 2 + u; h01 = 1 - h00; h11 = u ** 3 - u ** 2
        q = h00 * pA + h10 * L * vA + h01 * pB + h11 * L * vB
        a = h00 * aA + h10 * L * np.clip(dA, -60, 0) * .3 + h01 * aB + h11 * L * dB * .15 + 8 * np.sin(np.pi * u) ** 2 * (u > .3)
        q = q + [0, 0, (.012 if not sari else .008) * np.sin(np.pi * u) ** 2]
        # nothing may drag: toes, ball and heel all clear the ground as soon as the foot has left it
        toe = max(0, -aA * (1 - u * 2.2)); F = Rx(a)
        low = min((q + F @ (ball + Rx(toe) @ tip))[2], (q + F @ (ball - [0, 0, J['ToeR'][2]]))[2], (q + F @ heel)[2])
        q[2] += max(0, .024 * (1 - np.exp(-u / .05)) * min(1, (1 - u) * 6) - low)
        return q, a, toe
    fx = hipx * (.80 if m else .66)
    L1 = np.linalg.norm(b.kn - b.hip); L2 = np.linalg.norm(b.an - b.kn)

    def trunkwalk(p, t, z):
        # t = 0: right heel strikes. Weight goes to the right foot around t = .3
        lat = .020 * np.sin(2 * np.pi * (t - .055)) * (1.0 if m else .9)
        p.hips = np.array([lat, J['Hips'][1] + .008 * C1(t, 2, .02), z + .016 * -C1(t, 2, -.055)])
        yaw = (5.5 if not sari else 4) * C1(t); roll = (2.2 if m else 3.4) * -S1(t, 1, -.02)
        lean = -2.5
        p.trunk(Rz(yaw) @ Ry(roll) @ Rx(lean), Rz(-yaw * .8) @ Ry(-roll * .7), Rz(-yaw * 1.0) @ Ry(-roll * .5) @ Rx(1.0 + .8 * C1(t, 2, .1)), Rz(yaw * .35) @ Rx(-1), Rz(yaw * .45) @ Ry(roll * .2) @ Rx(2.0 - .8 * C1(t, 2, .15)))

    def need():
        """Highest hip height that keeps every stance leg reachable."""
        z = 9
        for i in range(120):
            t = i / 120; p = Pose(b); trunkwalk(p, t, J['Hips'][2])
            for S, g, o in (('R', 1, 0), ('L', -1, .5)):
                q, a, _ = footpath(t + o); q = q + [g * fx, J['FootR'][1], 0]
                h = p.pos('Thigh' + S); dz = h[2] - q[2]; ho = np.hypot(h[0] - q[0], h[1] - q[1])
                mx = np.sqrt(max(1e-4, ((L1 + L2) * .996) ** 2 - ho ** 2)); z = min(z, J['Hips'][2] + mx - dz)
        return z
    zz = need()

    def walk(t):
        p = Pose(b); trunkwalk(p, t, zz)
        for S, g, o in (('R', 1, 0), ('L', -1, .5)):
            q, a, toe = footpath(t + o); q = q + [g * fx, J['FootR'][1], 0]
            p.leg(S, q, Rz(-g * 5) @ Rx(a) if (t + o) % 1 > ST else Rx(a), unit([g * .06, 1, 0]), toe)
        am = {'sari': 13, 'salwar': 19, 'student': 17}.get(look, 21)
        for S, k in (('R', -1), ('L', 1)):
            s = k * C1(t, 1, -.03)
            relaxed(p, S, 1 + am * s, 20 + 11 * max(0, k * C1(t, 1, -.08)) + 3 * s, outw + .006)
        return p

    # ------------------------------------------------------------ seated
    thick = .100 if m else .104

    def seated(H, pelvis, knees, ankles, footR, lean, pole, dy=-.030, turn=np.eye(3), head=0.0, t=0.0, spine2=None, sink=0.0):
        """Hips rest at height H over the person's origin."""
        p = Pose(b); RH = turn @ Rx(pelvis)
        mid = (J['ThighL'] + J['ThighR']) / 2
        contact = np.array([0, dy, H + thick - sink])
        p.hips = contact - RH @ (mid - J['Hips'])
        br = S1(t, 2) * .7
        p.trunk(RH, (spine2 if spine2 is not None else np.eye(3)) @ Rx(-pelvis * .55 + lean * .45), (spine2 if spine2 is not None else np.eye(3)) @ Rx(-pelvis * .45 + lean * .55 + br), Rx(-lean * .45), Rx(-lean * .45 + head - br * .6))
        for S, g in (('L', -1), ('R', 1)):
            p.leg(S, ankles(g), footR(g), pole(g))
        return p

    def lap(p, S, g, fwd, x, drop=0.0):
        """Hand resting on the thigh."""
        a, k = p.pos('Thigh' + S), p.pos('Shin' + S); c = a + (k - a) * fwd; d = unit(k - a)
        up = unit(Z - d * (Z @ d)); th = (.093 if fwd < .7 else .085) + (.006 if look in ('kurta', 'salwar', 'sari') else 0)
        w = c + up * (th + .012) + np.array([g * x, 0, 0]) - d * .03
        p.arm(S, w, unit([g * .9, -.55, -.5]), unit(d + np.array([-g * .22, 0, 0]) - up * .10), unit(-up + np.array([-g * .12, 0, 0])), (14, 20), (6, 0))

    PEG_B = dict(H=.478, y=.185, x=.205)

    def sit_auto(t):
        H = .385; s = S1(t)
        p = seated(H, 25, 0, lambda g: [g * (.115 if not sari else .085), .405 + (.02 if g > 0 else 0), J['FootR'][2]], lambda g: Rz(-g * (7 if not sari else 3)), 19 + .4 * s, lambda g: unit([g * .10, .4, 1]), head=-4, t=t, sink=.030, dy=.010)     # leaning back, clear of the auto's roof
        look_ = 16 * bump(t, .15, .42, .09) - 10 * bump(t, .62, .85, .09)
        p.R['Neck'] = p.R['Neck'] @ Rx(-9) @ Rz(look_ * .4); p.R['Head'] = p.R['Neck'] @ Rz(look_ * .6) @ Rx(2)
        lap(p, 'L', -1, .60, -.004); lap(p, 'R', 1, .66, -.004)
        return p

    def grip(p, S, g, at, curl=(62, 72), wr=8):
        """Closed hand on a bar through `at`, running sideways."""
        f = unit([-g * .10, 1, np.tan(wr * D)]); n = unit(-Z * 1.0 + f * f[2]); n = unit(n + np.array([g * .06, .10, 0]))
        n = unit(n - f * (n @ f))
        w = np.asarray(at, float) - (f * .082 + n * .029) * b.hs
        p.arm(S, w, unit([g * .75, -.35, -.65]), f, n, curl, (30, 30))

    def drive_bike(t):
        H = PEG_B['H']; s = S1(t)
        p = seated(H, 4, 0, lambda g: np.array([g * (PEG_B['x'] - .020), PEG_B['y'] - .085, J['FootR'][2] + .010]), lambda g: Rz(-g * 8) @ Rx(-2), -17 + .4 * s, lambda g: unit([g * .30, 1, .4]), head=3, t=t, dy=0.0)
        for S, g in (('L', -1), ('R', 1)): grip(p, S, g, [g * .302 / sc, .437 / sc, H + .174 / sc] if False else [g * .302, .437, H + .174], wr=6)
        return p

    def drive_auto(t):
        H = .373; s = S1(t)
        p = seated(H, 12, 0, lambda g: np.array([g * .17 + .01, .350 + (.04 if g > 0 else 0) - .06, J['FootR'][2]]), lambda g: Rz(-g * 10), -14 + .4 * s, lambda g: unit([g * .28, .5, 1]), head=0, t=t, dy=0.0, sink=.022)
        for S, g in (('L', -1), ('R', 1)): grip(p, S, g, [g * .334, .434, H + .306], wr=10)
        return p

    # the hatchback's steering wheel, seen from the seat contact point: centre forward and up, rim radius, column 64 degrees back
    CAR = dict(H=.230, y=.315, z=.455, r=.182, rake=64, at=14)

    def drive_car(t):
        H = CAR['H']; s = S1(t)
        # right foot on the accelerator, left one on the rest
        p = seated(H, 22, 0, lambda g: np.array([g * .125, .560 + (.045 if g > 0 else 0), J['FootR'][2] + (.030 if g > 0 else .012)]), lambda g: Rz(-g * 8) @ Rx(26 if g > 0 else 16), 15 + .4 * s, lambda g: unit([g * .22, .45, 1]), head=-3, t=t, dy=.0, sink=.022)
        a = CAR['at'] * D; q = np.array([0, np.cos(CAR['rake'] * D), np.sin(CAR['rake'] * D)])      # up along the wheel's face
        for S, g in (('L', -1), ('R', 1)):
            o = np.array([g * np.cos(a), 0, 0]) + q * np.sin(a); rim = np.array([0, CAR['y'], H + CAR['z']]) + o * CAR['r']
            # palm presses on the rim from outside, knuckles forward: the rim runs through the fist
            along = q * np.cos(a) - np.array([g * np.sin(a), 0, 0]); n = unit(-o + np.array([0, .25, 0]) - along * .25); f = unit(np.cross(along, n) * g); f = f if f[1] > 0 else -f
            n = unit(n - f * (n @ f)); w = rim - (f * .082 + n * .029) * b.hs
            p.arm(S, w, unit([g * .55, -.10, -1]), f, n, (62, 72), (30, 30))
        return p

    def sit_car(t):
        H = CAR['H']; s = S1(t)
        p = seated(H, 26, 0, lambda g: [g * (.105 if not sari else .085), .400 + (.02 if g > 0 else 0), J['FootR'][2]], lambda g: Rz(-g * (7 if not sari else 3)), 18 + .4 * s, lambda g: unit([g * .10, .4, 1]), head=-4, t=t, sink=.030, dy=.010)
        look_ = 10 * bump(t, .12, .36, .09) - 20 * bump(t, .55, .85, .09)     # mostly out of the kerb-side window
        p.R['Neck'] = p.R['Neck'] @ Rx(-8) @ Rz(-look_ * .4); p.R['Head'] = p.R['Neck'] @ Rz(-look_ * .6) @ Rx(2)
        lap(p, 'L', -1, .56, -.004); lap(p, 'R', 1, .62, -.004)
        return p

    def sit_bike(t):
        H = .432; s = S1(t)
        if sari:      # side-saddle, facing left, both feet on the left foot rest
            tn = Rz(82)
            p = seated(H, 6, 0, lambda g: np.array([-.385 - .012 * g, .01 + .060 * g, J['FootR'][2] + .030]), lambda g: Rz(84) @ Rx(-10), -1 + .4 * s, lambda g: unit([-1, .0, 1.2]), dy=0.0, turn=tn, head=0, t=t, spine2=Rz(-13))
            p.hips = p.hips + np.array([-.035, 0, 0])
            for S, g in (('L', -1), ('R', 1)): p.leg(S, np.array([-.42 - .010 * g, .01 + .062 * g, J['FootR'][2] + .030]), Rz(84) @ Rx(-10), unit([-1, .0, 1.2]))
            p.R['Neck'] = p.R['Chest'] @ Rz(-13); p.R['Head'] = p.R['Neck'] @ Rz(-17) @ Rx(-2)
            lap(p, 'L', -1, .55, .0); lap(p, 'R', 1, .55, .0)
            return p
        p = seated(H, 6, 0, lambda g: np.array([g * .195, .075, J['FootR'][2]]), lambda g: Rz(-g * 12), -4 + .5 * s, lambda g: unit([g * .42, 1, .5]), head=2, t=t)
        lap(p, 'L', -1, .62, -.010); lap(p, 'R', 1, .62, -.010)
        return p

    return [bake(b, 'idle', 6.0, idle), bake(b, 'walk', cyc, walk), bake(b, 'wave', 1.5, wave), bake(b, 'phone', 5.0, phone),
            bake(b, 'sit_bike', 4.0, sit_bike), bake(b, 'sit_auto', 6.0, sit_auto), bake(b, 'drive_bike', 4.0, drive_bike), bake(b, 'drive_auto', 4.0, drive_auto),
            bake(b, 'drive_car', 4.0, drive_car), bake(b, 'sit_car', 6.0, sit_car)]


# seat contact point (Blender axes, metres at Person scale 1) of the seated clips; the Person script reads the same numbers from people.json
def seats(b, look):
    s = b.scale
    return {k: [0, 0, h * s] for k, h in dict(sit_bike=.432, sit_auto=.385, drive_bike=.478, drive_auto=.373, drive_car=.230, sit_car=.230).items()}
