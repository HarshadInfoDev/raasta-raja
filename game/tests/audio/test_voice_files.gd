extends TestCase
## The recorded lines themselves, the settings that go with them, and the cost in the real game.
const MAX_BYTES := 19 * 1024 * 1024      ## contract, second stage
const MAX_INDEX := 300 * 1024
const MAX_CLIP := 40 * 1024
## Second stage: their lines are written at the same time as this code.
const NEW: PackedStringArray = ["drift", "overtake", "overtaken", "police_near", "police_chase", "police_escape", "mission_done", "mission_failed", "goal_step", "combo_calm",
	"stunt_jump", "cow_ahead", "uturn_wrong", "pickup_wait", "engine_dead", "refuse_offer", "day_record"]


func _ready_to_check(what: String) -> bool:
	if FileAccess.file_exists(what) or ResourceLoader.exists(what): return true
	print("      SKIP  %s is not there yet" % what)
	return false


func test_every_event_has_lines() -> void:
	if not _ready_to_check(VoiceBank.LINES): return
	var f := FileAccess.open(VoiceBank.LINES, FileAccess.READ)
	var head := f.get_csv_line()
	check(head == VoiceBank.COLUMNS or head == VoiceBank.COLUMNS.slice(0, -1), "columns %s" % head)
	var ids := {}
	var texts := {}
	var bank := VoiceBank.shared()
	while not f.eof_reached():
		var r := f.get_csv_line()
		if r.size() < 2: continue
		equal(r.size(), head.size(), "cells of " + r[0])
		if r.size() != head.size(): continue
		if r.size() > 10: check(r[10] in ["", "cheeky"], "tone of " + r[0])
		check(not ids.has(r[0]), "%s twice" % r[0])
		ids[r[0]] = true
		check(VoiceEvents.TABLE.has(r[1]), "unknown event of " + r[0])
		check((VoiceEvents.TABLE.get(r[1], {}) as Dictionary).get("roles", {}).has(r[2]), "%s can never be heard: no %s in %s" % [r[0], r[2], r[1]])
		check(r[3] in ["m", "f", "any"] and r[4] in ["young", "adult", "elder", "any"], "sex and age of " + r[0])
		check(r[5] in ["happy", "laugh", "surprise", "angry", "frustrated", "calm", "scared", "sarcastic"], "mood of " + r[0])
		for i in [7, 8, 9]:
			check(r[i].strip_edges() != "", "%s has no text in column %d" % [r[0], i])
			check(not texts.has(r[1] + r[2] + r[i]), "%s repeats a line" % r[0])
			texts[r[1] + r[2] + r[i]] = true
			for c: String in r[i]:
				var u := c.unicode_at(0)
				check(UiKit.bold_font().has_char(u), "no glyph for '%s' in %s" % [c, r[0]])
				if i == 7: check(u < 0x0900, "English of " + r[0])
				if i == 8: check(u < 0x0900 or u >= 0x0A80, "Gujarati of " + r[0])
				if i == 9: check(u < 0x0A80 or u > 0x0AFF, "Hindi of " + r[0])
		equal((bank.lines[r[0]] as VoiceBank.Line).text, {"en": r[7], "gu": r[8], "hi": r[9]}, "read right: " + r[0])
	equal(bank.lines.size(), ids.size(), "all of them are known")
	var waiting: PackedStringArray = []
	for event: String in VoiceEvents.TABLE:
		var many := 0
		for role: String in VoiceEvents.TABLE[event].roles: many += bank.pool(event, role).filter(func(l: VoiceBank.Line) -> bool: return not l.cheeky).size()
		if many == 0 and NEW.has(event):
			waiting.append(event)
			continue
		check(many >= 3, "%d clean lines for %s" % [many, event])
	if not waiting.is_empty(): print("      WAITING for lines about ", ", ".join(waiting))


func test_every_body_has_a_voice() -> void:
	if not _ready_to_check(VoiceBank.VOICES): return
	var bank := VoiceBank.shared()
	for lang in VoiceBank.LANGUAGES:
		for body in HumanBody.ids():
			var role := "driver" if body == HumanBody.DRIVER_ID else "passenger"
			var v := bank.voice_for(body, role, lang, 1)
			check(v != "" and (bank.voices[v].bodies as Array).has(body), "%s in %s has the voice '%s'" % [body, lang, v])
			if v != "": equal(bank.voices[v].sex, HumanBody.facts(body).sex, "sex of " + body)
		for role in ["traffic", "shopkeeper"]: check(bank.voice_for("", role, lang, 1) != "", "a %s in %s" % [role, lang])


func test_every_recording_is_there_and_small() -> void:
	if not _ready_to_check(VoiceBank.CLIPS): return
	check(FileAccess.get_file_as_bytes(VoiceBank.CLIPS).size() <= MAX_INDEX, "clips.json is too big")
	var bank := VoiceBank.shared()
	var all := 0
	var many := 0
	for l: VoiceBank.Line in bank.lines.values():
		for lang: String in l.clips:
			for v: String in l.clips[lang]:
				var c := bank.clip_of(l, v, lang)
				many += 1
				check(bank.voices.has(v), "unknown voice in " + c.path)
				check(FileAccess.file_exists(c.path), "missing " + c.path)
				var bytes := FileAccess.get_file_as_bytes(c.path).size()
				all += bytes
				check(bytes > 500 and bytes <= MAX_CLIP, "%s has %d bytes" % [c.path, bytes])
				check(c.seconds > 0.2 and c.seconds < 9.0, "%s lasts %.1f s" % [c.path, c.seconds])
				near(c.mouth.length() / HumanAvatar.LIP_HZ, c.seconds, 0.25, "lips of " + c.path)
				check(c.mouth.is_valid_int() or c.mouth.lstrip("0123456789") == "", "digits of " + c.path)
	print("      %d recordings, %.1f MB" % [many, all / 1048576.0])
	check(all <= MAX_BYTES, "%.1f MB of voices" % (all / 1048576.0))


func test_a_real_recording_plays_from_the_background() -> void:
	if not _ready_to_check(VoiceBank.CLIPS): return
	var bank := VoiceBank.new()
	bank.load_files()
	var rng := RandomNumberGenerator.new()
	for lang in VoiceBank.LANGUAGES:
		var c := bank.pick("crash_small", "driver", bank.voice_for(HumanBody.DRIVER_ID, "driver", lang, 0), lang, rng)
		check(c != null and c.path != "", "recorded in " + lang)
		if c == null or c.path == "": continue
		bank.request(c)
		var from := Time.get_ticks_msec()
		while Time.get_ticks_msec() - from < 8000:
			if bank.state(c) != VoiceBank.LOADING: break
			await get_tree().process_frame
		equal(bank.state(c), VoiceBank.READY, "loaded " + c.path)
		if bank.stream(c) != null: near(bank.stream(c).get_length(), c.seconds, 0.15, "length of " + c.path)


## Without the index too: one real file through the background loader and into a speaker.
func test_an_ogg_loads_and_plays() -> void:
	var dir := VoiceBank.SOUNDS + "gu/"
	var files: PackedStringArray = ResourceLoader.list_directory(dir) if DirAccess.dir_exists_absolute(dir) else PackedStringArray()
	if files.is_empty():
		print("      SKIP  no recordings yet")
		return
	var bank := VoiceBank.new()
	var c := VoiceBank.Clip.new()
	c.path = dir + files[0]
	bank.request(c)
	var from := Time.get_ticks_msec()
	while Time.get_ticks_msec() - from < 8000:      # real time: this machine may be busy
		if bank.state(c) != VoiceBank.LOADING: break
		await get_tree().process_frame
	equal(bank.state(c), VoiceBank.READY, "loaded " + c.path)
	var s := VoiceSpeaker.new()
	SoundBank.bus(SoundBank.BUS_VOICE)
	add_child(s)
	if bank.stream(c) != null: s.say(bank.stream(c), VoicePerson.at("traffic", Vector3(2, 1, 0), 1), 0.0, 1.0, 3000.0)
	await ticks(5)
	check(s.playing and not s.is_free(), "plays")
	s.rest()
	check(s.is_free(), "and can be used again")


func test_memory_stays_small() -> void:
	var bank := VoiceBank.new()
	bank.loader = func(_p: String) -> AudioStream: return AudioStreamWAV.new()
	for i in 50:
		var c := VoiceBank.Clip.new()
		c.path = "x%d" % i
		bank.request(c)
	equal(bank.cached(), VoiceBank.CACHE, "only the last few are kept")


func test_comic_sounds_found_by_name() -> void:
	var c := ComicSounds.new()
	c.sounds = {"sad_trombone": AudioStreamWAV.new(), "spring_1": AudioStreamWAV.new(), "spring_2": AudioStreamWAV.new()}
	add_child(c)
	equal(c.choose(["wah", "trombone"]), "sad_trombone", "second word")
	check(c.choose(["spring"]).begins_with("spring_"), "one of two")
	equal(c.choose(["nothing"]), "", "no sound is no error")
	for event: String in ComicSounds.TABLE: check(VoiceEvents.TABLE.has(event), "unknown event " + event)


func test_every_event_finds_its_comic_sound() -> void:
	var c := ComicSounds.new()
	add_child(c)
	if c.sounds.is_empty():
		print("      SKIP  assets/audio/comic_* is not there yet")
		return
	for event: String in ComicSounds.TABLE: check(c.choose(ComicSounds.TABLE[event][3]) != "", "%s finds none of %s in %s" % [event, ComicSounds.TABLE[event][3], c.sounds.keys()])
	for s: String in c.sounds: check(c.sounds[s].get_length() < 4.0, "%s is long" % s)


func test_volumes_are_kept_and_old_files_load() -> void:
	var path := "user://test_volumes.cfg"
	var old := ConfigFile.new()
	old.set_value("player", "volume_city", 0.4)
	old.set_value("player", "language", "hi")
	old.save(path)
	var a := UiSettings.new()
	a.path = path
	a.load_file()
	equal([a.value("volume_city"), a.value("volume_voice"), a.value("volume_comic")], [0.4, 1.0, 1.0], "an old file")
	a.put("volume_voice", 0.5)
	a.put("volume_comic", 0.0)
	var b := UiSettings.new()
	b.path = path
	b.load_file()
	equal([b.value("volume_voice"), b.value("volume_comic"), b.value("volume_city")], [0.5, 0.0, 0.4], "read back")
	for key: String in UiSettings.VOLUME_BUS: b.apply_volume(key)
	near(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Voice")), -6.02, 0.05, "voice bus")
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Comic")), "comic bus")
	DirAccess.remove_absolute(path)
	var v := SettingsView.new()
	v.settings = b
	add_child(v)
	for key: String in UiSettings.VOLUME_BUS: check(v.controls.get(key) is HSlider, "slider for " + key)
	b.path = "user://test_volumes2.cfg"
	b._values = UiSettings.DEFAULTS.duplicate()
	for key: String in UiSettings.VOLUME_BUS: b.apply_volume(key)


## The whole game with traffic and people: what sets the voices off, that they stay in order, and what they cost.
func test_in_the_real_game() -> void:
	for f in ["user://raasta_raja_save.json", "user://raasta_raja_save.json.bak"]:
		if FileAccess.file_exists(f): DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	var main: Node = (load("res://core/main.tscn") as PackedScene).instantiate()
	main.session_seed = 11
	main.city = "sabarpur"
	add_child(main)
	await ticks(2)
	await main.start("auto")
	var v: VoiceDirector = main.voices
	v.settings = UiSettings.new()
	var real := ResourceLoader.exists(VoiceBank.CLIPS)
	if not real: v.bank = preload("res://tests/audio/fake_game.gd").made_up_bank()
	var told := {}
	var roles := {}
	var who := {}
	v.senses.happened.connect(func(e: String, _p: VoicePerson) -> void: told[e] = int(told.get(e, 0)) + 1)
	v.said.connect(func(id: String, role: String) -> void:
		roles[role] = int(roles.get(role, 0)) + 1
		if role == "driver": who[v.near_talk.clip.voice] = true)
	var pilot := Autopilot.new()
	add_child(pilot)
	pilot.begin(main)
	v.set_process(false)
	v.senses.set_physics_process(false)
	main.rides.go_online()
	const S := RideManager.State
	var spent := 0
	var frames := 0
	var starts: Array[int] = []
	for t in 60 * 150:
		await get_tree().physics_frame
		match main.rides.state:
			S.OFFERED: if t % 30 == 0: main.rides.accept()
			S.TO_PICKUP: if pilot.goal != main.rides.ride.pickup["position"]: pilot.set_goal(main.rides.ride.pickup["position"])
			S.DRIVING: if pilot.goal != main.rides.ride.drop["position"]: pilot.set_goal(main.rides.ride.drop["position"])
			S.OTP: if t % 60 == 0: main.rides.submit_otp(main.rides.ride.otp)
			S.PAYMENT: if t % 60 == 0: main.rides.collect_payment()
			S.RATING: if t % 60 == 0: main.rides.finish_rating(5)
			_: pilot.goal = Vector3.INF
		main.vehicle.input.horn = t % 400 < 20
		var lines: int = v._speakers.reduce(func(n: int, s: VoiceSpeaker) -> int: return n + int(s.person != null), 0)
		var from := Time.get_ticks_usec()
		v.senses._physics_process(1.0 / 60.0)
		v._process(1.0 / 60.0)
		var took := Time.get_ticks_usec() - from
		spent += took
		frames += 1
		if v._speakers.reduce(func(n: int, s: VoiceSpeaker) -> int: return n + int(s.person != null), 0) > lines: starts.append(took)
	starts.sort()
	var mean := spent / float(frames) / 1000.0
	print("      told %s" % str(told))
	print("      said by %s, script %.3f ms a frame, starting a clip %s us" % [str(roles), mean, str(starts)])
	check(told.has("offer_accept") and told.has("ride_start") and told.has("traffic_honked"), "the ride and the horn are noticed")
	check(told.has("ped_horn"), "people hear the horn")
	check(mean < 0.15, "%.3f ms of script a frame" % mean)
	if not real: print("      NOTE  no recordings yet, tones were used")
	check(roles.size() >= 3, "several kinds of people talk: %s" % str(roles))
	check(who.size() <= 1, "the driver has one voice: %s" % str(who.keys()))
	check(starts.size() >= 5, "only %d clips were played" % starts.size())
	if not starts.is_empty(): check(starts[starts.size() / 2] < 2000, "starting a clip takes %d us" % starts[starts.size() / 2])
	main.queue_free()
	await ticks(3)
