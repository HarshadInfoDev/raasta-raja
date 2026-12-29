class_name PassengerDirector
extends Node
## Puts the ride's passenger on the kerb, walks them to the vehicle, seats them, and lets them off again.
## Movement always uses the real walk speed, so feet match the ground. Nobody teleports in view.

const REACH_M := 0.35
const DOOR_OFFSET := Vector3(-0.95, 0.0, 0.35)  ## left side of the vehicle, the kerb side in India
const SEAT_TIME := 0.7

signal seated
signal left

var person: Person
var _vehicle: RideVehicle
var _path_goal := Vector3.ZERO
var _phase := 0  ## 0 none, 1 waiting, 2 walking to vehicle, 3 getting in, 4 riding, 5 getting out, 6 walking away
var _seat_from: Transform3D
var _blend := 0.0
var _ride_anim := "sit_auto"

func setup(vehicle: RideVehicle, is_bike: bool) -> void:
	_vehicle = vehicle
	_ride_anim = "sit_bike" if is_bike else "sit_auto"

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
	person.play("idle")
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

func _door() -> Vector3:
	var p := _vehicle.global_transform * DOOR_OFFSET
	return p

func _physics_process(dt: float) -> void:
	match _phase:
		1:
			var d := _vehicle.global_position - person.global_position
			if d.length() < 30.0: _turn_to(d, dt)
		2:
			if _walk(_door(), dt):
				_seat_from = person.global_transform
				_blend = 0.0
				person.play(_ride_anim)
				_phase = 3
		3:
			_blend = minf(_blend + dt / SEAT_TIME, 1.0)
			var seat := _vehicle.mount_point("SeatPassenger")
			if _blend >= 1.0:
				person.sit_at(seat)
				_phase = 4
				seated.emit()
			else:
				var to := seat.global_transform.orthonormalized()
				to.origin -= to.basis * person.seat_point(_ride_anim)
				person.global_transform = _seat_from.orthonormalized().interpolate_with(to, smoothstep(0.0, 1.0, _blend))
		5:
			_blend = minf(_blend + dt / SEAT_TIME, 1.0)
			var out := Transform3D(Basis(Vector3.UP, _vehicle.global_rotation.y), _door())
			out.origin.y = _path_goal.y
			person.global_transform = _seat_from.orthonormalized().interpolate_with(out, smoothstep(0.0, 1.0, _blend))
			if _blend >= 1.0:
				person.play("walk")
				_phase = 6
				left.emit()
		6:
			if _walk(_path_goal, dt):
				person.play("idle")
				_phase = 0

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
