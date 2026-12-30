extends TestCase
## Over both bridges and along the far bank with real physics, traffic and people; and an accident up on a bridge.
const St := IncidentDirector.Stage
var main: Node

func _begin() -> void:
	for f in ["user://raasta_raja_save.json", "user://raasta_raja_save.json.bak"]:
		if FileAccess.file_exists(f): DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	main = (load("res://core/main.tscn") as PackedScene).instantiate()
	main.session_seed = 61; main.city = "ahmedabad"
	add_child(main)
	await ticks(2)

func _spot(road: String, at: float, dir: float) -> Dictionary:
	var loc: Array = main.world.layout.locate(road, at); var e: RoadLayout.Edge = loc[0]; var d := e.dir(loc[1]) * dir; var c := e.at(loc[1])
	return main.world.graph.nearest_lane(Vector3(c.x, 0, c.y), Vector3(d.x, 0, d.y))

func _put(l: Dictionary) -> void:
	main.vehicle.teleport(Transform3D(Basis.looking_at(l.direction, Vector3.UP), (l.point as Vector3) + Vector3.UP * 0.1))

func _end() -> void:
	main.queue_free()
	await ticks(3)

func test_round_trip_over_the_river() -> void:
	for kind in ["auto", "bike", "car", "erick"]:
		await _begin(); await main.start(kind)
		_put(_spot("nehru", 120.0, 1.0)); await ticks(40)
		var pilot := Autopilot.new(); add_child(pilot); pilot.begin(main)
		var goals := [_spot("riverfront_east", 240.0, 1.0).point, _spot("ellis", 120.0, -1.0).point]
		var high := 0.0; var gap := 0.0; var t := 0; var took: Array = []
		for g: Vector3 in goals:
			pilot.set_goal(g); var t0 := t
			while t - t0 < 60 * (200 if kind != "erick" else 330):
				await get_tree().physics_frame
				t += 1
				var p: Vector3 = main.vehicle.global_position
				high = maxf(high, p.y); gap = maxf(gap, absf(p.y - main.world.layout.lift3(p)))
				if Vector2(p.x - g.x, p.z - g.z).length() < 9.0: break
			took.append((t - t0) / 60)
			check(Vector2(main.vehicle.global_position.x - g.x, main.vehicle.global_position.z - g.z).length() < 9.0, "%s did not get to %s, is at %s" % [kind, g, main.vehicle.global_position])
		print("      %s: seconds %s, highest %.2f m, off the road by %.2f m at most, hits %d hardest %.1f" % [kind, took, high, gap, pilot.hits, pilot.hardest])
		check(high > 1.9 and high < 2.6, "went over the top at %.2f m" % high)
		check(gap < 0.45, "wheels stay on the road: %.2f m" % gap)
		check(pilot.hardest < 6.0 and not main.vehicle.is_overturned(), "no crash")
		pilot.queue_free()
		await _end()

func test_parapet_holds() -> void:
	await _begin(); await main.start("car")
	var l := _spot("nehru_bridge", 150.0, 1.0); var dir: Vector3 = l.direction
	main.vehicle.teleport(Transform3D(Basis.looking_at(dir.rotated(Vector3.UP, 0.7), Vector3.UP), (l.point as Vector3) + Vector3.UP * 0.1))
	main.hud.controls.set_process(false); main.hud.controls.set_physics_process(false)
	main.vehicle.input.throttle = 1.0
	for i in 420:
		main.vehicle.input.throttle = 1.0; main.vehicle.input.brake = 0.0
		await get_tree().physics_frame
	var p: Vector3 = main.vehicle.global_position; var o := main.world.layout.locate("nehru_bridge", 150.0)[0] as RoadLayout.Edge
	check(absf((Vector2(p.x, p.z) - o.at(0.0)).cross(o.dir(1.0))) < o.half + o.pavement and p.y > 1.0, "still on the bridge at %s" % p)
	await _end()

func test_accident_on_a_bridge() -> void:
	await _begin(); await main.start("auto")
	_put(_spot("nehru_bridge", 150.0, 1.0)); await ticks(200)
	var c: CrowdField = main.world.crowd; var k: CrowdField.Walker = null; var near := 1e9
	for w in c.walkers:
		if not w.out_now or w.state != CrowdField.State.WALK or main.world.layout.lift3(w.pos) < 1.5: continue
		var d := w.pos.distance_to(main.vehicle.global_position)
		if d < near: near = d; k = w
	check(k != null, "somebody walks on the bridge")
	if k == null: await _end(); return
	check(k.pos.y > 1.9, "up on the deck, at %.2f m" % k.pos.y)
	var l: Dictionary = main.world.graph.nearest_lane(k.pos)
	main.vehicle.teleport(Transform3D(Basis.looking_at(l.direction, Vector3.UP), (l.point as Vector3) - (l.direction as Vector3) * 2.0 + Vector3.UP * 0.05)); await ticks(30)
	var log_ := [""]; var low := [""]
	main.incidents.stage_changed.connect(func(s: int, _i: Incident) -> void: log_[0] += " %s" % St.keys()[s])
	main.incidents._speed_was = 9.0; main.incidents.report("person", k.pos, 9.0, k)
	var saw := {}
	for i in 60 * 260:
		await get_tree().physics_frame
		var inc: IncidentDirector = main.incidents
		for a: SceneActor in inc.people + inc.crew + inc.victims:
			var up: float = main.world.layout.lift3(a.pos)
			if a.ride == null and absf(a.pos.y - up) > 0.75 and low[0] == "": low[0] = "%s at %s, the deck is at %.2f" % [a.role, a.pos, up]
		for v: Node3D in [inc.police, inc.ambulance]:
			if v == null: continue
			saw[v.name] = true
			if absf(v.global_position.y - main.world.layout.lift3(v.global_position)) > 0.4 and low[0] == "": low[0] = "%s at %s" % [v.name, v.global_position]
		if inc.stage == St.NONE and i > 600: break
	print("      on the bridge:", log_[0], " ", saw.keys())
	equal(low[0], "", "everybody stands on the deck")
	equal(main.incidents.stage, St.NONE, "it ends:" + log_[0])
	check(saw.size() == 2, "police and ambulance came: %s" % [saw.keys()])
	await _end()
