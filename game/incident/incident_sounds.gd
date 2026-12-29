class_name IncidentSounds
extends Node3D
## Crash, glass, skid, crowd murmur and sirens. Every file is optional: a missing one is simply not heard.
const DIR := "res://assets/audio/"
var _once: Array[AudioStreamPlayer3D] = []
var _murmur: AudioStreamPlayer3D
var _sirens: Dictionary = {}       ## EmergencyVehicle -> player

func bind(d: IncidentDirector) -> void:
	for i in 3: _once.append(_player("", -2.0))
	_murmur = _player("crowd_murmur", -9.0)
	d.hit.connect(_on_hit); d.stage_changed.connect(_on_stage)

static func stream(file: String, loop := false) -> AudioStream:
	for end in [".ogg", ".wav"]:
		if ResourceLoader.exists(DIR + file + end):
			var s := load(DIR + file + end) as AudioStream
			if s is AudioStreamOggVorbis: (s as AudioStreamOggVorbis).loop = loop
			return s
	return null

func _player(file: String, db: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new(); p.bus = AudioServer.get_bus_name(UiSettings.bus_index("City")); p.volume_db = db; p.unit_size = 9.0; p.max_distance = 60.0
	if file != "": p.stream = stream(file, true)
	add_child(p)
	return p

func _play(file: String, at: Vector3, db: float) -> void:
	var s := stream(file)
	if s == null: return
	for p in _once:
		if p.playing: continue
		p.stream = s; p.volume_db = db; p.global_position = at; p.pitch_scale = randf_range(0.93, 1.07); p.play()
		return

func _on_hit(kind: String, strength: float, at: Vector3) -> void:
	if kind == "person": return      # soft: the voices tell the story
	if strength > 3.0: _play("crash_big" if strength > 6.5 else "crash_small", at, clampf(strength - 8.0, -6.0, 2.0))
	if strength > 6.5: _play("glass", at, -4.0)

func _on_stage(s: IncidentDirector.Stage, i: Incident) -> void:
	if s == IncidentDirector.Stage.REACTION and i.severity >= 2 and _murmur.stream != null: _murmur.global_position = i.at; _murmur.play()
	elif s >= IncidentDirector.Stage.CLEARING: _murmur.stop()

func siren(e: EmergencyVehicle) -> void:
	var p := AudioStreamPlayer3D.new(); p.stream = stream("siren_" + e.kind, true)
	if p.stream == null: p.free(); return
	p.bus = AudioServer.get_bus_name(UiSettings.bus_index("City")); p.unit_size = 16.0; p.max_distance = 230.0; p.attenuation_filter_cutoff_hz = 3500.0; p.doppler_tracking = AudioStreamPlayer3D.DOPPLER_TRACKING_PHYSICS_STEP
	e.add_child(p); _sirens[e] = p; p.play()

func _process(_dt: float) -> void:
	for e: Variant in _sirens.keys():
		if not is_instance_valid(e): _sirens.erase(e); continue
		var p: AudioStreamPlayer3D = _sirens[e]
		p.stream_paused = not (e as EmergencyVehicle).siren.on
