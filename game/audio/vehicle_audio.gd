class_name VehicleAudio
extends Node3D
## Every sound of one vehicle. Add as a child of the vehicle and call bind() once.
## Four engine loops are pitched to the engine speed and crossfaded by speed and load.
## _process only sets numbers on players made in bind(), so this script allocates nothing per frame.

const LAYERS: PackedStringArray = ["idle", "low", "mid", "high"]
const HORN_IN: float = 60.0   ## per second
const HORN_OUT: float = 22.0
const SPEED_EPS: float = 0.05

var spec: VehicleAudioSpec
## Read-only, for tests: current gain of each engine layer, 0 to 1, before the volume curve.
var layer_gain: PackedFloat32Array = [0.0, 0.0, 0.0, 0.0]

var _v: Node3D
var _max_rpm: float = 1.0
var _idle_rpm: float = 0.0
var _engine: Array[AudioStreamPlayer3D] = []
var _horn: AudioStreamPlayer3D
var _tyre: AudioStreamPlayer3D
var _wind: AudioStreamPlayer
var _squeal: AudioStreamPlayer3D
var _thud: AudioStreamPlayer3D
var _tick: AudioStreamPlayer3D
var _wind_now: float = SoundBank.SILENT_DB
var _horn_gain: float = 0.0
var _squeal_gain: float = 0.0
var _tick_left: float = 0.0
var _tock: bool = false


func _ready() -> void:
	set_process(_v != null)


## v is a RideVehicle. kind is "auto", "bike", "car" or "erick".
func bind(v: Node3D, kind: String) -> void:
	_release()
	spec = VehicleAudioSpec.for_kind(kind)
	if spec == null: return
	_v = v
	_max_rpm = _v.get(&"spec").get(&"max_rpm")
	_idle_rpm = _v.get(&"spec").get(&"idle_rpm")
	SoundBank.bus(SoundBank.BUS_VEHICLE)
	for layer: String in LAYERS:
		_engine.append(_player("engine_%s_%s" % [kind, layer], true))
	_horn = _player("horn_" + kind, false)
	_tyre = _player("tyre_roll", true)
	_squeal = _player("brake_squeal", true)
	_thud = _player("collision_thud", false)
	_tick = _player("indicator_tick", false)
	_tick.volume_db = spec.tick_db
	# Wind is in the rider's ears, not at a place.
	_wind = AudioStreamPlayer.new()
	_wind.stream = SoundBank.stream("wind")
	_wind.bus = SoundBank.BUS_VEHICLE
	_wind.volume_db = SoundBank.SILENT_DB
	_wind_now = SoundBank.SILENT_DB
	_wind.autoplay = true
	add_child(_wind)
	_v.connect(&"collided", _on_collided)
	_process(0.0)
	set_process(true)


func _release() -> void:
	set_process(false)
	if is_instance_valid(_v) and _v.is_connected(&"collided", _on_collided):
		_v.disconnect(&"collided", _on_collided)
	_v = null
	for c in get_children(): c.queue_free()
	_engine.clear()


func _player(sound: String, looping: bool) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = sound
	p.stream = SoundBank.stream(sound)
	p.bus = SoundBank.BUS_VEHICLE
	p.unit_size = spec.unit_size_m
	p.max_db = 0.0
	p.attenuation_filter_db = 0.0
	# Loops always run and are only turned down, so they never start with a click.
	p.autoplay = looping
	p.volume_db = SoundBank.SILENT_DB if looping else 0.0
	add_child(p)
	return p


func _process(dt: float) -> void:
	if not is_instance_valid(_v): return
	var speed: float = absf(_v.speed_mps)
	_update_engine(clampf(_v.rpm_norm, 0.0, 1.0) * _max_rpm, clampf(_v.engine_load, 0.0, 1.0))

	var pace: float = clampf(speed / spec.tyre_full_mps, 0.0, 1.0)
	var rolling: float = sqrt(pace) if _v.is_grounded and speed > SPEED_EPS else 0.0
	_tyre.volume_db = SoundBank.to_db(rolling) + spec.tyre_db
	_tyre.pitch_scale = 0.75 + 0.5 * pace

	var air: float = clampf(speed / spec.wind_full_mps, 0.0, 1.0)
	# Godot allocates a little each time a flat player's volume is set, so only audible steps are passed on.
	var wind_now: float = snappedf(SoundBank.to_db(air * air) + spec.wind_db, 0.5)
	if wind_now != _wind_now:
		_wind_now = wind_now
		_wind.volume_db = wind_now
	_wind.pitch_scale = 0.8 + 0.45 * air

	# Drum brakes sing in the last few metres of a firm stop.
	var braking: float = _v.input.brake if _v.speed_mps > 0.0 else 0.0
	var sing: float = smoothstep(0.35, 0.9, braking) * smoothstep(0.4, 1.6, speed) * (1.0 - smoothstep(5.0, 9.0, speed))
	_squeal_gain = move_toward(_squeal_gain, sing, 7.0 * dt)
	_squeal.volume_db = SoundBank.to_db(_squeal_gain) + spec.squeal_db
	_squeal.pitch_scale = 0.92 + 0.02 * speed

	_update_horn(_v.input.horn, dt)
	_update_indicator(_v.input.indicator != 0, dt)


func _update_engine(rpm: float, engine_load: float) -> void:
	var last: int = _engine.size() - 1
	# Load only moves the mix; pitch always follows the real engine speed.
	var mix_rpm: float = clampf(rpm * (1.0 + spec.load_shift * (engine_load - 0.5)), spec.layer_rpm[0], spec.layer_rpm[last])
	var revs: float = clampf(inverse_lerp(_idle_rpm, _max_rpm, rpm), 0.0, 1.0)
	var db: float = spec.engine_db + spec.coast_db * (1.0 - engine_load) * minf(revs * 3.0, 1.0) + spec.idle_db * (1.0 - revs)
	for i in _engine.size(): layer_gain[i] = 0.0
	for i in last:
		if mix_rpm <= spec.layer_rpm[i + 1]:
			var t: float = smoothstep(0.2, 0.8, inverse_lerp(spec.layer_rpm[i], spec.layer_rpm[i + 1], mix_rpm)) * PI * 0.5
			layer_gain[i] = cos(t)
			layer_gain[i + 1] = sin(t)
			break
	for i in _engine.size():
		_engine[i].volume_db = SoundBank.to_db(layer_gain[i]) + db
		_engine[i].pitch_scale = clampf(rpm / spec.layer_rpm[i], 0.4, 2.5)


func _update_horn(on: bool, dt: float) -> void:
	if on and not _horn.playing: _horn.play()
	_horn_gain = move_toward(_horn_gain, 1.0 if on else 0.0, (HORN_IN if on else HORN_OUT) * dt)
	_horn.volume_db = SoundBank.to_db(_horn_gain) + spec.horn_db
	if not on and _horn_gain <= 0.0 and _horn.playing: _horn.stop()


func _update_indicator(on: bool, dt: float) -> void:
	if not on:
		_tick_left = 0.0
		_tock = false
		return
	_tick_left -= dt
	if _tick_left > 0.0: return
	_tick_left = spec.tick_s
	_tick.pitch_scale = 0.82 if _tock else 1.0
	_tock = not _tock
	_tick.play()


func _on_collided(strength: float) -> void:
	var hit: float = clampf(strength / 8.0, 0.12, 1.0)
	_thud.volume_db = SoundBank.to_db(hit) + spec.thud_db
	_thud.pitch_scale = 1.15 - 0.3 * hit
	_thud.play()
