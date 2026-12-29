#!/usr/bin/env python3
"""Synthesises every sound of the game. Python + numpy only, original work, no samples.

  python3 tools/make_audio.py            write all WAVs to game/assets/audio and check them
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
}


CAR_LAYERS = {"idle": 850, "low": 2000, "mid": 3500, "high": 5200}


def car_engine(layer, rng):
    """A small four-cylinder: four soft pulses per cycle, each cylinder a little different, no putter."""
    rpm = CAR_LAYERS[layer]
    step = {"idle": 0, "low": 1, "mid": 2, "high": 3}[layer]
    cycles = round(3.0 * rpm / 120.0)
    n = round(cycles / (rpm / 120.0) * SR)
    period = n / (cycles * 4)
    cylinder = [1.0, 0.93, 1.05, 0.96]
    width = int(SR * [0.0034, 0.0026, 0.0020, 0.0016][step])
    u = np.arange(width) / width
    puff = np.sin(np.pi * u ** 0.7)
    pulses = np.zeros(n)
    for k in range(cycles * 4):
        circ_add(pulses, (k + rng.normal(0, 0.012)) * period, puff * cylinder[k % 4] * (1 + rng.normal(0, 0.03)))
    pipe = modes(SR, 0.2, [(110, .018, .25), (215, .014, .6), (390, .012, 1.0), (640, .009, .9), (1080, .006, .6)])
    hum = circ_conv(circ_filter(pulses, SR, band(25, 4000, 1)), pipe)
    hum /= np.sqrt(np.mean(hum ** 2))
    # Injectors and belts: a fine, even whirr that rides on the crank.
    crank = turns(SR, n, rpm / 60.0 * 2)
    belt = np.sin(turns(SR, n, rpm / 60.0 * 9.0)) + 0.5 * np.sin(turns(SR, n, rpm / 60.0 * 14.0) + 0.4)
    air = shaped_noise(n, SR, band(250, 1800, 1), rng) * (1 + 0.25 * np.sin(crank))
    hiss = shaped_noise(n, SR, band(1500, 6000, 1), rng)
    x = hum + [.05, .06, .08, .09][step] * belt + [.10, .13, .20, .28][step] * air + [.05, .04, .05, .06][step] * hiss
    x = circ_filter(x, SR, lambda f: band(45, 9000, 1)(f) * (0.10 + 1.0 / (1.0 + (480.0 / np.maximum(f, 1.0)) ** 2)))
    x = x / np.sqrt(np.mean(x * x))
    return quiet_start(level(3.6 * np.tanh(x / 3.6), [0.13, 0.16, 0.18, 0.20][step]))


def engine(kind, layer, rng):
    e = ENGINES[kind]
    rpm = e["layers"][layer]
    step = {"idle": 0, "low": 1, "mid": 2, "high": 3}[layer]
    fire_hz = rpm / 120.0                       # a four-stroke single fires every second turn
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


def comic_dhol(rng):
    """Two strokes on a two-headed drum: a deep "dha" that bends down, then a dry "tin"."""
    n = int(SR * 0.62)
    x = np.zeros(n)
    for start, hz, bend, decay, rim, gain in [(0.0, 92, 60, .16, .5, 1.0), (0.17, 215, 25, .09, 1.0, .75), (0.30, 96, 70, .2, .6, 1.0)]:
        i = int(start * SR)
        t = np.arange(n - i) / SR
        phase = 2 * np.pi * (hz * t + bend * 0.03 * (1 - np.exp(-t / 0.03)))
        skin = np.sin(phase) * np.exp(-t / decay) + 0.55 * np.sin(1.59 * phase + 0.4) * np.exp(-t / (decay * .6)) \
            + 0.4 * np.sin(2.3 * phase) * np.exp(-t / (decay * .4))
        slap = rng.normal(0, 1, len(t)) * np.exp(-t / 0.006)
        slap = np.convolve(slap, [0.25, 0.5, 0.25], "same")
        x[i:] += gain * (skin + rim * slap) * np.minimum(1, t / 0.0008)
    x = circ_filter(x, SR, lambda f: 0.35 + 1.0 / (1.0 + (300.0 / np.maximum(f, 1.0)) ** 2))  # for phone speakers
    return level(fade(x, SR, end=0.08), 0.16)


def comic_spring(rng):
    """A ruler-on-the-desk boing: a buzzing tone whose wobble slows down while it rises."""
    n = int(SR * 0.75)
    t = np.arange(n) / SR
    wobble = 2 * np.pi * np.cumsum(17 - 11 * t / t[-1]) / SR
    hz = 230 * 2 ** (0.9 * t / t[-1] + 0.22 * np.sin(wobble) * np.exp(-t / 0.5))
    phase = 2 * np.pi * np.cumsum(hz) / SR
    x = np.sin(phase) + 0.6 * np.sin(2 * phase) + 0.4 * np.sin(3 * phase + 0.5) + 0.25 * np.sin(5 * phase)
    return level(fade(x * np.exp(-t / 0.28) * (0.6 + 0.4 * np.cos(wobble)), SR, 0.002, 0.1), 0.15)


def comic_wahwah(rng):
    """Four sinking reed notes with a mouth-like filter, the last one sagging: our own sad little tune."""
    n = int(SR * 1.7)
    hz, env, mouth = np.zeros(n), np.zeros(n), np.zeros(n)
    for start, dur, f0, f1 in [(0, .27, 466, 460), (.30, .27, 415, 409), (.60, .27, 392, 385), (.90, .74, 349, 300)]:
        i, m = int(start * SR), int(dur * SR)
        u = np.arange(m) / m
        shake = 1 + 0.018 * np.sin(2 * np.pi * 6.2 * np.arange(m) / SR) * np.minimum(1, u * 2)
        hz[i:i + m] = (f0 * (f1 / f0) ** (u ** 1.5)) * shake
        env[i:i + m] = np.minimum(1, np.minimum(u * dur / 0.02, (1 - u) * dur / 0.07))
        mouth[i:i + m] = np.sin(np.pi * u) ** 0.8
    phase = 2 * np.pi * np.cumsum(hz) / SR
    x = np.zeros(n)
    for k in range(1, 15):
        # Each harmonic is louder while the open mouth passes over it.
        centre = 600 + 1100 * mouth
        x += np.sin(k * phase + 0.3 * k) / k ** 0.6 * np.exp(-((k * hz - centre) / 650) ** 2)
    return level(fade(x * env, SR, end=0.05), 0.16)


# ---------------------------------------------------------------- files

LOOPS = {}
for _k in ENGINES:
    for _l in ENGINES[_k]["layers"]:
        LOOPS["engine_%s_%s" % (_k, _l)] = (SR, lambda rng, k=_k, l=_l: engine(k, l, rng))
LOOPS.update({
    "horn_auto": (SR, lambda rng: horn(392, 397, [(900, 350, 1.0), (1900, 500, .7), (3000, 700, .35)], 2.6)),
    "horn_bike": (SR, lambda rng: horn(512, 509, [(1500, 400, .9), (2700, 550, .8), (4000, 800, .35)], 3.4)),
    "tyre_roll": (SR, tyre_roll), "brake_squeal": (SR, brake_squeal), "wind": (LOW_SR, wind),
    "city_ambience": (LOW_SR, city_ambience), "ride_request": (SR, ride_request),
})
SHOTS = {
    "ui_tap": (SR, ui_tap), "payment_success": (SR, payment_success), "otp_ok": (SR, otp_ok),
    "otp_wrong": (SR, otp_wrong), "collision_thud": (SR, collision_thud), "indicator_tick": (SR, indicator_tick),
}


# Added later. Built after the others, so the random numbers of the older sounds stay as they were.
OLDER = list(LOOPS) + list(SHOTS)
for _l in CAR_LAYERS:
    LOOPS["engine_car_" + _l] = (SR, lambda rng, l=_l: car_engine(l, rng))
LOOPS["horn_car"] = (SR, lambda rng: horn(420, 526, [(700, 300, .8), (1500, 450, 1.0), (2600, 700, .4)], 1.8))
SHOTS.update({"comic_dhol": (SR, comic_dhol), "comic_spring": (SR, comic_spring), "comic_wahwah": (SR, comic_wahwah)})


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


def firing_report(x, rpm):
    """Depth of the putter at the firing rate (0 to 1) and the share of energy above 250 Hz."""
    fire = rpm / 120.0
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
            depth, above = firing_report(read("engine_%s_%s" % (kind, layer))[0], rpm)
            ok &= depth > 0.15 and above > 0.35
            print("engine %-5s %-5s firing %5.1f Hz, pulse depth %.2f, %d%% of energy above 250 Hz" % (kind, layer, rpm / 120, depth, 100 * above))
    for layer, rpm in CAR_LAYERS.items():
        # Four pulses per cycle, so the firing rate is that of a single at four times the speed.
        depth, above = firing_report(read("engine_car_" + layer)[0], rpm * 4)
        ok &= depth < 0.6 and above > 0.35
        print("engine car   %-5s firing %5.1f Hz, pulse depth %.2f, %d%% of energy above 250 Hz" % (layer, rpm / 30, depth, 100 * above))
    print("total %.2f MB" % (total / 1048576))
    return ok and total <= SIZE_LIMIT


if __name__ == "__main__":
    if "--check" not in sys.argv:
        os.makedirs(OUT, exist_ok=True)
        everything = {**LOOPS, **SHOTS}
        for i, name in enumerate(OLDER + [k for k in everything if k not in OLDER]):
            rate, make = everything[name]
            write(name, rate, make(np.random.default_rng(7000 + i)))
    sys.exit(0 if check() else 1)
