class_name RideDialogue
extends RefCounted
## Passenger lines. The ride logic only emits keys; the text lives in dialogue.csv.

const LOCALES: PackedStringArray = ["en", "gu", "hi"]

static var _installed: bool = false


## Registers dialogue.csv with the TranslationServer. RideManager.setup() calls it; safe to repeat.
static func install() -> void:
	if _installed: return
	_installed = true
	add_table("res://rides/dialogue")


## Registers an imported CSV, given its path without ".csv".
static func add_table(base: String) -> void:
	for locale: String in LOCALES:
		var t := load("%s.%s.translation" % [base, locale]) as Translation
		if t == null: push_error("RideDialogue: %s.csv is not imported for %s" % [base, locale])
		else: TranslationServer.add_translation(t)


static func mood_line(situation: String, mood: String, variant: int = 0) -> String:
	var key: String = "DLG_%s_%s" % [situation, mood.to_upper()]
	return key if variant == 0 else "%s_%d" % [key, variant]


static func mood_key(mood: String) -> String:
	return "MOOD_" + mood.to_upper()


## Ready-to-show text for a passenger_said signal. Arguments named *_key are translated first,
## so {place} is filled from place_key.
static func text(key: String, args: Dictionary = {}) -> String:
	var filled: Dictionary = {}
	for k: String in args:
		if k.ends_with("_key"): filled[k.trim_suffix("_key")] = TranslationServer.translate(StringName(str(args[k])))
		else: filled[k] = args[k]
	return String(TranslationServer.translate(StringName(key))).format(filled)
