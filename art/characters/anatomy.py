"""The bodies: joints, skull, limbs, hands, feet. Everything is an implicit function of rest-pose points."""
import numpy as np
from sdf import *

BONES = [  # name, parent
    ('Hips', None), ('Spine', 'Hips'), ('Chest', 'Spine'), ('Neck', 'Chest'), ('Head', 'Neck')]
for S in 'LR':
    BONES += [('Clavicle' + S, 'Chest'), ('UpperArm' + S, 'Clavicle' + S), ('ForeArm' + S, 'UpperArm' + S),
              ('Hand' + S, 'ForeArm' + S), ('FingersA' + S, 'Hand' + S), ('FingersB' + S, 'FingersA' + S),
              ('ThumbA' + S, 'Hand' + S), ('ThumbB' + S, 'ThumbA' + S),
              ('Thigh' + S, 'Hips'), ('Shin' + S, 'Thigh' + S), ('Foot' + S, 'Shin' + S), ('Toe' + S, 'Foot' + S)]
NAMES = [b[0] for b in BONES]

HEAD_C = V(0, 0.002, 1.602)      # middle of the head, eye line. Chin -0.117, crown +0.118

A45 = np.sqrt(0.5)


class Body:
    """scale: whole-figure scale applied at export (sculpted at 1.72 m)."""

    def __init__(self, sex):
        self.sex = sex
        m = sex == 'm'
        self.scale = 1.0 if m else 0.93
        sh = 0.169 if m else 0.158
        self.sh = V(sh, -0.018, 1.352 if m else 1.354)
        self.ad = V(A45, 0, -A45)
        self.el = self.sh + self.ad * 0.285
        fd = V(0.66, 0.10, -0.74); self.fd = fd / np.linalg.norm(fd)
        self.wr = self.el + self.fd * 0.250
        self.hf = V(0, 1, 0) - self.fd * self.fd[1]; self.hf /= np.linalg.norm(self.hf)
        self.hn = np.cross(self.hf, self.fd)   # palm normal, towards the thigh
        hx = 0.092 if m else 0.095
        self.hip = V(hx, -0.004, 0.895)
        self.kn = V(hx + 0.004, 0.006, 0.480)
        self.an = V(hx + 0.006, -0.022, 0.085)
        self.toe = V(hx + 0.010, 0.105, 0.022)
        hs = 1.0 if m else 0.92
        self.hs = hs
        w, d, f, n = self.wr, self.fd, self.hf, self.hn
        J = {'Hips': V(0, -0.004, 0.955), 'Spine': V(0, -0.004, 1.045), 'Chest': V(0, -0.012, 1.20),
             'Neck': V(0, -0.030, 1.445), 'Head': V(0, -0.014, 1.525)}
        R = {'Clavicle': V(0.028, -0.004, 1.392), 'UpperArm': self.sh, 'ForeArm': self.el, 'Hand': w,
             'FingersA': w + d * 0.090 * hs, 'FingersB': w + d * 0.132 * hs + n * 0.004,
             'ThumbA': w + (d * 0.022 + f * 0.024 + n * 0.008) * hs, 'ThumbB': w + (d * 0.060 + f * 0.048 + n * 0.017) * hs,
             'Thigh': self.hip, 'Shin': self.kn, 'Foot': self.an, 'Toe': self.toe}
        for k, v in R.items():
            J[k + 'R'] = v.copy(); J[k + 'L'] = v * V(-1, 1, 1)
        self.J = J

        if m:
            rows = [(.80, .150, .088, .100, 0), (.86, .164, .094, .116, 0), (.93, .167, .100, .118, 0),
                    (1.00, .157, .106, .098, 0), (1.08, .149, .108, .083, 0), (1.15, .151, .110, .086, 0),
                    (1.24, .156, .114, .100, -.004), (1.32, .149, .106, .110, -.008), (1.38, .117, .082, .102, -.012),
                    (1.425, .084, .060, .080, -.020), (1.46, .066, .054, .062, -.028), (1.50, .056, .054, .056, -.026)]
        else:
            rows = [(.80, .158, .088, .104, 0), (.86, .174, .094, .122, 0), (.93, .172, .098, .122, 0),
                    (1.00, .150, .098, .094, 0), (1.08, .130, .092, .076, 0), (1.15, .132, .094, .080, 0),
                    (1.24, .146, .104, .090, -.004), (1.32, .141, .096, .096, -.010), (1.38, .108, .074, .088, -.014),
                    (1.425, .070, .052, .070, -.022), (1.46, .054, .047, .054, -.028), (1.50, .048, .046, .050, -.026)]
        z0 = 0.80
        self.torso_l = Loft((0, 0, z0), (0, 0, 1.5), (0, 1, 0), [(r[0] - z0,) + r[1:] for r in rows], n=2.35)
        g = 0.92 if m else 0.84
        ua = [(-.03, .050, .050, .050, 0), (.03, .0575, .058, .057, 0), (.10, .050, .054, .050, 0), (.18, .043, .048, .045, 0),
              (.25, .039, .042, .040, 0), (.30, .038, .040, .040, 0)]
        fa = [(-.02, .038, .039, .040, 0), (.05, .042, .044, .040, 0), (.10, .040, .041, .037, 0), (.17, .031, .034, .031, 0),
              (.23, .0245, .0295, .0280, 0), (.27, .0215, .0285, .0275, 0)]
        sc = lambda T, g: [(r[0],) + tuple(x * g for x in r[1:4]) + (r[4],) for r in T]
        self.ua = Loft(self.sh, self.el, (0, 1, 0), sc(ua, g))
        self.fa = Loft(self.el, self.wr, (0, 1, 0), sc(fa, g))
        g = 1.0 if m else 0.97
        th = [(-.06, .070, .074, .084, 0), (.0, .084, .090, .097, 0), (.08, .083, .090, .090, 0), (.18, .076, .083, .080, 0),
              (.30, .063, .069, .064, 0), (.38, .055, .063, .055, 0), (.44, .052, .060, .052, 0)]
        sn = [(-.03, .052, .060, .052, 0), (.04, .050, .052, .056, 0), (.10, .053, .045, .067, 0), (.17, .049, .040, .062, 0),
              (.26, .037, .034, .044, 0), (.34, .030, .031, .035, 0), (.40, .029, .032, .035, 0)]
        self.th = Loft(self.hip, self.kn, (0, 1, 0), sc(th, g))
        self.sn = Loft(self.kn, self.an, (0, 1, 0), sc(sn, g * (1 if m else .94)))

    # --- limbs are described for the right side; fold() mirrors
    @staticmethod
    def fold(p):
        q = p.copy(); q[:, 0] = np.abs(q[:, 0]); return q

    def torso(self, p, grow=0.0, disp=None):
        d = self.torso_l(p, grow, disp=disp)
        q = self.fold(p)
        m = self.sex == 'm'
        r = 0.030 if m else 0.022
        d = smin(d, capsule(q, (0.015, -0.040, 1.452), (self.sh[0] - 0.020, -0.024, 1.372), r + grow * .8, r + .008 + grow * .8), 0.04)
        if not m:
            d = smin(d, ellipsoid(q, (0.064, 0.066, 1.262), (0.052 + grow, 0.050 + grow, 0.055 + grow)), 0.05)
        else:
            d = smin(d, ellipsoid(q, (0.070, 0.066, 1.290), (0.072 + grow, 0.040 + grow, 0.055 + grow)), 0.05)
        return d

    def arm(self, p, grow=0.0):
        q = self.fold(p)
        return smin(self.ua(q, grow), self.fa(q, grow), 0.014)

    def leg(self, p, grow=0.0):
        q = self.fold(p)
        d = smin(self.th(q, grow), self.sn(q, grow), 0.014)
        # knee cap
        return smin(d, ellipsoid(q, self.kn + V(0, .042, .004), (.026 + grow, .018 + grow, .032 + grow)), 0.03)

    def hand(self, p):
        """Palm, four grouped fingers with grooves, thumb."""
        q = (self.fold(p) - self.wr) / self.hs
        t, w, m = q @ self.fd, q @ self.hf, q @ self.hn
        h = np.stack([t, w, m], 1)
        d = smin(ellipsoid(h, (.030, .001, .001), (.050, .033, .0190)), ellipsoid(h, (.066, .001, -.001), (.040, .0405, .0150)), .022)
        d = smin(d, ellipsoid(h, (.036, .020, .010), (.034, .016, .014)), .016)      # thumb pad
        d = smin(d, ellipsoid(h, (.045, -.024, .008), (.036, .013, .012)), .014)     # heel of the palm
        for w0, L, w1, r in ((.0295, .071, .0290, .0091), (.0100, .081, .0098, .0096), (-.0095, .075, -.0088, .0092), (-.0275, .059, -.0255, .0082)):
            f = path(h, [(.078, w0, .000, r * 1.05), (.092 + L * .40, (w0 + w1) / 2, .004, r), (.092 + L * .72, w1, .011, r * .93),
                         (.092 + L * .93, w1, .019, r * .80)], r, .004)
            d = smin(d, f, .007)
        th = path(h, [(.016, .018, .006, .0140), (.044, .040, .013, .0122), (.066, .050, .018, .0110), (.090, .055, .023, .0088)], .01, .006)
        d = smin(d, th, .012)
        return d * self.hs

    def forearm_hand(self, p):
        q = self.fold(p)
        return smin(self.fa(q), self.hand(p), .016)

    def neck(self, p, grow=0.0):
        r = (.0530 if self.sex == 'm' else .0435) + grow
        q = p.copy(); q[:, 1] *= .97
        d = capsule(q, (0, -.034, 1.40), (0, -.012, 1.535), r * 1.06, r)
        s = self.fold(p)   # sternomastoid
        return smin(d, capsule(s, (.016, .014, 1.435), (.044, -.012, 1.55), .007 + grow, .010 + grow), .03)

    # --- head
    def skull(self, p, grow=0.0):
        """Cranium only (hair and helmets are offsets of this)."""
        q = p - HEAD_C
        g = grow
        return ellipsoid(q, (0, -.013, .030), (.0755 + g, .0985 + g, .0885 + g))

    def head(self, p, ears=True, neck=True):
        m = self.sex == 'm'
        q = self.fold(p) - HEAD_C
        d = ellipsoid(q, (0, -.013, .030), (.0755, .0985, .0885))
        d = smin(d, ellipsoid(q, (0, .020, -.020), (.0655, .0640, .0800)), .030)                      # face mass
        jw = (.0415, .016, -.074) if m else (.036, .018, -.073)
        jr = .0185 if m else .0155
        d = smin(d, capsule(q, (.0535 if m else .050, -.006, -.030), jw, .0165, jr), .026)               # ramus
        d = smin(d, capsule(q, jw, (.013 if m else .009, .062, -.0955), jr, .0185 if m else .0165), .026)  # jaw line
        d = smin(d, ellipsoid(q, (0, .064, -.097), (.019 if m else .0155, .0175, .0165)), .018)        # chin
        d = smin(d, ellipsoid(q, (.043, .046, -.024), (.021, .022, .017)), .026)                       # cheek bone
        d = smin(d, ellipsoid(q, (.026, .060, -.056), (.023, .020, .024)), .024)                       # cheek
        d = smin(d, capsule(q, (.012, .0785, .0215), (.044, .0610, .0215), .0085 if m else .0070, .009), .018)  # brow
        # eye socket, ball, lids
        d = smax(d, -ellipsoid(q, (.0315, .0940, .0015), (.0190, .0185, .0125)), .012)
        ball = ellipsoid(q, (.0312, .0645, .0000), (.0165, .0150, .0125))
        d = smin(d, ball, .004)
        lid = smax(ellipsoid(q, (.0312, .0645, .0004), (.0180, .0166, .0138)), -(q[:, 2] - (.0062 - 8. * (q[:, 0] - .0312) ** 2 * 3)), .0015)
        d = smin(d, lid, .004)
        lo = smax(ellipsoid(q, (.0312, .0645, -.0004), (.0176, .0160, .0132)), (q[:, 2] + (.0050 - 8. * (q[:, 0] - .0312) ** 2 * 2)), .0015)
        d = smin(d, lo, .005)
        # nose
        s = 1.0 if m else .88
        n = capsule(q, (0, .0765, .010), (0, .0945 + .004 * (s - .5), -.030), .0060 * s, .0086 * s)
        n = smin(n, ellipsoid(q, (0, .0965 + .004 * (s - .5), -.0355), (.0108 * s, .0105 * s, .0095 * s)), .008)
        n = smin(n, ellipsoid(q, (.0118 * s, .0875, -.0385), (.0078 * s, .0110 * s, .0078 * s)), .006)
        d = smin(d, n, .011)
        d = smax(d, -ellipsoid(q, (.0062 * s, .0930, -.0475), (.0036, .0055, .0034)), .003)            # nostril
        # mouth
        lf = 1.0 if m else 1.18
        up = path(q, [(0, .0862, -.0640), (.0065, .0866, -.0632), (.0170, .0800, -.0662), (.0245, .0715, -.0690)], .0046 * lf, .003)
        lw = path(q, [(0, .0850, -.0745), (.0110, .0826, -.0735), (.0235, .0715, -.0695)], .0055 * lf, .003)
        d = smin(d, ellipsoid(q, (0, .0660, -.0680), (.0270, .0175, .0210)), .014)
        d = smin(smin(d, up, .007), lw, .007)
        d = smax(d, -path(q, [(0, .0935, -.0690), (.0130, .0885, -.0688), (.0215, .0815, -.0690)], .0012), .0035)
        if ears:
            # tilted disc with a bowl and rim
            c = V(.0755, -.010, -.004)
            a = q - c
            ca, sa = np.cos(.42), np.sin(.42)              # flares outward to the back
            u = a[:, 0] * ca + a[:, 1] * sa                # through the ear
            v = -a[:, 0] * sa + a[:, 1] * ca
            w = a[:, 2]
            t2 = v + w * -.18
            e = np.stack([u, t2, w], 1)
            ear = ellipsoid(e, (.004, -.002, .004), (.0065, .0170, .0275))
            ear = smin(ear, ellipsoid(e, (.003, .003, -.022), (.0055, .0095, .0110)), .008)
            ear = smax(ear, -ellipsoid(e, (.0125, .000, .003), (.0068, .0110, .0190)), .004)
            d = smin(d, ear, .007)
        if neck:
            d = smin(d, self.neck(p), .018)
        return d

    def foot(self, p, grow=0.0, L=1.0):
        q = self.fold(p)
        x = self.an[0] + .004
        r = [(0, .024, .030, .030, 0), (.025, .033, .052, .032, 0), (.075, .035, .060, .032, 0), (.120, .038, .046, .032, 0),
             (.175, .046, .029, .031, 0), (.215, .046, .021, .029, 0), (.248, .038, .016, .024, 0), (.262, .028, .012, .020, 0)]
        lf = Loft((x, -.082, .030), (x + .008, .190, .030), (0, 0, 1), r, n=2.3)
        d = lf(q, grow, cap=.012)
        d = smin(d, capsule(q, self.an + V(0, -.004, .06), self.an + V(0, .004, -.02), .034 + grow, .036 + grow), .03)
        return d
