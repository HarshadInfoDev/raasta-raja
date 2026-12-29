class_name VoiceSenses
extends Node
## Notices what is worth a word: listens to the signals of the ride, the vehicle, the police, the crowd and the
## traffic, and looks round by itself where there is no signal. Only tells; VoiceDirector decides what is said.

signal happened(event: String, person: VoicePerson)

## Nobody jokes about the other kinds of memo: those belong to an accident.
const MEMOS := {Memo.SIGNAL_JUMP: "memo_signal", Memo.WRONG_SIDE: "memo_wrong_side", Memo.SPEEDING: "memo_speeding"}
const LOOK_EVERY_S := 0.1
const STROLL_EVERY_S := 1.3          ## people, shops, weather
const CRASH_MIN_MPS := 1.2           ## anything softer is a scrape
const CRASH_BIG_MPS := 5.0
const POTHOLE_MIN_MPS := 1.6
const MISS_SIDE_M := 0.5             ## free space on each side that still counts as close
const MISS_MPS := 6.0                ## how fast the two pass each other
const MISS_WAIT_S := 0.8             ## a near miss is only one if no crash follows
const TRAFFIC_MASK := 1 << 3
const JAM_S := 40.0
const JAM_NEIGHBOUR_S := 16.0
const JAM_OVER_MPS := 4.0
const RED_S := 9.0
const FILTER_S := 0.25               ## like RatingTracker
const BRAKE_MPS2 := 5.2
const TURN_MPS2 := 4.6
const HARSH_S := 0.3
const FAST_S := 1.5
const SLOW_S := 14.0
const HORNS := 5                     ## this many within HORNS_S, or one of HORN_LONG_S
const HORNS_S := 8.0
const HORN_LONG_S := 2.5
const HONK_M := 16.0
const GREET_M := 6.5
const CHAT_M := 20.0
const SHOP_M := 16.0
const WITNESS_M := 14.0
const RAIN := 0.25
const DRIFT_MPS := 2.2               ## sideways over the road, at DRIFT_FROM_MPS or more, for DRIFT_S
const DRIFT_FROM_MPS := 6.0
const DRIFT_S := 0.6
const JUMP_S := 0.45                 ## all wheels in the air
const JUMP_FROM_MPS := 6.0
const PASS_M := 24.0
const PASS_SIDE_M := 5.5
const PASS_MPS := 3.0                ## going round somebody who stands is not overtaking
const COW_M := 18.0
const COW_SIDE_M := 2.6
const POLICE_M := 45.0
const UTURN_DEG := 135.0
const UTURN_S := 13.0                ## a turn fades from memory within about this time
const UTURN_FREE_M := 14.0           ## from the ends of a lane, where turning round is normal
const CALM_S := 120.0
const WAIT_S := 45.0                 ## the passenger rings after this, and every now and then
const WAIT_M := 60.0

var _main: Node
var _vehicle: Node3D
var _rides: RideManager
var _rules: TrafficRules
var _world: Node
var _state := -1
var _greeted := -1                   ## id of the ride whose passenger was greeted
var _clock := 0.0
var _look_in := 0.0
var _stroll_in := 0.0
var _since_hit := 100.0
var _miss_in := 0.0
var _near := {}                      ## traffic body id -> its place relative to the vehicle at the last look
var _jam := 0.0
var _jam_told := 0                   ## 0 nothing, 1 the neighbour, 2 the driver
var _red := 0.0
var _red_told := false
var _last_speed := 0.0
var _last_yaw := 0.0
var _have_last := false
var _accel := 0.0
var _side := 0.0
var _brake_s := 0.0
var _turn_s := 0.0
var _fast := 0.0
var _slow := 0.0
var _limit := 0.0
var _horn := false
var _horn_s := 0.0
var _horn_told := false
var _horns: PackedFloat32Array = []
var _drift := 0.0
var _drift_told := false
var _air := 0.0
var _passed := {}                    ## vehicle -> in front (true) or behind (false) at the last look
var _pass_look := false
var _turned := 0.0                   ## radians turned lately, positive left
var _calm := 0.0
var _wait := 0.0
var _dead := false
var _cow: Object                     ## the last one that was talked about
var _raining := false
var _night := false
var _shops: Array[Vector3] = []
var _shops_known := false
var _box := BoxShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()


func bind(main: Node) -> void:
	_main = main
	_vehicle = main.get(&"vehicle")
	_rides = main.get(&"rides")
	_rules = main.get(&"traffic_rules")
	_world = main.get(&"world")
	_vehicle.connect(&"collided", _on_collided)
	_vehicle.connect(&"bumped", _on_bumped)
	if _vehicle.has_signal(&"teleported"): _vehicle.connect(&"teleported", _on_teleported)
	_rules.memo_issued.connect(func(_m: Memo) -> void: _calm = 0.0)
	_rules.memo_issued.connect(func(m: Memo) -> void: if MEMOS.has(m.kind): tell(MEMOS[m.kind]))
	_state = _rides.state
	_rides.state_changed.connect(_on_state)
	_rides.otp_checked.connect(func(ok: bool) -> void: if not ok: tell("otp_wrong"))
	_rides.passenger_said.connect(func(key: String, _a: Dictionary) -> void: if key.begins_with("DLG_CHAT"): tell("ride_chat"))
	_rides.ride_ended.connect(_on_ended)
	var hud: Object = main.get(&"hud")
	if hud != null: hud.connect(&"rerouted", tell.bind("wrong_turn"))
	var crowd: Object = _world.get(&"crowd")
	if crowd != null:
		crowd.connect(&"stepped_clear", _on_person.bind("ped_dodge"))
		crowd.connect(&"horn_heard", _on_person.bind("ped_horn"))
	var traffic: Object = _world.get(&"traffic")
	if traffic != null: traffic.connect(&"cut_off", func(a: TrafficField.Agent) -> void: tell("traffic_cut_off", VoicePerson.of_agent(a)))
	var goals: Object = main.get(&"goals")
	if goals != null:
		goals.connect(&"step", func(_g: Object) -> void: tell("goal_step"))
		goals.connect(&"done", func(_g: Object) -> void: tell("mission_done"))
		goals.connect(&"failed", func(_g: Object) -> void: tell("mission_failed"))
		goals.connect(&"record", func(_p: int) -> void: tell("day_record"))
	var special: Object = main.get(&"special")
	if special != null:
		special.connect(&"done", func(_r: Object) -> void: tell("mission_done"))
		special.connect(&"failed", func(_r: Object) -> void: tell("mission_failed"))
	var career: Object = main.get(&"career")
	if career != null: career.connect(&"level_up", func(_n: int, _p: int) -> void: tell("mission_done"))
	_raining = _rain_now()
	_night = bool(_world.get(&"is_night"))
	_box.size = Vector3.ONE
	_query.shape = _box
	_query.collision_mask = TRAFFIC_MASK


func tell(event: String, person: VoicePerson = null) -> void:
	happened.emit(event, person)


# --- The ride ---

func _on_state(state: int, ride: Ride) -> void:
	var before := _state
	_state = state
	_slow = 0.0
	_wait = 0.0
	match state:
		RideManager.State.TO_PICKUP: if before == RideManager.State.OFFERED: tell("offer_accept")
		RideManager.State.BOARDING:
			if before == RideManager.State.OTP: tell("otp_ok")
			if _greeted != ride.id:
				_greeted = ride.id
				tell("greet_passenger")
		RideManager.State.DRIVING: if before == RideManager.State.BOARDING: tell("ride_start")
		RideManager.State.ARRIVED: if before == RideManager.State.DRIVING: tell("arrive")
		RideManager.State.PAYMENT: tell("pay_cash" if ride.payment_mode == Ride.CASH else "pay_upi")
		RideManager.State.RATING:
			if before != RideManager.State.PAYMENT: return
			if ride.fare.tip_paise >= 500: tell("tip")
			elif ride.driver_rating >= 4.5: tell("high_rating")
			elif ride.driver_rating < 3.5: tell("low_rating")


func _on_ended(_ride: Ride, reason: int) -> void:
	if reason == RideManager.End.DECLINED: tell("refuse_offer")
	if reason == RideManager.End.PASSENGER_CANCELLED or reason == RideManager.End.DRIVER_CANCELLED: tell("cancel")


func _on_person(k: CrowdField.Walker, event: String) -> void:
	tell(event, VoicePerson.of_walker(k))


# --- The vehicle ---

func _on_teleported() -> void:
	_have_last = false
	_air = 0.0
	_drift = 0.0
	_turned = 0.0
	_passed.clear()


func _on_collided(strength: float) -> void:
	if strength >= CRASH_MIN_MPS: _calm = 0.0
	_miss_in = 0.0
	_since_hit = 0.0
	if strength >= CRASH_BIG_MPS: tell("crash_big")
	elif strength >= CRASH_MIN_MPS: tell("crash_small")


func _on_bumped(strength: float) -> void:
	if strength < POTHOLE_MIN_MPS or _since_hit < 1.0: return
	tell("breaker" if _rules.at_breaker() else "pothole")


func _physics_process(dt: float) -> void:
	if _vehicle == null: return
	_clock += dt
	_since_hit += dt
	if _miss_in > 0.0:
		_miss_in -= dt
		if _miss_in <= 0.0: tell("near_miss")
	var speed: float = _vehicle.get(&"speed_mps")
	_feel(dt, speed)
	_stunts(dt, speed)
	_hear_horn(dt)
	_look_in -= dt
	if _look_in <= 0.0:
		_look_in += LOOK_EVERY_S
		_look(LOOK_EVERY_S, speed)
	_stroll_in -= dt
	if _stroll_in <= 0.0:
		_stroll_in = STROLL_EVERY_S
		_stroll(speed)


## Hard braking and fast corners, felt through the seat.
func _feel(dt: float, speed: float) -> void:
	var yaw := _vehicle.global_rotation.y
	if _have_last and _since_hit > 1.0:
		var blend := 1.0 - exp(-dt / FILTER_S)
		_watch_turning(angle_difference(_last_yaw, yaw), dt, speed)
		_accel = lerpf(_accel, (absf(speed) - absf(_last_speed)) / dt, blend)
		_side = lerpf(_side, speed * angle_difference(_last_yaw, yaw) / dt, blend)
		_brake_s = _brake_s + dt if _accel < -BRAKE_MPS2 else 0.0
		_turn_s = _turn_s + dt if absf(_side) > TURN_MPS2 else 0.0
		if _brake_s > HARSH_S:
			_brake_s = -3.0
			_calm = 0.0
			tell("harsh_brake")
		if _turn_s > HARSH_S:
			_turn_s = -3.0
			_calm = 0.0
			tell("harsh_turn")
	else:
		_accel = 0.0
		_side = 0.0
	_have_last = true
	_last_speed = speed
	_last_yaw = yaw


## Sliding sideways, flying, an engine that dies.
func _stunts(dt: float, speed: float) -> void:
	var v: Variant = _vehicle.get(&"linear_velocity")
	var ground := bool(_vehicle.get(&"is_grounded"))
	if v is Vector3:
		var side := absf((v as Vector3).dot(_vehicle.global_basis.x))
		if ground and side > DRIFT_MPS and (v as Vector3).length() > DRIFT_FROM_MPS and _since_hit > 1.0: _drift += dt
		else:
			_drift = 0.0
			_drift_told = false
		if _drift > DRIFT_S and not _drift_told:
			_drift_told = true
			tell("drift")
	if not ground: _air += dt
	else:
		if _air > JUMP_S and absf(speed) > JUMP_FROM_MPS and _since_hit > 1.0: tell("stunt_jump")
		_air = 0.0
	var stalled: Variant = _vehicle.get(&"stalled")
	var dead: bool = stalled != null and stalled
	if dead and not _dead: tell("engine_dead")
	_dead = dead


## Turning round in the middle of a real road. At junctions and in narrow streets everybody does it.
func _watch_turning(turn: float, dt: float, speed: float) -> void:
	_turned = (_turned + turn) * exp(-dt / UTURN_S) if speed > 0.5 else 0.0
	if absf(_turned) < deg_to_rad(UTURN_DEG): return
	_turned = 0.0
	var lane: Dictionary = (_world.get(&"graph") as Object).call(&"nearest_lane", _vehicle.global_position)
	if lane.is_empty() or float(lane.limit_mps) * 3.6 < _rules.rules.wrong_side_min_limit_kmh: return
	var seg := lane.get("lane") as RoadGraph.Seg
	if seg != null:
		var s := seg.project(_vehicle.global_position).x
		if seg.is_conn or s < UTURN_FREE_M or s > seg.length - UTURN_FREE_M: return
	tell("uturn_wrong")


func in_jam() -> bool:
	return _jam > 10.0


func _hear_horn(dt: float) -> void:
	var on: bool = (_vehicle.get(&"input") as DriverInput).horn
	if on and not _horn:
		_horns.append(_clock)
		while _clock - _horns[0] > HORNS_S: _horns.remove_at(0)
		_horn_s = 0.0
		_horn_told = false
		if _horns.size() >= HORNS: _spam()
		_honk_at()
	elif on:
		_horn_s += dt
		if _horn_s > HORN_LONG_S and not _horn_told: _spam()
	_horn = on


func _spam() -> void:
	_horn_told = true
	_horns.clear()
	tell("horn_spam")


## The vehicle right in front feels meant.
func _honk_at() -> void:
	var traffic := _world.get(&"traffic") as TrafficField
	if traffic == null: return
	var best := HONK_M
	var who: TrafficField.Agent = null
	var ahead := -_vehicle.global_basis.z
	for a in traffic.agents:
		var d := a.xf.origin - _vehicle.global_position
		var far := d.length()
		if far < best and d.dot(ahead) > far * 0.8:
			best = far
			who = a
	if who != null: tell("traffic_honked", VoicePerson.of_agent(who))


# --- Ten times a second ---

func _look(dt: float, speed: float) -> void:
	_watch_near_miss(dt)
	_pass_look = not _pass_look
	if _pass_look: _watch_passing(speed)
	_keep_calm(dt, speed)
	var fast := absf(speed)
	var red := _rules.waiting_at_red()
	if fast > JAM_OVER_MPS:
		_jam = 0.0
		_jam_told = 0
		_red = 0.0
		_red_told = false
	elif fast < 1.5 and _jam_told < 2 and (red or not _touching(0.0, 6.0).is_empty()):
		_jam += dt
		if _jam >= JAM_NEIGHBOUR_S and _jam_told == 0:
			_jam_told = 1
			_neighbour()
		if _jam >= JAM_S:
			_jam_told = 2
			tell("long_jam")
	if red and not _red_told:
		_red += dt
		if _red >= RED_S:
			_red_told = true
			tell("red_light_wait")
	# as patient as the passenger: the same limit as in RideManager
	_fast = _fast + dt if _limit > 0.0 and fast > _limit * 1.25 + RatingTracker.SPEED_MARGIN_MPS else 0.0
	if _fast > FAST_S:
		_fast = -20.0
		_calm = 0.0
		tell("speeding")
	if _state == RideManager.State.DRIVING and fast > 1.5 and fast < 4.5 and _touching(0.0, 9.0).is_empty():
		_slow += dt
		if _slow > SLOW_S:
			_slow = -60.0
			tell("ride_slow")
	elif fast > 6.0: _slow = 0.0


## Who was in front and is now behind has been overtaken, and the other way round. Only those who drive the same way.
func _watch_passing(speed: float) -> void:
	var traffic := _world.get(&"traffic") as TrafficField
	if traffic == null: return
	var at := _vehicle.global_position
	var ahead := -_vehicle.global_basis.z
	for a in traffic.agents:
		var d := a.xf.origin - at
		if absf(d.x) > PASS_M or absf(d.z) > PASS_M: continue
		var along := d.dot(ahead)
		if a.xf.basis.z.dot(ahead) > -0.8 or (d - ahead * along).length() > PASS_SIDE_M:
			_passed.erase(a)
			continue
		if absf(along) < 2.5: continue
		var front := along > 0.0
		if _passed.has(a) and _passed[a] != front:
			if not front and a.v > PASS_MPS and speed > a.v: tell("overtake")
			elif front and speed > PASS_MPS and a.v > speed: tell("overtaken")
		_passed[a] = front
	if _passed.size() > 24: _passed.clear()       # vehicles that have left meanwhile


## Two minutes on the move without anything a passenger could complain about; and one who waits too long.
func _keep_calm(dt: float, speed: float) -> void:
	if _state != RideManager.State.DRIVING: _calm = 0.0
	elif speed > 2.0:
		_calm += dt
		if _calm > CALM_S:
			_calm = 0.0
			tell("combo_calm")
	if _state != RideManager.State.TO_PICKUP: return
	_wait += dt
	if _wait < WAIT_S or _rides.ride == null: return
	_wait = 0.0
	if _vehicle.global_position.distance_to(_rides.ride.passenger_stop().get("position", Vector3.ZERO)) > WAIT_M: tell("pickup_wait")


func _watch_cows(speed: float) -> void:
	var traffic := _world.get(&"traffic") as TrafficField
	if traffic == null or speed < 2.0: return
	var ahead := -_vehicle.global_basis.z
	for c in traffic.cows:
		var d := c.pos - _vehicle.global_position
		var along := d.dot(ahead)
		if along < 2.0 or along > COW_M or (d - ahead * along).length() > COW_SIDE_M or c == _cow: continue
		_cow = c
		tell("cow_ahead")
		return


func _watch_police() -> void:
	var traffic := _world.get(&"traffic") as TrafficField
	if traffic == null: return
	for m in traffic.marks:
		if m.owner is EmergencyVehicle and (m.owner as EmergencyVehicle).kind == "police" and m.pos.distance_to(_vehicle.global_position) < POLICE_M:
			tell("police_near")
			return


func _watch_near_miss(dt: float) -> void:
	var now := {}
	for hit: Dictionary in _touching(MISS_SIDE_M, 0.3):
		var body := hit.collider as Node3D
		var id := body.get_instance_id()
		now[id] = body.global_position - _vehicle.global_position
		if _near.has(id) and (now[id] as Vector3).distance_to(_near[id]) / dt > MISS_MPS and _miss_in <= 0.0 and _since_hit > 2.0:
			_miss_in = MISS_WAIT_S
	_near = now


## Traffic in a box around the vehicle, `side` metres wider on each side and `ahead` metres longer.
func _touching(side: float, ahead: float) -> Array[Dictionary]:
	var half := 0.65
	var front := 1.28
	var back := 1.3
	var spec: Variant = _vehicle.get(&"spec")
	if spec is VehicleSpec:
		half = spec.hull_half_width_m
		front = spec.hull_front_m
		back = spec.hull_back_m
	_box.size = Vector3((half + side) * 2.0, 0.8, front + back + ahead)
	_query.transform = _vehicle.global_transform.orthonormalized() * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.8, (back - front - ahead) * 0.5))
	return _vehicle.get_world_3d().direct_space_state.intersect_shape(_query, 8)


# --- Now and then: the street ---

func _stroll(speed: float) -> void:
	_read_limit()
	_watch_cows(absf(speed))
	_watch_police()
	var wet := _rain_now()
	if wet and not _raining: tell("rain")
	_raining = wet
	var dark := bool(_world.get(&"is_night"))
	if dark and not _night: tell("night")
	_night = dark
	if absf(speed) < 9.0: _meet_people(absf(speed))
	if absf(speed) < 7.0: _pass_shops()


func _rain_now() -> bool:
	var r: Variant = _main.get(&"rain")
	return r != null and float(r) > RAIN


func _read_limit() -> void:
	var lane: Dictionary = (_world.get(&"graph") as Object).call(&"nearest_lane", _vehicle.global_position)
	_limit = float(lane.get("limit_mps", 0.0))


## Two who stand and talk are overheard; somebody close by may greet a slow vehicle.
func _meet_people(speed: float) -> void:
	var crowd := _world.get(&"crowd") as CrowdField
	if crowd == null: return
	var at := _vehicle.global_position
	var talker: CrowdField.Walker = null
	var talk_d := CHAT_M * CHAT_M
	var greeter: CrowdField.Walker = null
	var greet_d := GREET_M * GREET_M
	for k in crowd.walkers:
		if k.twin == null or not k.out_now or k.alarm > 0.0: continue
		var d := k.pos.distance_squared_to(at)
		if k.act == CrowdLook.Act.TALK:
			if d < talk_d and k.party.members.size() > 1:
				talk_d = d
				talker = k
		elif speed < 3.0 and d < greet_d and k.state != CrowdField.State.CROSS:
			greet_d = d
			greeter = k
	if talker != null:
		var g := talker.party.members
		tell("ped_chat", VoicePerson.of_walker(g[int(_clock) % g.size()]))
	if greeter != null: tell("ped_greet", VoicePerson.of_walker(greeter))


## Somebody else in the queue complains.
func _neighbour() -> void:
	var who := _next_vehicle(0.5)
	if who != null: tell("traffic_jam", VoicePerson.of_agent(who))


func _pass_shops() -> void:
	var i := _next_shop()
	if i >= 0: tell("shop_call", VoicePerson.at("shopkeeper", _shops[i], i))


# --- Who else is near ---

## A stranger who saw what happened, or null.
func bystander(role: String) -> VoicePerson:
	match role:
		"traffic":
			var a := _next_vehicle(INF)
			return VoicePerson.of_agent(a) if a != null else null
		"police":
			for m in (_world.get(&"traffic") as TrafficField).marks if _world.get(&"traffic") != null else []:
				if m.owner is EmergencyVehicle and (m.owner as EmergencyVehicle).kind == "police" and m.pos.distance_to(_vehicle.global_position) < POLICE_M:
					return VoicePerson.through(role, m.owner)
			return null
		"shopkeeper":
			var i := _next_shop()
			return VoicePerson.at(role, _shops[i], i) if i >= 0 else null
		"pedestrian":
			var crowd := _world.get(&"crowd") as CrowdField
			if crowd == null: return null
			var best := WITNESS_M * WITNESS_M
			var who: CrowdField.Walker = null
			for k in crowd.walkers:
				if k.twin == null or not k.out_now: continue
				var d := k.pos.distance_squared_to(_vehicle.global_position)
				if d < best:
					best = d
					who = k
			return VoicePerson.of_walker(who) if who != null else null
	return null


func _next_vehicle(below_mps: float) -> TrafficField.Agent:
	var traffic := _world.get(&"traffic") as TrafficField
	if traffic == null: return null
	var best := WITNESS_M
	var who: TrafficField.Agent = null
	for a in traffic.agents:
		if a.v > below_mps: continue
		var d := a.xf.origin.distance_to(_vehicle.global_position)
		if d < best:
			best = d
			who = a
	return who


func _next_shop() -> int:
	if not _shops_known: _learn_shops()
	var best := SHOP_M * SHOP_M
	var i := -1
	for j in _shops.size():
		var d := _shops[j].distance_squared_to(_vehicle.global_position)
		if d < best:
			best = d
			i = j
	return i


## A shopkeeper stands behind each place where customers stop.
func _learn_shops() -> void:
	_shops_known = true
	var crowd := _world.get(&"crowd") as CrowdField
	if crowd == null or crowd.paths == null: return
	for r in crowd.paths.runs:
		for s in r.spots:
			if s.kind != CrowdPaths.Kind.SHOP and s.kind != CrowdPaths.Kind.TEA: continue
			var p := crowd.paths.at(r.way, s.s, s.lat + 1.0)
			_shops.append(Vector3(p.x, 1.6, p.y))
