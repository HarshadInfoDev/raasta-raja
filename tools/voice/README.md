# Voices and comic sounds of RideWala

Everything is recorded beforehand on a normal computer, offline and free. The game only plays small OGG files.

| File | What it is |
|---|---|
| `game/audio/voice/lines.csv` | All lines in English, Gujarati and Hindi. **Edit the jokes here.** |
| `game/audio/voice/voices.json` | Which voice may speak which role and which body |
| `cast_list.py` | How each voice is made: throat blend, melody blend, pitch, speed |
| `say.py` | Text to phonemes (with spelling fixes in `RESPELL`) to raw speech, Kokoro-82M |
| `make_voice.py` | Plans who says what, records, applies mood, equalises loudness, checks by speech recognition, writes the clips and `clips.json` |
| `hear.py` | The speech recognition check |
| `cast_check.py` | One sentence with every voice, for trying a new voice |
| `make_street.py` | Sirens, crash, glass, skid, crowd murmur, radio (`siren_*`, `crowd_murmur` are seamless loops) |
| `make_meme_band.py` | Meme music with recorded instruments (free sound font and CC0 samples, see the head of the file): 15 stings and five songs in `game/assets/audio/meme/`, and `meme.json` (which event plays what). Own melodies, written as scale steps |
| `make_comic.py` | The comic effects `game/assets/audio/comic_*.ogg`, computed, no samples |

## Set up once (about 1.5 GB, folder in `BHOPU_TTS`, default `/home/claude/tts`)

    python3 -m venv v && v/bin/pip install kokoro-onnx soundfile sherpa-onnx scipy
    # kokoro-v1.0.onnx and voices-v1.0.bin: github.com/thewh1teagle/kokoro-onnx, release model-files-v1.0
    # sherpa-onnx-whisper-small and sherpa-onnx-omnilingual-asr-1600-languages-300M-ctc-int8-2025-11-12 (unpack as omni/model):
    #   github.com/k2-fsa/sherpa-onnx, release asr-models
    # ffmpeg with libvorbis

## Rebuild

    cd tools/voice; P=/home/claude/tts/v/bin/python
    $P make_voice.py plan        # how many clips
    $P make_voice.py             # records only what is missing or changed (1.5 to 3 hours for everything)
    $P make_voice.py rescore; $P make_voice.py redo 0.7   # second chance for clips that were hard to understand
    $P make_voice.py encode      # compress again from the masters, BHOPU_KBPS=24
    # quicker: two processes, then one `pack`
    BHOPU_SHARDS=2 BHOPU_SHARD=0 $P make_voice.py & BHOPU_SHARDS=2 BHOPU_SHARD=1 $P make_voice.py; wait; $P make_voice.py pack
    $P make_comic.py && $P make_street.py && $P make_meme_band.py

`BHOPU_THREADS=2` uses two cores. Masters, log and `report.json` (worst clip first) are in `BHOPU_VOICE_WORK` (default `/home/claude/tts/work`).
After a change let Godot import the new files once (`godot --headless --import`).

## Rules
- English has one voice per line, Gujarati and Hindi one or two, until the budget (`BUDGET`, 19 MB) is used up. `plan()` in `make_voice.py` decides.
- Column `tone`: empty = clean; `cheeky` = only in Unfiltered Mode: teasing with mild words, never abuse, best aimed at oneself.
- Add new lines at the end of the file, so that the voices of the older lines stay as they are.
- Accident lines (`acc_*`, `medic_*`) never joke about somebody who is hurt.
- Original lines only: no film dialogue, known memes, songs, brands or real people; no jokes about religion, caste, body, region or work.
- A line with `sex` any must not use a verb form that tells whether a man or a woman speaks.
- Write numbers as words. A word that sounds wrong gets a spelling in `RESPELL`; the subtitle stays as it is.
- Gujarati is phonemised through Devanagari with the Hindi rules, because espeak's Gujarati rules keep silent vowels.
- Speech recognition only proves that the words can be understood. Whether a line is *funny* and the tone fits needs human ears.
