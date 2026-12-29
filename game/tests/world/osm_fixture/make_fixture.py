#!/usr/bin/env python3
"""Writes two INVENTED files in Overpass `out geom` format. They describe no real place; they only have the awkward shapes that
real exports have. awkward.json is small, big.json is a 6 x 6 km made-up city for streaming tests."""
import json, math, os, sys
import numpy as np
H = os.path.dirname(os.path.abspath(__file__)); LAT, LON = 10.0, 20.0
ky, kx = 110574.0 + 1118.0 * math.sin(math.radians(LAT)) ** 2, 111320.0 * math.cos(math.radians(LAT))
class File:
    def __init__(s): s.e, s.i = [], 0
    def g(s, p): return dict(lat=round(LAT - p[1] / ky, 7), lon=round(LON + p[0] / kx, 7))
    def way(s, pts, **t): s.i += 1; s.e.append(dict(type='way', id=s.i, tags={k.replace('__', ':'): v for k, v in t.items()}, geometry=[s.g(p) for p in pts]))
    def node(s, p, **t): s.i += 1; s.e.append(dict(type='node', id=s.i, tags=t, **s.g(p)))
    def rel(s, rings, **t): s.i += 1; s.e.append(dict(type='relation', id=s.i, tags=t, members=[dict(type='way', role='outer', geometry=[s.g(p) for p in r]) for r in rings]))
    def save(s, f): json.dump(dict(version=0.6, generator='invented fixture, not map data', elements=s.e), open(os.path.join(H, f), 'w'), separators=(',', ':'))
def arc(c, r, a0, a1, n): return [(c[0] + r * math.cos(a0 + (a1 - a0) * i / n), c[1] + r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]

f = File()
# divided road as two one-ways, 14 m apart. North-bound keeps left (west). A cross street has a node on each carriageway.
f.way([(-7, 600), (-7, 300), (-7, 200), (-7, 0), (-7, -250), (-7, -600)], highway='primary', oneway='yes', name='Test Road', lanes='2')
f.way([(7, -600), (7, -250), (7, 0), (7, 200), (7, 300), (7, 600)], highway='primary', oneway='yes', name='Test Road', lanes='2')
f.way([(-500, 0), (-7, 0), (7, 0), (450, 0)], highway='secondary', name='Cross Street', name__gu='ક્રોસ શેરી', name__hi='क्रॉस गली')
f.node((0, 0), highway='traffic_signals')
# river between x = 460 and 640, bridge over it, streets beyond
f.rel([[(460, -700), (470, 0), (455, 700), (640, 700)], [(640, 700), (650, 0), (640, -700), (460, -700)]], natural='water', name='Test River')
f.way([(450, 0), (660, 0)], highway='secondary', bridge='yes', name='Test Bridge'); f.way([(660, 0), (800, 5)], highway='secondary', name='Cross Street')
f.way([(800, -300), (800, 5), (810, 300)], highway='tertiary', name='East Side')
f.way([(800, -300), (720, -310), (700, -150), (720, 0)], highway='residential')            # T on the approach, no shared node on the main way
# big roundabout with four entries, and a tiny one
ring = arc((-250, 300), 24, 0, -2 * math.pi, 16); ring[-1] = ring[0]
f.way(ring, highway='tertiary', junction='roundabout'); f.way([ring[0], (-100, 300), (-7, 300)], highway='tertiary', name='Circle Road')
f.way([ring[4], (-250, 150), (-250, 0)], highway='tertiary'); f.way([ring[8], (-420, 310), (-500, 0)], highway='tertiary'); f.way([ring[12], (-250, 600)], highway='residential')
t = arc((250, 300), 5, 0, -2 * math.pi, 8); t[-1] = t[0]; f.way(t, highway='residential', junction='roundabout'); f.way([(7, 300), t[4]], highway='residential', name='Small Circle Street'); f.way([t[0], (440, 300)], highway='residential'); f.way([t[2], (250, 0)], highway='residential')
# skewed five-arm junction
c = (200, -300)
for a, r in ((10, 160), (50, 170), (140, 150), (200, 193), (305, 180)): f.way([c, (c[0] + r * math.cos(math.radians(a)), c[1] + r * math.sin(math.radians(a)))], highway='residential' if a != 200 else 'unclassified', name=f'Arm {a}')
f.way([(200 + 160 * math.cos(math.radians(10)), -300 + 160 * math.sin(math.radians(10))), (420, -100), (200 + 170 * math.cos(math.radians(50)), -300 + 170 * math.sin(math.radians(50)))], highway='residential')
f.way([(420, -100), (420, 0)], highway='residential')
# dead end, bent pol street, narrow one-way pol, very short links, stub under 28 m, private road
f.way([(-300, 0), (-300, -90), (-330, -130)], highway='residential', name='Dead End'); f.way([(-150, 0), (-150, -40), (-120, -80), (-140, -130), (-100, -180), (-7, -250)], highway='living_street', name='Bent Pol', name__gu='વાંકી પોળ')
f.way([(-120, -80), (-60, -90), (-7, -92)], highway='living_street', oneway='yes'); f.way([(-60, 0), (-60, -6), (-56, -60), (-60, -90)], highway='residential')
f.way([(-200, 0), (-200, -9), (-196, -18), (-200, -120), (-140, -130)], highway='residential'); f.way([(-400, 0), (-400, 15)], highway='service', name='Stub'); f.way([(100, 0), (100, 80)], highway='residential', access='private')
# flyover crossing Cross Street without a shared node, and an island nobody can reach
f.way([(150, -80), (150, 90), (250, 120)], highway='tertiary', bridge='yes', layer='1'); f.way([(150, -80), (100, -150), (7, -160)], highway='tertiary')
f.way([(-450, 500), (-400, 520), (-420, 560), (-450, 500)], highway='residential', name='Island')
f.way([(20, 20), (440, 20), (440, 280), (20, 280), (20, 20)], landuse='retail'); f.way([(-480, -500), (-20, -500), (-20, -20), (-480, -20), (-480, -500)], landuse='residential', name='Juni Pol'); f.way([(30, 320), (200, 320), (200, 560), (30, 560), (30, 320)], leisure='park', name='Test Garden')
f.node((-30, -300), historic='monument', name='Test Tower', **{'name:gu': 'ટેસ્ટ ટાવર'}); f.node((300, 60), railway='station', name='Test Station')
f.save('awkward.json')

R = np.random.default_rng(4); b = File(); S = 3000
J = lambda i, j: (np.array([i, j]) * 125.0 - S + noise[i % 60, j % 60]) if abs(i - 24) > 0 and abs(j - 24) > 0 else np.array([i, j]) * 125.0 - S
noise = R.uniform(-28, 28, (60, 60, 2)); N = 49; RX = 14     # river between columns 14 and 15
major = {4, 10, 20, 24, 30, 36, 42}
for j in range(N):
    cls = 'primary' if j in (10, 24, 36) else ('tertiary' if j in major else 'residential')
    for part in (range(0, RX + 1), range(RX + 1, N)):
        L = [J(i, j) for i in part]; k = 0
        if j in (10, 24, 36):
            o = np.array([0, -7.5]); b.way([p + o for p in L], highway=cls, oneway='yes', name=f'Avenue {j}', lanes='2'); b.way([p - o for p in L][::-1], highway=cls, oneway='yes', name=f'Avenue {j}', lanes='2'); continue
        while k < len(L) - 1:
            n = int(R.integers(2, 7)) if cls == 'residential' else 60
            if cls != 'residential' or R.random() > .12: b.way(L[k:k + n + 1], highway=cls, name=f'Street {j}-{k}')
            k += n
    if j in major: b.way([J(RX, j), J(RX + 1, j)], highway=cls if j not in (10, 24, 36) else 'secondary', bridge='yes', name=f'Bridge {j}')
for i in range(N):
    cls = 'secondary' if i in (24,) else ('tertiary' if i in major else 'residential'); L = [J(i, j) for j in range(N)]; k = 0
    while k < len(L) - 1:
        n = int(R.integers(2, 7)) if cls == 'residential' else 60
        if cls != 'residential' or R.random() > .10: b.way(L[k:k + n + 1], highway=cls, name=f'Lane {i}-{k}')
        k += n
for i in range(N - 1):            # crooked old-town lanes between the grid, many T junctions
    for j in range(N - 1):
        if i == RX or R.random() > .55 or not (26 < i < 42 and 14 < j < 34): continue
        p, q = J(i, j), J(i + 1, j + 1); m = (p + q) / 2 + R.uniform(-18, 18, 2); b.way([p, m, q], highway='living_street')
        if R.random() < .4: b.way([m, m + R.uniform(-1, 1, 2) * 45], highway='living_street')
w = [np.array([RX * 125.0 - S + 36, y]) + [8 * math.sin(y / 300), 0] for y in np.arange(-3100, 3101, 100)]; e = [p + [54, 0] for p in w]; b.way([tuple(p) for p in w + e[::-1] + w[:1]], natural='water')
for j in major:
    for i in major: b.node(J(i, j), highway='traffic_signals')
b.way([(-300, -300), (900, -300), (900, 900), (-300, 900), (-300, -300)], landuse='retail'); b.way([(300, -1200), (2200, -1200), (2200, 1200), (300, 1200), (300, -1200)], landuse='residential', name='Big Pol')
b.save('big.json')
