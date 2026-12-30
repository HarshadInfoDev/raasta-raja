class_name ChaseCamera
extends Camera3D
## The seven views of a RideVehicle, all in rendered (interpolated) time. A change of view glides instead of jumping.
## One finger on the road looks around in every view, two fingers change the distance; the view comes back by itself,
## except in FREE, where it stays where the player has put it.

const CHASE: int = 0
const FIRST_PERSON: int = 1        ## the driver's eyes
const COCKPIT: int = 2             ## further back in the cabin: dashboard, steering and windscreen frame
const BONNET: int = 3
const WIDE: int = 4
const CINEMATIC: int = 5
const FREE: int = 6
## The way the button goes through them, with the names of their icons and texts.
const ORDER: PackedInt32Array = [CHASE, WIDE, FIRST_PERSON, COCKPIT, BONNET, CINEMATIC, FREE]
const NAMES: Dictionary = {CHASE: "cam_chase", FIRST_PERSON: "cam_driver", COCKPIT: "cam_cockpit", BONNET: "cam_bonnet", WIDE: "cam_wide", CINEMATIC: "cam_cinematic", FREE: "cam_free"}
## Views from outside behind: share of the vehicle's own distance and height, degrees down, degrees of lens more.
const BEHIND: Dictionary = {CHASE: [1.0, 1.0, 7.0, 0.0], WIDE: [1.62, 1.42, 9.0, 5.0], FREE: [1.12, 1.0, 7.0, 0.0]}
## Film shots: yaw round the vehicle, metres, height, metres ahead that the lens looks at, lens, seconds.
const SHOTS: Array[Array] = [[26.0, 3.7, 0.75, 5.0, 46.0, 8.0], [-24.0, 4.2, 1.25, 6.0, 44.0, 8.0], [6.0, 8.5, 5.2, 7.0, 46.0, 9.0], [-68.0, 4.8, 1.05, 2.2, 44.0, 6.0], [68.0, 4.8, 1.2, 2.2, 44.0, 6.0],
	[152.0, 5.4, 0.95, 0.0, 40.0, 4.0]]
const FRONT_SHOT := 5              ## the driver cannot see the road in it: only on a straight road, and short
const GLIDE_S := 0.55
const LOOK_RATE := 150.0           ## degrees for a finger that crosses the height of the screen
const LOOK_BACK_AFTER := 1.3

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
@export_enum("Chase", "First person", "Cockpit", "Bonnet", "Wide", "Cinematic", "Free") var mode: int = CHASE:
	set(value):
		if value == mode: return
		var outside := not is_inside(mode) and mode != BONNET
		mode = value
		_look = Vector2.ZERO; _look_wait = 0.0
		if value == CINEMATIC: _shot = -1
		if target != null and not _snap and is_inside_tree():      # glide there from where the lens is now
			_from = target.get_global_transform_interpolated().affine_inverse() * global_transform
			_from_fov = fov
			_mix = 0.0
		if not outside: _clear = 1.0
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
@export_group("The player's wishes")
@export_range(0.7, 1.6) var zoom: float = 1.0      ## viewing distance, for the views from outside
@export_range(-10.0, 12.0) var fov_wish: float = 0.0

var _snap: bool = true
var _yaw: float = 0.0
var _height: float = 0.0
var _clear: float = 1.0          ## share of the boom that is free, smoothed
var _clear_target: float = 1.0
var _lead: float = 0.0
var _roll: float = 0.0
var _pitch: float = 0.0
var _speed: float = 0.0
var _pull: float = 0.0           ## m/s2, smoothed: the head nods when braking, the camera falls back when pulling away
var _lean_prev: float = 0.0
var _lean_now: float = 0.0
var _shake: float = 0.0
var _time: float = 0.0
var _probe: SphereShape3D
var _query := PhysicsShapeQueryParameters3D.new()
var _mix := 1.0
var _from := Transform3D.IDENTITY   ## where the glide began, seen from the vehicle
var _from_fov := 50.0
var _look := Vector2.ZERO           ## degrees the player has turned the view: right, down
var _look_wait := 0.0
var _looking := false
var _shot := -1
var _shot_left := 0.0
var _film: PackedFloat32Array = [0.0, 4.0, 1.5, 4.0, 48.0]   ## yaw, metres, height, ahead, lens: now, on the way to the shot
var _rng := RandomNumberGenerator.new()


static func is_inside(m: int) -> bool: return m == FIRST_PERSON or m == COCKPIT


func _init() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	process_priority = 100
	process_physics_priority = 100
	near = 0.08
	far = 600.0
	_probe = SphereShape3D.new()
	_query.shape = _probe
	_query.collision_mask = 1 | 2


## Jumps to the final pose on the next frame, with no swoop.
func snap() -> void:
	_snap = true


## The next view in the row.
func next_mode() -> int:
	return ORDER[(ORDER.find(mode) + 1) % ORDER.size()]


## A finger drags the view: shares of the screen height; pinch 1 = no change of distance.
func look_by(by: Vector2, pinch: float = 1.0) -> void:
	_looking = true
	_look_wait = LOOK_BACK_AFTER
	_look.x = wrapf(_look.x + by.x * LOOK_RATE, -180.0, 180.0) if not is_inside(mode) else clampf(_look.x + by.x * LOOK_RATE, -120.0, 120.0)
	_look.y = clampf(_look.y + by.y * LOOK_RATE * 0.7, -16.0 if not is_inside(mode) else -35.0, 55.0 if not is_inside(mode) else 40.0)
	zoom = clampf(zoom * pinch, 0.7, 1.6)


func look_released() -> void: _looking = false


## False while the lens is so near the driver's head that it would show the inside of it.
func sees_driver() -> bool:
	if target == null: return true
	return mode == BONNET or global_position.distance_to(target.get_global_transform_interpolated() * target.spec.eye) > (1.0 if not is_inside(mode) else 1.35)


func _on_bumped(strength: float) -> void:
	_shake = clampf(_shake + strength * 0.25, 0.0, 1.0)


func _on_collided(strength: float) -> void:
	_shake = clampf(_shake + strength * 0.30, 0.0, 1.0)


func _physics_process(_dt: float) -> void:
	if target == null: return
	_lean_prev = _lean_now
	_lean_now = target.lean
	if is_inside(mode) or mode == BONNET: return
	var arm: Array[Vector3] = _arm(target.global_position)
	_probe.radius = probe_radius
	_query.transform = Transform3D(Basis.IDENTITY, arm[0])
	_query.motion = arm[1] - arm[0]
	_query.exclude = [target.get_rid()]
	var free: PackedFloat32Array = get_world_3d().direct_space_state.cast_motion(_query)
	_clear_target = clampf(free[0], 0.12, 1.0) if free.size() > 0 else 1.0


## Start (above the roof line) and unobstructed end of the camera arm.
func _arm(at: Vector3) -> Array[Vector3]:
	var pivot: Vector3 = Vector3(at.x, _height + 1.35, at.z)
	if mode == CINEMATIC:
		var a := _yaw + deg_to_rad(_film[0] + _look.x)
		return [pivot, Vector3(at.x, _height + _film[2] + _look.y * 0.05, at.z) + Vector3(sin(a), 0.0, cos(a)) * _film[1] * lerpf(1.0, zoom, 0.5)]
	var k: Array = BEHIND.get(mode, BEHIND[CHASE])
	var dist: float = target.spec.camera_distance * float(k[0]) * zoom + clampf(absf(_speed) * 0.04, 0.0, 0.7) + clampf(_pull * 0.05, -0.22, 0.22)
	var up: float = target.spec.camera_height * float(k[1]) * lerpf(1.0, zoom, 0.6) - 1.35
	var elev := clampf(atan2(up, dist) + deg_to_rad(_look.y), deg_to_rad(-10.0), deg_to_rad(80.0))
	var far_out := Vector2(up, dist).length()
	var yaw := _yaw + deg_to_rad(_look.x)
	return [pivot, pivot + Vector3(sin(yaw) * cos(elev), sin(elev), cos(yaw) * cos(elev)) * far_out]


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
		_pull = 0.0
		_mix = 1.0
		if mode == CINEMATIC: _choose_shot(); _film = PackedFloat32Array(SHOTS[_shot].slice(0, 5))
	var before := _speed
	_speed = lerpf(_speed, target.speed_mps, 1.0 - exp(-4.0 * dt))
	if dt > 0.0: _pull = lerpf(_pull, clampf((_speed - before) / dt, -8.0, 5.0), 1.0 - exp(-5.0 * dt))
	_yaw = lerp_angle(_yaw, heading, 1.0 - exp(-yaw_follow * dt))
	_height = lerpf(_height, xf.origin.y, 1.0 - exp(-height_follow * dt))
	_clear = lerpf(_clear, _clear_target, 1.0 - exp((-22.0 if _clear_target < _clear else -2.5) * dt))
	_lead = lerpf(_lead, clampf(-target._kappa * _speed, -1.2, 1.2) * lead_into_turn, 1.0 - exp(-4.0 * dt))
	_pitch = lerpf(_pitch, pitch, 1.0 - exp(-6.0 * dt))
	if not _looking and mode != FREE and _look != Vector2.ZERO:
		_look_wait -= dt
		if _look_wait <= 0.0:
			_look *= exp(-5.0 * dt)
			if _look.length() < 0.05: _look = Vector2.ZERO
	var fast: float = smoothstep(0.0, 1.0, clampf(absf(_speed) * 3.6 / fov_speed_kmh, 0.0, 1.0))
	var lens := lerpf(fov_slow, fov_fast, fast)
	var pose: Transform3D
	if is_inside(mode) or mode == BONNET: pose = _mounted(xf, heading, lean, dt); lens += fov_first_person_extra + (5.0 if mode == COCKPIT else 0.0)
	elif mode == CINEMATIC: pose = _filmed(xf, dt); lens = _film[4] + fast * 4.0
	else: pose = _followed(xf, lean, dt); lens += float(BEHIND[mode][3])
	lens = clampf(lens + fov_wish, 28.0, 85.0)
	if _mix < 1.0:
		_mix = minf(_mix + dt / GLIDE_S, 1.0)
		var k := smoothstep(0.0, 1.0, _mix)
		var a := xf * _from
		pose = Transform3D(Basis(a.basis.get_rotation_quaternion().slerp(pose.basis.get_rotation_quaternion(), k)), a.origin.lerp(pose.origin, k))
		lens = lerpf(_from_fov, lens, k)
	global_transform = pose
	fov = lens
	_apply_shake(dt, fast)


## Eyes that are carried by the vehicle: driver, cockpit, bonnet.
func _mounted(xf: Transform3D, heading: float, lean: float, dt: float) -> Transform3D:
	var is_bike: bool = target.spec.kind == VehicleSpec.Kind.BIKE
	var eye: Vector3 = target.spec.eye
	var down: float = target.spec.eye_down_deg
	var share := 0.40 if is_bike else 0.7
	if mode == COCKPIT: eye = target.spec.cockpit_eye; down = target.spec.cockpit_down_deg
	elif mode == BONNET: eye = target.spec.bonnet_eye; down = target.spec.bonnet_down_deg; share = 0.55 if is_bike else 1.0
	_roll = lerpf(_roll, lean * share, 1.0 - exp(-14.0 * dt))
	if is_bike: eye = eye.rotated(Vector3.BACK, -lean)
	if mode != BONNET: eye += Vector3(0.0, -0.004 * absf(_pull), -0.010 * _pull * 0.5)
	var nod := deg_to_rad(clampf(_pull * 0.22, -1.5, 1.0)) if mode != BONNET else 0.0
	var look: Basis = Basis(Vector3.UP, heading + _lead * 1.5 - deg_to_rad(_look.x)) * Basis(Vector3.RIGHT, _pitch * 0.7 + nod - deg_to_rad(down + _look.y)) * Basis(Vector3.BACK, -_roll)
	return Transform3D(look, xf * eye)


func _followed(xf: Transform3D, lean: float, dt: float) -> Transform3D:
	_roll = lerpf(_roll, lean * (0.18 if target.spec.kind == VehicleSpec.Kind.BIKE else 0.0), 1.0 - exp(-6.0 * dt))
	var arm: Array[Vector3] = _arm(xf.origin)
	var down := deg_to_rad(float(BEHIND[mode][2]) - 7.0 + look_down_deg + _look.y)
	var look: Basis = Basis(Vector3.UP, _yaw + _lead + deg_to_rad(_look.x)) * Basis(Vector3.RIGHT, _pitch * 0.5 - down) * Basis(Vector3.BACK, -_roll)
	return Transform3D(look, arm[0].lerp(arm[1], _clear))


# --- Film ---

func _choose_shot() -> void:
	var fit: Array[int] = []
	for i in SHOTS.size():
		if i == _shot: continue
		if i == FRONT_SHOT and (absf(_speed) > 14.0 or absf(target._kappa) > 0.006): continue
		fit.append(i)
	_shot = fit[_rng.randi() % fit.size()]
	_shot_left = SHOTS[_shot][5]


## Travels in a curve round the vehicle from one shot to the next, never through it, and keeps drifting a little.
func _filmed(xf: Transform3D, dt: float) -> Transform3D:
	_shot_left -= dt
	if _shot < 0 or _shot_left <= 0.0 or (_shot == FRONT_SHOT and absf(target._kappa) > 0.012): _choose_shot()
	var want: Array = SHOTS[_shot]
	var k := 1.0 - exp(-1.5 * dt)
	for i in 5: _film[i] = lerpf(_film[i], float(want[i]) + (sin(_time * 0.35) * 5.0 if i == 0 else 0.0), k)
	var arm: Array[Vector3] = _arm(xf.origin)
	var at := arm[0].lerp(arm[1], _clear)
	var ahead := Vector3(-sin(_yaw), 0.0, -cos(_yaw)) * _film[3]
	var to := Vector3(xf.origin.x, _height + 1.15, xf.origin.z) + ahead
	return Transform3D(Basis.looking_at(to - at, Vector3.UP), at)


func _apply_shake(dt: float, fast: float) -> void:
	_time += dt
	_shake *= exp(-6.0 * dt)
	if not shake_enabled: return
	var amount: float = _shake * 0.012 + fast * 0.0007
	rotate_object_local(Vector3.RIGHT, amount * sin(_time * 47.0) * cos(_time * 19.0))
	rotate_object_local(Vector3.BACK, amount * 0.6 * sin(_time * 38.0 + 1.3))
