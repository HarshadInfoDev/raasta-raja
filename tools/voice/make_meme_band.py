#!/usr/bin/env python3
"""Plays the meme music game/assets/audio/meme/*.ogg with recorded instruments and writes meme.json beside it.
Every melody and arrangement is our own (written here as scale steps). Instruments:
  FluidR3 GM sound font (MIT licence)  apt install fluidsynth fluid-soundfont-gm
  VSCO 2 Community Edition (CC0)       git clone https://github.com/sgossner/VSCO-2-CE   -> VSCO=<that folder>
Usage: VSCO=... python make_meme_band.py [piece ...]      pip: numpy scipy soundfile mido"""
import glob, json, os, subprocess, sys, tempfile
import numpy as np, soundfile as sf, mido
from scipy.signal import butter, sosfilt, fftconvolve, resample_poly
from make_voice import ROOT, lufs

SR = 44100
DIR = f"{ROOT}/game/assets/audio/meme"
FONT = os.environ.get("SOUNDFONT", "/usr/share/sounds/sf2/FluidR3_GM.sf2")
VSCO = os.environ.get("VSCO", "/home/claude/run/dl/vsco")
rng = np.random.default_rng(33)
SCALES = {"major": [0, 2, 4, 5, 7, 9, 11], "folk": [0, 2, 4, 7, 9], "minor": [0, 2, 3, 5, 7, 8, 10], "harm": [0, 2, 3, 5, 7, 8, 11],
          "spicy": [0, 1, 4, 5, 7, 8, 10], "khamaj": [0, 2, 4, 5, 7, 9, 10], "night": [0, 2, 3, 7, 9], "todi": [0, 1, 3, 6, 7, 8, 11]}
PIANO, XYLO, HARMONIUM, GUITAR, CLEAN, DRIVE, SLAPBASS, FINGER, VIOLIN, TREM, PIZZ, HARP, TIMP, STRINGS, AAH, HIT = 0, 13, 20, 25, 27, 30, 36, 33, 40, 44, 45, 46, 47, 48, 52, 55
TRUMPET, TROMBONE, TUBA, BRASS, CLARINET, BASSOON, FLUTE, SITAR, BANJO, SHEHNAI, EPIANO, VIBES, BOWED, CELLO, SQUARE = 56, 57, 58, 61, 71, 70, 73, 104, 105, 111, 4, 11, 92, 42, 80


def T(s): return np.arange(int(s * SR)) / SR
def ph(hz): return 2 * np.pi * np.cumsum(hz) / SR
def noise(n): return rng.standard_normal(n)


def filt(x, lo=None, hi=None, n=2):
    b = butter(n, [lo, hi], "band", fs=SR, output="sos") if lo and hi else butter(n, lo or hi, "high" if lo else "low", fs=SR, output="sos")
    return sosfilt(b, x, axis=0)


def key(step, scale, root):
    s = SCALES[scale]; return root + s[step % len(s)] + 12 * (step // len(s))


def stereo(x, pan=0.0):
    if x.ndim == 1:
        x = np.stack([x, x], 1)
    a = (pan + 1) * np.pi / 4; return x * np.array([np.cos(a), np.sin(a)]) * 2 ** .5


# ---------- recorded drums ----------
_hits = {}


def hit(name, rate=1.0, cut=None, start=None):
    """A recording, trimmed to its attack and levelled to 1, played at another speed if wanted."""
    k = (name, rate, cut)
    if k not in _hits:
        f = sorted(glob.glob(f"{VSCO}/{name}"))
        if not f: sys.exit("no recording " + name)
        x, r = sf.read(f[0], always_2d=True); x = x[:, :2] if x.shape[1] > 1 else np.repeat(x, 2, 1)
        m = np.abs(x).max(1); a = max(0, int(np.argmax(m > .08 * m.max())) - 60); x = x[a:] / m.max()
        if np.ndim(rate) or rate != 1:
            n = int(len(x) / np.mean(rate)); v = np.interp(np.linspace(0, 1, n), np.linspace(0, 1, np.size(rate)), rate) if np.ndim(rate) else np.full(n, rate)
            p = np.cumsum(v); p = p[p < len(x) - 1]; x = np.stack([np.interp(p, np.arange(len(x)), x[:, c]) for c in (0, 1)], 1)
        if cut:
            n = min(len(x), int(cut * SR)); x = x[:n].copy(); f = min(n, int(.35 * cut * SR)); x[-f:] *= np.linspace(1, 0, f)[:, None] ** 2
        _hits[k] = x
    return _hits[k]


G = "VSCO 1 Percussion/drums/other/ethnic/giant"
def boom(): return hit("Percussion/BDrumNewhit_v7_rr1_Sum.wav")
def crash(): return hit("Percussion/cymbal-crash1_ff_rr1.wav", 1, 4.5)
def clash(cut=1.6): return hit("VSCO 1 Percussion/varMetal/Cymbals/clash/crash_hit_ff_loose.wav", 1, cut)
def gong(cut=5): return hit("Percussion/gongHit_fff.wav", 1, cut)
def jingle(): return hit("Percussion/Sleighbells_Hit_v1_rr1_Mid.wav", 1.1, .22)
def triangle(cut=1.2): return hit("Percussion/Triangle3-Hit_v*_rr1*.wav", 1, cut)


def layer(*xs):
    y = np.zeros((max(len(x) for x in xs), 2))
    for x in xs: y[:len(x)] += x if x.ndim > 1 else x[:, None]
    return y


def clap():
    y = np.zeros((int(.3 * SR), 2))
    for d in (0, .009, .017, .026, .031):                      # several pairs of hands, never quite together
        t = T(.22); w = np.stack([filt(noise(len(t)), 700 + 500 * rng.random(), 3600), filt(noise(len(t)), 800, 3900)], 1) * np.exp(-t * 34)[:, None]
        i = int(d * SR); y[i:i + len(w)] += w
    return y / np.abs(y).max()


def dhol(c):
    lo = lambda: layer(.95 * hit(f"{G}/mallet/EthnicLargeMallet_hit_ff_1.wav", 1.12, .55), .5 * hit("Percussion/BDrumNewhit_v5_rr1_Sum.wav", 1.25, .35))
    hi = lambda: layer(.75 * hit("Percussion/Quinto-HitN_v3_rr2_Sum.wav", 1.75, .16), .42 * hit("Percussion/Snare2-HitNS_v6_rr1_Sum.wav", 1.5, .10))
    if c == "D": return layer(lo(), hi())
    if c == "d": return .8 * lo()
    return hi() * (1 if c == "k" else .55)                       # "t" is a light stroke


def tabla(c):
    if c == "D": return layer(tabla("g"), tabla("n"))
    if c == "g": return .95 * hit("Percussion/Tumba-HitN_v3_rr1_Sum.wav", (.62, .72, .95, .98, .96), .55)
    if c == "n": return .7 * hit("Percussion/Quinto-HitN_v3_rr1_Sum.wav", 1.62, .42)
    return .6 * hit("Percussion/Quinto-HitN_v3_rr2_Sum.wav", 2.3, .07)


# ---------- one piece ----------
class Piece:
    def __init__(self, seconds, loop=False):
        self.s = seconds; self.loop = loop; self.dry = np.zeros((int(round(seconds * SR)), 2)); self.wet = np.zeros_like(self.dry); self.parts = {}

    def put(self, at, x, g=1.0, pan=0.0, send=.15):
        x = stereo(np.asarray(x), pan) * g; i = int(round(at * SR)); n = len(self.dry)
        if i < 0 and not self.loop: x = x[-i:]; i = 0
        for bus, k in ((self.dry, 1.0), (self.wet, send)):
            if self.loop:
                q = (i + np.arange(len(x))) % n
                for c in (0, 1): bus[:, c] += k * np.bincount(q, x[:, c], n)
            else:
                m = min(len(x), n - i)
                if m > 0: bus[i:i + m] += k * x[:m]

    def drums(self, at, step, text, kit, g=1.0, pan=0.0, send=.12):
        for i, c in enumerate(text.replace(" ", "")):
            if c != ".": self.put(at + i * step + rng.normal(0, .0025), kit(c), g * rng.uniform(.82, 1.03), pan, send)

    def part(self, prog, g=1.0, pan=0.0, send=.2, vib=0):
        """A player: one instrument with its own place in the room. Returns its list of events (at, length, key, velocity, slide from)."""
        self.parts[len(self.parts)] = p = {"prog": prog, "g": g, "pan": pan, "send": send, "vib": vib, "ev": []}; return p["ev"]

    @staticmethod
    def tune(ev, at, beat, notes, scale, root, vel=100, gap=.95):
        """'step:beats' words; '-' rests, '~' slides in from the note before, '^' is an accent, 'a+b+c' a chord."""
        last = None
        for w in notes.split():
            s, _, b = w.partition(":"); b = float(b or 1); acc = "^" in s; glide = "~" in s; s = s.strip("^~")
            if s != "-":
                ks = [key(int(q), scale, root) for q in s.split("+")]
                for k in ks: ev.append((at + rng.uniform(0, .006), max(.06, b * beat * gap), k, min(127, vel + (18 if acc else int(rng.integers(-6, 6)))), last if glide and len(ks) == 1 else None))
                last = ks[0]
            at += b * beat
        return at

    def _play(self, p):
        """Renders one player with FluidSynth. Slides are pitch bends of up to an octave."""
        mid = mido.MidiFile(ticks_per_beat=480); tr = mido.MidiTrack(); mid.tracks.append(tr); tr.append(mido.MetaMessage("set_tempo", tempo=500000)); M = []
        cc = lambda t, c, v: M.append((t, 1, mido.Message("control_change", control=c, value=v)))
        for c, v in ((101, 0), (100, 0), (6, 12), (38, 0), (91, 0), (93, 0)): cc(0, c, v)
        M.append((0, 1, mido.Message("program_change", program=p["prog"])))
        bend = lambda t, semi: M.append((t, 2, mido.Message("pitchwheel", pitch=int(np.clip(semi / 12 * 8191, -8191, 8191)))))
        for at, d, k, v, frm in p["ev"]:
            at += .05
            if callable(frm):                                   # an own bend: semitones over the share of the note
                for u in np.linspace(0, 1, max(8, int(d * 60))): bend(at + u * d, frm(u))
            elif frm is not None:
                for u in np.linspace(0, .11, 12): bend(at + u, (frm - k) * (1 - np.sin(u / .11 * np.pi / 2)))
            else: bend(at - .002, 0)
            if p["vib"]: cc(at, 1, 0); cc(at + min(.22, d * .5), 1, p["vib"])
            M.append((at, 3, mido.Message("note_on", note=int(k), velocity=int(v)))); M.append((at + d, 0, mido.Message("note_off", note=int(k))))
        M.sort(key=lambda m: (m[0], m[1])); now = 0
        for t, _, m in M:
            tick = int(round(max(0, t) * 960)); m.time = max(0, tick - now); now = max(now, tick); tr.append(m)
        with tempfile.TemporaryDirectory() as d:
            mid.save(f"{d}/a.mid"); subprocess.run(["fluidsynth", "-ni", "-q", "-R", "0", "-C", "0", "-g", "0.7", "-r", str(SR), "-F", f"{d}/a.wav", FONT, f"{d}/a.mid"], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            x, _ = sf.read(f"{d}/a.wav", always_2d=True)
        return x[int(.05 * SR):]

    def mix(self, room=1.3, amount=1.0):
        for p in self.parts.values():
            if p["ev"]:
                x = self._play(p); lvl = np.sqrt(np.mean(x[np.abs(x).max(1) > .02 * np.abs(x).max()] ** 2)) + 1e-9
                self.put(0, x * (.12 / lvl), p["g"], p["pan"], p["send"])
        n = int(room * SR); t = np.arange(n) / SR                # a hall: early echoes and a tail that gets duller
        ir = np.stack([filt(noise(n), 250, 5200) * np.exp(-t * 6.9 / room) * np.minimum(1, t / .012) for _ in (0, 1)], 1); ir /= np.sqrt((ir ** 2).sum(0))
        w = np.stack([fftconvolve(np.concatenate([self.wet[-n:, c], self.wet[:, c]]) if self.loop else self.wet[:, c], ir[:, c]) for c in (0, 1)], 1)
        w = w[n:n + len(self.dry)] if self.loop else w[:len(self.dry)]
        return self.dry + amount * w


# ---------- stings ----------
def big_boom():
    p = Piece(3.4); t = T(2.2); sub = np.tanh(2.2 * np.sin(ph(34 + 60 * np.exp(-t * 16)))) * np.exp(-t * 2.3)
    p.put(0, sub, .85, 0, .05); p.put(0, boom(), 1.0, 0, .5); p.put(0, hit(f"{G}/sticks/EthnicLargeSticks_hit_fff_1.wav", .7), .7, 0, .5)
    p.put(0, hit("Percussion/Anvil_Hit1_v3_Sum.wav", .32, 1.5), .10, 0, .6); return p.mix(2.2, 1.2)


def serial_shock():                              # the television drama: everybody turns round, three times
    p = Piece(5.2); h = p.part(HIT, 1.0, 0, .5); b = p.part(BRASS, .9, -.1, .5); s = p.part(TREM, .55, .2, .5); tm = p.part(TIMP, .9, 0, .4); a = p.part(AAH, .7, 0, .6)
    for i, (at, k, d) in enumerate(((0, 50, .5), (.62, 51, .5), (1.24, 56, 2.4))):
        for q in (0, 3, 6 if i == 2 else 7, 12): b.append((at, d, k + q - 12 * (q == 0), 118, None))
        h.append((at, d, k + 12, 120, None)); tm.append((at, .5, k - 12, 125, None)); p.put(at, boom(), .6 + .2 * i, 0, .4); p.put(at, clash(1.0 if i < 2 else 2.6), .30, .2, .3)
        for q in (12, 15, 18): s.append((at + .1, d, k + q, 80 + 14 * i, None))
    for q in (0, 6, 12): a.append((1.24, 2.6, 56 + q, 105, None))
    p.drums(3.1, .075, "gntngntngntnD", tabla, .55); return p.mix(1.9)


def sad_violin():
    p = Piece(6.4); v = p.part(VIOLIN, 1.05, .1, .45, 60); k = p.part(PIANO, .6, -.25, .35); c = p.part(CELLO, .45, -.1, .4, 40); b = .62
    p.tune(v, .1, b, "4:1.5 ~5:.5 ~4:1 ~2:1 ~3:1.5 ~1:.5 ~0:3", "harm", 69, 104, 1.02)
    for i, ch in enumerate(("0 2 4 7", "0 2 5 7", "-1 1 4 6", "0 2 4 7")):
        for j, s in enumerate(ch.split()): k.append((.1 + (i * 2 + j * .5) * b, 1.5, key(int(s), "harm", 57), 66, None))
        c.append((.1 + i * 2 * b, 1.9 * b, key(int(ch.split()[0]), "harm", 45), 70, None))
    return p.mix(1.8)


def bidaai_shehnai():                            # a farewell that nobody asked for
    p = Piece(6.6); s = p.part(SHEHNAI, .95, .08, .5, 45); h = p.part(HARMONIUM, .35, -.25, .3); t = p.part(SITAR, .3, .35, .3); b = .56
    p.tune(s, .1, b, "4:1 ~5:.5 ~4:.5 ~3:1 ~2:1.5 3:.5 ~2:.5 ~1:.5 ~0:3", "harm", 62, 100, 1.03)
    for q in (0, 4, 7): h.append((0, 5.6, key(q, "harm", 50), 70, None))
    for i in range(5): t.append((.1 + 2 * i * b, 1.6, 50 if i % 2 else 45, 80, None))
    p.drums(.1, b, "g.tng.tnD", tabla, .6); return p.mix(1.8)


def trombone_fail():
    p = Piece(4.6); s = p.part(TROMBONE, 1.1, 0, .3, 30); u = p.part(TUBA, .8, -.2, .25); f = .30
    for i, (k, d) in enumerate(((58, .95), (56, .95), (57, .95))): s.append((i * f, d * f, k, 104, None))
    s.append((3 * f, 2.1, 55, 116, lambda u_: -.35 * np.sin(2 * np.pi * 9 * u_) * min(1, u_ * 4) - 5.5 * max(0, u_ - .45) ** 1.4 * 1.8))
    for i, k in enumerate((34, 41, 34)): u.append((i * f, .2, k, 104, None))
    u.append((3 * f, .3, 39, 110, None)); u.append((3 * f + 2.15, .5, 27, 122, None)); p.put(3 * f + 2.15, boom(), .55); p.put(3 * f + 2.15, clash(.35), .35); return p.mix(.9)


def baraat_band():
    p = Piece(6.2); b = .23; m = [p.part(TRUMPET, .75, -.35, .3, 20), p.part(CLARINET, .6, .35, .3, 30), p.part(TRUMPET, .4, .15, .3)]; u = p.part(TUBA, .75, 0, .2)
    line = "4 4 5 7 ^8:2 7 5 4 5 ~4 2 ^4:2 2 4 5:1.5 4:.5 5 7 ^9:2 ~8 7 ^7:4"
    for i, e in enumerate(m): p.tune(e, 0, b, line, "major", (58, 58, 55)[i] if i < 2 else 58, 108, .88)
    for i, r in enumerate((0, 0, 3, 4, 0, 0)):
        for j, q in enumerate((0, 4)): u.append(((i * 4 + j * 2) * b, .3, key(r + q, "major", 34), 108, None))
    p.drums(0, b / 2, "D.ktD.kkD.ktDkDk" * 3, dhol, .7)
    for i in range(12): p.put((i * 2 + 1) * b, clash(.28), .16, .4)
    p.put(20 * b, clash(1.6), .4); p.put(20 * b, boom(), .7); return p.mix(1.0)


def hero_entry():                                # the hero steps out of a very small rickshaw
    p = Piece(5.8); c = p.part(CELLO, .8, -.3, .3); d = p.part(DRIVE, .55, .3, .25); b = p.part(BRASS, 1.0, 0, .4); a = p.part(AAH, .8, 0, .6); q = .125
    for i in range(16): c.append((i * q, .11, (38, 38, 41, 38, 38, 43, 38, 41)[i % 8], 92 + 2 * i, None))
    p.drums(0, q, "D.kD.kD.D.kDkDkD", dhol, .55, 0, .3); p.put(2.0 - 1.35, hit("Percussion/susCymb1-cresc-Short_v1.wav", 1.9, 1.35), .35)
    for i, (at, ks, l) in enumerate(((2.0, (50, 57, 62), .45), (2.5, (53, 60, 65), .45), (3.0, (55, 62, 67), .2), (3.25, (57, 64, 69), 1.9))):
        for k in ks: b.append((at, l, k, 122, None)); d.append((at, l, k - 12, 110, None))
        p.put(at, boom(), .9, 0, .4); p.put(at, dhol("D"), .8, 0, .3)
    for k in (57, 64, 69, 76): a.append((3.25, 2.0, k, 112, None))
    p.put(3.25, crash(), .5, 0, .3); return p.mix(1.7)


def sneaky_pizz():
    p = Piece(4.6); z = p.part(PIZZ, 1.0, -.2, .35); f = p.part(BASSOON, .8, .2, .3); b = .24
    p.tune(z, 0, b, "0 - 2 - 1 - -1 - 0 2 1 -1 ^0 - - -", "harm", 57, 104, .6); p.tune(f, 0, b, "- 4 - 3 - 4 - 2 -:4", "harm", 45, 100, .5)
    for i in (3, 7, 11): p.put(i * b, triangle(.5), .16, .4)
    t = p.part(TIMP, .9, 0, .3); t.append((14 * b, .3, 45, 118, None)); t.append((15 * b, .8, 38, 127, None)); p.put(15 * b, hit("Percussion/Ratchet1-Fast_v1_rr1_Sum.wav", 1, .5), .12); return p.mix(1.2)


def clumsy_tuba():
    p = Piece(4.8); u = p.part(TUBA, 1.1, -.15, .2, 20); x = p.part(XYLO, .55, .35, .25); f = p.part(BASSOON, .5, .1, .2); b = .34
    p.tune(u, 0, b, "0 4 1 5 2 6 ~4 -", "major", 36, 112, .55); p.tune(x, b / 2, b, "7 9 8 10 9 11 10 -", "major", 60, 100, .4); p.tune(f, 0, b, "0 4 1 5 2 6 4 -", "major", 48, 96, .5)
    u.append((7 * b, 1.3, 36, 122, lambda q: 1.2 * np.sin(2 * np.pi * 4 * q) * (1 - q) - 7 * q ** 2)); p.put(0, hit("Percussion/Cowbell1_Hit_v3_rr1_Sum.wav", .8, .5), .4, .3); p.put(3 * b, hit("Percussion/Cowbell1_Hit_v3_rr1_Sum.wav", .72, .5), .4, -.3)
    p.put(7 * b + 1.35, clash(.4), .3); p.put(7 * b + 1.35, dhol("D"), .9); return p.mix(.8)


def scratch():
    t = T(.55); u = np.interp(t, [0, .08, .17, .42, .55], [.2, 1, .1, 1, .0]); n = noise(len(t))
    x = (filt(n, 500, 1400) * (1 - u) + filt(n, 1800, 6500) * u) * 1.2 + .45 * np.sin(ph(180 + 1500 * u ** 1.5)) * u; x *= np.sqrt(u); return x / np.abs(x).max()


def crickets(s):
    t = T(s); y = np.zeros(len(t))
    for f, r, o in ((4300, 1.55, 0), (4720, 1.25, .4)):
        g = ((t * r + o) % 1); y += np.sin(2 * np.pi * f * t) * (g < .32) * np.sin(np.pi * np.clip(g / .32, 0, 1)) * (.5 + .5 * np.sign(np.sin(2 * np.pi * 44 * t)))
    return filt(y, 2500, 9000) * np.minimum(1, t / .4) * np.minimum(1, (s - t) / .3)


def scratch_crickets():
    g = Piece(1.5); b = .21; m = g.part(TRUMPET, .8, -.2, .2); s = g.part(SLAPBASS, .9, 0, .05)
    g.tune(m, 0, b, "4 5 7 ^8 7 5 4", "major", 60, 108, .8); g.tune(s, 0, b, "0 0 4 0 3 3 4", "major", 36, 110, .7); g.drums(0, b / 2, "D.ktD.kkD.ktDkDk", dhol, .8); x = g.mix(.7)
    p = Piece(5.4); n = int(1.12 * SR); u = np.linspace(1, .45, int(.18 * SR)); tail = np.interp(n + np.cumsum(u), np.arange(len(x)), x[:, 0]) * np.linspace(1, 0, len(u))
    p.put(0, x[:n], 1); p.put(1.12, tail, 1); p.put(1.10, scratch(), .8); p.put(1.9, crickets(3.1), .16, .3, .3); p.put(3.55, hit("Percussion/Claves1_Hit_v3_rr1_Sum.wav", .8), .28, -.4, .6); return p.mix(1.4, .8)


def slap():
    t = T(.16); y = filt(noise(len(t)), 900, 5200) * np.exp(-t * 60) + .8 * filt(noise(len(t)), 250, 900) * np.exp(-t * 38) + .5 * np.sin(ph(210 + 300 * np.exp(-t * 90))) * np.exp(-t * 30)
    return layer(y / np.abs(y).max(), .5 * hit("Percussion/Snare2-HitNS_v6_rr2_Sum.wav", 1.25, .09))


def whoosh(d=.3):
    t = T(d); y = sum(filt(noise(len(t)), f, f * 1.8) * np.exp(-((t / d - c) / .22) ** 2) for f, c in ((400, .35), (900, .6), (1700, .8))); return y / np.abs(y).max()


def chappal():                                   # mother's flying slipper; it hits the wall, not a person
    p = Piece(3.4); p.put(0, whoosh(), .4, -.6, .2); p.put(.29, slap(), 1.0, .3, .35); p.put(.95, whoosh(.2), .3, .6); p.put(1.13, slap(), .9, -.3, .3); p.put(1.45, slap(), .85, .3, .3)
    p.drums(1.75, .07, "kkkkkkkk", dhol, .5); h = p.part(HIT, .8, 0, .4); h.append((2.35, .6, 62, 120, None)); p.put(2.35, dhol("D"), 1.0, 0, .3); p.put(2.35, slap(), .8, 0, .4); return p.mix(.9)


def truck_horn(f, d):
    """A lorry's row of pressure horns: three detuned reeds that need a moment to get going."""
    t = T(d); v = f * (1 - .06 * np.exp(-t * 28)); y = 0
    for m, g in ((.997, 1), (1.004, .9), (1.2599, .7), (1.4983, .6)):
        p = ph(v * m); y = y + g * sum(np.sin(k * p) / k ** .75 for k in range(1, int(9000 / f / m)))
    y = np.tanh(.5 * y) * np.minimum(1, t / .012) * np.clip((d - t) / .05, 0, 1); return filt(y, 260, 7000) / 1.2


def horn_party():
    p = Piece(4.6); b = .15; s = [0, 2, 4, 5, 7, 9, 12]
    for at, k, d in ((0, 0, 1), (1, 4, 1), (2, 7, 1), (3, 4, 1), (4, 7, 1.6), (6, 9, 1), (7, 7, 1), (8, 4, 1), (9, 7, 1), (10, 12, 4.2)): p.put(at * b, truck_horn(311 * 2 ** (k / 12), d * b * .9), .30, 0, .3)
    p.drums(0, b / 2, "k.k.kkkkD.kkD.kkD.kkkkkkD.kkDkkkD.D", dhol, .8); p.put(16 * b, dhol("D"), 1); p.put(16 * b, clash(1.4), .35); p.put(18 * b, truck_horn(311, .16), .3); p.put(19.5 * b, truck_horn(311 * 1.4983, .5), .34)
    p.put(18 * b, dhol("D"), .9); p.put(19.5 * b, dhol("D"), 1)
    for i in range(4): p.put((4 + 4 * i) * b, clap(), .4, .2)
    return p.mix(1.0)


def paisa_sitar():
    p = Piece(3.6); s = p.part(SITAR, 1.0, -.1, .35); b = .13
    a = p.tune(s, 0, b, "0 2 4 7 5 7 9 ^11 9 7 ~9 ^11 ~14:4", "khamaj", 62, 110, 1.4); p.drums(0, b, "D.nnD.nnDnDnD", tabla, .8)
    for i, at in enumerate((.4, .52, 1.45, 1.58, 1.7, 1.86)): p.put(at, hit("Percussion/Triangle3-Hit_v*_rr1*.wav", 1.5 + .16 * (i % 3), .35), .22, (-.5, .5)[i % 2], .3); p.put(at, jingle(), .3, .3)
    p.put(12 * b, hit("Percussion/BellTree_Stroke1_v1_Sum.wav", 1, 1.6), .25, .3, .3); return p.mix(1.3)


def wow_harp():
    p = Piece(3.8); h = p.part(HARP, .9, -.2, .4); a = p.part(AAH, .95, 0, .6); s = p.part(STRINGS, .6, .2, .5)
    for i in range(16): h.append((i * .042, 1.6, key(i, "major", 60), 74 + 2 * i, None))
    for k in (65, 69, 72, 76): a.append((.62, .8, k, 96, None)); s.append((.62, .8, k, 90, None))
    for k in (67, 71, 74, 79): a.append((1.42, 1.7, k, 112, None)); s.append((1.42, 1.7, k, 100, None))
    p.put(.5, hit("Percussion/BellTree_Stroke2_v1_Sum.wav", 1, 2.4), .3, .3, .4); return p.mix(2.0)


def dhol_drop():
    p = Piece(5.0); b = .115
    for i, c in enumerate("k.k.k.k.kkkkkkkkkkkk"): p.drums(i * b * .82, 1, c, dhol, .35 + .03 * i)
    s = 20 * b * .82; p.drums(s, b, "D.kkD.kDk.D.D.kkD.kkDkD.D.D.", dhol, 1.0); u = p.part(BRASS, .85, 0, .35)
    for at in (0, 7, 10, 24, 26): 
        for k in (50, 57, 62): u.append((s + at * b, .15, k, 120, None))
        p.put(s + at * b, boom(), .55, 0, .2); p.put(s + at * b, clap(), .5, .1)
    p.put(s, crash(), .35); return p.mix(1.0)


# ---------- songs for the ride: every bar is written for the loop to join ----------
def chase_groove():
    b = .2115; bars = 20; p = Piece(bars * 8 * b, True); r8 = [0, 0, -2, -1, 0, 0, 3, 1]
    s = p.part(SLAPBASS, 1.0, 0, .04); t = p.part(BRASS, .85, -.15, .3); g = p.part(CLEAN, .6, .45, .3); v = p.part(TREM, .45, -.4, .4); c = p.part(CELLO, .55, .2, .2); z = p.part(SHEHNAI, .7, .1, .35, 30)
    for r in range(bars):
        at = r * 8 * b; q = r8[r % 8]; p.drums(at, b / 2, ["D.kkd.ktD.ktdkkk", "D.kkd.kkDtk.dkDk"][r % 2], dhol, .8)
        for i, n in enumerate((0, 0, 4, 0, 7, 0, 4, 2)): s.append((at + i * b, b * .8, key(q + n, "spicy", 38), 112, None))
        for i in range(8): c.append((at + i * b, b * .5, key(q, "spicy", 50), 88 + 16 * (i % 4 == 0), None)); p.put(at + i * b, jingle(), .16 if i % 2 else .26, .4)
        for n in (0, 2, 4): v.append((at, 8 * b, key(q + n, "spicy", 62), 72, None))
        if r % 4 == 3: p.drums(at + 6 * b, b / 4, "kkkkkkkk", dhol, .55)
        if r % 8 == 0: p.put(at, crash(), .28)
    for r, l in ((0, "7 - 7 8 7 5 4 -"), (1, "5 - 5 7 ~4:2 - -"), (2, "7 - 7 8 9 8 7 5"), (3, "^4:3 - ^4 ^5 ^7 -")):
        for k in (0, 16): p.tune(t, (r + k) * 8 * b, b, l, "spicy", 50, 112, .8); p.tune(t, (r + k) * 8 * b, b, l, "spicy", 62, 100, .8)
    for r, l in enumerate(("0 0 1 0 4 0 1 0", "-1 -1 0 -1 3 -1 1 -1") * 4): p.tune(g, (4 + r) * 8 * b, b, l, "spicy", 62, 104, .7)
    for r, l in enumerate(("4:2 ~5 4 2:2 1 2", "~4:4 - 5 7 5", "8:2 ~7 5 ~4:2 5 4", "~2 1 ~0:4 - -", "7:2 ~8 7 5:2 4 5", "~7:4 - 8 9 8", "~11:2 9 8 ~7:2 8 5", "~4:5 - - -")): p.tune(z, (8 + r) * 8 * b, b, l, "spicy", 62, 100)
    return p.mix(1.0, .9)


def chai_break():                                # stuck in a jam, somebody has made tea
    b = .36; bars = 14; p = Piece(bars * 8 * b, True); ch = [0, 0, 3, 0, 4, 3, 0]
    f = p.part(FLUTE, .95, .15, .45, 35); g = p.part(GUITAR, .7, -.35, .2); s = p.part(SITAR, .55, .4, .35); d = p.part(FINGER, .8, 0, .05); st = p.part(STRINGS, .3, 0, .5)
    for r in range(bars):
        at = r * 8 * b; q = ch[r % 7]; p.drums(at, b, "g.tngtn." if r % 2 else "gtn.g.nt", tabla, .55)
        for i, n in enumerate((0, 4, 7, 4, 9, 7, 4, 2)): g.append((at + i * b, b * 1.7, key(q + n, "khamaj", 50), 78 + 14 * (i == 0), None))
        d.append((at, 2.6 * b, key(q, "khamaj", 38), 100, None)); d.append((at + 3 * b, .9 * b, key(q + 4, "khamaj", 38), 88, None)); d.append((at + 5 * b, 2 * b, key(q, "khamaj", 38), 94, None))
        for n in (0, 2, 4): st.append((at, 8 * b, key(q + n, "khamaj", 62), 60, None))
    for r, l in enumerate(("4:2 ~5 4 2:3 1", "~2:2 1 0 ~1:4", "4:2 ~5 7 8:3 7", "~5 4 ~2:4 - -", "7:2 8 7 ~5:2 4 5", "~4:3 2 1:2 2 1", "~0:6 - -")): p.tune(f, (r + (0 if r < 7 else 7)) * 8 * b, b, l, "khamaj", 74, 92, 1.0)
    for r, l in enumerate(("7 8 9 11 9 8 7:2", "~5 7 5 4 2 4:3", "4 5 7 8 7 5 4:2", "2:3 1 ~2:4", "9 8 7 5 7 8 9:2", "~7:4 5 4 2 1", "0:2 4 7 ~11:4")): p.tune(s, (7 + r) * 8 * b, b, l, "khamaj", 62, 98, 1.3)
    return p.mix(1.5)


def kite_day():                                  # six-eight with sticks and hands, for a clear blue day
    b = .152; bars = 24; p = Piece(bars * 12 * b, True); ch = [0, 0, 3, 4, 0, 5, 3, 0]
    z = p.part(SHEHNAI, .8, .12, .35, 30); h = p.part(HARMONIUM, .55, -.25, .2); f = p.part(FLUTE, .8, .3, .4, 25); s = p.part(FINGER, .95, 0, .04); n_ = p.part(BANJO, .45, .45, .2); a = p.part(AAH, .5, 0, .5)
    for r in range(bars):
        at = r * 12 * b; q = ch[r % 8]; p.drums(at, b, ("D.kd.kD.kdkk" if r % 4 < 3 else "D.kd.kDkkkkk"), dhol, .8)
        for i in (3, 9): p.put(at + i * b, clap(), .42, (-.3, .3)[i > 3]); p.put(at + i * b, hit("Percussion/Claves1_Hit_v3_rr1_Sum.wav", 1.1, .12), .22, .5)
        for i in range(0, 12, 3): p.put(at + i * b, jingle(), .25, -.4)
        for i, n in ((0, 0), (3, 4), (6, 0), (9, 2)): s.append((at + i * b, 2.4 * b, key(q + n, "major", 38), 108, None))
        for i, n in enumerate((0, 2, 4, 7, 4, 2) * 2): n_.append((at + i * b, b * 1.5, key(q + n, "major", 62), 88, None))
        for i in (0, 6):
            for n in (0, 2, 4): h.append((at + i * b, 4.6 * b, key(q + n, "major", 50), 84, None))
    A = ("4:3 5:3 4:2 2 4:3", "~5:2 4 2:3 1:3 -:3", "3:3 5:3 7:2 5 3:3", "~4:6 5:2 4 2:3", "7:3 7:2 8 9:3 7:3", "~8:2 7 5:3 4:3 -:3", "3:2 4 5:3 4:2 2 1:3", "~0:9 -:3")
    B = ("7:2 8 9:3 11:3 9:3", "~8:6 7:3 -:3", "7:2 9 8:3 7:2 5 4:3", "~5:9 -:3", "9:3 ~11:3 9:2 8 7:3", "~8:3 7:2 5 4:6", "3:2 4 5:3 4:2 2 1:3", "~0:9 -:3")
    for r, l in enumerate(A): p.tune(z, r * 12 * b, b, l, "major", 62, 104); p.tune(z, (16 + r) * 12 * b, b, l, "major", 62, 108); p.tune(f, (16 + r) * 12 * b, b, l, "major", 74, 88)
    for r, l in enumerate(B): p.tune(f, (8 + r) * 12 * b, b, l, "major", 74, 102); [a.append(((8 + r) * 12 * b, 11 * b, key(ch[r] + n, "major", 62), 78, None)) for n in (0, 2, 4)]
    return p.mix(1.1)


def gali_groove():                               # slow, heavy and a little too proud of itself
    b = .3; bars = 16; p = Piece(bars * 8 * b, True); m = p.part(BANJO, .85, .3, .25); d = p.part(BRASS, .7, -.2, .3); s = p.part(SITAR, .7, -.35, .3); st = p.part(STRINGS, .35, 0, .4); r4 = [0, 0, -2, -3]
    for r in range(bars):
        at = r * 8 * b; q = r4[r % 4]; full = r >= 4; p.drums(at, b / 2, "D..kd.k.D.D.k.kk" if r % 4 < 3 else "D..kd.k.D.kkkkkk", dhol, .9 if full else .55)
        for i in (2, 6): p.put(at + i * b, clap(), .5)
        for i in range(16): p.put(at + i * b / 2, hit("Percussion/Tamb1-Shake_v*_rr1*.wav", 1.5, .07), .10 + .07 * (i % 4 == 2), .4)
        for i, l in ((0, 2.4), (3, .8), (4, 1.8), (6.5, 1.2)):
            t = T(l * b); f = 440 * 2 ** ((key(q, "minor", 26 if i != 6.5 else 33) - 69) / 12); x = np.tanh(1.8 * np.sin(ph(f * (1 + .9 * np.exp(-t * 45))))) * np.minimum(1, t / .004) * np.clip((l * b - t) / .05, 0, 1) * np.exp(-t * 1.1); p.put(at + i * b, x, .42 if full else .25, 0, 0)
        p.tune(m, at, b / 2, ("4 4 - 5 4 - 2 - 4 4 - 7 5 4 2 -", "0 0 - 2 ~4 - 2 0 -1 - 0 - 0 - - -")[r % 2], "minor", 74, 106, .9)
        for n in (0, 2, 4): st.append((at, 8 * b, key(q + n, "minor", 62), 66, None))
    for k in (4, 12):
        for r, l in enumerate(("0:.5 0:.5 -:3 0:.5 2:.5 -:3", "-1:.5 -1:.5 -:3 -1 -:3", "-2:.5 -2:.5 -:3 -2:.5 0:.5 -:3", "^-3 -:2 ^-2 -:2 ^-1:2")): 
            for o in (50, 62): p.tune(d, (k + r) * 8 * b, b, l, "minor", o, 114, .9)
    for r, l in enumerate(("7:2 ~8 7 5:2 4 5", "~4:3 2 ~4:4", "7 8 9 ~11 9 8 7 8", "~7:6 -:2")): p.tune(s, (8 + r) * 8 * b, b, l, "minor", 62, 106, 1.2)
    return p.mix(1.2)


def raat_ride():                                 # the last fare of the night
    b = .37; bars = 14; p = Piece(bars * 8 * b, True); e = p.part(EPIANO, .85, -.15, .35); f = p.part(FLUTE, .8, .2, .5, 40); d = p.part(FINGER, .9, 0, .05); v = p.part(VIBES, .45, .45, .4); w = p.part(STRINGS, .3, 0, .5); ch = [0, 5, 3, 4, 0, 5, 4]
    for r in range(bars):
        at = r * 8 * b; q = ch[r % 7]
        for i, n in ((0, 0), (.1, 2), (.2, 4), (.3, 6), (5, 2), (5.05, 4), (5.1, 6)): e.append((at + i * b, 3.2 * b, key(q + n, "minor", 57), 78, None))
        d.append((at, 2.8 * b, key(q, "minor", 33), 104, None)); d.append((at + 3.5 * b, .5 * b, key(q, "minor", 45), 82, None)); d.append((at + 4 * b, 3 * b, key(q + (4 if r % 2 else 0), "minor", 33), 98, None))
        for i in (0, 4.5): p.put(at + i * b, hit("Percussion/BDrumNewhit_v5_rr1_Sum.wav", 1.1, .4), .7, 0, .05)
        for i in (2, 6): p.put(at + i * b, hit("Percussion/Snare2-HitSN_v3_rr1_Sum.wav", .85, .25), .32, .1, .25)
        for i in range(8): p.put(at + (i + .08 * (i % 2)) * b, hit("Percussion/Tamb1-Shake_v*_rr1*.wav", 1.3, .09), .10 + .05 * (i % 2), -.4)
        p.drums(at, b, "..t..g.n", tabla, .28, .3); v.append((at + 7 * b, 1.6 * b, key(q + 7, "minor", 69), 70, None))
        for n in (0, 2, 4): w.append((at, 8 * b, key(q + n, "minor", 57), 58, None))
    for k in (0, 7):
        for r, l in enumerate(("-:2 4:2 ~5 4 2:2", "~4:4 -:2 2 4", "5:3 ~7 5:2 4:2", "~2:3 1 ~2:2 -:2", "7:2 ~8 7 ~5:3 4", "5:2 4 2 ~4:2 2 1", "~0:5 -:3")):
            if k == 0 or r not in (1, 3): p.tune(f, (k + r) * 8 * b, b, l, "minor", 69, 90, 1.0)
    return p.mix(1.7)


PIECES = {
    "big_boom": (big_boom, "sting", ["near_miss", "stunt_jump", "overtaken", "police_near", "wrong_turn"]),
    "serial_shock": (serial_shock, "sting", ["otp_wrong", "cancel", "mission_failed", "wrong_turn", "low_rating", "pickup_wait"]),
    "sad_violin": (sad_violin, "sting", ["low_rating", "cancel", "mission_failed", "engine_dead", "memo_speeding"]),
    "bidaai_shehnai": (bidaai_shehnai, "sting", ["mission_failed", "engine_dead", "memo_signal", "memo_wrong_side", "cancel"]),
    "trombone_fail": (trombone_fail, "sting", ["crash_small", "uturn_wrong", "memo_signal", "memo_speeding", "memo_wrong_side", "low_rating"]),
    "baraat_band": (baraat_band, "sting", ["mission_done", "high_rating", "day_record", "goal_step"]),
    "hero_entry": (hero_entry, "sting", ["day_record", "police_escape", "mission_done", "stunt_jump", "drift", "overtake"]),
    "sneaky_pizz": (sneaky_pizz, "sting", ["police_near", "red_light_wait", "pickup_wait"]),
    "clumsy_tuba": (clumsy_tuba, "sting", ["cow_ahead", "ride_slow", "uturn_wrong"]),
    "scratch_crickets": (scratch_crickets, "sting", ["wrong_turn", "otp_wrong", "uturn_wrong", "ride_slow"]),
    "chappal": (chappal, "sting", ["crash_small", "horn_spam", "overtaken"]),
    "horn_party": (horn_party, "sting", ["overtake", "combo_calm", "goal_step", "horn_spam"]),
    "paisa_sitar": (paisa_sitar, "sting", ["pay_cash", "pay_upi", "tip"]),
    "wow_harp": (wow_harp, "sting", ["tip", "high_rating", "near_miss"]),
    "dhol_drop": (dhol_drop, "sting", ["drift", "combo_calm", "police_escape", "mission_done", "overtake"]),
    "chase_groove": (chase_groove, "loop", ["police_chase"]),
    "chai_break": (chai_break, "loop", ["long_jam", "traffic_jam", "red_light_wait"]),
    "kite_day": (kite_day, "loop", ["ride_start"]),
    "gali_groove": (gali_groove, "loop", ["ride_start"]),
    "raat_ride": (raat_ride, "loop", ["ride_start"]),
}


def loud(x): return lufs(resample_poly(x.mean(1), 80, 147))


def master(x, goal, loop):
    """A gentle bus compressor and a soft ceiling, so that it is as loud as the player's other apps but never crackles."""
    if loop: x = np.concatenate([x[-SR:], x, x[:SR]])            # what is before and after, so that the seam stays unheard
    x = filt(x, 32)
    e = np.sqrt(sosfilt(butter(1, 9, fs=SR, output="sos"), (x ** 2).mean(1)).clip(1e-9)); lim = np.percentile(e, 70); x = x * ((np.maximum(e, lim) / lim) ** -.35)[:, None]
    if loop: x = x[SR:-SR]
    for _ in range(5):
        x = x * 10 ** ((goal - loud(x)) / 20); big = np.abs(x) > .7; x[big] = np.sign(x[big]) * (.7 + .22 * np.tanh((np.abs(x[big]) - .7) / .22))
    return x


if __name__ == "__main__":
    os.makedirs(DIR, exist_ok=True); path = f"{DIR}/meme.json"; only = sys.argv[1:]; old = json.load(open(path)) if only else {}; meta = {}
    for name, (make, kind, events) in PIECES.items():
        f = f"{name}.ogg"
        if only and name not in only:
            if f in old: meta[f] = {**old[f], "events": events}
            continue
        x = make(); goal = -14.5 if kind == "sting" else -18
        if kind == "sting":
            m = np.abs(x).max(1); e = np.where(m > m.max() * .006)[0][-1]; x = x[:min(len(x), e + 800)]; n = min(int(.35 * SR), len(x) // 5); x[-n:] *= np.linspace(1, 0, n)[:, None] ** 1.5
        x = master(x, goal, kind == "loop"); sf.write(f"{DIR}/{f}", x.astype(np.float32), SR, format="OGG", subtype="VORBIS", compression_level=.62 if kind == "sting" else .74)
        y, _ = sf.read(f"{DIR}/{f}"); meta[f] = {"events": events, "kind": kind, "s": round(len(y) / SR, 2)}
        note = f"  seam {np.abs(y[0] - y[-1]).max():.3f} (usual step {np.percentile(np.abs(np.diff(y, axis=0)), 99):.3f})" if kind == "loop" else ""
        print(f"{name:17} {kind} {len(y) / SR:6.2f}s {loud(y):6.1f} LUFS peak {np.abs(y).max():.2f} over .9: {np.mean(np.abs(y) > .9) * 100:.2f}%  {os.path.getsize(f'{DIR}/{f}') / 1e3:4.0f} KB{note}", flush=True)
    json.dump(meta, open(path, "w"), indent=1)
