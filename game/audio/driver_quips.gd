class_name DriverQuips
extends Node
## The driver's own short jokes. Picks a line for what just happened, shows it through `said` and
## speaks it with the phone's voice. Without a fitting voice the line is only shown.
## Every line is our own and lives in quips.csv.

signal said(text_key: String)

## Event -> number of lines in quips.csv.
const LINES: Dictionary = {"crash_small": 8, "crash_big": 8, "memo": 8, "crash_animal_near": 5,
	"near_miss": 5, "long_jam": 5, "pothole": 5}
const LOCALES: PackedStringArray = ["en", "gu", "hi"]
const GAP_S: float = 6.0             ## between any two lines
## Things that happen all the time are not commented on every time.
const EVENT_GAP_S: Dictionary = {"pothole": 25.0, "near_miss": 40.0, "crash_animal_near": 40.0}
const CRASH_MIN_MPS: float = 1.2     ## anything softer is a scrape
const CRASH_BIG_MPS: float = 5.0
const POTHOLE_MIN_MPS: float = 1.6
const LOOK_EVERY_S: float = 0.1
const MISS_SIDE_M: float = 0.5       ## free space on each side that still counts as close
const MISS_MPS: float = 6.0          ## how fast the two pass each other
const MISS_WAIT_S: float = 0.8       ## a near miss is only one if no crash follows
const ANIMAL_SIDE_M: float = 1.6
const ANIMAL_MPS: float = 4.0
const JAM_S: float = 40.0
const JAM_OVER_MPS: float = 4.0
const TRAFFIC_MASK: int = 1 << 3
const ANIMAL_MASK: int = 1 << 4

static var _installed: bool = false

var rng := RandomNumberGenerator.new()
var settings: UiSettings
## The phone's voice. Tests put their own functions here.
var list_voices: Callable = _phone_voices             ## func() -> Array of {name, id, language}
var speak: Callable = _phone_speak                    ## func(text, voice_id, volume 0..100)

var _vehicle: Node3D
var _rules: TrafficRules
var _quiet_s: float = 0.0            ## until the next line may come
var _event_quiet: Dictionary = {}
var _bags: Dictionary = {}           ## event -> line numbers not used yet
var _last_key: String = ""
var _look_in: float = 0.0
var _near: Dictionary = {}           ## traffic body id -> its place relative to the vehicle, last look
var _miss_in: float = 0.0            ## counts down to a near miss comment
var _since_hit_s: float = 100.0
var _jam_s: float = 0.0
var _jam_told: bool = false
var _spoke: bool = false
var _box := BoxShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()


static func install() -> void:
	if _installed: return
	_installed = true
	for locale: String in LOCALES:
		var t := load("res://audio/quips.%s.translation" % locale) as Translation
		if t == null: push_error("DriverQuips: quips.csv is not imported for %s" % locale)
		else: TranslationServer.add_translation(t)


func bind(vehicle: Node3D, rules: TrafficRules) -> void:
	if _vehicle != null:
		push_error("DriverQuips: bind() was called twice")
		return
	install()
	if settings == null: settings = UiSettings.shared()
	_vehicle = vehicle
	_rules = rules
	vehicle.connect(&"collided", _on_collided)
	vehicle.connect(&"bumped", _on_bumped)
	rules.memo_issued.connect(func(_m: Memo) -> void: say("memo"))
	list_voices.call()  # Android starts its voice engine on the first question and answers later


func _physics_process(dt: float) -> void:
	if _vehicle == null: return
	_quiet_s -= dt
	_since_hit_s += dt
	for e: String in _event_quiet: _event_quiet[e] -= dt
	if _miss_in > 0.0:
		_miss_in -= dt
		if _miss_in <= 0.0: say("near_miss")
	_look_in -= dt
	if _look_in <= 0.0:
		_look_in = LOOK_EVERY_S
		_look_around(LOOK_EVERY_S)


## Says a line for the event if it is time for one. Returns the text key, or "" when it stays quiet.
func say(event: String) -> String:
	if not LINES.has(event):
		push_error("DriverQuips: unknown event " + event)
		return ""
	if not settings.value("voice_jokes"): return ""
	if _quiet_s > 0.0 or float(_event_quiet.get(event, 0.0)) > 0.0: return ""
	_quiet_s = GAP_S
	_event_quiet[event] = EVENT_GAP_S.get(event, 0.0)
	var key: String = _pick(event)
	_last_key = key
	said.emit(key)
	_speak_line(String(TranslationServer.translate(key)))
	return key


## Every line of an event is used once before any comes back, and never the same one twice in a row.
func _pick(event: String) -> String:
	var bag: Array = _bags.get(event, [])
	if bag.is_empty():
		for i: int in LINES[event]: bag.append(i + 1)
	var prefix: String = "QUIP_%s_" % event.to_upper()
	var at: int = rng.randi_range(0, bag.size() - 1)
	if prefix + str(bag[at]) == _last_key: at = (at + 1) % bag.size()
	var line: int = bag.pop_at(at)
	_bags[event] = bag
	return prefix + str(line)


# --- What happened ---

func _on_collided(strength: float) -> void:
	_miss_in = 0.0
	_since_hit_s = 0.0
	if strength >= CRASH_BIG_MPS: say("crash_big")
	elif strength >= CRASH_MIN_MPS: say("crash_small")


func _on_bumped(strength: float) -> void:
	if strength < POTHOLE_MIN_MPS or _since_hit_s < 1.0 or _rules.at_breaker(): return
	say("pothole")


func _look_around(dt: float) -> void:
	var speed: float = _vehicle.get(&"speed_mps")
	_watch_near_miss(dt)
	if speed > ANIMAL_MPS and not _touching(ANIMAL_MASK, ANIMAL_SIDE_M, 3.0).is_empty(): say("crash_animal_near")
	if absf(speed) > JAM_OVER_MPS:
		_jam_s = 0.0
		_jam_told = false
	elif absf(speed) < 1.5 and not _jam_told and (_rules.waiting_at_red() or not _touching(TRAFFIC_MASK, 0.0, 6.0).is_empty()):
		_jam_s += dt
		if _jam_s >= JAM_S and say("long_jam") != "": _jam_told = true


func _watch_near_miss(dt: float) -> void:
	var now: Dictionary = {}
	for hit: Dictionary in _touching(TRAFFIC_MASK, MISS_SIDE_M, 0.3):
		var body := hit.collider as Node3D
		var id: int = body.get_instance_id()
		now[id] = body.global_position - _vehicle.global_position
		if _near.has(id) and (now[id] as Vector3).distance_to(_near[id]) / dt > MISS_MPS and _miss_in <= 0.0 and _since_hit_s > 2.0:
			_miss_in = MISS_WAIT_S
	_near = now


## Bodies in a box around the vehicle, `side` metres wider on each side and `ahead` metres longer.
func _touching(mask: int, side: float, ahead: float) -> Array[Dictionary]:
	var half: float = 0.65
	var front: float = 1.28
	var back: float = 1.3
	var spec: Variant = _vehicle.get(&"spec")
	if spec is VehicleSpec:
		half = spec.hull_half_width_m
		front = spec.hull_front_m
		back = spec.hull_back_m
	_box.size = Vector3((half + side) * 2.0, 0.8, front + back + ahead)
	_query.shape = _box
	_query.transform = _vehicle.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.8, (back - front - ahead) * 0.5))
	_query.collision_mask = mask
	return _vehicle.get_world_3d().direct_space_state.intersect_shape(_query, 8)


# --- The voice ---

func _speak_line(text: String) -> void:
	var volume: int = roundi(float(settings.value("volume_master")) * 100.0)
	if volume <= 0: return
	var plan: Dictionary = plan_speech(text, TranslationServer.get_locale().left(2), list_voices.call())
	if plan.is_empty(): return
	_spoke = true
	speak.call(plan.text, plan.voice, volume)


## Which voice says what: {text, voice}, or empty when no voice fits.
## Few phones have a Gujarati voice. A Hindi voice reads Gujarati well once it is written in Devanagari.
static func plan_speech(text: String, language: String, voices: Array) -> Dictionary:
	var id: String = _voice_for(language, voices)
	if id != "": return {"text": text, "voice": id}
	if language == "gu":
		id = _voice_for("hi", voices)
		if id != "": return {"text": to_devanagari(text), "voice": id}
	return {}


## Prefers a voice from India, then one that works without internet.
static func _voice_for(language: String, voices: Array) -> String:
	var long_code: String = {"en": "eng", "gu": "guj", "hi": "hin"}.get(language, language)
	var best: String = ""
	var best_score: int = -1
	for v: Dictionary in voices:
		var parts: PackedStringArray = str(v.get("language", "")).to_lower().replace("-", "_").split("_")
		if not parts[0] in [language, long_code]: continue
		var score: int = 0
		if parts.size() > 1 and parts[1] in ["in", "ind"]: score += 2
		if not str(v.get("id", "")).to_lower().contains("network"): score += 1
		if score > best_score:
			best_score = score
			best = str(v.get("id", ""))
	return best


## The two scripts share one layout in Unicode, 0x180 apart.
static func to_devanagari(text: String) -> String:
	var out: String = ""
	for c in text:
		var u: int = c.unicode_at(0)
		out += String.chr(u - 0x180) if u >= 0x0A81 and u <= 0x0AEF else c
	return out


static func _phone_voices() -> Array:
	return DisplayServer.tts_get_voices() if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH) else []


static func _phone_speak(text: String, voice: String, volume: int) -> void:
	DisplayServer.tts_speak(text, voice, volume, 1.0, 1.05, 0, true)


func _notification(what: int) -> void:
	# Nobody wants the phone to go on talking after the game is closed or paused.
	if what in [NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_PAUSED, NOTIFICATION_EXIT_TREE] and _spoke:
		_spoke = false
		if DisplayServer.has_feature(DisplayServer.FEATURE_TEXT_TO_SPEECH): DisplayServer.tts_stop()
