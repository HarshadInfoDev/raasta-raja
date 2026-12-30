#!/usr/bin/env python3
"""Puts the `extra` part of a zone file into its city pack: things the engine needs or we added that the OSM import
does not give. Run it after import_city.py, or alone after changing `extra`. Running it twice changes nothing.

  python3 tools/osm/apply_extra.py tools/osm/zones/ahmedabad_zone1.json
"""
import json, os, re, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from import_city import gd, V, ROOT

cfg = json.load(open(sys.argv[1])); x = cfg['extra']
path = os.path.join(ROOT, 'game', 'world', 'packs', cfg['id'] + '.tres')
lines = open(path).read().split('\n')


def field(n): return next(i for i, l in enumerate(lines) if l.startswith(n + ' = '))
def vec(v): return V(v) if isinstance(v, list) and len(v) == 2 and all(isinstance(q, (int, float)) for q in v) else v


def entries(text):
    """Splits the inside of a Godot list or dictionary at its top level commas."""
    out, depth, cur, quoted = [], 0, '', False
    for c in text:
        if c == '"': quoted = not quoted
        if not quoted:
            depth += (c in '[{(') - (c in ']})')
            if c == ',' and depth == 0: out.append(cur.strip()); cur = ''; continue
        cur += c
    return out + ([cur.strip()] if cur.strip() else [])


def merge_dict(name, new):
    i = field(name); inner = lines[i].split(' = ', 1)[1].strip()[1:-1]
    have = {re.match(r'"([^"]+)"', e).group(1): e.split(':', 1)[1].strip() for e in entries(inner)}
    have.update({k: gd(v) for k, v in new.items()})
    lines[i] = f'{name} = {{' + ', '.join(f'"{k}": {v}' for k, v in have.items()) + '}'


def merge_list(name, new, front=False):
    i = field(name); inner = lines[i].split(' = ', 1)[1].strip(); inner = inner[inner.index('[', inner.index('(')) + 1:-2]
    new = [gd(v) for v in new]; key = lambda e: re.search(r'"(?:id|rect)": ("[^"]*"|Rect2\([^)]*\))', e).group(1)
    keep = [e for e in entries(inner) if key(e) not in {key(n) for n in new}]
    lines[i] = f'{name} = Array[Dictionary]([' + ', '.join(new + keep if front else keep + new) + '])'


def put(x, first):
    merge_dict('road_classes', x['classes'])
    merge_dict('nodes', {k: {**v, 'pos': V(v['pos'])} for k, v in x['nodes'].items()})
    i = field('nodes')
    for n, flags in x['node_flags'].items():
        for k, v in flags.items():
            m = re.search(r'"%s": \{[^}]*\}' % n, lines[i])
            if f'"{k}"' not in m.group(0): lines[i] = lines[i].replace(m.group(0), m.group(0)[:-1] + f', "{k}": {gd(v)}}}')
    merge_list('roads', [{**r, 'path': [vec(p) for p in r['path']], } for r in x['roads']])
    if 'zones' in x: merge_list('zones', x['zones'], front=first)
    if 'building_mix' in x: merge_dict('building_mix', x['building_mix'])
    merge_dict('place_texts', {k: dict(zip(('en', 'gu', 'hi'), t)) for k, t in x['texts'].items()})
    if 'river' in x:
        r = dict(x['river']); r['bridges'] = [{k: vec(v) for k, v in b.items()} for b in r['bridges']]
        merge_dict('river', r)


## Later additions, in the order of their `late` level: what import_late.py made of their plans.
more = [json.load(open(os.path.join(os.path.dirname(sys.argv[1]), f))) for f in cfg.get('additions', [])]
put(x, True)
for m in more: put(m, True)
sights = [m for q in [x] + more for m in q.get('monuments', [])]
text = 'monuments = Array[Dictionary](' + gd([{k: vec(v) if k != 'spots' else [V(q) for q in v] for k, v in m.items()} for m in sights]) + ')'
if any(l.startswith('monuments = ') for l in lines): lines[field('monuments')] = text
else: lines.insert(field('landmarks') + 1, text)
i = field('landmarks'); inner = lines[i].split(' = ', 1)[1].strip(); inner = inner[inner.index('[', inner.index('(')) + 1:-2]
marks = [e for e in entries(inner) if '"late"' not in e] + [gd(l) for m in more for l in m.get('landmarks', [])]
lines[i] = 'landmarks = Array[Dictionary]([' + ', '.join(marks) + '])'
open(path, 'w').write('\n'.join(lines))
print('wrote', path)
