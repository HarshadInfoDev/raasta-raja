"""Speech recognition with Omnilingual ASR 300M and Whisper small (checking tools only), and how close the result sounds to the text."""
import os, re, difflib
import numpy as np, sherpa_onnx
from scipy.signal import resample_poly
import say

W = say.TTS + "/sherpa-onnx-whisper-small/small-"
O = say.TTS + "/omni/model/"
_r = {}


def _run(name, x, make):
    if name not in _r:
        _r[name] = make()
    s = _r[name].create_stream()
    if name != "omni":
        s.set_option("max_tokens_per_second", "18")
    s.accept_waveform(16000, resample_poly(x, 2, 3).astype(np.float32))
    _r[name].decode_stream(s)
    return s.result.text


def omni(x):
    return _run("omni", x, lambda: sherpa_onnx.OfflineRecognizer.from_omnilingual_asr_ctc(model=O + "model.int8.onnx", tokens=O + "tokens.txt", num_threads=int(os.environ.get("BHOPU_THREADS", "1"))))


def whisper(x, lang):
    """Gujarati is heard as Hindi: Whisper small knows the sounds, but cannot write Gujarati."""
    lang = "en" if lang == "en" else "hi"
    return _run(lang, x, lambda: sherpa_onnx.OfflineRecognizer.from_whisper(encoder=W + "encoder.int8.onnx", decoder=W + "decoder.int8.onnx",
                                                                            tokens=W + "tokens.txt", num_threads=int(os.environ.get("BHOPU_THREADS", "1")), language=lang))


FOLD = str.maketrans({"ʰ": "", "ː": "", "ˈ": "", "ˌ": "", "̃": "n", "ʌ": "a", "ə": "a", "ɐ": "a", "ɑ": "a", "ɪ": "i", "j": "i", "ʊ": "u", "ɔ": "o", "ɛ": "e",
                      "ʈ": "t", "ɖ": "d", "ɽ": "r", "ɾ": "r", "ɹ": "r", "ɳ": "n", "ŋ": "n", "m": "n", "ʂ": "s", "ʃ": "s", "c": "s", "ʧ": "s", "ɟ": "z", "ʤ": "z",
                      "ʋ": "v", "w": "v", "x": "k", "q": "k", "ɣ": "g", "ɡ": "g", "ɜ": "e", "p": "f", "b": "v"})


def skeleton(text, lang):
    p = say.phonemes(text, lang).translate(FOLD)
    return re.sub(r"(.)\1+", r"\1", re.sub(r"[^a-z]", "", p))


def _near(heard, text, lang):
    script = "gu" if re.search("[\u0a80-\u0aff]", heard) else "hi" if re.search("[\u0900-\u097f]", heard) else "en"
    return difflib.SequenceMatcher(None, skeleton(text, lang), skeleton(heard, script), autojunk=False).ratio()


def score(x, text, lang, second=False):
    """1.0 = heard exactly the intended sounds; the script of the answer does not matter. The quick recogniser guesses
    the language by itself and sometimes answers in Arabic letters, so `redo` asks Whisper for a second
    opinion on a poor result."""
    heard = omni(x)
    s = _near(heard, text, lang)
    if second and s < .8:
        h2 = whisper(x, lang)
        s2 = _near(h2, text, lang)
        if s2 > s:
            return s2, h2
    return s, heard
