class_name DriverQuips
extends Node
## The driver's jokes: something happens, a short comic sound plays, then the phone's voice says a line.
## Lines are in quips.csv as QUIP_<EVENT>_<n>. The column gu_Deva is Gujarati in
## Devanagari, for Hindi voices; Godot would file "gu_dev" as plain Gujarati.

signal said(text_key: String)

const GAP_S: float = 6.0          ## between any two lines
const BIG_CRASH_MPS: float = 4.0
const POTHOLE_MPS: float = 1.2
const JAM_S: float = 30.0
const ANIMAL_M: float = 3.5
const MISS_M: float = 3.0
const TRAFFIC_MASK: int = 1 << 3
const ANIMAL_MASK: int = 1 << 4
const COMIC_DB: float = -8.0
## For each event: number of lines, seconds before the same event may speak again, comic sound.
const EVENTS: Dictionary = {
	"crash_small": {"lines": 10, "again": 6.0, "sound": "comic_spring"},
	"crash_big": {"lines": 8, "again": 6.0, "sound": "comic_wahwah"},
	"crash_animal_near": {"lines": 5, "again": 40.0, "sound": "comic_dhol"},
	"memo": {"lines": 8, "again": 6.0, "sound": "comic_wahwah"},
	"near_miss": {"lines": 5, "again": 25.0, "sound": "comic_dhol"},
	"long_jam": {"lines": 5, "again": 75.0, "sound": "comic_wahwah"},
	"pothole": {"lines": 5, "again": 30.0, "sound": "comic_spring"},
}

static var _table_ready: bool = false

## Replaced in tests.
var voice: QuipVoice = QuipVoice.new()

var _vehicle: Node3D
var _rules: TrafficRules
var _rng := RandomNumberGenerator.new()
var _gu_dev: Translation
var _comic: AudioStreamPlayer
var _sounds: Dictionary = {}
var _clock: float = 0.0
var _last_line: float = -1000.0
var _last_event: Dictionary = {}
var _bags: Dictionary = {}
var _last_key: Dictionary = {}
var _pending: String = ""         ## key waiting for the comic sound to end
var _pending_in: float = 0.0
var _last_speed: float = 0.0
var _hard_for: float = 0.0
var _miss_watch: float = 0.0
var _look_in: float = 0.0
var _blocked: bool = false
var _jam: float = 0.0


func _ready() -> void:
	_rng.randomize()


## Call after this node is in the tree. rules may be null.
func bind(vehicle: Node3D, rules: TrafficRules) -> void:
	_unbind()
	_vehicle = vehicle
	_rules = rules
	_vehicle.connect(&"collided", _on_collided)
	_vehicle.connect(&"bumped", _on_bumped)
	if _rules != null: _rules.memo_issued.connect(_on_memo)
	if not _table_ready:
		_table_ready = true
		RideDialogue.add_table("res://audio/quips")
	_gu_dev = load("res://audio/quips.gu_Deva.translation") as Translation
	if _gu_dev == null: push_error("DriverQuips: quips.csv has no gu_Deva column")
	if _comic == null:
		_comic = AudioStreamPlayer.new()
		_comic.bus = SoundBank.bus(SoundBank.BUS_VEHICLE)
		_comic.volume_db = COMIC_DB
		add_child(_comic)
		for e: String in EVENTS:
			_sounds[EVENTS[e].sound] = SoundBank.stream(EVENTS[e].sound)
	voice.find_voices()


func _unbind() -> void:
	if is_instance_valid(_vehicle):
		_vehicle.disconnect(&"collided", _on_collided)
		_vehicle.disconnect(&"bumped", _on_bumped)
	if is_instance_valid(_rules): _rules.memo_issued.disconnect(_on_memo)


## Says a line for the event if it is not too soon. False when it stays silent.
func event(what: String) -> bool:
	if not EVENTS.has(what):
		push_error("DriverQuips: unknown event '%s'" % what)
		return false
	if _clock - _last_line < GAP_S: return false
	if _clock - float(_last_event.get(what, -1000.0)) < float(EVENTS[what].again): return false
	_last_line = _clock
	_last_event[what] = _clock
	var key: String = _pick(what)
	said.emit(key)
	if voice_on():
		var sound: AudioStreamWAV = _sounds[EVENTS[what].sound]
		_comic.stream = sound
		_comic.play()
		_pending = key
		_pending_in = sound.get_length()
	return true


## The switch for spoken jokes. The bubble with the text stays either way.
static func voice_on() -> bool:
	return not UiSettings.DEFAULTS.has("voice_jokes") or bool(UiSettings.shared().value("voice_jokes"))


## Draws from a shuffled bag, so every line comes up before any returns, and never twice running.
func _pick(what: String) -> String:
	var bag: Array = _bags.get(what, [])
	if bag.is_empty():
		for i in int(EVENTS[what].lines): bag.append("QUIP_%s_%d" % [what.to_upper(), i + 1])
		for i in range(bag.size() - 1, 0, -1):
			var j: int = _rng.randi_range(0, i)
			var swap: String = bag[i]
			bag[i] = bag[j]
			bag[j] = swap
		if bag[-1] == _last_key.get(what, ""): bag.push_front(bag.pop_back())
		_bags[what] = bag
	var key: String = bag.pop_back()
	_last_key[what] = key
	return key


## [text, voice language], or an empty Array when this phone cannot say it.
func spoken(key: String) -> Array:
	var language: String = TranslationServer.get_locale().left(2)
	if voice.has_voice(language): return [String(TranslationServer.translate(StringName(key))), language]
	if language == "gu" and voice.has_voice("hi"): return [String(_gu_dev.get_message(StringName(key))), "hi"]
	return []


func hush() -> void:
	_pending = ""
	if _comic != null: _comic.stop()
	voice.stop()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_PAUSED, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_EXIT_TREE: hush()


func _physics_process(dt: float) -> void:
	_clock += dt
	if _pending != "":
		_pending_in -= dt
		if _pending_in <= 0.0: _speak_pending()
	if is_instance_valid(_vehicle): _watch(dt)


func _speak_pending() -> void:
	voice.find_voices()
	var line: Array = spoken(_pending)
	_pending = ""
	if not line.is_empty(): voice.speak(line[0], line[1], float(UiSettings.shared().value("volume_master")))


func _on_collided(strength: float) -> void:
	_miss_watch = 0.0
	_hard_for = 0.0
	event("crash_big" if strength >= BIG_CRASH_MPS else "crash_small")


func _on_bumped(strength: float) -> void:
	if strength >= POTHOLE_MPS: event("pothole")


func _on_memo(_memo: Memo) -> void:
	event("memo")


func _watch(dt: float) -> void:
	var speed: float = _vehicle.get(&"speed_mps")
	# A near miss: hard braking that ends close behind somebody, without touching.
	_hard_for = _hard_for + dt if (_last_speed - speed) / dt > 5.0 and speed > 0.0 else 0.0
	_last_speed = speed
	if _hard_for > 0.35: _miss_watch = 1.0
	_miss_watch -= dt
	if absf(speed) > 2.0: _jam = 0.0
	elif _blocked: _jam += dt
	if _jam > JAM_S:
		_jam = 0.0
		event("long_jam")
	_look_in -= dt
	if _look_in > 0.0: return
	_look_in = 0.2
	if _miss_watch > 0.0 and speed < 3.0 and _somebody_ahead(MISS_M):
		_miss_watch = 0.0
		event("near_miss")
	if speed > 3.0 and _animal_near(): event("crash_animal_near")
	_blocked = absf(speed) < 2.0 and _somebody_ahead(8.0)


## Traffic within so many metres of the front bumper.
func _somebody_ahead(metres: float) -> bool:
	var ahead: Vector3 = -_vehicle.global_basis.z
	var from: Vector3 = _vehicle.global_position + Vector3.UP * 0.7
	var nose: float = _vehicle.get(&"spec").get(&"hull_front_m")
	var q := PhysicsRayQueryParameters3D.create(from, from + ahead * (nose + metres), TRAFFIC_MASK)
	return not _vehicle.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _animal_near() -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	ball.radius = ANIMAL_M
	q.shape = ball
	q.transform.origin = _vehicle.global_position - _vehicle.global_basis.z * 2.0
	q.collision_mask = ANIMAL_MASK
	return not _vehicle.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()
