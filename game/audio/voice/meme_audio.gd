class_name MemeAudio
extends Node
## Meme music: short stings for the big moments and quiet loops behind the ride. What there is stands in
## assets/audio/meme/meme.json. Everything steps back by 8 dB while somebody talks and is silent while it is serious.

const DIR := "res://assets/audio/meme/"
const INDEX := DIR + "meme.json"
const STING_GAP_S := 11.0
const STING_DB := -5.0
const LOOP_DB := -13.0
const DUCK_DB := -8.0
const FADE_IN := 0.5                 ## of full loudness a second
const FADE_OUT := 1.2
## The background plays for a while and then rests, so that it stays pleasant.
const PLAY_S: Array = [55.0, 90.0]
const REST_S: Array = [70.0, 140.0]
## Event -> [chance, delay, after the line instead of the event]. Others: DEFAULT.
const HOW: Dictionary = {
	"mission_done": [1.0, 0.1, false], "mission_failed": [1.0, 0.1, false], "day_record": [1.0, 0.1, false],
	"police_chase": [0.0, 0.0, false],      # the chase has its loop
	"police_escape": [1.0, 0.3, false], "stunt_jump": [0.7, 0.05, false], "drift": [0.4, 0.1, false],
	"crash_big": [0.5, 0.2, true], "high_rating": [0.5, 0.1, false], "low_rating": [0.5, 0.2, true],
	"tip": [0.4, 0.1, false], "combo_calm": [0.6, 0.1, true], "overtake": [0.25, 0.1, false]}
const DEFAULT: Array = [0.35, 0.15, true]
## Loop moods, and the events in meme.json that mark a loop as one for that mood.
const MOODS: Dictionary = {"chase": ["police_chase"], "jam": ["long_jam", "traffic_jam", "red_light_wait"], "ride": []}

signal played(file: String)

var rng := RandomNumberGenerator.new()
var on := true:
	set(v):
		on = v
		if not v: hush()
var serious := false:
	set(v):
		serious = v
		if v: hush()
var talking := false
var mood := ""                       ## "", "ride", "jam" or "chase", told by VoiceDirector
var index: Dictionary = {}           ## as meme.json; tests put their own here before the node enters the tree
var loader: Callable                 ## tests: func(path) -> AudioStream
var _sting := AudioStreamPlayer.new()
var _loop := AudioStreamPlayer.new()
var _loop_file := ""
var _loop_mood := ""
var _level := 0.0
var _phase_s := 25.0                 ## of playing or resting; starts with a rest
var _resting := true
var _wait := 0.0
var _due := -1.0
var _next := ""
var _last: Dictionary = {}           ## event or mood -> file heard last
var _streams: Dictionary = {}
var _asked := ""                     ## a loop that is being loaded
var _duck := 0.0
var _ducker: AudioEffectAmplify


func _ready() -> void:
	SoundBank.bus(SoundBank.BUS_MUSIC)
	_ducker = SoundBank.ducker(SoundBank.BUS_MUSIC)
	for p: AudioStreamPlayer in [_sting, _loop]:
		p.bus = SoundBank.BUS_MUSIC
		add_child(p)
	_sting.volume_db = STING_DB
	if index.is_empty() and ResourceLoader.exists(INDEX):
		var j := load(INDEX) as JSON
		if j == null or not j.data is Dictionary: push_error("MemeAudio: cannot read meme.json")
		else: index = j.data
	for file: String in index:       # stings must come at once and are small; loops are loaded when wanted
		if index[file].kind == "sting": _streams[file] = _load(file)


func _exit_tree() -> void:
	if _ducker != null: _ducker.volume_db = 0.0
	if _asked != "": ResourceLoader.load_threaded_get(DIR + _asked)


func _load(file: String) -> AudioStream:
	var s: AudioStream = loader.call(DIR + file) if loader.is_valid() else load(DIR + file) as AudioStream
	if s == null: push_error("MemeAudio: missing music " + file)
	return s


## Files of a kind for an event.
func files_for(event: String, kind: String) -> Array[String]:
	var fit: Array[String] = []
	for f: String in index: if index[f].kind == kind and (index[f].events as Array).has(event): fit.append(f)
	return fit


func after(event: String) -> bool: return _plan(event, false)
func after_line(event: String) -> bool: return _plan(event, true)


## True when a sting will come, so that the small comic sound can stay away.
func _plan(event: String, line_ended: bool) -> bool:
	if not on or serious or _due >= 0.0 or _wait > 0.0: return false
	var how: Array = HOW.get(event, DEFAULT)
	if how[2] != line_ended or rng.randf() >= float(how[0]): return false
	_next = _other(files_for(event, "sting"), event)
	if _next == "": return false
	_due = how[1]
	return true


func _other(fit: Array[String], key: String) -> String:
	if fit.size() > 1: fit.erase(_last.get(key, ""))
	if fit.is_empty(): return ""
	_last[key] = fit[rng.randi() % fit.size()]
	return _last[key]


func hush() -> void:
	_due = -1.0
	_sting.stop()
	_loop.stop()
	_loop_file = ""
	_level = 0.0


func _process(dt: float) -> void:
	_wait -= dt
	var goal := DUCK_DB if talking else 0.0
	if _duck != goal:
		_duck = move_toward(_duck, goal, (50.0 if goal < _duck else 9.0) * dt)
		_ducker.volume_db = _duck
	if not on or serious: return
	if _due >= 0.0:
		_due -= dt
		if _due <= 0.0:
			_due = -1.0
			_wait = STING_GAP_S
			if _streams.get(_next) != null:
				_sting.stream = _streams[_next]
				_sting.play()
				played.emit(_next)
	_background(dt)


func _background(dt: float) -> void:
	_phase_s -= dt
	if _phase_s <= 0.0:
		_resting = not _resting
		_phase_s = VoiceEvents.between(rng, REST_S if _resting else PLAY_S)
	var want := mood if mood == "chase" or not _resting else ""
	if want != _loop_mood and _asked == "" and (_loop_file == "" or _level <= 0.0):
		_loop.stop()
		_loop_file = ""
		_loop_mood = want
		if want != "": _start_loop(want)
	if _asked != "" and _loaded(): _play_loop()
	if _loop_file == "": return
	var level := move_toward(_level, 1.0 if want == _loop_mood and not _sting.playing else 0.0, (FADE_IN if want == _loop_mood else FADE_OUT) * dt)
	if level == _level: return
	_level = level
	_loop.volume_db = LOOP_DB + SoundBank.to_db(_level)


func _start_loop(for_mood: String) -> void:
	var fit: Array[String] = []
	for f: String in index:
		if index[f].kind != "loop": continue
		var its := "ride"
		for m: String in MOODS:
			for e: String in MOODS[m]: if (index[f].events as Array).has(e): its = m; break
		if its == for_mood: fit.append(f)
	_asked = _other(fit, for_mood)
	if _asked == "" or loader.is_valid(): return
	if ResourceLoader.load_threaded_request(DIR + _asked) != OK:
		push_error("MemeAudio: missing music " + _asked)
		_asked = ""


func _loaded() -> bool:
	return loader.is_valid() or ResourceLoader.load_threaded_get_status(DIR + _asked) != ResourceLoader.THREAD_LOAD_IN_PROGRESS


func _play_loop() -> void:
	var file := _asked
	_asked = ""
	var s: AudioStream = loader.call(DIR + file) if loader.is_valid() else ResourceLoader.load_threaded_get(DIR + file) as AudioStream
	if s == null:
		push_error("MemeAudio: missing music " + file)
		return
	if "loop" in s: s.set("loop", true)
	_loop_file = file
	_level = 0.0
	_loop.stream = s
	_loop.volume_db = SoundBank.SILENT_DB
	_loop.play()
	played.emit(file)
