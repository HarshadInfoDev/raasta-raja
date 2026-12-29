#!/usr/bin/env python3
"""Alpha-tested sheet, 1024 px, 4 x 4 cells: leaves, plants, grilles, garland, flags, cables, laundry."""
import os, numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as ndi
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'tex', 'cutout.png'); C = 256; K = 4; N = C * K
R = np.random.default_rng(21); sheet = np.zeros((1024, 1024, 4))
def leaf(d, x, y, a, l, w, col):
    dx, dy = np.cos(a), np.sin(a); nx, ny = -dy, dx
    p = [(x + dx*l*t + nx*w*s, y + dy*l*t + ny*w*s) for t, s in ((0, 0), (.25, .8), (.5, 1), (.8, .55), (1, 0), (.8, -.55), (.5, -1), (.25, -.8))]
    d.polygon(p, fill=col); d.line([(x, y), (x+dx*l*.9, y+dy*l*.9)], fill=tuple(int(c*.8) for c in col[:3]) + (255,), width=3)
def tint(c, v): return tuple(int(np.clip(c[i] * v, 0, 255)) for i in range(3)) + (255,)
def cluster(cols, count, l, w, rad, droop=0.0, twig=True):
    im = Image.new('RGBA', (N, N)); d = ImageDraw.Draw(im); tips = []
    for _ in range(11):
        a = R.uniform(0, 6.28); r = R.uniform(.45, 1) * rad * N * .5; tips.append((N/2 + np.cos(a)*r, N/2 + np.sin(a)*r))
        if twig: d.line([(N/2, N/2), tips[-1]], fill=(74, 58, 40, 255), width=8)
    for i in range(count):
        t = tips[R.integers(len(tips))]; f = R.uniform(.15, 1.05); x, y = N/2 + (t[0]-N/2)*f + R.normal(0, N*.045), N/2 + (t[1]-N/2)*f + R.normal(0, N*.045)
        a = np.arctan2(y - N/2, x - N/2) + R.normal(0, .9); a = a * (1 - droop) + (np.pi/2) * droop
        v = .55 + .55 * i / count + R.uniform(-.1, .12) + .18 * (.5 - y / N); leaf(d, x, y, a, l * R.uniform(.7, 1.2), w * R.uniform(.8, 1.2), tint(cols[R.integers(len(cols))], v))
    return im
def put(i, im):
    a = np.asarray(im.resize((C, C), Image.LANCZOS), float) / 255; m = a[..., 3] > .35
    idx = ndi.distance_transform_edt(~m, return_distances=False, return_indices=True); rgb = a[..., :3] / np.maximum(a[..., 3:], .35)
    rgb = rgb[idx[0], idx[1]]; b = 2; a = np.dstack([rgb, a[..., 3]]); a[:b, :, 3] = 0 if i not in (8, 9, 11, 12) else a[:b, :, 3]
    y, x = i // 4 * C, i % 4 * C; sheet[y:y+C, x:x+C] = a
neem = [(98, 122, 52), (84, 108, 46), (118, 136, 66), (76, 96, 44)]; peep = [(78, 112, 50), (92, 126, 60), (110, 138, 74)]; ash = [(56, 88, 40), (68, 100, 46), (82, 112, 50)]
put(0, cluster(neem, 620, 70, 13, .86)); put(1, cluster(neem, 330, 74, 13, .92)); put(2, cluster(peep, 230, 105, 36, .84)); put(3, cluster(ash, 300, 150, 18, .75, droop=.8))
im = cluster([(70, 104, 46), (84, 116, 54)], 300, 70, 20, .8); d = ImageDraw.Draw(im)
for _ in range(170):
    a, r = R.uniform(0, 6.28), np.sqrt(R.uniform(0, 1)) * N * .42; x, y = N/2 + np.cos(a)*r, N/2 + np.sin(a)*r; q = R.uniform(14, 26); c = [(206, 48, 128), (224, 80, 150), (184, 34, 108)][R.integers(3)]
    d.ellipse([x-q, y-q, x+q, y+q], fill=c + (255,))
put(4, im); put(5, cluster([(74, 100, 46), (96, 120, 58), (110, 128, 66)], 520, 80, 18, .84))
im = Image.new('RGBA', (N, N)); d = ImageDraw.Draw(im)
for _ in range(150): x = R.uniform(.1, .9) * N; a = -np.pi/2 + R.normal(0, .35); leaf(d, x, N, a, R.uniform(.35, .95) * N, 9, tint([(134, 128, 66), (110, 118, 56), (158, 144, 88)][R.integers(3)], R.uniform(.7, 1.1)))
put(6, im)
im = Image.new('RGBA', (N, N)); d = ImageDraw.Draw(im); pts = [(N*.03 + N*.94*t, N*(.62 - .5*np.sin(t*2.1) + .32*t*t)) for t in np.linspace(0, 1, 60)]
for i, (x, y) in enumerate(pts):
    for s in (-1, 1): leaf(d, x, y, s*1.25 + .35*i/60, N * .30 * np.sin(np.pi*(i+6)/70), 11, tint((92, 116, 52), R.uniform(.7, 1.15)))
d.line(pts, fill=(120, 116, 66, 255), width=12); put(7, im)
def grille(fn): im = Image.new('RGBA', (N, N)); fn(ImageDraw.Draw(im)); return im
W = (236, 236, 232, 255)
def rail(d):
    for y in (20, N*.30, N - 30): d.rectangle([0, y, N, y + 24], fill=W)
    for k in range(9): x = N * k / 8; d.rectangle([x-9, 0, x+9, N], fill=W)
    for k in range(8): x = N * (k + .5) / 8; d.ellipse([x-46, N*.52, x+46, N*.52+92], outline=W, width=14); d.ellipse([x-30, N*.08, x+30, N*.08+60], outline=W, width=12)
put(8, grille(rail))
def jaali(d):
    for i in range(6):
        for j in range(6): x, y, q = N*i/6, N*j/6, N/6; d.ellipse([x-6, y-6, x+q+6, y+q+6], outline=(178, 168, 150, 255), width=26); d.rectangle([x, y, x+q, y+q], outline=(160, 150, 132, 255), width=12)
put(9, grille(jaali))
def litter(d):  # fallen leaves and paper bits
    for _ in range(170): leaf(d, R.uniform(.03, .95)*N, R.uniform(.03, .95)*N, R.uniform(0, 6.28), 42, 11, tint([(142, 112, 60), (166, 132, 70), (104, 84, 50), (212, 204, 186), (120, 70, 40)][R.integers(5)], R.uniform(.7, 1.1)))
put(10, grille(litter))
def mesh(d):
    for k in range(-16, 33): d.line([(k*N/16, 0), (k*N/16 + N, N)], fill=(150, 150, 144, 255), width=9); d.line([(k*N/16, 0), (k*N/16 - N, N)], fill=(150, 150, 144, 255), width=9)
put(11, grille(mesh))
def garland(d):
    for k in range(34):
        x = N * (k + .5) / 34; y = N * (.10 + .20 * np.sin(np.pi * ((k % 17) + .5) / 17))
        for q in range(6): r = 26; ox, oy = R.normal(0, 7), R.normal(0, 7); d.ellipse([x-r+ox, y-r+oy, x+r+ox, y+r+oy], fill=tint((242, 146, 24) if (k // 3) % 2 else (246, 190, 44), R.uniform(.75, 1.05)))
        if k % 17 == 8:
            for q in range(11): d.ellipse([x-24, y+q*38, x+24, y+q*38+46], fill=tint((242, 146, 24) if q % 2 else (250, 200, 60), R.uniform(.8, 1.)))
    for k in range(8): leaf(d, N*(k+.5)/8, N*.12, np.pi/2, 190, 32, tint((70, 110, 46), R.uniform(.8, 1.1)))
put(12, grille(garland))
def flags(d):
    d.line([(0, 22), (N, 22)], fill=(60, 56, 50, 255), width=10); cc = [(226, 84, 34), (244, 190, 48), (54, 138, 88), (206, 50, 110), (52, 98, 176), (238, 232, 214)]
    for k in range(6): x = N * k / 6; d.polygon([(x+8, 22), (x+N/6-8, 22), (x+N/12, N*.62)], fill=cc[k] + (255,)); d.polygon([(x+N/12, 22), (x+N/6-8, 22), (x+N/12, N*.62)], fill=tint(cc[k], .82))
put(13, grille(flags))
def cables(d):
    for _ in range(18):
        y0, y1, s = R.uniform(.02, .4)*N, R.uniform(.02, .4)*N, R.uniform(.05, .5)*N; p = [(N*t, y0 + (y1-y0)*t + s*4*t*(1-t)) for t in np.linspace(0, 1, 30)]; d.line(p, fill=(26, 25, 24, 255), width=int(R.integers(7, 14)))
    for _ in range(3): x, y, r = R.uniform(.25, .75)*N, R.uniform(.3, .5)*N, N*.1; [d.ellipse([x-r+q*5, y-r, x+r+q*5, y+r], outline=(30, 28, 26, 255), width=9) for q in range(4)]
put(14, grille(cables))
def wash(d):
    d.line([(0, 26), (N, 26)], fill=(90, 90, 84, 255), width=8); x = N*.03; cc = [(186, 58, 70), (236, 232, 222), (62, 104, 160), (230, 170, 60), (96, 140, 110), (150, 90, 150), (214, 206, 190)]
    while x < N*.88:
        w, h, c = R.uniform(.11, .2)*N, R.uniform(.4, .85)*N, cc[R.integers(len(cc))]; w = min(w, N*.98-x); d.polygon([(x, 26), (x+w, 26), (x+w-R.uniform(-10, 20), 26+h), (x+R.uniform(-10, 20), 26+h-20)], fill=c + (255,))
        for q in (.3, .6): d.line([(x+w*q, 30), (x+w*q+8, 26+h*.95)], fill=tint(c, .8), width=14)
        x += w + 24
put(15, grille(wash))
Image.fromarray((np.clip(sheet, 0, 1) * 255 + .5).astype(np.uint8)).save(OUT, optimize=True)
