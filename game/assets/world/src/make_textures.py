#!/usr/bin/env python3
"""Generates every world texture from code (no outside images). Run: python3 make_textures.py
Writes ../tex/city_albedo.png, city_nr.png (24 slices of 512 px, 4 x 6), asphalt_*.png, cutout.png, noise.png.
city_nr packs normal.xy in RG and roughness in B; roughness under 0.3 also marks glass for the night glow."""
import numpy as np, os
from PIL import Image, ImageDraw, ImageFilter
from scipy import ndimage as ndi
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "tex")
S = 512
rng = np.random.default_rng(7)

def noise(n=S, beta=2.0, lo=1, hi=None, sx=1.0, sy=1.0):
    """Tileable noise, spectrum 1/f^beta between lo and hi cycles per tile. sx, sy stretch it. 0..1, mean .5"""
    f = np.fft.fftfreq(n) * n
    fx, fy = np.meshgrid(f * sx, f * sy)
    r = np.sqrt(fx**2 + fy**2); r[0, 0] = 1
    a = r ** (-beta / 2); a[0, 0] = 0
    a[r < lo] = 0
    if hi: a[r > hi] = 0
    x = np.fft.ifft2(a * np.exp(2j * np.pi * rng.random((n, n)))).real
    x = x / (x.std() + 1e-9)
    return np.clip(x * 0.2 + 0.5, 0, 1)
def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def rgb(h): return np.array([int(h[i:i+2], 16) for i in (1, 3, 5)]) / 255.0
def solid(h, n=S): return np.ones((n, n, 3)) * rgb(h)
def mix(a, b, t): return a + (b - a) * (t[..., None] if np.ndim(t) == 2 else t)
def normal(h, k):
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * k; dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * k
    z = np.ones_like(h); l = np.sqrt(dx**2 + dy**2 + 1)
    return np.stack([-dx / l, dy / l, z / l], -1) * .5 + .5      # green up (OpenGL)
def pack(h, k, rough):
    n = normal(h, k); n[..., 2] = np.clip(rough, 0, 1); return n
def blur(x, s): return ndi.gaussian_filter(x, s, mode='wrap')
def cracks(n=S, count=5, w=1.0):
    im = Image.new('L', (n, n), 0); d = ImageDraw.Draw(im)
    for _ in range(count):
        x, y = rng.random(2) * n; a = rng.random() * 6.28
        for _ in range(rng.integers(25, 60)):
            a += rng.normal(0, .5); x2, y2 = x + np.cos(a) * 6, y + np.sin(a) * 6
            for ox in (-n, 0, n):
                for oy in (-n, 0, n): d.line([x+ox, y+oy, x2+ox, y2+oy], fill=255, width=int(max(1, w)))
            x, y = x2, y2
    return np.asarray(im.filter(ImageFilter.GaussianBlur(.6)), float) / 255
yy, xx = np.mgrid[0:S, 0:S] / S
L = []   # (albedo, nr)
def add(name, a, h, k, r):
    a = np.clip(a, 0, 1)
    L.append((name, a, pack(h, k, r if np.ndim(r) else np.full((S, S), r))))

# 0 plain: near white with fine grain and faint scuffs
g = noise(beta=.4); d = noise(beta=2.6, lo=2)
add('plain', solid('#f2f2f0') * (0.93 + .1 * (g - .5) + .12 * (d - .5))[..., None], g * .2 + d, .5, .55 + .2 * (d - .5))
# 1 plaster, 3 m
fine = noise(beta=1.0, lo=24); big = noise(beta=2.6, lo=1); streak = noise(beta=1.6, lo=3, sx=1.0, sy=9)
c = cracks(count=4)
a = solid('#e9e6df') * (.90 + .16 * (fine - .5) + .22 * (big - .5))[..., None]
a = mix(a, solid('#8d8577') , ss(.55, .85, streak) * .38); a = mix(a, solid('#5b544b'), c * .55)
add('plaster', a, fine * .5 + big * .6 - c * .6, 2.2, .9)
# 2 peeling lime wash, 3 m
p = noise(beta=2.3, lo=2); pe = ss(.60, .635, p); pe2 = ss(.70, .73, p); edge = np.clip(ss(.585, .605, p) - pe, 0, 1)
a = solid('#ebe7dc') * (.9 + .16 * (fine - .5) + .25 * (noise(beta=2.4) - .5))[..., None]
a = mix(a, solid('#7f7768'), ss(.52, .85, noise(beta=1.6, lo=3, sy=8)) * .45)
a = mix(a, solid('#a59c8c') * (.8 + .4 * noise(beta=1.2, lo=10))[..., None], pe); a = mix(a, solid('#93694f') * (.75 + .5 * noise(beta=1., lo=12))[..., None], pe2)
a = mix(a, solid('#fffaf0'), edge * .35)
add('limewash', a, -pe * .8 - pe2 * .6 + fine * .4, 3., .93)
# 3 concrete, 3 m
st = noise(beta=1.8, lo=2, sy=7); pores = ss(.74, .8, noise(beta=.7, lo=30))
a = solid('#a8a398') * (.86 + .2 * (fine - .5) + .4 * (noise(beta=2.5) - .5))[..., None]
a = mix(a, solid('#4c4943'), ss(.52, .8, st) * .5); a = mix(a, solid('#5d5850'), pores * .6)
form = np.minimum(np.abs((yy * 4) % 1 - .5), 1); fl = ss(.485, .5, form)
add('concrete', a * (1 - fl * .2)[..., None], fine * .5 - pores * .8 - fl * .5, 2.2, .9)
# 4 brick, 1.92 m wide = 8 bricks of 24 cm, 24 courses of 8 cm
row = np.floor(yy * 24); bx = (xx * 8 + (row % 2) * .5) % 8; by = (yy * 24) % 1; bi = np.floor(bx); fx = bx % 1
wob = (noise(beta=1.5, lo=8) - .5) * .12
m = np.maximum(ss(.45, .49, np.abs(fx - .5) + wob * .3), ss(.38, .46, np.abs(by - .5) + wob * .8))
tone = np.random.default_rng(3).random((24, 8))[row.astype(int), bi.astype(int) % 8]
a = mix(solid('#a35a3c'), solid('#7c4230'), tone) * (.82 + .4 * (fine - .5) + .3 * (big - .5))[..., None]
a = mix(a, solid('#b3a68f') * (.85 + .3 * (fine - .5))[..., None], m); a = mix(a, solid('#d8cfbd'), ss(.62, .8, noise(beta=2.2, lo=2)) * .4)
add('brick', a, (1 - m) * .8 + fine * .5, 3., .92)
# 5 rolling shutter, 1.6 m tall = 20 slats
sl = (yy * 20) % 1; hgt = np.sin(sl * np.pi) ** .6; rust = ss(.58, .82, noise(beta=2.1, lo=2, sy=4)) * ss(.0, .7, 1 - sl + .3)
a = solid('#dcdcd8') * (.62 + .36 * hgt + .16 * (fine - .5))[..., None]; a = mix(a, solid('#7a4a2c'), rust * .6)
a = mix(a, solid('#8f8878'), ss(.45, .9, noise(beta=2.4)) * .3)
add('shutter', a, hgt, 6., .5 + .35 * rust)
# 6 old wood planks 1.2 m, vertical grain
gr = noise(beta=1.5, lo=4, sx=1, sy=14); pl = np.abs((xx * 6) % 1 - .5); pg = ss(.47, .495, pl)
tone = np.random.default_rng(5).random(6)[(xx * 6).astype(int) % 6]
a = mix(solid('#7a5334'), solid('#4a301f'), gr) * (.75 + .4 * tone)[..., None] * (1 - .7 * pg)[..., None]
a = mix(a, solid('#a3937c'), ss(.6, .9, noise(beta=2.2)) * .35)
add('wood', a, gr * .8 - pg, 3., .8)
# drawing helper for one-off panels
def panel(draw_fn, n=S, ss_=2):
    im = Image.new('RGB', (n*ss_, n*ss_)); hh = Image.new('L', (n*ss_, n*ss_), 128); rr = Image.new('L', (n*ss_, n*ss_), 220)
    draw_fn(ImageDraw.Draw(im), ImageDraw.Draw(hh), ImageDraw.Draw(rr), n*ss_)
    f = lambda i: np.asarray(i.resize((n, n), Image.LANCZOS), float) / 255
    return f(im), f(hh), f(rr)
def grime(a, amt=.3):
    a = a * (.92 + .2 * (fine - .5))[..., None]
    return mix(a, solid('#6d6354'), ss(.5, .85, noise(beta=1.8, lo=2, sy=5)) * amt)
# 7 carved wooden front panel
def f7(d, h, r, n):
    d.rectangle([0, 0, n, n], fill='#5a3a24'); u = n / 8
    for i in range(2):
        x0 = i * n / 2
        d.rectangle([x0 + u*.25, u*.3, x0 + n/2 - u*.25, n - u*.3], fill='#6d482c'); h.rectangle([x0 + u*.25, u*.3, x0 + n/2 - u*.25, n - u*.3], fill=160)
        for ring, (c, hh) in enumerate([('#3b2416', 90), ('#80573a', 200), ('#4b2f1d', 110), ('#8c6243', 210)]):
            q = u * (.55 + ring * .28); d.rectangle([x0 + q, q + u*.2, x0 + n/2 - q, n - q - u*.2], outline=c, width=int(u*.16)); h.rectangle([x0 + q, q + u*.2, x0 + n/2 - q, n - q - u*.2], outline=hh, width=int(u*.16))
        cx = x0 + n/4
        for k in range(5):
            cy = n * (.2 + .15 * k); R = u * .62
            for p in range(8):
                an = p * np.pi / 4; px, py = cx + np.cos(an)*R*.55, cy + np.sin(an)*R*.55
                d.ellipse([px-R*.3, py-R*.3, px+R*.3, py+R*.3], fill='#94694a'); h.ellipse([px-R*.3, py-R*.3, px+R*.3, py+R*.3], fill=235)
            d.ellipse([cx-R*.28, cy-R*.28, cx+R*.28, cy+R*.28], fill='#3b2416'); h.ellipse([cx-R*.28, cy-R*.28, cx+R*.28, cy+R*.28], fill=70)
a, h, r = panel(f7); add('carved', grime(a * (.8 + .5 * (gr - .3))[..., None], .35), blur(h, 1), 9., .75)
# 8 sliding aluminium window behind a painted steel grille
def f8(d, h, r, n):
    d.rectangle([0, 0, n, n], fill='#b9b2a4'); h.rectangle([0, 0, n, n], fill=200); b = n * .045
    d.rectangle([b, b, n-b, n-b], fill='#8a8880'); h.rectangle([b, b, n-b, n-b], fill=150)
    for i in range(2):
        x0 = b*1.8 + i * (n/2 - b*1.2); x1 = x0 + n/2 - b*2.4; y0, y1 = b*2, n - b*2
        for y in range(int(y0), int(y1)):
            t = (y - y0) / (y1 - y0); c = (int(44 + 40*(1-t)), int(56 + 46*(1-t)), int(62 + 50*(1-t))); d.line([x0, y, x1, y], fill=c)
        h.rectangle([x0, y0, x1, y1], fill=60); r.rectangle([x0, y0, x1, y1], fill=45)
        cc = ['#8b7f66', '#6f7f86'][i]
        w = (x1 - x0) * .42; xs = x0 if i == 0 else x1 - w
        d.rectangle([xs, y0, xs + w, y1], fill=cc)
        for k in range(6): d.line([xs + w*k/6, y0, xs + w*k/6, y1], fill='#4e4a40', width=int(n*.006))
        r.rectangle([xs, y0, xs + w, y1], fill=66)
    for k in range(1, 12):
        x = n * k / 12; d.line([x, b, x, n-b], fill='#5a5148', width=int(n*.010)); h.line([x, b, x, n-b], fill=250, width=int(n*.010)); r.line([x, b, x, n-b], fill=170, width=int(n*.010))
    for k in (.25, .5, .75):
        y = n * k; d.line([b, y, n-b, y], fill='#5a5148', width=int(n*.014)); h.line([b, y, n-b, y], fill=250, width=int(n*.014)); r.line([b, y, n-b, y], fill=170, width=int(n*.014))
a, h, r = panel(f8); add('window', grime(a, .25), blur(h, .8), 4., r)
# 9 old wooden shutter window with a small arch light
def f9(d, h, r, n):
    d.rectangle([0, 0, n, n], fill='#6e4a2e'); h.rectangle([0, 0, n, n], fill=190); b = n * .07
    d.rectangle([b, b, n-b, n-b], fill='#2a201a'); h.rectangle([b, b, n-b, n-b], fill=70)
    d.rectangle([b*1.5, b*1.5, n-b*1.5, n*.27], fill='#48525a'); r.rectangle([b*1.5, b*1.5, n-b*1.5, n*.27], fill=50)
    for k in range(1, 6): d.line([n*k/6, b, n*k/6, n*.29], fill='#5b3d26', width=int(n*.02))
    d.rectangle([b, n*.27, n-b, n*.31], fill='#7a5334')
    for i in range(2):
        x0 = b*1.2 + i*(n/2 - b*.7); x1 = x0 + n/2 - b*1.6
        d.rectangle([x0, n*.32, x1, n-b*1.2], fill='#4f7a78'); h.rectangle([x0, n*.32, x1, n-b*1.2], fill=170)
        for k in range(15):
            y = n * (.36 + k * .036); d.line([x0+n*.03, y, x1-n*.03, y], fill='#2f4f4f', width=int(n*.010)); h.line([x0+n*.03, y, x1-n*.03, y], fill=90, width=int(n*.012))
a, h, r = panel(f9); add('oldwindow', grime(a, .5), blur(h, 1), 5., r)
# 10-12 shop interiors, lit from above, dark at the floor
PR = np.random.default_rng(11)
def shade(d, n):
    for y in range(n):
        t = y / n; v = .30 + .55 * np.exp(-((t - .22) / .3) ** 2); d.line([0, y, n, y], fill=tuple(int(c * v) for c in (196, 176, 140)))
def f10(d, h, r, n):
    shade(d, n); cols = ['#c8372d', '#e3b43a', '#2f7d4a', '#2c5fa3', '#e6e0d0', '#d9722a', '#7b3f8f', '#54a5b8', '#8a5a36']
    for s in range(6):
        y1 = n * (.17 + s * .125); x = n * .02; lum = 1.0 - abs(s - 1) * .11
        while x < n * .94:
            w = n * PR.uniform(.02, .05); hh = n * PR.uniform(.055, .10); c = np.array(Image.new('RGB', (1, 1), cols[PR.integers(len(cols))]).getpixel((0, 0))) * lum * PR.uniform(.6, .95)
            for rep in range(PR.integers(1, 4)):
                if x + w > n * .98: break
                d.rectangle([x, y1 - hh, x + w * .9, y1], fill=tuple(c.astype(int))); d.rectangle([x + w*.15, y1 - hh*.65, x + w*.75, y1 - hh*.4], fill=tuple((c*.4 + 120*lum).astype(int))); x += w
        d.rectangle([0, y1, n, y1 + n*.012], fill='#5d4a35')
    d.rectangle([0, n*.80, n*.72, n], fill='#6b5540'); d.rectangle([0, n*.78, n*.72, n*.81], fill='#a88c66'); d.rectangle([n*.72, n*.8, n, n], fill='#1f1a15')
    for k in range(11): d.rectangle([n*(.02+.063*k), n*.70, n*(.065+.063*k), n*.78], fill=cols[k % len(cols)], outline='#2a241c')
    for x in (.25, .75): d.rectangle([n*(x-.1), n*.03, n*(x+.1), n*.045], fill='#fffbe8')
def f11(d, h, r, n):
    shade(d, n); cols = ['#b01e4a', '#e0852c', '#1f7a6d', '#5a2d82', '#d6b030', '#234f9c', '#c8445f', '#3f8f46', '#8c1c2b', '#e8ded0']
    for s in range(3):
        y0, y1 = n * (.12 + s * .2), n * (.12 + s * .2 + .17)
        for k in range(26):
            x = n * k / 26; c = np.array(Image.new('RGB', (1, 1), cols[PR.integers(len(cols))]).getpixel((0, 0))) * (1 - s*.18) * .85
            if s < 2: d.rectangle([x, y0 + PR.uniform(0, n*.02), x + n/27, y1], fill=tuple(c.astype(int)))
            else:
                for q in range(6): d.rectangle([x, y0 + n*.028*q, x + n/27, y0 + n*.028*q + n*.022], fill=tuple((c * PR.uniform(.6, 1.1)).clip(0, 255).astype(int)))
        d.rectangle([0, y1, n, y1 + n*.015], fill='#77603f')
    for k in range(9):
        x = n*(.03 + k*.11); c = cols[(k*3) % len(cols)]; d.polygon([(x, n*.08), (x+n*.085, n*.08), (x+n*.095, n*.62), (x-n*.01, n*.62)], fill=c)
        for q in range(4): d.line([x + n*.02*q, n*.08, x + n*.022*q, n*.62], fill='#00000040' if False else '#3a2020', width=2)
        d.rectangle([x, n*.55, x+n*.085, n*.575], fill='#e6c65a')
    d.rectangle([0, n*.80, n, n], fill='#7a6448'); d.rectangle([0, n*.78, n, n*.805], fill='#d8cdb8')
def f12(d, h, r, n):
    for y in range(n): v = 1 - .55 * y / n; d.line([0, y, n, y], fill=(int(205*v), int(214*v), int(212*v)))
    for s in range(5):
        y1 = n * (.2 + s * .115); d.rectangle([n*.02, y1, n*.98, y1 + n*.008], fill='#9fb2b5')
        for k in range(24):
            if PR.random() < .12: continue
            x = n * (.025 + k * .0398); hh = n * PR.uniform(.045, .085); c = ['#f4f4f0', '#3f73b8', '#d6e3ea', '#c2453a', '#59a86f', '#e8d9a0'][PR.integers(6)]
            d.rectangle([x, y1 - hh, x + n*.034, y1], fill=c); d.rectangle([x + n*.004, y1 - hh*.6, x + n*.03, y1 - hh*.35], fill='#48606c')
    d.rectangle([0, n*.76, n, n], fill='#cfd6d6'); d.rectangle([n*.02, n*.79, n*.98, n*.95], fill='#7fa0a8')
    for k in range(18): d.rectangle([n*(.04+k*.052), n*.86, n*(.08+k*.052), n*.93], fill=['#e8e8e0', '#d1583f', '#3d6ea8'][k % 3])
    for x in (.2, .5, .8): d.rectangle([n*(x-.1), n*.03, n*(x+.1), n*.05], fill='#ffffff')
for nm, f in (('shop_grocery', f10), ('shop_cloth', f11), ('shop_medical', f12)):
    a, h, r = panel(f); side = ss(0, .12, np.minimum(xx, 1 - xx)); a = a * (.45 + .55 * side)[..., None]
    add(nm, a * (.95 + .1 * (fine - .5))[..., None], np.zeros((S, S)), 0, .75)
# 13 pavement: grey-pink chequered cement tile, 2 m = 8 tiles
tx, ty = (xx * 8) % 1, (yy * 8) % 1; gt = np.maximum(ss(.46, .49, np.abs(tx - .5)), ss(.46, .49, np.abs(ty - .5)))
tone = np.random.default_rng(8).random((8, 8))[(yy * 8).astype(int), (xx * 8).astype(int)]
gv = np.maximum(ss(.40, .5, np.abs((tx * 4) % 1 - .5)), ss(.40, .5, np.abs((ty * 4) % 1 - .5))) * .5
chk = (((yy * 8).astype(int) + (xx * 8).astype(int)) % 2)[..., None]
a = np.where(chk > 0, solid('#a59b8a'), solid('#9a8274')) * (.78 + .22 * tone + .2 * (fine - .5) + .25 * (big - .5))[..., None]
a = mix(a, solid('#6a6052'), np.maximum(gt, gv * .5) * .7); dirt = ss(.45, .8, noise(beta=2.1, lo=2)); a = mix(a, solid('#a08a68'), dirt * .5)
add('paver', a, -gt - gv * .6 + tone * .25 + fine * .2, 3., .92)
# 14 sandy ground, 3 m
peb = ss(.72, .8, noise(beta=.9, lo=22)); 
a = solid('#a98c65') * (.84 + .25 * (fine - .5) + .5 * (big - .5))[..., None]; a = mix(a, solid('#8b8276'), peb * .7); a = mix(a, solid('#6f5d44'), ss(.6, .85, noise(beta=2.2, lo=3)) * .4)
add('dirt', a, fine * .6 + peb * .7 + big * .4, 2.5, .97)
# 15 corrugated sheet, 1.5 m = 20 waves
wv = np.sin(xx * 20 * 2 * np.pi) * .5 + .5; ru = ss(.52, .75, noise(beta=2.1, lo=2, sy=2.5))
a = solid('#d4d6d4') * (.6 + .38 * wv + .14 * (fine - .5))[..., None]; a = mix(a, solid('#7d4a2a') * (.7 + .5 * wv)[..., None], ru * .75)
add('tin', a, wv, 5., .55 + .35 * ru)
# 16 kerb paint, black and yellow blocks, 1 m tile: u 0..1 = two blocks, worn
bl = (xx < .5); wear = ss(.52, .68, noise(beta=1.8, lo=3))
a = np.where(bl[..., None], solid('#262421'), solid('#d9a92c')) * (.85 + .25 * (fine - .5))[..., None]; a = mix(a, solid('#9a9282') * (.8 + .3 * fine)[..., None], wear * .75)
add('kerbpaint', mix(a, solid('#8d7b5e'), ss(.55, 1., yy) * .45), fine * .5 - wear * .3, 2., .85)
# 17 terrace / roof
a = solid('#b5a992') * (.8 + .2 * (fine - .5) + .55 * (big - .5))[..., None]; a = mix(a, solid('#3f3d36'), ss(.5, .75, noise(beta=2.4, lo=2)) * .6)
add('roof', a, fine, 1.5, .95)
# 18 old posters on a wall
def f18(d, h, r, n):
    d.rectangle([0, 0, n, n], fill='#b9ae98'); cols = ['#c9482f', '#e8c33f', '#2f7f8c', '#efe7d6', '#3a5ba0', '#e58a2d', '#7d9b46']
    for k in range(26):
        w, hh = n * PR.uniform(.14, .24), n * PR.uniform(.18, .32); x, y = PR.uniform(-.05, .85) * n, PR.uniform(-.02, .72) * n; c = cols[PR.integers(len(cols))]
        d.rectangle([x, y, x+w, y+hh], fill=c, outline='#d9d2c0'); d.ellipse([x+w*.25, y+hh*.2, x+w*.75, y+hh*.55], fill=cols[PR.integers(len(cols))])
        for q in range(4): d.rectangle([x+w*.12, y+hh*(.62+.08*q), x+w*PR.uniform(.5, .88), y+hh*(.655+.08*q)], fill='#2b2620')
a, h, r = panel(f18); tear = ss(.56, .6, noise(beta=1.9, lo=3)); a = mix(a * .8 + .08, solid('#b3a78f') * (.8 + .3 * fine)[..., None], tear)
add('posters', grime(a, .5), -tear * .5 + fine * .3, 2., .93)
# 19 bark
gr = noise(beta=1.4, lo=5, sx=1, sy=5); a = mix(solid('#6b5946'), solid('#342a20'), ss(.4, .7, gr)) * (.8 + .4 * fine)[..., None]
add('bark', a, gr * 1.5, 4., .95)
# 20 cloth weave with folds
fo = noise(beta=2.2, lo=2, sy=5); a = solid('#efece4') * (.72 + .5 * (fo - .3) + .12 * (fine - .5))[..., None]
add('cloth', mix(a, solid('#8f8268'), ss(.5, .85, noise(beta=2.4)) * .35), fo * 2, 2., .95)
# 21 glass, dark
a = solid('#39434a') * (.75 + .6 * (1 - yy))[..., None] * (.95 + .1 * (big - .5))[..., None]
add('glass', a, np.zeros((S, S)), 0, .12 + .1 * big)
# 22 stone ashlar 2.4 m = 4 x 8
row = np.floor(yy * 8); bx = (xx * 4 + (row % 2) * .5) % 4; m = np.maximum(ss(.465, .49, np.abs(bx % 1 - .5) + wob*.2), ss(.43, .47, np.abs((yy * 8) % 1 - .5) + wob * .3))
tone = np.random.default_rng(9).random((8, 4))[row.astype(int), np.floor(bx).astype(int) % 4]
a = mix(solid('#b39a74'), solid('#957b58'), tone) * (.82 + .3 * (fine - .5) + .35 * (big - .5))[..., None]; a = mix(a, solid('#564a3a'), m * .7); a = mix(a, solid('#4d483c'), ss(.55, .85, streak) * .45)
add('stone', a, -m + fine * .6, 3., .92)
# 23 steel gate / flush door
def f23(d, h, r, n):
    d.rectangle([0, 0, n, n], fill='#c9c9c4')
    for i in range(2):
        for j in range(3):
            x0, y0 = n * (.06 + .47 * i), n * (.04 + .32 * j); d.rectangle([x0, y0, x0 + n*.41, y0 + n*.28], fill='#aeaea8', outline='#77756e', width=int(n*.012)); h.rectangle([x0, y0, x0 + n*.41, y0 + n*.28], fill=70)
    d.rectangle([n*.46, n*.48, n*.49, n*.56], fill='#e0c060')
a, h, r = panel(f23); add('door', grime(a, .45), blur(h, 1.5), 5., .6)

assert len(L) == 24
al = np.zeros((S * 6, S * 4, 3)); nr = np.zeros((S * 6, S * 4, 3))
for i, (n_, a, q) in enumerate(L):
    y, x = i // 4 * S, i % 4 * S; al[y:y+S, x:x+S] = a; nr[y:y+S, x:x+S] = q
save = lambda x, f: Image.fromarray((np.clip(x, 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(OUT, f), optimize=True)
save(al, 'city_albedo.png'); save(nr, 'city_nr.png')
print({n: i for i, (n, _, _) in enumerate(L)})

# asphalt 1024 px = 3 m: mid grey, stones of 6 to 20 mm, no brown
N = 1024; agg = noise(N, beta=.1, lo=150, hi=480); mid = noise(N, beta=1.4, lo=8); big = noise(N, beta=2.4, lo=2)
stones = ss(.58, .72, agg); holes = ss(.38, .26, agg)
a = solid('#6c6b68', N) * (.90 + .34 * (agg - .5) + .16 * (mid - .5) + .10 * (big - .5))[..., None]
a = mix(a, solid('#98958e', N), stones * .38); a = mix(a, solid('#474644', N), holes * .45)
q = pack(blur(agg, .8) * 1.0 + mid * .3, 1.5, .86 - .10 * stones + .08 * holes)
save(a, 'asphalt_albedo.png'); save(q, 'asphalt_nr.png')
# road wear masks, 1024 px = 17 m: R cracks, G repaired patches, B oil and water stains
from scipy.spatial import cKDTree
def cells(n_pts, seed):
    r = np.random.default_rng(seed); pts = r.random((n_pts, 2)); warp = [blur((noise(N, 3.4, 3) - .5) * .06, 2) + blur(noise(N, 1.2, 40) - .5, 2) * .006 for _ in (0, 1)]
    g = np.stack([(np.arange(N)[None, :] / N + warp[0]) % 1, (np.arange(N)[:, None] / N + warp[1]) % 1], -1).reshape(-1, 2)
    d, _ = cKDTree(pts, boxsize=1).query(g, k=2); return (d[:, 1] - d[:, 0]).reshape(N, N)
fine_c = 1 - ss(.0010, .0030, cells(1700, 3)); wide_c = 1 - ss(.0008, .0028, cells(22, 4))
where = ss(.62, .70, noise(N, 3.0, 2)); cr = np.maximum(fine_c * where, wide_c * ss(.40, .55, noise(N, 3.0, 3)))
pt = Image.new('L', (N, N), 0); d = ImageDraw.Draw(pt); r = np.random.default_rng(12)
for _ in range(9):
    x, y = r.random(2) * N; w, h = r.uniform(50, 150), r.uniform(60, 260)
    for ox in (-N, 0, N):
        for oy in (-N, 0, N): d.rectangle([x+ox, y+oy, x+w+ox, y+h+oy], fill=int(r.uniform(120, 255)))
pt = np.asarray(pt.filter(ImageFilter.GaussianBlur(1.5)), float) / 255
save(np.stack([np.clip(cr, 0, 1), pt, ss(.52, .85, noise(N, 2.7, 3))], -1), 'road_wear.png')
# four independent tileable noises for shader variation
save(np.stack([noise(256, 2.2, 1), noise(256, 1.2, 4), noise(256, 2.8, 1)], -1), 'noise.png')
