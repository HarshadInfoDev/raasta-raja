class_name IncidentDirector
extends Node
## Lets the street react to a collision of the player: people stop, gasp, gather, film, phone and help; traffic slows
## and squeezes past; police and, when somebody is hurt, an ambulance come through the traffic; then all goes back to
## normal. Never graphic: whoever falls stays awake and is helped.
## Costs nothing while nothing happens. One scene at a time; a second crash close by makes the present one worse.

signal stage_changed(stage: Stage, incident: Incident)
signal speaks(event: String, who: SceneActor)      ## for the voices
signal hit(kind: String, strength: float, at: Vector3)   ## for the sounds

enum Stage {NONE, IMPACT, REACTION, CALLED, RESPONSE, ON_SCENE, CLEARING, OVER}

const HEAR_M := 38.0
const HELP_M := 65.0                               ## how far somebody runs to help when nobody else is there
const LEAVE_M := 55.0
const REPAIR_S := 10.0
const MAX_S := 160.0
const EMERGENCY_FROM := Vector2(110.0, 240.0)      ## metres from the scene where help starts out

var stage := Stage.NONE
var incident: Incident
var people: Array[SceneActor] = []
var victims: Array[SceneActor] = []
var crew: Array[SceneActor] = []                   ## officers and paramedics
var police: EmergencyVehicle
var ambulance: EmergencyVehicle
var damage: Node                                   ## DamageLook, when that part exists
var sounds: IncidentSounds
var low := false                                   ## a slow phone: fewer people, no lights
var rng := RandomNumberGenerator.new()

var _main: Node
var _world: CityWorld
var _vehicle: RideVehicle
var _speed_was := 0.0
var _t := 0.0                                      ## seconds in this stage
var _repair := 0.0
var _said := {}
var _marks: Array[TrafficField.Obstacle] = []
var _props: Array[Node3D] = []
var _going: Array[EmergencyVehicle] = []           ## on their way home
var _wanted: Array[String] = []                    ## vehicles still to be sent
var _best: Array = []                              ## [route metres, start, heading] found so far
var _tries := 0
var _stretcher: Node3D
var _stretcher_way: Array[Vector3] = []
var _stretcher_done := Callable()
var _medics_done := true
var _police_done := true


func bind(main: Node) -> void:
	_main = main; _world = main.world; _vehicle = main.vehicle
	_vehicle.collided.connect(_on_collided)
	speaks.connect(_voice)
	sounds = IncidentSounds.new(); add_child(sounds); sounds.bind(self)
	_world.crowd.touched.connect(_on_touched)
	for c in ProjectSettings.get_global_class_list():
		if c["class"] == &"DamageLook": damage = (load(c.path) as GDScript).new(); add_child(damage); damage.call("bind", _vehicle)


# ---- something happened ----

func _on_collided(strength: float) -> void:
	var front := _vehicle.global_position; var best: TrafficField.Agent = null; var near := 25.0
	for a in _world.traffic.agents:
		var d := a.xf.origin.distance_squared_to(front) - a.length * a.length * 0.25
		if d < near and d < 9.0: near = d; best = a
	report("vehicle" if best != null else "object", _contact(best), strength, null, best)


func _contact(a: TrafficField.Agent) -> Vector3:
	if a == null: return _vehicle.global_position - _vehicle.global_basis.z * 1.3
	return _vehicle.global_position.lerp(a.xf.origin, 0.5)


func _on_touched(k: CrowdField.Walker) -> void:
	if k.state == CrowdField.State.SCENE:
		## Already in a scene and in the way again: a step aside is enough.
		return
	report("person", k.pos, absf(_vehicle.speed_mps), k)


## Everything starts here; tests call it too.
func report(kind: String, at: Vector3, strength: float, who: CrowdField.Walker = null, other: TrafficField.Agent = null) -> void:
	var v := maxf(_speed_was, absf(_vehicle.speed_mps))
	var grade := Incident.grade(kind, strength, v if kind == "person" else strength)
	hit.emit(kind, strength, at)
	if damage != null and strength > 1.2: damage.call("add", _vehicle.to_local(at + Vector3.UP * 0.7), strength if kind != "person" else strength * 0.25)
	if kind == "person": _vehicle.linear_velocity *= 0.72
	if grade == 0: return
	if stage != Stage.NONE and incident != null:
		if at.distance_to(incident.at) > 40.0: return      # one scene at a time
		incident.severity = maxi(incident.severity, grade)
		if who != null: _fall(who, v)
		if other != null and incident.agent == null: incident.agent = other; other.hold = true
		if incident.severity >= 2: _call_for_help()
		return
	var lane := _world.graph.nearest_lane(at, -_vehicle.global_basis.z)
	if lane.is_empty(): return
	var i := Incident.new(); incident = i
	i.kind = kind; i.at = at; i.strength = strength; i.speed = v; i.severity = grade; i.agent = other
	i.limit = lane.limit_mps; i.dir = lane.direction; i.lane_point = lane.point; i.left = Vector3(i.dir.z, 0.0, -i.dir.x)
	var seg: RoadGraph.Seg = lane.lane
	if seg.edge != null: i.kerb = seg.edge.lane_w * (seg.index + 0.5) + seg.edge.shoulder; i.lane_right = seg.edge.lane_w * 0.5
	i.layout = _world.layout
	if seg.edge != null and seg.edge.deck: i.room = seg.edge.pavement - 0.35
	i.at_fault = kind == "person" or v > i.limit * 1.08 or strength > 7.0
	people.clear(); victims.clear(); crew.clear(); _said.clear(); _wanted.clear(); _best.clear(); _tries = 0
	_medics_done = true; _police_done = true
	_enter(Stage.IMPACT)
	if other != null: other.hold = true
	_world.traffic.slow_zone = Vector4(at.x, at.z, 26.0, 3.2)
	if who != null: _fall(who, v)
	if grade >= 2: _call_for_help()
	if grade >= 3: _vehicle.stalled = true; _repair = REPAIR_S


func _call_for_help() -> void:
	for k: String in ["police"] + (["ambulance"] if incident.severity >= 3 and not victims.is_empty() else []):
		var have := police != null if k == "police" else ambulance != null
		if have or _wanted.has(k): continue
		_wanted.append(k)
		ResourceLoader.load_threaded_request(EmergencyVehicle.KINDS[k].model) if ResourceLoader.exists(EmergencyVehicle.KINDS[k].model) else null


func _enter(s: Stage) -> void:
	stage = s; _t = 0.0
	_mind_the_mood()
	stage_changed.emit(s, incident)


## Jokes stop while somebody is hurt. Bent metal alone may be laughed at.
func _mind_the_mood() -> void:
	if _main.get("voices") != null: _main.voices.serious = stage != Stage.OVER and incident.severity >= 2 and not victims.is_empty()


# ---- every tick ----

func _physics_process(dt: float) -> void:
	if _vehicle == null: return
	if stage == Stage.NONE and _going.is_empty(): _speed_was = absf(_vehicle.speed_mps); return
	tick(dt)
	_speed_was = absf(_vehicle.speed_mps)


func tick(dt: float) -> void:
	for i in range(_going.size() - 1, -1, -1):
		var e := _going[i]; e.tick(dt)
		if e.on_scene or not _seen(e.global_position) and e.global_position.distance_to(_vehicle.global_position) > 60.0: _going.remove_at(i); _forget(e)
	if stage == Stage.NONE: return
	_t += dt; incident.age += dt
	if _repair > 0.0:
		if ceilf(_repair) != ceilf(_repair - dt) and int(ceilf(_repair)) % 5 == 0: _toast("INCIDENT_REPAIR", {"s": int(ceilf(_repair))})
		_repair -= dt
		if _repair <= 0.0: _vehicle.stalled = false
	for a in people: a.tick(dt)
	for a in victims: a.tick(dt)
	for a in crew: a.tick(dt)
	for e: EmergencyVehicle in [police, ambulance]: if e != null: e.tick(dt)
	_move_stretcher(dt)
	var far := _vehicle.global_position.distance_to(incident.at)
	if incident.severity >= 2 and not incident.judged and not incident.player_left and far > LEAVE_M: _left_scene()
	if incident.age > MAX_S or far > 170.0: _finish(); return
	match stage:
		Stage.IMPACT:
			if _t > 0.25: _gather(); _enter(Stage.REACTION)
		Stage.REACTION:
			_keep_going()
			if incident.severity >= 2:
				if _t > 4.0: _enter(Stage.CALLED)
			elif _t > 11.0: _clear()
		Stage.CALLED:
			_keep_going()
			if _t > (3.0 if incident.severity >= 3 else 5.0): _enter(Stage.RESPONSE); _toast("INCIDENT_AMBULANCE_COMING" if _wanted.has("ambulance") else "INCIDENT_POLICE_COMING", {})
		Stage.RESPONSE, Stage.ON_SCENE:
			_keep_going()
			_send()
			if stage == Stage.ON_SCENE and _wanted.is_empty() and _police_done and _medics_done and _t > 6.0: _clear()
			elif stage == Stage.RESPONSE and _t > 75.0: _clear()      # nobody could get through
		Stage.CLEARING:
			if _t > 14.0 or people.is_empty() and crew.is_empty() and victims.is_empty(): _finish()


func _seen(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(p) < 130.0 and cam.is_position_in_frustum(p + Vector3.UP)


## Lines go to the voice system; while it is serious nobody jokes.
func _voice(event: String, who: SceneActor) -> void:
	var v: Object = _main.get("voices")
	if v == null: return
	v.happen(event, VoicePerson.of_walker(who.walker) if who.walker != null else VoicePerson.of_avatar("police" if who.role == "officer" else "medic", who.body, who.body.look_id))


func _toast(key: String, args: Dictionary) -> void:
	if _main.get("hud") != null: _main.hud.show_toast(key, args)


# ---- the people ----

func _fall(k: CrowdField.Walker, v: float) -> void:
	var g := k.party
	_world.crowd.take(g)
	_borrow(k)
	var a := SceneActor.of_walker(k, _world.crowd, "victim"); victims.append(a)
	if incident.room < INF: a.firm = incident.firm
	_mind_the_mood()
	var aside := (_vehicle.global_transform.affine_inverse() * k.pos).x
	var away := _vehicle.global_basis.x * (1.0 if aside >= 0.0 else -1.0)
	var hurt := Incident.grade("person", v, v)
	if hurt == 1: a.stumble().act("argue", 5.0)
	else:
		a.fall(away)
		if hurt == 2: a.act("lie", 3.5).sit_up().act("sit_hurt", 14.0).get_up().act("idle", 2.0)
	for m in g.members: if m != k: _add(m, "helper", 0.2)
	speaks.emit("acc_victim_ok" if hurt < 3 else "acc_victim_hurt", a)
	a.then(func() -> void: if _main.get("voices") != null: _main.voices.happen("acc_driver_sorry"))


## Makes sure that somebody important is shown by a full figure.
func _borrow(k: CrowdField.Walker) -> void:
	if k.twin != null: return
	var c := _world.crowd
	if not c.look.borrow(k):
		for o in c.walkers: if o != k and o.kind == k.kind and o.twin != null and o.state != CrowdField.State.SCENE: c.look.give_back(o); c.look.borrow(k); return


func _add(k: CrowdField.Walker, role: String, delay: float) -> SceneActor:
	var a := SceneActor.of_walker(k, _world.crowd, role); people.append(a)
	if incident.room < INF: a.firm = incident.firm
	a.act("idle", delay).face(incident.at)
	return a


## Everybody in earshot decides for themselves, by character and by where they stand.
func _gather() -> void:
	var room := 5 if low else 10; var parties := _world.crowd.parties.duplicate()
	parties.sort_custom(func(a: CrowdField.Party, b: CrowdField.Party) -> bool: return a.members[0].pos.distance_squared_to(incident.at) < b.members[0].pos.distance_squared_to(incident.at))
	var slots := _slots(); var caller := false; var helpers := 0; var scared := 0; var films := 0
	for g: CrowdField.Party in parties:
		var k := g.members[0]; var d := k.pos.distance_to(incident.at)
		if d > HEAR_M or people.size() >= room: break
		if not g.out_now or k.state in [CrowdField.State.SCENE, CrowdField.State.CROSS]: continue
		var luck := rng.randf()
		if luck < 0.16 and incident.severity < 3: continue      # does not care
		_world.crowd.take(g)
		var here := (k.pos - incident.lane_point).dot(incident.left) > 0.0
		for m in g.members:
			var role := "curious"
			## Whoever is close helps, somebody phones; only a few are too frightened to come near.
			if helpers < 2 and here and not victims.is_empty() and incident.severity >= 2 and m.pos.distance_to(incident.at) < 24.0: role = "helper"; helpers += 1
			elif not caller and incident.severity >= 2: role = "caller"; caller = true
			elif luck < 0.34 and scared < 2: role = "scared"; scared += 1
			elif films < 3 and rng.randf() < 0.4: role = "filmer"; films += 1
			var a := _add(m, role, m.pos.distance_to(incident.at) / 18.0 + rng.randf_range(0.05, 0.9))
			a.act(["shock", "point", "startle", "shock"][rng.randi() % 4], rng.randf_range(1.6, 3.2))
			match role:
				"scared": a.go(m.pos + (m.pos - incident.at).normalized() * rng.randf_range(1.5, 3.0), SceneActor.WALK) if _open(m.pos + (m.pos - incident.at).normalized() * 3.0) else a
				"helper": a.stop().act("shock", rng.randf_range(0.5, 1.0)).go(_near_victim(helpers), SceneActor.RUN).face(victims[0].pos)
				_:
					if here and not slots.is_empty():
						var spot: Vector3 = _closest(slots, m.pos); slots.erase(spot)
						a.go(spot, rng.randf_range(1.1, 2.0)).face(incident.at)
	## Somebody lies there and everyone near is across the road: help comes running from further along.
	if helpers == 0 and incident.severity >= 3 and not victims.is_empty():
		var near: SceneActor = null
		for a in people:
			if a.role in ["curious", "filmer", "scared"] and (a.pos - incident.lane_point).dot(incident.left) > 0.0 and (near == null or a.pos.distance_to(incident.at) < near.pos.distance_to(incident.at)): near = a
		if near != null: helpers = 1; near.role = "helper"; near.stop().act("shock", 0.6).go(_near_victim(1), SceneActor.RUN).face(victims[0].pos)
		for g: CrowdField.Party in parties:
			if helpers >= 2 or g.members[0].pos.distance_to(incident.at) > HELP_M: break
			if not g.out_now or g.members[0].state in [CrowdField.State.SCENE, CrowdField.State.CROSS] or (g.members[0].pos - incident.lane_point).dot(incident.left) <= 0.0: continue
			_world.crowd.take(g)
			for m in g.members: helpers += 1; _add(m, "helper", rng.randf_range(0.2, 0.8)).go(_near_victim(helpers), SceneActor.RUN).face(victims[0].pos)
	if not people.is_empty(): speaks.emit("acc_gasp", people[0])


func _near_victim(n: int) -> Vector3:
	var p := victims[0].pos + incident.left.rotated(Vector3.UP, 0.7 * (1.0 if n % 2 == 0 else -1.0)) * 0.85
	p.y = victims[0].pos.y
	return p


## Free places on the pavement in a loose ring around the scene.
func _slots() -> Array[Vector3]:
	var o: Array[Vector3] = []
	for i in 40:
		var p := incident.beside(rng.randf_range(-7.5, 7.5), rng.randf_range(0.45, 2.1)); var d := p.distance_to(incident.at)
		if d < 2.7 or d > 8.5 or not _open(p): continue
		var ok := true
		for q in o: if q.distance_to(p) < 0.85: ok = false
		for v in victims: if v.pos.distance_to(p) < 1.6: ok = false
		if ok: o.append(p)
		if o.size() >= 12: break
	return o


func _open(p: Vector3) -> bool:
	var paths := _world.crowd.paths; var q := paths.station(Vector2(p.x, p.z))
	if q[0] == null: return false
	var i := paths.closest(q[0], q[1])
	return paths.is_free(i, (Vector2(p.x, p.z) - paths.p[i]).dot(paths.n[i]))


static func _closest(a: Array[Vector3], p: Vector3) -> Vector3:
	var best := a[0]
	for q in a: if q.distance_squared_to(p) < best.distance_squared_to(p): best = q
	return best


## New things to do for whoever has finished the last one. No two do the same for long.
func _keep_going() -> void:
	for a in people:
		if a.busy(): continue
		a.face(victims[0].pos if a.role == "helper" and not victims.is_empty() else incident.at)
		var s := rng.randf_range(3.0, 7.5)
		match a.role:
			"caller": a.act("call", s + 3.0).act("wave_over" if stage >= Stage.RESPONSE else "talk", 2.5); _once("acc_call", a)
			"filmer": a.act("film_phone", s + 4.0).act("point" if rng.randf() < 0.4 else "idle", 2.0)
			"helper": a.act("kneel_help" if _still_down() else "talk", s); _once("acc_help", a)
			"scared": a.act("shock" if rng.randf() < 0.3 else "idle", s)
			_:
				a.act(["talk", "idle", "point", "talk", "look_around", "phone"][rng.randi() % 6], s)
				if rng.randf() < 0.35: speaks.emit(["acc_crowd", "acc_blame", "acc_shout"][rng.randi() % 3], a)


func _still_down() -> bool:
	return not victims.is_empty() and victims[0].clip in ["lie", "sit_hurt", "fall_side_l", "fall_side_r"]


func _once(event: String, who: SceneActor) -> void:
	if _said.has(event): return
	_said[event] = true; speaks.emit(event, who)


# ---- police and ambulance ----

var _starts: Array[Array] = []
## Looks for a place out of sight to come from, one try each tick, then sends the vehicle.
func _send() -> void:
	if _wanted.is_empty(): return
	var kind := _wanted[0]
	if kind == "ambulance" and police != null and not police.on_scene and _t < 16.0: return      # police first, it shields the scene
	_tries += 1
	if _tries == 1: _starts = _world.graph.places_between(incident.at, EMERGENCY_FROM.x, EMERGENCY_FROM.y)
	if _starts.is_empty(): return
	var from: Array = _starts[rng.randi() % _starts.size()]; var lane: RoadGraph.Seg = from[0]; var p := lane.at(from[1])
	if not _seen(p) and _clear_spot(p):
		var l := _world.graph.route_length(_world.graph.find_route(p, incident.lane_point, lane.dir(from[1])))
		if l > 60.0 and l < 650.0 and (_best.is_empty() or l < _best[0]): _best = [l, p, lane.dir(from[1])]
	if _tries < 40 or _best.is_empty(): return
	var e := EmergencyVehicle.new(); add_child(e); e.setup(kind, _world, not low)
	if not e.drive(_best[1], incident.lane_point, 8.5 if kind == "police" else 17.0, _best[2]): e.queue_free(); _best.clear(); _tries = 0; return
	_wanted.pop_front(); _best.clear(); _tries = 0
	_world.traffic.sirens.append(e.siren); _world.traffic.marks.append(e.obstacle)
	if kind == "police": police = e; _police_done = false; e.arrived.connect(_police_here)
	else: ambulance = e; _medics_done = false; e.arrived.connect(_medics_here)
	sounds.siren(e)
	_crew(kind, e)


func _clear_spot(p: Vector3) -> bool:
	for a in _world.traffic.agents: if a.xf.origin.distance_squared_to(p) < 144.0: return false
	return true


## Two people for the vehicle, made while it is still far away.
func _crew(kind: String, e: EmergencyVehicle) -> void:
	var duty := "police" if kind == "police" else "medic"; var ids: Array[int] = []
	for i in HumanBody.ids().size(): if HumanBody.facts(HumanBody.ids()[i]).get("duty", "") == duty: ids.append(i)
	if ids.is_empty(): ids = [rng.randi() % HumanBody.ids().size(), rng.randi() % HumanBody.ids().size()]
	for n in 2:
		var b := HumanAvatar.new(); add_child(b); b.setup(rng.randi(), "passenger", ids[n % ids.size()]); b.visible = false
		var a := SceneActor.of_body(b, "officer" if duty == "police" else "medic", e.global_position, 0.0); a.ride = e; crew.append(a)
		if incident.room < INF: a.firm = incident.firm


func _of(role: String) -> Array[SceneActor]:
	var o: Array[SceneActor] = []
	for a in crew: if a.role == role: o.append(a)
	return o


## Steps out on the left (kerb) or right side, at the front doors.
func _step_out(a: SceneActor, e: EmergencyVehicle, side: float, along := 0.6) -> void:
	a.ride = null; a.pos = e.global_transform * Vector3(side * (e.size.x * 0.5 + 0.45), 0.0, -along); a.pos.y = _world.layout.lift3(a.pos)
	a.yaw = e.global_rotation.y + side * -PI * 0.5; a.body.visible = true


## Along the kerb and never through a vehicle.
func _walk_to(a: SceneActor, to: Vector3, mps := 1.5) -> void:
	var from := a.pos if not a.busy() else to; var side := 0.35
	var f := (from - incident.lane_point).dot(incident.dir); var t := (to - incident.lane_point).dot(incident.dir)
	if absf(f - t) > 1.5: a.go(incident.beside(f, side), mps).go(incident.beside(t, side), mps)
	a.go(to, mps)


func _police_here() -> void:
	_enter(Stage.ON_SCENE)
	var o := _of("officer")
	if o.size() < 2: _police_done = true; return
	_step_out(o[0], police, -1.0); _step_out(o[1], police, 1.0)
	speaks.emit("police_arrive", o[0])
	## One talks to the driver, the other looks after the traffic.
	var to_player := _player_window()
	_walk_to(o[0], to_player if not incident.player_left else incident.beside(1.0, 0.4))
	o[0].face(_vehicle.global_position if not incident.player_left else incident.at).act("salute", 1.3).then(func() -> void: speaks.emit("police_ask", o[0]))
	o[0].act("notebook", 6.0).then(_judge).act("point", 1.6)
	o[0].then(func() -> void: _police_done = true)
	var post := police.global_position - incident.dir * 5.5 - incident.left * 0.4; post.y = _world.layout.lift3(post)
	o[1].go(police.global_transform * Vector3(police.size.x * 0.5 + 0.5, 0.0, police.size.z * 0.5 + 0.8), 1.6).go(post, 1.6).face(post - incident.dir * 10.0)
	o[1].then(_cones).act("stop_hand", 1.5).then(func() -> void: speaks.emit("police_move", o[1]))
	for i in 14: o[1].act("wave_on", 4.0).act("stop_hand", 1.2)


func _player_window() -> Vector3:
	var p := _vehicle.global_transform * Vector3(-(_vehicle.spec.hull_half_width_m + 0.55), 0.0, -0.1); p.y = _world.layout.lift3(p)
	return p


func _judge() -> void:
	if incident.judged: return
	incident.judged = true
	if incident.player_left: return
	var who: SceneActor = _of("officer")[0]
	if incident.at_fault: _main.traffic_rules.fine(Memo.ACCIDENT, _main.traffic_rules.rules.fine_accident_paise * (2 if incident.severity >= 3 else 1)); speaks.emit("police_fine", who)
	else: _toast("INCIDENT_WARNING", {}); speaks.emit("police_warn", who)


func _left_scene() -> void:
	incident.player_left = true
	_main.traffic_rules.fine(Memo.LEFT_SCENE, _main.traffic_rules.rules.fine_left_scene_paise)


func _cones() -> void:
	if police == null: return
	for i in 3:
		var p := police.global_position - incident.dir * (4.2 + i * 1.7) - incident.left * (0.55 - i * 0.55); p.y = _world.layout.lift3(p)
		var c := _prop("cone"); c.global_position = p; _props.append(c)
		var m := TrafficField.Obstacle.new(); m.pos = p; m.hw = 0.2; m.hl = 0.25; m.owner = self; _marks.append(m); _world.traffic.marks.append(m)


func _prop(file: String) -> Node3D:
	var path := "res://assets/props/%s.glb" % file; var n: Node3D
	if ResourceLoader.exists(path): n = (load(path) as PackedScene).instantiate()
	else: n = Node3D.new()
	add_child(n)
	return n


func _medics_here() -> void:
	if stage == Stage.RESPONSE: _enter(Stage.ON_SCENE)
	var m := _of("medic"); var hurt := _hurt()
	if m.size() < 2 or hurt == null: _medics_done = true; return
	speaks.emit("medic_arrive", m[0]); ambulance.doors_open = true
	var back := ambulance.global_transform * Vector3(0.0, 0.0, ambulance.size.z * 0.5 + 1.3); back.y = _world.layout.lift3(back)
	_stretcher = _prop("stretcher"); _stretcher.global_position = back; _stretcher.global_rotation.y = atan2(-incident.left.x, -incident.left.z)
	for i in 2:
		_step_out(m[i], ambulance, -1.0 if i == 0 else 1.0)
		m[i].go(ambulance.global_transform * Vector3((-1.0 if i == 0 else 1.0) * (ambulance.size.x * 0.5 + 0.5), 0.0, ambulance.size.z * 0.5 + 0.6), 1.9)
		if i == 0: m[i].then(func() -> void: _carry(_beside_victim(), _at_victim))


func _hurt() -> SceneActor:
	for a in victims: if a.clip in ["lie", "sit_hurt"] or a.role == "victim" and a.busy(): return a
	return victims[0] if not victims.is_empty() else null


func _beside_victim() -> Vector3:
	var p := victims[0].pos - incident.dir * 0.2 + incident.left * (0.95 if incident.room == INF else -0.95); p.y = _world.layout.lift3(p)
	return p


## Both paramedics take the stretcher along the road side of the kerb.
func _carry(to: Vector3, done: Callable) -> void:
	var f := (_stretcher.global_position - incident.lane_point).dot(incident.dir); var t := (to - incident.lane_point).dot(incident.dir)
	var out := -0.55
	_stretcher_way.clear()
	if absf(f - t) > 1.5: _stretcher_way.append_array([incident.beside(f, out), incident.beside(t, out)])
	_stretcher_way.append(to)
	_stretcher_done = done
	for i in 2:
		var a := _of("medic")[i]; a.stop(); a.clip = "carry"; var h := _handle(i); a.ride = h


func _handle(i: int) -> Node3D:
	var n := _stretcher.get_node_or_null("Handle%d" % i) as Node3D
	if n == null: n = Node3D.new(); n.name = "Handle%d" % i; n.position = Vector3(0.0, 0.0, -1.25 if i == 0 else 1.25); _stretcher.add_child(n)
	return n


func _move_stretcher(dt: float) -> void:
	if _stretcher == null or _stretcher_way.is_empty(): return
	var d := _stretcher_way[0] - _stretcher.global_position; d.y = 0.0
	if d.length() < 0.08:
		_stretcher_way.pop_front()
		if _stretcher_way.is_empty():
			for a in _of("medic"): a.ride = null; a.clip = "idle"
			var f := _stretcher_done; _stretcher_done = Callable(); f.call()
		return
	_stretcher.global_position += d.normalized() * minf(1.25 * dt, d.length())
	if d.length() > 0.4: _stretcher.global_rotation.y = rotate_toward(_stretcher.global_rotation.y, atan2(-d.x, -d.z), 2.2 * dt)


func _at_victim() -> void:
	var v := victims[0]; var m := _of("medic")
	m[0].go(v.pos + incident.dir * 0.55, 1.2).face(v.pos).act("kneel_help", 6.5)
	m[1].go(v.pos - incident.dir * 0.55, 1.2).face(v.pos).act("kneel_help", 6.0)
	speaks.emit("medic_ask", m[0])
	m[0].then(func() -> void:
		speaks.emit("medic_calm", m[1])
		v.stop()
		var lie := _stretcher.find_child("Lie", true, false) as Node3D
		if lie == null: lie = Node3D.new(); lie.name = "Lie"; lie.position.y = 0.7; _stretcher.add_child(lie)
		_borrow(v.walker)
		var f := v.figure()
		if f != null: v.attached = true; f.play("lie_stretcher"); f.sit_at(lie)
		var back := ambulance.global_transform * Vector3(0.0, 0.0, ambulance.size.z * 0.5 + 1.0); back.y = _world.layout.lift3(back)
		_carry(back, _loaded))


func _loaded() -> void:
	var v := victims[0]; var m := _of("medic")
	_off_stretcher(v); _world.crowd.send_home(v.walker); victims.erase(v)
	_stretcher.queue_free(); _stretcher = null
	speaks.emit("medic_go", m[0])
	for i in 2: m[i].go(ambulance.global_transform * Vector3((-1.0 if i == 0 else 1.0) * (ambulance.size.x * 0.5 + 0.4), 0.0, -0.6), 1.8)
	m[0].then(func() -> void:
		for a in _of("medic"): crew.erase(a); a.body.queue_free()
		_depart(ambulance, hospital(), true); ambulance = null; _medics_done = true)


func _off_stretcher(v: SceneActor) -> void:
	if v.attached and v.figure() != null: v.figure().leave_seat(_world.crowd.look, v.walker.xf)
	v.attached = false


## The nearest hospital of the city pack, or the far end of the map.
func hospital() -> Vector3:
	var best := Vector3.INF
	for l: Dictionary in _world.pack.landmarks:
		if l.type != "hospital": continue
		var loc := _world.layout.locate(l.road, l.at); var e: RoadLayout.Edge = loc[0]; var q := e.at(loc[1]); var p := Vector3(q.x, 0.0, q.y)
		if p.distance_squared_to(incident.at) < best.distance_squared_to(incident.at): best = p
	if best != Vector3.INF: return best
	var far := 0.0
	for n: String in _world.layout.nodes:
		var q: Vector2 = _world.layout.nodes[n].pos; var p := Vector3(q.x, 0.0, q.y)
		if p.distance_squared_to(incident.at) > far: far = p.distance_squared_to(incident.at); best = p
	return best


func _depart(e: EmergencyVehicle, to: Vector3, with_siren: bool) -> void:
	if e == null: return
	e.doors_open = false
	if not e.drive(e.global_position, to, 0.0, e.siren.dir): e.on_scene = true
	e.siren.on = with_siren
	_going.append(e)


func _forget(e: EmergencyVehicle) -> void:
	_world.traffic.sirens.erase(e.siren); _world.traffic.marks.erase(e.obstacle); e.queue_free()


# ---- back to normal ----

func _clear() -> void:
	_enter(Stage.CLEARING)
	if incident.agent != null: incident.agent.hold = false
	for a in people:
		a.stop().act("talk" if rng.randf() < 0.3 else "idle", rng.randf_range(0.2, 5.0)).go(_world.crowd.home_of(a.walker), rng.randf_range(1.1, 1.5)).then(_home.bind(a))
	for a in victims: a.stop().get_up().go(_world.crowd.home_of(a.walker), 0.8).then(_home.bind(a))
	for a in _of("officer"):
		a.stop()
		if police != null: _walk_to(a, police.global_transform * Vector3(-(police.size.x * 0.5 + 0.4), 0.0, -0.6), 1.7)
		a.then(func() -> void: a.body.visible = false; a.role = "gone")
	if incident.severity >= 2 and not people.is_empty(): speaks.emit("acc_over", people[rng.randi() % people.size()])


func _home(a: SceneActor) -> void:
	_world.crowd.give_back(a.walker); a.role = "gone"; a.steps.clear()
	people.erase.call_deferred(a); victims.erase.call_deferred(a)


## Ends the scene at once and puts everything back. Also the safety net when something took too long.
func _finish() -> void:
	for v in victims: _off_stretcher(v)
	for a: SceneActor in people + victims: if a.walker.state == CrowdField.State.SCENE: _world.crowd.give_back(a.walker)
	for a in crew: a.body.queue_free()
	people.clear(); victims.clear(); crew.clear()
	for p in _props: p.queue_free()
	_props.clear()
	if _stretcher != null: _stretcher.queue_free(); _stretcher = null
	_stretcher_way.clear()
	for m in _marks: _world.traffic.marks.erase(m)
	_marks.clear()
	if police != null: _depart(police, hospital(), false); police = null
	if ambulance != null: _depart(ambulance, hospital(), false); ambulance = null
	if incident.agent != null: incident.agent.hold = false
	_world.traffic.slow_zone = Vector4.ZERO; _wanted.clear(); _vehicle.stalled = false; _repair = 0.0
	if incident.severity >= 2 and _vehicle.global_position.distance_to(incident.at) < 60.0: _toast("INCIDENT_OVER", {})
	_enter(Stage.OVER)
	stage = Stage.NONE; incident = null
