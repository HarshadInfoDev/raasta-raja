class_name UiText
extends RefCounted
## Loads the three languages and formats money, distance and time.

const LANGUAGES: Dictionary = {"en": "English", "gu": "ગુજરાતી", "hi": "हिन्दी"}
static var _loaded := false


static func ensure_loaded() -> void:
	if _loaded: return
	_loaded = true
	for code: String in LANGUAGES:
		var path := "res://ui/strings.%s.translation" % code
		var t := load(path) as Translation
		if t == null: push_error("UiText: missing " + path)
		else: TranslationServer.add_translation(t)


static func device_language() -> String:
	var code := OS.get_locale_language()
	return code if LANGUAGES.has(code) else "en"


static func set_language(code: String) -> void:
	ensure_loaded()
	TranslationServer.set_locale(code)


static func t(key: String, args: Dictionary = {}) -> String:
	ensure_loaded()
	var s := String(TranslationServer.translate(key))
	if s == key and key != "": push_error("UiText: no translation for '%s'" % key)
	return s.format(args)


## Paise to rupees with Indian digit grouping: 12345678 -> ₹1,23,456.78
static func money(paise: int, with_paise: bool = true) -> String:
	var whole := absi(paise) / 100
	var digits := str(whole)
	var out := digits.right(3)
	digits = digits.left(-3) if digits.length() > 3 else ""
	while digits != "":
		out = digits.right(2) + "," + out
		digits = digits.left(-2) if digits.length() > 2 else ""
	var sign_text := "-" if paise < 0 else ""
	var tail := ".%02d" % (absi(paise) % 100) if with_paise else ""
	return sign_text + "₹" + out + tail


static func distance(metres: float) -> String:
	if metres < 1000.0:
		var step := 10.0 if metres >= 50.0 else 5.0
		var shown := maxi(0, int(roundf(metres / step) * step))
		if shown < 1000: return t("ui_metres", {"n": shown})
	return t("ui_kilometres", {"n": "%.1f" % (metres / 1000.0)})
