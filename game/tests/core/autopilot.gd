class_name Autopilot
extends Node
## Test driver: follows the route by pure pursuit through the same DriverInput a player uses.
var main: Node
var input := DriverInput.new()
var goal := Vector3.INF
var worst_off_lane := 0.0
var hits := 0
var hardest := 0.0
var _route := PackedVector3Array()
var _age := 99.0
var _still := 0.0
var _reverse := 0.0

func begin(m: Node) -> void:
	main = m
	m.vehicle.input = input
	m.vehicle.collided.connect(func(s: float) -> void: hits += 1; hardest = maxf(hardest, s))

func set_goal(p: Vector3) -> void:
	goal = p
	_age = 99.0

func _physics_process(dt: float) -> void:
	if main == null: return
	var v: RideVehicle = main.vehicle
	if goal == Vector3.INF:
		input.throttle = 0.0; input.steer = 0.0
		input.brake = 0.7 if v.speed_mps > 0.3 else 0.0
		return
	_age += dt
	var fwd := -v.global_basis.z
	if _age > 1.0:
		_age = 0.0
		_route = main.world.graph.find_route(v.global_position, goal, fwd)
	var pos := v.global_position
	var ahead := clampf(3.5 + absf(v.speed_mps) * 0.7, 4.0, 11.0)
	var aim := goal
	var best := INF
	var bi := 0
	for i in _route.size():
		var d := Vector2(_route[i].x - pos.x, _route[i].z - pos.z).length()
		if d < best: best = d; bi = i
	var acc := 0.0
	for i in range(bi, _route.size() - 1):
		acc += _route[i].distance_to(_route[i + 1])
		if acc > ahead: aim = _route[i + 1]; break
	var local := v.global_transform.affine_inverse() * aim
	var angle := atan2(local.x, -local.z)
	input.steer = clampf(angle * 1.9, -1.0, 1.0)
	var to_goal := Vector2(goal.x - pos.x, goal.z - pos.z).length()
	var want := clampf(9.0 - absf(angle) * 9.0, 2.6, 9.0)
	if to_goal < 22.0: want = minf(want, maxf(0.0, (to_goal - 4.0) * 0.55))
	# give way to whatever stands in front
	var space := v.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.6 + fwd * 1.5, pos + Vector3.UP * 0.6 + fwd * (3.5 + v.speed_mps * 1.3), 0b11010)
	q.exclude = [v.get_rid()]
	if not space.intersect_ray(q).is_empty(): want = 0.0
	_still = _still + dt if absf(v.speed_mps) < 0.3 and to_goal > 9.0 else 0.0
	if _still > 14.0: _reverse = 1.6; _still = 0.0
	if _reverse > 0.0:
		_reverse -= dt
		input.throttle = 0.0; input.brake = 0.8; input.steer = -input.steer
		return
	input.throttle = clampf((want - v.speed_mps) * 0.5, 0.0, 1.0)
	input.brake = clampf((v.speed_mps - want) * 0.4, 0.0, 1.0) if v.speed_mps > 0.4 else 0.0
