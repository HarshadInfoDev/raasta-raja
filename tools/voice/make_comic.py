#!/usr/bin/env python3
"""Synthesises the comic effects game/assets/audio/comic_*.ogg. Everything is computed here, no samples."""
import os, sys
import numpy as np, soundfile as sf
from scipy.signal import butter, sosfilt
from make_voice import lufs, ROOT, SR

OUT = f"{ROOT}/game/assets/audio"
rng = np.random.default_rng(7)
T = lambda s: np.arange(int(s * SR)) / SR
ph = lambda hz: 2 * np.pi * np.cumsum(hz) / SR
noise = lambda t: rng.standard_normal(len(t))


def filt(x, lo, hi, n=2):
    if lo and hi:
        return sosfilt(butter(n, [lo, hi], "band", fs=SR, output="sos"), x)
    return sosfilt(butter(n, lo or hi, "high" if lo else "low", fs=SR, output="sos"), x)


def put(dst, at, x, g=1.0):
    i = int(at * SR); n = min(len(x), len(dst) - i)
    if n > 0:
        dst[i:i + n] += g * x[:n]


def boing():
    t = T(1.1); f = 150 + 190 * np.exp(-t * 2.2) * (1 + .55 * np.sin(2 * np.pi * (11 - 3 * t) * t))
    p = ph(f); return (np.sin(p) + .5 * np.sin(2.01 * p) + .3 * np.sin(3.98 * p) * np.exp(-t * 6)) * np.exp(-t * 3.2) * np.minimum(1, t / .004)


def scratch():
    t = T(.62); out = np.zeros(len(t)); u = np.interp(t, [0, .1, .19, .45, .62], [.15, 1, .1, 1, .0])
    n = noise(t); lo = filt(n, 500, 1400); hi = filt(n, 1800, 5200)
    tone = np.sin(ph(180 + 1500 * u ** 1.5)) + .5 * np.sin(ph(290 + 2300 * u ** 1.5))
    out = (lo * (1 - u) + hi * u) * 1.2 + .5 * tone * u
    return out * np.sqrt(u) * np.minimum(1, (.62 - t) / .02)


def brass(f, t, open_):
    p = ph(f); return sum(np.sin(k * p) * np.exp(-k * .42 / np.maximum(open_, .15)) for k in range(1, 12))


def sad_slide():
    out = np.zeros(int(1.95 * SR)); at = 0
    for i, (f, d) in enumerate([(311, .32), (294, .32), (277, .32), (262, .95)]):
        t = T(d); last = i == 3
        hz = f * (1 - (.10 * (t / d) ** 2 if last else .02 * t / d)) * (1 + (.022 if last else .004) * np.sin(2 * np.pi * 5.8 * t))
        op = .45 + .55 * np.abs(np.sin(np.pi * np.minimum(1, t / d * (1 if not last else 1.0))))
        put(out, at, brass(hz, t, op) * np.minimum(1, t / .03) * np.minimum(1, (d - t) / .06)); at += d
    return out


def drum(f0, f1, d, decay, snap):
    t = T(d); return np.sin(ph(f1 + (f0 - f1) * np.exp(-t * 35))) * np.exp(-t * decay) + snap * filt(noise(t), 1500, 7000) * np.exp(-t * 28)


def rimshot():
    out = np.zeros(int(1.15 * SR))
    put(out, 0, drum(260, 190, .25, 16, .7)); put(out, .14, drum(210, 140, .3, 14, .6))
    t = T(.8); cym = filt(noise(t), 4500, None) + .3 * sum(np.sin(2 * np.pi * f * t + f) for f in (3170, 4230, 5410, 6890, 7730))
    put(out, .33, drum(120, 70, .4, 12, .3), 1.1); put(out, .33, cym * np.exp(-t * 6), .55); return out


def whistle(up):
    t = T(.75); u = t / .75; f = 620 * (3.1 ** (u ** 1.2)) if up else 1950 * (3.6 ** (-(u ** .85)))
    f = f * (1 + .018 * np.sin(2 * np.pi * 7 * t)); p = ph(f)
    return (np.sin(p) + .12 * np.sin(2 * p) + .06 * filt(noise(t), 1200, 5000)) * np.minimum(1, t / .03) * np.minimum(1, (.75 - t) / .08)


def tiptoe():
    out = np.zeros(int(1.5 * SR))
    for i, f in enumerate([392, 330, 370, 311, 349, 294]):
        t = T(.28); pl = sum(np.sin(2 * np.pi * f * k * t) * np.exp(-t * (13 + 7 * k)) / k for k in (1, 2, 3, 4))
        put(out, .22 * i, pl * np.minimum(1, t / .002) + .15 * filt(noise(t), 700, 2500) * np.exp(-t * 90), .8 if i % 2 else 1)
    return out


def cash():
    out = np.zeros(int(1.2 * SR))
    for at in (0, .055):
        t = T(.08); put(out, at, filt(noise(t), 1200, 5200) * np.exp(-t * 60), .9)
    t = T(.95); put(out, .16, sum(a * np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, a, d in ((2093, 1, 5), (2637, .7, 5.5), (4310, .4, 9), (6120, .2, 14))), .8)
    for i in range(7):
        t = T(.12); put(out, .3 + .07 * i + rng.uniform(0, .03), np.sin(2 * np.pi * rng.uniform(3200, 5600) * t) * np.exp(-t * 45), .3)
    return out


def dhol():
    out = np.zeros(int(1.55 * SR)); step = .115
    for i, c in enumerate("D.kkD.kkDkDkD"):
        if c == "D":
            put(out, i * step, drum(135, 74, .4, 9, .12) * 1.3)
        if c in "kD":
            t = T(.12); put(out, i * step, (np.sin(ph(410 + 160 * np.exp(-t * 60))) + .8 * filt(noise(t), 1200, 4800)) * np.exp(-t * 38), .75 if c == "k" else .5)
    return out


def shehnai():
    t = T(1.05); f = np.interp(t, [0, .12, .3, .42, .6, .78, 1.05], [440, 587, 587, 698, 659, 784, 740])
    f = f * (1 + .017 * np.sin(2 * np.pi * 6.5 * t)); p = ph(f); x = sum(np.sin(k * p) / k ** .55 for k in range(1, 13))
    x = x * .25 + filt(x, 900, 1500) + .8 * filt(x, 2500, 3500) + .05 * noise(t)
    return x * np.minimum(1, t / .035) * np.minimum(1, (1.05 - t) / .1) * (.85 + .15 * np.sin(2 * np.pi * 6.5 * t))


def crowd(vowel, bend, d=1.2, n=16):
    t = T(d); out = np.zeros(len(t))
    for _ in range(n):
        f0 = rng.choice([115, 135, 160, 205, 235, 265]) * rng.uniform(.93, 1.07); late = rng.uniform(0, .13)
        f = f0 * np.interp(t, [0, .3 * d, d], [1, bend, .86]) * (1 + .012 * np.sin(2 * np.pi * rng.uniform(4, 6.5) * t + rng.uniform(0, 6)))
        p = ph(f) + rng.uniform(0, 6); v = np.zeros(len(t)); s = rng.uniform(.92, 1.12)
        for k in range(1, 22):
            hz = k * f0; g = sum(a * np.exp(-((hz - c * s) / w) ** 2) for c, a, w in vowel); v += np.sin(k * p) * (g + .01) / k ** .3
        out += v * np.clip((t - late) / .12, 0, 1) * np.clip((d - rng.uniform(0, .15) - t) / .35, 0, 1) * rng.uniform(.6, 1)
    return out + .25 * filt(noise(t), 400, 1500) * np.sin(np.pi * t / d) * np.std(out)


def sparkle():
    out = np.zeros(int(1.2 * SR))
    for i, m in enumerate([84, 88, 91, 95, 96, 100, 103]):
        f = 440 * 2 ** ((m - 69) / 12); t = T(.6); put(out, .06 * i, (np.sin(2 * np.pi * f * t) + .35 * np.sin(2 * np.pi * f * 2.76 * t) * np.exp(-t * 14)) * np.exp(-t * 7) * np.minimum(1, t / .002), .8)
    return out


def buzzer():
    t = T(.7); x = np.sign(np.sin(2 * np.pi * 117 * t)) + np.sign(np.sin(2 * np.pi * 123.5 * t)) + .5 * np.sign(np.sin(2 * np.pi * 234 * t))
    return filt(x, 120, 3200) * np.minimum(1, t / .005) * np.minimum(1, (.7 - t) / .03)


def wobble_stop():
    """The world runs down like a tape that loses its power."""
    t = T(.9); u = 1 - t / .9; f = 60 + 420 * u ** 1.6; p = ph(f)
    return (np.sin(p) + .5 * np.sin(1.5 * p) + .35 * np.sin(2.52 * p) + .1 * noise(t) * u) * np.minimum(1, t / .01) * np.minimum(1, (.9 - t) / .1)


OOH = [(330, 1, 130), (780, .35, 160)]
AAH = [(760, 1, 180), (1250, .6, 220), (2600, .15, 400)]
ALL = {"boing": boing, "scratch": scratch, "sad_slide": sad_slide, "rimshot": rimshot, "whistle_up": lambda: whistle(1), "whistle_down": lambda: whistle(0),
       "tiptoe": tiptoe, "cash": cash, "dhol": dhol, "shehnai": shehnai, "crowd_ooh": lambda: crowd(OOH, 1.18), "crowd_aww": lambda: crowd(AAH, 1.04, 1.1),
       "sparkle": sparkle, "buzzer": buzzer, "wobble_stop": wobble_stop}

if __name__ == "__main__":
    for name, make in ALL.items():
        x = np.asarray(make(), float); x = filt(x, 70, None)
        for _ in range(4):
            x *= 10 ** ((-18 - lufs(x)) / 20); big = np.abs(x) > .6
            x[big] = np.sign(x[big]) * (.6 + .25 * np.tanh((np.abs(x[big]) - .6) / .25))
        n = int(.012 * SR); x[-n:] *= np.linspace(1, 0, n)
        sf.write(f"{OUT}/comic_{name}.ogg", x.astype(np.float32), SR, format="OGG", subtype="VORBIS", compression_level=.6)
        y, _ = sf.read(f"{OUT}/comic_{name}.ogg"); print(f"{name:13} {len(y) / SR:.2f}s {lufs(y):.1f} LUFS peak {np.abs(y).max():.2f} {os.path.getsize(f'{OUT}/comic_{name}.ogg') / 1e3:.0f} KB")
