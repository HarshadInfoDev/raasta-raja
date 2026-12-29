#!/usr/bin/env python3
"""Turns an Overpass JSON export (made with `out geom;`) into a compact road net for CityWorld. Offline, needs numpy only.

  python3 tools/import_osm.py export.json --id ahmedabad --center 23.0225,72.5714 --size 6000 --out game/world/packs/osm

Writes <id>_net.tres (RoadNet: derived from OpenStreetMap, ODbL) and <id>_report.txt. The look, traffic and other game data
stay in a separate hand-written CityPack, so nothing of ours is mixed into the database.
The game world is flat: ways that cross without a shared node (flyovers, underpasses) become ordinary junctions."""
import sys, os, json, math, argparse, collections
import numpy as np

# game class: (lanes per direction, rank). Index order is the order in RoadNet.class_names.
CLASSES = ['arterial', 'main', 'ring', 'market', 'lane', 'pol']
RANK = {c: 6 - i for i, c in enumerate(CLASSES)}
FROM_OSM = {'motorway': 'arterial', 'trunk': 'arterial', 'primary': 'arterial', 'secondary': 'main', 'tertiary': 'ring', 'unclassified': 'market',
            'residential': 'lane', 'living_street': 'pol', 'road': 'lane'}
LANES = {'arterial': 2, 'main': 2, 'ring': 1, 'market': 1, 'lane': 1, 'pol': 1}
LANE_W = {'arterial': 3.4, 'main': 3.3, 'ring': 3.4, 'market': 3.1, 'lane': 2.8, 'pol': 2.6}
CELL = 16.0                       # metres per land-use cell
LAND = {'': 0, 'commercial': 1, 'market': 2, 'pol': 3, 'residential': 4, 'suburb': 5, 'park': 6, 'water': 7, 'rail': 8}
ONEWAY, BRIDGE, ROUND = 1, 2, 4
SIGNAL, JOINT, ISLAND = 1, 2, 4

def num(s, d=None):
    try: return float(str(s).split(';')[0].replace('m', '').strip())
    except ValueError: return d

class Vert:                       # road vertex table with identity by map coordinate
    def __init__(s): s.p, s.key, s.sig = [], {}, set()
    def get(s, k, xy):
        if k not in s.key: s.key[k] = len(s.p); s.p.append(np.array(xy, float))
        return s.key[k]
    def new(s, xy): s.p.append(np.array(xy, float)); return len(s.p) - 1

class Way:
    __slots__ = ('v', 'cls', 'one', 'lanes', 'bridge', 'round', 'name', 'dual', 'med')
    def __init__(s, v, cls, one, lanes, bridge, rnd, name): s.v, s.cls, s.one, s.lanes, s.bridge, s.round, s.name, s.dual, s.med = v, cls, one, lanes, bridge, rnd, name, False, 0.0
    def like(s, v): w = Way(v, s.cls, s.one, s.lanes, s.bridge, s.round, s.name); w.dual, w.med = s.dual, s.med; return w

class Grid:
    def __init__(s, c): s.c, s.d = c, collections.defaultdict(list)
    def add(s, p, x): s.d[int(p[0] // s.c), int(p[1] // s.c)].append(x)
    def near(s, p, r=1):
        a, b = int(p[0] // s.c), int(p[1] // s.c)
        for i in range(a - r, a + r + 1):
            for j in range(b - r, b + r + 1): yield from s.d.get((i, j), ())
    def box(s, p, q, x):
        for i in range(int(min(p[0], q[0]) // s.c), int(max(p[0], q[0]) // s.c) + 1):
            for j in range(int(min(p[1], q[1]) // s.c), int(max(p[1], q[1]) // s.c) + 1): s.d[i, j].append(x)

# ---------- reading ----------
def names_of(t):
    en = t.get('name:en') or t.get('int_name') or t.get('name') or t.get('ref')
    if not en: return None
    return (en, t.get('name:gu') or (t.get('name') if any('\u0a80' <= c <= '\u0aff' for c in t.get('name', '')) else en), t.get('name:hi') or (t.get('name') if any('\u0900' <= c <= '\u097f' for c in t.get('name', '')) else en))

def road_class(t):
    h = t.get('highway', '')
    if t.get('area') == 'yes' or t.get('access') in ('private', 'no') or t.get('motor_vehicle') == 'no': return None
    base = h[:-5] if h.endswith('_link') else h
    if h == 'service': return 'lane' if t.get('name') and t.get('service') not in ('driveway', 'parking_aisle') else None
    c = FROM_OSM.get(base)
    if c and h.endswith('_link'): c = 'ring'
    if c == 'lane' and (num(t.get('width'), 9) < 4.5): c = 'pol'
    if c in ('lane', 'market') and t.get('lanes') and num(t['lanes'], 1) >= 4: c = 'main'
    return c

def read(path, center, size):
    data = json.load(open(path, encoding='utf-8')); els = data['elements']
    lat0, lon0 = center; ky = 110574.0 + 1118.0 * math.sin(math.radians(lat0)) ** 2; kx = 111320.0 * math.cos(math.radians(lat0)); half = size / 2
    P = lambda g: np.array([(g['lon'] - lon0) * kx, -(g['lat'] - lat0) * ky])
    V, ways, areas, marks, rails, rivers, sig = Vert(), [], [], [], [], [], []
    seen = set()
    for e in els:
        t = e.get('tags') or {}
        if (e['type'], e.get('id')) in seen: continue
        seen.add((e['type'], e.get('id')))
        if e['type'] == 'node':
            p = P(e)
            if t.get('highway') == 'traffic_signals': sig.append(p)
            elif t.get('name') and landmark_kind(t): marks.append((p, landmark_kind(t), names_of(t)))
            continue
        kind = area_kind(t)
        if e['type'] == 'relation':
            rings = join_rings([[P(g) for g in m['geometry'] if g] for m in e.get('members', []) if m.get('type') == 'way' and m.get('geometry') and m.get('role', 'outer') in ('outer', '')])
            holes = join_rings([[P(g) for g in m['geometry'] if g] for m in e.get('members', []) if m.get('type') == 'way' and m.get('geometry') and m.get('role') == 'inner'])
            if kind: areas += [(kind, r, holes) for r in rings]
            continue
        geo = [g for g in e.get('geometry') or [] if g]
        if len(geo) < 2: continue
        pts = [P(g) for g in geo]
        if t.get('railway') in ('rail', 'light_rail', 'subway') and t.get('tunnel') != 'yes': rails.append(pts); continue
        if t.get('waterway') in ('river', 'canal'): rivers.append((pts, num(t.get('width'), 60.0 if t['waterway'] == 'river' else 12.0))); continue
        if kind and np.linalg.norm(pts[0] - pts[-1]) < 1.0: areas.append((kind, pts, []))
        if landmark_kind(t) and t.get('name') and 'highway' not in t: marks.append((np.mean(pts, 0), landmark_kind(t), names_of(t)))
        c = road_class(t) if 'highway' in t else None
        if not c: continue
        rnd = t.get('junction') in ('roundabout', 'circular'); ow = t.get('oneway')
        one = rnd or ow in ('yes', '1', 'true', '-1') or t.get('highway', '').startswith('motorway') and ow != 'no'
        if ow == '-1': geo = geo[::-1]; pts = pts[::-1]
        n = num(t.get('lanes')); per = LANES[c] if not n else max(1, int(n if one else n // 2))
        ids = [V.get((round(g['lat'], 7), round(g['lon'], 7)), p) for g, p in zip(geo, pts)]
        ids = [a for i, a in enumerate(ids) if i == 0 or a != ids[i - 1]]
        # clip: keep the runs of points inside the square, cutting the crossing segments at its edge
        run = []
        for i in range(len(ids) - 1):
            cut = clip(V.p[ids[i]], V.p[ids[i + 1]], half)
            if cut is None:
                if len(run) > 1: ways.append(Way(run, c, one, min(per, 3), t.get('bridge', 'no') != 'no', rnd, names_of(t)))
                run = []; continue
            a, b, a_in, b_in = cut
            if not run: run = [ids[i] if a_in else V.new(a)]
            run.append(ids[i + 1] if b_in else V.new(b))
            if not b_in: ways.append(Way(run, c, one, min(per, 3), t.get('bridge', 'no') != 'no', rnd, names_of(t))); run = []
        if len(run) > 1: ways.append(Way(run, c, one, min(per, 3), t.get('bridge', 'no') != 'no', rnd, names_of(t)))
    return V, ways, areas, marks, rails, rivers, sig, half

def clip(a, b, h):
    t0, t1, d = 0.0, 1.0, b - a
    for k in (0, 1):
        for s in (-1, 1):
            den, dist = d[k] * s, h - a[k] * s
            if abs(den) < 1e-12:
                if dist < 0: return None
            elif den > 0: t1 = min(t1, dist / den)
            else: t0 = max(t0, dist / den)
    return None if t0 >= t1 else (a + d * t0, a + d * t1, t0 == 0.0, t1 == 1.0)

def area_kind(t):
    if t.get('natural') == 'water' or t.get('waterway') == 'riverbank' or t.get('landuse') in ('reservoir', 'basin'): return 'water'
    if t.get('leisure') in ('park', 'garden', 'pitch', 'stadium', 'golf_course') or t.get('landuse') in ('grass', 'recreation_ground', 'forest', 'village_green', 'farmland') or t.get('natural') in ('wood', 'scrub'): return 'park'
    if t.get('landuse') == 'retail' or t.get('amenity') == 'marketplace': return 'market'
    if t.get('landuse') == 'commercial': return 'commercial'
    if t.get('landuse') == 'railway': return 'rail'
    if t.get('landuse') == 'residential': return 'pol' if 'pol' in str(t.get('name', '')).lower().split() or t.get('residential') == 'urban_village' else 'residential'
    if t.get('landuse') == 'industrial': return 'suburb'
    return None

def landmark_kind(t):
    if t.get('historic') in ('monument', 'fort', 'city_gate', 'memorial', 'mosque', 'temple', 'tomb', 'ruins') : return 'historic'
    if t.get('railway') == 'station' or t.get('public_transport') == 'station' or t.get('amenity') == 'bus_station': return 'station'
    if t.get('tourism') in ('attraction', 'museum'): return 'attraction'
    if t.get('amenity') == 'place_of_worship' and (t.get('wikidata') or t.get('wikipedia')): return 'worship'
    if t.get('leisure') in ('stadium',) or t.get('amenity') in ('university', 'hospital') and t.get('wikidata'): return 'public'
    if t.get('man_made') == 'bridge' or t.get('leisure') == 'park' and t.get('wikidata'): return 'attraction'
    return None

def join_rings(parts):
    out, parts = [], [p for p in parts if len(p) > 1]
    while parts:
        r = parts.pop()
        while np.linalg.norm(r[0] - r[-1]) > .5:
            for i, q in enumerate(parts):
                if np.linalg.norm(q[0] - r[-1]) < .5: r = r + q[1:]; parts.pop(i); break
                if np.linalg.norm(q[-1] - r[-1]) < .5: r = r + q[::-1][1:]; parts.pop(i); break
            else: break
        if len(r) > 3: out.append(r)          # an open ring (cut by the export box) is closed with a straight line
    return out

# ---------- cleaning ----------
def cross_at(p, q, a, b):
    r, s = q - p, b - a; den = r[0] * s[1] - r[1] * s[0]
    if abs(den) < 1e-9: return None
    w = a - p; t = (w[0] * s[1] - w[1] * s[0]) / den; u = (w[0] * r[1] - w[1] * r[0]) / den
    return (t, u) if 0 < t < 1 and 0 < u < 1 else None

def planarise(V, ways):
    """Shared vertex wherever two roads cross. Also closes 1.5 m gaps between a way's end and another road."""
    g = Grid(60.0); segs = []
    for wi, w in enumerate(ways):
        for i in range(len(w.v) - 1): segs.append((wi, i)); g.box(V.p[w.v[i]], V.p[w.v[i + 1]], len(segs) - 1)
    add = collections.defaultdict(list); n = 0; done = set()
    for cell in g.d.values():
        for x in range(len(cell)):
            for y in range(x + 1, len(cell)):
                a, b = cell[x], cell[y]
                if a == b or (min(a, b), max(a, b)) in done: continue
                done.add((min(a, b), max(a, b))); (wa, ia), (wb, ib) = segs[a], segs[b]
                ea, eb = (ways[wa].v[ia], ways[wa].v[ia + 1]), (ways[wb].v[ib], ways[wb].v[ib + 1])
                if set(ea) & set(eb): continue
                hit = cross_at(V.p[ea[0]], V.p[ea[1]], V.p[eb[0]], V.p[eb[1]])
                if hit:
                    m = V.new(V.p[ea[0]] + (V.p[ea[1]] - V.p[ea[0]]) * hit[0]); add[wa].append((ia + hit[0], m)); add[wb].append((ib + hit[1], m)); n += 1
                    if RANK[ways[wa].cls] >= RANK['ring'] and RANK[ways[wb].cls] >= RANK['ring']: V.sig.add(m)
                    continue
                for (w1, e1, w2, i2, e2) in ((wa, ea, wb, ib, eb), (wb, eb, wa, ia, ea)):
                    for v in e1:
                        tol = 1.5 if v in (ways[w1].v[0], ways[w1].v[-1]) else .3
                        p, q = V.p[e2[0]], V.p[e2[1]]; l2 = float((q - p) @ (q - p)) + 1e-9; t = float((V.p[v] - p) @ (q - p)) / l2
                        if 0 < t < 1 and np.linalg.norm(p + (q - p) * t - V.p[v]) < tol: add[w2].append((i2 + t, v))
    for wi, l in add.items():
        v, out, l = ways[wi].v, [], sorted(set(l)); k = 0
        for i, a in enumerate(v):
            out.append(a)
            while k < len(l) and l[k][0] < i + 1:
                if l[k][1] != out[-1]: out.append(l[k][1])
                k += 1
        ways[wi].v = [a for i, a in enumerate(out) if i == 0 or a != out[i - 1]]
    return n

def merge_dual(V, ways):
    """Two one-way carriageways side by side become one road with a median."""
    cand = [w for w in ways if w.one and not w.round and RANK[w.cls] >= RANK['ring']]
    for w in cand:                # even spacing, keeping shared vertices
        out = [w.v[0]]
        for a, b in zip(w.v, w.v[1:]):
            n = int(np.linalg.norm(V.p[b] - V.p[a]) // 12.0)
            out += [V.new(V.p[a] + (V.p[b] - V.p[a]) * k / (n + 1)) for k in range(1, n + 1)] + [b]
        w.v = out
    g = Grid(40.0); segs = []
    for wi, w in enumerate(cand):
        for a, b in zip(w.v, w.v[1:]): segs.append((wi, a, b)); g.box(V.p[a], V.p[b], len(segs) - 1)
    move, sep = {}, {}
    for wi, w in enumerate(cand):
        for i, v in enumerate(w.v):
            d = V.p[w.v[min(i + 1, len(w.v) - 1)]] - V.p[w.v[max(i - 1, 0)]]; d = d / (np.linalg.norm(d) + 1e-9); best = 30.0; hit = None
            for si in set(g.near(V.p[v])):
                wj, a, b = segs[si]
                if wj == wi or v in (a, b): continue
                s = V.p[b] - V.p[a]; l = np.linalg.norm(s)
                if l < .5 or float(s @ d) / l > -.86: continue
                t = min(1., max(0., float((V.p[v] - V.p[a]) @ s) / (l * l))); q = V.p[a] + s * t; r = q - V.p[v]; dist = np.linalg.norm(r)
                # left-hand traffic: the opposite carriageway lies to the right, which is (-d.y, d.x) with z pointing south
                if 4.0 < dist < best and abs(float(r @ d)) < 4.0 and float(r @ np.array([-d[1], d[0]])) > 0 and (cand[wj].cls == w.cls or cand[wj].name == w.name): best, hit = dist, q
            if hit is not None: move[v] = (V.p[v] + hit) / 2; sep[v] = best
    # greedy anchors, so that a long road never collapses into one point
    g2 = Grid(8.0); to = {}; anchors = []
    for w in cand:
        for v in w.v:
            if v not in move or v in to: continue
            p = move[v]; best = min(((float(np.linalg.norm(V.p[a] - p)), a) for a in g2.near(p)), default=(9e9, -1))
            if best[0] < 6.5: to[v] = best[1]; V.sig |= {best[1]} if v in V.sig else set()
            else: a = V.new(p); to[v] = a; g2.add(p, a); anchors.append(a); V.sig |= {a} if v in V.sig else set()
    n = 0
    for w in ways:
        ds = [sep[v] for v in w.v if v in sep]
        w.v = [to.get(v, v) for v in w.v]
        if w in cand and ds and len(ds) > .5 * len(w.v): w.dual, w.med = True, float(np.median(ds)); n += 1
    # a carriageway that jumps past an anchor of its partner is bent through it
    for w in cand:
        out = [w.v[0]]
        for a, b in zip(w.v, w.v[1:]):
            p, q = V.p[a], V.p[b]; l = np.linalg.norm(q - p); ins = []
            if l > 1:
                for c in {c for t in np.linspace(0, 1, int(l // 6) + 2) for c in g2.near(p + (q - p) * t)}:
                    if c in (a, b): continue
                    t = float((V.p[c] - p) @ (q - p)) / (l * l)
                    if 0 < t < 1 and np.linalg.norm(p + (q - p) * t - V.p[c]) < 3.5: ins.append((t, c))
            out += [c for _, c in sorted(ins)] + [b]
        w.v = out
    for w in ways: w.v = [a for i, a in enumerate(w.v) if i == 0 or a != w.v[i - 1]]
    ways[:] = [w for w in ways if len(w.v) > 1]
    return n

class E:
    __slots__ = ('a', 'b', 'mid', 'cls', 'f', 'r', 'lanes', 'med', 'bridge', 'round', 'name')     # f, r: open from a to b, from b to a

def to_graph(V, ways):
    """Smallest pieces first, doubles merged, then chains of equal pieces joined into edges between real junctions."""
    piece = {}
    for w in ways:
        for a, b in zip(w.v, w.v[1:]):
            if a == b: continue
            k = (min(a, b), max(a, b)); fwd = a < b; q = piece.get(k)
            if q is None: q = piece[k] = dict(f=False, r=False, cls=w.cls, lf=0, lr=0, med=0.0, bridge=w.bridge, round=w.round, name=w.name)
            if RANK[w.cls] > RANK[q['cls']]: q['cls'] = w.cls
            q['name'] = q['name'] or w.name; q['bridge'] |= w.bridge; q['round'] &= w.round
            if fwd or not w.one: q['f'] = True; q['lf'] = max(q['lf'], w.lanes)
            if not fwd or not w.one: q['r'] = True; q['lr'] = max(q['lr'], w.lanes)
            if w.dual: q['med'] = max(q['med'], w.med)
    adj = collections.defaultdict(set)
    for a, b in piece: adj[a].add(b); adj[b].add(a)
    def same(x, y, v):            # may pieces x and y, meeting at v, belong to one edge?
        p, q = piece[x], piece[y]
        if p['cls'] != q['cls'] or p['bridge'] != q['bridge'] or p['round'] != q['round'] or p['f'] + p['r'] != q['f'] + q['r']: return False
        if p['f'] and p['r']: return True
        into = (p['f'] and x[1] == v) or (p['r'] and x[0] == v); out = (q['f'] and y[0] == v) or (q['r'] and y[1] == v)
        into2 = (q['f'] and y[1] == v) or (q['r'] and y[0] == v); out2 = (p['f'] and x[0] == v) or (p['r'] and x[1] == v)
        return bool(into and out or into2 and out2)
    K = lambda a, b: (min(a, b), max(a, b))
    stop = {v for v, n in adj.items() if len(n) != 2 or v in V.sig or not same(K(v, min(n)), K(v, max(n)), v)}
    used, edges = set(), []
    def walk(v, w):
        path = [v, w]
        while path[-1] not in stop and path[-1] != v:
            n = [x for x in adj[path[-1]] if x != path[-2]]
            path.append(n[0])
        return path
    def emit(path):
        ps = [K(a, b) for a, b in zip(path, path[1:])]
        if any(p in used for p in ps): return
        used.update(ps); q = [piece[p] for p in ps]; e = E(); e.a, e.b, e.mid = path[0], path[-1], [V.p[x] for x in path[1:-1]]
        e.cls, e.bridge, e.round = q[0]['cls'], q[0]['bridge'], q[0]['round']; e.name = next((x['name'] for x in q if x['name']), None)
        go = path[0] < path[1]; e.f, e.r = (q[0]['f'], q[0]['r']) if go else (q[0]['r'], q[0]['f'])
        e.lanes = max(1, max(max(x['lf'], x['lr']) for x in q)); meds = [x['med'] for x in q if x['med'] > 0]
        e.med = float(np.median(meds)) if meds and e.f and e.r else 0.0; edges.append(e)
    for v in list(stop):
        for w in sorted(adj[v]):
            if K(v, w) not in used: emit(walk(v, w))
    for k in list(piece):         # closed loops without any junction
        if k not in used: emit(walk(*k))
    return edges

def length(V, e): p = [V.p[e.a]] + e.mid + [V.p[e.b]]; return float(sum(np.linalg.norm(b - a) for a, b in zip(p, p[1:])))

def degree(edges):
    d = collections.defaultdict(list)
    for e in edges: d[e.a].append(e); d[e.b].append(e)
    return d

def contract(V, edges, short):
    """Junctions a few metres apart, and small roundabouts, become one junction."""
    root = {}
    def find(v):
        while v in root: v = root[v]
        return v
    n = 0; weight = collections.Counter()
    ring = collections.defaultdict(list)
    for e in edges:
        if e.round: ring[find(e.a)].append(e)
    for e in sorted(edges, key=lambda e: length(V, e)):
        l = length(V, e); a, b = find(e.a), find(e.b)
        deg = degree(edges) if n == 0 and not weight else None
        if deg is not None: D = deg
        if l > (short if not e.round else 16.0) or a == b: continue
        if len(D[e.a]) < 3 and len(D[e.b]) < 3 and not e.round: continue      # a real short street end, not a doubled junction
        wa, wb = weight[a] + 1, weight[b] + 1; m = V.new((V.p[a] * wa + V.p[b] * wb) / (wa + wb)); weight[m] = wa + wb; root[a] = root[b] = m; n += 1
        if a in V.sig or b in V.sig: V.sig.add(m)
    out, best = [], {}
    for e in edges:
        e.a, e.b = find(e.a), find(e.b); l = length(V, e)
        if e.a == e.b and l < 70.0: continue
        k = (min(e.a, e.b), max(e.a, e.b), int(l / 12.0)) if e.a != e.b else None
        if k and k in best:       # two copies of the same street
            o = best[k]; mo = o.mid[len(o.mid) // 2] if o.mid else (V.p[o.a] + V.p[o.b]) / 2; me = e.mid[len(e.mid) // 2] if e.mid else (V.p[e.a] + V.p[e.b]) / 2
            if np.linalg.norm(mo - me) < 9.0:
                same = o.a == e.a; o.f |= e.f if same else e.r; o.r |= e.r if same else e.f; continue
        if k: best[k] = e
        out.append(e)
    edges[:] = out
    return n

def simplify(p, tol):
    if len(p) < 3: return p
    a, b = p[0], p[-1]; d = b - a; l = np.linalg.norm(d); q = np.array(p[1:-1]) - a
    dist = np.abs(q[:, 0] * d[1] - q[:, 1] * d[0]) / l if l > 1e-6 else np.linalg.norm(q, axis=1)
    i = int(np.argmax(dist))
    return [a, b] if dist[i] <= tol else simplify(p[:i + 2], tol)[:-1] + simplify(p[i + 1:], tol)

def reachable(V, edges):
    """Keeps the largest part where every directed street reaches every other with the game's own turn rules."""
    while True:
        D = degree(edges); st = {}; idx = []
        for e in edges:
            for f in (True, False):
                if e.f if f else e.r: st[id(e), f] = len(idx); idx.append((e, f))
        nxt = [[] for _ in idx]; back = [[] for _ in idx]
        for i, (e, f) in enumerate(idx):
            v = e.b if f else e.a; arms = D[v]
            for o in arms:
                for g in (True, False):
                    j = st.get((id(o), g))
                    if j is None or (o.a if g else o.b) != v: continue
                    if o is e and g != f and len(arms) > 1: continue            # no U-turn except at a dead end
                    if o is e and g == f and e.a != e.b: continue
                    nxt[i].append(j); back[j].append(i)
        order, mark = [], [False] * len(idx)
        for s in range(len(idx)):
            if mark[s]: continue
            stack = [(s, iter(nxt[s]))]; mark[s] = True
            while stack:
                for j in stack[-1][1]:
                    if not mark[j]: mark[j] = True; stack.append((j, iter(nxt[j]))); break
                else: order.append(stack.pop()[0])
        comp = [-1] * len(idx); sizes = []
        for s in reversed(order):
            if comp[s] >= 0: continue
            c = len(sizes); comp[s] = c; todo = [s]; tot = 0.0
            while todo:
                i = todo.pop(); tot += length(V, idx[i][0])
                for j in back[i]:
                    if comp[j] < 0: comp[j] = c; todo.append(j)
            sizes.append(tot)
        if not sizes: return
        big = int(np.argmax(sizes)); ch = False; keep = []
        for e in edges:
            f = e.f and comp[st[id(e), True]] == big; r = e.r and comp[st[id(e), False]] == big
            if (f, r) != (e.f, e.r): ch = True
            e.f, e.r = f, r
            if f or r: keep.append(e)
        edges[:] = keep
        if not ch: return

# ---------- writing ----------
def tres_array(kind, vals, fmt='{:g}'):
    return f'{kind}(' + ', '.join(fmt.format(v) for v in vals) + ')'

def inside(poly, x, y):
    p = np.array(poly); q = np.roll(p, -1, 0); r = np.zeros(x.shape, bool)
    for (x0, y0), (x1, y1) in zip(p, q):
        if y0 == y1: continue
        r ^= ((y0 > y) != (y1 > y)) & (x < (x1 - x0) * (y - y0) / (y1 - y0) + x0)
    return r

def buffer_line(pts, w):
    p = [np.asarray(q) for q in pts]; L, R = [], []
    for i in range(len(p)):
        d = p[min(i + 1, len(p) - 1)] - p[max(i - 1, 0)]; d = d / (np.linalg.norm(d) + 1e-9); n = np.array([-d[1], d[0]]) * w / 2; L.append(p[i] + n); R.append(p[i] - n)
    return L + R[::-1]

def clip_poly(p, h):
    for k, s in ((0, 1), (0, -1), (1, 1), (1, -1)):
        out = []
        for a, b in zip(p, p[1:] + p[:1]):
            ia, ib = a[k] * s <= h, b[k] * s <= h
            if ia: out.append(a)
            if ia != ib: out.append(a + (b - a) * ((h * s - a[k]) / (b[k] - a[k])))
        p = out
        if len(p) < 3: return []
    return p

def leftovers(nodes, out):
    """Edges that still cross without a junction after all cleaning. Should be zero or a handful."""
    g = Grid(60.0); segs = []; bad = set()
    for x, y, mid, _ in out:
        l = [nodes[x]] + mid + [nodes[y]]
        for p, q in zip(l, l[1:]): segs.append((x, y, p, q)); g.box(p, q, len(segs) - 1)
    for c in g.d.values():
        for i in range(len(c)):
            for j in range(i + 1, len(c)):
                a, b = segs[c[i]], segs[c[j]]
                if not {a[0], a[1]} & {b[0], b[1]} and cross_at(a[2], a[3], b[2], b[3]): bad.add((min(c[i], c[j]), max(c[i], c[j])))
    return len(bad)

def main():
    ap = argparse.ArgumentParser(); ap.add_argument('src'); ap.add_argument('--id', required=True); ap.add_argument('--center', required=True); ap.add_argument('--size', type=float, default=6000)
    ap.add_argument('--out', required=True); ap.add_argument('--credit', default='© OpenStreetMap contributors'); ap.add_argument('--piece', type=float, default=130.0); a = ap.parse_args()
    sys.setrecursionlimit(20000)
    V, ways, areas, marks, rails, rivers, sig, half = read(a.src, [float(x) for x in a.center.split(',')], a.size)
    if not ways: sys.exit('No drivable roads in this file. Was it exported with "out geom;" and highway ways?')
    rep = [f'source ways {len(ways)}']
    rep.append(f'crossings without a shared node turned into junctions: {planarise(V, ways)}')
    # real signal nodes mark the nearest road vertex
    g = Grid(30.0)
    for w in ways:
        for v in w.v: g.add(V.p[v], v)
    for p in sig:
        b = min(((float(np.linalg.norm(V.p[v] - p)), v) for v in set(g.near(p))), default=(99, 0))
        if b[0] < 15: V.sig.add(b[1])
    rep.append(f'one-way carriageways merged into divided roads: {merge_dual(V, ways)}')
    edges = to_graph(V, ways)
    D = degree(edges)
    for v in list(V.sig):         # a signal standing on a stop line belongs to the junction it guards
        if len(D.get(v, ())) == 2:
            for e in D[v]:
                o = e.b if e.a == v else e.a
                if len(D[o]) > 2 and length(V, e) < 45: V.sig.add(o); V.sig.discard(v)
    rep.append(f'junctions merged: {contract(V, edges, 14.0)}')
    for _ in range(2):            # short dead ends are driveways, not streets
        D = degree(edges); edges = [e for e in edges if not (min(len(D[e.a]), len(D[e.b])) == 1 and length(V, e) < 28.0)]
    before = sum(length(V, e) for e in edges); reachable(V, edges); after = sum(length(V, e) for e in edges)
    rep.append(f'road length {after/1000:.1f} km, dropped because unreachable {(before-after)/1000:.1f} km')
    # joints left by dropped arms disappear, then lines are smoothed and cut into pieces
    D = degree(edges)
    for v in list(D):
        if len(D[v]) != 2 or v in V.sig: continue
        e, o = D[v]
        if e is o or e.a == e.b or o.a == o.b or (e.cls, e.bridge, e.round) != (o.cls, o.bridge, o.round) or (e.f and e.r) != (o.f and o.r): continue
        if e.b != v: e.a, e.b, e.f, e.r, e.mid = e.b, e.a, e.r, e.f, e.mid[::-1]
        if o.a != v: o.a, o.b, o.f, o.r, o.mid = o.b, o.a, o.r, o.f, o.mid[::-1]
        if (e.f, e.r) != (o.f, o.r) or o.b == e.a: continue
        e.mid = e.mid + [V.p[v]] + o.mid; far = o.b; e.b = far; edges.remove(o); D[far] = [e if x is o else x for x in D[far]]; D[v] = []
        e.lanes = max(e.lanes, o.lanes); e.med = max(e.med, o.med); e.name = e.name or o.name
    nodes, nid, flags, out = [], {}, [], []
    D = degree(edges)
    def node(v):
        if v not in nid:
            nid[v] = len(nodes); nodes.append(V.p[v]); arms = D[v]; major = sum(RANK[e.cls] >= RANK['ring'] for e in arms)
            flags.append(SIGNAL if len(arms) > 2 and (v in V.sig and major >= 2) and not any(e.round for e in arms) else 0)
        return nid[v]
    for e in edges:
        p = [V.p[e.a]] + e.mid + [V.p[e.b]]
        for _ in range(3 if e.med > 0 else 1): p = [p[0]] + [(p[i - 1] + 2 * p[i] + p[i + 1]) / 4 for i in range(1, len(p) - 1)] + [p[-1]]
        p = simplify(p, .6); q = [p[0]]
        for x in p[1:-1]:
            if np.linalg.norm(x - q[-1]) > 4.0 and np.linalg.norm(x - p[-1]) > 4.0: q.append(x)
        p = q + [p[-1]]; L = sum(np.linalg.norm(y - x) for x, y in zip(p, p[1:])); n = max(1, math.ceil(L / a.piece - .15)); a0 = node(e.a); want = L / n; acc = 0.0; cur = []
        if e.a == e.b and n < 3: n, want = 3, L / 3
        for x, y in zip(p, p[1:]):
            l = np.linalg.norm(y - x); at = 0.0
            while n > 1 and acc + (l - at) >= want and l - at > 1e-6:
                at += want - acc; c = x + (y - x) * min(1.0, at / l); n -= 1; acc = 0.0; j = len(nodes); nodes.append(c); flags.append(JOINT)
                cur = [m for m in cur if np.linalg.norm(m - c) > 4.0]; out.append((a0, j, cur, e)); a0, cur = j, []
            acc += l - at
            if (not cur or np.linalg.norm(y - cur[-1]) > 4.0) and np.linalg.norm(y - nodes[a0]) > 4.0: cur.append(y)
        cur = [m for m in cur if np.linalg.norm(m - p[-1]) > 4.0]; out.append((a0, node(e.b), cur, e))
    water = []
    lakes = [r for k, r, h in areas if k == 'water']
    for pts_, w in rivers:        # a river line only counts where no river area is mapped
        if not any(inside(r, np.array([pts_[len(pts_) // 2][0]]), np.array([pts_[len(pts_) // 2][1]]))[0] for r in lakes): lakes.append(buffer_line(pts_, w))
    for r in lakes:
        r = clip_poly([np.asarray(q) for q in (r[:-1] if np.linalg.norm(np.asarray(r[0]) - r[-1]) < .5 else r)], half + 60.0)
        if len(r) < 3: continue
        i = len(r) // 2; r = simplify(r[:i + 1], 1.5)[:-1] + simplify(r[i:] + r[:1], 1.5)[:-1]
        area = abs(sum(p[0] * q[1] - p[1] * q[0] for p, q in zip(r, r[1:] + r[:1]))) / 2
        if area < 900: continue
        water.append(r)
    over_water = lambda line: any(inside(r, np.array([x]), np.array([y]))[0] for r in water for x, y in [(line[k] + line[k + 1]) / 2 for k in range(len(line) - 1)])
    # attributes
    names, ni = [], {}
    ea, eb, cl, fl, ln, md, nm, start, pts = [], [], [], [], [], [], [], [0], []
    for (x, y, mid, e) in out:
        rev = not e.f
        if rev: x, y, mid = y, x, mid[::-1]
        c = e.cls; lanes = min(max(e.lanes, 1), 3)
        med = 0.0
        if e.med > 0: lanes = max(lanes, 2) if RANK[c] >= RANK['main'] else lanes; med = min(6.0, max(1.2, e.med - lanes * LANE_W[c] - 1.0))
        ea.append(x); eb.append(y); cl.append(CLASSES.index(c)); fl.append((0 if e.f and e.r else ONEWAY) | (BRIDGE if e.bridge and over_water([nodes[x]] + mid + [nodes[y]]) else 0) | (ROUND if e.round else 0)); ln.append(lanes); md.append(round(med * 10))
        if e.name and e.name not in ni: ni[e.name] = len(names); names.append(e.name)
        nm.append(ni[e.name] if e.name else -1); pts += [c for m in mid for c in m]; start.append(len(pts) // 2)
    # land use picture
    N = int(math.ceil(2 * half / CELL)); land = np.zeros((N, N), np.uint8); cy, cx = (np.mgrid[0:N, 0:N] + .5) * CELL - half
    def paint(kind, poly, holes=()):
        p = np.array(poly); lo, hi = p.min(0), p.max(0); i0, j0 = [max(0, int((v + half) // CELL)) for v in lo]; i1, j1 = [min(N, int((v + half) // CELL) + 1) for v in hi]
        if i1 <= i0 or j1 <= j0: return
        s = np.s_[j0:j1, i0:i1]; m = inside(poly, cx[s], cy[s])
        for h in holes: m &= ~inside(h, cx[s], cy[s])
        land[s][m] = LAND[kind]
    for kind in ('residential', 'suburb', 'pol', 'commercial', 'market', 'rail', 'park'):
        for k, r, h in areas:
            if k == kind: paint(k, r, h)
    for r in rails: paint('rail', buffer_line(r, 14.0))
    for r in water: paint('water', r)
    ml = [m for m in marks if abs(m[0][0]) < half and abs(m[0][1]) < half]
    os.makedirs(a.out, exist_ok=True); s = lambda t: '"' + str(t).replace('\\', '').replace('"', "'").replace('\n', ' ') + '"'
    f2 = lambda l: tres_array('PackedVector2Array', l, '{:.2f}'); i32 = lambda l: tres_array('PackedInt32Array', l); by = lambda l: tres_array('PackedByteArray', l)
    body = ['[gd_resource type="Resource" script_class="RoadNet" format=3]', '', '[ext_resource type="Script" path="res://world/road_net.gd" id="1"]', '', '[resource]', 'script = ExtResource("1")',
        f'id = &"{a.id}"', f'credit = {s(a.credit)}', f'half_size = {half:g}', 'class_names = PackedStringArray(' + ', '.join(s(c) for c in CLASSES) + ')', 'class_lane_w = ' + tres_array('PackedFloat32Array', [LANE_W[c] for c in CLASSES]),
        'node_pos = ' + f2([c for p in nodes for c in p]), 'node_flags = ' + by(flags), 'edge_a = ' + i32(ea), 'edge_b = ' + i32(eb), 'edge_class = ' + by(cl), 'edge_flags = ' + by(fl), 'edge_lanes = ' + by(ln), 'edge_median_dm = ' + by(md),
        'edge_name = ' + i32(nm), 'edge_start = ' + i32(start), 'points = ' + f2(pts), 'names = Array[PackedStringArray]([' + ', '.join('PackedStringArray(' + ', '.join(s(q) for q in n) + ')' for n in names) + '])',
        f'land_cell = {CELL:g}', f'land_width = {N}', 'land = ' + by(land.ravel().tolist()), 'water = Array[PackedVector2Array]([' + ', '.join(f2([c for p in r for c in p]) for r in water) + '])',
        'landmarks = Array[Dictionary]([' + ', '.join('{"pos": Vector2(%.1f, %.1f), "kind": %s, "name": PackedStringArray(%s)}' % (p[0], p[1], s(k), ', '.join(s(q) for q in n)) for p, k, n in ml) + '])', '']
    path = os.path.join(a.out, a.id + '_net.tres'); open(path, 'w', encoding='utf-8').write('\n'.join(body))
    deg = collections.Counter(); 
    for x in ea + eb: deg[x] += 1
    rep.append(f'crossings left without a junction: {leftovers(nodes, out)}')
    rep += [f'nodes {len(nodes)} (joints {sum(f == JOINT for f in flags)}, signals {sum(f == SIGNAL for f in flags)}, dead ends {sum(v == 1 for v in deg.values())}, most arms {max(deg.values())})', f'edges {len(ea)}, shape points {len(pts)//2}, divided {sum(m > 0 for m in md)}, one-way {sum(f & 1 for f in fl)}, bridge {sum((f & 2) > 0 for f in fl)}',
            f'names {len(names)}, landmarks {len(ml)}, water areas {len(water)}, file {os.path.getsize(path)//1024} KB', a.credit + (', Open Database License 1.0' if 'OpenStreetMap' in a.credit else '')]
    open(os.path.join(a.out, a.id + '_report.txt'), 'w', encoding='utf-8').write('\n'.join(rep) + '\n'); print('\n'.join(rep))
if __name__ == '__main__': main()
