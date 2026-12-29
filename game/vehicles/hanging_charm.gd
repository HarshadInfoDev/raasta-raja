class_name HangingCharm
extends Node3D
## A small thread with a marigold pompom that swings from this node (verlet, no allocation per frame).

const POINTS: int = 4
const SEGMENT: float = 0.024
const DAMPING: float = 0.985
const STIFF_PASSES: int = 3

var _now: PackedVector3Array = PackedVector3Array()
var _old: PackedVector3Array = PackedVector3Array()
var _beads: Array[MeshInstance3D] = []
var _thread: MeshInstance3D


func _init() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	_now.resize(POINTS)
	_old.resize(POINTS)
	var marigold := StandardMaterial3D.new()
	marigold.albedo_color = Color("f2a71b")
	marigold.roughness = 0.9
	var indigo := StandardMaterial3D.new()
	indigo.albedo_color = Color("2b2f77")
	indigo.roughness = 0.6
	for i in range(1, POINTS):
		var last: bool = i == POINTS - 1
		var ball := SphereMesh.new()
		ball.radius = 0.013 if last else 0.006
		ball.height = ball.radius * 2.0
		ball.radial_segments = 8
		ball.rings = 4
		ball.material = marigold if last or i % 2 == 0 else indigo
		var mi := MeshInstance3D.new()
		mi.mesh = ball
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_beads.append(mi)
	var line := BoxMesh.new()
	line.size = Vector3(0.0018, 1.0, 0.0018)
	line.material = indigo
	_thread = MeshInstance3D.new()
	_thread.mesh = line
	_thread.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_thread)


## Hangs still again, for example after a teleport.
func reset() -> void:
	if not is_inside_tree(): return
	var top: Vector3 = global_position
	for i in POINTS:
		_now[i] = top + Vector3.DOWN * (SEGMENT * i)
		_old[i] = _now[i]
	_place()


## carrier: velocity of the vehicle. The swing is solved relative to it, so high speed stays stable.
func step(carrier: Vector3, dt: float) -> void:
	var top: Vector3 = global_position
	if _now[0].distance_squared_to(top) > 4.0:
		reset()
		return
	_now[0] = top
	var ride: Vector3 = carrier * dt * (1.0 - DAMPING) # damp against the cabin air, not against the road
	var fall: Vector3 = Vector3.DOWN * (9.81 * dt * dt)
	for i in range(1, POINTS):
		var p: Vector3 = _now[i]
		_now[i] = p + (p - _old[i]) * DAMPING + ride + fall
		_old[i] = p
	for pass_i in STIFF_PASSES:
		for i in range(1, POINTS):
			var d: Vector3 = _now[i] - _now[i - 1]
			var len_now: float = maxf(d.length(), 0.0001)
			var fix: Vector3 = d * ((len_now - SEGMENT) / len_now)
			if i == 1:
				_now[i] -= fix
			else:
				_now[i] -= fix * 0.5
				_now[i - 1] += fix * 0.5
	_place()


## Angle between the thread and straight down, radians.
func swing() -> float:
	return (_now[POINTS - 1] - _now[0]).angle_to(Vector3.DOWN)


func _place() -> void:
	var inv: Transform3D = global_transform.affine_inverse()
	for i in range(1, POINTS): _beads[i - 1].position = inv * _now[i]
	var tip: Vector3 = _beads[POINTS - 2].position
	var y: Vector3 = tip.normalized() if tip.length_squared() > 0.000001 else Vector3.DOWN
	var x: Vector3 = y.cross(Vector3.BACK).normalized() if absf(y.z) < 0.99 else Vector3.RIGHT
	_thread.transform = Transform3D(Basis(x, y * tip.length(), x.cross(y)), tip * 0.5)
