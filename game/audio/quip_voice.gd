class_name QuipVoice
extends RefCounted
## The phone's own text-to-speech. Everything is a no-op when there is none (headless, most Linux PCs).
## Tests replace this class with a silent one.

## Chosen voice ids by language code; only languages that have a voice.
var _voices: Dictionary = {}
var _looks_left: int = 2


func available() -> bool:
	return DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH) \
		and bool(ProjectSettings.get_setting("audio/general/text_to_speech", false))


## Reads the voice list once. Android may still be starting its engine then, so an empty list gets one more look.
func find_voices() -> void:
	if not _voices.is_empty() or _looks_left <= 0 or not available(): return
	_looks_left -= 1
	for v: Dictionary in DisplayServer.tts_get_voices():
		var tag: String = str(v.language).replace("-", "_").to_lower()
		var code: String = tag.get_slice("_", 0)
		if code == "guj": code = "gu"
		elif code == "hin": code = "hi"
		elif code == "eng": code = "en"
		# The first voice wins, except that Indian English beats any other English.
		if not _voices.has(code) or (code == "en" and tag.ends_with("_in") and not str(_voices["en_tag"]).ends_with("_in")):
			_voices[code] = str(v.id)
			_voices[code + "_tag"] = tag


func has_voice(code: String) -> bool:
	return _voices.has(code)


## Returns at once; the phone speaks on its own thread. volume is 0 to 1.
func speak(text: String, code: String, volume: float) -> void:
	if not has_voice(code) or not available(): return
	DisplayServer.tts_speak(text, _voices[code], roundi(clampf(volume, 0.0, 1.0) * 100.0), 1.05, 1.05, 0, true)


func stop() -> void:
	if not _voices.is_empty() and available(): DisplayServer.tts_stop()
