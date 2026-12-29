"""Cloth, leather, hair and skin colours, drawn from formulas. Input positions are in metres on the cloth (u across, v up).
A fabric returns (rgb 0..1 as sRGB, tint strength 0..1, roughness). Tint 1 means the game may recolour that spot."""
import numpy as np
from scipy.ndimage import gaussian_filter, map_coordinates

_n = {}


def noise(u, v, size, seed=0):
    """Smooth random field, about -1..1, with features of `size` metres. Repeats after 64 features."""
    if seed not in _n:
        a = gaussian_filter(np.random.default_rng(seed + 11).normal(size=(256, 256)), 2.0, mode="wrap"); _n[seed] = a / a.std() / 2.2
    return map_coordinates(_n[seed], [np.mod(v / size * 4, 256), np.mod(u / size * 4, 256)], order=1, mode="wrap")


def cells(u, v, sx, sy, drop=True):
    """Repeating motif cells, every second column shifted by half: local coordinates -.5..5 and a random number per cell."""
    i = np.floor(u / sx); w = v / sy + (np.mod(i, 2) * .5 if drop else 0); j = np.floor(w)
    return u / sx - i - .5, w - j - .5, np.mod(np.sin(i * 12.9 + j * 78.2) * 43758.5, 1)


def C(*c): return np.array(c, float) / 255


def mix(a, b, t): return a + (b - a) * np.clip(t, 0, 1)[..., None]


def step(x, w=.12): return np.clip(x / w + .5, 0, 1)


def flower(x, y, n=5, r=.30, k=.32):
    a = np.arctan2(y, x); d = np.hypot(x, y); return step(r * (1 - k + k * np.cos(a * n)) - d, .10), step(.08 - d, .05)


def plain(base, u, v, slub=.05, seed=0):
    k = 1 + slub * noise(u, v, .05, seed) + slub * .7 * noise(u, v * .25, .010, seed + 1)
    return base * k[..., None]


def fabric(name, u, v, border=None):
    """`border`: distance in metres from the nearest finished edge of a saree or scarf, along and across, or None."""
    o = np.ones(u.shape); r = .86 * o; t = o.copy(); base = {
        "khaki": C(176, 148, 104), "khaki_dark": C(148, 122, 84), "charcoal": C(120, 122, 128), "taupe": C(176, 158, 138), "cream_plain": C(224, 212, 186), "white": C(222, 220, 214),
        "ivory": C(222, 214, 198), "navy": C(96, 104, 136), "police_khaki": C(172, 146, 100), "police_dark": C(152, 127, 85), "medic_blue": C(150, 190, 220), "medic_navy": C(42, 50, 82), "black": C(84, 82, 88)}.get(name)
    if name in ("denim", "denim_dark"):
        k = .62 + .10 * noise(u, v, .09, 3) + .07 * noise(u, v * .12, .006, 4) + .04 * np.sin((u + v) * 2 * np.pi / .0035)
        c = mix(np.broadcast_to(C(44, 62, 98), u.shape + (3,)), C(150, 172, 204), k) if name == "denim" else mix(np.broadcast_to(C(24, 28, 44), u.shape + (3,)), C(84, 94, 122), k)
        return c, o * 0, r
    if base is not None: return plain(base, u, v, .035 if name in ("white", "ivory") else .055), t, r
    if name == "sky_stripe":
        s = step(np.abs(np.mod(u / .0125, 1) - .5) - .36, .12); return mix(plain(C(196, 216, 238), u, v, .03), C(84, 120, 176), s * .75), t * 0, r
    if name == "maroon_check":
        a = step(np.abs(np.mod(u / .055, 1) - .5) - .30, .05); b = step(np.abs(np.mod(v / .055, 1) - .5) - .30, .05); f = np.maximum(step(np.abs(np.mod(u / .055 + .5, 1) - .5) - .47, .02), step(np.abs(np.mod(v / .055 + .5, 1) - .5) - .47, .02))
        c = mix(plain(C(214, 200, 186), u, v, .03), C(122, 34, 42), (a + b) * .5); return mix(c, C(44, 40, 60), f * .6), t * 0, r
    if name in ("teal_tee", "coral_tee"): return plain(C(226, 226, 226), u, v, .04), t, r
    if name in ("indigo_block", "mustard_block"):
        g, m, k = (C(46, 56, 104), C(206, 208, 214), C(120, 134, 184)) if name == "indigo_block" else (C(206, 146, 38), C(120, 30, 34), C(246, 228, 184))
        x, y, q = cells(u, v, .044, .050); p, h = flower(x, y, 6, .34, .30); d = step(.045 - np.hypot(np.abs(x) - .5, y), .03)
        c = mix(plain(g, u, v, .06), m, p * .9); return mix(mix(c, k, h), k, d * .8), t * 0, r
    if name == "rose_print":
        x, y, q = cells(u, v, .052, .058); p, h = flower(x + (q - .5) * .2, y, 5, .27, .28); lf = step(.13 - np.hypot(x * 1.0 - .24, (y + .26) * 2.4), .06)
        c = mix(plain(C(214, 92, 122), u, v, .05), C(98, 130, 74), lf * .8); c = mix(c, C(250, 236, 226), p * .95); return mix(c, C(236, 176, 64), h), t * 0, r
    if name == "blouse_gold":
        x, y, q = cells(u, v, .020, .020); return mix(plain(C(228, 218, 200), u, v, .05), C(255, 250, 224), step(.16 - np.hypot(x, y), .1) * .7), t, .62 * o
    if name in ("saree_green", "saree_cream", "dupatta_teal"):
        g, z, z2 = {"saree_green": (C(20, 98, 74), C(198, 150, 52), C(140, 24, 42)), "saree_cream": (C(226, 212, 182), C(168, 62, 44), C(196, 158, 78)), "dupatta_teal": (C(38, 132, 140), C(232, 196, 110), C(206, 78, 104))}[name]
        x, y, q = cells(u, v, .060, .066); p, h = flower(x, y, 4, .16, .35); c = mix(plain(g, u, v, .06), z, p * .85); r = .66 * o - .10 * p
        if border is not None:
            e, along = border; w = .052 if name != "dupatta_teal" else .026
            b = step(w - e, .003); c = mix(c, z, b)
            x, y, _ = cells(along, e - w * .5, w * .8, w * .8, False); c = mix(c, z2, step(.24 - np.abs(x) - np.abs(y), .10) * b * (np.abs(e - w * .5) < w * .4) * .9); c = mix(c, z2, step(.0035 - np.abs(e - w * .16), .002) * b); c = mix(c, z2, step(.0035 - np.abs(e - w * .86), .002) * b); r = np.where(b > .5, .46, r)
        return c, t * 0, r
    raise KeyError(name)


LEATHER = {"brown": C(96, 58, 34), "black": C(36, 32, 32), "tan": C(150, 100, 62)}
HAIR = {"black": C(26, 21, 19), "darkbrown": C(46, 32, 24), "salt": C(64, 60, 58), "grey": C(118, 115, 111), "white": C(160, 157, 152)}


def strands(u, v, colour, across=.0022, length=.11, seed=5, grey=0.0):
    """Hair along v. u and v in metres. Returns colour, height, and a 0..1 field for ragged edges."""
    a = noise(u, v * across / length, across * 2.0, seed); b = noise(u, v * across / length, across * 5, seed + 1); c = noise(u, v * .06, .016, seed + 2)
    k = np.clip(1 + .42 * a + .26 * b + .22 * c, .25, 2.2); col = colour * k[..., None]
    if grey > 0: col = mix(col, C(186, 183, 178) * (1 + .2 * a)[..., None], step(b * .8 + a * .5 - (1 - grey * 1.5), .5))
    return np.clip(col, 0, 1), a * .6 + b * .8, .5 + .5 * a


def lin(c): return np.where(c <= .04045, c / 12.92, ((np.maximum(c, 0) + .055) / 1.055) ** 2.4)


def srgb(c): c = np.clip(c, 0, 1); return np.where(c <= .0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - .055)


def skin_tone(tex, mean, tone):
    """Moves a skin photo to another complexion: keeps the pattern, sets the average. tex sRGB, mean/tone linear averages."""
    q = lin(tex) / mean; lum = q @ np.array([.3, .59, .11]); t = np.array(tone)
    ## Darker skin shows less redness contrast and slightly warmer shadows.
    out = t * (q * .80 + lum[..., None] * .20) ** .92; return srgb(out)
