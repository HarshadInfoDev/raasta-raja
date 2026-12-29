"""One sentence per language with every voice: is each voice understood, and are they different from each other?"""
import sys, numpy as np, soundfile as sf, os
from make_voice import Studio, SR, WORK, pitch_of, lufs
from cast_list import CAST
T = {"gu": "ધીમે ચલાવો ભાઈ, ટિફિનની કઢી ખોળામાં આવી!", "hi": "घर पे दूध उबल रहा है? गाड़ी धीरे चलाइए!", "en": "Neighbours ask where I'm going, then give me three errands!"}
st = Studio(); os.makedirs(f"{WORK}/cast", exist_ok=True)
for v in sys.argv[1:] or CAST:
    out = []
    for g, t in T.items():
        x = st.take(t, g, v, "happy", 0, 1, 0); s, h = st.hear.score(x, t, g)
        sf.write(f"{WORK}/cast/{v}_{g}.wav", x, SR)
        S = np.abs(np.fft.rfft(x)) ** 2; fr = np.fft.rfftfreq(len(x), 1 / SR)
        out.append(f"{g} {s:.2f} {len(x) / SR:.1f}s {pitch_of(x):.0f}Hz bright {np.sum(S * fr) / S.sum():.0f}" + (f" [{h}]" if s < .85 else ""))
    print(v, "|", " | ".join(out), flush=True)
