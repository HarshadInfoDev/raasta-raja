class_name EmergencyVehicle
extends AnimatableBody3D
## A police car or an ambulance. Follows a route over the lane graph with its siren on: vehicles ahead pull aside
## (TrafficField.sirens), it passes on the right when there is room, goes slowly through a red light and never drives
## into anybody. Comes from and leaves to places nobody can see.

signal arrived

const KINDS := {
	"police": {"model": "res://assets/vehicles/police_car.glb", "size": Vector3(1.7, 1.5, 3.9), "speed": 13.0},
	"ambulance": {"model": "res://assets/vehicles/ambulance.glb", "size": Vector3(1.9, 2.3, 5.0), "speed": 12.0}}

var kind := "police"
var size := Vector3.ONE
var siren := TrafficField.Siren.new()
var on_scene := false
var speed := 0.0
var obstacle := TrafficField.Obstacle.new()
var _world: CityWorld
var _route: PackedVector3Array = []
var _cum: PackedFloat32Array = []
var _s := 0.0
var _end := 0.0
var _lat := 0.0                    ## metres right of the lane line
var _stuck := 0.0
var _beacons: Array[StandardMaterial3D] = []
var _light: OmniLight3D
var _blink := 0.0
var _wheels: Array[Node3D] = []
var _doors: Array = [null, null]
var _open := 0.0
var doors_open := false


func setup(p_kind: String, world: CityWorld, lights: bool) -> void:
	kind = p_kind; _world = world; size = KINDS[kind].size
	sync_to_physics = false; collision_layer = 1 << 3; collision_mask = 0
	var shape := CollisionShape3D.new(); shape.shape = BoxShape3D.new(); (shape.shape as BoxShape3D).size = Vector3(size.x, size.y - 0.25, size.z)
	shape.position.y = size.y * 0.5 + 0.1; add_child(shape)
	_dress()
	if lights:
		_light = OmniLight3D.new(); _light.position.y = size.y + 0.5; _light.omni_range = 11.0; _light.shadow_enabled = false; add_child(_light)
	obstacle.hw = size.x * 0.5; obstacle.hl = size.z * 0.5; obstacle.owner = self
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var dark := MeshInstance3D.new(); var m := ArrayMesh.new(); ShadeCard.add_to(m, AABB(Vector3(-size.x * 0.46, 0, -size.z * 0.48), Vector3(size.x * 0.92, size.y, size.z * 0.96)))
	dark.mesh = m; dark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(dark)


func _dress() -> void:
	var path: String = KINDS[kind].model
	if ResourceLoader.exists(path):
		var m := (load(path) as PackedScene).instantiate(); add_child(m)
		for n in m.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var far := mi.name.begins_with("LOD1") or mi.get_parent().name.begins_with("LOD1")
			if far: mi.visibility_range_begin = 45.0; mi.visibility_range_end = 220.0
			else: mi.visibility_range_end = 45.0
			for i in mi.mesh.get_surface_count():
				var mat := mi.mesh.surface_get_material(i)
				if mat is StandardMaterial3D and mat.resource_name.begins_with("Beacon"):
					var own := mat.duplicate() as StandardMaterial3D; own.emission_enabled = true; own.emission = own.albedo_color
					mi.set_surface_override_material(i, own); _beacons.append(own)
		for n in m.find_children("Wheel*", "Node3D", true, false): _wheels.append(n)
		_doors = [m.find_child("DoorRearL", true, false), m.find_child("DoorRearR", true, false)]
		return
	## Without the model: a plain box, so that the rest can be built and tested.
	var b := MeshInstance3D.new(); b.mesh = BoxMesh.new(); (b.mesh as BoxMesh).size = size; b.position.y = size.y * 0.5 + 0.2; add_child(b)


## Sets off from `from` and stops `before` metres short of `to`. False when no road leads there.
func drive(from: Vector3, to: Vector3, before: float, heading := Vector3.ZERO) -> bool:
	_route = _world.graph.find_route(from, to, heading)
	if _route.size() < 2: return false
	_cum = PackedFloat32Array([0.0])
	for i in range(1, _route.size()): _cum.append(_cum[-1] + _route[i].distance_to(_route[i - 1]))
	_s = size.z * 0.5; _end = maxf(_cum[-1] - before, _s); on_scene = false; siren.on = true; _stuck = 0.0
	_place()
	reset_physics_interpolation()
	return true


func left_to_go() -> float: return maxf(_end - _s, 0.0)


func tick(dt: float) -> void:
	_blink += dt
	var a := fmod(_blink, 0.7) < 0.35
	for i in _beacons.size(): _beacons[i].emission_energy_multiplier = (3.0 if (i % 2 == 0) == a else 0.15) if siren.on or on_scene else 0.0
	if _light != null:
		_light.visible = siren.on or on_scene
		_light.light_color = (Color(1.0, 0.15, 0.1) if a else Color(0.15, 0.3, 1.0)) if kind == "police" else (Color(1.0, 0.2, 0.12) if a else Color(1.0, 0.75, 0.6))
		_light.light_energy = 1.6
	if doors_open != (_open >= 1.0) or _open > 0.0 and _open < 1.0:
		_open = move_toward(_open, 1.0 if doors_open else 0.0, dt / 0.9)
		for i in 2: if _doors[i] != null: (_doors[i] as Node3D).rotation.y = deg_to_rad(-100.0 if i == 0 else 100.0) * smoothstep(0.0, 1.0, _open)
	if on_scene or _route.is_empty(): return
	var want: float = KINDS[kind].speed
	want = minf(want, sqrt(2.0 * 2.4 * left_to_go()))
	var d0 := _dir(_s); var bend := d0.angle_to(_dir(_s + 9.0))
	if bend > 0.08: want = minf(want, sqrt(2.6 * 9.0 / bend))
	var wish := 0.0
	var gap := _gap(_lat)
	if gap < 8.0 + speed * 1.2:
		if _free_on_the_right(): wish = 2.7
		if _gap(wish) > gap + 4.0: gap = _gap(wish)
		else: wish = 0.0
	want = minf(want, maxf(gap - 1.2, 0.0) * 0.9)
	_lat = move_toward(_lat, wish, minf(0.3 + speed * 0.25, 1.8) * dt)
	speed = move_toward(speed, want, (2.4 if want > speed else 6.0) * dt)
	_s += speed * dt
	_stuck = _stuck + dt if speed < 0.2 else 0.0
	for w in _wheels: w.rotate_object_local(Vector3.RIGHT, -speed * dt / 0.3)
	_place()
	if left_to_go() < 0.4 or _stuck > (5.0 if left_to_go() < 25.0 else 20.0):
		on_scene = true; siren.on = false; speed = 0.0
		arrived.emit()


func _place() -> void:
	var f := _at(_s + size.z * 0.3); var r := _at(_s - size.z * 0.3); var d := f - r
	if d.length_squared() < 0.001: d = _dir(_s)
	var right := Vector3(-d.z, 0.0, d.x).normalized()
	global_transform = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), (f + r) * 0.5 + right * _lat)
	siren.pos = global_position; siren.dir = d.normalized(); obstacle.pos = global_position; obstacle.vel = siren.dir * speed


func _seg(s: float) -> int: return clampi(_cum.bsearch(s) - 1, 0, _route.size() - 2)
func _at(s: float) -> Vector3:
	var i := _seg(s)
	return _route[i].lerp(_route[i + 1], clampf((s - _cum[i]) / maxf(_cum[i + 1] - _cum[i], 0.01), 0.0, 1.0))
func _dir(s: float) -> Vector3:
	var i := _seg(minf(s, _cum[-1] - 0.01)); var d := _route[i + 1] - _route[i]
	return d.normalized() if d.length_squared() > 0.0001 else Vector3.FORWARD


## Free metres ahead along the route when driving `lat` metres to the right of the lane line.
func _gap(lat: float) -> float:
	var best := 60.0
	var look := func(p: Vector3, hw: float, hl: float) -> void:
		var r := p - global_position
		if r.length_squared() > 45.0 * 45.0: return
		## measured against the route itself, so that bends count
		var q := _along(p)
		if q.x < 0.5 or absf(q.y - lat) > hw + size.x * 0.5 + 0.25: return
		best = minf(best, q.x - hl - size.z * 0.5)
	for a in _world.traffic.agents: look.call(a.xf.origin, a.width * 0.5, a.length * 0.5)
	for m in _world.traffic.marks:
		if m.owner != self: look.call(m.pos, m.hw, m.hl + (4.5 if m.owner is EmergencyVehicle and (m.owner as EmergencyVehicle).kind == "ambulance" else 0.0))      # leave room for the stretcher
	var pl := _world.traffic.player
	if pl != null and is_instance_valid(pl): look.call(pl.global_position, 0.75, 1.6)
	for k in _world.crowd.walkers:
		if k.out_now and absf(k.pos.x - global_position.x) < 22.0 and absf(k.pos.z - global_position.z) < 22.0: look.call(k.pos, 0.3, 0.3)
	return maxf(best, 0.0)


## x: metres ahead along the route, y: metres right of it.
func _along(p: Vector3) -> Vector2:
	var i := _seg(_s); var best := 1e9; var o := Vector2(-1.0, 0.0)
	while i < _route.size() - 1 and _cum[i] < _s + 45.0:
		var a := _route[i]; var ab := _route[i + 1] - a; var l := maxf(ab.length(), 0.01)
		var t := clampf((p - a).dot(ab) / (l * l), 0.0, 1.0); var c := a + ab * t; var d := p.distance_squared_to(c)
		if d < best: best = d; o = Vector2(_cum[i] + l * t - _s, (p - c).dot(Vector3(-ab.z, 0.0, ab.x) / l))
		i += 1
	return o


func _free_on_the_right() -> bool:
	var f := siren.dir
	for a in _world.traffic.agents:
		var r := a.xf.origin - global_position; var ahead := r.dot(f)
		if ahead < -3.0 or ahead > 32.0: continue
		if a.xf.basis.z.dot(f) > 0.3 and (r - f * ahead).length() < 5.5: return false      # somebody comes towards us
	return true
