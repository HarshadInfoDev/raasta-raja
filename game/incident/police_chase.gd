class_name PoliceChase
extends Node
## A light pursuit: one police car follows with its siren on when the player drives away from an accident that the
## police are looking after, or collects three memos in a short time. It keeps its distance, never pushes and never
## stands in front. Stopping ends it with a fine; getting away ends it too, and then the fine is higher and still comes.

signal began
signal ended(how: String)            ## "stopped", "escaped" or "called_off"

const MEMOS := 3
const MEMOS_S := 90.0
const COUNTED: PackedStringArray = [Memo.SIGNAL_JUMP, Memo.WRONG_SIDE, Memo.SPEEDING]
const MAX_S := 60.0
const AWAY_M := 120.0
const AWAY_S := 12.0
const HALT_S := 2.0                  ## the player stands this long
const NEAR_M := 32.0                 ## and the police are this close: a red light far ahead of them is no surrender
const MEMO_AFTER_S := 2.5
const FROM := Vector2(55.0, 130.0)   ## metres from the player where it joins, out of sight
const PATIENCE_S := 45.0             ## for a free place to come from
const AT_ONCE := 2                   ## emergency vehicles in the city

var active := false
var car: Car
var rng := RandomNumberGenerator.new()

var _main: Node
var _world: CityWorld
var _vehicle: RideVehicle
var _wanted := 0.0                   ## seconds left to find a place
var _t := 0.0
var _far := 0.0
var _still := 0.0
var _clock := 0.0
var _memos: PackedFloat32Array = []
var _memo_in := -1.0
var _how := ""
var _leaving: Car
var _voice_in := 0.0


## Follows the player over the lane graph, always some metres behind.
class Car extends EmergencyVehicle:
	const BEHIND := 13.0             ## where it stops behind the player
	const NEVER := 7.0               ## closer than this it does not move at all
	const TOP := 16.5
	const REPLAN_S := 0.8
	const SIDESTEP := 2.6            ## a new way may lie this far beside the old one
	var target: Node3D
	var _plan_in := 0.0
	var _offset := Vector3.ZERO      ## between the old and the new route, fades away

	func begin(from: Vector3, heading: Vector3, p_target: Node3D) -> bool:
		target = p_target
		if not drive(from, target.global_position, BEHIND, heading): return false
		on_scene = true              # the base class then only runs its lights; the driving is done here
		speed = 8.0
		return true

	## A new way to where the player is now, joined to where the car is, without a jump.
	func plan() -> void:
		var here := global_position
		var way := _world.graph.find_route(here - siren.dir * size.z * 0.5, target.global_position, siren.dir)
		if way.size() < 2: return
		var cum := PackedFloat32Array([0.0])
		for i in range(1, way.size()): cum.append(cum[-1] + way[i].distance_to(way[i - 1]))
		if cum[-1] < size.z: return
		var before := [_route, _cum, _s, _end]
		_route = way
		_cum = cum
		_s = size.z * 0.5
		_end = maxf(_cum[-1] - BEHIND, _s)
		_place()
		var off := here - global_position
		# Inside a junction the graph only knows the lanes around it. Then the old way is good for another moment.
		if off.length() > SIDESTEP: _route = before[0]; _cum = before[1]; _s = before[2]; _end = before[3]; _place()
		else: _offset = off
		_put(global_position + _offset)

	func follow(dt: float) -> void:
		tick(dt)
		var gone := global_position.distance_to(target.global_position)
		_plan_in -= dt
		if _plan_in <= 0.0:
			_plan_in = REPLAN_S
			plan()
		var want := minf(TOP, sqrt(2.0 * 2.4 * left_to_go()) + maxf(float(target.get(&"speed_mps")), 0.0) * clampf(left_to_go() / 12.0, 0.0, 1.0))
		var bend := _dir(_s).angle_to(_dir(_s + 9.0))
		if bend > 0.08: want = minf(want, sqrt(3.2 * 9.0 / bend))
		var wish := 0.0
		var gap := _gap(_lat)
		if gap < 8.0 + speed * 1.2:
			if _free_on_the_right() and _gap(2.7) > gap + 4.0:
				wish = 2.7
				gap = _gap(2.7)
		want = minf(want, maxf(gap - 1.5, 0.0) * 0.9)
		if gone < NEVER: want = 0.0
		_lat = move_toward(_lat, wish, minf(0.3 + speed * 0.25, 1.8) * dt)
		speed = move_toward(speed, want, (3.4 if want > speed else 7.0) * dt)
		if gone < NEVER: speed = 0.0
		_s = minf(_s + speed * dt, _cum[-1] - size.z * 0.3)
		for w in _wheels: w.rotate_object_local(Vector3.RIGHT, -speed * dt / 0.3)
		_offset = _offset.move_toward(Vector3.ZERO, maxf(speed * 0.35, 0.0) * dt)
		_place()
		_put(global_position + _offset)

	func _put(at: Vector3) -> void:
		global_position = at
		siren.pos = at
		obstacle.pos = at


func bind(main: Node) -> void:
	_main = main
	_world = main.get(&"world")
	_vehicle = main.get(&"vehicle")
	(main.get(&"traffic_rules") as TrafficRules).memo_issued.connect(_on_memo)


func _on_memo(m: Memo) -> void:
	if active or _wanted > 0.0 or _memo_in >= 0.0: return
	if m.kind == Memo.LEFT_SCENE:
		if _police_know(): want()
		return
	if not COUNTED.has(m.kind): return
	_memos.append(_clock)
	while not _memos.is_empty() and _clock - _memos[0] > MEMOS_S: _memos.remove_at(0)
	if _memos.size() >= MEMOS: want()


## Are they on their way to the accident, or there?
func _police_know() -> bool:
	var i := _main.get(&"incidents") as IncidentDirector
	return i != null and i.incident != null and i.incident.severity >= 2 and i.stage >= IncidentDirector.Stage.CALLED


## Asks for a pursuit. It begins as soon as a police car can join without being seen to appear.
func want() -> void:
	if active or _wanted > 0.0: return
	_memos.clear()
	_wanted = PATIENCE_S
	ResourceLoader.load_threaded_request(EmergencyVehicle.KINDS.police.model)


func _physics_process(dt: float) -> void:
	tick(dt)


func tick(dt: float) -> void:
	_clock += dt
	if _wanted > 0.0:
		_wanted -= dt
		for i in 3: if _wanted > 0.0 and _join(): _wanted = 0.0
	if active: _run(dt)
	if _memo_in >= 0.0:
		_memo_in -= dt
		if _memo_in < 0.0: _write_memo()
	if _leaving != null: _go_home(dt)


var _from: Array[Array] = []
var _from_at := Vector3.INF
func _join() -> bool:
	var others := 0
	for m in _world.traffic.marks: others += int(m.owner is EmergencyVehicle)
	if others >= AT_ONCE or _leaving != null: return false
	var me := _vehicle.global_position
	if me.distance_to(_from_at) > 15.0: _from_at = me; _from = _world.graph.places_between(me, FROM.x, FROM.y)
	if _from.is_empty(): return false
	var place: Array = _from[rng.randi() % _from.size()]
	var lane: RoadGraph.Seg = place[0]
	var at: float = place[1]
	var p := lane.at(at)
	var d := p.distance_to(me)
	if d < FROM.x or d > FROM.y or _seen(p): return false
	for a in _world.traffic.agents: if a.xf.origin.distance_squared_to(p) < 144.0: return false
	var l := _world.graph.route_length(_world.graph.find_route(p, me, lane.dir(at)))
	if l < 40.0 or l > 260.0: return false
	car = Car.new()
	add_child(car)
	car.setup("police", _world, not (_main.get(&"incidents") as IncidentDirector).low)
	if not car.begin(p, lane.dir(at), _vehicle):
		car.queue_free()
		car = null
		return false
	_world.traffic.sirens.append(car.siren)
	_world.traffic.marks.append(car.obstacle)
	(_main.get(&"incidents") as IncidentDirector).sounds.siren(car)
	active = true
	_t = 0.0
	_far = 0.0
	_still = 0.0
	_voice_in = 0.0
	began.emit()
	return true


func _run(dt: float) -> void:
	_t += dt
	car.follow(dt)
	var d := car.global_position.distance_to(_vehicle.global_position)
	_voice_in -= dt
	if _voice_in <= 0.0 and d < 70.0:
		_voice_in = 9.0
		_tell("police_chase")
	_far = _far + dt if d > AWAY_M else 0.0
	_still = _still + dt if absf(_vehicle.speed_mps) < 0.7 else 0.0
	if _still > HALT_S and d < NEAR_M: _end("stopped")
	elif _far > AWAY_S: _end("escaped")
	elif _t > MAX_S: _end("called_off")


func _end(how: String) -> void:
	active = false
	_how = how
	_memo_in = MEMO_AFTER_S
	_leaving = car
	car = null
	_leaving.on_scene = false
	_leaving.siren.on = false
	_leave_from(_leaving)
	ended.emit(how)
	if how == "escaped": _tell("police_escape")


func _write_memo() -> void:
	var rules := _main.get(&"traffic_rules") as TrafficRules
	if _how == "escaped": rules.fine(Memo.ESCAPED, rules.rules.fine_escaped_paise)
	else: rules.fine(Memo.CHASE, rules.rules.fine_chase_paise)
	if _how == "stopped" and _leaving != null: _tell("police_warn", VoicePerson.through("police", _leaving))


## Drives off to the far end of the city without its siren and is taken away where nobody sees it.
func _leave_from(c: Car) -> void:
	var best := Vector3.INF
	var far := 0.0
	for n: String in _world.layout.nodes:
		var q: Vector2 = _world.layout.nodes[n].pos
		var p := Vector3(q.x, 0.0, q.y)
		var d := p.distance_squared_to(c.global_position)
		if d > far and (p - c.global_position).dot(c.siren.dir) > 0.0:
			far = d
			best = p
	if best == Vector3.INF or not c.drive(c.global_position - c.siren.dir * c.size.z * 0.5, best, 0.0, c.siren.dir): c.on_scene = true
	c.siren.on = false


func _go_home(dt: float) -> void:
	_leaving.tick(dt)
	_leaving.siren.on = false
	if _seen(_leaving.global_position) or _leaving.global_position.distance_to(_vehicle.global_position) < 45.0: return
	_forget(_leaving)
	_leaving = null


func _forget(c: Car) -> void:
	_world.traffic.sirens.erase(c.siren)
	_world.traffic.marks.erase(c.obstacle)
	c.queue_free()


func _seen(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_to(p) < 130.0 and cam.is_position_in_frustum(p + Vector3.UP)


func _tell(event: String, who: VoicePerson = null) -> void:
	if _main.get(&"voices") != null: (_main.get(&"voices") as VoiceDirector).happen(event, who)

