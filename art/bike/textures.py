"""Draws the bike's shared 1024 px atlas (albedo, ORM, normal). Run with system python3 (Pillow + numpy).
All lettering is fictional and drawn with Poppins (OFL). Cell layout is mirrored in build.py CELLS."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "export")
N = 1024
SS = 4
FD = "/usr/share/fonts/truetype/google-fonts/"
rng = np.random.default_rng(7)

alb = np.ones((N, N, 3), np.float32)
rgh = np.full((N, N), 0.5, np.float32)
met = np.zeros((N, N), np.float32)
hgt = np.zeros((N, N), np.float32)      # height in "pixels"
hscale = np.ones((N, N), np.float32)


def font(name, px):
    return ImageFont.truetype(FD + name, int(px))


def noise(h, w, cell, octaves=4, wrap=True):
    out = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        gh, gw = max(2, int(h / cell)), max(2, int(w / cell))
        g = rng.random((gh, gw)).astype(np.float32)
        ys = np.arange(h) / h * gh
        xs = np.arange(w) / w * gw
        y0, x0 = ys.astype(int), xs.astype(int)
        fy, fx = (ys - y0)[:, None], (xs - x0)[None, :]
        fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
        a = g[y0 % gh][:, x0 % gw]; b = g[y0 % gh][:, (x0 + 1) % gw]
        c = g[(y0 + 1) % gh][:, x0 % gw]; d = g[(y0 + 1) % gh][:, (x0 + 1) % gw]
        out += amp * ((a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy)
        tot += amp
        amp *= 0.5
        cell = max(2, cell / 2)
    return out / tot


def scratches(h, w, n, lmin, lmax, width=1):
    im = Image.new("L", (w * 2, h * 2), 0)
    d = ImageDraw.Draw(im)
    for _ in range(n):
        x, y = rng.random() * w * 2, rng.random() * h * 2
        a, l = rng.random() * 6.28, rng.uniform(lmin, lmax) * 2
        d.line([x, y, x + np.cos(a) * l, y + np.sin(a) * l], fill=int(rng.uniform(60, 255)), width=width)
    return np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255


def surf(x, y, w, h, rough, metal, dirt=0.12, rv=0.14, cell=60, scr=20, hn=0.0):
    n = noise(h, w, cell)
    n2 = noise(h, w, 6, 2)
    s = scratches(h, w, scr, 8, 60)
    shade = 1 - dirt * np.clip((n - 0.45) * 3, 0, 1) - 0.05 * n2
    tint = np.array([1.0, 0.97, 0.90], np.float32)
    k = np.clip((n - 0.45) * 3, 0, 1)[..., None] * dirt * 2
    alb[y:y+h, x:x+w] = shade[..., None] * (1 - k + k * tint)
    rgh[y:y+h, x:x+w] = np.clip(rough + rv * (n - 0.5) * 2 + 0.10 * s, 0.03, 1)
    met[y:y+h, x:x+w] = metal
    hgt[y:y+h, x:x+w] = hn * n2


def mask_text(w, h, items):
    """items: (text, font, px, cx, cy, track) in final pixels. returns 0..1"""
    im = Image.new("L", (w * SS, h * SS), 0)
    d = ImageDraw.Draw(im)
    for t, f, px, cx, cy, tr in items:
        fo = font(f, px * SS)
        ws = [d.textlength(c, font=fo) for c in t]
        tot = sum(ws) + tr * SS * (len(t) - 1)
        x = cx * SS - tot / 2
        for c, cw in zip(t, ws):
            d.text((x, cy * SS), c, font=fo, fill=255, anchor="lm")
            x += cw + tr * SS
    return np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255


def col(hexs):
    c = [int(hexs[i:i+2], 16) / 255 for i in (1, 3, 5)]
    return np.array(c, np.float32)


def put(x, y, m, colour, r=None, mt=None, hh=None):
    h, w = m.shape
    alb[y:y+h, x:x+w] = alb[y:y+h, x:x+w] * (1 - m[..., None]) + colour * m[..., None]
    if r is not None: rgh[y:y+h, x:x+w] = rgh[y:y+h, x:x+w] * (1 - m) + r * m
    if mt is not None: met[y:y+h, x:x+w] = met[y:y+h, x:x+w] * (1 - m) + mt * m
    if hh is not None: hgt[y:y+h, x:x+w] += hh * m


# ---- tyre tread: 1024 x 192, wraps in U (4 pitches = 16 blocks) -------------
def tread():
    w, h = N, 192
    im = Image.new("L", (w * SS, h * SS), 0)
    d = ImageDraw.Draw(im)
    p = 64
    for k in range(-2, w // p + 2):
        x = k * p
        off = 0
        def ln(pts, wd):
            d.line([(q[0] * SS, q[1] * SS) for q in pts], fill=255, width=int(wd * SS), joint="curve")
        # chevron side grooves, alternating long / short
        lng = k % 2 == 0
        e = 22 if lng else 44
        ln([(x + 4, 80), (x + 26, 56), (x + 40, e)], 7)
        ln([(x + 36, 112), (x + 58, 136), (x + 72, h - e)], 7)
        # shoulder sipes
        ln([(x + 60, 60), (x + 74, 30)], 3)
        ln([(x + 28, 132), (x + 42, 162)], 3)
    # zig-zag centre groove
    pts = []
    for k in range(-1, w // 32 + 2):
        pts.append((k * 32 * SS, (96 + (5 if k % 2 else -5)) * SS))
    d.line(pts, fill=255, width=6 * SS, joint="curve")
    g = np.asarray(im.resize((w, h), Image.LANCZOS), np.float32) / 255
    n = noise(h, w, 40)
    base = 0.80 + 0.35 * n
    dust = np.clip(1 - np.abs(np.arange(h) - 96) / 80, 0, 1)[:, None] ** 0.6
    a = base[..., None] * (1 - 0.62 * g[..., None])
    a = a * (1 + dust[..., None] * np.array([0.55, 0.45, 0.28], np.float32) * (0.5 + n[..., None]))
    alb[0:h] = np.clip(a * 0.62, 0, 1)
    rgh[0:h] = np.clip(0.80 + 0.12 * n, 0, 1); met[0:h] = 0
    hgt[0:h] = -4.0 * g


def sidewall():
    y, w, h = 192, N, 96
    half = w // 2
    m = mask_text(half, h, [("RAASTA GRIP", "Poppins-Bold.ttf", 27, 130, 46, 3),
                            ("80/100-18  54P  TUBELESS", "Poppins-Medium.ttf", 14, 370, 46, 2)])
    m = np.concatenate([m, m], 1)
    ribs = np.zeros((h, w), np.float32)
    for ry in (8, 12, 78, 84, 90):
        ribs[ry:ry+2] = 1
    # fine shoulder serration
    ser = (np.sin(np.arange(w) / w * 2 * np.pi * 128) > 0).astype(np.float32)
    ribs[14:22] = np.maximum(ribs[14:22], ser * 0.7)
    n = noise(h, w, 50)
    a = (0.52 + 0.16 * n)[..., None] * np.array([1.05, 1.0, 0.93], np.float32)
    a = a + 0.20 * m[..., None]
    alb[y:y+h] = np.clip(a, 0, 1)
    rgh[y:y+h] = 0.72 + 0.14 * n; met[y:y+h] = 0
    hgt[y:y+h] = 1.8 * m + 1.0 * ribs


tread(); sidewall()
surf(0, 288, 256, 256, 0.52, 0, 0.16, 0.10, 60, 26, 0.5)      # plastic
surf(256, 288, 256, 256, 0.16, 1, 0.14, 0.09, 70, 30)         # chrome
surf(512, 288, 256, 256, 0.46, 1, 0.15, 0.10, 70, 26, 0.45)    # cast aluminium
surf(768, 288, 256, 256, 0.62, 0, 0.12, 0.08, 60, 14)         # vinyl
# vinyl grain + transverse stitch lines every 32 px
v = noise(256, 256, 5, 1)
hgt[288:544, 768:1024] = 1.6 * v
for k in range(0, 256, 32):
    hgt[288+k:288+k+3, 768:1024] -= 2.6
    alb[288+k:288+k+3, 768:1024] *= 0.72
    d = np.arange(32) / 32
    hgt[288+k:288+k+32, 768:1024] += (1.8 * np.sin(np.pi * d) ** 0.7)[:, None]
surf(0, 544, 256, 256, 0.86, 0, 0.22, 0.08, 40, 12, 0.7)      # rubber
surf(256, 544, 256, 256, 0.20, 0.0, 0.07, 0.07, 90, 22)       # clear-coated paint
surf(512, 544, 256, 256, 0.40, 0.0, 0.14, 0.10, 60, 26, 0.3)  # satin black frame paint

# brake disc (polar): machined ring with drilled holes
surf(768, 544, 256, 256, 0.26, 1, 0.06, 0.05, 40, 0)
yy, xx = np.mgrid[0:256, 0:256]
r = np.hypot(xx - 127.5, yy - 127.5)
rgh[544:800, 768:1024] += 0.06 * np.sin(r * 2.2)
im = Image.new("L", (256 * SS, 256 * SS), 0); d = ImageDraw.Draw(im)
for i in range(30):
    a = i / 30 * 2 * np.pi
    for j, rr in enumerate((84, 98, 112)):
        aa = a + j * 0.07
        cx, cy = (127.5 + rr * np.cos(aa)) * SS, (127.5 + rr * np.sin(aa)) * SS
        d.ellipse([cx - 3.6*SS, cy - 3.6*SS, cx + 3.6*SS, cy + 3.6*SS], fill=255)
put(768, 544, np.asarray(im.resize((256, 256), Image.LANCZOS), np.float32) / 255, col("#0a0a0a"), 0.9, 0.0, -2.0)


def flat(x, y, w, h, c, rough, metal):
    alb[y:y+h, x:x+w] = col(c); rgh[y:y+h, x:x+w] = rough; met[y:y+h, x:x+w] = metal; hgt[y:y+h, x:x+w] = 0


# ---- number plates (fictional series RR 00) --------------------------------
def plate(x, y, w, h, lines):
    flat(x, y, w, h, "#E9B21C", 0.42, 0)
    n = noise(h, w, 40)
    alb[y:y+h, x:x+w] *= (0.86 + 0.18 * n)[..., None]
    b = np.zeros((h, w), np.float32); t = 3
    b[4:4+t, 4:w-4] = 1; b[h-4-t:h-4, 4:w-4] = 1; b[4:h-4, 4:4+t] = 1; b[4:h-4, w-4-t:w-4] = 1
    m = np.maximum(mask_text(w, h, lines), b)
    put(x, y, m, col("#141414"), 0.4, 0, 1.6)


plate(0, 800, 256, 128, [("RR 00", "Poppins-Bold.ttf", 54, 128, 40, 4), ("RR 0002", "Poppins-Bold.ttf", 54, 128, 91, 3)])
plate(0, 932, 288, 48, [("RR 00 RR 0002", "Poppins-Bold.ttf", 33, 144, 25, 1.5)])


# ---- instrument dials -------------------------------------------------------
def dial(x, y, s, big):
    im = Image.new("RGB", (s * SS, s * SS), (12, 13, 17)); d = ImageDraw.Draw(im)
    c = s * SS / 2; R = c * 0.97
    d.ellipse([c-R, c-R, c+R, c+R], fill=(16, 17, 22), outline=(120, 122, 128), width=2*SS)
    f = lambda px: font("Poppins-Bold.ttf", px * SS)
    def pol(a, rr):
        a = np.radians(a); return c + np.cos(a) * rr, c + np.sin(a) * rr
    if big:
        for i in range(0, 25):
            a = 135 + i * 270 / 24; mj = i % 4 == 0
            colr = (246, 240, 228) if i < 18 else (242, 90, 60)
            d.line([pol(a, R * .92), pol(a, R * (.76 if mj else .84))], fill=colr, width=(3 if mj else 1) * SS)
            if mj: d.text(pol(a, R * .60), str(i * 5), font=f(16), fill=colr, anchor="mm")
        d.text((c, c * 1.30), "km/h", font=f(12), fill=(180, 180, 186), anchor="mm")
        d.rounded_rectangle([c * .70, c * 1.62, c * 1.30, c * 1.80], 3 * SS, fill=(200, 208, 190))
        d.text((c, c * 1.71), "024816", font=f(11), fill=(20, 24, 20), anchor="mm")
        na = 135
    else:
        for i in range(0, 9):
            a = 180 + 20 + i * 140 / 8; mj = i % 4 == 0
            colr = (242, 90, 60) if i < 2 else (246, 240, 228)
            d.line([pol(a, R * .90), pol(a, R * (.72 if mj else .80))], fill=colr, width=(4 if mj else 2) * SS)
        d.text(pol(200, R * .55), "E", font=f(18), fill=(242, 90, 60), anchor="mm")
        d.text(pol(340, R * .55), "F", font=f(18), fill=(246, 240, 228), anchor="mm")
        d.text((c, c * .62), "FUEL", font=f(11), fill=(180, 180, 186), anchor="mm")
        for k, (lab, cc) in enumerate((("N", (60, 210, 100)), ("H", (70, 130, 250)), ("<>", (60, 210, 100)))):
            cx = c * (.55 + .45 * k); cy = c * 1.42; q = 12 * SS
            d.ellipse([cx-q, cy-q, cx+q, cy+q], fill=tuple(int(v * .35) for v in cc), outline=cc, width=SS)
            d.text((cx, cy), lab, font=f(11), fill=(230, 235, 235), anchor="mm")
        na = 290
    p1, p2 = pol(na, R * .80), pol(na + 180, R * .16)
    d.line([p2, p1], fill=(255, 120, 30), width=4 * SS)
    d.ellipse([c - 11*SS, c - 11*SS, c + 11*SS, c + 11*SS], fill=(40, 41, 46))
    alb[y:y+s, x:x+s] = np.asarray(im.resize((s, s), Image.LANCZOS), np.float32) / 255
    rgh[y:y+s, x:x+s] = 0.35; met[y:y+s, x:x+s] = 0; hgt[y:y+s, x:x+s] = 0


dial(296, 804, 200, True); dial(500, 804, 200, False)

# ---- badges -----------------------------------------------------------------
flat(704, 800, 192, 46, "#D6D8DC", 0.28, 0.25)
put(704, 800, mask_text(192, 46, [("RAJA", "Poppins-BoldItalic.ttf", 40, 96, 24, 7)]), col("#14163A"), 0.4, 0, 2)
flat(900, 800, 124, 46, "#15161C", 0.35, 0.0)
put(900, 800, mask_text(124, 46, [("110", "Poppins-BoldItalic.ttf", 38, 62, 25, 3)]), col("#F2A71B"), 0.35, 0, 1.5)

# ---- headlamp: painted reflector bowl, bulb and position lamp strip ----------
S0 = 168
yy, xx = np.mgrid[0:S0, 0:S0].astype(np.float32)
u, v = (xx / S0 - .5) * 2, (yy / S0 - .5) * 2
# chromed multi-facet bowl: metal, so it picks up the sky; bulb with a dark shield; position lamp strip on top
rr = np.hypot(u, (v - .12) * 1.02)
band = np.exp(-((v - .02) / .16) ** 2)                                   # dark horizon line seen in the bowl
fl = .5 + .5 * np.cos((u + 1) * 7 * np.pi)                                # soft vertical flutes
g = 0.66 - 0.30 * band + 0.16 * np.clip(v, -1, 1) + 0.10 * fl * np.clip(rr - .15, 0, .6)
g *= 1 - .60 * np.clip((np.maximum(np.abs(u), np.abs(v)) - .84) / .16, 0, 1)
g = np.clip(g, .10, 1)
bulb = np.clip((.105 - rr) / .03, 0, 1); ring_ = np.clip((.17 - rr) / .03, 0, 1) * (1 - bulb)
g = g * (1 - ring_) + .12 * ring_; g = g * (1 - bulb) + 1.0 * bulb
strip = ((v > -.80) & (v < -.62) & (np.abs(u) < .72)).astype(np.float32); gap = ((v > -.87) & (v < -.55) & (np.abs(u) < .78)).astype(np.float32) - strip
g = g * (1 - gap) + .04 * gap; g = g * (1 - strip) + (.74 + .2 * (np.sin(u * 40) > 0)) * strip
sl = (slice(852, 852 + S0), slice(704, 704 + S0))
alb[sl] = g[..., None] * np.array([1.0, .99, .97], np.float32); rgh[sl] = .10; met[sl] = .85 * (1 - np.maximum(np.maximum(bulb, strip), gap))
hgt[sl] = 2.2 * np.abs(np.sin((u + 1) * 3.5 * np.pi)) * (rr > .18) * (1 - strip) * (1 - gap)

# ---- tail lens: ribbed ---------------------------------------------------------
flat(880, 936, 88, 88, "#FFFFFF", 0.10, 0)
fx = np.arange(88) / 88
hgt[936:1024, 880:968] = (2.0 * np.abs(np.sin(fx * np.pi * 9)))[None, :] + 1.2 * np.abs(np.sin(fx * np.pi * 5))[:, None]

# ---- exhaust heat shield, slotted ------------------------------------------
sx, sy, sw, sh = 880, 850, 144, 82
surf(sx, sy, sw, sh, 0.20, 1, 0.08, 0.05, 40, 14)
im = Image.new("L", (sw * SS, sh * SS), 0); d = ImageDraw.Draw(im)
for i in range(6):
    x0 = 18 + i * 20
    d.line([(x0 * SS, 60 * SS), ((x0 + 9) * SS, 22 * SS)], fill=255, width=7 * SS)
    for q in ((x0, 60), (x0 + 9, 22)):
        d.ellipse([(q[0]-3.5)*SS, (q[1]-3.5)*SS, (q[0]+3.5)*SS, (q[1]+3.5)*SS], fill=255)
put(sx, sy, np.asarray(im.resize((sw, sh), Image.LANCZOS), np.float32) / 255, col("#0b0b0c"), 0.8, 0.0, -3)

# ---- small flats: matte white, mirror, radiator-black mesh ------------------
flat(0, 984, 64, 40, "#FFFFFF", 0.45, 0)
flat(64, 984, 64, 40, "#FFFFFF", 0.03, 1)
flat(128, 984, 64, 40, "#FFFFFF", 0.12, 0)

# ---- write ------------------------------------------------------------------
gy = np.roll(hgt, -1, 0) - np.roll(hgt, 1, 0)
gx = np.roll(hgt, -1, 1) - np.roll(hgt, 1, 1)
nx, ny, nz = -gx * 0.35, gy * 0.35, np.ones_like(gx)
l = np.sqrt(nx**2 + ny**2 + nz**2)
nrm = np.stack([nx / l, ny / l, nz / l], -1) * 0.5 + 0.5
os.makedirs(OUT, exist_ok=True)
def save(a, n): Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)).save(os.path.join(OUT, n), optimize=True)
save(alb, "bike_albedo.png")
save(np.stack([np.ones_like(rgh), rgh, met], -1), "bike_orm.png")
save(nrm, "bike_normal.png")
print("textures ok")
