extends TestCase
## The light police pursuit in the real city: joins unseen, never touches, always ends.
var _m: Node
var _ends: Array = []
var _fines: Array = []


func _open(day := 61) -> void:
	for f in ["user://raasta_raja_save.json", "user://raasta_raja_save.json.bak"]:
		if FileAccess.file_exists(f): DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	_m = (load("res://core/main.tscn") as PackedScene).instantiate()
	_m.session_seed = day
	_m.city = "sabarpur"
	add_child(_m)
	await ticks(2)
	await _m.start("auto")
	await ticks(60)
	_ends.clear()
	_fines.clear()
	_m.chase.ended.connect(func(how: String) -> void: _ends.append(how))
	_m.traffic_rules.memo_issued.connect(func(m: Memo) -> void: _fines.append([m.kind, m.fine_paise]))


func _close() -> void:
	_m.queue_free()
	await ticks(4)


func _until(done: Callable, seconds: float, each := Callable()) -> bool:
	for i in int(seconds * 60.0):
		if done.call(): return true
		if each.is_valid(): each.call()
		await get_tree().physics_frame
	return done.call()


func test_three_memos_bring_the_police_and_stopping_ends_it() -> void:
	await _open()
	var c: PoliceChase = _m.chase
	for i in 2: _m.traffic_rules.fine(Memo.SPEEDING, 100)
	await ticks(10)
	check(c._wanted <= 0.0 and not c.active, "two memos are not enough")
	_m.traffic_rules.fine(Memo.SIGNAL_JUMP, 100)
	check(c._wanted > 0.0, "the third one is")
	var seen := [false]
	c.began.connect(func() -> void: seen[0] = c._seen(c.car.global_position))
	check(await _until(func() -> bool: return c.active, 45.0), "no police car came")
	if not c.active:
		await _close()
		return
	check(not seen[0], "it did not appear in view")
	check(_m.world.traffic.sirens.has(c.car.siren) and c.car.siren.on, "siren on, traffic gives way")
	var near := [1e9]
	var car := c.car
	check(await _until(func() -> bool: return not _ends.is_empty(), 70.0, func() -> void:
		near[0] = minf(near[0], car.global_position.distance_to(_m.vehicle.global_position))), "never ended")
	equal(_ends, ["stopped"], "the player stood still")
	check(near[0] > 5.0, "came as near as %.1f m" % near[0])
	await ticks(200)
	equal(_fines[-1], [Memo.CHASE, RideRules.new().fine_chase_paise], "fine")
	await ticks(60 * 5)
	var from: Vector3 = _m.vehicle.global_position
	var pilot := Autopilot.new()
	add_child(pilot)
	pilot.begin(_m)
	pilot.set_goal(_m.world.random_stop(_far_dice(), from, 200.0, 400.0).position)
	check(await _until(func() -> bool: return _m.vehicle.global_position.distance_to(from) > 60.0, 60.0), "the player is held up")
	await _until(func() -> bool: return c._leaving == null, 90.0)
	check(c._leaving == null and _m.world.traffic.sirens.is_empty(), "the police car went home")
	pilot.queue_free()
	await _close()


func _far_dice() -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = 4
	return r


func test_follows_without_touching_and_gives_up() -> void:
	await _open(62)
	var c: PoliceChase = _m.chase
	var pilot := Autopilot.new()
	add_child(pilot)
	pilot.begin(_m)
	var dice := _far_dice()
	pilot.set_goal(_m.world.random_stop(dice, _m.vehicle.global_position, 200.0, 500.0).position)
	await ticks(120)
	c.want()
	check(await _until(func() -> bool: return c.active, 45.0), "no police car came")
	c.set_physics_process(false)
	var hits := [0]
	_m.vehicle.collided.connect(func(_s: float) -> void: if c.car != null and c.car.global_position.distance_to(_m.vehicle.global_position) < 6.0: hits[0] += 1)
	var began := Engine.get_physics_frames()
	var facts := {"near": 1e9, "sum": 0.0, "n": 0, "jump": 0.0, "last": Vector3.INF, "cost": 0}
	var ended := await _until(func() -> bool: return not _ends.is_empty(), 75.0, func() -> void:
		if pilot.goal == Vector3.INF or _m.vehicle.global_position.distance_to(pilot.goal) < 30.0:
			pilot.set_goal(_m.world.random_stop(dice, _m.vehicle.global_position, 200.0, 500.0).position)
		var from := Time.get_ticks_usec()
		c.tick(1.0 / 60.0)
		facts.cost += Time.get_ticks_usec() - from
		c._still = 0.0              # red lights on the way do not count here
		if c.car == null: return
		var p: Vector3 = c.car.global_position
		var d := p.distance_to(_m.vehicle.global_position)
		facts.near = minf(facts.near, d)
		facts.sum += d
		facts.n += 1
		if facts.last != Vector3.INF: facts.jump = maxf(facts.jump, p.distance_to(facts.last))
		facts.last = p)
	check(ended, "never ended")
	var lasted := (Engine.get_physics_frames() - began) / 60.0
	var ms: float = facts.cost / 1000.0 / maxi(facts.n, 1)
	print("      %s after %.0f s, nearest %.1f m, on average %.0f m behind, longest step %.2f m, %.2f ms of script" % [_ends, lasted, facts.near, facts.sum / maxi(facts.n, 1), facts.jump, ms])
	check(ms < 1.0, "%.2f ms a tick" % ms)
	c.set_physics_process(true)
	check(lasted <= PoliceChase.MAX_S + 1.0, "at most a minute, was %.0f s" % lasted)
	equal(hits[0], 0, "touched the player")
	check(facts.near > 5.0, "%.1f m near" % facts.near)
	check(facts.jump < 0.9, "the police car jumped %.1f m" % facts.jump)
	pilot.queue_free()
	await _close()


func test_getting_away_costs_more() -> void:
	await _open(63)
	var c: PoliceChase = _m.chase
	c.want()
	check(await _until(func() -> bool: return c.active, 45.0), "no police car came")
	if c.active:
		var far: Vector3 = _m.vehicle.global_position
		for lane: RoadGraph.Seg in _m.world.graph.lanes: if lane.length > 40.0 and lane.at(20.0).distance_to(c.car.global_position) > far.distance_to(c.car.global_position): far = lane.at(20.0)
		var start := far
		_m.vehicle.teleport(Transform3D(Basis.IDENTITY, start + Vector3.UP * 0.2))
		check(await _until(func() -> bool: return not _ends.is_empty(), 30.0, func() -> void:
			_m.vehicle.speed_mps = 5.0
			c._still = 0.0), "never ended")
		equal(_ends, ["escaped"], "far away for long enough")
		await ticks(200)
		equal(_fines[-1], [Memo.ESCAPED, RideRules.new().fine_escaped_paise], "the memo comes all the same, and is higher")
		check(RideRules.new().fine_escaped_paise > RideRules.new().fine_chase_paise, "higher")
	await _close()


func test_leaving_an_accident_brings_them_too() -> void:
	await _open(64)
	var c: PoliceChase = _m.chase
	_m.traffic_rules.fine(Memo.LEFT_SCENE, 100)
	check(c._wanted <= 0.0, "not when the police know nothing")
	_m.incidents.report("object", _m.vehicle.global_position, 6.0)
	check(await _until(func() -> bool: return _m.incidents.stage >= IncidentDirector.Stage.CALLED, 20.0), "somebody rings the police")
	_m.traffic_rules.fine(Memo.LEFT_SCENE, 100)
	check(c._wanted > 0.0 or c.active, "now they come")
	await _close()
