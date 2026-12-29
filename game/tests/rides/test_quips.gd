extends TestCase
const FakeVehicle := preload("res://tests/rides/fake_vehicle.gd")

class FakeVoice extends QuipVoice:
	var codes: PackedStringArray = []
	var said: Array = []
	var stops: int = 0
	func available() -> bool: return true
	func find_voices() -> void: pass
	func has_voice(code: String) -> bool: return codes.has(code)
	func speak(text: String, code: String, _volume: float) -> void: said.append([text, code])
	func stop() -> void: stops += 1

var car: FakeVehicle
var law: TrafficRules
var quips: DriverQuips
var voice: FakeVoice
var keys: PackedStringArray = []


func _begin(codes: PackedStringArray = ["en", "gu", "hi"]) -> void:
	for n: Node in [quips, law, car]:
		if n != null: n.free()
	keys.clear()
	car = FakeVehicle.new()
	add_child(car)
	law = TrafficRules.new()
	add_child(law)
	voice = FakeVoice.new()
	voice.codes = codes
	quips = DriverQuips.new()
	quips.voice = voice
	add_child(quips)
	quips._rng.seed = 5
	quips.set_physics_process(false)
	quips.said.connect(func(k: String) -> void: keys.append(k))
	quips.bind(car, law)


func _wait(seconds: float) -> void:
	for i in ceili(seconds * 60.0): quips._physics_process(1.0 / 60.0)


func test_no_line_repeats() -> void:
	_begin()
	for e: String in DriverQuips.EVENTS:
		keys.clear()
		var lines: int = DriverQuips.EVENTS[e].lines
		for i in lines * 4:
			_wait(float(DriverQuips.EVENTS[e].again) + 0.1)
			check(quips.event(e), "%s speaks after its pause" % e)
		for i in range(1, keys.size()): check(keys[i] != keys[i - 1], "%s twice in a row" % keys[i])
		var first := {}
		for i in lines: first[keys[i]] = true
		equal(first.size(), lines, "every %s line comes up before any returns" % e)


func test_silence_between_lines() -> void:
	_begin()
	_wait(1.0)
	car.collided.emit(1.0)
	equal(keys.size(), 1, "first line")
	for i in 11:
		_wait(0.5)
		car.collided.emit(9.0)
		law.memo_issued.emit(Memo.make("signal", 5000, 1))
	equal(keys.size(), 1, "silent for 5.5 s, whatever happens")
	_wait(0.6)
	car.collided.emit(9.0)
	equal(keys.size(), 2, "then the next one")
	check(keys[1].begins_with("QUIP_CRASH_BIG"), "a big crash, got " + keys[1])


func test_events_from_the_game() -> void:
	_begin()
	_wait(1.0)
	car.bumped.emit(0.6)
	equal(keys.size(), 0, "a small bump is not worth a word")
	car.bumped.emit(2.0)
	check(keys[-1].begins_with("QUIP_POTHOLE"), "pothole")
	_wait(7.0)
	law.memo_issued.emit(Memo.make("speeding", 3000, 1))
	check(keys[-1].begins_with("QUIP_MEMO"), "memo")
	_wait(7.0)
	var n := keys.size()
	check(not quips.event("pothole"), "potholes keep quiet for longer")
	equal(keys.size(), n, "no line")


func _body(layer: int, at: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = layer
	b.collision_mask = 0
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	(c.shape as BoxShape3D).size = Vector3(2, 2, 2)
	b.add_child(c)
	car.get_parent().add_child(b)
	b.global_position = at
	b.add_to_group("quip_body")


func _clear_bodies() -> void:
	for b in get_tree().get_nodes_in_group("quip_body"): b.free()


func test_near_miss_jam_and_animal() -> void:
	_begin()
	_wait(1.0)
	_body(DriverQuips.TRAFFIC_MASK, Vector3(0, 1, -4.5))
	await ticks(3)
	car.speed_mps = 9.0
	_wait(0.2)
	while car.speed_mps > 0.0:
		car.speed_mps = maxf(0.0, car.speed_mps - 7.0 / 60.0)
		_wait(1.0 / 60.0)
	_wait(0.3)
	check(keys.size() == 1 and keys[0].begins_with("QUIP_NEAR_MISS"), "near miss, got %s" % keys)
	_wait(28.0)
	equal(keys.size(), 1, "half a minute behind somebody is not a jam yet")
	_wait(4.0)
	check(keys.size() == 2 and keys[1].begins_with("QUIP_LONG_JAM"), "long jam, got %s" % keys)
	_clear_bodies()
	await ticks(3)
	_wait(90.0)
	equal(keys.size(), 2, "standing on an empty road is not a jam")
	_body(DriverQuips.ANIMAL_MASK, Vector3(2, 1, -4))
	await ticks(3)
	car.speed_mps = 6.0
	_wait(0.5)
	check(keys.size() == 3 and keys[2].begins_with("QUIP_CRASH_ANIMAL_NEAR"), "animal, got %s" % keys)
	_clear_bodies()


func test_language_and_fallback() -> void:
	var before := TranslationServer.get_locale()
	_begin()
	TranslationServer.set_locale("gu")
	_wait(1.0)
	quips.event("memo")
	equal(voice.said.size(), 0, "the comic sound goes first")
	check(quips._comic.playing, "comic sound")
	_wait(2.0)
	equal(voice.said.size(), 1, "then the voice")
	equal(voice.said[0][1], "gu", "Gujarati voice for Gujarati")
	_begin(["hi", "en"])
	var line := quips.spoken("QUIP_MEMO_1")
	equal(line[1], "hi", "Hindi voice stands in")
	check(line[0].contains("मेमो ठीक, फोटो"), "with Gujarati words in Devanagari, got %s" % line[0])
	_begin(["en"])
	equal(quips.spoken("QUIP_MEMO_1"), [], "an English voice must not read Gujarati")
	_wait(1.0)
	check(quips.event("memo"), "the bubble still comes")
	_wait(3.0)
	equal(voice.said.size(), 0, "text only")
	TranslationServer.set_locale(before)


func test_pause_stops_everything() -> void:
	_begin()
	_wait(1.0)
	quips.event("memo")
	quips.notification(NOTIFICATION_APPLICATION_PAUSED)
	check(voice.stops > 0 and not quips._comic.playing, "silent at once")
	_wait(3.0)
	equal(voice.said.size(), 0, "and it does not start later")


func test_no_voice_on_this_machine() -> void:
	var v := QuipVoice.new()
	v.find_voices()
	v.find_voices()
	v.speak("x", "gu", 1.0)
	v.stop()
	check(not v.has_voice("gu") or v.available(), "nothing breaks")


func test_lines_are_short_and_in_the_right_script() -> void:
	_begin()
	var before := TranslationServer.get_locale()
	var dev := load("res://audio/quips.gu_Deva.translation") as Translation
	var total := 0
	for e: String in DriverQuips.EVENTS:
		for i in int(DriverQuips.EVENTS[e].lines):
			total += 1
			var key := "QUIP_%s_%d" % [e.to_upper(), i + 1]
			var texts: Array[String] = [String(dev.get_message(key))]
			for l in RideDialogue.LOCALES:
				TranslationServer.set_locale(l)
				texts.append(RideDialogue.text(key))
			for t in texts:
				check(t != key and t != "" and t.split(" ", false).size() < 9, "%s: '%s'" % [key, t])
			for c in texts[0] + texts[3]: check(c.unicode_at(0) < 0x0A80 or c.unicode_at(0) > 0x0AFF, "Devanagari only in " + key)
			for c in texts[2]: check(c.unicode_at(0) < 0x0900 or c.unicode_at(0) > 0x097F, "Gujarati only in " + key)
			check(not RideDialogue.text("QUIP_%s_%d" % [e.to_upper(), int(DriverQuips.EVENTS[e].lines) + 1]).contains(" "), "line count of " + e)
	check(total >= 45, "lines: %d" % total)
	TranslationServer.set_locale(before)
