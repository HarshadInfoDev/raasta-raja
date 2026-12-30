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
var _trace := 0.0
var want_cap := 9.0
var trail: PackedStringArray = []
var blocked_by := ""
var log_lines: PackedStringArray = []
var _reverse := 0.0

func begin(m: Node) -> void:
	main = m
	m.vehicle.input = input
	m.vehicle.collided.connect(func(s: float) -> void: hits += 1; hardest = maxf(hardest, s); log_lines.append("hit %.1f at %s" % [s, m.vehicle.global_position.snappedf(0.1)]))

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
	_trace += dt
	if _trace > 10.0:
		_trace = 0.0
		trail.append("%s v%.1f d%.0f %s" % [v.global_position.snappedf(0.1), v.speed_mps, v.global_position.distance_to(goal), blocked_by])
	var fwd := -v.global_basis.z
	# plan again only when lost, as a driver would; planning every second would push each lane change ahead for ever
	if _age > 12.0 or (_age > 1.0 and _off_route(v.global_position) > 5.0):
		_age = 0.0
		_route = main.world.graph.find_route(v.global_position, goal, fwd)
	var pos := v.global_position
	var ahead := clampf(2.6 + absf(v.speed_mps) * 0.42, 3.0, 7.0)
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
	want_cap = _corner_speed(bi)
	var to_goal := Vector2(goal.x - pos.x, goal.z - pos.z).length()
	var want := clampf(9.0 - absf(angle) * 9.0, 2.6, 9.0)
	want = minf(want, want_cap)
	if to_goal < 22.0: want = minf(want, maxf(0.0, (to_goal - 4.0) * 0.55))
	# give way to whatever stands in front, over the full width: a scooter at the side of the lane counts too
	var space := v.get_world_3d().direct_space_state
	blocked_by = ""
	for side: float in [0.0, -0.25, 0.25, -0.5, 0.5]:      # closer together than a bike is wide
		var from := pos + Vector3.UP * 0.6 + v.global_basis.x * side * (v.spec.hull_half_width_m * 2.0 + 0.2)
		var q := PhysicsRayQueryParameters3D.create(from + fwd * 1.5, from + fwd * (3.5 + v.speed_mps * 1.3), 0b11010)
		q.exclude = [v.get_rid()]
		var seen := space.intersect_ray(q)
		if not seen.is_empty(): want = 0.0; blocked_by = str(seen["collider"].name)
	_still = _still + dt if absf(v.speed_mps) < 0.3 and to_goal > 9.0 else 0.0
	if _still > 14.0:
		log_lines.append("stuck at %s heading %.0f lane %.1f m goal %.0f m blocked by '%s'" % [pos.snappedf(0.1), rad_to_deg(v.rotation.y), main.world.graph.nearest_lane(pos)["distance"], to_goal, blocked_by])
		_reverse = 1.6; _still = 0.0
	if _reverse > 0.0:
		_reverse -= dt
		input.throttle = 0.0; input.brake = 0.8; input.steer = -input.steer
		return
	input.throttle = clampf((want - v.speed_mps) * 0.5, 0.0, 1.0)
	input.brake = clampf((v.speed_mps - want) * 0.4, 0.0, 1.0) if v.speed_mps > 0.4 else 0.0

func _off_route(p: Vector3) -> float:
	var best := INF
	for q in _route: best = minf(best, Vector2(q.x - p.x, q.z - p.z).length())
	return best

## Slows down before a bend: speed for about 0.22 g sideways, plus room to brake.
func _corner_speed(from: int) -> float:
	var cap := 9.0
	var run := 0.0
	for i in range(maxi(from, 1), _route.size() - 1):
		run += _route[i].distance_to(_route[i - 1])
		if run > 26.0: break
		var a := _route[i] - _route[i - 1]
		var b := _route[i + 1] - _route[i]
		var bend := absf(Vector2(a.x, a.z).angle_to(Vector2(b.x, b.z)))
		if bend < 0.05: continue
		var radius := (a.length() + b.length()) * 0.5 / bend
		cap = minf(cap, sqrt(maxf(radius, 3.0) * 2.2 + 2.0 * 1.6 * maxf(run - 3.0, 0.0)))
	return maxf(cap, 2.2)
