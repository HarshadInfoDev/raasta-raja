class_name ComicSounds
extends AudioStreamPlayer
## Short comic effects a moment after something silly: a spring at the pothole, a sad slide after the memo.
## Uses whatever assets/audio/comic_* there is, found by the words in the file names.

const GAP_S := 6.0                 ## never more often than this
const DB := -7.0
## Event -> [chance, delay in seconds, after the line instead of the event, words wanted in the file name, best first]
const TABLE: Dictionary = {
	"crash_small": [0.8, 0.12, false, ["boing", "wobble"]],
	"crash_big": [1.0, 0.15, true, ["rimshot", "sad", "wobble"]],
	"pothole": [0.45, 0.10, false, ["boing", "wobble"]],
	"breaker": [0.25, 0.10, false, ["wobble", "boing"]],
	"near_miss": [0.6, 0.05, false, ["whistle_down", "crowd_ooh"]],
	"memo_signal": [0.9, 0.15, true, ["sad", "crowd_aww"]],
	"memo_speeding": [0.9, 0.15, true, ["sad", "crowd_aww"]],
	"memo_wrong_side": [0.9, 0.15, true, ["sad", "crowd_aww"]],
	"otp_wrong": [0.4, 0.35, false, ["buzz"]],
	"wrong_turn": [0.5, 0.20, false, ["scratch"]],
	"harsh_brake": [0.3, 0.25, false, ["wobble", "scratch"]],
	"horn_spam": [0.5, 0.30, true, ["crowd_ooh", "rimshot"]],
	"long_jam": [0.6, 0.40, true, ["tiptoe", "crowd_aww"]],
	"ride_chat": [0.15, 0.10, true, ["rimshot"]],
	"offer_accept": [0.35, 0.05, false, ["whistle_up"]],
	"drift": [0.5, 0.10, false, ["whistle_down", "scratch"]],
	"overtake": [0.3, 0.05, false, ["whistle_up"]],
	"overtaken": [0.3, 0.10, false, ["whistle_down"]],
	"police_near": [0.4, 0.10, false, ["tiptoe"]],
	"mission_done": [0.7, 0.10, false, ["sparkle", "dhol"]],
	"mission_failed": [0.7, 0.15, true, ["crowd_aww", "sad"]],
	"goal_step": [1.0, 0.05, false, ["sparkle"]],
	"stunt_jump": [0.9, 0.05, false, ["whistle_down", "boing"]],
	"cow_ahead": [0.4, 0.10, false, ["tiptoe", "wobble"]],
	"uturn_wrong": [0.5, 0.20, false, ["scratch"]],
	"refuse_offer": [0.4, 0.05, false, ["whistle_down"]],
	"tip": [0.7, 0.10, false, ["cash", "sparkle"]],
	"high_rating": [0.7, 0.10, false, ["shehnai", "dhol"]],
	"low_rating": [0.8, 0.15, true, ["crowd_aww", "sad"]],
	"cancel": [0.5, 0.20, true, ["sad", "crowd_aww"]],
}

signal played(sound: String)

var rng := RandomNumberGenerator.new()
var sounds: Dictionary = {}        ## name without "comic_" -> AudioStream
var _wait := 0.0                   ## until the next one may come
var _due := -1.0
var _next := ""


func _ready() -> void:
	bus = SoundBank.bus(SoundBank.BUS_COMIC)
	volume_db = DB
	if sounds.is_empty(): _find()


func _find() -> void:
	for f in ResourceLoader.list_directory(SoundBank.DIR):
		if not f.begins_with("comic_") or not f.get_extension() in ["wav", "ogg"]: continue
		var s := load(SoundBank.DIR + f) as AudioStream
		if s == null: push_error("ComicSounds: cannot load " + f)
		else: sounds[f.get_basename().trim_prefix("comic_")] = s


func after(event: String) -> void: _plan(event, false)


## The line about this event has just ended.
func after_line(event: String) -> void: _plan(event, true)


func hush() -> void:
	_due = -1.0
	stop()


func _plan(event: String, line_ended: bool) -> void:
	if not TABLE.has(event) or _due >= 0.0 or _wait > 0.0: return
	var row: Array = TABLE[event]
	if row[2] != line_ended or rng.randf() > float(row[0]): return
	_next = choose(row[3])
	if _next != "": _due = row[1]


## The first word that fits decides; among several files for it chance does.
func choose(words: Array) -> String:
	for w: String in words:
		var fit: Array[String] = []
		for s: String in sounds: if s.contains(w): fit.append(s)
		if not fit.is_empty(): return fit[rng.randi() % fit.size()]
	return ""


func _process(dt: float) -> void:
	_wait -= dt
	if _due < 0.0: return
	_due -= dt
	if _due > 0.0: return
	_due = -1.0
	_wait = GAP_S
	stream = sounds[_next]
	play()
	played.emit(_next)
