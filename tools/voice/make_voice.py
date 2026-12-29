#!/usr/bin/env python3
"""Records every line of game/audio/voice/lines.csv with the voices of cast.py, checks each clip by speech
recognition and writes game/assets/voice/. Resumable: finished clips are kept until their text or voice changes.
  make_voice.py            make what is missing, then clips.json
  make_voice.py plan       only show how many clips there will be
  make_voice.py redo 0.7   try again every clip that scored below 0.7
                           (BHOPU_SHARD=0 or 1 with BHOPU_SHARDS=2: two processes share the work; then run `pack`)
  make_voice.py encode     compress all masters again (BHOPU_KBPS=24)
  make_voice.py rescore    compare the stored answers of the recogniser with the text again
  make_voice.py pack       only write clips.json and the report"""
import csv, hashlib, json, os, shutil, sys, time, zlib
from collections import Counter, defaultdict
from fractions import Fraction
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = f"{ROOT}/game/assets/voice"
WORK = os.environ.get("BHOPU_VOICE_WORK", "/home/claude/tts/work")
SR = 24000
LANGS = ["gu", "hi", "en"]
from cast_list import CAST, NATIVE

STAGE2 = set("drift overtake overtaken police_near police_chase police_escape mission_done mission_failed goal_step combo_calm stunt_jump "
             "cow_ahead uturn_wrong pickup_wait engine_dead refuse_offer day_record".split())
OFTEN = {"overtaken", "traffic_honked", "traffic_cut_off", "traffic_jam", "ped_dodge", "near_miss", "harsh_brake"}
# How often each voice should have its own line in an event (default 1).
DEPTH = {"ride_chat": 2}
# Events that come once a ride or less: the two extra adult passengers leave them to the voices nearest to theirs.
RARE = set("otp_wrong otp_ok cancel low_rating high_rating pay_cash pay_upi tip rain night memo_signal memo_speeding memo_wrong_side "
           "red_light_wait wrong_turn breaker ride_slow harsh_turn arrive pothole long_jam crash_big".split())
#          pitch speed  melody: start, middle, end (relative)
MOOD = {"happy": (1.03, 1.04, .02, .0, .01), "laugh": (1.03, 1.05, .0, .02, .03), "surprise": (1.05, 1.02, .05, .0, .02),
        "angry": (1.02, 1.08, .03, .02, -.02), "frustrated": (.99, .98, .02, .0, -.04), "calm": (.98, .94, .0, .0, -.02),
        "scared": (1.06, 1.12, .02, .03, .04), "sarcastic": (.99, .93, -.02, .03, -.03)}


def load_lines():
    return list(csv.DictReader(open(f"{ROOT}/game/audio/voice/lines.csv", encoding="utf-8")))


def plan(lines):
    voices = json.load(open(f"{ROOT}/game/audio/voice/voices.json"))
    use = defaultdict(list); late = []
    pools = defaultdict(list)
    for l in lines:
        if l.get("tone") or l["event"] in STAGE2:
            late.append(l)
        else:
            pools[l["event"], l["role"]].append(l)
    fits = lambda l, v: l["sex"] in ("any", v["sex"]) and l["age"] in ("any", v["age"])
    for (event, role), pool in pools.items():
        cast = [n for n, v in voices.items() if role in v["role"]]
        if role in ("driver", "police", "medic"):   # one or two voices only: every line once
            for i, l in enumerate(pool):
                use[l["id"]] = [cast[i % len(cast)]]
            continue
        if role == "passenger":
            cast = [n for n in cast if n not in (("mansukh", "meera") if event in RARE else ())]
            if event in RARE:                       # five of the six others, another one missing each time
                del cast[zlib.crc32(event.encode()) % len(cast)]
        if role in ("pedestrian", "traffic"):       # heard from strangers: half of the cast per event is enough
            k = zlib.crc32((event + role).encode()) % 2
            if event.startswith("acc_"):
                cast = [n for n in cast if n not in ("raghu", "vikas", "riya", "mansukh", "savita")]
            men, women = [n for n in cast if voices[n]["sex"] == "m"], [n for n in cast if voices[n]["sex"] == "f"]
            cast = men[k::2] + women[1 - k::2]
        for turn in range(DEPTH.get(event, 1)):
            for n in cast:
                can = [l for l in pool if fits(l, voices[n]) and n not in use[l["id"]] and len(use[l["id"]]) < 4]
                if can:
                    use[min(can, key=lambda l: (len(use[l["id"]]), l["age"] == "any", l["id"]))["id"]].append(n)
        for l in pool:                              # no line without a voice
            if not use[l["id"]]:
                can = [n for n, v in voices.items() if role in v["role"] and fits(l, v)]
                use[l["id"]].append(min(can, key=lambda n: sum(n in use[x["id"]] for x in pool)))
    first = Counter()                               # the first voice of a line is recorded for certain: spread these evenly
    for l in (l for l in lines if use[l["id"]]):
        use[l["id"]].sort(key=lambda n: first[n]); first[use[l["id"]][0]] += 1
    # Second stage (new events, cheeky lines): one voice a line, two for frequent events; whoever said least so far.
    said = Counter()
    for l in late:
        can = sorted((n for n, v in voices.items() if l["role"] in v["role"] and fits(l, v)), key=lambda n: (said[l["event"], n], said[n], n))
        use[l["id"]] = can[:2 if l["event"] in OFTEN else 1]
        for n in use[l["id"]]:
            said[n] += 1; said[l["event"], n] += 1
    return use


def k_weight(x):
    """ITU-R BS.1770 filters, worked out for our sample rate."""
    from scipy.signal import lfilter
    for kind, f0, g, q in (("shelf", 1681.97, 3.99984, .70717), ("high", 38.135, 0, .50033)):
        K = np.tan(np.pi * f0 / SR)
        if kind == "shelf":
            vh = 10 ** (g / 20); vb = vh ** .4996667741545416; a0 = 1 + K / q + K * K
            b = [(vh + vb * K / q + K * K) / a0, 2 * (K * K - vh) / a0, (vh - vb * K / q + K * K) / a0]
        else:
            a0 = 1 + K / q + K * K; b = [1, -2, 1]
        x = lfilter(b, [1, 2 * (K * K - 1) / a0, (1 - K / q + K * K) / a0], x)
    return x


def lufs(x):
    y = k_weight(np.pad(x, (0, max(0, 9600 - len(x)))))
    p = np.array([np.mean(y[i:i + 9600] ** 2) for i in range(0, len(y) - 9599, 2400)]) + 1e-12
    L = lambda v: -.691 + 10 * np.log10(np.mean(v))
    q = p[-.691 + 10 * np.log10(p) > -70]
    if not len(q):
        return -99.0
    q2 = q[-.691 + 10 * np.log10(q) > L(q) - 10]
    return float(L(q2 if len(q2) else q))


def envelope(x, step=240):
    n = len(x) // step
    return np.sqrt(np.mean(x[:n * step].reshape(n, step) ** 2, 1) + 1e-12)


def finish(x, c, mood):
    """Size of the speaker, melody, age, then trim, high-pass, compression, equal loudness."""
    from scipy.signal import butter, sosfilt, resample_poly
    f = Fraction(c["pitch"] * MOOD[mood][0]).limit_denominator(40)
    x = resample_poly(x, f.denominator, f.numerator)
    t = np.linspace(0, 1, len(x))
    rate = 1 + np.interp(t, [0, .15, .55, .9, 1], [MOOD[mood][2], MOOD[mood][2], MOOD[mood][3], MOOD[mood][4], MOOD[mood][4]])
    if c.get("old"):
        rate += .006 * np.sin(2 * np.pi * 5.3 * np.arange(len(x)) / SR)
    pos = np.cumsum(rate)
    x = np.interp(np.arange(0, pos[-1]), pos, x)
    if c.get("old"):
        x = x * (1 + .06 * np.sin(2 * np.pi * 5.3 * np.arange(len(x)) / SR + 1))
    x = sosfilt(butter(2, 95 if c["low"] else 130, "high", fs=SR, output="sos"), x)
    e = envelope(x)
    loud = np.where(e > np.max(e) * 10 ** (-36 / 20))[0]
    x = x[max(0, loud[0] - 2) * 240:(loud[-1] + 5) * 240]
    # long pauses down to 0.28 s
    e = envelope(x); quiet = e < np.max(e) * 10 ** (-34 / 20); keep = np.ones(len(x), bool); i = 0
    while i < len(quiet):
        j = i
        while j < len(quiet) and quiet[j]:
            j += 1
        if j - i > 28:
            keep[(i + 14) * 240:(j - 14) * 240] = False
        i = max(j, i + 1)
    cuts = np.where(np.diff(keep.astype(int)) == -1)[0]
    parts, last = [], 0
    if len(cuts):
        y = x[keep]
        for k in cuts:                              # soften each splice
            at = int(keep[:k + 1].sum()); w = np.hanning(481)
            y[max(0, at - 240):at + 241] *= 1 - w[:len(y[max(0, at - 240):at + 241])]
        x = y
    # gentle 2.5:1 compression above -16 dB of the loud parts
    e = np.interp(np.arange(len(x)), np.arange(len(envelope(x))) * 240 + 120, np.convolve(envelope(x), np.ones(5) / 5, "same"))
    over = np.maximum(0, 20 * np.log10(e / (np.percentile(e, 95) + 1e-9) + 1e-9) + 9)
    x = x * 10 ** (-over * .6 / 20)
    for _ in range(3):                              # loudness and a soft ceiling, together
        x = x * 10 ** ((-18 - lufs(x)) / 20)
        big = np.abs(x) > .6
        x[big] = np.sign(x[big]) * (.6 + .22 * np.tanh((np.abs(x[big]) - .6) / .22))
    n = int(.006 * SR); m = int(.025 * SR)
    x[:n] *= np.linspace(0, 1, n); x[-m:] *= np.linspace(1, 0, m) ** 1.5
    return x.astype(np.float32)


def mouth(x):
    from scipy.signal import butter, sosfilt
    e = envelope(sosfilt(butter(2, [250, 3500], "band", fs=SR, output="sos"), x), SR // 20)
    v = np.clip((e / (np.percentile(e, 92) + 1e-9) - .06) / .94, 0, 1) ** .75
    d = np.round(v * 9).astype(int)
    d[-1:] = 0
    return "".join(map(str, d))


def pitch_of(x):
    """Median voice pitch in Hz by autocorrelation; only for the report."""
    out = []
    for i in range(0, len(x) - 1440, 720):
        w = x[i:i + 1440] * np.hanning(1440)
        if np.sqrt(np.mean(w ** 2)) < .03:
            continue
        a = np.fft.irfft(np.abs(np.fft.rfft(w, 4096)) ** 2)[:400]
        k = 60 + int(np.argmax(a[60:340]))
        if a[k] > .45 * a[0]:
            out.append(SR / k)
    return float(np.median(out)) if out else 0.0


def encode(key, rate=os.environ.get("BHOPU_KBPS", "24")):
    """Master WAV to managed-bitrate Vorbis: the best setting that keeps the whole set inside its 14 MB."""
    import subprocess
    os.makedirs(os.path.dirname(f"{OUT}/{key}"), exist_ok=True)
    subprocess.run(["ffmpeg", "-loglevel", "error", "-y", "-i", f"{WORK}/master/{key}.wav", "-c:a", "libvorbis", "-b:a", rate + "k", "-minrate", "12k",
                    "-maxrate", "48k", "-map_metadata", "-1", "-fflags", "+bitexact", "-flags:a", "+bitexact", "-threads", "1", f"{OUT}/{key}.ogg"], check=True)


VOICES = 2           # at most so many voices for a line in Gujarati and Hindi
BUDGET = 18.9e6     # bytes for all voice files; the contract says 19 MB
MEN = ("driver", "amit", "dada", "jay", "mansukh", "raghu", "vikas", "police_m", "medic_m")


class Studio:
    def __init__(self):
        import say, hear
        self.say, self.hear, self.sp = say, hear, say.Speaker(int(os.environ.get("BHOPU_THREADS", "1")))

    def take(self, text, lang, voice, mood, route, slower, native):
        c = dict(CAST[voice]); c["low"] = voice in MEN
        tone = dict(c["tone"])
        if native:                                  # lean on the pure Hindi voice when a blend was not clear
            base = NATIVE["m" if c["low"] else "f"]
            tone = {k: v * .4 for k, v in tone.items()}; tone[base] = tone.get(base, 0) + .6
        vec = self.sp.blend(tone, c["style"])
        speed = c["speed"] * MOOD[mood][1] * slower / (c["pitch"] * MOOD[mood][0])
        return finish(self.sp.raw(self.say.phonemes(text, lang, route), vec, speed), c, mood)

    def clip(self, text, lang, voice, mood, tries=((0, 1, 0),), second=False):
        """Best of `tries`; a take that is too long is spoken again a little faster. One listening per take."""
        best = None
        for route, slower, native in tries:
            x = self.take(text, lang, voice, mood, route, slower, native)
            d = len(x) / SR
            if d > 4.0:
                x = self.take(text, lang, voice, mood, route, slower * min(1.2, d / 3.6), native)
            s, heard = self.hear.score(x, text, lang, second)
            if best is None or s > best[0]:
                best = (s, x, heard)
            if s >= .86:
                break
        return best[1], best[0], best[2]


AGAIN = [(0, .92, 1), (1, .95, 1), (0, .86, 1)]

def main():
    import soundfile as sf
    mode = sys.argv[1] if len(sys.argv) > 1 else "make"
    lines = load_lines(); use = plan(lines); byid = {l["id"]: l for l in lines}
    # English, the language least used in the game, gets one voice a line; the space goes to Gujarati and Hindi.
    jobs = [(l["id"], g, v) for l in lines for g in LANGS for v in use[l["id"]][:1 if g == "en" else VOICES]]
    if mode == "plan":
        print(len(lines), "lines,", len(jobs), "clips", Counter(v for _, _, v in jobs)); return
    os.makedirs(WORK, exist_ok=True)
    log = f"{WORK}/clips.jsonl"; done = {}

    def reload():
        if os.path.exists(log):
            for r in map(json.loads, open(log)):
                done[r["key"]] = r
    reload()
    key = lambda j: f"{j[1]}/{j[0]}__{j[2]}"
    stamp = lambda j: hashlib.md5(json.dumps([byid[j[0]][j[1]], byid[j[0]]["mood"], CAST[j[2]]], sort_keys=True).encode()).hexdigest()[:10]
    ok = lambda j: key(j) in done and done[key(j)]["h"] == stamp(j) and os.path.exists(f"{OUT}/{key(j)}.ogg")
    def pack():
        reload()
        good = [j for j in jobs if ok(j)]
        want = {key(j) for j in good}
        for g in LANGS:                                 # files of dropped lines or voices
            for f in os.listdir(f"{OUT}/{g}") if os.path.isdir(f"{OUT}/{g}") else []:
                if mode == "pack" and f.endswith(".ogg") and f"{g}/{f[:-4]}" not in want:
                    os.remove(f"{OUT}/{g}/{f}")
        clips = {}
        for j in good:
            r = done[key(j)]
            clips.setdefault(j[0], {}).setdefault(j[1], []).append({"v": j[2], "s": r["s"], "m": r["m"]})
        with open(f"{WORK}/clips.json", "w") as f:
            json.dump(clips, f, separators=(",", ":"))
        shutil.copy(f"{WORK}/clips.json", f"{OUT}/.clips.tmp"); os.replace(f"{OUT}/.clips.tmp", f"{OUT}/clips.json")
        return good

    if mode in ("make", "redo"):
        shard, shards = int(os.environ.get("BHOPU_SHARD", "0")), int(os.environ.get("BHOPU_SHARDS", "1"))   # several processes at once
        bar = float(sys.argv[2]) if mode == "redo" else 0
        todo = [j for j in jobs if (done.get(key(j), {}).get("score", 1) < bar and not done[key(j)].get("re")) if ok(j)] if mode == "redo" else [j for j in jobs if not ok(j)]
        todo.sort(key=lambda j: use[j[0]].index(j[2]) > 0)     # one voice for every line in all languages first
        todo = todo[shard::shards]
        st = Studio(); t0 = time.time(); print(len(todo), "to do", flush=True)
        for n, j in enumerate(todo):
            if n % 10 == 0:
                reload()
            if use[j[0]].index(j[2]) and sum(done[key(q)]["bytes"] for q in jobs if key(q) in done) > BUDGET:
                print("budget reached, the remaining extra voices are left out"); break
            l = byid[j[0]]; old = done.get(key(j)) if ok(j) else None
            x, s, heard = st.clip(l[j[1]], j[1], j[2], l["mood"], *((AGAIN, True) if mode == "redo" else ()))
            better = not old or s > old["score"] + .01
            if better:
                os.makedirs(f"{WORK}/master/{j[1]}", exist_ok=True)
                sf.write(f"{WORK}/master/{key(j)}.wav", x, SR, subtype="PCM_16")
                encode(key(j))
                y, _ = sf.read(f"{OUT}/{key(j)}.ogg", dtype="float32")
                r = dict(key=key(j), h=stamp(j), score=round(s, 3), heard=heard, s=round(len(y) / SR, 2), m=mouth(y), peak=round(float(np.abs(y).max()), 3),
                         lufs=round(lufs(y), 1), f0=round(pitch_of(y)), bytes=os.path.getsize(f"{OUT}/{key(j)}.ogg"))
            else:
                r = old
            if mode == "redo":
                r = dict(r, re=1)
            done[key(j)] = r
            open(log, "a").write(json.dumps(r, ensure_ascii=False) + "\n")
            if n % 20 == 0:
                print(f"{n} {time.time() - t0:.0f}s {key(j)} {s:.2f}", flush=True)
            if n % 20 == 19 and shard == 0:
                pack()
    if mode == "rescore":
        import hear
        for r in done.values():
            i = r["key"][3:].split("__")[0]
            if i in byid:
                r["score"] = round(hear.near(r["heard"], byid[i][r["key"][:2]], r["key"][:2]), 3)
        open(log, "w").write("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in done.values()))
    if mode == "encode":
        for j in jobs:
            if ok(j):
                encode(key(j)); r = done[key(j)]; r["bytes"] = os.path.getsize(f"{OUT}/{key(j)}.ogg")
                y, _ = sf.read(f"{OUT}/{key(j)}.ogg", dtype="float32"); r.update(peak=round(float(np.abs(y).max()), 3), lufs=round(lufs(y), 1), s=round(len(y) / SR, 2), m=mouth(y))
        open(log, "w").write("".join(json.dumps(r, ensure_ascii=False) + "\n" for r in done.values()))
    good = pack()
    R = [done[key(j)] for j in good]
    if not R:
        return
    print(f"{len(R)}/{len(jobs)} clips, {sum(r['bytes'] for r in R) / 1e6:.2f} MB, clips.json {os.path.getsize(OUT + '/clips.json') / 1e3:.0f} KB")
    print("seconds %.2f..%.2f" % (min(r["s"] for r in R), max(r["s"] for r in R)), "| LUFS %.1f..%.1f" % (min(r["lufs"] for r in R), max(r["lufs"] for r in R)), "| peak max", max(r["peak"] for r in R))
    for g in LANGS:
        q = np.array([r["score"] for r in R if r["key"].startswith(g)])
        if len(q):
            print(g, "heard: mean %.2f, worst tenth below %.2f, under 0.6: %d of %d" % (q.mean(), np.percentile(q, 10), (q < .6).sum(), len(q)))
    for v in CAST:
        q = [r for r in R if r["key"].endswith("__" + v)]
        if q:
            print(f"  {v:8} {len(q):4} clips  pitch {np.median([r['f0'] for r in q]):.0f} Hz  heard {np.mean([r['score'] for r in q]):.2f}")
    json.dump(sorted(R, key=lambda r: r["score"]), open(f"{WORK}/report.json", "w"), ensure_ascii=False, indent=0)


if __name__ == "__main__":
    main()
