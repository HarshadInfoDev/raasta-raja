class_name CityAmbience
extends Node
## The 20 second city loop. Volume follows the hour of the day; _process sleeps unless it is fading.

const FADE_PER_S: float = 0.6

@export var full_db: float = -9.0
## Loudness by hour, 0 to 1, read with wrap-around between the points.
@export var hours: PackedFloat32Array = [0.0, 5.0, 8.0, 10.0, 14.0, 18.0, 21.0, 24.0]
@export var loudness: PackedFloat32Array = [0.32, 0.35, 0.95, 1.0, 0.8, 1.0, 0.75, 0.32]

var _player: AudioStreamPlayer
var _gain: float = 0.0
var _goal: float = 0.8
var _db: float = SoundBank.SILENT_DB


func _ready() -> void:
	SoundBank.bus(SoundBank.BUS_CITY)
	_player = AudioStreamPlayer.new()
	_player.stream = SoundBank.stream("city_ambience")
	_player.bus = SoundBank.BUS_CITY
	_player.volume_db = SoundBank.SILENT_DB
	add_child(_player)
	_player.play()


## 0 to 24. Cheap enough to call every frame.
func set_time(hour: float) -> void:
	var h: float = fposmod(hour, 24.0)
	for i in hours.size() - 1:
		if h <= hours[i + 1]:
			_goal = lerpf(loudness[i], loudness[i + 1], inverse_lerp(hours[i], hours[i + 1], h))
			break
	if not is_equal_approx(_goal, _gain): set_process(true)


func gain() -> float:
	return _gain


func _process(dt: float) -> void:
	_gain = move_toward(_gain, _goal, FADE_PER_S * dt)
	if _gain == _goal: set_process(false)
	# The clock moves the goal all the time; only audible steps are passed on (see VehicleAudio).
	var db: float = snappedf(SoundBank.to_db(_gain) + full_db, 0.5)
	if db == _db: return
	_db = db
	_player.volume_db = db
