class_name PassengerDirector
extends Node
## Puts the ride's passenger on the kerb, walks them to the vehicle, lets them get on, and off again at the end.
## HumanAvatar does the climbing with its own clips; here is only when, where from and the door.
## Movement always uses the real walk speed, so feet match the ground. Nobody teleports in view.
## A vehicle with a door (the car) has it opened before anybody passes and shut before the ride goes on.

const REACH_M := 0.12
const RIDE_ANIM := {"auto": "sit_auto", "bike": "sit_bike", "car": "sit_car", "erick": "sit_auto"}

signal seated
signal left

var person: HumanAvatar
var _vehicle: RideVehicle
var _path_goal := Vector3.ZERO
var _phase := 0  ## 0 none, 1 waiting, 2 walking to vehicle, 3 getting on, 4 riding, 5 getting off, 6 walking away
var _kind := "auto"

func setup(vehicle: RideVehicle, kind: String) -> void:
	if not RIDE_ANIM.has(kind):
		push_error("PassengerDirector: unknown vehicle kind '%s'" % kind)
		return
	_vehicle = vehicle
	_kind = kind

func phase() -> int:
	return _phase

func show_waiting(stop: Dictionary, look_seed: int) -> void:
	_make(look_seed)
	person.global_position = stop["kerb"]
	var to_road: Vector3 = stop["position"] - stop["kerb"]
	person.rotation.y = atan2(-to_road.x, -to_road.z)
	person.play("phone")
	_phase = 1

func _make(look_seed: int) -> void:
	clear()
	person = HumanAvatar.new()
	add_child(person)
	person.setup(look_seed, "passenger")

func notice_driver() -> void:
	if _phase == 1: person.play("wave")

func start_boarding() -> void:
	if person == null: return
	person.play("walk")
	_phase = 2

func start_leaving(kerb: Vector3) -> void:
	if person == null: return
	_path_goal = kerb
	_phase = 5

## After loading a saved ride that was already under way.
func seat_now(look_seed: int) -> void:
	_make(look_seed)
	person.play(RIDE_ANIM[_kind])
	person.sit_at(_seat())
	_phase = 4

func is_leaving() -> bool:
	return _phase == 5 or _phase == 6

func clear() -> void:
	if person != null: person.queue_free()
	person = null
	_phase = 0
	_swing_door(0.0)

func _seat() -> Node3D:
	return _vehicle.mount_point("SeatPassenger")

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
			var at := person.board_from(_seat(), _kind)
			if not _walk(at.origin, dt): return
			if not _swing_door(1.0): person.play("idle"); return
			person.board(_seat(), _kind)
			_phase = 3
		3:
			if person.is_climbing() or not _swing_door(0.0): return
			_phase = 4
			seated.emit()
		5:
			if not _swing_door(1.0): return
			if person.get_parent() != self:
				if not person.is_climbing(): person.alight(self, _kind)
				return
			person.play("walk")
			_phase = 6
			left.emit()
		6:
			var flat := person.global_position - _seat().global_position
			if Vector2(flat.x, flat.z).length() > 1.7: _swing_door(0.0)
			if _walk(_path_goal, dt):
				person.play("idle")
				_phase = 0
				_swing_door(0.0)

func _turn_to(d: Vector3, dt: float) -> void:
	person.rotation.y = rotate_toward(person.rotation.y, atan2(-d.x, -d.z), 3.0 * dt)

func _walk(goal: Vector3, dt: float) -> bool:
	var d := goal - person.global_position
	var flat := Vector3(d.x, 0.0, d.z)
	if flat.length() < REACH_M: return true
	_turn_to(flat, dt * 2.0)
	var step := minf(HumanAvatar.walk_speed() * dt, flat.length())
	person.global_position += flat.normalized() * step
	person.global_position.y = move_toward(person.global_position.y, goal.y, dt * 0.6)
	return false
