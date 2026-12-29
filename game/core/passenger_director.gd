class_name PassengerDirector
extends Node
## Puts the ride's passenger on the kerb, walks them to the vehicle, seats them, and lets them off again.
## Movement always uses the real walk speed, so feet match the ground. Nobody teleports in view.
## A vehicle with a door (the car) has it opened before anybody passes and shut before the ride goes on.

const REACH_M := 0.35
const SEAT_TIME := 0.7
## Where the passenger stands to get in: left side of the vehicle, the kerb side in India.
const DOOR_OFFSET := {"auto": Vector3(-0.95, 0.0, 0.35), "bike": Vector3(-0.95, 0.0, 0.35), "car": Vector3(-1.15, 0.0, 1.22)}  ## car: behind the swing of the door
const RIDE_ANIM := {"auto": "sit_auto", "bike": "sit_bike", "car": "sit_car"}
const CAR_SEAT_TIME := 1.3   ## ducking under a roof takes longer than hopping on
const CAR_DUCK := 0.4        ## share of that time for bending down beside the car, or straightening up again

signal seated
signal left

var person: Person
var _vehicle: RideVehicle
var _path_goal := Vector3.ZERO
var _phase := 0  ## 0 none, 1 waiting, 2 walking to vehicle, 3 getting in, 4 riding, 5 getting out, 6 walking away
var _seat_from: Transform3D
var _blend := 0.0
var _kind := "auto"
var _ride_anim := "sit_auto"

func setup(vehicle: RideVehicle, kind: String) -> void:
	if not RIDE_ANIM.has(kind):
		push_error("PassengerDirector: unknown vehicle kind '%s'" % kind)
		return
	_vehicle = vehicle
	_kind = kind
	_ride_anim = RIDE_ANIM[kind]

func phase() -> int:
	return _phase

func show_waiting(stop: Dictionary, look_seed: int) -> void:
	clear()
	person = Person.new()
	add_child(person)
	person.setup(look_seed, "passenger")
	person.global_position = stop["kerb"]
	var to_road: Vector3 = stop["position"] - stop["kerb"]
	person.rotation.y = atan2(-to_road.x, -to_road.z)
	person.play("phone")
	_phase = 1

func notice_driver() -> void:
	if _phase == 1: person.play("wave")

func start_boarding() -> void:
	if person == null: return
	person.play("walk")
	_phase = 2

func start_leaving(kerb: Vector3) -> void:
	if person == null: return
	_path_goal = kerb
	_seat_from = person.global_transform
	person.leave_seat(self, _seat_from)
	_blend = 0.0
	if not _has_door(): person.play("idle")  # inside a car people stay bent until they are out
	_phase = 5

## After loading a saved ride that was already under way.
func seat_now(look_seed: int) -> void:
	clear()
	person = Person.new()
	add_child(person)
	person.setup(look_seed, "passenger")
	person.play(_ride_anim)
	person.sit_at(_vehicle.mount_point("SeatPassenger"))
	_phase = 4

func is_leaving() -> bool:
	return _phase == 5 or _phase == 6

func clear() -> void:
	if person != null: person.queue_free()
	person = null
	_phase = 0
	_swing_door(0.0)

func _door() -> Vector3:
	var p: Vector3 = _vehicle.global_transform * (DOOR_OFFSET[_kind] as Vector3)
	return p

func _has_door() -> bool:
	return _vehicle.visual != null and _vehicle.visual.has_door()

## Returns true once the door stands where it should. Vehicles without one never wait.
func _swing_door(goal: float) -> bool:
	if _vehicle == null or not _has_door(): return true
	_vehicle.visual.door_goal = goal
	return is_equal_approx(_vehicle.visual.door, goal)

func _physics_process(dt: float) -> void:
	match _phase:
		1:
			var d := _vehicle.global_position - person.global_position
			if d.length() < 30.0: _turn_to(d, dt)
		2:
			if _walk(_door(), dt):
				if not _has_door():
					_seat_from = person.global_transform
					_blend = 0.0
					person.play(_ride_anim)
					_phase = 3
				elif _swing_door(1.0):
					_seat_from = person.global_transform
					_blend = 0.0
					_phase = 3
				else: person.play("idle")
		3:
			var seat := _vehicle.mount_point("SeatPassenger")
			if _blend < 1.0:
				_blend = minf(_blend + dt / (CAR_SEAT_TIME if _has_door() else SEAT_TIME), 1.0)
				if _has_door(): _duck_in(seat)
				else: person.global_transform = _seat_from.orthonormalized().interpolate_with(_seated_at(seat), smoothstep(0.0, 1.0, _blend))
			if _blend >= 1.0:
				if person.get_parent() != seat: person.sit_at(seat)
				if not _swing_door(0.0): return
				_phase = 4
				seated.emit()
		5:
			if _blend <= 0.0 and not _swing_door(1.0): return
			_blend = minf(_blend + dt / (CAR_SEAT_TIME if _has_door() else SEAT_TIME), 1.0)
			var out := Transform3D(Basis(Vector3.UP, _vehicle.global_rotation.y), _door())
			out.origin.y = _path_goal.y
			if _has_door(): _climb_out(out)
			else: person.global_transform = _seat_from.orthonormalized().interpolate_with(out, smoothstep(0.0, 1.0, _blend))
			if _blend >= 1.0:
				person.play("walk")
				_phase = 6
				left.emit()
		6:
			var flat := person.global_position - _door()
			if Vector2(flat.x, flat.z).length() > 1.2: _swing_door(0.0)
			if _walk(_path_goal, dt):
				person.play("idle")
				_phase = 0
				_swing_door(0.0)

## Where the person's own origin is when the hips rest on the seat.
func _seated_at(seat: Node3D) -> Transform3D:
	var to := seat.global_transform.orthonormalized()
	to.origin -= to.basis * person.seat_point(_ride_anim)
	return to

## First sits down in the air beside the seat, facing forward, then slides in below the roof.
func _duck_in(seat: Node3D) -> void:
	var to := _seated_at(seat)
	var beside := Transform3D(to.basis, _beside(to))
	person.play(_ride_anim)
	if _blend < CAR_DUCK: person.global_transform = _seat_from.orthonormalized().interpolate_with(beside, smoothstep(0.0, 1.0, _blend / CAR_DUCK))
	else: person.global_transform = beside.interpolate_with(to, smoothstep(0.0, 1.0, (_blend - CAR_DUCK) / (1.0 - CAR_DUCK)))

func _climb_out(out: Transform3D) -> void:
	var from := _seat_from.orthonormalized()
	var beside := Transform3D(from.basis, _beside(from))
	if _blend < 1.0 - CAR_DUCK: person.global_transform = from.interpolate_with(beside, smoothstep(0.0, 1.0, _blend / (1.0 - CAR_DUCK)))
	else:
		person.play("idle")
		person.global_transform = beside.interpolate_with(out, smoothstep(0.0, 1.0, (_blend - 1.0 + CAR_DUCK) / CAR_DUCK))

## The seated pose moved straight out through the door opening, at the same height.
func _beside(at: Transform3D) -> Vector3:
	var side: Vector3 = _vehicle.global_transform.affine_inverse() * at.origin
	return _vehicle.global_transform * Vector3((DOOR_OFFSET[_kind] as Vector3).x, side.y, side.z)

func _turn_to(d: Vector3, dt: float) -> void:
	person.rotation.y = rotate_toward(person.rotation.y, atan2(-d.x, -d.z), 3.0 * dt)

func _walk(goal: Vector3, dt: float) -> bool:
	var d := goal - person.global_position
	var flat := Vector3(d.x, 0.0, d.z)
	if flat.length() < REACH_M: return true
	_turn_to(flat, dt * 2.0)
	var step := minf(Person.walk_speed() * dt, flat.length())
	person.global_position += flat.normalized() * step
	person.global_position.y = move_toward(person.global_position.y, goal.y, dt * 0.6)
	return false
