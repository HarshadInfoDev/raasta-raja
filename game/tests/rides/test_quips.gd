extends TestCase
## The driver's jokes: texts, timing, voices, and what sets them off.
const FakeVehicle := preload("res://tests/rides/fake_vehicle.gd")

class QuietRules extends TrafficRules:
	var red := false
	var breaker := false
	func waiting_at_red() -> bool: return red
	func at_breaker() -> bool: return breaker

const HINDI := {"name": "h", "id": "hi-in-x-local", "language": "hi_IN"}
const GUJARATI := {"name": "g", "id": "gu-in-x-local", "language": "gu-IN"}
var car: FakeVehicle
var law: QuietRules
var quips: DriverQuips
var lines: PackedStringArray = []
var spoken: Array = []
var voices: Array = []
var _locale := ""


func _begin() -> void:
	if _locale == "": _locale = TranslationServer.get_locale()
	car = FakeVehicle.new()
	add_child(car)
	law = QuietRules.new()
	add_child(law)
	quips = DriverQuips.new()
	quips.settings = UiSettings.new()
	quips.settings.path = "user://test_quips.cfg"
	quips.rng.seed = 4
	quips.list_voices = func() -> Array: return voices
	quips.speak = func(text: String, voice: String, volume: int) -> void: spoken.append([text, voice, volume])
	add_child(quips)
	quips.set_physics_process(false)
	quips.said.connect(func(k: String) -> void: lines.append(k))
	quips.bind(car, law)


func _exit_tree() -> void:
	if _locale != "": TranslationServer.set_locale(_locale)


func _pass(seconds: float) -> void:
	for i in int(seconds * 10.0): quips._physics_process(0.1)


func _event_of(key: String) -> String:
	return key.trim_prefix("QUIP_").rstrip("0123456789").trim_suffix("_").to_lower()


func test_enough_lines_in_three_languages() -> void:
	DriverQuips.install()
	for event: String in ["crash_small", "crash_big", "memo"]: check(DriverQuips.LINES[event] >= 8, "8 lines for " + event)
	for event: String in ["crash_animal_near", "near_miss", "long_jam", "pothole"]: check(DriverQuips.LINES[event] >= 5, "5 lines for " + event)
	var f := FileAccess.open("res://audio/quips.csv", FileAccess.READ)
	equal(Array(f.get_csv_line()), ["keys", "en", "gu", "hi"], "columns")
	var rows := {}
	var texts := {}
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 2: continue
		equal(row.size(), 4, "cells of " + row[0])
		rows[row[0]] = row
		for i in [1, 2, 3]:
			check(not texts.has(row[i]), "%s repeats a line" % row[0])
			texts[row[i]] = true
			check(row[i].length() <= 62, "%s is too long for the bubble in column %d" % [row[0], i])
			for c: String in row[i]:
				var u := c.unicode_at(0)
				check(UiKit.bold_font().has_char(u), "no glyph for '%s' in %s" % [c, row[0]])
				if i == 1: check(u < 0x0900, "English of " + row[0])
				if i == 2: check(u < 0x0900 or u >= 0x0A80, "Gujarati of " + row[0])
				if i == 3: check(u < 0x0A80 or u > 0x0AFF, "Hindi of " + row[0])
	var wanted := 0
	for event: String in DriverQuips.LINES:
		for i: int in DriverQuips.LINES[event]:
			wanted += 1
			check(rows.has("QUIP_%s_%d" % [event.to_upper(), i + 1]), "line %d of %s is missing" % [i + 1, event])
	equal(rows.size(), wanted, "no line that can never be heard")


func test_six_seconds_between_lines() -> void:
	_begin()
	car.collided.emit(3.0)
	car.collided.emit(7.0)
	_pass(5.8)
	car.collided.emit(7.0)
	equal(lines.size(), 1, "quiet for six seconds")
	_pass(0.4)
	car.collided.emit(7.0)
	equal(lines.size(), 2, "then the next one")


func test_never_the_same_twice_and_all_get_a_turn() -> void:
	_begin()
	for event: String in DriverQuips.LINES:
		lines.clear()
		var count: int = DriverQuips.LINES[event]
		for i in count * 20:
			quips.say(event)
			_pass(45.0)
		equal(lines.size(), count * 20, event)
		for i in range(1, lines.size()): check(lines[i] != lines[i - 1], "%s twice in a row" % lines[i])
		for i in count: check(lines.slice(0, count).has("QUIP_%s_%d" % [event.to_upper(), i + 1]), "line %d of %s in the first round" % [i + 1, event])


func test_crash_sizes_and_memo() -> void:
	_begin()
	car.collided.emit(0.8)
	equal(lines.size(), 0, "a scrape is no crash")
	car.collided.emit(2.0)
	_pass(7.0)
	car.collided.emit(6.0)
	_pass(7.0)
	law.memo_issued.emit(Memo.make("signal", 1, 5000, 0))
	equal(Array(lines).map(_event_of), ["crash_small", "crash_big", "memo"], "events")


func test_pothole_but_not_breaker_or_crash() -> void:
	_begin()
	quips._since_hit_s = 0.0
	car.bumped.emit(3.0)
	_pass(2.0)
	law.breaker = true
	car.bumped.emit(3.0)
	law.breaker = false
	car.bumped.emit(0.5)
	equal(lines.size(), 0, "crash, breaker and small bump")
	car.bumped.emit(3.0)
	equal(lines.size(), 1, "pothole")
	_pass(10.0)
	car.bumped.emit(3.0)
	equal(lines.size(), 1, "not at every pothole")


func test_long_jam_once() -> void:
	_begin()
	_pass(100.0)
	equal(lines.size(), 0, "parked on an empty road")
	law.red = true
	_pass(DriverQuips.JAM_S - 2.0)
	equal(lines.size(), 0, "a normal red light")
	_pass(60.0)
	equal(Array(lines).map(_event_of), ["long_jam"], "said once")
	car.speed_mps = 8.0
	_pass(1.0)
	car.speed_mps = 0.0
	_pass(DriverQuips.JAM_S + 1.0)
	equal(lines.size(), 2, "the next jam counts again")


func _body(layer: int, at: Vector3) -> AnimatableBody3D:
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	b.collision_layer = layer
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, 1.4, 3.6)
	shape.shape = box
	shape.position.y = 0.8
	b.add_child(shape)
	add_child(b)
	b.global_position = at
	return b


## Drives a body past the vehicle and lets the physics server see every step.
func _pass_by(side: float, crash: bool) -> void:
	var b := _body(DriverQuips.TRAFFIC_MASK, Vector3(side, 0, -9))
	for i in 24:
		await get_tree().physics_frame
		b.global_position.z += 0.9
		await get_tree().physics_frame
		quips._physics_process(0.1)
		if crash and i == 12: car.collided.emit(0.8)
	b.queue_free()
	_pass(1.0)


func test_near_miss() -> void:
	_begin()
	await _pass_by(3.2, false)
	equal(lines.size(), 0, "enough room")
	await _pass_by(1.75, true)
	equal(lines.size(), 0, "a touch is no near miss")
	_pass(3.0)
	await _pass_by(1.75, false)
	equal(Array(lines).map(_event_of), ["near_miss"], "close and fast")


func test_animal_close_by() -> void:
	_begin()
	_body(DriverQuips.ANIMAL_MASK, Vector3(2.0, 0, -1))
	await ticks(2)
	_pass(0.5)
	equal(lines.size(), 0, "standing beside it")
	car.speed_mps = 7.0
	_pass(0.5)
	equal(Array(lines).map(_event_of), ["crash_animal_near"], "passing it")


func test_text_only_without_a_voice() -> void:
	_begin()
	for locale: String in DriverQuips.LOCALES:
		TranslationServer.set_locale(locale)
		quips.say("memo")
		_pass(7.0)
	equal([lines.size(), spoken.size()], [3, 0], "shown, not spoken")


func test_switched_off() -> void:
	_begin()
	voices = [HINDI]
	TranslationServer.set_locale("hi")
	quips.settings._values.voice_jokes = false
	car.collided.emit(4.0)
	equal([lines.size(), spoken.size()], [0, 0], "off means off")
	quips.settings._values.voice_jokes = true
	quips.settings._values.volume_master = 0.0
	car.collided.emit(4.0)
	equal([lines.size(), spoken.size()], [1, 0], "sound off: text only")
	quips.settings._values.volume_master = 0.5
	_pass(7.0)
	car.collided.emit(4.0)
	equal(spoken.size(), 1, "spoken")
	if spoken.size() == 1: equal([spoken[0][1], spoken[0][2]], [HINDI.id, 50], "voice and volume")
	equal(UiSettings.DEFAULTS.voice_jokes, true, "on by default")


func test_choice_of_voice() -> void:
	var english := {"id": "us", "language": "en_US"}
	var indian := {"id": "in", "language": "en_IN"}
	equal(DriverQuips.plan_speech("Hi", "en", [english, indian]).voice, "in", "Indian English first")
	equal(DriverQuips.plan_speech("Hi", "en", [english]).voice, "us", "or any English")
	equal(DriverQuips.plan_speech("x", "hi", [{"id": "a-network", "language": "hi-IN"}, HINDI]).voice, HINDI.id, "offline first")
	equal(DriverQuips.plan_speech("x", "hi", [{"id": "s", "language": "hin_IND"}]).voice, "s", "three-letter codes")
	equal(DriverQuips.plan_speech("ખાડો", "gu", [HINDI, GUJARATI]), {"text": "ખાડો", "voice": GUJARATI.id}, "Gujarati voice")
	equal(DriverQuips.plan_speech("ખાડો નહોતો, ભાઈ!", "gu", [english, HINDI]), {"text": "खाडो नहोतो, भाई!", "voice": HINDI.id}, "Hindi voice reads Devanagari")
	equal(DriverQuips.plan_speech("ખાડો", "gu", [english]), {}, "no English voice for Gujarati")
	equal(DriverQuips.plan_speech("x", "hi", [GUJARATI, english]), {}, "no other voice for Hindi")


func test_all_gujarati_lines_become_clean_devanagari() -> void:
	DriverQuips.install()
	var before := TranslationServer.get_locale()
	TranslationServer.set_locale("gu")
	for event: String in DriverQuips.LINES:
		for i: int in DriverQuips.LINES[event]:
			for c in DriverQuips.to_devanagari(TranslationServer.translate("QUIP_%s_%d" % [event.to_upper(), i + 1])):
				var u := c.unicode_at(0)
				check(u < 0x0A80 and UiKit.bold_font().has_char(u), "'%s' in line %d of %s" % [c, i + 1, event])
	TranslationServer.set_locale(before)
