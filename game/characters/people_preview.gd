extends Node3D
## Look at everybody. PEOPLE_VIEW picks the view: line, back, faces, walk, anims, seats, lod, hands.
@export var view: String = "line"
@onready var _cam: Camera3D = $Camera


func _ready() -> void:
	var v := OS.get_environment("PEOPLE_VIEW")
	if not v.is_empty(): view = v
	match view:
		"line": _line(0.0)
		"back": _line(150.0)
		"faces": _faces()
		"walk": _walk()
		"anims": _anims()
		"seats": _seats()
		"lod": _lods()
		"hands": _hands()
		"crowd": _crowd()
		_: push_error("unknown view " + view)


func person(look: int, seed_: int, at: Vector3, yaw: float, anim: String, t: float = -1.0, role: String = "passenger") -> Person:
	var p := Person.new()
	add_child(p)
	p.setup(seed_, role, look)
	p.position = at
	p.rotation_degrees.y = yaw
	p.play(anim)
	p.animation_player().play(anim, 0.0)      # no cross-fade in still pictures
	if t >= 0.0:
		p.animation_player().seek(t, true)
		p.animation_player().speed_scale = 0.0
	return p


func aim(from: Vector3, at: Vector3, fov: float) -> void:
	_cam.fov = fov
	_cam.look_at_from_position(from, at)


func _line(yaw: float) -> void:
	for i in 6: person(i, 11 + i, Vector3((i - 2.5) * 0.74, 0, 0), 180.0 + yaw + (12.0 if i < 3 else -12.0), "idle", 0.4)
	aim(Vector3(0, 1.35, 7.2), Vector3(0, 0.86, 0), 17.5)


func _faces() -> void:
	for i in 6:
		var p := person(i, 11 + i, Vector3((i % 3 - 1) * 0.52, 0.0 if i > 2 else 0.62, 0.0 if i > 2 else -0.6), 180.0 + (22.0 if i % 2 == 0 else -28.0), "idle", 0.4)
		p.position.y += 1.6 - p.height()
	aim(Vector3(0, 1.80, 3.4), Vector3(0, 1.76, 0), 21.0)


func _walk() -> void:
	var looks := [0, 2, 3]
	for r in 3:
		for i in 6:
			var p := person(looks[r], 11 + looks[r], Vector3((i - 2.5) * 0.95, 0, -r * 2.2), 90.0, "walk", 0.0)
			var a := p.animation_player()
			a.seek(a.current_animation_length * i / 6.0, true)
	aim(Vector3(0, 4.2, 9.5), Vector3(0, 0.55, -2.0), 25.0)


func _anims() -> void:
	var n := 0
	for a: String in ["wave", "phone", "sit_bike", "sit_auto", "drive_bike", "drive_auto"]:
		person([0, 2, 3, 4, 1, 5][n], 11 + [0, 2, 3, 4, 1, 5][n], Vector3((n - 2.5) * 0.80, 0, 0), 215.0, a, 0.4)
		n += 1
	aim(Vector3(0, 1.5, 7.2), Vector3(0, 0.82, 0), 18.5)


func _seats() -> void:
	var bike := (load("res://assets/vehicles/bike.glb") as PackedScene).instantiate() as Node3D
	add_child(bike)
	bike.position = Vector3(1.35, 0, 0)
	bike.rotation_degrees.y = 215
	var auto := (load("res://assets/vehicles/auto_rickshaw.glb") as PackedScene).instantiate() as Node3D
	add_child(auto)
	auto.position = Vector3(-1.1, 0, 0)
	auto.rotation_degrees.y = 140
	var plan := [[bike, "SeatDriver", 5, "drive_bike", true], [bike, "SeatPassenger", int(OS.get_environment("PEOPLE_LOOK")) if OS.has_environment("PEOPLE_LOOK") else 3, "sit_bike", false], [auto, "SeatDriver", 5, "drive_auto", true], [auto, "SeatPassenger", 2, "sit_auto", false]]
	for e: Array in plan:
		var veh: Node3D = e[0]
		var p := person(e[2], 11 + int(e[2]), Vector3.ZERO, 0, e[3])
		p.sit_at(veh.find_child(e[1], true, false) as Node3D)
		if e[4]: p.set_hand_targets(veh.find_child("HandL", true, false) as Node3D, veh.find_child("HandR", true, false) as Node3D)
	aim(Vector3(0.1, 1.6, 6.2), Vector3(0.1, 0.80, 0), 32.0)
	if OS.has_environment("PEOPLE_SIDE"): aim(Vector3(6.5 * float(OS.get_environment("PEOPLE_SIDE")), 1.7, -2.5), Vector3(0.1, 0.85, 0), 26.0)


func _lods() -> void:
	for i in 6:
		var p := person(i, 11 + i, Vector3((i - 2.5) * 0.82, 0, 0), 168.0, "walk", 0.2, "pedestrian")
		(p.find_child("Full", true, false) as MeshInstance3D).visible = false
		(p.find_child("Lod", true, false) as MeshInstance3D).visibility_range_begin = 0.0
	aim(Vector3(0, 1.35, 7.2), Vector3(0, 0.86, 0), 17.5)


func _hands() -> void:
	person(0, 11, Vector3(-0.42, 0, 0), 150.0, "wave", 0.4)
	person(2, 13, Vector3(0.42, 0, 0), 200.0, "phone", 0.4)
	person(5, 16, Vector3(1.0, 0.45, 0), 200.0, "drive_bike", 0.4)
	aim(Vector3(0.25, 1.5, 3.2), Vector3(0.25, 1.32, 0), 19.0)


func _crowd() -> void:
	for i in 24: person(-1, 100 + i, Vector3((i % 8 - 3.5) * 0.8, 0, -(i / 8) * 1.1), 180.0 + (i * 37 % 60) - 30, "idle", -1.0, "pedestrian")
	aim(Vector3(0, 2.4, 6.5), Vector3(0, 0.8, -0.9), 36.0)
