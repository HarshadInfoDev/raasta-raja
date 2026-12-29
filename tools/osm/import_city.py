#!/usr/bin/env python3
"""Builds a city pack from OpenStreetMap data. (c) OpenStreetMap contributors, ODbL 1.0.

  python3 tools/osm/import_city.py tools/osm/zones/ahmedabad_zone1.json <extract.osm.pbf> [--plan plan.png] [--cache file.json]

Same extract and same zone file give the same pack, byte for byte: nothing here is random.
The zone file names the OSM ways that make up each street and says which streets meet. Every coordinate comes from
OSM. What OSM does not say (lanes, kerbs, signals, building style) follows the rules in `classes` and `rules` of the
zone file; README.md lists them. Needs: pip install osmium, and matplotlib for --plan.
"""
import argparse, json, math, os, sys

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
STEP = 3.0            # metres between samples while working on a line


# ---- reading ----

def read_extract(pbf, box):
    import osmium
    s, w, n, e = box

    class H(osmium.SimpleHandler):
        def __init__(self):
            super().__init__(); self.roads = {}; self.buildings = []; self.water = []; self.signals = []

        def node(self, o):
            if o.location.valid() and s <= o.location.lat <= n and w <= o.location.lon <= e and o.tags.get('highway') == 'traffic_signals':
                self.signals.append([o.location.lon, o.location.lat])

        def way(self, o):
            kind = 'road' if 'highway' in o.tags else 'building' if 'building' in o.tags else 'water' if o.tags.get('natural') == 'water' else None
            if kind is None: return
            p = [[q.lon, q.lat, q.ref] for q in o.nodes if q.location.valid()]
            if len(p) < 2 or not any(s <= q[1] <= n and w <= q[0] <= e for q in p): return
            r = {'tags': dict(o.tags), 'pts': p}
            if kind == 'road': self.roads[str(o.id)] = r
            elif kind == 'building': self.buildings.append(r)
            else: self.water.append(r)

    h = H(); h.apply_file(pbf, locations=True)
    return {'roads': h.roads, 'buildings': h.buildings, 'water': h.water, 'signals': h.signals}


class Frame:
    """Local metres, x east and z south, as the game uses them. Good to a few centimetres over a zone this small."""
    def __init__(self, lat, lon):
        self.lat, self.lon = lat, lon
        r = math.radians(lat)
        self.ky = 111132.92 - 559.82 * math.cos(2 * r) + 1.175 * math.cos(4 * r)
        self.kx = 111412.84 * math.cos(r) - 93.5 * math.cos(3 * r)

    def xz(self, p): return ((p[0] - self.lon) * self.kx, -(p[1] - self.lat) * self.ky)


# ---- lines ----

def dist(a, b): return math.hypot(a[0] - b[0], a[1] - b[1])
def lerp(a, b, t): return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
def length(p): return sum(dist(p[i], p[i + 1]) for i in range(len(p) - 1))


def project(line, q):
    """Nearest point of a polyline: (distance, station, point, interior?)."""
    best = (1e9, 0.0, line[0], False); s = 0.0
    for i in range(len(line) - 1):
        a, b = line[i], line[i + 1]; l = dist(a, b)
        if l < 1e-6: continue
        raw = ((q[0] - a[0]) * (b[0] - a[0]) + (q[1] - a[1]) * (b[1] - a[1])) / (l * l); t = min(1.0, max(0.0, raw))
        c = lerp(a, b, t); d = dist(c, q)
        if d < best[0]: best = (d, s + l * t, c, not ((i == 0 and raw < 0) or (i == len(line) - 2 and raw > 1)))
        s += l
    return best


def at(line, s):
    for i in range(len(line) - 1):
        l = dist(line[i], line[i + 1])
        if s <= l: return lerp(line[i], line[i + 1], max(s, 0.0) / max(l, 1e-9))
        s -= l
    return line[-1]


def resample(line, step=STEP):
    l = length(line); n = max(1, round(l / step))
    return [at(line, l * i / n) for i in range(n + 1)]


def chain(data, frame, ids, gap_ok):
    """Joins ways end to end, turning them round as needed. Gaps (a roundabout left out, say) must be allowed by name."""
    out = []
    for k, i in enumerate(ids):
        if str(i) not in data['roads']: sys.exit(f'way {i} is not in the extract')
        p = [frame.xz(q) for q in data['roads'][str(i)]['pts']]
        if k == 0:
            if len(ids) > 1:
                nxt = [frame.xz(q) for q in data['roads'][str(ids[1])]['pts']]
                if min(dist(p[0], nxt[0]), dist(p[0], nxt[-1])) < min(dist(p[-1], nxt[0]), dist(p[-1], nxt[-1])): p.reverse()
        else:
            # The next way may leave from the middle of this one: cut off what runs past the join.
            side = [e for e in ((project(out, p[0]), False), (project(out, p[-1]), True)) if e[0][0] < 0.5]
            if side:
                (_, st, _, _), turn = max(side, key=lambda e: e[0][1])
                if turn: p.reverse()
                keep, run = [out[0]], 0.0
                for u, v in zip(out, out[1:]):
                    run += dist(u, v)
                    if run < st - 0.01: keep.append(v)
                out = keep + [p[0]]
            elif dist(out[-1], p[-1]) < dist(out[-1], p[0]): p.reverse()
            g = dist(out[-1], p[0])
            if g > max(gap_ok, 0.5): sys.exit(f'ways {ids[k - 1]} and {i} are {g:.1f} m apart')
        out += p if not out or dist(out[-1], p[0]) > 0.01 else p[1:]
    return out


def merge(a, b):
    """Middle line of a dual carriageway, and the usual distance between its halves."""
    out = []; seps = []
    for q in resample(a):
        d, _, c, inside = project(b, q)
        if inside and d < 32.0: out.append(lerp(q, c, 0.5)); seps.append(d)
        else: out.append(q)
    seps.sort()
    return out, (seps[len(seps) // 2] if seps else 0.0)


def soften(line, radius, strength=60):
    """Rounds corners tighter than the given radius, which the kerbs could not follow. Ends stay put."""
    p = resample(line)
    for _ in range(strength):
        worst = False; q = p[:]
        for i in range(2, len(p) - 2):
            a, b, c = p[i - 2], p[i], p[i + 2]
            turn = abs(math.remainder(math.atan2(c[1] - b[1], c[0] - b[0]) - math.atan2(b[1] - a[1], b[0] - a[0]), math.tau))
            if turn > (dist(a, b) + dist(b, c)) * 0.5 / radius:
                worst = True
                for k in (i - 1, i, i + 1):
                    if 0 < k < len(p) - 1: q[k] = lerp(p[k], lerp(p[k - 1], p[k + 1], 0.5), 0.5)
        p = q
        if not worst: break
    return p


def simplify(p, tol):
    if len(p) < 3: return p
    best, k = 0.0, 0
    for i in range(1, len(p) - 1):
        d = project([p[0], p[-1]], p[i])[0]
        if d > best: best, k = d, i
    return [p[0], p[-1]] if best <= tol else simplify(p[:k + 1], tol)[:-1] + simplify(p[k:], tol)


def crossing(a, b):
    """Where two lines meet: a true crossing if there is one, otherwise the middle of their closest approach."""
    for i in range(len(a) - 1):
        for j in range(len(b) - 1):
            p, r = a[i], (a[i + 1][0] - a[i][0], a[i + 1][1] - a[i][1]); q, s = b[j], (b[j + 1][0] - b[j][0], b[j + 1][1] - b[j][1])
            den = r[0] * s[1] - r[1] * s[0]
            if abs(den) < 1e-9: continue
            t = ((q[0] - p[0]) * s[1] - (q[1] - p[1]) * s[0]) / den; u = ((q[0] - p[0]) * r[1] - (q[1] - p[1]) * r[0]) / den
            if 0 <= t <= 1 and 0 <= u <= 1: return lerp(a[i], a[i + 1], t), 0.0
    best = min(((*project(b, q)[:1], q, project(b, q)[2]) for q in resample(a, 1.0)), key=lambda x: x[0])
    return lerp(best[1], best[2], 0.5), best[0]


# ---- pack ----

def build(cfg, data):
    fr = Frame(cfg['origin']['lat'], cfg['origin']['lon'])
    lines, seps, log = {}, {}, []
    for r in cfg['roads']:
        a = chain(data, fr, r['ways'], r.get('gap', 0.0))
        if 'back' in r: a, seps[r['id']] = merge(a, chain(data, fr, r['back'], r.get('back_gap', 0.0)))
        lines[r['id']] = a

    # Junctions: where the first two streets cross, or the point of the first street nearest to the others. Where OSM
    # draws a roundabout or a square of short links, the middle of those ways.
    nodes = {}
    for name, n in cfg['nodes'].items():
        c = [crossing(lines[n['at'][0]], lines[k]) for k in n['at'][1:]]
        if 'centre' in n:
            q = [fr.xz(v) for w in n['centre'] for v in {v[2]: v for v in data['roads'][str(w)]['pts']}.values()]
            nodes[name] = (sum(v[0] for v in q) / len(q), sum(v[1] for v in q) / len(q))
        elif c[0][1] == 0.0: nodes[name] = c[0][0]
        else: nodes[name] = project(lines[n['at'][0]], c[0][0])[2]
        worst = max(project(lines[k], nodes[name])[0] for k in n['at'])
        if worst > n.get('snap', cfg['rules']['snap_m']): sys.exit(f'{name}: a street misses the junction by {worst:.1f} m')

    classes = {k: dict(v) for k, v in cfg['classes'].items()}
    for k, v in classes.items():           # measured medians
        ids = [r['id'] for r in cfg['roads'] if r['cls'] == k and r['id'] in seps]
        if v.pop('measure_median', False):
            sep = sum(seps[i] for i in ids) / len(ids); lo, hi = cfg['rules']['median_m']
            v['median'] = round(min(hi, max(lo, sep - cfg['rules']['carriageway_m'])), 1)
            log.append(f'{k}: carriageways {sep:.1f} m apart, median {v["median"]} m')

    roads = []
    for r in cfg['roads']:
        c = classes[r['cls']]; line = lines[r['id']]; half = c['median'] / 2 + c['lanes'] * c['lane_w'] + c['shoulder']
        on = sorted(((project(line, nodes[n])[1], n) for n in cfg['nodes'] if r['id'] in cfg['nodes'][n]['at']))
        if len(on) < 2: sys.exit(f'{r["id"]} needs a junction at both ends')
        path = []; drawn = []; free = lambda n: cfg['nodes'][n].get('free', 10.0)
        for (s0, a), (s1, b) in zip(on, on[1:]):
            part = [nodes[a]] + [q for q in (at(line, s0 + (s1 - s0) * i / 400) for i in range(1, 400)) if dist(q, nodes[a]) > free(a) and dist(q, nodes[b]) > free(b)] + [nodes[b]]
            # A street that leaves too close beside another gets a short lead away from the junction: the game's
            # corner builder needs roughly 45 degrees between neighbours.
            for n, end in ((a, False), (b, True)):
                if n not in r.get('lead', {}): continue
                deg, far = r['lead'][n]; q = (nodes[n][0] + math.cos(math.radians(deg)) * far, nodes[n][1] + math.sin(math.radians(deg)) * far)
                rest = [v for v in part[1:-1] if dist(v, nodes[n]) > far + 12]
                part = [part[0]] + rest + [q, nodes[n]] if end else [nodes[n], q] + rest + [part[-1]]
            part = soften(part, max(half + c['pavement'] + 2.0, cfg['rules']['bend_radius_m']))
            path.append(a); drawn += part
            keep = simplify(part, cfg['rules']['simplify_m'])
            for i in range(len(keep) - 1):       # extra points so that the spline stays on long straights
                l = dist(keep[i], keep[i + 1])
                if i > 0: path.append(keep[i])
                for k in range(1, math.ceil(l / 60.0)): path.append(lerp(keep[i], keep[i + 1], k / math.ceil(l / 60.0)))
        path.append(on[-1][1])
        total = length(drawn)
        edge = [project(drawn, nodes[n])[1] for _, n in on]
        clear = lambda s, d: all(abs(s - e) > d for e in edge)
        breakers = [s for s in frange(cfg['rules']['breaker_from_m'], total, cfg['rules']['breaker_every_m'][r['cls']]) if clear(s, 24.0)] if cfg['rules']['breaker_every_m'].get(r['cls']) else []
        holes = []
        for k, s in enumerate(frange(cfg['rules']['pothole_from_m'], total, cfg['rules']['pothole_every_m'])):
            if clear(s, 24.0) and all(abs(s - b) > 6 for b in breakers):
                x = c['median'] / 2 + c['lane_w'] * (0.35 + 0.3 * (k % 3) / 2)
                holes.append([round(s, 1), round(x if k % 2 else -x, 2), 0.40 + 0.05 * (k % 3)])
        roads.append({'id': r['id'], 'cls': r['cls'], 'name_key': r['name'], 'path': path, 'breakers': [round(b, 1) for b in breakers], 'potholes': holes, '_line': drawn, '_nodes': on})

    real = [fr.xz(q) for q in data['signals']]
    out_nodes = {}
    for name, n in cfg['nodes'].items():
        near = sum(dist(q, nodes[name]) < cfg['rules']['signal_radius_m'] for q in real)
        ranks = [classes[r['cls']]['rank'] for r in cfg['roads'] if r['id'] in n['at']]
        arms = sum(2 - (name in (R['_nodes'][0][1], R['_nodes'][-1][1])) for R in roads if R['id'] in n['at'])
        sig = near > 0 and arms > 2 and min(ranks) >= 3 or (arms >= 4 and min(ranks) >= 3)
        has_median = any(classes[r['cls']]['median'] > 0 for r in cfg['roads'] if r['id'] in n['at'])
        o = {'pos': nodes[name]}
        if sig: o['signal'] = True; log.append(f'{name}: signal ({"in OSM" if near else "by rule"})')
        if has_median and min(ranks) < 3 and not n.get('open', False): o['median_open'] = False
        out_nodes[name] = o
    return fr, out_nodes, classes, roads, log, lines


def frange(a, b, s):
    while a < b: yield a; a += s


def river(cfg, fr, data):
    """The western or eastern water line, whichever the zone file asks for, cut to the zone and simplified."""
    r = cfg['river']; big = max(data['water'], key=lambda w: length([fr.xz(q) for q in w['pts']]))
    p = [fr.xz(q) for q in big['pts']]; z0, z1 = r['z']
    def cut(z, side):
        xs = [a[0] + (b[0] - a[0]) * (z - a[1]) / (b[1] - a[1]) for a, b in zip(p, p[1:]) if (a[1] - z) * (b[1] - z) < 0]
        xs = [x for x in xs if abs(x) < 1500]
        return min(xs, key=lambda x: x * side) if xs else None
    zs = [z0 + (z1 - z0) * i / 40 for i in range(41)]
    near = [(cut(z, r['side']), z) for z in zs]; far = [abs(cut(z, -r['side']) - cut(z, r['side'])) for z in zs]
    # The embankment mesh wants the bank running with the land on the same hand as the demo pack.
    return simplify(near, 1.5), sum(far) / len(far)


def zones(cfg, fr, data):
    """What to build where, from how much of each square OSM shows as built over and how tall it is."""
    z = cfg['zones']; cell = z['cell_m']; x0, z0, x1, z1 = z['area']; grid = {}
    for b in data['buildings']:
        p = [fr.xz(q) for q in b['pts']]
        a = abs(sum(p[i][0] * p[i + 1][1] - p[i + 1][0] * p[i][1] for i in range(len(p) - 1))) / 2
        c = (sum(q[0] for q in p) / len(p), sum(q[1] for q in p) / len(p))
        if not (x0 <= c[0] < x1 and z0 <= c[1] < z1): continue
        k = (int((c[0] - x0) // cell), int((c[1] - z0) // cell)); g = grid.setdefault(k, [0.0, 0.0, 0.0])
        try: lv = float(b['tags'].get('building:levels', 0))
        except ValueError: lv = 0.0
        g[0] += a
        if lv > 0: g[1] += a; g[2] += a * lv
    out = [{'rect': f'Rect2({r[0]}, {r[1]}, {r[2] - r[0]}, {r[3] - r[1]})', 'kind': r[4], 'backdrop': r[5]} for r in z['fixed']]
    for i in range(math.ceil((x1 - x0) / cell)):
        for j in range(math.ceil((z1 - z0) / cell)):
            g = grid.get((i, j), [0, 0, 0]); cover = g[0] / cell ** 2; lv = g[2] / g[1] if g[1] else z['default_levels']
            kind = 'open' if cover < z['open_below'] else 'tall' if lv >= z['tall_from'] else 'mid' if lv >= z['mid_from'] else 'low'
            out.append({'rect': f'Rect2({x0 + i * cell}, {z0 + j * cell}, {cell}, {cell})', 'kind': kind, 'backdrop': 0 if kind == 'open' else max(2, round(lv))})
    return out


# ---- writing ----

class V(tuple): pass


def gd(x):
    if isinstance(x, V): return f'Vector2({x[0]:.2f}, {x[1]:.2f})'
    if isinstance(x, bool): return 'true' if x else 'false'
    if isinstance(x, int): return str(x)
    if isinstance(x, float): return repr(round(x, 3))
    if isinstance(x, str): return x if x.startswith('Rect2(') else '"' + x.replace('"', '\\"') + '"'
    if isinstance(x, (list, tuple)): return '[' + ', '.join(gd(i) for i in x) + ']'
    if isinstance(x, dict): return '{' + ', '.join(f'{gd(k)}: {gd(v)}' for k, v in x.items()) + '}'
    raise TypeError(x)


def write(cfg, res, bank, far, zone_list, out):
    fr, nodes, classes, roads, _, _ = res
    base = open(os.path.join(ROOT, 'game', 'world', 'packs', cfg['look_from'])).read().split('\n')
    keep = {l.split(' = ')[0]: l for l in base if l.split(' = ')[0] in cfg['look_fields']}
    for f in cfg['look_fields']:
        if f not in keep: sys.exit(f'{cfg["look_from"]} has no field {f}')
    reach = cfg['river']['land_reach']; dx, dz = cfg['river']['dir']
    f = lambda n, x: f'{n} = {gd(x)}'
    N = {k: {**v, 'pos': V(v['pos'])} for k, v in nodes.items()}
    R = [{k: ([V(p) if isinstance(p, tuple) else p for p in v] if k == 'path' else v) for k, v in r.items() if k[0] != '_'} for r in roads]
    lm = []
    for l in cfg['landmarks']:
        l = dict(l); p = l.pop('near', None)
        r = next(r for r in roads if r['id'] == l['road'])
        if p is not None:
            d, s, c, _ = project(r['_line'], fr.xz(p)); l['at'] = round(s, 1)
            if 'side' not in l:
                a, b = at(r['_line'], s - 2), at(r['_line'], s + 2); q = fr.xz(p)
                l['side'] = 1 if (b[0] - a[0]) * (q[1] - c[1]) - (b[1] - a[1]) * (q[0] - c[0]) > 0 else -1
        l['at'] = float(l['at']); lm.append(l)
    body = ['[gd_resource type="Resource" script_class="CityPack" format=3]', '',
            '; Street plan, water line and building density (c) OpenStreetMap contributors, Open Database License 1.0,',
            '; https://www.openstreetmap.org/copyright. Written by tools/osm/import_city.py, do not edit by hand.', '',
            '[ext_resource type="Script" path="res://world/city_pack.gd" id="1"]', f'[ext_resource type="CompressedTexture2DArray" path="{cfg["sign_sheet"]}" id="2"]', '',
            '[resource]', 'script = ExtResource("1")', f'id = &"{cfg["id"]}"', f('display_name_key', cfg['name_key']),
            f('place_texts', {k: dict(zip(('en', 'gu', 'hi'), t)) for k, t in cfg['texts'].items()}), 'languages = PackedStringArray("gu", "hi", "en")',
            f('road_classes', classes), f('nodes', N), 'roads = Array[Dictionary](' + gd(R) + ')', 'signal_times = Vector3(11, 2.5, 2)',
            'river = {"bank": PackedVector2Array(' + ', '.join(f'{x:.1f}, {z:.1f}' for x, z in bank) + f'), "water_dir": Vector2({dx * reach}, {dz * reach}), "water_y": -3.6, "far": {far / reach:.1f}' + '}',
            'zones = Array[Dictionary](' + gd(zone_list) + ')', 'default_zone = {"kind": "open", "backdrop": 0}', f('building_mix', cfg['building_mix']), 'landmarks = Array[Dictionary](' + gd(lm) + ')']
    body += [keep[k] for k in cfg['look_fields']]
    body += [f'max_traffic = {cfg["max_traffic"]}', f'cows = {cfg["cows"]}', f'crowd = {cfg["crowd"]}', f('spawn', cfg['spawn']), f'start_hour = {cfg["start_hour"]}', '']
    open(out, 'w').write('\n'.join(body))


def plan(cfg, data, res, bank, zone_list, png):
    import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
    fr, nodes, classes, roads, _, _ = res; fig, ax = plt.subplots(1, 2, figsize=(17, 11.5)); x0, z0, x1, z1 = cfg['zones']['area']
    for b in data['buildings']:
        p = [fr.xz(q) for q in b['pts']]
        if x0 < p[0][0] < x1 and z0 < p[0][1] < z1: ax[0].fill(*zip(*p), color='#e2ddcb')
    w = {'primary': 3, 'secondary': 2.4, 'tertiary': 1.6, 'residential': .8}
    for r in data['roads'].values():
        h = r['tags']['highway'].replace('_link', '')
        if h in w: ax[0].plot(*zip(*[fr.xz(q) for q in r['pts']]), lw=w[h], color={'primary': '#c33', 'secondary': '#e80', 'tertiary': '#36c'}.get(h, '#555'))
    for q in data['signals']: ax[0].plot(*fr.xz(q), 'g*', ms=8)
    col = {'low': '#efe7cf', 'mid': '#e6d3a8', 'tall': '#dbb98a', 'open': '#e3ecd8', 'river': '#dfeef0'}
    for q in reversed(zone_list):
        a = [float(v) for v in q['rect'][6:-1].split(',')]; ax[1].add_patch(plt.Rectangle(a[:2], a[2], a[3], color=col[q['kind']], lw=0))
    for r in roads:
        c = classes[r['cls']]; ax[1].plot(*zip(*r['_line']), lw=(c['median'] + 2 * c['lanes'] * c['lane_w']) / 3.4, color='#444', solid_capstyle='round')
    for n, v in nodes.items():
        ax[1].plot(*v['pos'], 'g*' if v.get('signal') else 'r.', ms=11 if v.get('signal') else 5); ax[1].text(v['pos'][0] + 6, v['pos'][1] - 6, n, fontsize=6)
    for a, t in zip(ax, ('OpenStreetMap, raw', 'City pack')):
        a.plot(*zip(*bank), color='#0aa', lw=2); a.set_xlim(x0, x1); a.set_ylim(z1, z0); a.set_aspect('equal'); a.set_title(t); a.grid(alpha=.25)
    fig.text(.5, .01, '(c) OpenStreetMap contributors, ODbL', ha='center'); fig.tight_layout(rect=(0, .02, 1, 1)); fig.savefig(png, dpi=85)


def main():
    ap = argparse.ArgumentParser(); ap.add_argument('zone'); ap.add_argument('pbf'); ap.add_argument('--plan'); ap.add_argument('--cache'); a = ap.parse_args()
    cfg = json.load(open(a.zone))
    if a.cache and os.path.exists(a.cache): data = json.load(open(a.cache))
    else:
        data = read_extract(a.pbf, cfg['bbox'])
        if a.cache: json.dump(data, open(a.cache, 'w'))
    res = build(cfg, data); fr, nodes, classes, roads, log, _ = res
    bank, far = river(cfg, fr, data); zl = zones(cfg, fr, data)
    out = os.path.join(ROOT, 'game', 'world', 'packs', cfg['id'] + '.tres'); write(cfg, res, bank, far, zl, out)
    for l in log: print(l)
    print(f'{len(nodes)} junctions, {len(roads)} streets, {sum(length(r["_line"]) for r in roads) / 1000:.2f} km, river {far:.0f} m wide, wrote {out}')
    if a.plan: plan(cfg, data, res, bank, zl, a.plan)


if __name__ == '__main__': main()
