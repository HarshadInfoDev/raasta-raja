"""Text to phonemes to raw speech with Kokoro-82M. Shared by make_voice.py and cast_check.py."""
import os, re, unicodedata
import numpy as np
import onnxruntime as ort
from kokoro_onnx import Kokoro
from kokoro_onnx.tokenizer import Tokenizer

TTS = os.environ.get("BHOPU_TTS", "/home/claude/tts")
SR = 24000
_tok = Tokenizer()
RR = "ɽ"    # how the flapped r of "gaadi" is passed on; espeak writes "r.", whose dot Kokoro reads as a full stop

# Spelling fixes for the phonemiser only; the subtitle keeps the normal spelling.
RESPELL = {
    "gu": {"ભોંપુ": "ભોમ્પુ", "ઓટીપી": "ઓ ટી પી", "એસી": "એ સી", "વાઇફાઇ": "વાઈ ફાઈ"},
    "hi": {"भोंपू": "भोम्पू", "ओटीपी": "ओ टी पी", "एसी": "ए सी", "वाईफ़ाई": "वाई फ़ाई"},
    "en": {"OTP": "O T P", "Arre": "array", "arre": "array", "re re re": "ray ray ray", "Baap re": "Bahp ray",
           "baap re": "bahp ray", "bhajiya": "bhajeeya", "khichdi": "khitch dee", "chai": "chye", "fafda": "faafda",
           "Namaste": "Nuhmustay", "kho kho": "koh koh", "Diwali": "Deevaalee", "jalebi": "jalaybee",
           "Uff": "Oof", "mummy": "mummee", "WiFi": "why fye", "paneer": "puneer"},
}
# English as an Indian speaker says it, written with the sounds the Hindi voices know.
INDIAN = [("aɪ", "aːɪ"), ("aʊ", "aːʊ"), ("eɪ", "eː"), ("oʊ", "oː"), ("əʊ", "oː"), ("ɔɪ", "ɔːɪ"),
          ("tʃ", "ʧ"), ("dʒ", "ʤ"), ("ɚ", "əɾ"), ("ɜː", "ɜːɾ"), ("ɑːɹ", "aːɾ"), ("ɑː", "aː"), ("æ", "ɛ"),
          ("θ", "tʰ"), ("ð", "d̪"), ("t", "ʈ"), ("d", "ɖ"), ("ɖ̪", "d"), ("ʈʰ", "tʰ"), ("ɹ", "ɾ"), ("w", "ʋ"), ("ᵻ", "ɪ")]


def deva(t):
    t = t.replace("ળ", "લ")          # the Hindi rules know no retroflex l
    return "".join(chr(ord(c) - 0x0A80 + 0x0900) if 0x0A80 <= ord(c) <= 0x0AFF else c for c in t)


def phonemes(text, lang, route=0):
    """route 0 is the normal way; 1 is the second attempt when a clip was not understood."""
    for a, b in RESPELL[lang].items():
        text = text.replace(a, b)
    text = text.replace("...", "…").replace("।", ".")
    text = text.replace("िंग", "िन्ग").replace("િંગ", "િન્ગ")      # espeak swallows the t of "meeting" otherwise
    if lang == "gu":
        # The Hindi rules drop the silent "a" where Gujarati does; espeak's own Gujarati rules often do not.
        if route == 0:
            p = _tok.phonemize(deva(text), "hi")
        else:
            p = _tok.phonemize(text, "gu").replace("r.", "l").replace("ʌ̃", "ã")
        p = re.sub(r"ʊn(?=[ ,.!?…]|$)", "ũ", p).replace("pʰ", "f")
        return unicodedata.normalize("NFD", p.replace("r.", RR)).replace("c\u0327", "ç")
    if lang == "hi":
        return _tok.phonemize(text, "hi").replace("r.", RR)
    p = _tok.phonemize(text, "en-us").replace("ɾ", "t")     # no American flapped t
    if route == 0:
        for a, b in INDIAN:
            p = p.replace(a, b)
        return p.replace("ɾɾ", "ɾ")
    for a, b in [("eɪ", "A"), ("aɪ", "I"), ("oʊ", "O"), ("aʊ", "W"), ("ɔɪ", "Y"), ("tʃ", "ʧ"), ("dʒ", "ʤ"), ("ɚ", "əɹ"), ("ɜː", "ɜɹ"), ("ːɹ", "ɹ")]:
        p = p.replace(a, b)
    return p


class Speaker:
    def __init__(self, threads=1):
        o = ort.SessionOptions()
        o.intra_op_num_threads = threads
        o.inter_op_num_threads = 1
        s = ort.InferenceSession(f"{TTS}/kokoro-v1.0.onnx", o, providers=["CPUExecutionProvider"])
        self.k = Kokoro.from_session(s, f"{TTS}/voices-v1.0.bin")
        self.v = np.load(f"{TTS}/voices-v1.0.bin")

    def blend(self, tone, style):
        """tone: whose throat (first half of the vector); style: whose melody (second half)."""
        def mix(m):
            w = sum(m.values())
            return sum(self.v[n] * (x / w) for n, x in m.items())
        return np.concatenate([mix(tone)[..., :128], mix(style)[..., 128:]], -1).astype(np.float32)

    def raw(self, ph, vec, speed):
        x, _ = self.k.create(ph, voice=vec, speed=float(np.clip(speed, 0.5, 2.0)), is_phonemes=True, trim=False)
        return np.asarray(x, np.float32).reshape(-1)
