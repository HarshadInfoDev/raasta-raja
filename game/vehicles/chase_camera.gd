class_name ChaseCamera
extends Camera3D
## Follows a RideVehicle in rendered (interpolated) time. mode: 0 chase, 1 first person.

const CHASE: int = 0
const FIRST_PERSON: int = 1

@export var target: RideVehicle:
	set(value):
		if target != null and target.teleported.is_connected(snap):
			target.teleported.disconnect(snap)
			target.bumped.disconnect(_on_bumped)
			target.collided.disconnect(_on_collided)
		target = value
		if target != null:
			target.teleported.connect(snap)
			target.bumped.connect(_on_bumped)
			target.collided.connect(_on_collided)
		snap()
@export_enum("Chase", "First person") var mode: int = CHASE:
	set(value):
		mode = value
		snap()
@export var shake_enabled: bool = true
@export_group("Feel")
@export var yaw_follow: float = 5.5       ## 1/s
@export var height_follow: float = 9.0    ## 1/s, irons out small bumps
@export var fov_slow: float = 50.0
@export var fov_fast: float = 61.0        ## at fov_speed_kmh
@export var fov_first_person_extra: float = 8.0
@export var fov_speed_kmh: float = 60.0
@export var look_down_deg: float = 7.0
@export var lead_into_turn: float = 0.10  ## radians of view per rad/s of turning
@export var probe_radius: float = 0.25

var _snap: bool = true
var _yaw: float = 0.0
var _height: float = 0.0
var _clear: float = 1.0          ## share of the boom that is free, smoothed
var _clear_target: float = 1.0
var _lead: float = 0.0
var _roll: float = 0.0
var _pitch: float = 0.0
var _speed: float = 0.0
var _lean_prev: float = 0.0
var _lean_now: float = 0.0
var _shake: float = 0.0
var _time: float = 0.0
var _probe: SphereShape3D


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 100
	process_physics_priority = 100
	near = 0.08
	far = 600.0
	_probe = SphereShape3D.new()


## Jumps to the final pose on the next frame, with no swoop.
func snap() -> void:
	_snap = true


func _on_bumped(strength: float) -> void:
	_shake = clampf(_shake + strength * 0.25, 0.0, 1.0)


func _on_collided(strength: float) -> void:
	_shake = clampf(_shake + strength * 0.30, 0.0, 1.0)


func _physics_process(_dt: float) -> void:
	if target == null: return
	_lean_prev = _lean_now
	_lean_now = target.lean
	if mode != CHASE: return
	var boom: Array[Vector3] = _boom(target.global_position, _yaw)
	_probe.radius = probe_radius
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _probe
	q.transform = Transform3D(Basis.IDENTITY, boom[0])
	q.motion = boom[1] - boom[0]
	q.collision_mask = 1 | 2
	q.exclude = [target.get_rid()]
	var free: PackedFloat32Array = get_world_3d().direct_space_state.cast_motion(q)
	_clear_target = clampf(free[0], 0.12, 1.0) if free.size() > 0 else 1.0


func _boom(at: Vector3, yaw: float) -> Array[Vector3]:
	## Start (above the roof line) and unobstructed end of the camera arm.
	var pivot: Vector3 = Vector3(at.x, _height + 1.35, at.z)
	var back: Vector3 = Vector3(sin(yaw), 0.0, cos(yaw))
	var dist: float = target.spec.camera_distance + clampf(absf(_speed) * 0.04, 0.0, 0.7)
	return [pivot, Vector3(at.x, _height + target.spec.camera_height, at.z) + back * dist]


func _process(dt: float) -> void:
	if target == null or target.spec == null or not target.is_inside_tree(): return
	var xf: Transform3D = target.get_global_transform_interpolated()
	var fwd: Vector3 = -xf.basis.z
	var flat: Vector3 = Vector3(fwd.x, 0.0, fwd.z)
	var heading: float = atan2(-flat.x, -flat.z) if flat.length_squared() > 0.01 else _yaw
	var blend: float = Engine.get_physics_interpolation_fraction()
	var lean: float = lerpf(_lean_prev, _lean_now, blend)
	var pitch: float = asin(clampf(fwd.y, -1.0, 1.0))
	if _snap:
		_snap = false
		_yaw = heading
		_height = xf.origin.y
		_speed = target.speed_mps
		_lean_prev = target.lean
		_lean_now = target.lean
		_clear = _clear_target
		_lead = 0.0
		_roll = 0.0
		_pitch = pitch
		_shake = 0.0
	_speed = lerpf(_speed, target.speed_mps, 1.0 - exp(-4.0 * dt))
	_yaw = lerp_angle(_yaw, heading, 1.0 - exp(-yaw_follow * dt))
	_height = lerpf(_height, xf.origin.y, 1.0 - exp(-height_follow * dt))
	_clear = lerpf(_clear, _clear_target, 1.0 - exp((-22.0 if _clear_target < _clear else -2.5) * dt))
	_lead = lerpf(_lead, clampf(-target._kappa * _speed, -1.2, 1.2) * lead_into_turn, 1.0 - exp(-4.0 * dt))
	_pitch = lerpf(_pitch, pitch, 1.0 - exp(-6.0 * dt))
	var is_bike: bool = target.spec.kind == VehicleSpec.Kind.BIKE

	if mode == FIRST_PERSON:
		_roll = lerpf(_roll, lean * (0.40 if is_bike else 0.7), 1.0 - exp(-14.0 * dt))
		var eye: Vector3 = target.spec.eye
		if is_bike: eye = eye.rotated(Vector3.BACK, -lean)
		var look: Basis = Basis(Vector3.UP, heading + _lead * 1.5) * Basis(Vector3.RIGHT, _pitch * 0.7 - deg_to_rad(target.spec.eye_down_deg)) * Basis(Vector3.BACK, -_roll)
		global_transform = Transform3D(look, xf * eye)
	else:
		_roll = lerpf(_roll, lean * (0.18 if is_bike else 0.0), 1.0 - exp(-6.0 * dt))
		var boom: Array[Vector3] = _boom(xf.origin, _yaw)
		var pos: Vector3 = boom[0].lerp(boom[1], _clear)
		var look2: Basis = Basis(Vector3.UP, _yaw + _lead) * Basis(Vector3.RIGHT, _pitch * 0.5 - deg_to_rad(look_down_deg)) * Basis(Vector3.BACK, -_roll)
		global_transform = Transform3D(look2, pos)

	var fast: float = smoothstep(0.0, 1.0, clampf(absf(_speed) * 3.6 / fov_speed_kmh, 0.0, 1.0))
	fov = lerpf(fov_slow, fov_fast, fast) + (fov_first_person_extra if mode == FIRST_PERSON else 0.0)
	_apply_shake(dt, fast)


func _apply_shake(dt: float, fast: float) -> void:
	_time += dt
	_shake *= exp(-6.0 * dt)
	if not shake_enabled: return
	var amount: float = _shake * 0.012 + fast * 0.0007
	rotate_object_local(Vector3.RIGHT, amount * sin(_time * 47.0) * cos(_time * 19.0))
	rotate_object_local(Vector3.BACK, amount * 0.6 * sin(_time * 38.0 + 1.3))
