"""The cast. tone = throat blend, style = melody blend, pitch = resampling factor (moves pitch and formants
together, like a smaller or larger person), speed = talking speed, range = how lively the melody is."""
CAST = {
    "driver":  dict(tone={"hm_omega": .7, "am_puck": .3}, style={"hm_omega": 1}, pitch=1.0, speed=1.12),
    "amit":    dict(tone={"hm_psi": .75, "am_michael": .25}, style={"hm_psi": 1}, pitch=1.03, speed=1.12),
    "dada":    dict(tone={"hm_psi": .5, "bm_george": .5}, style={"hm_omega": 1}, pitch=.94, speed=.92, old=1),
    "jay":     dict(tone={"hm_omega": .5, "am_liam": .5}, style={"hm_psi": 1}, pitch=1.10, speed=1.2),
    "mansukh": dict(tone={"hm_omega": .55, "am_onyx": .45}, style={"hm_omega": 1}, pitch=.95, speed=1.05),
    "raghu":   dict(tone={"hm_psi": .5, "am_fenrir": .5}, style={"hm_psi": .6, "hm_omega": .4}, pitch=.97, speed=1.1),
    "vikas":   dict(tone={"hm_psi": .4, "im_nicola": .6}, style={"hm_omega": 1}, pitch=1.0, speed=1.15),
    "savita":  dict(tone={"hf_beta": 1}, style={"hf_beta": 1}, pitch=.96, speed=1.08),
    "nisha":   dict(tone={"hf_alpha": 1}, style={"hf_alpha": 1}, pitch=1.03, speed=1.12),
    "kavya":   dict(tone={"hf_alpha": .5, "af_heart": .5}, style={"hf_beta": 1}, pitch=1.06, speed=1.18),
    "meera":   dict(tone={"hf_beta": .5, "bf_emma": .5}, style={"hf_alpha": 1}, pitch=.98, speed=1.1),
    "ba":      dict(tone={"hf_beta": .5, "ef_dora": .5}, style={"hf_beta": 1}, pitch=.90, speed=.9, old=1),
    "riya":    dict(tone={"hf_alpha": .5, "af_bella": .5}, style={"hf_alpha": 1}, pitch=1.09, speed=1.2),
    "police_m": dict(tone={"hm_omega": .4, "am_michael": .3, "am_onyx": .3}, style={"hm_omega": 1}, pitch=.92, speed=1.06),
    "police_w": dict(tone={"hf_beta": .5, "af_kore": .5}, style={"hf_beta": 1}, pitch=.94, speed=1.08),
    "medic_m":  dict(tone={"hm_psi": .6, "am_echo": .4}, style={"hm_psi": 1}, pitch=1.0, speed=1.04),
    "medic_w":  dict(tone={"hf_alpha": .6, "af_sarah": .4}, style={"hf_alpha": 1}, pitch=1.0, speed=1.04),
}

# The purest Hindi voice for a man and a woman; used more strongly when a blend was not understood.
NATIVE = {"m": "hm_omega", "f": "hf_beta"}
