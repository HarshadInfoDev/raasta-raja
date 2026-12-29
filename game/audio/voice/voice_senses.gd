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
	if _vehicle.has_signal(&"teleported"): _vehicle.connect(&"teleported", func() -> void: _have_last = false)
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
	if reason == RideManager.End.PASSENGER_CANCELLED or reason == RideManager.End.DRIVER_CANCELLED: tell("cancel")


func _on_person(k: CrowdField.Walker, event: String) -> void:
	tell(event, VoicePerson.of_walker(k))


# --- The vehicle ---

func _on_collided(strength: float) -> void:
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
		_accel = lerpf(_accel, (absf(speed) - absf(_last_speed)) / dt, blend)
		_side = lerpf(_side, speed * angle_difference(_last_yaw, yaw) / dt, blend)
		_brake_s = _brake_s + dt if _accel < -BRAKE_MPS2 else 0.0
		_turn_s = _turn_s + dt if absf(_side) > TURN_MPS2 else 0.0
		if _brake_s > HARSH_S:
			_brake_s = -3.0
			tell("harsh_brake")
		if _turn_s > HARSH_S:
			_turn_s = -3.0
			tell("harsh_turn")
	else:
		_accel = 0.0
		_side = 0.0
	_have_last = true
	_last_speed = speed
	_last_yaw = yaw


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
		tell("speeding")
	if _state == RideManager.State.DRIVING and fast > 1.5 and fast < 4.5 and _touching(0.0, 9.0).is_empty():
		_slow += dt
		if _slow > SLOW_S:
			_slow = -60.0
			tell("ride_slow")
	elif fast > 6.0: _slow = 0.0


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
