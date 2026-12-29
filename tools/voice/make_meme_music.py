#!/usr/bin/env python3
"""Composes and plays the meme music game/assets/audio/meme/*.ogg and writes meme.json beside them.
Every instrument is computed, every melody is our own (written here as scale steps), no samples."""
import json, os
import numpy as np, soundfile as sf
from make_voice import lufs, SR
from make_comic import T, ph, noise, filt, drum, OUT

DIR = f"{OUT}/meme"
rng = np.random.default_rng(21)
#          steps of the scale in semitones
SCALES = {"happy": [0, 2, 4, 5, 7, 9, 11], "folk": [0, 2, 4, 7, 9], "sad": [0, 2, 3, 5, 7, 8, 10], "spicy": [0, 1, 4, 5, 7, 8, 11], "night": [0, 2, 3, 7, 9]}


def hz(step, scale, root):
    s = SCALES[scale]; return root * 2 ** ((s[step % len(s)] + 12 * (step // len(s))) / 12)


class Tape:
    def __init__(self, seconds, loop=False):
        self.x = np.zeros(int(round(seconds * SR))); self.loop = loop

    def put(self, at, y, g=1.0):
        i = int(round(at * SR)); n = len(self.x)
        if self.loop:
            np.add.at(self.x, (i + np.arange(len(y))) % n, g * y)
        else:
            m = min(len(y), n - i)
            if m > 0:
                self.x[i:i + m] += g * y[:m]


def shape(t, d, a, r):
    return np.minimum(1, t / a) * np.clip((d - t) / r, 0, 1)


def slide(f0, f1, t, s=.05):
    return f1 + (f0 - f1) * np.exp(-t / s)


def flute(f, d, frm=None):
    t = T(d); v = f if frm is None else slide(frm, f, t); v = v * (1 + .008 * np.sin(2 * np.pi * 5.2 * t) * np.clip(t / .25, 0, 1)); p = ph(v * np.ones(len(t)))
    return (np.sin(p) + .22 * np.sin(2 * p) + .07 * np.sin(3 * p) + .09 * filt(noise(t), f * .9, min(f * 2.6, 9000))) * shape(t, d, .045, .07)


def brass(f, d, frm=None, wah=0):
    t = T(d); v = f if frm is None else slide(frm, f, t, .07); p = ph(v * np.ones(len(t)) * (1 + .006 * np.sin(2 * np.pi * 5.5 * t)))
    o = np.clip(t / .06, .2, 1) * (1 if not wah else .45 + .55 * np.abs(np.sin(np.pi * wah * t)))
    return sum(np.sin(k * p + .1 * k) * np.exp(-k * .33 / o) for k in range(1, 14)) * shape(t, d, .02, .06) * 1.3


def reed(f, d, frm=None):                       # shehnai-like
    t = T(d); v = f if frm is None else slide(frm, f, t, .06); p = ph(v * np.ones(len(t)) * (1 + .013 * np.sin(2 * np.pi * 6.1 * t) * np.clip(t / .2, 0, 1)))
    x = sum(np.sin(k * p) / k ** .6 for k in range(1, 12)); x = .3 * x + filt(x, 900, 1600) + .6 * filt(x, 2500, 3400)
    return x * shape(t, d, .03, .06) * .7


def harmonium(f, d, sag=0):
    t = T(d); v = f * (1 - sag * (t / d) ** 2); x = 0
    for c in (.997, 1.003, 2.001):
        p = ph(v * c * np.ones(len(t))); x = x + sum(np.sin(k * p) / k for k in range(1, 9)) * (.5 if c > 1.5 else 1)
    return filt(x, 150, 3200) * shape(t, d, .06, .1) * (1 + .08 * np.sin(2 * np.pi * 4.4 * t)) * .5


def pluck(f, d=.7, bright=1.0):
    t = T(d); return sum(np.sin(2 * np.pi * f * k * t * (1 + .0004 * k * k)) * np.exp(-t * (4 + 2.6 * k / bright)) / k for k in range(1, 9)) * np.minimum(1, t / .002)


def bass(f, d):
    t = T(d); p = 2 * np.pi * f * t; return (np.sin(p) + .45 * np.sin(2 * p) + .2 * np.sin(3 * p)) * shape(t, d, .008, .05) * np.exp(-t * 2.2)


def both(a, b):
    y = np.zeros(max(len(a), len(b))); y[:len(a)] += a; y[:len(b)] += b; return y


def tabla(c):
    if c == "D":                                # both hands
        return both(tabla("g"), tabla("n"))
    if c == "g":                                # low drum with its rising "ge"
        t = T(.42); return 1.1 * np.sin(ph(82 + 46 * np.clip(t / .16, 0, 1) - 14 * t)) * np.exp(-t * 8) * np.minimum(1, t / .003)
    if c == "n":                                # ringing rim
        t = T(.3); return .6 * sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t * q) for f, a, q in ((372, 1, 14), (748, .7, 18), (1118, .4, 24))) + .2 * filt(noise(t), 1500, 5000) * np.exp(-t * 130)
    t = T(.09); return .55 * filt(noise(t), 500, 2600) * np.exp(-t * 60)        # "t", dry


def dhol(c):
    if c == "D":
        return both(1.3 * drum(130, 70, .45, 8, .1), dhol("k") * .6)
    if c == "d":
        return 1.0 * drum(120, 74, .35, 11, .08)
    t = T(.12); return (np.sin(ph(420 + 170 * np.exp(-t * 60))) + .8 * filt(noise(t), 1200, 4800)) * np.exp(-t * 38) * .8


def clap():
    t = T(.16); return filt(noise(t), 900, 3600) * (np.exp(-t * 32) + .8 * np.exp(-np.abs(t - .013) * 300) + .7 * np.exp(-np.abs(t - .026) * 300))


def jingle():
    t = T(.12); return filt(noise(t), 5500, 10500) * np.exp(-t * 34) * .6


def beats(tape, at, step, text, kit, g=1.0):
    for i, c in enumerate(text):
        if c not in ". ":
            tape.put(at + i * step, {"dhol": dhol, "tabla": tabla}[kit](c), g * rng.uniform(.88, 1.05))


def tune(tape, at, beat, notes, scale, root, voice, g=1.0, gap=.94):
    """notes: 'step:beats' words; '-' is a rest, '~' before a note slides into it from the one before."""
    last = None
    for w in notes.split():
        s, _, b = w.partition(":"); b = float(b or 1); glide = s.startswith("~"); s = s.lstrip("~")
        if s != "-":
            f = hz(int(s), scale, root)
            tape.put(at, voice(f, max(.08, b * beat * gap), last) if glide and last else voice(f, max(.08, b * beat * gap)), g); last = f
        at += b * beat
    return at


# ---------- stings ----------
def dhol_drop():
    t = Tape(3.4); beats(t, 0, .1, "k.k.kkkkkkkk", "dhol", .55); beats(t, 1.3, .13, "D.kD.kD.D.kkD", "dhol")
    for i in range(7): t.put(1.3 + .26 * i, clap(), .5)
    t.put(1.3, brass(147, .3)); t.put(2.86, brass(147, .5, 196), .9); return t.x


def flute_surprise():
    t = Tape(2.6); a = tune(t, 0, .12, "0 2 4 6 8 10", "folk", 523, flute, .8, .8); t.put(a, flute(hz(12, "folk", 523), .95, 700), 1); t.put(a, tabla("D"), .9)
    beats(t, 2.1, .11, "nnD", "tabla", .8); return t.x


def band_gag():                                  # a wedding band that trips over its own feet
    t = Tape(4.4); a = tune(t, 0, .19, "4 4 6:1 5 3:2 1 2 4:2", "happy", 233, brass, .8); beats(t, 0, .19, "D.k.D.kkD.D", "dhol", .7)
    t.put(a + .12, brass(233, .3, 262, 3), .8); t.put(a + .5, brass(207, 1.0, 233, 6), .9); t.put(a + 1.5, drum(120, 60, .5, 8, .5)); t.put(a + 1.56, filt(noise(T(.6)), 4500, None) * np.exp(-T(.6) * 7), .4); return t.x


def suspense_tabla():
    t = Tape(5.0); at = 0
    for i in range(22):
        t.put(at, tabla("gntn"[i % 4]), .45 + .025 * i); at += .33 * .9 ** i + .055
    t.put(0, harmonium(98, 3.6), .16); t.put(0, harmonium(103.8, 3.6), .10); t.put(min(at + .15, 4.1), tabla("D"), 1.5); t.put(min(at + .15, 4.1), bass(65, .8), .9); return t.x


def victory_shehnai():
    t = Tape(5.2); a = tune(t, 0, .2, "2 4 ~7:2 6 7 ~9:3 7 8 ~11:4", "happy", 349, reed, .75); beats(t, .4, .1, "D.kkD.kkDkDkD.D.DkkkDkDkD...D", "dhol", .75)
    for i in range(6): t.put(.8 + .4 * i, jingle(), .6)
    t.put(.8, harmonium(174.6, 2.6), .22); return t.x


def defeat_harmonium():
    t = Tape(5.0); a = tune(t, 0, .4, "4 3 ~2:1.5 - 1", "sad", 294, lambda f, d, frm=None: harmonium(f, d), .8); t.put(a, harmonium(277, 1.9, .13), .85); t.put(a, harmonium(138, 1.9, .13), .4)
    beats(t, 0, .4, "g.t.g", "tabla", .5); t.put(4.2, tabla("t"), .9); t.put(4.45, tabla("t"), .6); return t.x


def cow_parade():                                # stately bells and a very relaxed low brass
    t = Tape(4.6)
    for i, f in enumerate([620, 780, 620, 700, 780, 620]):
        q = T(.9); t.put(.62 * i, sum(a * np.sin(2 * np.pi * f * k * q) * np.exp(-q * d) for k, a, d in ((1, 1, 5), (2.41, .5, 8), (3.9, .3, 12))), .5)
    tune(t, .1, .62, "0:1.5 ~2:.5 1 ~-1:1.5 0:1.5", "folk", 116, brass, .7); return t.x


def coin_dance():
    t = Tape(2.8); tune(t, 0, .14, "0 2 4 5 4 2 5 7 9:2", "folk", 587, lambda f, d, frm=None: pluck(f, .6, 1.6), .8); beats(t, 0, .14, "D.nnD.nnD", "tabla", .7)
    for i in range(5): t.put(.28 * i + .14, jingle(), .7)
    q = T(1.2); t.put(1.5, (np.sin(2 * np.pi * 2217 * q) + .6 * np.sin(2 * np.pi * 2793 * q)) * np.exp(-q * 5), .4); return t.x


# ---------- loops ----------
def chase_groove():
    b = .27; bars = 12; t = Tape(bars * 8 * b, True)            # 25.9 s, about 111 quarter beats a minute, played in eighths
    for r in range(bars):
        at = r * 8 * b; beats(t, at, b / 2, ["D.kkd.k.D.kkdkkk", "D.kkd.kkD.k.dkDk"][r % 2], "dhol", .62)
        for i in range(8): t.put(at + i * b, jingle(), .35 if i % 2 else .55)
        root = [0, 0, -2, 1, 0, 0, 3, -1, 0, 0, -2, 1][r]
        for i, s in enumerate([0, 0, 4, 0, 2, 0, 1, -1]): t.put(at + i * b, bass(hz(root + s, "spicy", 73.4), b * .9), .75)
    for r, line in enumerate(["7 8 7 5 4 - 5 7", "8 7 5 4 ~3:2 - -", "7 8 9 8 7 - 8 5", "4 5 ~4:3 - - -"]):
        tune(t, (2 + 2 * r) * 8 * b, b, line, "spicy", 146.8, brass, .42, .7); tune(t, (3 + 2 * r) * 8 * b, b, "- - 4:.5 5:.5 7 - - 8:.5 7:.5 4", "spicy", 587, flute, .22, .8)
    return t.x


def sleepy_raga():
    b = .75; n = 44; t = Tape(n * b, True)                      # 33 s
    for i in range(0, n, 2):
        t.put(i * b, pluck([146.8, 220, 293.7, 146.8][(i // 2) % 4], 1.9, .7), .35)
    for i in range(0, n, 4): beats(t, i * b, b, "g.tn", "tabla", .32)
    for i in range(4): t.put(i * 11 * b, harmonium(146.8, 11 * b + .16), .07)
    tune(t, 1 * b, b, "4:3 ~5:1 4:2 2:1.5 1:.5 ~2:3 - 0:1 1 ~2:2 4 ~3:3 - 2 ~1:2 0:4 - 5:2 ~7:3 6:.5 5:.5 ~4:3 -", "night", 293.7, flute, .5); return t.x


def kite_day():
    b = .25; bars = 14; t = Tape(bars * 8 * b, True)            # 28 s, quick six-eight feel of our own over a straight clap
    for r in range(bars):
        at = r * 8 * b; beats(t, at, b / 2, ["D..k..D.D..k.k..", "D..k..D.d.kkD.k."][r % 2], "dhol", .5)
        for i in (2, 6): t.put(at + i * b, clap(), .4)
        for i in range(8): t.put(at + i * b, jingle(), .3)
        ch = [0, 0, 3, 0, 1, 3, 0][r % 7]
        for i in (0, 3, 6): t.put(at + i * b, bass(hz(ch, "folk", 98), b * 1.8), .7)
        for i, s in enumerate([0, 2, 4, 2, 5, 4, 2, 4]): t.put(at + i * b, pluck(hz(ch + s, "folk", 392), .45), .22)
    for r, line in enumerate(["5 7 8:2 7 5 4:2", "2 4 5:2 4 2 ~3:2", "5 7 8:2 10 8 7:2", "5 4 2 4 ~0:3 -", "10:2 8 7 8:2 5:2", "7 5 4 2 ~5:4"]):
        tune(t, (1 + 2 * r) * 8 * b, b, line, "folk", 392, reed if r % 3 == 2 else flute, .34 if r % 3 == 2 else .5, .88)
    return t.x


PIECES = {
    "dhol_drop": (dhol_drop, "sting", ["overtake", "drift", "combo_calm", "goal_step"]),
    "flute_surprise": (flute_surprise, "sting", ["pickup_wait", "wrong_turn", "uturn_wrong", "tip", "near_miss"]),
    "band_gag": (band_gag, "sting", ["crash_small", "crash_big", "horn_spam", "stunt_jump", "overtaken"]),
    "suspense_tabla": (suspense_tabla, "sting", ["police_near", "red_light_wait", "otp_wrong"]),
    "victory_shehnai": (victory_shehnai, "sting", ["mission_done", "high_rating", "day_record", "police_escape"]),
    "defeat_harmonium": (defeat_harmonium, "sting", ["mission_failed", "low_rating", "cancel", "engine_dead", "memo_signal", "memo_speeding", "memo_wrong_side"]),
    "cow_parade": (cow_parade, "sting", ["cow_ahead", "ride_slow"]),
    "coin_dance": (coin_dance, "sting", ["pay_cash", "pay_upi", "tip"]),
    "chase_groove": (chase_groove, "loop", ["police_chase"]),
    "sleepy_raga": (sleepy_raga, "loop", ["long_jam", "traffic_jam", "red_light_wait"]),
    "kite_day": (kite_day, "loop", ["ride_start"]),
}

if __name__ == "__main__":
    os.makedirs(DIR, exist_ok=True); meta = {}
    for name, (make, kind, events) in PIECES.items():
        x = make(); goal = -18 if kind == "sting" else -22
        if kind == "sting":
            x = filt(x, 45, None); e = np.where(np.abs(x) > np.abs(x).max() * .004)[0][-1]; x = x[:min(len(x), e + 600)]; n = int(.03 * SR); x[-n:] *= np.linspace(1, 0, n)
        for _ in range(4):
            x = x * 10 ** ((goal - lufs(x)) / 20); big = np.abs(x) > .6
            x[big] = np.sign(x[big]) * (.6 + .25 * np.tanh((np.abs(x[big]) - .6) / .25))
        p = f"{DIR}/{name}.ogg"; sf.write(p, x.astype(np.float32), SR, format="OGG", subtype="VORBIS", compression_level=.6)
        y, _ = sf.read(p); meta[f"{name}.ogg"] = {"events": events, "kind": kind, "s": round(len(y) / SR, 2)}
        note = f" seam {abs(y[0] - y[-1]):.3f}, usual step {np.percentile(np.abs(np.diff(y)), 95):.3f}, {len(y) - len(x)} samples off" if kind == "loop" else ""
        print(f"{name:17} {kind} {len(y) / SR:5.2f}s {lufs(y):.1f} LUFS peak {np.abs(y).max():.2f} {os.path.getsize(p) / 1e3:.0f} KB{note}")
    json.dump(meta, open(f"{DIR}/meme.json", "w"), indent=1)
