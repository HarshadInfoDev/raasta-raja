"""Raasta Raja commuter motorcycle (original 110-125 cc design), built entirely in code.
  python3 textures.py                                   # atlas (system python: Pillow)
  /home/claude/venvs/blender/bin/python art/bike/build.py
Front is +Y, Z up, right is +X, metres, origin on the ground at the wheelbase centre."""
import math, os, random, subprocess, sys
import numpy as np
import bpy, bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from geo import *

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
GLB = os.path.join(ROOT, "game", "assets", "vehicles", "bike.glb")
random.seed(3); rng = np.random.default_rng(3)
bpy.ops.wm.read_factory_settings(use_empty=True)

# ---------------------------------------------------------------- hard points
WB, R = 1.28, 0.30
HF, HR = V(0, WB / 2, R), V(0, -WB / 2, R)
RAKE = math.radians(26.0)
TR = math.tan(RAKE)
AXG = 0.73                                   # steering axis meets the ground here (90 mm trail)
UP = V(0, -math.sin(RAKE), math.cos(RAKE))   # up the steering axis
FW = V(0, math.cos(RAKE), math.sin(RAKE))
def axis_y(z): return AXG - TR * z
def fk(x, z, fwd=0.0): return V(x, HF[1] - TR * (z - R), z) + FW * fwd
PIV = V(0, axis_y(0.80), 0.80)
M_PIV = Matrix.Translation(PIV) @ Matrix.Rotation(RAKE, 4, 'X')

# ---------------------------------------------------------------- atlas
CELLS = dict(plastic=(0, 288, 256, 256), chrome=(256, 288, 256, 256), cast=(512, 288, 256, 256),
             vinyl=(768, 288, 256, 256), rubber=(0, 544, 256, 256), paint=(256, 544, 256, 256),
             satin=(512, 544, 256, 256), disc=(768, 544, 256, 256), plate_r=(0, 800, 256, 128),
             plate_f=(0, 932, 288, 48), speedo=(296, 804, 200, 200), fuel=(500, 804, 200, 200),
             raja=(704, 800, 192, 46), n110=(900, 800, 124, 46), lamp=(704, 852, 168, 168), lens=(880, 936, 88, 88),
             shield=(880, 850, 144, 82), white=(0, 984, 64, 40), mirror=(64, 984, 64, 40), gloss=(128, 984, 64, 40))
CELL_M = 0.30
EXACT = {'disc', 'lamp', 'plate_r', 'plate_f', 'speedo', 'fuel', 'raja', 'n110', 'shield'}

def lin(h):
    c = [int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)

BLACK, FRAME, CHROME, ALU, STEEL = '#1d1e21', '#17181b', '#e4e6e8', '#b4b6b8', '#6c6f73'
ENGINE = '#8f9295'
RUB = '#3a3937'
AMBER = '#ff8a14'
IVORY, MARI = '#F6F0E4', '#F2A71B'

# ---------------------------------------------------------------- materials
def img(name, data):
    im = bpy.data.images.load(os.path.join(HERE, 'export', name))
    if data: im.colorspace_settings.name = 'Non-Color'
    return im
def make_materials():
    alb, orm, nrm = img('bike_albedo.png', 0), img('bike_orm.png', 1), img('bike_normal.png', 1)
    out = {}
    for name in ('Paint', 'Rubber', 'Metal', 'Seat', 'Glass', 'LightFront', 'LightRear', 'Trim'):
        m = bpy.data.materials.new(name); m.use_backface_culling = True
        nt = m.node_tree; b = nt.nodes['Principled BSDF']; L = nt.links
        def tex(im):
            t = nt.nodes.new('ShaderNodeTexImage'); t.image = im; return t
        if name == 'Glass':
            b.inputs['Base Color'].default_value = (0.55, 0.62, 0.70, 1)
            b.inputs['Roughness'].default_value = 0.04; b.inputs['Alpha'].default_value = 0.10
            m.surface_render_method = 'BLENDED'
        else:
            nm = nt.nodes.new('ShaderNodeNormalMap'); nm.inputs['Strength'].default_value = 1.0
            L.new(tex(nrm).outputs[0], nm.inputs['Color']); L.new(nm.outputs[0], b.inputs['Normal'])
            sp = nt.nodes.new('ShaderNodeSeparateColor'); L.new(tex(orm).outputs[0], sp.inputs[0])
            L.new(sp.outputs[1], b.inputs['Roughness']); L.new(sp.outputs[2], b.inputs['Metallic'])
            fac = {'Paint': '#262C86', 'LightFront': '#F4F6FA', 'LightRear': '#D01010'}.get(name)
            t = tex(alb)
            if fac:
                mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'
                mx.inputs[0].default_value = 1
                L.new(t.outputs[0], mx.inputs[6]); mx.inputs[7].default_value = (*lin(fac), 1)
                L.new(mx.outputs[2], b.inputs['Base Color'])
            else:
                L.new(t.outputs[0], b.inputs['Base Color'])
        out[name] = m
    return out
MATS = make_materials()
MI = {n: i for i, n in enumerate(MATS)}

# ---------------------------------------------------------------- part emitter
PARTS = {'Body': [], 'Handlebar': [], 'WheelF': [], 'WheelR': []}
GRP = 'Body'
STAT, IDS = {}, []

def cell_uv(T, cell, mode):
    x, y, w, h = CELLS[cell]
    if mode == 'abs': return T
    A = np.array([p for q in T for p in q], float)
    if mode == 'exact':
        S = A
    else:
        lo, hi = A.min(0), A.max(0)
        size = np.maximum((hi - lo) / CELL_M, 1e-6)
        s = np.minimum(1.0, 0.97 / size)
        S = (A - lo) / CELL_M * s
        S = S + rng.random(2) * np.maximum(0, 0.97 - size * s)
    pad = 0.0 if cell in EXACT else 4.0
    px = np.stack([x + pad + S[:, 0] * (w - 2 * pad), y + pad + S[:, 1] * (h - 2 * pad)], 1) / 1024
    px[:, 1] = 1 - px[:, 1]
    out, k = [], 0
    for q in T:
        out.append([tuple(px[k + i]) for i in range(len(q))]); k += len(q)
    return out

def E(mat, prim, tint='#ffffff', cell=None, sharp=40, mode=None, mir=False, face=None, tag=None, weld=1e-5):
    """Adds a part to the current group. face(i) may return (mat, tint, cell) for single faces."""
    if tag is None or mir:
        fr_ = sys._getframe(1); LN = f'{fr_.f_lineno}:{fr_.f_code.co_name}'
        tag = LN if tag is None else tag
    if mir: E(mat, mirx(prim), tint, cell, sharp, mode, False, face, tag, weld)
    v, F, T = prim[:3]
    if len(prim) > 3: sharp = max(sharp, prim[3])      # few-sided round parts still shade round
    cell = cell or {'Paint': 'paint', 'Rubber': 'rubber', 'Metal': 'chrome', 'Seat': 'vinyl', 'Trim': 'plastic',
                    'LightFront': 'lens', 'LightRear': 'lens', 'Glass': 'gloss'}[mat]
    mode = mode or ('exact' if cell in EXACT else 'fit')
    uv = cell_uv(T, cell, mode)
    fm = [(mat, tint, None)] * len(F)
    if face:
        for i in range(len(F)):
            r = face(i)
            if r:
                fm[i] = r
                if r[2]:
                    x, y, w, h = CELLS[r[2]]
                    uv[i] = [((x + w * .3 + k % 2 * 4) / 1024, 1 - (y + h * .3 + k // 2 * 4) / 1024) for k in range(len(F[i]))]
    bm = bmesh.new(); ul = bm.loops.layers.uv.new('UVMap'); cl = bm.loops.layers.float_color.new('Color')
    bv = [bm.verts.new(p) for p in v]
    for f, t, (mm, tt, _) in zip(F, uv, fm):
        if len(set(f)) < 3: continue
        try: bf = bm.faces.new([bv[i] for i in f])
        except ValueError: continue
        bf.material_index = MI[mm]; bf.smooth = True
        c = (*lin(tt), 0 if cell in ('speedo', 'fuel') else 1)
        for l, q in zip(bf.loops, t): l[ul].uv = q; l[cl] = c
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=weld)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=weld)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces, quad_method='SHORT_EDGE', ngon_method='BEAUTY')
    bmesh.ops.delete(bm, geom=[x for x in bm.verts if not x.link_faces], context='VERTS')
    me = bpy.data.meshes.new('part')
    for m in MATS.values(): me.materials.append(m)
    bm.to_mesh(me); bm.free()
    me.set_sharp_from_angle(angle=math.radians(sharp))
    if tag not in IDS: IDS.append(tag)
    at = me.attributes.new('pid', 'INT', 'FACE'); at.data.foreach_set('value', [IDS.index(tag)] * len(me.polygons))
    PARTS[GRP].append(me)

side = lambda a, b, x: V(x, a, b)          # side-view outline (y, z) extruded along x

# ================================================================ WHEELS
def wheel(grp, c, w):
    global GRP; GRP = grp
    k = w / 0.040
    # tyre: tread zone and sidewalls, UV mapped onto the tread / sidewall strips
    tread = [(-.0395, .2740), (-.0355, .2870), (-.0205, .2965), (0, .3000), (.0205, .2965), (.0355, .2870), (.0395, .2740)]
    wall = [(.0395, .2740), (.0398, .2580), (.0335, .2410), (.0240, .2290)]
    n = 38
    def ring(prof, v0, v1, reps, flip):
        P = [[V(c[0] + a * k, c[1] + r * math.cos(i / n * math.tau), c[2] + r * math.sin(i / n * math.tau)) for i in range(n)] for a, r in prof]
        d = np.concatenate([[0], np.cumsum([math.dist(prof[i], prof[i + 1]) for i in range(len(prof) - 1)])]); d /= d[-1]
        vv = [1 - (v0 + (v1 - v0) * q) / 1024 for q in d]
        verts = np.array(P).reshape(-1, 3); F, T = [], []
        for i in range(len(prof) - 1):
            for j in range(n):
                j2 = (j + 1) % n
                F.append((i * n + j, (i + 1) * n + j, (i + 1) * n + j2, i * n + j2))
                u0, u1 = j / n * reps, (j + 1) / n * reps
                if flip: u0, u1 = -u0, -u1
                T.append(((u0, vv[i]), (u0, vv[i + 1]), (u1, vv[i + 1]), (u1, vv[i])))
        return verts, F, T
    a, b, d = ring(tread, 4, 188, 3, False), ring(wall, 194, 284, 1, True), ring([(-x, r) for x, r in wall], 194, 284, 1, False)
    vs, F, T = list(a[0]), list(a[1]), list(a[2])
    for q in (b, d):
        o = len(vs); vs += list(q[0]); F += [tuple(i + o for i in f) for f in q[1]]; T += q[2]
    E('Rubber', (np.array(vs), F, T), RUB, mode='abs', sharp=60, tag='tyre', weld=2e-5)
    # alloy rim: satin black with a machined lip
    rk = k * 0.92
    rim = [(-.0300, .2385), (-.0300, .2265), (-.0140, .2040), (.0140, .2040), (.0300, .2265), (.0300, .2385)]
    nr = 38
    lips = {0, 4}
    E('Trim', grid([[c + V(x * rk, r * math.cos(i / nr * math.tau), r * math.sin(i / nr * math.tau)) for i in range(nr)] for x, r in rim], cv=True), BLACK, 'satin', 32, tag='rim',
      face=lambda i: ('Metal', '#d2d4d6', 'chrome') if (i // nr) in lips else None)
    # five split spokes
    for s in range(5):
        for q in (-1, 1):
            sec = []
            for t, aa, tw, th in ((.040, 9, .0125, .034), (.115, 11, .0092, .024), (.210, 17.5, .0125, .026)):
                ang = math.radians(s * 72 + 90 + q * aa + t * 40)
                rad = V(0, math.cos(ang), math.sin(ang)); tan = V(0, -math.sin(ang), math.cos(ang))
                sec.append([c + rad * t + tan * tw * y + V(1, 0, 0) * th / 2 * x for x, y in
                            ((1, -.5), (1, .5), (0, 1), (-1, .5), (-1, -.5), (0, -1))])
            E('Trim', loft(sec, cap=False), BLACK, 'satin', 35, tag='spokes')

def wheels():
    global GRP
    wheel('WheelF', HF, 0.0385); wheel('WheelR', HR, 0.0430)
    GRP = 'WheelF'
    E('Trim', lathe([(-.046, .020), (-.046, .027), (-.040, .040), (-.030, .046), (.030, .046), (.044, .050), (.050, .046), (.050, .020)], HF, n=16), BLACK, 'satin', 35)
    # front brake disc on the right: ring + carrier
    x0 = .0535
    n = 26
    ro, ri = .118, .078
    ring = [[HF + V(x0 + dx, r * math.cos(i / n * math.tau), r * math.sin(i / n * math.tau)) for i in range(n)] for dx, r in ((0, ri), (0, ro), (.004, ro), (.004, ri))]
    v, F, T = grid(ring, cu=True, cv=True)
    T = [tuple((.5 + (v[i][1] - HF[1]) / ro * .485, .5 + (v[i][2] - HF[2]) / ro * .485) for i in f) for f in F]
    E('Metal', (v, F, T), '#c9cbcd', 'disc', 30)
    for i in range(5):
        a = i / 5 * math.tau
        d = V(0, math.cos(a), math.sin(a)); t = V(0, -math.sin(a), math.cos(a))
        E('Trim', loft([[HF + V(x0 + ex, 0, 0) + d * r + t * w for ex, w in ((0, -b), (.0035, -b), (.0035, b), (0, b))] for r, b in ((.040, .016), (.085, .008))]), '#2a2b2e', 'satin')
        E('Metal', bolt(HF + V(x0 + .003, 0, 0) + d * .046, (1, 0, 0), .0055, .005), STEEL, 'cast')
    GRP = 'WheelR'
    E('Trim', lathe([(-.050, .022), (-.050, .055), (-.044, .062), (-.034, .062), (-.028, .052), (.022, .052), (.026, .077), (.044, .077), (.046, .072), (.046, .02)], HR, n=18), BLACK, 'satin', 35)

# ================================================================ BODYWORK
TANK = None
def tank():
    global TANK
    # half sections, front to rear: (y, [(x, z) x 9 from the top centre to the bottom centre])
    st = [
        (.262, [(0, .868), (.018, .868), (.030, .864), (.040, .842), (.042, .815), (.040, .785), (.034, .752), (.020, .745), (0, .745)]),
        (.276, [(0, .884), (.048, .884), (.086, .876), (.118, .842), (.124, .805), (.116, .768), (.090, .728), (.050, .722), (0, .722)]),
        (.238, [(0, .918), (.062, .918), (.112, .908), (.152, .862), (.156, .810), (.140, .756), (.104, .714), (.060, .706), (0, .706)]),
        (.150, [(0, .940), (.066, .940), (.122, .928), (.170, .872), (.166, .816), (.134, .752), (.100, .708), (.060, .700), (0, .700)]),
        (.050, [(0, .942), (.064, .942), (.116, .929), (.166, .868), (.148, .806), (.104, .752), (.092, .708), (.060, .700), (0, .700)]),
        (-.050, [(0, .910), (.056, .910), (.100, .898), (.142, .842), (.116, .782), (.092, .744), (.086, .708), (.060, .700), (0, .700)]),
        (-.130, [(0, .856), (.046, .856), (.080, .846), (.108, .806), (.098, .766), (.086, .738), (.082, .708), (.060, .700), (0, .700)]),
        (-.180, [(0, .800), (.034, .800), (.060, .794), (.080, .772), (.080, .752), (.076, .732), (.070, .712), (.050, .704), (0, .704)]),
        (-.186, [(0, .770), (.015, .770), (.030, .768), (.040, .760), (.040, .752), (.038, .742), (.034, .732), (.020, .728), (0, .728)])]
    skew = [.55, .55, .35, .1, 0, 0, 0, 0, 0]
    TANK = Surf([[V(x, y + (.80 - z) * .49 * k, z) for x, z in s] for (y, s), k in zip(st, skew)])
    us = np.concatenate([[0, .02, .055], np.linspace(.10, .91, 14), [.955, 1]])
    # rows follow the graphic: two marigold / ivory bands that taper towards the rear
    base = [0, .12, .22, .30, .355, .40, .418, .49, .515, .57, .65, .74, .84, 1]
    P = []
    for u in us:
        k = min(max((u - .10) / .80, 0), 1)
        s = .045 * math.sin(k * math.pi) - .02
        pin = math.exp(-((k - .45) / .55) ** 4)
        v = [b + (s if .3 < b < .6 else s * .5 if .19 < b < .75 else 0) for b in base]
        a, bb = v[5], v[8]
        v[6] = a + .018 * pin + .001; v[7] = bb - .025 * pin - .001
        P.append([TANK.p(u, q) for q in v])
    P = np.array(P); full = np.concatenate([P, (P * V(-1, 1, 1))[:, -2:0:-1]], 1)
    nv = full.shape[1]
    def paint(i):
        a, b = divmod(i, nv); b = min(b, nv - 1 - b)
        if not 3 <= a <= 15: return None
        if b == 5: return ('Trim', IVORY, 'gloss')
        if b == 7: return ('Trim', MARI, 'gloss')
    E('Paint', grid(full, cv=True, cap0=True, cap1=True), '#ffffff', sharp=50, face=paint)
    # filler cap on a black recess ring, with key flap
    u = .40; p, nn = TANK.p(u, 0), TANK.n(u, 0.0)
    nn = nn if nn[2] > 0 else -nn
    E('Trim', lathe([(-.010, .040), (.0015, .040), (.0035, .037), (.0035, .030)], p, nn, 24), BLACK)
    E('Metal', lathe([(0, .031), (.010, .031), (.013, .028), (.0145, .012), (.0145, 0)], p, nn, 24), CHROME)
    M = Matrix.Translation(p + nn * .0155) @ Vector((0, 0, 1)).rotation_difference(Vector(nn)).to_matrix().to_4x4()
    E('Metal', mov(panel(rrect(.014, .034, .006), [(0, -.003), (0, .001), (.0015, .0025)], lambda a, b, h: V(a, b, h)), M), STEEL)
    # raised badge that follows the tank side
    def badge(sgn):
        nu, nv_ = 6, 3
        uu = np.linspace(.265, .50, nu); vv = np.linspace(.565, .635, nv_)
        top, bot = [], []
        for a in uu:
            r1, r2 = [], []
            for b in vv:
                q, m = TANK.p(a, b), TANK.n(a, b)
                if m[0] < 0: m = -m
                r1.append((q + m * .0030) * V(sgn, 1, 1)); r2.append((q - m * .003) * V(sgn, 1, 1))
            top.append(r1); bot.append(r2)
        v1, F1, _ = grid(top)
        U = lambda i, j: ((i / (nu - 1)) if sgn < 0 else 1 - i / (nu - 1), j / (nv_ - 1))
        T1 = [tuple(U(k // nv_, k % nv_) for k in f) for f in F1]
        o = len(v1); vs = np.concatenate([v1, np.array(bot).reshape(-1, 3)])
        rim = [i * nv_ for i in range(nu)] + [(nu - 1) * nv_ + j for j in range(1, nv_)] + [i * nv_ + nv_ - 1 for i in range(nu - 2, -1, -1)] + [j for j in range(nv_ - 2, 0, -1)]
        for a, b in zip(rim, rim[1:] + rim[:1]):
            F1.append((a, b, b + o, a + o)); T1.append(((.02, .03),) * 4)
        E('Metal', (vs, F1, T1), '#ffffff', 'raja', 45, tag='tank')
    badge(1); badge(-1)

def seat():
    st = [  # y, half width, top z, bottom z
        (-.060, .040, .842, .770), (-.064, .066, .850, .735), (-.110, .088, .832, .716), (-.200, .124, .800, .712), (-.310, .146, .796, .714),
        (-.410, .150, .806, .722), (-.470, .146, .826, .730), (-.580, .138, .836, .742), (-.700, .120, .842, .756),
        (-.790, .096, .846, .772), (-.812, .062, .838, .784), (-.812, .030, .826, .796)]
    net = []
    for y, w, t, b in st:
        h = t - b
        net.append([V(0, y, t), V(w * .55, y, t), V(w * .93, y, t - .002), V(w * 1.03, y, t - h * .22), V(w * 1.02, y, t - h * .50),
                    V(w * 1.0, y, b + h * .16), V(w * .93, y, b), V(w * .5, y, b), V(0, y, b)])
    S = Surf(net)
    us = np.concatenate([[0, .03, .07], np.linspace(.12, .90, 13), [.95, 1]])
    vs = [0, .16, .28, .37, .45, .55, .65, .76, 1]
    P = np.array([[S.p(u, v) for v in vs] for u in us]); full = np.concatenate([P, (P * V(-1, 1, 1))[:, -2:0:-1]], 1)
    prim = grid(full, cv=True, cap0=True, cap1=True)
    v, F, T = prim; nv = full.shape[1]
    y0, y1 = full[:, :, 1].max(), full[:, :, 1].min()
    T = [tuple((.5 + v[i][0] / .33, .02 + .96 * (y0 - v[i][1]) / (y0 - y1)) for i in f) for f in F]
    E('Seat', (v, F, T), '#2b2a2c', mode='exact', sharp=60)
    for m in (1, -1):                                        # piping seams
        for vq, r in ((.335, .0036),):
            pts = [S.p(u, vq) * V(m, 1, 1) for u in np.linspace(.05, .97, 14)]
            E('Seat', tube(pts, r, 4), '#c9c3b6', sharp=100)
    # passenger strap
    pts = [S.p(.53, v) + V(0, 0, .0035) for v in np.linspace(0, .56, 6)]
    pts = [p * V(-1, 1, 1) for p in pts[:0:-1]] + pts
    sec = [[p + V(0, dy, 0) + (p - V(0, p[1], .76)) / np.linalg.norm(p - V(0, p[1], .76)) * dz for dy, dz in ((-.013, -.004), (-.011, .0015), (.011, .0015), (.013, -.004))] for p in pts]
    E('Seat', loft(sec), '#1c1b1d', 'rubber', 60)

def side_panels():
    o = bspline_closed([(-.080, .715), (-.18, .716), (-.30, .712), (-.425, .716), (-.445, .690), (-.400, .640), (-.330, .575), (-.255, .505), (-.200, .478), (-.150, .492), (-.120, .560), (-.085, .640)], 2)
    crown = lambda a, b, h: V(.112 + h - .30 * (a + .27) ** 2 - .35 * max(0, .62 - b) ** 1.6, a, b)
    E('Paint', panel(o, [(0, -.016), (0, .004), (.005, .010), (.022, .0130)], crown), mir=True, sharp=50)
    # recessed black louvre insert
    q = bspline_closed([(-.165, .600), (-.225, .600), (-.270, .570), (-.245, .535), (-.205, .515), (-.170, .530)], 2)
    E('Trim', panel(q, [(0, -.004), (0, .0142), (.003, .0165), (.007, .0150)], crown), BLACK, mir=True)
    for i in range(3):
        z = .543 + i * .018
        E('Trim', panel(rrect(.050 + .008 * i, .006, .0028, 1, -.206 - .003 * i, z), [(0, .010), (0, .0190)], crown), '#33353a', mir=True)
    # "110" badge
    for s in (1, -1):
        v, F, T = panel(rrect(.092, .030, .005, 2, -.255, .656), [(0, .006), (0, .0165), (.001, .0175)], lambda a, b, h: crown(a, b, h) * V(s, 1, 1))
        T = [tuple(((.5 + (v[i][1] + .255) / .092 * s * .98), .5 - (v[i][2] - .656) / .030 * .98) for i in f) for f in F]
        E('Trim', (v, F, T), '#ffffff', 'n110', tag='side_panels')
    # air box / battery box that fills the frame triangle
    E('Trim', box((0, -.265, .585), (.196, .27, .23), .010, r=.03), '#141518')

def tail():
    st = [(-.385, .098, .735, .690), (-.390, .128, .745, .672), (-.50, .138, .762, .668), (-.62, .134, .780, .680), (-.74, .116, .796, .700),
          (-.820, .090, .806, .722), (-.846, .070, .804, .734), (-.850, .040, .792, .750)]
    net = [[V(0, y, t), V(w * .6, y, t), V(w * .96, y, t - .002), V(w * 1.04, y, t - (t - b) * .35), V(w, y, t - (t - b) * .72), V(w * .84, y, b), V(w * .4, y, b), V(0, y, b)] for y, w, t, b in st]
    S = Surf(net)
    us = np.concatenate([[0, .04], np.linspace(.12, .88, 7), [.95, 1]]); vs = [0, .30, .42, .50, .56, .66, .78, 1]
    P = np.array([[S.p(u, v) for v in vs] for u in us]); full = np.concatenate([P, (P * V(-1, 1, 1))[:, -2:0:-1]], 1)
    nv = full.shape[1]
    E('Paint', grid(full, cv=True, cap0=True, cap1=True), sharp=45,
      face=lambda i: ('Trim', MARI, 'gloss') if min(i % nv, nv - 1 - i % nv) == 3 and 2 <= i // nv <= 7 else None)
    # lamp: black bezel and a wrapped red lens
    o = bspline_closed([(-.066, .790), (0, .793), (.066, .790), (.072, .765), (.050, .730), (0, .726), (-.050, .730), (-.072, .765)], 2)
    f = lambda a, b, h: V(a, -.812 - h - (.765 - b) * -.25 + abs(a) ** 2 * 5.0, b)
    E('Trim', panel(o, [(0, 0), (0, .046), (.003, .049), (.008, .047)], f), BLACK)
    E('LightRear', panel(inset(o, .008), [(0, .040), (0, .054), (.004, .060), (.014, .064)], f), sharp=60)
    # grab rail, alloy, with stays to the frame
    p = [(.128, -.440, .752), (.156, -.500, .772), (.162, -.600, .800), (.152, -.720, .826), (.118, -.822, .842), (.060, -.866, .848)]
    path = crom([V(*q) for q in p] + [V(-q[0], q[1], q[2]) for q in reversed(p)], 4)
    E('Metal', tube(path, .0105, 8), ALU, 'cast')
    E('Trim', tube([V(.150, -.655, .813), V(.128, -.655, .775), V(.10, -.655, .735)], .0075, 6), FRAME, 'satin', mir=True)
    E('Trim', tube([V(.128, -.440, .752), V(.105, -.43, .720)], .011, 8), FRAME, 'satin', mir=True)
    # rear indicators
    indicator(V(.072, -.795, .722), V(.158, -.802, .722), -1)

def indicator(a, b, d):
    E('Trim', tube([a, (a + b) / 2, b], [.0085, .0065, .008], 8), BLACK, mir=True)
    ax = V(0, d, 0)
    E('Trim', mov(lathe([(-.022, .006), (-.016, .0155), (.008, .0225)], (0, 0, 0), ax, 10), Matrix.Translation(b + V(.012, 0, 0)) @ Matrix.Diagonal((1.25, 1, .9, 1))), BLACK, mir=True)
    E('Trim', mov(lathe([(.0060, .0200), (.0155, .0182), (.0200, .006)], (0, 0, 0), ax, 10), Matrix.Translation(b + V(.012, 0, 0)) @ Matrix.Diagonal((1.25, 1, .9, 1))), AMBER, 'gloss', mir=True)

def guard(path, half, drop, thick, mat, tint, taper=None, sharp=45):
    """Mudguard: curved gutter section with real thickness, swept in the side plane."""
    P = np.array(path, float); T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1)[:, None]
    g = []
    for i, (p, t) in enumerate(zip(P, T)):
        nn = V(0, t[2], -t[1])
        if taper is not None: w, dr = half * taper[i], drop * (0.35 + 0.65 * taper[i])
        else: w, dr = half, drop
        out = [(-1, -1), (-.96, -.36), (-.60, 0), (0, .10), (.60, 0), (.96, -.36), (1, -1)]
        s = [p + V(x * w, 0, 0) + nn * (y * dr) for x, y in out]
        s += [p + V(x * (w - thick), 0, 0) + nn * (y * dr - (thick if abs(x) < .99 else 0)) for x, y in reversed(out) if abs(x) not in (0, .96)]
        g.append(s)
    E(mat, loft(g), tint, sharp=sharp, tag='mudguards')

def rear_guard():
    p = crom([V(0, -.365, .520), V(0, -.415, .625), V(0, -.52, .690), V(0, -.66, .705), V(0, -.80, .682), V(0, -.925, .614), V(0, -1.010, .510), V(0, -1.058, .405)], 2)
    guard(p, .067, .032, .003, 'Trim', BLACK)
    # plate bracket, plate, reflector and plate lamp
    t = V(0, -.075, -.110); t /= np.linalg.norm(t); nn = V(0, t[2], -t[1])
    c = V(0, -.972, .580)
    fr = lambda a, b, h: c + V(a, 0, 0) + (-t) * b + nn * h
    E('Trim', panel(rrect(.212, .112, .008, 2), [(0, .020), (0, .0245), (.0015, .0255)], fr), BLACK)
    E('Trim', panel(rrect(.05, .07, .008, 1), [(0, -.034), (0, .021)], fr), BLACK)
    v, F, _ = panel(rrect(.200, .100, .006, 2), [(0, .0245), (0, .0270), (.0006, .0276)], fr)
    loc = lambda q: ((q - c)[0], (q - c).dot(-t))
    T = [tuple((.5 + loc(v[i])[0] / .200, .5 - loc(v[i])[1] / .100) for i in f) for f in F]
    E('Trim', (v, F, T), '#ffffff', 'plate_r')
    for x in (-.04, .04): E('Metal', bolt(fr(x, .043, .027), nn, .0045, .003), CHROME)
    E('Trim', panel(rrect(.05, .022, .006, 2, 0, .068), [(0, -.034), (0, .038), (.004, .043)], fr), BLACK)
    E('LightRear', panel(rrect(.064, .026, .010, 2, 0, -.076), [(0, -.024), (0, .012), (.003, .015)], fr), '#ff9a9a')

def front_guard():
    global GRP; GRP = 'Handlebar'
    a = np.radians(np.linspace(30, 178, 15)); rr = .3285
    p = [HF + V(0, rr * math.cos(t), rr * math.sin(t)) for t in a]
    tp = [min(1, .52 + .48 * math.sin(min(1, i / 4) * math.pi / 2)) * min(1, .60 + .40 * math.sin(min(1, (14 - i) / 4) * math.pi / 2)) for i in range(15)]
    guard(p, .0555, .030, .003, 'Paint', '#ffffff', tp)
    # wire stays, front and rear, plus the fork brace
    for ang in (52, 160):
        t = math.radians(ang); q = HF + V(.0545, rr * math.cos(t) * .945, rr * math.sin(t) * .945)
        E('Metal', tube([q, (q + HF + V(.086, 0, .0)) / 2 + V(.012, 0, 0), HF + V(.079, 0, .045)], .0038, 5), STEEL, mir=True)
        E('Metal', bolt(q + V(-.004, 0, 0), (1, 0, 0), .006, .006), CHROME, mir=True)
    for z in (.560,):
        E('Trim', loft([[fk(x, z) + FW * dy + UP * dz for dy, dz in ((-.012, -.022), (.012, -.022), (.012, .022), (-.012, .022))] for x in (.050, .080)]), BLACK, 'satin', mir=True)

# ================================================================ FRONT END
HL = None
def fork():
    global GRP; GRP = 'Handlebar'
    X = .092
    L = lambda z0, z1: (z1 - z0) / math.cos(RAKE)
    # slider, seal collar, axle lug
    E('Metal', lathe([(0, .015), (.004, .0220), (.225, .0225), (.228, .0255), (.247, .0255)], fk(X, .283), UP, 14), ALU, 'cast', mir=True)
    # rubber gaiter
    z0, z1, nb = .500, .735, 7
    ln = L(z0, z1); pr = [(0, .022)]
    for i in range(nb):
        pr += [(ln * (i + .28) / nb, .0325 - .004 * i / nb), (ln * (i + .72) / nb, .0325 - .004 * i / nb), (ln * (i + 1) / nb, .0235 - .002 * i / nb)]
    E('Rubber', lathe(pr, fk(X, z0), UP, 9), '#2c2b2b', sharp=75, mir=True)
    # stanchion and cap
    E('Metal', lathe([(0, .0165), (L(.73, .902), .0165), (L(.73, .905), .015), (L(.73, .912), .015), (L(.73, .914), .010)], fk(X, .73), UP, 12), CHROME, mir=True)
    # yokes
    for z, h, m in ((.752, .034, 'low'), (.888, .022, 'top')):
        o = bspline_closed([(-.128, .044), (-.092, .076), (-.05, .060), (0, .046), (.05, .060), (.092, .076), (.128, .044), (.100, .020), (.045, -.022), (0, -.034), (-.045, -.022), (-.100, .020)], 2)
        base = V(0, axis_y(z), z)
        E('Trim' if m == 'low' else 'Metal', panel(o, [(.003, -h / 2), (0, -h / 2 + .003), (0, h / 2 - .003), (.003, h / 2)], lambda a, b, q: base + V(a, 0, 0) + FW * b + UP * q), BLACK if m == 'low' else ALU, 'satin' if m == 'low' else 'cast')
    E('Metal', lathe([(0, .017), (.008, .017), (.012, .012)], V(0, axis_y(.899), .899), UP, 6), CHROME)
    # axle
    E('Metal', lathe([(-.120, .007), (-.116, .0105), (-.106, .0105), (-.106, .008), (.106, .008), (.106, .0105), (.116, .0105), (.120, .007)], HF, n=8), STEEL)
    # calliper behind the right leg, over the disc
    cc = HF + V(.0565, -.088, .052)
    rot = Matrix.Rotation(math.radians(58), 4, 'X')
    E('Metal', box(cc + V(.006, 0, 0), (.046, .088, .050), .006, rot, .014, 3), '#8f9296', 'cast')
    E('Metal', box(cc + V(.034, 0, 0), (.012, .052, .034), .003, rot, .012, 3), STEEL, 'cast')
    E('Trim', loft([[p + V(dx, 0, 0) + UP * w for dx, w in ((-.004, -.016), (.004, -.016), (.004, .016), (-.004, .016))] for p in (cc + V(.0335, .01, 0), fk(.083, .370))]), BLACK, 'satin')
    # drum-side detail on the left: speedo drive and cable
    E('Metal', lathe([(-.062, .026), (-.050, .030), (-.044, .030)], HF, n=14), ALU, 'cast')
    E('Trim', tube(crom([HF + V(-.056, .0, .026), V(-.066, .60, .42), V(-.066, .53, .60), V(-.055, .43, .75), V(-.05, .375, .90)], 4), .0032, 5), '#101012')
    E('Trim', tube(crom([cc + V(.016, -.02, .045), V(.074, .495, .47), V(.066, .47, .60), V(.10, .47, .74), V(.160, .36, .87), V(.205, .275, .955)], 4), .0036, 5), '#101012')

def headlamp():
    global GRP, HL; GRP = 'Handlebar'
    # cowl: half sections rear to front, leaning with the fork
    st = [(.407, .046, .866, .778), (.405, .070, .882, .760), (.440, .114, .900, .738), (.490, .120, .896, .732), (.522, .112, .886, .732), (.530, .108, .882, .736)]
    def sec(y, w, t, b, k=1.0):
        h = t - b; m = lambda x, z: V(x, y - (z - .80) * .16, z)
        return [m(0, t), m(w * .55, t), m(w * .92, t - h * .06), m(w * 1.04, t - h * .28), m(w * .98, t - h * .55), m(w * .80, b + h * .14), m(w * .48, b), m(0, b)]
    S = Surf([sec(*s) for s in st])
    us, vs = [0, .06, .16, .30, .46, .62, .78, .90, 1], [0, .16, .30, .42, .54, .66, .80, 1]
    P = np.array([[S.p(u, v) for v in vs] for u in us])
    rim = P[-1]; c = rim.mean(0) * V(0, 1, 1)
    r2 = c + (rim - c) * V(.94, 1, .93) + V(0, .003, 0); r3 = c + (rim - c) * V(.90, 1, .89) + V(0, -.012, 0)
    P = np.concatenate([P, r2[None], r3[None]]); full = np.concatenate([P, (P * V(-1, 1, 1))[:, -2:0:-1]], 1)
    nv = full.shape[1]
    E('Paint', grid(full, cv=True, cap0=True, cap1=True), sharp=45, face=lambda i: ('Trim', BLACK, 'plastic') if i // nv >= 8 else None)
    # lens and inner chrome bowl edge
    vs2 = np.linspace(0, 1, 8)
    half = np.array([S.p(1, v) for v in vs2]); lp = np.concatenate([half, (half * V(-1, 1, 1))[-2:0:-1]])
    g = []
    for k, dy in ((.90, -.010), (.895, .002), (.84, .0085), (.55, .0170), (.10, .0210)):
        g.append(c + (lp - c) * V(k, 1, k) + V(0, dy, 0))
    v, F, T = grid(g, cv=True, cap0=True, cap1=True)
    sx, sz = np.ptp(v[:, 0]), np.ptp(v[:, 2]); zm = (v[:, 2].max() + v[:, 2].min()) / 2
    T = [tuple((.5 - v[i][0] / sx * .98, .5 - (v[i][2] - zm) / sz * .98) for i in f) for f in F]
    E('LightFront', (v, F, T), '#ffffff', 'lamp', sharp=60)
    HL = c + V(0, .02, 0)
    # smoked fly screen
    g1, g2 = [], []
    for i, t in enumerate(np.linspace(0, 1, 5)):
        w = .098 * (1 - .50 * t ** 2.4); y = .500 - .040 * t - .012 * t * t; z = .886 + .082 * t
        a, b = [], []
        for x in np.linspace(-1, 1, 7):
            q = V(x * w, y - .050 * x * x * (1 - .3 * t), z - .022 * x * x * (1 - t))
            a.append(q); b.append(q + V(0, -.0025, -.0015))
        g1.append(a); g2.append(b[::-1])
    E('Paint', loft([a + b for a, b in zip(g1, g2)]), sharp=50)
    # ears from the fork to the cowl
    E('Trim', tube([fk(.092, .800), V(.100, .435, .805), V(.098, .455, .808)], .009, 6), BLACK, mir=True)
    indicator(V(.080, .445, .782), V(.158, .438, .782), 1)
    # front plate under the lamp
    f = lambda a, b, h: V(a, .505 + h - (b - .69) * .20, b)
    v, F, _ = panel(rrect(.190, .034, .004, 2, 0, .694), [(0, -.002), (0, .001), (.0005, .0015)], f)
    E('Trim', panel(rrect(.196, .040, .004, 2, 0, .694), [(0, -.006), (0, -.0018)], f), BLACK)
    T = [tuple((.5 - v[i][0] / .190, .5 - (v[i][2] - .694) / .034) for i in q) for q in F]
    E('Trim', (v, F, T), '#ffffff', 'plate_f')
    E('Trim', tube([V(0, .497, .694), V(0, .44, .725), fk(0, .752)], .010, 6), BLACK)

MP = None
def cluster():
    global GRP, MP; GRP = 'Handlebar'
    c = V(0, .372, .935); tilt = math.radians(38)
    up = V(0, -math.sin(tilt), math.cos(tilt)); fw = V(0, math.cos(tilt), math.sin(tilt))
    fr = lambda a, b, h: c + V(a, 0, 0) + fw * b + up * h
    MP = fr(0, 0, .024)
    o = bspline_closed([(-.050, .056), (0, .046), (.050, .056), (.094, .042), (.108, 0), (.094, -.042), (.050, -.054), (0, -.046), (-.050, -.054), (-.094, -.042), (-.108, 0), (-.094, .042)], 3)
    E('Trim', panel(o, [(.030, -.040), (.008, -.026), (0, -.004), (0, .009), (.003, .012)], fr), BLACK)
    for x, cell in ((-.049, 'speedo'), (.049, 'fuel')):
        E('Metal', lathe([(.004, .0445), (.020, .0445), (.0225, .0425), (.020, .0395), (.0135, .0390)], fr(x, 0, 0), up, 20), CHROME)
        r = .0392; n = 20
        pts = [(r * math.cos(i / n * math.tau), r * math.sin(i / n * math.tau)) for i in range(n)]
        v = np.array([fr(x + a, b, .0145) for a, b in pts] + [fr(x + a, b, .010) for a, b in pts])
        F = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        uv = [(.5 + a / r * .485, .5 - b / r * .485) for a, b in pts] * 2
        E('Trim', (v, F, [tuple(uv[i] for i in f) for f in F]), '#ffffff', cell)
        E('Glass', lathe([(.0165, .0392), (.0200, .020)], fr(x, 0, 0), up, 14), sharp=80)
    # ignition key barrel and bracket
    E('Metal', lathe([(0, .011), (.016, .011), (.018, .009)], fr(0, -.038, 0), up, 12), CHROME)
    E('Metal', mov(panel(rrect(.004, .016, .0015, 1), [(0, 0), (0, .022)], lambda a, b, h: V(a, b, h)), Matrix.Translation(fr(0, -.038, .016)) @ Matrix.Rotation(tilt, 4, 'X')), STEEL)
    E('Trim', tube([fr(.03, 0, -.034), V(.04, .345, .892)], .009, 6), BLACK, mir=True)

BAR = crom([(0, .286, .938), (.05, .286, .938), (.105, .280, .950), (.165, .262, .966), (.225, .235, .972), (.290, .207, .970), (.362, .176, .966)], 4)
def bar_at(x):
    for a, b in zip(BAR, BAR[1:]):
        if a[0] <= x <= b[0]:
            t = (x - a[0]) / (b[0] - a[0]); d = b - a
            return a + d * t, d / np.linalg.norm(d)
GRIP = bar_at(.302)[0]
def handlebar():
    global GRP; GRP = 'Handlebar'
    E('Metal', tube([p * V(-1, 1, 1) for p in BAR[:0:-1]] + BAR, .0111, 10), CHROME)
    for x in (.036,):                                        # clamps on the top yoke
        b = V(x, axis_y(.899) + .010, .899)
        E('Metal', box(V(x, .286, .930), (.026, .036, .048), .004, Matrix.Rotation(math.radians(10), 4, 'X'), .010, 3), ALU, 'cast', mir=True)
        for dy in (-.011, .011): E('Metal', bolt(V(x, .286 + dy - .004, .952 + dy * .15), (0, -.17, .98), .0045, .005), STEEL, mir=True)
    p, d = bar_at(.302)
    # grips: ribbed rubber with flange and end weight
    pr = [(-.071, .0135), (-.071, .0225), (-.053, .0225), (-.051, .0165)]
    for i in range(4): pr += [(-.040 + i * .024, .0170), (-.032 + i * .024, .0152)]
    pr += [(.054, .0168), (.058, .0150)]
    E('Rubber', lathe(pr, p, d, 8), '#262526', sharp=75, mir=True)
    E('Metal', lathe([(.056, .0125), (.066, .0140), (.071, .0115)], p, d, 12), CHROME, mir=True)
    # switch pods
    q, d = bar_at(.218)
    rot = Vector((1, 0, 0)).rotation_difference(Vector(d)).to_matrix().to_4x4()
    E('Trim', box(q, (.044, .040, .052), .006, rot, .014, 3), BLACK, mir=True)
    up = V(0, 0, 1)
    for s, cc in ((-1, ('#e9e6dc', MARI, '#7a7d84')), (1, ('#c8261c', '#e9e6dc', '#7a7d84'))):
        for i, (dz, h) in enumerate(((.014, .011), (.0, .008), (-.014, .010))):
            c0 = q * V(s, 1, 1) + V(0, -.0205, dz)
            E('Trim', panel(rrect(.020, h, .003, 1), [(0, -.003), (0, .003), (.0015, .0045)], lambda a, b, k: c0 + V(a, 0, b) + V(0, -1, 0) * k), cc[i])
    # levers with perches
    a, d = bar_at(.180)
    E('Metal', lathe([(-.011, .0175), (.019, .0175)], a, d, 10), ALU, 'cast', mir=True)
    pv = a + V(.012, .036, -.004)
    E('Metal', tube([a + V(0, .010, 0), pv], [.011, .009], 8), ALU, 'cast', mir=True)
    lv = crom([pv + V(-.006, 0, 0), pv + V(.030, .012, 0), pv + V(.075, .004, -.002), pv + V(.125, -.016, -.004), pv + V(.170, -.030, -.002)], 2)
    E('Metal', tube(lv, [.0068] * (len(lv) - 4) + [.0062, .0058, .0070, .0085], 7, up=(0, 0, 1), flat=1.35), '#cfd1d3', 'cast', sharp=70, mir=True)
    # brake fluid reservoir (right)
    E('Trim', box(V(.176, .268, .994), (.052, .034, .024), .003, r=.006), BLACK)
    E('Trim', box(V(.176, .268, 1.008), (.056, .038, .006), .0015, r=.002), '#2a2b2f')
    # clutch and throttle cables
    E('Trim', tube(crom([pv * V(-1, 1, 1) + V(.004, .01, 0), V(-.130, .372, .955), V(-.115, .435, .880), V(-.052, .405, .800), V(-.030, .345, .735)], 4), .0032, 5), '#101012')
    E('Trim', tube(crom([V(.205, .262, .955), V(.150, .350, .930), V(.118, .418, .850), V(.052, .400, .790), V(.030, .345, .735)], 4), .0032, 5), '#101012')
    # mirrors
    st = q + V(0, .006, .022)
    mc = V(.306, .236, 1.043)
    E('Metal', lathe([(0, .009), (.010, .009), (.012, .0065)], st - V(0, 0, .002), (0, 0, 1), 6), CHROME, mir=True)
    E('Metal', tube(crom([st, st + V(.004, .008, .020), V(.262, .258, 1.030), mc + V(-.012, .016, 0)], 3), .0048, 7), CHROME, mir=True)
    ang = math.radians(-9)
    ex, ny = V(math.cos(ang), math.sin(ang), 0), V(math.sin(ang), -math.cos(ang), 0)
    o = bspline_closed([(-.072, .026), (-.030, .038), (.040, .040), (.072, .026), (.074, -.012), (.050, -.036), (-.020, -.039), (-.066, -.026), (-.078, .0)], 3)
    fr = lambda a, b, h: mc + ex * a + V(0, 0, 1) * b + ny * h
    E('Trim', panel(o, [(.028, -.022), (.008, -.014), (0, .001), (0, .0050), (.004, .0052)], fr), BLACK, sharp=50, mir=True)
    E('Metal', panel(inset(o, .004), [(0, .001), (0, .0072)], fr), '#aeb9c6', 'mirror', mir=True)

# ================================================================ FRAME, SUSPENSION
def frame():
    f = lambda pts, r, m=False, k=3, n=8: E('Trim', tube(crom([V(*p) for p in pts], k), r, n), FRAME, 'satin', mir=m, tag='frame')
    # steering head
    a, b = V(0, axis_y(.772), .772), V(0, axis_y(.874), .874)
    L = np.linalg.norm(b - a)
    E('Trim', lathe([(0, .030), (.006, .032), (.010, .027), (L - .010, .027), (L - .006, .032), (L, .030)], a, UP, 14), FRAME, 'satin')
    f([(0, .325, .815), (0, .20, .775), (0, -.02, .735), (0, -.17, .700)], .020)
    f([(0, .345, .775), (0, .300, .640), (0, .246, .480), (0, .205, .385)], .0175)
    E('Trim', loft([[V(x, y, z) for x in (-.010, .010) for y, z in ([(y0, z0), (y1, z1)] if x < 0 else [(y1, z1), (y0, z0)])] for (y0, z0, y1, z1) in ((.30, .79, .325, .70), (.20, .765, .285, .60))]), FRAME, 'satin')
    f([(.018, -.02, .728), (.080, -.10, .700), (.098, -.20, .692), (.100, -.45, .690), (.094, -.62, .715), (.078, -.80, .745)], .0125, True)
    f([(.090, -.155, .695), (.088, -.180, .560), (.086, -.195, .420), (.084, -.185, .300), (.080, -.150, .235)], .0145, True)
    f([(.092, -.200, .455), (.100, -.330, .570), (.100, -.452, .688)], .0105, True)
    # swingarm pivot plate and engine mounts
    o = bspline_closed([(-.150, .430), (-.215, .425), (-.240, .360), (-.215, .290), (-.150, .250), (-.120, .300), (-.135, .370)], 2)
    E('Trim', panel(o, [(.002, .084), (0, .086), (0, .094), (.002, .096)], side), FRAME, 'satin', mir=True)
    E('Metal', lathe([(.094, .014), (.104, .014), (.107, .010)], (0, -.19, .36), n=6), CHROME, mir=True)
    E('Trim', panel(bspline_closed([(.225, .430), (.150, .400), (.140, .330), (.190, .335), (.222, .380)], 2), [(0, .020), (0, .026)], side), FRAME, 'satin', mir=True)
    # crash guard: one hoop across the frame
    p = [(0, .284, .612), (.090, .288, .640), (.200, .272, .640), (.262, .255, .570), (.262, .240, .450), (.215, .228, .372), (.110, .224, .352), ]
    pts = [V(*q) for q in p] + [V(0, .222, .350)] + [V(-q[0], q[1], q[2]) for q in reversed(p[1:])]
    E('Metal', tube(crom(pts, 3, closed=True), .0112, 8, closed=True), CHROME)
    E('Trim', box((0, .282, .612), (.060, .050, .034), .004), BLACK, 'satin'); E('Trim', box((0, .214, .360), (.050, .046, .034), .004), BLACK, 'satin')
    for s in (1, -1): E('Rubber', tube([V(.2635 * s, .2515, .545), V(.2645 * s, .2475, .510), V(.2635 * s, .2435, .475)], .0165, 8), '#262526')
    # horn
    E('Trim', lathe([(-.020, .012), (-.012, .034), (.0, .038), (.006, .036), (.004, .026), (.010, .012), (.010, 0)], (.0, .345, .655), (0, .98, .15), 16), BLACK)
    E('Trim', tube([V(0, .325, .652), V(0, .300, .665)], .008, 6), BLACK)

def suspension():
    # swingarm, box section
    for s in (1, -1):
        st = [(-.175, .360, .070, .017, .021), (-.27, .352, .074, .014, .022), (-.45, .330, .078, .012, .019), (-.655, .302, .078, .011, .019), (-.690, .298, .078, .009, .013)]
        E('Trim', loft([[V(s * (x + a * w), y, z + b * h) for a, b in ((1, .6), (.6, 1), (-.6, 1), (-1, .6), (-1, -.6), (-.6, -1), (.6, -1), (1, -.6))] for y, z, x, w, h in st]), FRAME, 'satin')
        E('Metal', lathe([(.062, .014), (.092, .014), (.094, .018), (.103, .018), (.108, .012)], HR, (s, 0, 0), 6 if s > 0 else 8), STEEL)
        # shock: bracket, eyes, damper, chrome rod, shroud, spring
        lo, hi = V(s * .122, -.606, .392), V(s * .122, -.470, .690)
        d = (hi - lo) / np.linalg.norm(hi - lo)
        E('Trim', loft([[V(s * x, -.606 + dy, z) for dy, x in ((-w, x0), (w, x0), (w, x0 + .008), (-w, x0 + .008))] for z, w, x0 in ((.305, .030, .080), (.345, .024, .086), (.408, .014, .098))]), FRAME, 'satin')
        for e in (lo, hi):
            E('Trim', lathe([(-.013, .010), (-.013, .0165), (.013, .0165), (.013, .010)], e, n=12), BLACK)
            E('Metal', lathe([(-.034 if s > 0 else -.022, .0065), (.018 if s > 0 else .034, .0065)] if s > 0 else [(-.018, .0065), (.034, .0065)], e, n=8), STEEL)
            E('Metal', lathe([(.012, .010), (.020, .010), (.023, .006)], e, (s, 0, 0), 6), CHROME)
        Ls = np.linalg.norm(hi - lo)
        E('Trim', lathe([(.012, .012), (.020, .0245), (.034, .0265), (.040, .0265), (.040, .0170), (.155, .0170), (.155, .008)], lo, d, 14), BLACK, 'satin')
        E('Metal', lathe([(.150, .0075), (Ls - .06, .0075)], lo, d, 8), CHROME)
        E('Trim', lathe([(Ls - .085, .0190), (Ls - .070, .0270), (Ls - .030, .0275), (Ls - .012, .013)], lo, d, 14), BLACK, 'satin')
        E('Metal', helix(lo + d * .043, lo + d * (Ls - .068), .0238, .0042, 5.5, 8, 3), '#d9dcde', sharp=130)
    # chain case (left): a slim capsule round both sprockets with a stiffening swage
    a, b = V(-.085, .352), V(-.640, .300); r1, r2 = .040, .068
    o = []
    for i in range(6):
        t = math.radians(-88 + 176 * i / 5); o.append((a[0] + r1 * math.cos(t), a[1] + r1 * math.sin(t)))
    for i in range(9):
        t = math.radians(94 + 172 * i / 8); o.append((b[0] + r2 * math.cos(t), b[1] + r2 * math.sin(t)))
    f = lambda y, z, x: V(-x, y, z)
    E('Trim', panel(o, [(0, .056), (0, .096), (.005, .101), (.012, .1015), (.016, .0990)], f), BLACK, 'satin', 28)
    E('Trim', lathe([(.0, .020), (.004, .020), (.006, .017)], (-.0985, -.36, .326), (-1, 0, 0), 10), '#2b2c30')
    # rear drum: brake plate, arm, rod
    E('Metal', lathe([(.0475, .070), (.054, .070), (.060, .060), (.062, .030), (.072, .022)], HR, n=24), ALU, 'cast')
    E('Metal', tube([HR + V(.066, -.020, -.050), HR + V(.074, -.030, -.092)], [.009, .006], 8), STEEL)
    E('Metal', lathe([(0, .009), (.016, .009)], HR + V(.058, -.018, -.042), n=8), STEEL)
    E('Metal', tube([HR + V(.074, -.118, -.0884), HR + V(.074, -.030, -.0905), V(.086, -.44, .222), V(.112, -.16, .258)], .0036, 5), CHROME)
    E('Metal', tube([HR + V(.0745, -.104, -.0888), HR + V(.074, -.046, -.0901)], .0062, 6), STEEL)

# ================================================================ ENGINE
def engine():
    # crankcase halves
    o = bspline_closed([(.150, .455), (.060, .492), (-.070, .488), (-.150, .458), (-.190, .400), (-.186, .300), (-.140, .222), (-.030, .205), (.090, .205), (.165, .232), (.192, .310), (.186, .400)], 2)
    E('Metal', panel(o, [(.012, -.074), (0, -.062), (0, 0), (0, .062), (.012, .074)], side), ENGINE, 'cast', 50)
    # right: clutch cover, clutch dome, timing cap, filler
    o = bspline_closed([(.150, .380), (.080, .428), (-.030, .452), (-.120, .420), (-.150, .345), (-.120, .262), (-.030, .232), (.080, .240), (.148, .290)], 2)
    E('Metal', panel(o, [(0, .070), (.002, .081), (.010, .081), (.016, .102), (.030, .110)], side), '#a4a7aa', 'cast', 35)
    E('Metal', lathe([(.108, .064), (.118, .063), (.121, .058), (.121, .046), (.118, .044), (.118, .016), (.122, .014)], (0, -.045, .342), n=22), '#b9bcbe', 'cast', 32)
    E('Metal', lathe([(.108, .034), (.118, .034), (.121, .030)], (0, .088, .330), n=16), '#b9bcbe', 'cast', 32)
    E('Trim', lathe([(.106, .013), (.120, .013), (.123, .010)], (0, .066, .398), n=10), BLACK)
    for y, z in ((.142, .385), (.080, .420), (-.028, .443), (-.112, .412), (-.140, .345), (-.112, .270), (-.028, .241), (.078, .248), (.140, .296)):
        E('Metal', bolt((.079, y * .955, .34 + (z - .34) * .96), (1, 0, 0), .0062, .010), CHROME)
    # left: alternator cover and sprocket cover
    E('Metal', lathe([(.070, .098), (.081, .098), (.096, .088), (.108, .074), (.110, .064), (.107, .061), (.107, .030), (.112, .028)], (0, .050, .335), (-1, 0, 0), 20), '#a4a7aa', 'cast', 32)
    o = bspline_closed([(-.030, .440), (-.110, .438), (-.170, .400), (-.170, .305), (-.120, .245), (-.040, .235)], 2)
    E('Metal', panel(o, [(0, -.070), (0, -.082), (.004, -.088), (.012, -.090)], side), '#96999c', 'cast', 35)
    for a in range(20, 380, 60):
        t = math.radians(a); E('Metal', bolt((-.080, .050 + .091 * math.cos(t), .335 + .091 * math.sin(t)), (-1, 0, 0), .0055, .012), CHROME)
    # sump plug and bottom fins
    for x in (-.04, -.015, .015, .04): E('Metal', box((x, .02, .206), (.006, .16, .022), .001, r=.004, k=1), ENGINE, 'cast')
    # --- cylinder leaning 12 degrees forward
    b = V(0, .040, .468); ax = V(0, math.sin(math.radians(12)), math.cos(math.radians(12))); fw = V(0, ax[2], -ax[1])
    fr = lambda a, q, h: b + V(a, 0, 0) + fw * q + ax * h
    E('Metal', panel(rrect(.104, .112, .028, 2), [(0, -.02), (0, .148)], fr), '#4a4c4f', 'cast')
    for i in range(8):
        h = .010 + i * .0158
        E('Metal', panel(rrect(.152 - .012 * (i == 0), .160, .026, 1), [(0, h), (0, h + .0046)], fr), '#5b5e61' , 'cast', 60)
    for i in range(3):
        h = .138 + i * .0145
        E('Metal', panel(rrect(.164, .150 - i * .014, .022, 1), [(0, h), (0, h + .0052)], fr), '#8c8f92', 'cast', 60)
    E('Metal', panel(rrect(.094, .100, .022, 2), [(0, .13), (0, .186), (.004, .190)], fr), ENGINE, 'cast')
    E('Metal', panel(rrect(.108, .088, .022, 3), [(0, .180), (0, .200), (.006, .209), (.016, .211)], fr), '#a4a7aa', 'cast')
    for x in (-.040, .040):
        for y in (-.030, .030): E('Metal', bolt(fr(x, y, .206), ax, .0055, .007), CHROME)
    # spark plug, cap and lead (left)
    E('Trim', tube(crom([fr(-.05, .030, .160), fr(-.092, .040, .166), fr(-.112, .040, .176)], 2), [.010, .010, .0115, .0115, .008], 8), '#7a1f18')
    E('Trim', tube(crom([fr(-.108, .040, .174), V(-.110, .070, .690), V(-.060, .040, .722), V(-.03, -.02, .730)], 4), .0034, 5), '#101012')
    # intake, carburettor, air duct
    E('Metal', tube([fr(.0, -.050, .158), V(0, -.050, .612), V(0, -.085, .610)], .0185, 10), ALU, 'cast')
    E('Metal', box((0, -.092, .604), (.058, .040, .070), .005, r=.012), '#9a9da0', 'cast'); E('Metal', lathe([(0, .021), (.022, .021), (.026, .016)], (0, -.092, .634), (0, 0, 1), 12), '#9a9da0', 'cast')
    E('Metal', lathe([(0, .020), (-.018, .018), (-.022, .010)], (0, -.092, .572), (0, 0, 1), 12), '#9a9da0', 'cast')
    E('Rubber', tube([V(0, -.108, .606), V(0, -.150, .608)], .024, 10), '#262526')

def exhaust():
    p = crom([(.012, .118, .622), (.022, .160, .618), (.036, .200, .580), (.050, .206, .500), (.060, .198, .390), (.072, .172, .290), (.094, .105, .216), (.122, .000, .196), (.146, -.105, .208), (.156, -.200, .236)], 3)
    E('Metal', tube(p, .0165, 10), '#c9bda8', 'chrome', sharp=70)
    E('Metal', lathe([(0, .030), (.010, .030), (.014, .022)], p[0] - V(0, .006, 0), (0.1, 1, -.05), 8), STEEL, 'cast')
    # silencer: tapered megaphone with rolled end cap
    a, b = V(.156, -.190, .234), V(.162, -.800, .338); d = b - a; L = np.linalg.norm(d); d /= L
    E('Metal', lathe([(0, .0175), (.010, .0215), (.060, .0330), (.140, .0412), (L - .058, .0430), (L - .052, .0450), (L - .038, .0450), (L - .033, .0410), (L, .0300), (L - .004, .0180), (L - .030, .0170)], a, d, 15), '#c4c6c8', 'chrome', 35)
    E('Trim', lathe([(L - .034, .0165), (L - .031, .0165)], a, d, 12), '#050505')
    E('Metal', lathe([(.004, .0235), (.016, .0235)], a, d, 12), STEEL)
    # slotted heat shield wrapped round the outer side
    u = V(0, 0, 1) - d * d[2]; u /= np.linalg.norm(u); s = np.cross(d, u); s = s if s[0] > 0 else -s
    g1, g2 = [], []
    ts = np.linspace(.150, .440, 6); aa = np.radians(np.linspace(-38, 98, 8))
    for i, t in enumerate(ts):
        e = .006 if i in (0, 5) else 0
        g1.append([a + d * t + (s * math.cos(q) + u * math.sin(q)) * (.0505 - e) for q in aa])
        g2.append([a + d * t + (s * math.cos(q) + u * math.sin(q)) * (.0485 - e) for q in aa[::-1]])
    v, F, _ = grid([x + y for x, y in zip(g1, g2)], cv=True, cap0=True, cap1=True)
    def uvq(i):
        r, q = divmod(i, 16); q = q if q < 8 else 15 - q
        return (.02 + .96 * r / 5, .98 - .96 * q / 7)
    T = [tuple(uvq(i) for i in f) for f in F]
    E('Metal', (v, F, T), '#dddfe1', 'shield', 40)
    for t in (.170, .420): E('Metal', bolt(a + d * t + (s * math.cos(.45) + u * math.sin(.45)) * .0500, s * math.cos(.45) + u * math.sin(.45), .006, .004), CHROME)
    # hanger to the passenger peg bracket
    E('Trim', loft([[V(x, y + dy, z) for x, dy in ((x0, -.012), (x0, .012), (x0 + .006, .012), (x0 + .006, -.012))] for x0, y, z in ((.108, -.400, .335), (.108, -.372, .400), (.106, -.340, .470))]), FRAME, 'satin')

# ================================================================ CONTROLS, STANDS, GUARDS
PEG = V(.205, -.050, .300)
def controls():
    # rider pegs on a cross tube under the engine
    E('Trim', tube(crom([V(.070, -.120, .222), V(.128, -.085, .236), V(.150, -.056, .284), V(.166, -.050, .298)], 3), .0105, 8), FRAME, 'satin', mir=True)
    E('Trim', tube([V(-.075, -.120, .218), V(.075, -.120, .218)], .012, 8), FRAME, 'satin')
    def peg(c, L, r, k):
        E('Metal', lathe([(-L / 2 - .010, .0085), (L / 2 + .004, .0085)], c, n=8), STEEL, mir=True)
        pr = [(-L / 2, r * .8)]
        for i in range(k): pr += [(-L / 2 + L * (i + .1) / k, r), (-L / 2 + L * (i + .82) / k, r), (-L / 2 + L * (i + .97) / k, r * .82)]
        E('Rubber', lathe(pr, c, (1, 0, 0), 10), '#2a2929', sharp=45, mir=True)
    peg(PEG, .092, .0175, 3)
    # passenger pegs on frame brackets
    E('Trim', tube(crom([V(.088, -.205, .405), V(.106, -.290, .440), V(.108, -.360, .432), V(.124, -.385, .425)], 2), .0095, 7), FRAME, 'satin', mir=True)
    peg(V(.178, -.385, .425), .080, .0145, 2)
    # brake pedal (right)
    E('Metal', tube(crom([V(.112, -.110, .262), V(.126, -.040, .250), V(.140, .050, .256), V(.158, .106, .272), V(.180, .118, .278)], 3), .0068, 7, up=(0, 0, 1), flat=1.3), STEEL, 'chrome')
    E('Rubber', box((.188, .118, .285), (.050, .030, .012), .003, r=.005), '#2a2929')
    E('Metal', lathe([(.095, .012), (.124, .012)], (0, -.110, .262), n=8), STEEL)
    # heel-and-toe gear lever (left)
    E('Metal', lathe([(.105, .010), (.142, .010), (.145, .007)], (0, -.030, .272), (-1, 0, 0), 8), STEEL)
    E('Metal', tube(crom([V(-.136, .130, .305), V(-.138, .060, .282), V(-.138, -.030, .270), V(-.138, -.120, .282), V(-.140, -.190, .312)], 3), .0062, 7, up=(0, 0, 1), flat=1.3), CHROME)
    for y, z in ((.130, .308), (-.190, .316)):
        E('Rubber', lathe([(0, .008), (.003, .0105), (.036, .0105), (.040, .008)], (-.134, y, z), (-1, 0, 0), 8), '#2a2929')
    # kick starter (right), folded up
    E('Metal', lathe([(.085, .015), (.128, .015), (.130, .019), (.150, .019), (.153, .015)], (0, -.128, .335), n=12), STEEL)
    E('Metal', tube(crom([V(.142, -.128, .340), V(.146, -.150, .400), V(.162, -.172, .470), V(.166, -.178, .505)], 2), [.0105, .0098, .0088, .0080, .0080, .0084, .0100], 8), CHROME)
    E('Metal', lathe([(-.010, .010), (.012, .010)], (.166, -.178, .505), n=8), CHROME)
    E('Rubber', lathe([(0, .008), (.002, .0112), (.050, .0112), (.054, .008)], (.176, -.178, .505), (1, 0, 0), 8), '#2a2929')

def stands():
    # centre stand folded back under the frame
    E('Trim', tube(crom([V(.086, -.165, .232), V(.094, -.250, .196), V(.104, -.380, .168), V(.122, -.430, .162)], 3), .0110, 8), FRAME, 'satin', mir=True)
    E('Trim', tube([V(-.098, -.300, .184), V(.098, -.300, .184)], .009, 7), FRAME, 'satin')
    E('Trim', box((.124, -.432, .156), (.034, .040, .009), .002, r=.004), FRAME, 'satin', mir=True)
    E('Trim', tube([V(-.106, -.390, .168), V(-.150, -.415, .205), V(-.176, -.420, .222)], .0075, 7), FRAME, 'satin')
    # side stand folded back (left)
    E('Trim', box((-.098, -.080, .232), (.026, .044, .034), .003), FRAME, 'satin')
    E('Metal', tube(crom([V(-.114, -.078, .226), V(-.134, -.170, .200), V(-.140, -.300, .186)], 3), .0088, 8), STEEL, 'cast')
    E('Metal', box((-.1415, -.312, .183), (.013, .052, .030), .002, r=.008), STEEL, 'cast')
    E('Metal', tube([V(-.112, -.055, .240), V(-.128, -.150, .216)], .0055, 5), STEEL)

def saree_guard():
    # hoop with bars and a mesh-like lower plate, left side
    x = -.168
    o = [(-.455, .640), (-.600, .655), (-.800, .650), (-.885, .610), (-.885, .520), (-.800, .440), (-.640, .418), (-.500, .425), (-.440, .490), (-.435, .580)]
    E('Metal', tube(crom([V(x, *q) for q in o], 3, closed=True), .0068, 6, closed=True, tol=.0012), CHROME)
    for z, y0, y1 in ((.602, -.436, -.888), (.560, -.434, -.893), (.518, -.436, -.884), (.476, -.448, -.846)):
        E('Metal', tube([V(x, y0, z), V(x - .004, (y0 + y1) / 2, z), V(x, y1, z)], .0040, 5), CHROME)
    for y, z0, z1 in ((-.560, .422, .651), (-.740, .428, .652)):
        E('Metal', box((x + .0058, y, (z0 + z1) / 2), (.004, .016, z1 - z0), .001, r=.003, k=1), CHROME)
    for a, b in ((V(x, -.500, .645), V(-.106, -.500, .700)), (V(x, -.800, .650), V(-.082, -.780, .740)), (V(x, -.440, .500), V(-.112, -.372, .440))):
        E('Metal', tube([a, a * .5 + b * .5 + V(-.006, 0, 0), b], .0062, 6), CHROME)

# ================================================================ assemble
def assemble():
    global GRP
    wheels()
    GRP = 'Body'
    tank(); seat(); side_panels(); tail(); rear_guard(); frame(); suspension(); engine(); exhaust(); controls(); stands(); saree_guard()
    front_guard(); fork(); headlamp(); cluster(); handlebar()

    objs = {}
    for g, ms in PARTS.items():
        obs = [bpy.data.objects.new(f'{g}_{i}', m) for i, m in enumerate(ms)]
        for o in obs: bpy.context.collection.objects.link(o)
        with bpy.context.temp_override(active_object=obs[0], object=obs[0], selected_editable_objects=obs, selected_objects=obs):
            bpy.ops.object.join()
        o = obs[0]; o.name = g; o.data.name = g
        cull(o)
        # area weighted normals keep the flat faces of bevelled parts flat
        w = o.modifiers.new('wn', 'WEIGHTED_NORMAL'); w.keep_sharp = True; w.weight = 60; w.mode = 'FACE_AREA_WITH_ANGLE'
        dg = bpy.context.evaluated_depsgraph_get()
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg), preserve_all_data_layers=True, depsgraph=dg)
        o.modifiers.clear(); old = o.data; o.data = me; bpy.data.meshes.remove(old); me.name = g
        # drop unused material slots, keep order
        used = sorted({p.material_index for p in me.polygons})
        idx = np.empty(len(me.polygons), int); me.polygons.foreach_get('material_index', idx)
        mats = [me.materials[i] for i in used]
        me.materials.clear()
        for m in mats: me.materials.append(m)
        me.polygons.foreach_set('material_index', np.searchsorted(used, idx).astype(np.int32))
        objs[g] = o
    return objs

def cull(o):
    """Deletes triangles that can never be seen: no ray from them leaves their own rigid group."""
    bm = bmesh.new(); bm.from_mesh(o.data); bm.faces.ensure_lookup_table()
    gl = MI['Glass']; tree = BVHTree.FromPolygons([v.co for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces if f.material_index != gl]); N = 72; ga = math.pi * (3 - math.sqrt(5)); hemi = []
    for i in range(N):
        z = max(.03, (i + .5) / N); r = math.sqrt(1 - z * z); hemi.append(Vector((r * math.cos(ga * i), r * math.sin(ga * i), z)))
    dead = []
    for f in bm.faces:
        c = f.calc_center_median(); n = f.normal; q = n.to_track_quat('Z', 'Y'); seen = False
        if f.calc_area() < 1e-10: dead.append(f); continue
        pts = [c] + [c.lerp(v.co, .9) for v in f.verts]
        ds = [q @ h for h in hemi]
        for p in pts:
            p = p + n * .0004
            if any(tree.ray_cast(p, d, 4.0)[0] is None for d in ds): seen = True; break
        if not seen: dead.append(f)
    print('  hidden faces removed', o.name, len(dead), 'of', len(bm.faces))
    bmesh.ops.delete(bm, geom=dead, context='FACES')
    pid = bm.faces.layers.int['pid']
    for f in bm.faces: STAT[IDS[f[pid]]] = STAT.get(IDS[f[pid]], 0) + 1
    bm.faces.layers.int.remove(pid); bm.to_mesh(o.data); bm.free()

def value_noise(P, s):
    q = P * s; i = np.floor(q).astype(np.int64); f = q - i; f = f * f * (3 - 2 * f); out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                h = np.sin((i[:, 0] + dx) * 127.1 + (i[:, 1] + dy) * 311.7 + (i[:, 2] + dz) * 74.7) * 43758.5453
                w = np.abs((1 - dx) - f[:, 0]) * np.abs((1 - dy) - f[:, 1]) * np.abs((1 - dz) - f[:, 2])
                out = out + (h - np.floor(h)) * w
    return out

def weather(objs):
    """Ambient occlusion, road dust and edge wear, multiplied into the vertex colours."""
    vs, fs, off = [], [], 0
    for o in objs.values():
        me = o.data; vs += [v.co.copy() for v in me.vertices]; fs += [tuple(i + off for i in p.vertices) for p in me.polygons]; off += len(me.vertices)
    vs += [Vector((x, y, 0)) for x, y in ((-3, -3), (3, -3), (3, 3), (-3, 3))]; fs.append((off, off + 1, off + 2, off + 3))
    tree = BVHTree.FromPolygons(vs, fs)
    N = 40; ga = math.pi * (3 - math.sqrt(5)); DIST = .28
    hemi = []
    for i in range(N):
        z = math.sqrt((i + .5) / N); r = math.sqrt(1 - z * z); hemi.append(Vector((r * math.cos(ga * i), r * math.sin(ga * i), z)))
    dust_c = np.array(lin('#a08c6b'))
    for g, o in objs.items():
        me = o.data; nV = len(me.vertices)
        ao = np.ones(nV); inside = np.zeros(nV, bool)
        co = np.array([v.co for v in me.vertices]); no = np.array([v.normal for v in me.vertices])
        for v in me.vertices:
            n = v.normal; p = v.co + n * .0025; q = n.to_track_quat('Z', 'Y'); occ = 0; back = 0
            for h in hemi:
                d = q @ h; hit = tree.ray_cast(p, d, DIST)
                if hit[0] is not None:
                    if hit[1].dot(d) > 0: back += 1
                    occ += (1 - hit[3] / DIST) ** .7
            ao[v.index] = 1 - occ / N; inside[v.index] = back > N * .45
        # buried vertices take the value of their visible neighbours
        ed = np.array([e.vertices for e in me.edges])
        for _ in range(3):
            s = np.zeros(nV); c = np.zeros(nV)
            for a, b in ((0, 1), (1, 0)):
                ok = ~inside[ed[:, b]]; np.add.at(s, ed[ok, a], ao[ed[ok, b]]); np.add.at(c, ed[ok, a], 1)
            fix = inside & (c > 0); ao[fix] = (s / np.maximum(c, 1))[fix]; inside[fix] = False
        ao = np.clip(ao, 0, 1) ** 1.15
        # convexity for wear
        cv = np.zeros(nV); cn = np.zeros(nV)
        for a, b in ((0, 1), (1, 0)):
            d = co[ed[:, b]] - co[ed[:, a]]; d /= np.linalg.norm(d, axis=1)[:, None] + 1e-9
            np.add.at(cv, ed[:, a], (d * no[ed[:, a]]).sum(1)); np.add.at(cn, ed[:, a], 1)
        cv = -cv / np.maximum(cn, 1)
        n1, n2 = value_noise(co, 9.0), value_noise(co, 38.0)
        low = np.clip((.52 - co[:, 2]) / .42, 0, 1); upf = np.clip(no[:, 2], 0, 1)
        dust = (.12 * upf + .46 * low ** 1.3 + .10 * (1 - ao)) * (.35 + .9 * n1) * (.6 + .6 * n2)
        if g.startswith('Wheel'): dust *= .8
        dust = np.clip(dust, 0, .55); wear = np.clip((cv - .30) * 1.6, 0, 1) * n2 * .30
        lv = np.empty(len(me.loops), int); me.loops.foreach_get('vertex_index', lv)
        pm = np.empty(len(me.loops), int)
        for p in me.polygons: pm[p.loop_start:p.loop_start + p.loop_total] = p.material_index
        names = np.array([m.name for m in me.materials])[pm]
        dust_k = np.where(names == 'Seat', .30, 1.0)
        ca = me.color_attributes['Color']; c = np.empty(len(me.loops) * 4); ca.data.foreach_get('color', c); c = c.reshape(-1, 4); clean = c[:, 3] < .5; c = c[:, :3]
        D, W, A = (dust[lv] * dust_k)[:, None], wear[lv][:, None], (.22 + .78 * ao)[lv][:, None]
        lamp = np.isin(names, ['LightFront', 'LightRear', 'Glass']) | clean
        paint = names == 'Paint'
        D = np.where(lamp[:, None], 0, D); W = np.where((names == 'Trim')[:, None], W, 0); A = np.where(lamp[:, None], 1, A)
        res = c * (1 - D) + dust_c * D
        res = np.where(paint[:, None], c * (1 - D * np.array([.10, .22, .45])), res)
        res = (res * (1 - W) + .33 * W) * A
        me.color_attributes.remove(ca)
        ca = me.color_attributes.new('Color', 'FLOAT_COLOR', 'CORNER')
        ca.data.foreach_set('color', np.concatenate([np.clip(res, 0, 1), np.ones((len(res), 1))], 1).astype(np.float32).ravel())
        me.color_attributes.active_color = ca; me.color_attributes.render_color_index = 0

def hierarchy(objs):
    col = bpy.context.collection
    def empty(name, world, parent=None):
        o = bpy.data.objects.new(name, None); o.empty_display_size = .05; col.objects.link(o)
        if parent: o.parent = parent; o.location = M_PIV.inverted() @ Vector(world)
        else: o.location = Vector(world)
        return o
    sp = empty('SteerPivot', PIV); sp.rotation_euler = (RAKE, 0, 0)
    h, w, r = objs['Handlebar'], objs['WheelF'], objs['WheelR']
    h.data.transform(M_PIV.inverted()); h.parent = sp
    loc = M_PIV.inverted() @ Vector(HF)
    w.data.transform((M_PIV @ Matrix.Translation(loc)).inverted()); w.parent = sp; w.location = loc
    r.data.transform(Matrix.Translation(-Vector(HR))); r.location = Vector(HR)
    empty('HandL', GRIP * V(-1, 1, 1), sp); empty('HandR', GRIP, sp)
    empty('SeatDriver', (0, -.235, .795)); empty('SeatPassenger', (0, -.560, .832))
    empty('FootL', PEG * V(-1, 1, 1) + V(0, 0, .0175)); empty('FootR', PEG + V(0, 0, .0175))
    empty('HeadlightPoint', HL + V(0, .005, 0)); empty('TailPoint', (0, -.880, .765)); empty('MeterPoint', MP)

if __name__ == '__main__':
    objs = assemble()
    tot = sum(len(o.data.polygons) for o in objs.values())
    print('TRIS', tot, {k: len(o.data.polygons) for k, o in objs.items()})
    print(sorted(STAT.items(), key=lambda q: -q[1]))
    if 'count' in sys.argv: sys.exit()
    weather(objs); hierarchy(objs)
    os.makedirs(os.path.dirname(GLB), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=GLB, export_format='GLB', export_yup=True, export_apply=False, export_animations=False,
                              export_vertex_color='ACTIVE', export_all_vertex_colors=False, export_tangents=False, export_image_format='AUTO',
                              export_cameras=False, export_lights=False, export_extras=False)
    print('GLB', GLB, os.path.getsize(GLB) // 1024, 'kB')
