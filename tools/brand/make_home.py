"""Cuts the owner's final home screen (art/brand/ridewala_home_owner.png) into the parts the game draws alive.

python3 tools/brand/make_home.py            needs pillow, numpy, opencv-python
Writes game/assets/brand/home/: street.webp (the picture without buttons and words), city_*.webp, ride_*.webp.
The buttons, words and the logo are drawn by the game, so they work in every language and size.
"""
import os
import cv2, numpy as np
from PIL import Image, ImageDraw, ImageFont
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "../.."))
SRC = os.path.join(ROOT, "art/brand/ridewala_home_owner.png")
OUT = os.path.join(ROOT, "game/assets/brand/home")
FONT = os.path.join(ROOT, "game/assets/fonts/montserrat-latin-700.ttf")
NAVY = np.array([3, 11, 31], float)


def fill(img, boxes, grow=0):
    """Fills boxes from what surrounds them, then softens the filled part."""
    mask = np.zeros(img.shape[:2], np.uint8)
    for x0, y0, x1, y1 in boxes: mask[max(y0 - grow, 0):y1 + grow, max(x0 - grow, 0):x1 + grow] = 255
    small = cv2.resize(img, None, fx=.25, fy=.25, interpolation=cv2.INTER_AREA)
    m = (cv2.resize(mask, (small.shape[1], small.shape[0]), interpolation=cv2.INTER_NEAREST) > 0).astype(np.uint8) * 255
    m = cv2.dilate(m, np.ones((3, 3), np.uint8))
    done = cv2.resize(cv2.GaussianBlur(cv2.inpaint(small, m, 6, cv2.INPAINT_TELEA), (0, 0), 1.6), (img.shape[1], img.shape[0]), interpolation=cv2.INTER_CUBIC)
    soft = cv2.GaussianBlur(mask, (0, 0), 3).astype(float)[..., None] / 255
    hard = np.maximum(soft, (mask > 0)[..., None])
    return (img * (1 - hard) + done * hard).astype(np.uint8)


def sky(src):
    """The bar with its shadow leaves the sky: what is round it closes over the place, with a wide soft edge."""
    h, w = src.shape[:2]; mask = np.zeros((h, w), np.uint8); mask[8:118, 1196:1672] = 255
    c = src.astype(int); leaf = (c[..., 0] < c[..., 1]) & (c[..., 1] < 170); leaf[:, 1262:] = False; leaf[27:, 1212:] = False
    mask[cv2.dilate(leaf.astype(np.uint8), np.ones((3, 3), np.uint8)) > 0] = 0; mask[:30, :1262] = 0
    small = cv2.resize(src, (w // 8, h // 8), interpolation=cv2.INTER_AREA)
    m = (cv2.resize(mask, (w // 8, h // 8), interpolation=cv2.INTER_AREA) > 0).astype(np.uint8) * 255
    done = cv2.GaussianBlur(cv2.inpaint(small, m, 9, cv2.INPAINT_NS), (0, 0), 1.2)
    done = cv2.resize(done, (w, h), interpolation=cv2.INTER_CUBIC).astype(float)
    grain = np.random.default_rng(5).normal(0, 1.4, (h, w))[..., None]
    k = cv2.GaussianBlur(mask, (0, 0), 7).astype(float)[..., None] / 255; k = np.maximum(k, (cv2.erode(mask, np.ones((9, 9), np.uint8)) > 0)[..., None])
    k[(mask == 0) & leaf] = 0
    return np.clip(src * (1 - k) + (done + grain) * k, 0, 255).astype(np.uint8)


def street(src):
    img = sky(src)                                                            # language bar and settings on the sky
    img = fill(img, [(500, 640, 602, 776), (500, 795, 648, 918), (500, 418, 584, 580), (440, 286, 524, 330), (440, 398, 540, 408), (440, 606, 602, 616)])   # right ends of the cards on the pavement
    h, w = img.shape[:2]
    x = np.arange(w, dtype=float)[None, :]
    y = np.arange(h, dtype=float)[:, None]
    edge = np.interp(y, [0, 270, 340, 580, 640, 941], [500, 512, 560, 590, 605, 640])      # where the street starts to show
    k = np.clip((x - (edge - 60)) / 130.0, 0, 1); k = (k * k * (3 - 2 * k))[..., None]
    out = NAVY[::-1] * (1 - k) + img * k
    noise = np.random.default_rng(3).normal(0, .7, img.shape[:2])[..., None]                # no bands in the dark
    return np.clip(out + noise * (1 - k), 0, 255).astype(np.uint8)


def cut(src, box, scale=2):
    x0, y0, x1, y1 = box
    c = src[y0:y1, x0:x1]
    return cv2.resize(c, None, fx=scale, fy=scale, interpolation=cv2.INTER_LANCZOS4)


def words_out(src, box, low=120):
    """Takes bright letters out of a picture: only the strokes are filled, so the picture between them stays."""
    x0, y0, x1, y1 = box; out = src.copy(); c = out[y0:y1, x0:x1]
    m = (cv2.dilate((c.min(axis=2) > low).astype(np.uint8), np.ones((5, 5), np.uint8)) * 255)
    out[y0:y1, x0:x1] = cv2.inpaint(c, m, 5, cv2.INPAINT_TELEA)
    return out


def sign(img, text):
    """The board on the building of the second city gets the name of that city."""
    x0, y0, x1, y1 = 418, 452, 474, 488
    c = img[y0:y1, x0:x1].astype(int)
    m = (cv2.dilate(((c.max(axis=2) < 150) & (c[..., 0] > c[..., 2] + 8)).astype(np.uint8), np.ones((3, 3), np.uint8)) * 255)
    img[y0:y1, x0:x1] = cv2.inpaint(img[y0:y1, x0:x1], m, 4, cv2.INPAINT_TELEA)
    big = cv2.resize(img, None, fx=4, fy=4, interpolation=cv2.INTER_LANCZOS4)
    f = ImageFont.truetype(FONT, 90); w = int(f.getlength(text)) + 8
    t = Image.new("L", (w, 100), 0); ImageDraw.Draw(t).text((4, -6), text, font=f, fill=255)
    to = np.float32([[415, 466.5], [475, 450.5], [475, 460], [415, 475.5]]) * 4
    k = cv2.warpPerspective(np.array(t), cv2.getPerspectiveTransform(np.float32([[0, 0], [w, 0], [w, 100], [0, 100]]), to), (big.shape[1], big.shape[0]), flags=cv2.INTER_AREA)
    k = cv2.GaussianBlur(k, (0, 0), 1.0).astype(float)[..., None] / 255
    return cv2.resize((big * (1 - k) + np.array([88, 48, 24]) * k).astype(np.uint8), (img.shape[1], img.shape[0]), interpolation=cv2.INTER_AREA)


def ride(src, box):
    """A vehicle with the dark of its card, soft at the edge. The tyres are as dark as the card, so nothing is cut out."""
    c = cut(src, box); h, w = c.shape[:2]
    y, x = np.mgrid[0:h, 0:w]; d = np.minimum(np.minimum(x, w - 1 - x), np.minimum(y, h - 1 - y))
    return Image.fromarray(np.dstack([c[..., ::-1], (np.clip(d / 10.0, 0, 1) * 255).astype(np.uint8)]), "RGBA")


def main():
    os.makedirs(OUT, exist_ok=True)
    src = cv2.imread(SRC)
    s = Image.fromarray(street(src)[..., ::-1]); s.save(OUT + "/street.webp", quality=92, method=6); s.save("/tmp/street.png")
    # the picture of Ahmedabad: the word on the water goes, the game writes it itself
    a = words_out(src, (94, 524, 264, 560))
    Image.fromarray(cut(a, (45, 434, 309, 564))[..., ::-1]).save(OUT + "/city_ahmedabad.webp", quality=92, method=6)
    g = sign(words_out(src, (393, 524, 521, 564)), "GANDHINAGAR")
    Image.fromarray(cut(g, (338, 433, 570, 564))[..., ::-1]).save(OUT + "/city_sabarpur.webp", quality=92, method=6)
    for k, box in {"auto": (50, 646, 162, 736), "bike": (190, 646, 306, 736), "car": (328, 650, 452, 732)}.items():
        ride(src, box).save(OUT + "/ride_%s.webp" % k, quality=95, method=6)
    # the battery rickshaw is not in the owner's picture: art/erickshaw/render.py c card
    e = Image.open(os.path.join(ROOT, "art/erickshaw/renders/rc_card.png")); e = e.crop(e.getbbox()); e.thumbnail((224, 176), Image.LANCZOS)
    r, g, b, al = e.split(); e = Image.merge("RGBA", [x.point(lambda v: int(255 * (v / 255) ** .72)) for x in (r, g, b)] + [al])
    c = Image.new("RGBA", (224, 180)); c.alpha_composite(e, ((224 - e.width) // 2, 180 - e.height)); c.save(OUT + "/ride_erick.webp", quality=95, method=6)


main()
