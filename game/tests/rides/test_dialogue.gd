extends TestCase
## Every key the code can emit exists in all three languages, in the right script.


func _said_keys() -> PackedStringArray:
	var keys: PackedStringArray = ["DLG_OTP", "DLG_OTP_WRONG", "DLG_BUMP_1", "DLG_BUMP_2", "DLG_SPEEDING", "DLG_WRONG_SIDE",
		"DLG_CRASH", "DLG_PIN_1", "DLG_PIN_2", "DLG_CANCEL_PLAN", "DLG_CANCEL_LATE", "DLG_CANCEL_TRIP", "DLG_ARRIVE",
		"DLG_ARRIVE_QUICK", "DLG_PAY_" + Ride.CASH.to_upper(), "DLG_PAY_" + Ride.CHUKAVI_QR.to_upper(),
		"DLG_THANKS_TIP", "DLG_THANKS_GOOD", "DLG_THANKS_OK", "DLG_THANKS_BAD"]
	for kind in Memo.KINDS:
		for n in Memo.JOKES_PER_KIND:
			var m := Memo.make(kind, 100, n)
			for key: String in [m.title_key, m.joke_key]:
				if not keys.has(key): keys.append(key)
	for mood in PassengerGenerator.MOODS:
		keys.append(RideDialogue.mood_line("GREET", mood))
		keys.append(RideDialogue.mood_line("START", mood))
		keys.append(RideDialogue.mood_line("CHAT", mood, 1))
		keys.append(RideDialogue.mood_line("CHAT", mood, 2))
		keys.append(RideDialogue.mood_key(mood))
	return keys


func test_all_keys_in_all_languages() -> void:
	RideDialogue.install()
	var before := TranslationServer.get_locale()
	var scripts := {"gu": [0x0A80, 0x0AFF], "hi": [0x0900, 0x097F]}
	var english := {}
	for locale in RideDialogue.LOCALES:
		TranslationServer.set_locale(locale)
		for key in _said_keys():
			var text := RideDialogue.text(key, {"otp": "0427", "place_key": "MOOD_CALM", "metres": 85})
			check(text != key and text != "", "%s in %s" % [key, locale])
			check(not text.contains("{"), "unfilled placeholder in %s %s" % [key, locale])
			if locale == "en": english[key] = text
			else:
				check(text != english[key], "%s is not translated to %s" % [key, locale])
				var own := 0
				var other := 0
				for c in text:
					var u := c.unicode_at(0)
					if u >= scripts[locale][0] and u <= scripts[locale][1]: own += 1
					# The danda signs are shared by all Indian scripts.
					elif u >= 0x0900 and u <= 0x0DFF and u != 0x0964 and u != 0x0965: other += 1
				check(own >= 2 and other == 0, "script of %s in %s: %s" % [key, locale, text])
	TranslationServer.set_locale("gu")
	check(RideDialogue.text("DLG_OTP", {"otp": "0427"}).contains("0427"), "otp keeps its leading zero")
	check(RideDialogue.text("DLG_PIN_1", {"place_key": "MOOD_CALM", "metres": 85}).contains("શાંત"), "place is translated too")
	TranslationServer.set_locale(before)
