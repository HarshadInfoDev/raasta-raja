extends TestCase
## Who talks when: picking without repeats, priorities, quiet moments, lips, subtitles, settings.
const Game := preload("res://tests/audio/fake_game.gd")
const S := RideManager.State
var game: Game
var talks: Array = []              ## [line id, role] in the order they were said
var _locale := ""


func _begin(seed := 5) -> void:
	if _locale == "": _locale = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	game = Game.new()
	add_child(game)
	game.open(null, seed)
	game.voices.said.connect(func(id: String, role: String) -> void: talks.append([id, role]))


func _exit_tree() -> void:
	if _locale != "": TranslationServer.set_locale(_locale)


func _event_of(id: String) -> String: return id.left(id.rfind("_", id.rfind("_") - 1))


## Says it for sure, whatever the dice think.
func _force(event: String, who: VoicePerson = null) -> String:
	for i in 60:
		game.voices._again.clear()
		var id := game.voices.happen(event, who)
		if id != "": return id
	return ""


func test_lines_come_back_late() -> void:
	var b := Game.made_up_bank()
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var heard: Array[String] = []
	var when := {}
	for i in 400:
		b.now += 14.0
		var c := b.pick("crash_small", "driver", "driver", "gu", rng)
		check(c != null, "14 s apart there is always a fresh line")
		if c == null: return
		if when.has(c.line.id): check(b.now - when[c.line.id] >= VoiceBank.REST_S, "%s again after %.0f s" % [c.line.id, b.now - when[c.line.id]])
		check(not heard.slice(-4).has(c.line.id), "%s among the last four" % c.line.id)
		heard.append(c.line.id)
		when[c.line.id] = b.now
	equal(when.size(), 8, "all lines get a turn")
	b = Game.made_up_bank()
	for i in 8: check(b.pick("memo_signal", "driver", "driver", "en", rng) != null, "line %d in a row" % i)
	check(b.pick("memo_signal", "driver", "driver", "en", rng) == null, "quiet rather than the same again at once")


func test_memory_survives_the_title_screen() -> void:
	check(VoiceBank.has_files() == FileAccess.file_exists("res://audio/voice/lines.csv"), "has_files")
	if VoiceBank.has_files(): check(VoiceBank.shared() == VoiceBank.shared(), "one bank for the session")


func test_csv_cells() -> void:
	var b := VoiceBank.new()
	b.add_lines("id,event,role,sex,age,mood,weight,en,gu,hi\r\nx,rain,driver,any,any,happy,2,\"Wet, \"\"very\"\" wet\",ભીનું,गीला\r\n")
	equal((b.lines["x"] as VoiceBank.Line).text, {"en": "Wet, \"very\" wet", "gu": "ભીનું", "hi": "गीला"}, "quotes and commas")
	equal((b.lines["x"] as VoiceBank.Line).weight, 2.0, "weight")


func test_one_voice_for_life() -> void:
	var b := Game.made_up_bank()
	b.voices["man2"] = {"role": ["pedestrian"], "sex": "m", "age": "adult", "bodies": ["m2_office"]}
	b.voices["silent"] = {"role": ["pedestrian"], "sex": "m", "age": "adult", "bodies": ["m2_office"]}
	b._spoken_in["en"]["man2"] = true
	var seen := {}
	for salt in 40:
		var v := b.voice_for("m2_office", "pedestrian", "en", salt)
		equal(b.voice_for("m2_office", "pedestrian", "en", salt), v, "asked twice")
		seen[v] = true
	var names := seen.keys()
	names.sort()
	equal(names, ["man", "man2"], "both men are used, nobody without recordings")
	equal(b.voice_for("w1_saree", "passenger", "hi", 3), "woman", "body decides")
	equal(b.voice_for("m1_driver", "driver", "gu", 99), "driver", "the driver keeps one voice")
	equal(b.voice_for("", "shopkeeper", "en", 1), "man", "unseen people by role")


func test_crash_interrupts_and_chat_waits() -> void:
	_begin()
	game.ride(S.DRIVING)
	check(_force("ride_chat") != "", "chat")
	game.pass_time(0.6)
	var v := game.voices
	check(v.near_talk != null and v.near_talk.began and v.near_talk.speaker != null, "talking")
	var speaker := v.near_talk.speaker
	equal(_force("ride_slow"), "", "chat does not interrupt chat")
	check(_force("crash_big") != "", "a crash does")
	check(speaker._fading >= 0.0, "the other one breaks off softly")
	equal(_force("memo_signal"), "", "a memo does not interrupt a crash")
	check(v._waiting != null, "but it waits")
	game.pass_time(9.0)
	check(talks.map(func(t: Array) -> String: return _event_of(t[0]).left(4)).has("memo"), "and gets its turn: %s" % str(talks))
	equal(_force("ride_chat"), "", "no small talk right after")


func test_code_and_bill_are_read_in_peace() -> void:
	_begin()
	game.ride(S.WAITING)
	check(_force("ride_chat") != "", "chatting")
	game.pass_time(0.5)
	for state: int in [S.OTP, S.PAYMENT]:
		game.ride(state)
		talks.clear()
		check(game.voices.near_talk == null or VoiceEvents.IN_PAYMENT.has(game.voices.near_talk.event), "silence when it begins")
		for event: String in VoiceEvents.TABLE:
			if (VoiceEvents.IN_OTP if state == S.OTP else VoiceEvents.IN_PAYMENT).has(event): continue
			equal(_force(event), "", event)
			equal(_force(event, VoicePerson.at("shopkeeper", Vector3(12, 1, 0), 1)), "", event + " from a stranger")
	game.pass_time(6.0)
	check(talks.all(func(t: Array) -> bool: return str(t[0]).begins_with("pay_")), "only about the money: %s" % str(talks))


## Ten minutes of everything at once.
func test_ten_wild_minutes() -> void:
	_begin(11)
	var v := game.voices
	var dice := RandomNumberGenerator.new()
	dice.seed = 77
	var events := VoiceEvents.TABLE.keys()
	var strangers: Array[VoicePerson] = [VoicePerson.at("pedestrian", Vector3(3, 1.5, 0), 1), VoicePerson.at("pedestrian", Vector3(14, 1.5, 0), 2),
		VoicePerson.at("traffic", Vector3(0, 1.2, -14), 3), VoicePerson.at("traffic", Vector3(2, 1.2, 1), 4), VoicePerson.at("shopkeeper", Vector3(-15, 1.6, 0), 5)]
	var when := {}
	var comics: Array[float] = []
	v.comic.sounds = {"boing": Game.tone(), "sad": Game.tone(), "wobble": Game.tone(), "rimshot": Game.tone()}
	v.comic.played.connect(func(_s: String) -> void: comics.append(v._clock))
	v.said.connect(func(id: String, _r: String) -> void:
		check(not when.has(id) or v._clock - when[id] >= VoiceBank.REST_S, "%s again after %.0f s" % [id, v._clock - float(when.get(id, 0.0))])
		when[id] = v._clock
		check(not v._state() in [S.OTP, S.PAYMENT] or VoiceEvents.IN_OTP.has(_event_of(id)) or VoiceEvents.IN_PAYMENT.has(_event_of(id)) or id.begins_with("otp_wrong") or id.begins_with("pay_"), "%s over a code or a bill" % id))
	var talking := 0.0
	var total := 0.0
	var state_in := 0.0
	while total < 600.0:
		state_in -= 0.05
		if state_in <= 0.0:
			state_in = dice.randf_range(4.0, 40.0)
			game.ride([S.DRIVING, S.DRIVING, S.DRIVING, S.WAITING, S.OTP, S.BOARDING, S.ARRIVED, S.PAYMENT, S.RATING][dice.randi() % 9])
		if dice.randf() < 0.10:
			var event: String = events[dice.randi() % events.size()]
			var roles: Dictionary = VoiceEvents.TABLE[event].roles
			var who: VoicePerson = null
			for p in strangers: if roles.size() == 1 and roles.has(p.role) and dice.randf() < 0.6: who = p
			if who != null or roles.has("driver"): v.happen(event, who)
		v._process(0.05)
		v.comic._process(0.05)
		total += 0.05
		var near := 0
		for s in v._speakers: if s.person != null and s._fading < 0.0 and v._is_near(s.person): near += 1
		check(near <= 1, "%d near voices at %.1f s" % [near, total])
		check(v.far_talks.size() <= VoiceDirector.FAR_AT_ONCE, "too many far voices")
		if v.near_talk != null and v.near_talk.began: talking += 0.05
	for i in range(1, comics.size()): check(comics[i] - comics[i - 1] >= ComicSounds.GAP_S - 0.01, "comic sounds %.1f s apart" % (comics[i] - comics[i - 1]))
	print("      %d lines, somebody near talks %.0f%% of the time, %d comic sounds" % [talks.size(), talking / 6.0, comics.size()])
	check(talks.size() > 40, "it is never dull: %d lines" % talks.size())
	check(talking < 600.0 * 0.45, "nor tiring: %.0f s of talk" % talking)
	check(comics.size() > 5, "%d comic sounds" % comics.size())


func test_answer() -> void:
	_begin()
	game.ride(S.DRIVING)
	var answered := 0
	for i in 12:
		talks.clear()
		game.voices._quiet_until = 0.0
		game.voices._chat_from = 0.0
		if _force("ride_chat") == "": continue
		game.pass_time(3.6)
		if talks.size() == 2:
			answered += 1
			check(talks[0][1] != talks[1][1], "somebody else answers")
			equal(_event_of(talks[0][0]).left(9), _event_of(talks[1][0]).left(9), "about the same thing")
		game.pass_time(120.0)
	check(answered >= 4, "%d answers" % answered)


func test_missing_recording_is_text_only() -> void:
	_begin()
	game.voices.bank._streams.clear()
	for l: VoiceBank.Line in game.voices.bank.lines.values(): l.clips.clear()
	check(_force("crash_small") != "", "still said")
	game.pass_time(1.5)
	equal(game.hud.captions.size(), 1, "subtitle")
	check(game.voices.near_talk.speaker == null and not game.driver.is_speaking(), "no sound, no lips")
	game.pass_time(6.0)
	check(game.voices.near_talk == null, "and it ends")


func test_subtitles_follow_the_language() -> void:
	_begin()
	game.ride(S.DRIVING)
	TranslationServer.set_locale("gu")
	check(_force("speeding") != "", "said")
	game.pass_time(1.0)
	var c: Array = game.hud.captions[-1]
	check(c[2].begins_with("ગુજ"), "Gujarati: " + c[2])
	if c[0] == "passenger": equal(c[1], "Asha", "name of the passenger")


func test_switched_off_and_paused() -> void:
	_begin()
	check(_force("crash_small") != "", "on")
	game.pass_time(1.2)
	game.voices.settings._values.voice_jokes = false
	game.voices._on_setting("voice_jokes")
	check(game.voices.near_talk == null, "stops at once")
	equal(_force("crash_big"), "", "off means off")
	check(game.voices.can_process(), "runs")
	get_tree().paused = true
	check(not game.voices.can_process() and not game.voices._speakers[0].can_process() and not game.voices.comic.can_process(), "silent while paused")
	get_tree().paused = false


func test_no_jokes_while_somebody_is_hurt() -> void:
	_begin()
	game.ride(S.DRIVING)
	check(_force("crash_big") != "", "joking")
	game.voices.serious = true
	check(game.voices.near_talk == null, "stops at once")
	for event: String in VoiceEvents.TABLE:
		if event.begins_with("acc_") or event.begins_with("police_") or event.begins_with("medic_"): continue
		equal(_force(event), "", event)
	equal(game.voices.comic._due, -1.0, "no comic sound is planned")
	game.voices.serious = false
	check(_force("memo_signal") != "", "life goes on")


func test_speaker_in_space() -> void:
	_begin()
	var v := game.voices
	var where := VoicePerson.at("pedestrian", Vector3(12, 1.5, 0), 1)
	check(_force("ped_greet", where) != "", "somebody across the street")
	equal([v.near_talk, v.far_talks.size()], [null, 1], "counts as far")
	game.pass_time(1.0)
	var s := v.far_talks[0].speaker
	check(s != null and s.bus == SoundBank.BUS_VOICE and s.playing, "playing on its own bus")
	near(s.global_position.x, 12.0, 0.01, "stands at the head")
	where.point = Vector3(15, 1.5, 0)
	s._process(0.01)
	near(s.global_position.x, 15.0, 0.01, "goes along")
	equal([s.max_distance, s.unit_size], [28.0, 3.0], "falloff")
	check(s.attenuation_filter_db < -12.0, "dull from afar")
	var loud := s.volume_db
	v.silence()
	for q in v._speakers: q.rest()
	game.camera.mode = ChaseCamera.FIRST_PERSON
	v._far_from = 0.0
	check(_force("ped_greet", VoicePerson.at("pedestrian", Vector3(12, 1.5, 0), 1)) != "", "from inside")
	game.pass_time(1.0)
	check(v.far_talks[0].speaker.volume_db < loud - 1.0, "softer from inside")
	equal(_force("shop_call", VoicePerson.at("shopkeeper", Vector3(40, 1.5, 0), 1)), "", "nobody hears 40 m")


func test_others_step_back() -> void:
	_begin()
	var city := AudioServer.get_bus_index("City")
	var before := AudioServer.get_bus_volume_db(city)
	check(_force("crash_big") != "", "said")
	game.pass_time(2.0)
	near(game.voices._duckers[0].volume_db, -4.0, 0.1, "city 4 dB down")
	near(AudioServer.get_bus_volume_db(city), before, 0.001, "the player's own slider is left alone")
	game.pass_time(6.0)
	near(game.voices._duckers[0].volume_db, 0.0, 0.01, "and back")
	var many := AudioServer.get_bus_effect_count(city)
	game.voices._ducker("City")
	equal(AudioServer.get_bus_effect_count(city), many, "one effect, however often a game starts")


func test_close_up_figure_that_changes_hands_falls_silent() -> void:
	_begin()
	var k := CrowdField.Walker.new()
	var twin := HumanAvatar.new()
	add_child(twin)
	twin.setup(4, "pedestrian")
	k.twin = twin
	k.pos = Vector3(2, 0, 3)
	check(_force("ped_greet", VoicePerson.of_walker(k)) != "", "greets")
	game.pass_time(0.8)
	check(twin.is_speaking() and twin.ik().gaze == game.vehicle, "talks and looks at the player")
	k.twin = null
	game.pass_time(0.1)
	check(not twin.is_speaking() and twin.ik().gaze == null, "the next person does not go on with it")
	check(game.voices.near_talk != null and game.voices.near_talk.speaker.person != null, "but the voice does")


# --- Lips ---

func _open_mouth(a: HumanAvatar) -> float: return a._faces[0].get_blend_shape_value(a._mouth_i)


func test_lips() -> void:
	_begin()
	await ticks(3)
	var a := game.driver
	check(not a._faces.is_empty() and a._mouth_i >= 0, "a face that can speak")
	near(_open_mouth(a), 0.0, 0.001, "shut")
	var clip := a.clip
	a.speak("99999000009999900000")
	var wide := 0.0
	var narrow := 1.0
	for i in 66:
		await get_tree().process_frame
		if i > 8 and i < 15: wide = maxf(wide, _open_mouth(a))
		if i > 22 and i < 29: narrow = minf(narrow, _open_mouth(a))
	check(wide > 0.3 and wide <= HumanAvatar.LIP_OPEN + 0.001, "opens to %.2f" % wide)
	check(narrow < 0.06, "shuts between two words: %.2f" % narrow)
	check(a.is_speaking() == false, "over after one second")
	await ticks(20)
	near(_open_mouth(a), 0.0, 0.001, "shut again")
	equal(a.clip, clip, "the driver goes on with what they were doing")


func test_gesture_only_when_standing() -> void:
	_begin()
	var a := HumanAvatar.new()
	add_child(a)
	a.setup(4, "pedestrian")
	a.speak("55555", "laugh")
	equal(a.current_anim, "talk", "talks with the hands")
	await ticks(40)
	equal(a.current_anim, "idle", "and stops")
	a.play("walk")
	a.speak("55555")
	equal(a.current_anim, "walk", "walking on")
	a.speak("5555555555555555555555555555")
	await ticks(10)
	a.hush()
	await ticks(20)
	near(_open_mouth(a), 0.0, 0.001, "a broken-off line shuts the mouth")
	var seat := Node3D.new()
	add_child(seat)
	a.play("sit_auto")
	a.sit_at(seat)
	a.speak("55555")
	equal(a.current_anim, "sit_auto", "seated people only move the mouth")


# --- What sets them off ---

func _heard_by_senses() -> Array:
	var out: Array = []
	game.voices.senses.happened.connect(func(e: String, _p: VoicePerson) -> void: out.append(e))
	return out


func _feel(seconds: float, speed_from: float, speed_to: float) -> void:
	var n := int(seconds * 60.0)
	for i in n:
		game.vehicle.speed_mps = lerpf(speed_from, speed_to, (i + 1.0) / n)
		game.voices.senses._physics_process(1.0 / 60.0)


func test_driving_events() -> void:
	_begin()
	await ticks(2)
	var out := _heard_by_senses()
	var car := game.vehicle
	_feel(5.0, 0.0, 10.0)
	_feel(4.0, 10.0, 0.0)
	equal(out, [], "a gentle drive")
	car.collided.emit(0.8)
	equal(out, [], "a scrape is no crash")
	car.collided.emit(2.0)
	car.bumped.emit(3.0)
	car.collided.emit(6.0)
	equal(out, ["crash_small", "crash_big"], "sizes, and no pothole in the crash")
	out.clear()
	_feel(3.0, 10.0, 10.0)
	_feel(1.4, 10.0, 0.0)
	equal(out, ["harsh_brake"], "7 m/s2")
	out.clear()
	game.traffic_rules.breaker = true
	car.bumped.emit(3.0)
	game.traffic_rules.breaker = false
	car.bumped.emit(0.5)
	car.bumped.emit(3.0)
	equal(out, ["breaker", "pothole"], "road")
	out.clear()
	_feel(4.0, 0.0, 10.0)
	for i in 60:
		car.rotation.y += 0.7 / 60.0
		_feel(1.0 / 60.0, 10.0, 10.0)
	equal(out, ["harsh_turn"], "7 m/s2 sideways")
	out.clear()
	_feel(6.0, 10.0, 14.0)
	equal(out, [], "a little fast")
	_feel(5.0, 14.0, 20.0)
	_feel(3.0, 20.0, 20.0)
	equal(out, ["speeding"], "much too fast, said once")
	out.clear()
	for kind in Memo.KINDS: game.traffic_rules.memo_issued.emit(Memo.make(kind, 1, 5000, 0))
	game.hud.rerouted.emit()
	equal(out, ["memo_signal", "memo_wrong_side", "memo_speeding", "wrong_turn"], "memos and route")


func test_waiting_events() -> void:
	_begin()
	await ticks(2)
	var out := _heard_by_senses()
	_feel(60.0, 0.0, 0.0)
	equal(out, [], "parked on an empty road")
	game.traffic_rules.red = true
	_feel(VoiceSenses.RED_S - 1.0, 0.0, 0.0)
	equal(out, [], "a short red light")
	_feel(VoiceSenses.JAM_S + 30.0, 0.0, 0.0)
	equal(out, ["red_light_wait", "long_jam"], "each said once")
	game.traffic_rules.red = false
	_feel(3.0, 0.0, 8.0)
	_feel(3.0, 8.0, 0.0)
	game.traffic_rules.red = true
	_feel(VoiceSenses.JAM_S + 2.0, 0.0, 0.0)
	equal(out, ["red_light_wait", "long_jam", "red_light_wait", "long_jam"], "the next jam counts again")
	out.clear()
	game.rain = 0.8
	game.world.is_night = true
	_feel(5.0, 0.0, 0.0)
	equal(out, ["rain", "night"], "sky")


func test_horn() -> void:
	_begin()
	await ticks(2)
	var out := _heard_by_senses()
	for i in 4:
		game.vehicle.input.horn = true
		_feel(0.2, 0.0, 0.0)
		game.vehicle.input.horn = false
		_feel(0.5, 0.0, 0.0)
	equal(out, [], "four times is normal here")
	game.vehicle.input.horn = true
	_feel(0.2, 0.0, 0.0)
	equal(out, ["horn_spam"], "the fifth")
	game.vehicle.input.horn = false
	_feel(10.0, 0.0, 0.0)
	game.vehicle.input.horn = true
	_feel(6.0, 0.0, 0.0)
	equal(out, ["horn_spam", "horn_spam"], "one endless one")


func test_a_whole_ride_in_words() -> void:
	_begin()
	var out := _heard_by_senses()
	game.ride(S.OFFERED)
	game.ride(S.TO_PICKUP)
	game.ride(S.WAITING)
	game.ride(S.OTP)
	game.rides.otp_checked.emit(false)
	game.rides.otp_checked.emit(true)
	game.ride(S.BOARDING)
	game.ride(S.DRIVING)
	game.rides.passenger_said.emit("DLG_CHAT_CALM_1", {})
	game.ride(S.ARRIVED)
	game.ride(S.PAYMENT, false)
	game.rides.ride.driver_rating = 5.0
	game.ride(S.RATING)
	equal(out, ["offer_accept", "otp_wrong", "otp_ok", "greet_passenger", "ride_start", "ride_chat", "arrive", "pay_upi", "high_rating"], "in order")
	out.clear()
	game.ride(S.PAYMENT, true)
	game.rides.ride.fare.tip_paise = 1000
	game.ride(S.RATING)
	game.rides.ride.fare.tip_paise = 0
	game.rides.ride.driver_rating = 2.0
	game.ride(S.PAYMENT, true)
	game.ride(S.RATING)
	game.rides.ride_ended.emit(game.rides.ride, RideManager.End.PASSENGER_CANCELLED)
	game.rides.ride_ended.emit(game.rides.ride, RideManager.End.COMPLETED)
	equal(out, ["pay_cash", "tip", "pay_cash", "low_rating", "cancel"], "other endings")


func _body(at: Vector3) -> AnimatableBody3D:
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	b.collision_layer = VoiceSenses.TRAFFIC_MASK
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, 1.4, 3.6)
	shape.shape = box
	shape.position.y = 0.8
	b.add_child(shape)
	game.add_child(b)
	b.global_position = at
	return b


## Drives a body past the vehicle and lets the physics server see every step.
func _pass_by(side: float, crash: bool) -> void:
	var b := _body(Vector3(side, 0, -9))
	for i in 24:
		await get_tree().physics_frame
		b.global_position.z += 0.9
		await get_tree().physics_frame
		game.voices.senses._physics_process(0.1)
		if crash and i == 12: game.vehicle.collided.emit(0.8)
	b.queue_free()
	await ticks(2)
	for i in 12: game.voices.senses._physics_process(0.1)


func test_near_miss() -> void:
	_begin()
	var out := _heard_by_senses()
	await _pass_by(3.2, false)
	equal(out, [], "enough room")
	await _pass_by(1.75, true)
	equal(out, [], "a touch is no near miss")
	for i in 30: game.voices.senses._physics_process(0.1)
	await _pass_by(1.75, false)
	equal(out, ["near_miss"], "close and fast")
