#!/usr/bin/env python3
"""Synthesises every sound of the game. Python + numpy only, original work, no samples.

  python3 tools/make_audio.py            write all WAVs to game/assets/audio and check them
  python3 tools/make_audio.py engine_car horn_car    write only the sounds whose names start like this, then check all
  python3 tools/make_audio.py --check    only check the files on disk

Loops are seamless by construction: every loop is built on a circle. Pulses wrap around the end,
filters run through the FFT (which is periodic), and tones complete a whole number of turns.
"""
import os
import sys
import wave
import numpy as np

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "game", "assets", "audio")
SR = 44100
LOW_SR = 22050
SIZE_LIMIT = 6 * 1024 * 1024
PEAK_LIMIT = 0.92
JOIN_LIMIT = 5.0

# ---------------------------------------------------------------- building blocks


def shaped_noise(n, sr, gain_of_hz, rng):
    """Periodic noise of n samples with the given amplitude spectrum, unit RMS."""
    f = np.fft.rfftfreq(n, 1.0 / sr)
    spec = gain_of_hz(f) * np.exp(2j * np.pi * rng.random(len(f)))
    spec[0] = 0.0
    x = np.fft.irfft(spec, n)
    return x / np.sqrt(np.mean(x * x))


def band(lo, hi, order=2):
    """Smooth band-pass amplitude curve."""
    def g(f):
        f = np.maximum(f, 1e-3)
        return 1.0 / np.sqrt((1.0 + (lo / f) ** (2 * order)) * (1.0 + (f / hi) ** (2 * order)))
    return g


def circ_filter(x, sr, gain_of_hz):
    f = np.fft.rfftfreq(len(x), 1.0 / sr)
    g = gain_of_hz(f)
    g[0] = 0.0
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def circ_conv(x, ir):
    """Convolution whose tail wraps from the end of the loop back to its start."""
    n = len(x)
    wrapped = np.zeros(n)
    np.add.at(wrapped, np.arange(len(ir)) % n, ir)
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(wrapped), n)


def circ_add(dst, at, src):
    np.add.at(dst, (int(at) + np.arange(len(src))) % len(dst), src)


def modes(sr, seconds, table):
    """Sum of damped sines: (hz, decay seconds, gain)."""
    t = np.arange(int(sr * seconds)) / sr
    return sum(g * np.exp(-t / d) * np.sin(2 * np.pi * hz * t) for hz, d, g in table)


def turns(sr, n, hz):
    """Phase of a tone rounded to a whole number of turns over the loop."""
    return 2 * np.pi * round(hz * n / sr) * np.arange(n) / n


def level(x, rms, peak=PEAK_LIMIT):
    """Scales to an RMS level; if that would exceed the peak, the peaks are rounded off smoothly."""
    x = x - np.mean(x)
    x = x * (rms / np.sqrt(np.mean(x * x)))
    if np.max(np.abs(x)) > peak:
        x = peak * np.tanh(x / peak)
    return x


def quiet_start(x):
    """Turns the loop so that it begins at a rising zero crossing in a quiet, uneventful moment."""
    env = circ_conv(np.abs(x), np.ones(256) / 256)
    cross = np.where((x <= 0) & (np.roll(x, -1) > 0))[0]
    calm = cross[np.argsort(env[(cross + 128) % len(x)])[:40]]
    return min((np.roll(x, -(c + 1)) for c in calm), key=join_report)


def fade(x, sr, start=0.001, end=0.01):
    a, b = max(1, int(sr * start)), max(1, int(sr * end))
    x = x.copy()
    x[:a] *= np.linspace(0, 1, a)
    x[-b:] *= np.linspace(1, 0, b)
    return x


# ---------------------------------------------------------------- engines

ENGINES = {
    "auto": {
        # Exhaust pipe and tin body resonances. A long, hollow, low "putter".
        "pipe": [(88, 0.016, 0.5), (176, 0.013, 0.8), (335, 0.010, 1.0), (610, 0.0075, 0.9),
                 (1050, 0.005, 0.7), (1820, 0.0032, 0.42)],
        "body": [(142, 0.024, 0.15), (268, 0.022, 0.28), (455, 0.018, 0.3)],
        "tick": [(2300, 0.0022, 0.6), (3900, 0.0014, 0.5)],
        "whine": 7.5, "noise": (500, 3200), "rattle": 0.05,
        "layers": {"idle": 1100, "low": 2300, "mid": 3800, "high": 5400},
    },
    "bike": {
        # Shorter pipe, higher and tighter.
        "pipe": [(128, 0.012, 0.35), (262, 0.010, 0.8), (520, 0.008, 1.0), (980, 0.0055, 0.9),
                 (1760, 0.0036, 0.6), (2900, 0.0022, 0.32)],
        "body": [(210, 0.018, 0.1), (640, 0.014, 0.16)],
        "tick": [(3100, 0.0018, 0.7), (5200, 0.001, 0.5)],
        "whine": 11.0, "noise": (800, 5200), "rattle": 0.02,
        "layers": {"idle": 1400, "low": 3200, "mid": 5400, "high": 7800},
    },
    "car": {
        # Three cylinders through a long pipe with two boxes: low, round and even, heard from behind a bonnet.
        "cylinders": 3,
        "pipe": [(105, 0.012, 0.32), (225, 0.009, 0.66), (390, 0.0065, 1.0), (640, 0.0050, 0.95), (1020, 0.0036, 0.6),
                 (1600, 0.0024, 0.28)],
        "body": [(160, 0.014, 0.08), (460, 0.010, 0.16)],
        "tick": [(1900, 0.0020, 0.5), (3300, 0.0012, 0.3)],
        "whine": 9.0, "noise": (450, 2800), "rattle": 0.015,
        "layers": {"idle": 850, "low": 2000, "mid": 3500, "high": 5200},
    },
}


def engine(kind, layer, rng):
    e = ENGINES[kind]
    rpm = e["layers"][layer]
    step = {"idle": 0, "low": 1, "mid": 2, "high": 3}[layer]
    fire_hz = rpm / 120.0 * e.get("cylinders", 1)      # each four-stroke cylinder fires every second turn
    cycles = round(3.0 * fire_hz)
    n = round(cycles / fire_hz * SR)
    period = n / cycles
    time_jitter = [0.045, 0.018, 0.008, 0.005][step]
    amp_jitter = [0.20, 0.11, 0.07, 0.05][step]
    pulses, bursts = np.zeros(n), np.zeros(n)
    ticks = np.zeros(n)
    # The pressure pulse gets shorter as the engine speeds up.
    width = int(SR * [0.0042, 0.0030, 0.0022, 0.0017][step])
    u = np.arange(width) / width
    puff = np.sin(np.pi * u ** 0.55) * (1 - u) ** 0.8
    burst_env = np.exp(-np.arange(int(SR * 0.02)) / (SR * 0.0045))
    for k in range(cycles):
        at = (k + rng.normal(0, time_jitter)) * period
        a = max(0.3, 1.0 + rng.normal(0, amp_jitter))
        circ_add(pulses, at, puff * a)
        circ_add(bursts, at, burst_env * a)
        circ_add(ticks, at + period * 0.27, [0.55])
        circ_add(ticks, at + period * 0.71, [0.4 * a])
    dry = circ_filter(pulses, SR, band(30, 6000, 1))
    exhaust = circ_conv(dry, modes(SR, 0.25, e["pipe"])) + 0.5 * circ_conv(dry, modes(SR, 0.3, e["body"]))
    exhaust /= np.sqrt(np.mean(exhaust ** 2))
    hiss = shaped_noise(n, SR, band(*e["noise"], 1), rng) * bursts
    hiss /= np.sqrt(np.mean(hiss ** 2))
    valves = circ_conv(ticks, modes(SR, 0.03, e["tick"]))
    valves /= np.sqrt(np.mean(valves ** 2))
    # Gear whine follows the crank, wobbling once per firing.
    crank = turns(SR, n, rpm / 60.0 * e["whine"])
    wobble = 1.0 + 0.4 * np.sin(2 * np.pi * cycles * np.arange(n) / n)
    whine = (np.sin(crank) + 0.4 * np.sin(2 * crank + 0.7)) * wobble
    # Intake roar grows with speed.
    roar = shaped_noise(n, SR, band(180, 1400, 1), rng) * (1.0 + 0.7 * np.sin(2 * np.pi * cycles * np.arange(n) / n + 1.0))
    x = exhaust
    x = x + [0.13, 0.17, 0.21, 0.25][step] * hiss
    x = x + [0.10, 0.08, 0.07, 0.06][step] * valves
    x = x + [0.02, 0.035, 0.05, 0.06][step] * whine
    x = x + [0.05, 0.09, 0.14, 0.19][step] * roar
    if e["rattle"] > 0:
        shake = shaped_noise(n, SR, band(1500, 4500, 1), rng)
        x = x + e["rattle"] * shake * (0.4 + np.abs(circ_filter(exhaust, SR, band(30, 200, 1))))
    # A phone speaker plays almost nothing under 250 Hz, so the character has to sit above that.
    x = circ_filter(x, SR, lambda f: band(45, 9000, 1)(f) * (0.24 + 1.0 / (1.0 + (330.0 / np.maximum(f, 1.0)) ** 2)))
    x = x / np.sqrt(np.mean(x * x))
    x = 3.6 * np.tanh(x / 3.6)                  # the muffler rounds off the hardest puffs
    return quiet_start(level(x, [0.17, 0.19, 0.20, 0.21][step]))


# ---------------------------------------------------------------- electric motor
MOTOR = {"idle": 300, "low": 1000, "mid": 2000, "high": 3000}


def motor(layer, rng):
    """A hub motor with a worn reduction gear: no beat at all, a rising whine and a little tyre-like hush."""
    rpm = MOTOR[layer]
    rev = rpm / 60.0
    n = round(round(2.4 * rev) / rev * SR)
    x = np.zeros(n)
    # Gear teeth, their overtone, and the magnets passing by; each breathes a little, a whole number of times per loop.
    for k, (order, gain) in enumerate([(9, 0.55), (18, 0.42), (27, 0.16), (44, 0.30), (88, 0.12)]):
        hz = order * rev
        if hz > 7000: continue
        sway = 1.0 + 0.22 * np.sin(2 * np.pi * (3 + 2 * k) * np.arange(n) / n + rng.uniform(0, 6.28))
        x += gain * sway * np.sin(turns(SR, n, hz) + 0.10 * np.sin(2 * np.pi * (5 + k) * np.arange(n) / n)) * (1.0 if hz > 120 else hz / 120)
    hush = shaped_noise(n, SR, band(300, 2600, 1), rng)
    x = x / np.sqrt(np.mean(x ** 2)) + hush / np.sqrt(np.mean(hush ** 2)) * {"idle": 0.5, "low": 0.35, "mid": 0.30, "high": 0.32}[layer]
    return level(x, 0.13)


def bulb_horn(rng):
    """A brass horn with a rubber bulb: "paa-pom". Squeezing sounds bright and a little sharp, letting go falls back."""
    n = round(0.98 * SR)
    t = np.arange(n) / SR
    env, hz = np.zeros(n), np.full(n, 240.0)
    for start, length, top, low, loud in [(0.0, 0.40, 262.0, 236.0, 1.0), (0.46, 0.44, 212.0, 178.0, 0.9)]:
        u = np.clip((t - start) / length, 0, 1)
        on = (t >= start) & (t < start + length)
        env[on] = (loud * np.sin(np.pi * u ** 0.42) ** 0.8)[on]
        hz[on] = (low + (top - low) * np.exp(-((u - 0.22) / 0.30) ** 2))[on]
    phase = 2 * np.pi * np.cumsum(hz) / SR
    reed = np.tanh(3.2 * np.sin(phase) + 1.1 * np.sin(2 * phase + 0.4))
    def bell(f):          # what the brass funnel lets out: it honks where small speakers can follow
        g = 0.10
        for c, w, a in [(720, 260, 1.0), (1450, 380, 1.0), (2500, 520, 0.6)]: g = g + a * np.exp(-((f - c) / w) ** 2)
        return g * band(180, 7000)(f)
    tone = circ_filter(reed * env, SR, bell)
    tone /= np.abs(tone).max()
    puff = shaped_noise(n, SR, band(700, 4200, 1), rng) * env
    x = tone + 0.05 * puff / np.sqrt(np.mean(puff ** 2))
    return level(x, 0.22)


# ---------------------------------------------------------------- horns and road


def horn(hz, partner_hz, formants, drive):
    n = SR
    p1, p2 = turns(SR, n, hz), turns(SR, n, partner_hz)
    # A steel diaphragm hitting its stop: a clipped, lopsided sine.
    x = np.tanh(drive * (np.sin(p1) + 0.35 * np.sin(2 * p1 + 0.5) + 0.3))
    x = x + 0.55 * np.tanh(drive * (np.sin(p2) + 0.3))

    def shape(f):
        g = 0.12 / (1 + (f / 5000.0) ** 2)
        for c, w, a in formants: g = g + a * np.exp(-((f - c) / w) ** 2)
        return g * band(200, 8000)(f)
    return quiet_start(level(circ_filter(x, SR, shape), 0.24))


def tyre_roll(rng):
    n = SR * 4
    x = shaped_noise(n, SR, lambda f: band(60, 420, 1)(f) + 0.45 * np.exp(-((f - 850) / 380) ** 2) + 0.05 * band(1500, 6000)(f), rng)
    slow = 1.0 + 0.10 * shaped_noise(n, SR, band(0.5, 4, 2), rng)
    return quiet_start(level(x * slow, 0.16))


def wind(rng):
    n = LOW_SR * 6
    low = shaped_noise(n, LOW_SR, band(70, 330, 1), rng)
    air = shaped_noise(n, LOW_SR, band(500, 2400, 1), rng)
    gust = np.clip(1.0 + 0.28 * shaped_noise(n, LOW_SR, band(0.2, 1.2, 2), rng), 0.2, 2.0)
    return quiet_start(level(low * gust + 0.35 * air * gust ** 2, 0.15))


def brake_squeal(rng):
    n = SR * 2
    drift = shaped_noise(n, SR, band(1, 9, 2), rng)
    phase = turns(SR, n, 2350) + 0.9 * drift
    phase2 = turns(SR, n, 3170) + 0.7 * drift
    x = np.sin(phase) + 0.35 * np.sin(2 * phase) + 0.12 * np.sin(3 * phase) + 0.4 * np.sin(phase2)
    x = x * (1.0 + 0.3 * shaped_noise(n, SR, band(20, 90, 2), rng) * 0.6)
    x = x + 0.35 * shaped_noise(n, SR, band(900, 5000, 1), rng)
    return quiet_start(level(x, 0.13))


# ---------------------------------------------------------------- city


def city_ambience(rng):
    """20 seconds: far traffic, a few passing engines, distant horns, voices, birds, a bicycle bell."""
    sr, n = LOW_SR, LOW_SR * 20
    t = np.arange(n) / sr

    def bump(centre, width):
        d = (t - centre + 10.0) % 20.0 - 10.0
        return np.exp(-(d / width) ** 2)

    x = shaped_noise(n, sr, lambda f: 1.0 / (1.0 + (f / 160.0) ** 1.5) * band(35, 5000, 1)(f), rng)
    x *= 1.0 + 0.12 * shaped_noise(n, sr, band(0.05, 0.4, 2), rng)
    x += 0.16 * shaped_noise(n, sr, band(300, 2200, 1), rng)
    # Passing singles and one bus.
    for centre, width, hz, gain, lo, hi in [(3.2, 1.5, 32, 0.55, 90, 900), (8.9, 1.9, 24, 0.6, 70, 700),
                                            (13.4, 1.3, 41, 0.42, 120, 1300), (17.6, 2.4, 17, 0.65, 50, 500)]:
        ph = turns(sr, n, hz) + 1.2 * np.tanh((t - centre) * 0.8) * bump(centre, width * 2.5)
        saw = sum(np.sin(k * ph + k * k * 0.7) / k for k in range(1, 25))
        x += gain * circ_filter(saw * bump(centre, width), sr, band(lo, hi, 1))
    # Voices: noise through moving vowel bands, in syllable rhythm, far too blurred to be words.
    talk = np.zeros(n)
    for c, w in [(480, 120), (1150, 220), (2500, 350)]:
        talk += shaped_noise(n, sr, lambda f, c=c, w=w: np.exp(-((f - c) / w) ** 2), rng) \
            * np.clip(shaped_noise(n, sr, band(2.0, 5.0, 3), rng), 0, None)
    x += 0.085 * talk
    dry = np.zeros(n)
    # Distant horns, each with its own pitch and rhythm.
    for start, hz, beeps, gain in [(1.4, 430, [(0, .16), (.24, .3)], .34), (6.3, 515, [(0, .11), (.17, .11), (.34, .2)], .24),
                                   (11.2, 385, [(0, .5)], .30), (15.9, 560, [(0, .12), (.2, .12)], .22),
                                   (19.7, 460, [(0, .2), (.3, .22)], .22)]:
        for off, dur in beeps:
            m = int(dur * sr)
            tt = np.arange(m) / sr
            tone = np.tanh(2.5 * (np.sin(2 * np.pi * hz * tt) + 0.6 * np.sin(2 * np.pi * hz * 1.26 * tt)))
            env = np.minimum(1, np.minimum(tt / 0.012, (dur - tt) / 0.03))
            circ_add(dry, (start + off) * sr, gain * tone * env)
    dry = circ_filter(dry, sr, band(350, 1700, 1))
    # Birds: short falling and rising chirps.
    for start in [0.6, 4.7, 5.0, 5.35, 9.8, 12.5, 12.8, 16.8, 17.1, 18.9]:
        for j in range(rng.integers(2, 5)):
            m = int(sr * rng.uniform(0.05, 0.09))
            u = np.arange(m) / m
            f0, f1 = rng.uniform(2700, 3300), rng.uniform(3500, 4500)
            f = f0 + (f1 - f0) * np.sin(np.pi * u)
            circ_add(dry, (start + j * 0.13) * sr, 0.10 * rng.uniform(0.5, 1) * np.sin(2 * np.pi * np.cumsum(f) / sr) * np.sin(np.pi * u) ** 2)
    # Bicycle bell.
    bell = modes(sr, 0.7, [(2480, 0.20, 0.07), (3730, 0.13, 0.05), (5210, 0.08, 0.03)])
    for at in [7.6, 7.74, 7.9]: circ_add(dry, at * sr, bell)
    # Street echo.
    m = int(sr * 0.9)
    ir = rng.normal(0, 1, m) * np.exp(-np.arange(m) / (sr * 0.17)) * 0.022
    ir[0] = 0.75
    x += circ_conv(dry, ir)
    return quiet_start(level(circ_filter(x, sr, band(40, 9000, 1)), 0.12))


# ---------------------------------------------------------------- short sounds


def notes(sr, seconds, events, partials, attack=0.002):
    """Soft mallet notes: (start seconds, hz, gain, decay seconds)."""
    x = np.zeros(int(sr * seconds))
    for start, hz, gain, decay in events:
        i = int(start * sr)
        t = np.arange(len(x) - i) / sr
        tone = sum(a * np.exp(-t / (decay * d)) * np.sin(2 * np.pi * hz * r * t) for r, a, d in partials)
        x[i:] += gain * tone * np.minimum(1, t / attack)
    return x


MALLET = [(1, 1.0, 1.0), (2, 0.35, 0.6), (3.0, 0.12, 0.35), (4.02, 0.10, 0.2)]


def ui_tap(rng):
    return level(fade(notes(SR, 0.07, [(0, 1250, 1, 0.012), (0.004, 820, 0.7, 0.016)], [(1, 1, 1)], 0.0008), SR), 0.12)


def ride_request(rng):
    # An original four-note call that rests before it repeats, so it can loop.
    beat = 0.15
    ev = [(0, 587.33, .8, .16), (beat, 739.99, .8, .16), (2 * beat, 880.0, .9, .2), (4 * beat, 1174.66, 1, .3),
          (6 * beat, 880.0, .7, .18), (7 * beat, 1174.66, .9, .34)]
    return level(fade(notes(SR, 2.4, ev, MALLET), SR, end=0.3), 0.13)


def payment_success(rng):
    ev = [(0, 659.26, .7, .16), (.09, 830.61, .75, .18), (.18, 987.77, .8, .22), (.30, 1318.51, 1, .42)]
    x = notes(SR, 1.4, ev, MALLET)
    # A light coin shimmer on top.
    x += notes(SR, 1.4, [(.31, 3150, .10, .10), (.37, 3980, .08, .12)], [(1, 1, 1), (1.48, .6, .7)])
    return level(fade(x, SR, end=0.2), 0.13)


def otp_ok(rng):
    return level(fade(notes(SR, 0.45, [(0, 783.99, .8, .09), (.085, 1174.66, 1, .14)], MALLET), SR, end=0.08), 0.13)


def otp_wrong(rng):
    soft = [(1, 1, 1), (2, .4, .7), (3, .25, .5), (5, .1, .3)]
    return level(fade(notes(SR, 0.5, [(0, 329.63, 1, .10), (.14, 261.63, 1, .15)], soft, 0.004), SR, end=0.08), 0.15)


def collision_thud(rng):
    n = int(SR * 0.55)
    t = np.arange(n) / SR
    body = np.sin(2 * np.pi * (62 * t + 38 * 0.03 * (1 - np.exp(-t / 0.03)))) * np.exp(-t / 0.085)
    panel = modes(SR, 0.55, [(185, .05, .5), (310, .04, .42), (470, .028, .3), (760, .016, .16)])[:n]
    dust = np.convolve(rng.normal(0, 1, n), np.ones(12) / 12, "same") * np.exp(-t / 0.03)
    return level(fade(0.6 * body + 1.5 * panel + 0.9 * dust, SR, end=0.1), 0.17)


def indicator_tick(rng):
    x = modes(SR, 0.05, [(1900, .004, 1), (3300, .0025, .7), (680, .007, .6)])
    return level(fade(x, SR, 0.0004), 0.09)


# ---------------------------------------------------------------- files

LOOPS = {}
for _k in ("auto", "bike"):
    for _l in ENGINES[_k]["layers"]:
        LOOPS["engine_%s_%s" % (_k, _l)] = (SR, lambda rng, k=_k, l=_l: engine(k, l, rng))
LOOPS.update({
    "horn_auto": (SR, lambda rng: horn(392, 397, [(900, 350, 1.0), (1900, 500, .7), (3000, 700, .35)], 2.6)),
    "horn_bike": (SR, lambda rng: horn(512, 509, [(1500, 400, .9), (2700, 550, .8), (4000, 800, .35)], 3.4)),
    "tyre_roll": (SR, tyre_roll), "brake_squeal": (SR, brake_squeal), "wind": (LOW_SR, wind),
    "city_ambience": (LOW_SR, city_ambience), "ride_request": (SR, ride_request),
})
# The random seed of a sound is its place in this order. New sounds go to the end, so that old ones never change.
ORDER = list(LOOPS)
for _l in ENGINES["car"]["layers"]:
    LOOPS["engine_car_%s" % _l] = (SR, lambda rng, l=_l: engine("car", l, rng))
# Two notes a third apart, the polite horn of a small car.
LOOPS["horn_car"] = (SR, lambda rng: horn(415, 494, [(850, 320, 1.0), (1750, 450, .75), (2800, 650, .3)], 2.2))
for _l in MOTOR:
    LOOPS["engine_erick_%s" % _l] = (SR, lambda rng, l=_l: motor(l, rng))
LOOPS["horn_erick"] = (SR, bulb_horn)
SHOTS = {
    "ui_tap": (SR, ui_tap), "payment_success": (SR, payment_success), "otp_ok": (SR, otp_ok),
    "otp_wrong": (SR, otp_wrong), "collision_thud": (SR, collision_thud), "indicator_tick": (SR, indicator_tick),
}


ORDER += list(SHOTS) + [n for n in LOOPS if n not in ORDER]


def write(name, sr, x):
    if name in LOOPS:
        # Godot plays the sample AT loop_end too, then carries on from sample 1. One copy of the first
        # sample at the end keeps the circle exact and keeps the mixer inside the file.
        x = np.append(x, x[0])
    pcm = np.round(np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes(pcm.tobytes())


def read(name):
    with wave.open(os.path.join(OUT, name + ".wav"), "rb") as w:
        assert w.getnchannels() == 1 and w.getsampwidth() == 2, name
        x = np.frombuffer(w.readframes(w.getnframes()), "<i2") / 32767.0
        if name in LOOPS:
            assert x[-1] == x[0], name + ": the guard sample is missing"
            x = x[:-1]
        return x, w.getframerate()


def join_report(x, near=400):
    """How unusual the join is next to the sound right around it.

    The sample steps (1st, 2nd and 3rd differences) across the join are divided by the RMS of the same
    differences in the 400 samples on each side. A normal place gives about 1 to 4, a click far more.
    """
    y = np.concatenate([x[-near:], x[:near]])
    worst = 0.0
    for order in (1, 2, 3):
        d = np.abs(np.diff(y, order))
        across = d[near - order:near]
        rest = np.concatenate([d[:near - order], d[near:]])
        worst = max(worst, across.max() / max(np.sqrt(np.mean(rest ** 2)), 2e-5))
    return worst


def firing_report(x, rpm, cylinders=1):
    """Depth of the putter at the firing rate (0 to 1) and the share of energy above 250 Hz."""
    fire = rpm / 120.0 * cylinders
    n = len(x)
    env = circ_filter(np.abs(x), SR, lambda f: 1.0 / (1.0 + (f / 200.0) ** 4)) + np.mean(np.abs(x))
    spec = np.abs(np.fft.rfft(env)) / n
    k = round(fire * n / SR)
    p = np.abs(np.fft.rfft(x)) ** 2
    return 2 * spec[k - 2:k + 3].max() / spec[0], p[np.fft.rfftfreq(n, 1 / SR) > 250].sum() / p.sum()


def check():
    ok, total = True, 0
    print("%-20s %5s %6s %6s %6s %6s  %s" % ("file", "sec", "peak", "rms", "crest", "join", "strongest bands Hz"))
    for name in list(LOOPS) + list(SHOTS):
        x, sr = read(name)
        total += os.path.getsize(os.path.join(OUT, name + ".wav"))
        peak, rms = np.abs(x).max(), np.sqrt(np.mean(x * x))
        join = join_report(x) if name in LOOPS else 0.0
        p = np.abs(np.fft.rfft(x)) ** 2
        f = np.fft.rfftfreq(len(x), 1 / sr)
        edges = [40, 80, 160, 320, 640, 1280, 2560, 5120, 11025]
        share = np.array([p[(f >= a) & (f < b)].sum() for a, b in zip(edges, edges[1:])])
        share = share / p.sum()
        top = " ".join("%d-%d:%d%%" % (edges[i], edges[i + 1], round(100 * share[i])) for i in np.argsort(-share)[:3])
        good = peak <= 0.95 and abs(x.mean()) < 0.01 and join <= JOIN_LIMIT
        ok &= good
        print("%-20s %5.2f %6.3f %6.3f %6.1f %6.2f  %s%s" % (name, len(x) / sr, peak, rms, peak / rms, join, top, "" if good else "  <-- FAIL"))
    for kind in ENGINES:
        for layer, rpm in ENGINES[kind]["layers"].items():
            cyl = ENGINES[kind].get("cylinders", 1)
            depth, above = firing_report(read("engine_%s_%s" % (kind, layer))[0], rpm, cyl)
            ok &= depth > 0.15 and above > 0.35
            print("engine %-5s %-5s firing %5.1f Hz, pulse depth %.2f, %d%% of energy above 250 Hz" % (kind, layer, rpm / 120 * cyl, depth, 100 * above))
    print("total %.2f MB" % (total / 1048576))
    return ok and total <= SIZE_LIMIT


if __name__ == "__main__":
    if "--check" not in sys.argv:
        os.makedirs(OUT, exist_ok=True)
        for i, name in enumerate(ORDER):
            if len(sys.argv) > 1 and not name.startswith(tuple(sys.argv[1:])): continue
            rate, make = (LOOPS.get(name) or SHOTS.get(name))
            write(name, rate, make(np.random.default_rng(7000 + i)))
    sys.exit(0 if check() else 1)
