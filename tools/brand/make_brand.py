#!/usr/bin/env python3
"""Cuts the owner's RideWala logo (art/brand/ridewala_logo_owner.png) into what the game needs: the free-standing logo,
the start picture, and the launcher icon with the face of the rickshaw. Usage: make_brand.py   (pip: pillow numpy scipy)"""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy.ndimage import label
HERE = os.path.dirname(os.path.abspath(__file__)); GAME = f"{HERE}/../../game/assets"; SRC = f"{HERE}/../../art/brand/ridewala_logo_owner.png"
NIGHT = np.array([0, 6, 32.0]); os.makedirs(f"{GAME}/brand", exist_ok=True)
im = Image.open(SRC).convert("RGB"); a = np.asarray(im).astype(float); far = np.sqrt(((a - NIGHT) ** 2).sum(2))

# --- the logo without its night: only what hangs together with the border goes
near, _ = label(far < 13); out = np.isin(near, np.unique(np.concatenate([near[0], near[-1], near[:, 0], near[:, -1]]))) & (near > 0)
alpha = Image.fromarray(np.where(out, 0, 255).astype("uint8")).filter(ImageFilter.GaussianBlur(.8))
logo = im.convert("RGBA"); logo.putalpha(alpha); box = Image.fromarray(((np.asarray(alpha) > 20) * (far > 30) * 255).astype("uint8")).getbbox(); box = (max(box[0] - 8, 0), max(box[1] - 8, 0), min(box[2] + 8, 1254), min(box[3] + 8, 1254))
logo = logo.crop(box); logo.save(f"{GAME}/brand/logo.png", optimize=True)
start = Image.new("RGB", (1600, 900), tuple(int(v) for v in NIGHT)); w = 860; s = logo.resize((w, logo.height * w // logo.width), Image.LANCZOS); start.paste(s, ((1600 - w) // 2, (900 - s.height) // 2 - 46), s)
f = ImageFont.truetype(os.environ.get('ANEK', '/home/claude/run/fonts/AnekLatin.ttf'), 50); f.set_variation_by_axes([112, 700])          # Anek Latin, OFL
d = ImageDraw.Draw(start); words = 'Apna Sheher.  Apni Sawari.  Apni Kamai.'; d.text((800 - d.textlength(words, f) / 2, 744), words, font=f, fill=(255, 176, 31)); start.save(f"{GAME}/brand/start.png", optimize=True)

# --- the rickshaw alone
FACE = [(411, 480), (411, 368), (414, 345), (424, 328), (440, 314), (494, 277), (508, 262), (528, 249), (560, 241), (625, 239), (700, 244), (760, 256), (787, 266), (802, 281), (815, 304), (820, 325), (822, 345), (826, 372),
        (831, 366), (830, 354), (838, 343), (851, 340), (866, 344), (875, 361), (871, 381), (857, 392), (848, 389), (834, 412), (831, 440), (833, 490), (831, 525), (824, 545), (819, 570), (808, 620), (794, 655), (785, 668), (770, 675), (736, 676),
        (729, 720), (724, 733), (706, 738), (668, 738), (651, 728), (641, 700), (640, 674), (560, 672), (532, 669), (512, 655), (504, 646), (452, 644), (450, 680), (440, 706), (430, 716), (412, 722), (407, 690), (409, 652), (403, 645), (407, 616), (420, 601), (424, 596), (419, 565), (414, 530)]
k = 4; m = Image.new("L", (1254 * k, 1254 * k)); ImageDraw.Draw(m).polygon([(x * k, y * k) for x, y in FACE], fill=255); m = m.resize((1254, 1254), Image.LANCZOS)
face = im.convert("RGBA"); face.putalpha(m); face = face.crop((398, 232, 882, 744)); face.save(f"{HERE}/../../art/brand/rickshaw_face.png")


def back(n):                                     # night with a lit sky behind the hood and the three colours of the word as a road
    y, x = np.mgrid[0:n * 2, 0:n * 2] / (n * 2); d = np.sqrt((x - .5) ** 2 + (y - .42) ** 2); t = np.clip(d / .72, 0, 1)[..., None]
    g = Image.fromarray(((1 - t) * np.array([62, 84, 190]) + t * np.array([4, 9, 40])).astype("uint8")); dr = ImageDraw.Draw(g)
    for col, y0 in (((242, 118, 18), .800), ((255, 236, 200), .850), ((20, 150, 70), .885)): dr.ellipse((-.45 * n * 2, y0 * n * 2, 1.45 * n * 2, (y0 + 1.1) * n * 2), fill=col)
    dr.ellipse((-.45 * n * 2, .915 * n * 2, 1.45 * n * 2, 2.1 * n * 2), fill=(8, 14, 44)); return g.resize((n, n), Image.LANCZOS)


def place(on, share, dy=0.0):
    h = int(on.height * share); f = face.resize((face.width * h // face.height, h), Image.LANCZOS); at = ((on.width - f.width) // 2, int((on.height - h) / 2 + dy * on.height))
    glow = Image.new("RGBA", on.size); glow.paste((0, 0, 12, 170), (at[0], at[1] + on.height // 60), f.getchannel("A")); on.alpha_composite(glow.filter(ImageFilter.GaussianBlur(on.height / 45))); on.alpha_composite(f, at); return on


back(432).save(f"{GAME}/icons/icon_background.png"); place(Image.new("RGBA", (432, 432)), .55).save(f"{GAME}/icons/icon_foreground.png")
for n, path in ((192, f"{GAME}/icons/icon.png"), (512, f"{HERE}/../../art/brand/store_icon_512.png")):
    p = place(back(n).convert("RGBA"), .80, -.01); r = Image.new("L", (n * 4, n * 4)); ImageDraw.Draw(r).rounded_rectangle((0, 0, n * 4 - 1, n * 4 - 1), n * 4 * .22, fill=255)
    if n == 192: p.putalpha(r.resize((n, n), Image.LANCZOS))
    (p if n == 192 else p.convert("RGB")).save(path)
print("logo", logo.size)
