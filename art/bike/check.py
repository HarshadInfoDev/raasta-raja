"""Loads the exported GLB into a fresh scene and verifies the vehicle contract."""
import bpy, math, os, sys
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from mathutils.kdtree import KDTree
GLB = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'game', 'assets', 'vehicles', 'bike.glb')
bpy.ops.wm.read_factory_settings(use_empty=True); bpy.ops.import_scene.gltf(filepath=GLB)
bpy.context.view_layer.update()
O = bpy.data.objects; bad = []
def ok(c, m):
    print(('ok   ' if c else 'FAIL '), m)
    if not c: bad.append(m)
par = {'Body': None, 'SteerPivot': None, 'WheelR': None, 'Handlebar': 'SteerPivot', 'WheelF': 'SteerPivot', 'HandL': 'SteerPivot', 'HandR': 'SteerPivot',
       **{k: None for k in ('SeatDriver', 'SeatPassenger', 'FootL', 'FootR', 'HeadlightPoint', 'TailPoint', 'MeterPoint')}}
ok(sorted(o.name for o in O) == sorted(par), f'exact node set ({len(O)})')
for n, p in par.items():
    o = O.get(n); ok(o is not None and (o.parent.name if o.parent else None) == p, f'{n} parent {p}')
    if o:
        w = o.matrix_world; print('       world', [round(x, 4) for x in w.translation], 'rot', [round(math.degrees(a), 1) for a in w.to_euler()], 'scale', [round(x, 3) for x in w.to_scale()])
at = lambda n: O[n].matrix_world.translation
ok((at('WheelF') - Vector((0, .64, .30))).length < 1e-4 and (at('WheelR') - Vector((0, -.64, .30))).length < 1e-4, 'hubs at wheelbase 1.28, height 0.30')
ax = O['SteerPivot'].matrix_world.to_3x3() @ Vector((0, 0, 1)); ok(abs(math.degrees(math.atan2(-ax.y, ax.z)) - 26) < .01, 'steer axis raked 26 deg back')
ms = [o for o in O if o.type == 'MESH']; tris = 0; prim = 0; allv = []; lverts = 0
for o in ms:
    me = o.data; me.calc_loop_triangles(); tris += len(me.loop_triangles); prim += len(me.materials); lverts += len(me.vertices)
    P = np.array([o.matrix_world @ v.co for v in me.vertices]); allv.append(P)
    print('      ', o.name, len(me.loop_triangles), 'tris', [m.name for m in me.materials], 'colour', [c.name for c in me.color_attributes], 'min', P.min(0).round(3), 'max', P.max(0).round(3))
A = np.concatenate(allv); d = A.max(0) - A.min(0)
ok(tris <= 25000, f'triangles {tris}'); print('       gpu vertices', lverts, 'surfaces', prim)
mats = {m.name for o in ms for m in o.data.materials}
ok(mats == {'Paint', 'Rubber', 'Metal', 'Seat', 'Glass', 'LightFront', 'LightRear', 'Trim'}, f'materials {sorted(mats)}')
print('       size W L H', d.round(3), 'min', A.min(0).round(3), 'max', A.max(0).round(3))
ok(abs(d[1] - 2.0) < .03 and abs(d[0] - .75) < .02 and abs(d[2] - 1.08) < .015, 'overall 2.0 x 0.75 x 1.08')
for n in ('WheelF', 'WheelR'):
    r = max(math.hypot(v.co.y, v.co.z) for v in O[n].data.vertices); ok(abs(r - .30) < .001, f'{n} radius {r:.4f}')
print('       images', [(i.name, tuple(i.size)) for i in bpy.data.images if i.size[0]])
nan = sum(1 for o in ms for n in o.data.corner_normals if not (.98 < n.vector.length < 1.02)); ok(nan == 0, f'bad normals {nan}')
flip = tot = 0
for o in ms:
    for p in o.data.polygons:
        s = sum((o.data.corner_normals[i].vector for i in p.loop_indices), Vector()); tot += 1; flip += s.dot(p.normal) < 0
ok(flip == 0, f'faces shaded against their winding {flip} of {tot}')
# islands (welded by position), touching test within 1.5 mm, and coplanar overlap test, all in world space
V, F, isl = [], [], []
for o in ms:
    b = len(V); V += [o.matrix_world @ v.co for v in o.data.vertices]; F += [tuple(i + b for i in p.vertices) for p in o.data.polygons]
key = {}; rep = [key.setdefault(tuple(round(c, 5) for c in v), i) for i, v in enumerate(V)]; pa = list(range(len(V)))
def f(i):
    while pa[i] != i: pa[i] = pa[pa[i]]; i = pa[i]
    return i
for a, b, c in F: pa[f(rep[b])] = f(rep[a]); pa[f(rep[c])] = f(rep[a])
G = {}
for i, t in enumerate(F): G.setdefault(f(rep[t[0]]), []).append(i)
keys = list(G); fi = np.zeros(len(F), int)
for k, g in enumerate(keys): fi[G[g]] = k
T = BVHTree.FromPolygons(V, F); q = list(range(len(keys)))
def g(i):
    while q[i] != i: i = q[i]
    return i
for a, b in T.overlap(T):
    if fi[a] != fi[b]: q[g(fi[a])] = g(fi[b])
for i, t in enumerate(F):
    for p in (V[t[0]], (V[t[0]] + V[t[1]] + V[t[2]]) / 3):
        for h in T.find_nearest_range(p, .0025):
            if fi[h[2]] != fi[i]: q[g(fi[h[2]])] = g(fi[i])
S = {}
for k in range(len(keys)): S.setdefault(g(k), []).append(k)
S = sorted(S.values(), key=len, reverse=True); print('       islands', len(keys), 'clusters', len(S))
for s in S[1:]:
    P = np.array([V[i] for k in s for t in G[keys[k]] for i in F[t]]); print('       loose cluster', len(s), 'min', P.min(0).round(3), 'max', P.max(0).round(3))
ok(len(S) == 1, 'every part touches the bike')
z = {}
for i, t in enumerate(F):
    a, b, c = (V[k] for k in t); n = (b - a).cross(c - a)
    if n.length < 4e-6: continue
    n.normalize(); m = (a + b + c) / 3
    for s in (1, -1):
        hits = 0
        for p in (m, m * .4 + a * .6, m * .4 + b * .6, m * .4 + c * .6):
            h = T.ray_cast(p + n * 2e-5 * s, n * s, .00035)
            if h[0] is not None and fi[h[2]] != fi[i] and h[1].dot(n) > .995: hits += 1
        if hits >= 3: z[i] = m                       # overlay, not just two surfaces crossing
ok(not z, f'coplanar overlaps {len(z)}')
for m in sorted({tuple(round(x, 2) for x in m) for m in z.values()}): print('       z', m)
# steering clearance: turned front end against the fixed body, ignoring what already touches straight ahead
from mathutils import Matrix
def tree(o, M): return BVHTree.FromPolygons([M @ v.co for v in o.data.vertices], [tuple(p.vertices) for p in o.data.polygons])
B = O['Body']; TB = tree(B, B.matrix_world); PM = O['SteerPivot'].matrix_world
for part in ('Handlebar', 'WheelF'):
    w = O[part]; base = {b for a, b in tree(w, w.matrix_world).overlap(TB)}
    for deg in (-35, -30, 30, 35):
        M = PM @ Matrix.Rotation(math.radians(deg), 4, 'Z') @ PM.inverted() @ w.matrix_world
        new = [b for a, b in tree(w, M).overlap(TB) if b not in base]
        cs = [B.matrix_world @ B.data.polygons[b].center for b in new]
        print('       steer', part, deg, 'new contacts', len(new), sorted({tuple(round(x, 2) for x in c) for c in cs})[:6])
print('RESULT', 'PASS' if not bad else f'FAIL {bad}')
