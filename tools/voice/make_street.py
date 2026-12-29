#!/usr/bin/env python3
"""Synthesises sirens, crash, glass, skid, crowd and radio sounds for accidents. Own patterns, no samples."""
import os
import numpy as np, soundfile as sf
from make_voice import lufs, SR
from make_comic import T, ph, noise, filt, put, crowd, drum, rng, OUT


def loop_filter(x, gain):
    """Filter by spectrum, so that end and start still fit together."""
    f = np.fft.rfftfreq(len(x), 1 / SR); return np.fft.irfft(np.fft.rfft(x) * gain(f), len(x))


def whole(hz, d):
    """The nearest pitch with whole turns in d seconds, so that the loop has no click."""
    return round(hz * d) / d


def horn(f, amps):
    p = 2 * np.pi * np.cumsum(f) / SR; return sum(a * np.sin(k * p) for k, a in enumerate(amps, 1))


def siren(tones, d, amps, glide, vib=0):
    """tones: (hz, seconds) one after another; glide: seconds from tone to tone; the whole cycle is d seconds."""
    n = int(d * SR); f = np.zeros(n); at = 0
    for hz, s in tones:
        f[int(at * SR):int((at + s) * SR)] = hz; at += s
    k = max(3, int(glide * SR)); w = np.hanning(k); w /= w.sum()
    f = np.fft.irfft(np.fft.rfft(f) * np.fft.rfft(np.roll(np.pad(w, (0, n - k)), -(k // 2))), n)
    if vib:
        f = f * (1 + vib * np.sin(2 * np.pi * whole(6, d) * np.arange(n) / SR))
    turns = f.sum() / SR; f = f * (round(turns) / turns)
    x = horn(f, amps); e = loop_filter(x, lambda q: 1 / (1 + (q / 3800) ** 4) * (q > 200))
    return e


def siren_police():      # quick: three short steps up and a long low answer
    return siren([(690, .22), (920, .22), (690, .22), (920, .22), (690, .22), (920, .22), (560, .68)] * 2, 4.0, (1, .55, .5, .25, .2), .03)


def siren_ambulance():   # calm: slow rise and fall between two tones a fourth apart
    return siren([(480, .8), (640, .8)] * 2, 3.2, (1, .15, .4, .08, .22), .22, .004)


def ring(freqs, d, decay):
    t = T(d); return sum(rng.uniform(.4, 1) * np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * np.exp(-t * decay * (.6 + f / 3000)) for f in freqs)


def crash(big):
    d = 1.9 if big else .8; out = np.zeros(int(d * SR)); hits = [(0, 1), (.09, .6), (.23, .45), (.42, .3)] if big else [(0, 1), (.07, .35)]
    for at, g in hits:
        put(out, at, drum(170, 44 if big else 72, .6, 7 if big else 13, 0) * 1.4 * g)
        t = T(.45); put(out, at, filt(noise(t), 220, 2600) * np.exp(-t * (11 if big else 20)) * g)
        put(out, at + .004, ring(rng.uniform(260, 3400, 14), .8, 9 if big else 16) * .16 * g)
    if big:
        t = T(.9); put(out, .12, filt(noise(t), 700, 4200) * np.abs(filt(noise(t), None, 28)) ** 1.5 * 9 * np.exp(-t * 3.2), .5)
        put(out, .16, glass(1.5), .35)
    return out


def glass(d=1.4):
    out = np.zeros(int(d * SR)); t = T(.12); put(out, 0, filt(noise(t), 2500, 10500) * np.exp(-t * 45), 1.2)
    for _ in range(70):
        at = rng.exponential(.24); t = T(.2); f = rng.uniform(2600, 9500)
        if at < d - .2:
            put(out, at, (np.sin(2 * np.pi * f * t) + .5 * np.sin(2 * np.pi * f * 1.47 * t)) * np.exp(-t * rng.uniform(25, 80)), rng.uniform(.1, .5) * np.exp(-at * 1.6))
    return out


def skid_long():
    d = 2.2; t = T(d); u = t / d; f = (1050 - 330 * u) * (1 + .03 * filt(noise(t), None, 14) / .03 * .3 + .012 * np.sin(2 * np.pi * 27 * t)); p = ph(f)
    x = np.sin(p + .8 * np.sin(p)) + .5 * np.sin(1.52 * p + 1) + .35 * np.sin(2.31 * p) + .9 * filt(noise(t), 700, 3600)
    return x * (.8 + .2 * np.sin(2 * np.pi * 9 * t)) * np.minimum(1, t / .05) * np.minimum(1, (d - t) / .5) ** 1.3


def crowd_murmur():
    d = 5.0; n = int(d * SR); out = np.zeros(n); t = np.arange(n) / SR
    for _ in range(34):                       # each voice: a chain of made-up syllables, wrapped round the end
        f0 = rng.choice([105, 120, 140, 185, 210, 235]) * rng.uniform(.92, 1.08); at = rng.uniform(0, d); left = d * rng.uniform(.45, .8); lvl = rng.uniform(.35, 1)
        while left > 0:
            s = rng.uniform(.11, .26); q = T(s); f = f0 * rng.uniform(.88, 1.16) * (1 + .1 * (.5 - q / s)); p = ph(f)
            F1, F2 = rng.uniform(300, 750), rng.uniform(900, 2100)
            v = sum(np.sin(k * p) * (np.exp(-((k * f0 - F1) / 130) ** 2) + .4 * np.exp(-((k * f0 - F2) / 220) ** 2) + .01) for k in range(1, 20)) * np.sin(np.pi * q / s) ** .7
            i = (int(at * SR) + np.arange(len(v))) % n; out[i] += v * lvl
            pause = rng.uniform(.0, .05) if rng.random() < .8 else rng.uniform(.2, .6); at += s + pause; left -= s + pause
    return loop_filter(out + .06 * np.std(out) * rng.standard_normal(n), lambda q: 1 / (1 + (q / 2200) ** 4) * (q > 90))


def radio_chirp():
    out = np.zeros(int(.62 * SR)); t = T(.07)
    for at, f in ((.0, 1320), (.085, 1760)):
        put(out, at, np.sin(2 * np.pi * f * t) * np.minimum(1, t / .004) * np.minimum(1, (.07 - t) / .01))
    t = T(.36); put(out, .18, filt(noise(t), 500, 2800) * (.55 + .45 * np.abs(filt(noise(t), None, 25)) / .05).clip(0, 1.4) * np.minimum(1, t / .01) * np.minimum(1, (.36 - t) / .02), .55)
    t = T(.03); put(out, .56, np.sin(2 * np.pi * 980 * t) * np.hanning(len(t)), .7); return out


LOOPS = {"siren_police": siren_police, "siren_ambulance": siren_ambulance, "crowd_murmur": crowd_murmur}
ONCE = {"crash_small": lambda: crash(False), "crash_big": lambda: crash(True), "glass": glass, "skid_long": skid_long, "radio_chirp": radio_chirp}
for name, make in {**LOOPS, **ONCE}.items():
    x = np.asarray(make(), float)
    if name in ONCE:
        x = filt(x, 38, None)
    for _ in range(4):
        x *= 10 ** ((-18 - lufs(x)) / 20); big = np.abs(x) > .6
        x[big] = np.sign(x[big]) * (.6 + .25 * np.tanh((np.abs(x[big]) - .6) / .25))
    if name in ONCE:
        n = int(.015 * SR); x[-n:] *= np.linspace(1, 0, n)
    p = f"{OUT}/{name}.ogg"
    sf.write(p, x.astype(np.float32), SR, format="OGG", subtype="VORBIS", compression_level=.5)
    y, _ = sf.read(p)
    while np.abs(y).max() > .92:                # the codec can overshoot a sharp hit
        x *= .92; sf.write(p, x.astype(np.float32), SR, format="OGG", subtype="VORBIS", compression_level=.5); y, _ = sf.read(p)
    step = np.abs(np.diff(y)); seam = abs(y[0] - y[-1])
    note = f" samples {len(y)}/{len(x)}, seam {seam:.3f} against a usual step of {np.percentile(step, 95):.3f}" if name in LOOPS else ""
    print(f"{name:16} {len(y) / SR:.2f}s {lufs(y):.1f} LUFS peak {np.abs(y).max():.2f} {os.path.getsize(p) / 1e3:.0f} KB{note}")
