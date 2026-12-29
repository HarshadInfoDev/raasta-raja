extends TestCase
## Second stage: modes, stings and loops, the new events, and the player's own packs.
const Game := preload("res://tests/audio/fake_game.gd")
const S := RideManager.State
const FILES := "res://tests/audio/files/"
const ROOT := "user://test_packs/"
var game: Game
var _locale := ""


func _begin(seed := 5, root := "user://test_no_packs/") -> void:
	if _locale == "": _locale = TranslationServer.get_locale()
	TranslationServer.set_locale("en")
	game = Game.new()
	game.pack_root = root
	add_child(game)
	game.open(null, seed)


func _exit_tree() -> void:
	if _locale != "": TranslationServer.set_locale(_locale)


func _force(event: String, who: VoicePerson = null) -> String:
	for i in 60:
		game.voices._again.clear()
		var id := game.voices.happen(event, who)
		if id != "": return id
	return ""


# --- Modes ---

func test_cheeky_lines_only_when_asked_for() -> void:
	var b := VoiceBank.new()
	var csv := "id,event,role,sex,age,mood,weight,en,gu,hi,tone\n"
	for i in 5: csv += "c%d,rain,driver,any,any,happy,1,c,c,c,\nx%d,rain,driver,any,any,happy,1,x,x,x,cheeky\n" % [i, i]
	b.add_lines(csv)
	var rng := RandomNumberGenerator.new()
	var seen := {true: 0, false: 0}
	for i in 200:
		b.now += 100.0
		check(not b.pick("rain", "driver", {}, "en", rng).line.cheeky, "clean mode")
	b.unfiltered = true
	for i in 200:
		b.now += 100.0
		seen[b.pick("rain", "driver", {}, "en", rng).line.cheeky] += 1
	check(seen[true] > 60 and seen[false] > 40, "unfiltered has both: %s" % str(seen))


func test_settings_switch_modes_and_language() -> void:
	_begin()
	var v := game.voices
	equal([v.bank.unfiltered, v.spoken(), v.music.on], [false, "en", true], "as it comes")
	v.settings.put("meme_mode", "unfiltered")
	equal(v.bank.unfiltered, true, "unfiltered at once")
	v.settings.put("voice_language", "gu")
	equal(v.spoken(), "gu", "people speak Gujarati")
	check(_force("rain") != "", "said")
	check(v.near_talk.clip.path.contains("/gu/") and v.near_talk.clip.text.begins_with("Line"), "Gujarati voice, English menu: " + v.near_talk.clip.path)
	DirAccess.remove_absolute(v.settings.path)


func test_meme_audio_off_keeps_the_useful_lines() -> void:
	_begin()
	game.ride(S.DRIVING)
	var v := game.voices
	check(_force("rain") != "", "a joke")
	v.settings._values.meme_audio = false
	v._on_setting("meme_audio")
	check(v.near_talk == null and not v.music.on, "stops at once")
	for event: String in VoiceEvents.TABLE: if not VoiceEvents.is_plain(event): equal(_force(event), "", event)
	check(_force("speeding") != "", "the passenger may still complain")
	equal(v.comic._due, -1.0, "no comic sound")


func test_old_settings_get_the_new_keys() -> void:
	var path := "user://test_old.cfg"
	var old := ConfigFile.new()
	old.set_value("player", "voice_jokes", false)
	old.set_value("player", "meme_mode", "wild")
	old.save(path)
	var s := UiSettings.new()
	s.path = path
	s.load_file()
	equal([s.value("voice_jokes"), s.value("meme_audio"), s.value("meme_mode"), s.value("voice_language")], [false, true, "clean", "auto"], "defaults, and a wrong mode is clean")
	near(s.value("volume_music"), 0.8, 0.001, "music")
	DirAccess.remove_absolute(path)


# --- Music ---

func test_sting_instead_of_the_comic_sound() -> void:
	_begin()
	var v := game.voices
	var played: Array = []
	v.music.played.connect(func(f: String) -> void: played.append(f))
	v.comic.sounds = {"sparkle": Game.tone()}
	v.happen("mission_done")
	check(v.comic._due < 0.0, "one of the two is enough")
	game.pass_time(0.5)
	equal(played.size(), 1, "played")
	check(v.music._sting.playing and v.music._sting.bus == SoundBank.BUS_MUSIC, "on the music bus")
	v._again.clear()
	v.happen("mission_failed")
	game.pass_time(2.0)
	equal(played.size(), 1, "not two in a row")
	for i in 8:
		game.pass_time(20.0)
		v.music.after("mission_done")
	game.pass_time(1.0)
	var stings: Array = played.filter(func(f: String) -> bool: return f in ["dhol.ogg", "brass.ogg"])
	for i in range(1, stings.size()): check(stings[i] != stings[i - 1], "never the same twice in a row")
	check(stings.size() >= 6, "%d stings" % stings.size())


func test_background_music_follows_the_mood_and_steps_back() -> void:
	_begin()
	var v := game.voices
	var played: Array = []
	v.music.played.connect(func(f: String) -> void: played.append(f))
	game.ride(S.DRIVING)
	game.pass_time(10.0)
	equal(played, [], "begins quietly")
	v.music._phase_s = 0.0
	game.pass_time(6.0)
	equal(played, ["kite.ogg"], "a ride")
	near(v.music._loop.volume_db, MemeAudio.LOOP_DB, 0.1, "quiet")
	check(_force("rain") != "", "said")
	game.pass_time(3.0)
	near(v.music._ducker.volume_db, -8.0, 0.1, "8 dB down under speech")
	v.near_talk = null
	game.pass_time(2.0)
	near(v.music._ducker.volume_db, 0.0, 0.1, "and back")
	v.senses._jam = 20.0
	game.pass_time(6.0)
	equal(played, ["kite.ogg", "raga.ogg"], "a jam")
	v.serious = true
	check(not v.music._loop.playing and not v.music._sting.playing, "silent at an accident")
	game.pass_time(5.0)
	equal(played.size(), 2, "stays silent")
	v.serious = false
	v.senses._jam = 0.0
	game.ride(S.OFFLINE)
	game.pass_time(100.0)
	equal(played.size(), 2, "and off duty")


## The real pieces, once they are there.
func test_real_music() -> void:
	if not ResourceLoader.exists(MemeAudio.INDEX):
		print("      WAITING for assets/audio/meme/meme.json")
		return
	var m := MemeAudio.new()
	add_child(m)
	var bytes := 0
	var loops := {}
	for file: String in m.index:
		var row: Dictionary = m.index[file]
		var s := load(MemeAudio.DIR + file) as AudioStream
		check(s != null, "missing " + file)
		if s == null: continue
		bytes += FileAccess.get_file_as_bytes(MemeAudio.DIR + file).size()
		near(s.get_length(), row.s, 0.3, "length of " + file)
		check(row.kind in ["sting", "loop"], "kind of " + file)
		check(s.get_length() < 7.0 if row.kind == "sting" else s.get_length() > 20.0, "%s lasts %.0f s" % [file, s.get_length()])
		for e: String in row.events: check(VoiceEvents.TABLE.has(e), "%s: unknown event %s" % [file, e])
	for mood: String in MemeAudio.MOODS:
		m._asked = ""
		m._start_loop(mood)
		check(m._asked != "", "no loop for the mood " + mood)
		if m._asked == "": continue
		loops[m._asked] = true
		while not m._loaded(): OS.delay_msec(2)
		m._play_loop()
		check(m._loop.playing and bool(m._loop.stream.get("loop")), "loops")
	for e: String in ["mission_done", "mission_failed", "day_record", "police_escape", "stunt_jump"]: check(not m.files_for(e, "sting").is_empty(), "no sting for " + e)
	print("      %d pieces, %.1f MB on disk, loops %s" % [m.index.size(), bytes / 1048576.0, loops.keys()])
	check(bytes < 4 * 1024 * 1024, "small enough to stay in memory")


# --- New events ---

class SlidingCar extends "res://tests/rides/fake_vehicle.gd":
	var linear_velocity := Vector3.ZERO
	var stalled := false


func _heard() -> Array:
	var out: Array = []
	game.voices.senses.happened.connect(func(e: String, _p: VoicePerson) -> void: out.append(e))
	return out


func _run(seconds: float) -> void:
	for i in int(seconds * 60.0): game.voices.senses._physics_process(1.0 / 60.0)


func _with_slider() -> SlidingCar:
	_begin()
	var car := SlidingCar.new()
	game.add_child(car)
	game.voices.senses._vehicle = car
	return car


func test_drift_jump_and_dead_engine() -> void:
	var car := _with_slider()
	await ticks(2)
	var out := _heard()
	car.speed_mps = 9.0
	car.linear_velocity = Vector3(1.0, 0, -9.0)
	_run(2.0)
	equal(out, [], "a normal bend")
	car.linear_velocity = Vector3(4.0, 0, -8.0)
	_run(0.3)
	car.linear_velocity = Vector3(0.0, 0, -9.0)
	_run(0.3)
	equal(out, [], "a short slip")
	car.linear_velocity = Vector3(4.0, 0, -8.0)
	_run(3.0)
	equal(out, ["drift"], "a long slide, told once")
	car.linear_velocity = Vector3(0.0, 0, -9.0)
	car.is_grounded = false
	_run(0.2)
	car.is_grounded = true
	_run(0.2)
	equal(out.size(), 1, "a bump is no jump")
	car.is_grounded = false
	_run(0.6)
	car.is_grounded = true
	_run(0.2)
	equal(out, ["drift", "stunt_jump"], "a real jump, told after landing")
	car.stalled = true
	_run(1.0)
	equal(out, ["drift", "stunt_jump", "engine_dead"], "engine")


func test_turning_round() -> void:
	_begin()
	await ticks(2)
	var out := _heard()
	var car := game.vehicle
	car.speed_mps = 4.0
	for i in 180:
		car.rotation.y += PI * 0.5 / 180.0
		_run(1.0 / 60.0)
	_run(20.0)
	for i in 180:
		car.rotation.y += PI * 0.5 / 180.0
		_run(1.0 / 60.0)
	equal(out, [], "two corners")
	_run(30.0)
	for i in 300:
		car.rotation.y += PI / 300.0
		_run(1.0 / 60.0)
	equal(out, ["uturn_wrong"], "right round")
	_run(30.0)
	game.world.graph.limit = 5.5
	for i in 300:
		car.rotation.y += PI / 300.0
		_run(1.0 / 60.0)
	equal(out.size(), 1, "in a lane too narrow for lanes it is normal")


func test_overtaking_cow_and_police() -> void:
	_begin()
	await ticks(2)
	var field := TrafficField.new()
	var me := game.vehicle
	var a := TrafficField.Agent.new()
	a.v = 5.0
	field.agents = [a]
	var city := CityStub.new()
	city.traffic = field
	game.add_child(city)
	game.voices.senses._world = city
	var out := _heard()
	me.speed_mps = 9.0
	for z in range(-20, 21): _pass(a, Vector3(3.0, 0, z * 0.5))
	equal(out, ["overtake"], "from in front to behind")
	out.clear()
	me.speed_mps = 4.0
	a.v = 8.0
	for z in range(-20, 21): _pass(a, Vector3(3.0, 0, z * -0.5))
	equal(out, ["overtaken"], "the other way round")
	out.clear()
	me.speed_mps = 9.0
	a.v = 0.0
	for z in range(-20, 21): _pass(a, Vector3(3.0, 0, z * 0.5))
	a.v = 5.0
	for z in range(-20, 21): _pass(a, Vector3(3.0, 0, z * 0.5), PI)
	equal(out, [], "nor round one who stands, nor somebody who comes towards us")
	field.agents.clear()
	var cow := TrafficField.Cow.new()
	cow.pos = Vector3(8.0, 0, -10)
	field.cows = [cow]
	game.voices.senses._watch_cows(8.0)
	equal(out, [], "a cow at the side")
	cow.pos = Vector3(0.5, 0, -12)
	for i in 3: game.voices.senses._watch_cows(8.0)
	equal(out, ["cow_ahead"], "a cow in the way, told once")
	field.free()


class CityStub extends Node:
	var traffic: TrafficField
	var graph := Game.FakeLane.new()
	var is_night := false


func _pass(a: TrafficField.Agent, at: Vector3, yaw := 0.0) -> void:
	a.xf = Transform3D(Basis(Vector3.UP, yaw), at)
	game.voices.senses._watch_passing(game.vehicle.speed_mps)


func test_two_calm_minutes_and_a_long_wait() -> void:
	_begin()
	await ticks(2)
	var out := _heard()
	game.ride(S.DRIVING)
	out.clear()
	game.vehicle.speed_mps = 8.0
	_run(VoiceSenses.CALM_S * 0.9)
	game.vehicle.collided.emit(2.0)
	_run(VoiceSenses.CALM_S * 0.9)
	equal(out, ["crash_small"], "begins again after a bump")
	_run(VoiceSenses.CALM_S * 0.15)
	equal(out, ["crash_small", "combo_calm"], "two minutes")
	out.clear()
	game.rides.ride.pickup = {"position": Vector3(300, 0, 0), "kerb": Vector3(300, 0, 0)}
	game.ride(S.TO_PICKUP)
	_run(VoiceSenses.WAIT_S + 1.0)
	equal(out, ["pickup_wait"], "far away after a long time")
	game.voices.silence()
	check(_force("pickup_wait") != "", "somebody says something")
	game.rides.ride.pickup = {"position": Vector3(20, 0, 0), "kerb": Vector3(20, 0, 0)}
	_run(VoiceSenses.WAIT_S + 1.0)
	equal(out.size(), 1, "nearly there")
	game.rides.ride_ended.emit(game.rides.ride, RideManager.End.DECLINED)
	equal(out, ["pickup_wait", "refuse_offer"], "refused")


# --- The player's own packs ---

func _wipe() -> void:
	for d in DirAccess.get_directories_at(ROOT) if DirAccess.dir_exists_absolute(ROOT) else PackedStringArray():
		for f in DirAccess.get_files_at(ROOT + d): DirAccess.remove_absolute(ROOT + d + "/" + f)
		DirAccess.remove_absolute(ROOT + d)


func _put(name: String, bytes: PackedByteArray) -> void:
	DirAccess.make_dir_recursive_absolute((ROOT + name).get_base_dir())
	var f := FileAccess.open(ROOT + name, FileAccess.WRITE)
	f.store_buffer(bytes)


static func _wav(seconds: float, rate := 8000) -> PackedByteArray:
	var n := int(seconds * rate) * 2
	var b := PackedByteArray()
	b.resize(44)
	for t: Array in [[0, "RIFF"], [8, "WAVE"], [12, "fmt "], [36, "data"]]:
		var c := (t[1] as String).to_ascii_buffer()
		for i in 4: b[t[0] + i] = c[i]
	b.encode_u32(4, 36 + n); b.encode_u32(16, 16); b.encode_u16(20, 1); b.encode_u16(22, 1); b.encode_u32(24, rate); b.encode_u32(28, rate * 2)
	b.encode_u16(32, 2); b.encode_u16(34, 16); b.encode_u32(40, n)
	var d := PackedByteArray()
	d.resize(n)
	for i in n / 2: d.encode_s16(i * 2, int(sin(i * 0.5) * 8000.0))
	return b + d


func _packs() -> MemePacks:
	var p := MemePacks.new()
	p.root = ROOT
	add_child(p)
	await p.scanned
	return p


func test_event_from_the_file_name() -> void:
	for t: Array in [["crash_big_1.mp3", "crash_big"], ["Crash Small (2).wav", "crash_small"], ["tip.ogg", "tip"], ["tiptop.ogg", ""], ["horn-spam3.mp3", "horn_spam"], ["my song.mp3", ""], ["police_chase_fast.mp3", "police_chase"]]:
		equal(MemePacks.event_in(t[0]), t[1], t[0])
	equal(MemePacks.name_of("content://com.android.providers/document/primary%3ADownload%2Fcrash_big%201.mp3"), "crash_big 1", "from the Android picker")
	equal(MemePacks.name_of("content://media/external/audio/media/1234"), "1234", "without a name")
	equal(MemePacks.name_of("/a/b/../.."), "__", "cannot leave the folder")
	equal(MemePacks.name_of("/a/b/.mp3"), "sound", "nothing useful")


func test_packs_are_read_and_bad_files_named() -> void:
	_wipe()
	var mp3 := FileAccess.get_file_as_bytes(FILES + "beep.mp3")
	var ogg := FileAccess.get_file_as_bytes(FILES + "beep.ogg")
	_put("one/crash_big_1.mp3", mp3)
	_put("one/tip_a.ogg", ogg)
	_put("one/song.wav", _wav(1.0))
	_put("one/notes.txt", "hello".to_ascii_buffer())
	_put("two/wrong_ending.mp3", ogg)
	_put("two/broken.ogg", ogg.slice(0, ogg.size() / 2))
	_put("two/words.mp3", "This is not a sound at all, only a long line of text to read.........".to_ascii_buffer())
	_put("two/opus.ogg", FileAccess.get_file_as_bytes(FILES + "opus.ogg"))
	_put("two/long.mp3", FileAccess.get_file_as_bytes(FILES + "long.mp3"))
	_put("two/long.wav", _wav(9.0))
	var big := _wav(1.0)
	big.resize(MemePacks.MAX_BYTES + 10)
	_put("two/big.wav", big)
	_put("two/pack.json", "{ this is no json".to_ascii_buffer())
	var p := await _packs()
	equal(p.packs.map(func(q: MemePacks.Pack) -> String: return q.name), ["one", "two"], "packs")
	equal(p.packs[0].clips.map(func(c: MemePacks.Clip) -> Array: return [c.file, c.event]), [["crash_big_1.mp3", "crash_big"], ["song.wav", ""], ["tip_a.ogg", "tip"]], "clips and their events")
	near(p.packs[0].clips[0].seconds, 0.6, 0.1, "length")
	equal(p.packs[1].clips.map(func(c: MemePacks.Clip) -> String: return c.file), ["wrong_ending.mp3"], "goes by what is inside")
	var why := {}
	for q in p.problems: why[q.file] = q.reason
	equal(why, {"big.wav": "big", "broken.ogg": "broken", "long.mp3": "long", "long.wav": "long", "opus.ogg": "broken", "words.mp3": "kind"}, "reasons")
	for k: String in why.values(): check(PackScreen.REASONS.has(k), k + " can be explained")
	_wipe()


## Damaged files must never crash or hang the game.
func test_scrambled_files() -> void:
	var dice := RandomNumberGenerator.new()
	dice.seed = 9
	var good := 0
	for source: PackedByteArray in [FileAccess.get_file_as_bytes(FILES + "beep.ogg"), FileAccess.get_file_as_bytes(FILES + "beep.mp3"), _wav(0.5)]:
		check(source.size() > 1000, "there is something to scramble")
		for i in 60:
			var b := source.duplicate()
			for k in dice.randi_range(1, 30): b[dice.randi_range(0 if i % 2 == 0 else 12, b.size() - 1)] = dice.randi() % 256
			if i % 5 == 0: b.resize(dice.randi_range(10, b.size()))
			var r := MemePacks.sound_from(b)
			if r[0] != null:
				good += 1
				var pb: AudioStreamPlayback = (r[0] as AudioStream).instantiate_playback()
				check(pb != null, "can be played")
			else: check(r[1] != "", "says why")
	print("      %d of 180 scrambled files were still sounds" % good)


func test_import_bind_switch_delete() -> void:
	_wipe()
	var p := await _packs()
	equal(p.packs.size(), 0, "nothing yet")
	var refused: Array = [null]
	var files: PackedStringArray = [ProjectSettings.globalize_path(FILES + "beep.mp3"), ProjectSettings.globalize_path(FILES + "beep.mp3"), ProjectSettings.globalize_path(FILES + "long.mp3"), "/nowhere/x.mp3"]
	await p.import_files(files, func(r: Array[Dictionary]) -> void: refused[0] = r)
	equal(refused[0].map(func(r: Dictionary) -> Array: return [r.file, r.reason]), [["long", "long"], ["x", "unreadable"]], "refused")
	equal(p.packs[0].clips.map(func(c: MemePacks.Clip) -> String: return c.file), ["beep.mp3", "beep_2.mp3"], "copied under two names")
	var c := p.packs[0].clips[1]
	p.bind_clip(c, "drift")
	p.set_replace(p.packs[0], true)
	check(p.has_clip("drift") and p.replaces("drift"), "used at once")
	var again := await _packs()
	equal([again.packs[0].clips[1].event, again.packs[0].replace, again.packs[0].on], ["drift", true, true], "kept")
	again.set_on(again.packs[0], false)
	check(not again.has_clip("drift"), "switched off")
	again.delete_clip(again.packs[0].clips[1])
	check(not FileAccess.file_exists(ROOT + "my_sounds/beep_2.mp3"), "file is gone")
	var last := await _packs()
	equal([last.packs[0].clips.size(), last.packs[0].on], [1, false], "after a restart")
	_wipe()


func test_own_clip_takes_the_place_of_the_joke() -> void:
	_wipe()
	_put("mine/crash_big_1.mp3", FileAccess.get_file_as_bytes(FILES + "beep.mp3"))
	_put("mine/acc_gasp_1.mp3", FileAccess.get_file_as_bytes(FILES + "beep.mp3"))
	_begin(5, ROOT)
	await game.voices.packs.scanned
	var v := game.voices
	game.ride(S.DRIVING)
	var own := 0
	for i in 40:
		v.silence()
		v.bank.now += 200.0
		if _force("crash_big").begins_with("pack:"): own += 1
	check(own > 8 and own < 32, "mixed: %d of 40" % own)
	v.packs.set_replace(v.packs.packs[0], true)
	for i in 10:
		v.silence()
		equal(_force("crash_big"), "pack:mine/crash_big_1.mp3", "only mine")
	var from := Time.get_ticks_msec()
	while v._sound_state(v.near_talk.clip) == VoiceBank.LOADING and Time.get_ticks_msec() - from < 5000: await get_tree().process_frame
	var said := game.hud.captions.size()
	game.pass_time(1.6)
	check(v._speakers.any(func(s: VoiceSpeaker) -> bool: return s.stream is AudioStreamMP3), "the MP3 is played")
	equal(game.hud.captions.size(), said, "without an empty bubble")
	game.pass_time(2.0)
	check(v.near_talk == null, "and ends")
	check(not _force("acc_gasp", VoicePerson.at("pedestrian", Vector3(2, 1, 0), 1)).begins_with("pack:"), "never at an accident")
	v.settings._values.meme_audio = false
	v.silence()
	equal(_force("crash_big"), "", "off with the memes")
	_wipe()


func test_at_most_sixty_and_little_memory() -> void:
	_wipe()
	var wav := _wav(7.5, 16000)
	for i in 64: _put("many/tip_%02d.wav" % i, wav)
	var p := await _packs()
	equal([p.packs[0].clips.size(), p.problems.size(), p.problems[0].reason], [60, 4, "many"], "sixty")
	var rng := RandomNumberGenerator.new()
	var last := ""
	for i in 60:
		var c := p.pick("tip", rng)
		check(c.file != last, "not twice in a row")
		last = c.file
		var path := c.path(ROOT)
		p.request(path)
		while p.state(path) == MemePacks.LOADING: OS.delay_msec(1)
		check(p.stream(path) != null, "loaded")
	check(p.cached_bytes() <= MemePacks.CACHE_BYTES + wav.size() and p.cached_bytes() > 0, "%d bytes in memory" % p.cached_bytes())
	_wipe()


func test_pack_screen() -> void:
	_wipe()
	UiText.ensure_loaded()
	var s := PackScreen.new()
	s.packs.root = ROOT
	add_child(s)
	await s.packs.scanned
	await ticks(1)
	check(s.message.visible and s.message.text != "" and not s.on_button.visible, "says how to begin")
	s.pick_files = func(then: Callable) -> void: then.call(PackedStringArray([ProjectSettings.globalize_path(FILES + "beep.mp3"), ProjectSettings.globalize_path(FILES + "opus.ogg")]))
	s.add_button.pressed.emit()
	var from := Time.get_ticks_msec()
	while s.add_button.disabled and Time.get_ticks_msec() - from < 8000: await get_tree().process_frame
	check(s.message.text.contains("opus"), "names the bad file: " + s.message.text)
	check(s.rows[0].visible and s.rows[0].text.begins_with("beep.mp3"), "lists the good one: " + s.rows[0].text)
	s.rows[0].pressed.emit()
	check(s.selected != null and s._detail.visible and not s.message.visible, "details")
	s.choices[1].pressed.emit()
	equal(s.selected.event, PackScreen.EVENTS.keys()[1], "bound to an event")
	s._event_arrows[1].pressed.emit()
	equal(s.choices[0].text, PackScreen.EVENTS.values()[PackScreen.EVENTS_A_PAGE], "next page of events")
	s.play_button.pressed.emit()
	from = Time.get_ticks_msec()
	while not s._player.playing and Time.get_ticks_msec() - from < 5000: await get_tree().process_frame
	check(s._player.playing, "can be heard")
	s.on_button.pressed.emit()
	s.only_button.pressed.emit()
	equal([s.pack().on, s.pack().replace], [false, true], "switches")
	var other := await _packs()
	s.delete_button.pressed.emit()
	equal(s.clips().size(), 1, "asks first")
	s.delete_button.pressed.emit()
	equal(s.clips().size(), 0, "deleted")
	for event: String in PackScreen.EVENTS: check(VoiceEvents.TABLE.has(event) and not VoiceEvents.is_grave(event), event)
	for lang: String in UiText.LANGUAGES:
		TranslationServer.set_locale(lang)
		s.selected = MemePacks.Clip.new()
		s.packs.packs = [MemePacks.Pack.new()]
		s.selected.pack = ""
		for page in 9:
			s._event_page = page
			s.refresh()
			await get_tree().process_frame
			check(s._detail.get_global_rect().end.y <= s._panel.get_global_rect().end.y - 8.0, "%s: details run over by %d" % [lang, s._detail.get_global_rect().end.y - s._panel.get_global_rect().end.y + 8.0])
			for b in s.choices: check(not b.visible or b.size.x <= 252.0, "%s: '%s' is %d wide" % [lang, b.text, b.size.x])
	TranslationServer.set_locale("en")
	s.shut()
	await other.scanned
	equal(other.clips_left(), 0, "the game hears about it")
	_wipe()


# --- Long run ---

## Twelve minutes with everything: nothing grows after the first two.
func test_soak() -> void:
	_wipe()
	_put("mine/crash_small_1.mp3", FileAccess.get_file_as_bytes(FILES + "beep.mp3"))
	_put("mine/overtake_1.wav", _wav(1.0))
	_begin(3, ROOT)
	await game.voices.packs.scanned
	var v := game.voices
	game.ride(S.DRIVING)
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	var events := VoiceEvents.TABLE.keys().filter(func(e: String) -> bool: return VoiceEvents.TABLE[e].roles.has("driver"))
	var marks: Array = []
	var said: Array = [0]
	v.said.connect(func(_i: String, _r: String) -> void: said[0] += 1)
	game.hud.captions.clear()
	for minute in 12:
		for i in 1200:
			if dice.randf() < 0.05: v.happen(events[dice.randi() % events.size()])
			if dice.randf() < 0.002: game.ride([S.DRIVING, S.PAYMENT, S.RATING, S.TO_PICKUP][dice.randi() % 4])
			v._process(0.05)
			v.comic._process(0.05)
			v.music._process(0.05)
			v.senses._physics_process(0.05)
			if i % 100 == 0: await get_tree().process_frame
		game.hud.captions.clear()
		if minute >= 1: marks.append([Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC)])
	print("      %d lines; objects %d to %d, memory %.2f to %.2f MB" % [said[0], marks[0][0], marks[-1][0], marks[0][1] / 1048576.0, marks[-1][1] / 1048576.0])
	check(said[0] > 40, "talked all the time")
	check(marks[-1][0] - marks[0][0] < 60, "objects grow")
	check(marks[-1][1] - marks[0][1] < 400000, "memory grows by %d bytes" % (marks[-1][1] - marks[0][1]))
	_wipe()
