extends TestCase
## Accidents in the real game: who comes, what happens, and that everything is as before in the end.
const St := IncidentDirector.Stage
var _m: Node
var _log := ""
var _events: Dictionary = {}

func _open(city := "sabarpur") -> void:
	for f in ["user://raasta_raja_save.json", "user://raasta_raja_save.json.bak"]:
		if FileAccess.file_exists(f): DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	_m = (load("res://core/main.tscn") as PackedScene).instantiate()
	_m.session_seed = 51; _m.city = city
	add_child(_m); await ticks(2); await _m.start("auto"); await ticks(60)
	_log = ""; _events.clear()
	var t0 := Engine.get_physics_frames()
	_m.incidents.stage_changed.connect(func(s: int, _i: Incident) -> void: _log += " %s@%.0f" % [St.keys()[s], (Engine.get_physics_frames() - t0) / 60.0])
	_m.incidents.speaks.connect(func(e: String, who: SceneActor) -> void: _events[e] = _events.get(e, 0) + 1; check(who != null, e + " without a speaker"))

func say(s: String) -> void: print("      ", s)

func _close() -> void:
	_m.queue_free(); await ticks(4)

## Somebody on the pavement near the vehicle; the vehicle is put beside them.
func _somebody() -> CrowdField.Walker:
	var c: CrowdField = _m.world.crowd; var best: CrowdField.Walker = null; var near := 1e9
	for k in c.walkers:
		if not k.out_now or k.state != CrowdField.State.WALK or k.party.members.size() > 1: continue
		var d := k.pos.distance_to(_m.vehicle.global_position)
		if d < near: near = d; best = k
	var l: Dictionary = _m.world.graph.nearest_lane(best.pos)
	_m.vehicle.teleport(Transform3D(Basis.looking_at(l.direction, Vector3.UP), (l.point as Vector3) - (l.direction as Vector3) * 2.0 + Vector3.UP * 0.05))
	await ticks(30)
	return best

func _until(done: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if done.call(): return true
		await get_tree().physics_frame
	return done.call()

func _all_normal(what: String) -> void:
	var held := 0
	for k in _m.world.crowd.walkers: held += int(k.state == CrowdField.State.SCENE)
	equal(held, 0, what + ": people still in the scene")
	var t: TrafficField = _m.world.traffic
	equal(t.slow_zone, Vector4.ZERO, what + ": slow zone")
	for a in t.agents: check(not a.hold, what + ": a vehicle is still held")
	check(not _m.vehicle.stalled, what + ": the player's engine runs")
	equal(_m.incidents.people.size() + _m.incidents.crew.size() + _m.incidents.victims.size(), 0, what + ": people left over")

func test_bump_makes_people_look_and_passes() -> void:
	await _open()
	var k := await _somebody()
	_m.incidents.report("object", k.pos.lerp(_m.vehicle.global_position, 0.7), 3.4)
	await ticks(60)
	var n: int = _m.incidents.people.size()
	check(n >= 1, "nobody looked")
	check(await _until(func() -> bool: return _m.incidents.stage == St.NONE, 45.0), "never ended:" + _log)
	check(_m.incidents.police == null and not _log.contains("CALLED"), "no police for a bump")
	_all_normal("bump"); say("bump:%s, %d people, %s" % [_log, n, _events]); await _close()

func test_crash_brings_the_police() -> void:
	await _open()
	var k := await _somebody(); var money: int = _m.rides.wallet.balance_paise + 0
	_m.rides.wallet.post(100000, "test"); money = _m.rides.wallet.balance_paise
	_m.incidents._speed_was = 4.0
	_m.incidents.report("person", k.pos, 4.0, k)
	equal(_m.incidents.incident.severity, 2, "severity")
	await ticks(200)
	check(_m.incidents.victims.size() == 1 and _m.incidents.victims[0].clip in ["lie", "sit_hurt", "sit_up"], "the victim is down and awake")
	check(await _until(func() -> bool: return _m.incidents.stage == St.ON_SCENE, 90.0), "the police never came:" + _log)
	check(_m.incidents.police != null and _m.incidents.police.global_position.distance_to(_m.incidents.incident.at) < 40.0, "police stands near the scene")
	check(await _until(func() -> bool: return _m.incidents.stage == St.NONE, 90.0), "never ended:" + _log)
	equal(_m.rides.wallet.balance_paise, money - _m.traffic_rules.rules.fine_accident_paise, "one fine")
	check(_events.has("police_arrive") and _events.has("police_ask") and _events.has("police_fine"), "police words %s" % _events)
	_all_normal("crash"); say("crash:%s %s" % [_log, _events]); await _close()

func test_serious_crash_brings_an_ambulance() -> void:
	await _open()
	var k := await _somebody()
	_m.incidents._speed_was = 9.0
	_m.incidents.report("person", k.pos, 9.0, k)
	equal(_m.incidents.incident.severity, 3, "severity"); check(_m.vehicle.stalled, "the engine has died")
	check(await _until(func() -> bool: return not _m.vehicle.stalled, 14.0), "the vehicle is repaired in time")
	## Those who were on the other side stay there and look; help may have to run from further along the street.
	await _until(func() -> bool: return _m.incidents.people.filter(func(a: SceneActor) -> bool: return a.pos.distance_to(_m.incidents.incident.at) < 9.0).size() >= 2, 14.0)
	var close := 0; var roles: Dictionary = {}
	for a: SceneActor in _m.incidents.people:
		roles[a.role] = roles.get(a.role, 0) + 1
		if a.pos.distance_to(_m.incidents.incident.at) < 9.0: close += 1
		for b: SceneActor in _m.incidents.people: check(a == b or a.pos.distance_to(b.pos) > 0.3, "two people in one place")
	say("then %d of %d stand close, roles %s" % [close, _m.incidents.people.size(), roles]); check(close >= 2, "nobody came near"); check(roles.has("helper") and roles.has("caller"), "nobody helps or phones: %s" % roles)
	check(await _until(func() -> bool: return _events.has("medic_arrive"), 110.0), "no ambulance:" + _log)
	check(await _until(func() -> bool: return _events.has("medic_go"), 60.0), "the person was never put into the ambulance: %s %s" % [_log, _events])
	check(not k.out_now, "the person has been driven away")
	check(await _until(func() -> bool: return _m.incidents.stage == St.NONE, 90.0), "never ended:" + _log)
	_all_normal("serious"); say("serious:%s %s" % [_log, _events]); await _close()

func test_leaving_costs_more() -> void:
	await _open()
	var k := await _somebody(); _m.rides.wallet.post(100000, "test"); var money: int = _m.rides.wallet.balance_paise
	_m.incidents._speed_was = 4.0; _m.incidents.report("person", k.pos, 4.0, k)
	await ticks(120)
	_m.vehicle.teleport(_m.world.spawn_transform() if _m.world.spawn_transform().origin.distance_to(k.pos) > 60.0 else _far(k.pos))
	await ticks(30)
	equal(_m.rides.wallet.balance_paise, money - _m.traffic_rules.rules.fine_left_scene_paise, "one fine for leaving")
	check(await _until(func() -> bool: return _m.incidents.stage == St.NONE, 170.0), "never ended:" + _log)
	equal(_m.rides.wallet.balance_paise, money - _m.traffic_rules.rules.fine_left_scene_paise, "still only one")
	_all_normal("left"); say("left:%s" % _log); await _close()

func _far(p: Vector3) -> Transform3D:
	for l: RoadGraph.Seg in _m.world.graph.lanes:
		var d := l.at(l.length * 0.5).distance_to(p)
		if d > 70.0 and d < 120.0 and l.length > 30.0: return Transform3D(Basis.looking_at(l.dir(l.length * 0.5), Vector3.UP), l.at(l.length * 0.5) + Vector3.UP * 0.05)
	return _m.world.spawn_transform()

func test_costs_nothing_without_an_incident() -> void:
	await _open()
	var t0 := Time.get_ticks_usec()
	for i in 1000: _m.incidents._physics_process(0.0166)
	var idle := (Time.get_ticks_usec() - t0) / 1000.0
	var k := await _somebody(); _m.incidents._speed_was = 9.0; _m.incidents.report("person", k.pos, 9.0, k)
	await _until(func() -> bool: return _m.incidents.stage == St.ON_SCENE, 110.0)
	_m.incidents.set_physics_process(false); var worst := 0; var sum := 0
	for i in 300:
		t0 = Time.get_ticks_usec(); _m.incidents.tick(0.0166); var us := Time.get_ticks_usec() - t0; worst = maxi(worst, us); sum += us
	say("idle %.1f us, during a scene %.0f us, worst %d us" % [idle, sum / 300.0, worst])
	check(idle < 5.0, "idle %.1f us" % idle); check(sum / 300.0 < 1000.0, "scene %.0f us" % (sum / 300.0))
	await _close()

## A real crash by driving, not a reported one: into the back of a standing vehicle at 30 km/h.
func test_driving_into_a_vehicle() -> void:
	await _open()
	var v: RideVehicle = _m.vehicle; var t: TrafficField = _m.world.traffic; var target: TrafficField.Agent = null
	for a in t.agents:
		if not a.seg.is_conn and a.s > 30.0 and a.seg.length - a.s > 12.0 and a.kind in ["car", "car_tall", "tempo", "auto"]: target = a; break
	check(target != null, "no vehicle to hit"); target.hold = true; target.v = 0.0
	v.teleport(Transform3D(target.xf.basis, target.xf.origin + target.xf.basis.z * 14.0 + Vector3.UP * 0.05)); await ticks(5)
	v.input = DriverInput.new(); v.input.throttle = 1.0; await ticks(30); v.linear_velocity = -target.xf.basis.z * 8.3
	var before := [0.0]; v.collided.connect(func(x: float) -> void: before.append(x))
	check(await _until(func() -> bool: return _m.incidents.stage != St.NONE, 4.0), "the crash was not noticed")
	if _m.incidents.incident == null: await _close(); return
	equal(_m.incidents.incident.kind, "vehicle", "what was hit"); check(_m.incidents.incident.severity >= 1, "severity %d" % _m.incidents.incident.severity)
	check(_m.incidents.damage != null and _m.incidents.damage.level > 0.0, "no damage to be seen")
	v.input.throttle = 0.0
	check(_m.incidents.incident.strength > 5.0, "30 km/h into a standing vehicle must be a real crash, not %.1f m/s" % _m.incidents.incident.strength)
	say("driven crash: %.1f m/s, severity %d, damage %.2f" % [_m.incidents.incident.strength, _m.incidents.incident.severity, _m.incidents.damage.level])
	check(await _until(func() -> bool: return _m.incidents.stage == St.NONE, 170.0), "never ended:" + _log)
	_all_normal("driven"); await _close()

## The same system in the real Ahmedabad.
func test_ahmedabad_too() -> void:
	await _open("ahmedabad")
	var k := await _somebody()
	_m.incidents._speed_was = 9.0; _m.incidents.report("person", k.pos, 9.0, k)
	check(await _until(func() -> bool: return _events.has("medic_go"), 150.0), "no rescue: %s %s" % [_log, _events])
	check(await _until(func() -> bool: return _m.incidents.stage == St.NONE, 90.0), "never ended:" + _log)
	_all_normal("ahmedabad"); say("ahmedabad:%s" % _log); await _close()
