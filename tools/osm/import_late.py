#!/usr/bin/env python3
"""Streets that join a finished city pack later. (c) OpenStreetMap contributors, ODbL 1.0.

  python3 tools/osm/import_late.py tools/osm/zones/ahmedabad_old_city.json <extract.osm.pbf> [--plan plan.png] [--cache file.json]

The plan file names places a street goes through (`via`, local metres of the city pack); the shape between them is the
shortest way along the streets OSM has, so every bend is measured. `back` is the other carriageway of a dual road.
Writes <plan>.built.json, which apply_extra.py puts into the pack. Same extract and plan, same result.
"""
import argparse, heapq, json, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import import_city as ic
from import_city import dist, length, project


class Streets:
    """The OSM streets as a graph of points."""
    def __init__(self, data, frame, kinds, also):
        self.at, self.near = {}, {}
        for i, r in data['roads'].items():
            if r['tags']['highway'].replace('_link', '') not in kinds and i not in also: continue
            p = [(q[2], frame.xz(q)) for q in r['pts']]
            for (a, pa), (b, pb) in zip(p, p[1:]):
                self.at[a], self.at[b] = pa, pb; d = dist(pa, pb)
                self.near.setdefault(a, []).append((b, d)); self.near.setdefault(b, []).append((a, d))

    def nearest(self, q): return min(self.at, key=lambda n: (dist(self.at[n], q), n))

    def way(self, a, b):
        best, prev, todo = {a: 0.0}, {}, [(0.0, a)]
        while todo:
            d, n = heapq.heappop(todo)
            if n == b: break
            if d > best[n]: continue
            for m, l in self.near[n]:
                if d + l < best.get(m, 1e9) - 1e-9: best[m] = d + l; prev[m] = n; heapq.heappush(todo, (d + l, m))
        if b not in best: sys.exit(f'no way from {self.at[a]} to {self.at[b]}')
        out = [b]
        while out[-1] != a: out.append(prev[out[-1]])
        return [self.at[n] for n in reversed(out)], best[b]

    def line(self, name, via):
        out = []; ids = [self.nearest(q) for q in via]
        for q, n in zip(via, ids):
            if dist(q, self.at[n]) > 12: sys.exit(f'{name}: nothing within 12 m of {q}, nearest is {self.at[n]}')
        for a, b, qa, qb in zip(ids, ids[1:], via, via[1:]):
            p, l = self.way(a, b)
            if l > 1.6 * dist(qa, qb) + 40: sys.exit(f'{name}: {qa} to {qb} is {l:.0f} m by road')
            out += p if not out else p[1:]
        return out


def main():
    ap = argparse.ArgumentParser(); ap.add_argument('plan_file'); ap.add_argument('pbf'); ap.add_argument('--plan'); ap.add_argument('--cache'); a = ap.parse_args()
    cfg = json.load(open(a.plan_file)); city = json.load(open(os.path.join(os.path.dirname(a.plan_file), cfg['city'] + '.json')))
    if a.cache and os.path.exists(a.cache): data = json.load(open(a.cache))
    else:
        data = ic.read_extract(a.pbf, cfg['bbox'])
        if a.cache: json.dump(data, open(a.cache, 'w'))
    fr = ic.Frame(city['origin']['lat'], city['origin']['lon']); net = Streets(data, fr, cfg['kinds'], cfg.get('also', []))
    rules = {**city['rules'], **cfg['rules']}; classes = cfg['classes']
    fixed = {n: tuple(v['pos']) for n, v in city['extra']['nodes'].items()}
    lines, seps = {}, {}
    for r in cfg['roads']:
        l = net.line(r['id'], r['via'])
        if 'back' in r: l, seps[r['id']] = ic.merge(l, net.line(r['id'], r['back']))
        for end in ('from', 'to'):                 # a street that starts at a junction the pack already has
            if end in r: q = fixed[r[end]]; l = [q] + l if end == 'from' else l + [q]
        lines[r['id']] = l
    nodes = {}
    for n, d in cfg['nodes'].items():
        if 'pos' in d: nodes[n] = tuple(d['pos'])
        else:
            c = [ic.crossing(lines[d['at'][0]], lines[k]) for k in d['at'][1:]]
            nodes[n] = c[0][0] if c[0][1] == 0.0 else project(lines[d['at'][0]], c[0][0])[2]
        worst = max(project(lines[k], nodes[n])[0] for k in d['at'])
        if worst > d.get('snap', rules['snap_m']): sys.exit(f'{n}: a street misses the junction by {worst:.1f} m')
    allnodes = {**{n: {'at': [r['id'] for r in cfg['roads'] if n in (r.get('from'), r.get('to'))]} for n in fixed}, **cfg['nodes']}
    where = {**fixed, **nodes}
    out = []
    for r in cfg['roads']:
        c = classes[r['cls']]; line = lines[r['id']]; half = c['median'] / 2 + c['lanes'] * c['lane_w'] + c['shoulder']
        on = sorted((project(line, where[n])[1], n) for n, d in allnodes.items() if r['id'] in d['at'])
        if len(on) < 2: sys.exit(f'{r["id"]} needs a junction at both ends')
        path, total = [], 0.0; edges = []
        for (s0, na), (s1, nb) in zip(on, on[1:]):
            free = lambda n: allnodes[n].get('free', 9.0)
            part = [where[na]] + [q for q in (ic.at(line, s0 + (s1 - s0) * i / 400) for i in range(1, 400)) if dist(q, where[na]) > free(na) and dist(q, where[nb]) > free(nb)] + [where[nb]]
            for n, end in ((na, False), (nb, True)):
                if n not in r.get('lead', {}): continue

                deg, far = r['lead'][n]; q = (where[n][0] + math.cos(math.radians(deg)) * far, where[n][1] + math.sin(math.radians(deg)) * far)
                rest = [v for v in part[1:-1] if dist(v, where[n]) > far + 12]
                part = [part[0]] + rest + [q, where[n]] if end else [where[n], q] + rest + [part[-1]]
            part = ic.soften(part, max(half + c['pavement'] + 2.0, rules['bend_radius_m']), 200)
            edges.append(total); total += length(part); keep = ic.simplify(part, rules['simplify_m']); path.append(na)
            for i in range(len(keep) - 1):
                l = dist(keep[i], keep[i + 1])
                if i > 0: path.append(keep[i])
                for k in range(1, -(-int(l) // 60)): path.append(ic.lerp(keep[i], keep[i + 1], k / (-(-int(l) // 60))))
        path.append(on[-1][1]); edges.append(total); clear = lambda s, d: all(abs(s - e) > d for e in edges)
        every = cfg['breaker_every_m'].get(r['cls'], 0)
        breakers = [round(s, 1) for s in ic.frange(rules['breaker_from_m'], total, every) if clear(s, 26.0)] if every else []
        holes = []
        for k, s in enumerate(ic.frange(rules['pothole_from_m'], total, rules['pothole_every_m'])):
            if clear(s, 24.0) and all(abs(s - b) > 6 for b in breakers) and not any(abs(s - g) < 14 for g in r.get('no_holes', [])):
                x = c['median'] / 2 + c['lane_w'] * (0.35 + 0.3 * (k % 3) / 2); holes.append([round(s, 1), round(x if k % 2 else -x, 2), 0.40 + 0.05 * (k % 3)])
        out.append({'id': r['id'], 'cls': r['cls'], 'name_key': r['name'], 'path': [p if isinstance(p, str) else [round(p[0], 2), round(p[1], 2)] for p in path], 'breakers': breakers, 'potholes': holes, 'late': cfg['level'], '_len': total, '_on': [n for _, n in on], '_at': edges})

    flags = {}
    for n, d in allnodes.items():
        arms = [r for r in out for m in r['_on'] if m == n]; ranks = [classes[r['cls']]['rank'] for r in arms]
        o = {'pos': [round(v, 2) for v in where[n]], 'late': cfg['level']} if n in nodes else {}
        if d.get('signal'): o['signal'] = True
        if any(classes[r['cls']]['median'] > 0 for r in arms) and min(ranks) < 3 and not d.get('open') and len(arms) > 2: o['median_open'] = False
        # How far apart the streets leave: the corner builder needs about 45 degrees.
        dirs = []
        for r in out:
            for i, p in enumerate(r['path']):
                if p != n: continue
                for j in (i - 1, i + 1):
                    if 0 <= j < len(r['path']):
                        q = r['path'][j]; q = where[q] if isinstance(q, str) else q; dirs.append((round(math.degrees(math.atan2(q[1] - where[n][1], q[0] - where[n][0]))) % 360, r['id']))
        dirs.sort(); gaps = [(dirs[(i + 1) % len(dirs)][0] - dirs[i][0]) % 360 for i in range(len(dirs))]
        print(f'{n:9} {len(dirs)} arms  smallest angle {min(gaps) if len(dirs) > 1 else "-"}  {dirs}')
        if n in nodes: flags[n] = o
    res = {'note': 'Written by tools/osm/import_late.py from ' + os.path.basename(a.plan_file) + '. (c) OpenStreetMap contributors, ODbL 1.0', 'classes': classes, 'nodes': flags, 'node_flags': cfg.get('node_flags', {}),
           'roads': [{k: v for k, v in r.items() if k[0] != '_'} for r in out], 'building_mix': cfg['building_mix'], 'texts': cfg['texts'], **{k: [{**q, 'late': cfg['level']} for q in cfg.get(k, [])] for k in ('zones', 'monuments', 'landmarks')}}
    dst = a.plan_file.replace('.json', '.built.json'); json.dump(res, open(dst, 'w'), ensure_ascii=False, indent=1)
    for r in out: print(f'{r["id"]:12} {r["_len"]:6.0f} m  junctions at {[f"{n}:{s:.0f}" for n, s in zip(r["_on"], r["_at"])]}')
    print(f'{len(nodes)} junctions, {len(out)} streets, {sum(r["_len"] for r in out) / 1000:.2f} km, carriageways apart {({k: round(v, 1) for k, v in seps.items()})}, wrote {dst}')
    if a.plan: draw(cfg, data, fr, out, where, classes, a.plan)


def draw(cfg, data, fr, out, where, classes, png):
    import matplotlib; matplotlib.use('Agg'); import matplotlib.pyplot as plt
    fig, ax = plt.subplots(figsize=(17, 12))
    for b in data['buildings']: ax.fill(*zip(*[fr.xz(q) for q in b['pts']]), color='#e2ddcb')
    for r in data['roads'].values():
        if r['tags']['highway'] not in ('footway', 'steps', 'service'): ax.plot(*zip(*[fr.xz(q) for q in r['pts']]), lw=.8, color='#c33')
    for z in cfg.get('zones', []):
        q = [float(v) for v in z['rect'][6:-1].split(',')]; ax.add_patch(plt.Rectangle(q[:2], q[2], q[3], fill=False, ec='#080' if z['kind'] == 'open' else '#aaa'))
    for r in out:
        c = classes[r['cls']]; p = [where[q] if isinstance(q, str) else q for q in r['path']]
        ax.plot(*zip(*p), lw=(c['median'] + 2 * c['lanes'] * c['lane_w'] + 2 * c['shoulder']) * .62, color='#444', alpha=.45, solid_capstyle='round'); m = p[len(p) // 2]; ax.text(*m, r['id'], color='#00f', fontsize=9)
    for n, p in where.items(): ax.plot(*p, 'k.'); ax.text(p[0] + 8, p[1] - 8, n, fontsize=9)
    for m in cfg.get('monuments', []):
        if 'pos' in m: ax.plot(*m['pos'], 'm*', ms=12); ax.text(*m['pos'], m['type'], color='m')
    x0, z0, x1, z1 = cfg['view']; ax.set_xlim(x0, x1); ax.set_ylim(z1, z0); ax.set_aspect('equal'); ax.grid(alpha=.3)
    fig.text(.5, .01, '(c) OpenStreetMap contributors, ODbL', ha='center'); fig.tight_layout(); fig.savefig(png, dpi=80)


if __name__ == '__main__': main()
