class_name RideManager
extends Node
## The ride state machine. No UI and no Bus: the owner calls setup() once and tick() every physics
## tick, then listens to the signals. The game is saved on every change, so it can be killed anywhere.

enum State {OFFLINE, ONLINE, OFFERED, TO_PICKUP, WAITING, OTP, BOARDING, DRIVING, ARRIVED, PAYMENT, RATING}
enum End {COMPLETED, DECLINED, TIMED_OUT, PASSENGER_CANCELLED, DRIVER_CANCELLED, INTERRUPTED}

## Also sent again for TO_PICKUP when a wrong pin is corrected: ride.pickup has moved.
## `ride` is null in OFFLINE and ONLINE.
signal state_changed(state: int, ride: Ride)
## After a ride leaves the machine, for any reason in End.
signal ride_ended(ride: Ride, reason: int)
## Show with RideDialogue.text(key, args).
signal passenger_said(key: String, args: Dictionary)
signal otp_checked(ok: bool)

const HISTORY_SIZE: int = 30
const RATINGS_KEPT: int = 50
const LANE_CHECK_S: float = 0.5
const KIND_OF_SPEC: Dictionary = {"auto_rickshaw": "auto", "bike": "bike", "car": "car", "e_rickshaw": "erick"}

## Set these before setup() when the defaults are not wanted.
var rules: RideRules = RideRules.new()
## Empty means nothing is saved.
var save_path: String = "user://raasta_raja_save.json"
## Fare class of the player's vehicle, a key of FareCalculator.RATES. Empty: read from vehicle.spec.id.
var vehicle_kind: String = ""

var state: State = State.OFFLINE
var ride: Ride = null
var wallet: Wallet = Wallet.new()
var store: SaveStore = null
var tracker: RatingTracker = null
## True when setup() continued a saved ride.
var resumed: bool = false
var rides_done: int = 0
var rides_cancelled: int = 0
## Newest last: id, name, drop_key, earned (paise), stars_got, stars_given.
var history: Array[Dictionary] = []
## 0 clean, 1 filthy. The vehicle is wiped down when a new shift starts.
var dirt: float = 0.0
## 0 to 1: how much of a bump the seats swallow. Set by the garage.
var comfort: float = 0.0

var _vehicle: Node3D
var _world: Node
var _rng := RandomNumberGenerator.new()
var _state_time: float = 0.0
var _limit: float = 0.0
var _next_id: int = 1
var _offline_after_ride: bool = false
var _ratings: PackedInt32Array = []  ## tenths of a star
var _save_in: float = 0.0
var _lane_in: float = 0.0
var _lane_limit: float = 0.0
var _wrong_side: bool = false
var _quiet_s: float = 0.0


func setup(vehicle: Node3D, world: Node, rng_seed: int) -> void:
	if vehicle_kind == "":
		vehicle_kind = KIND_OF_SPEC.get(str(vehicle.get(&"spec").get(&"id")), "")
	if not FareCalculator.has_kind(vehicle_kind):
		push_error("RideManager: unknown vehicle kind '%s'" % vehicle_kind)
		return
	if is_instance_valid(_vehicle):
		_vehicle.disconnect(&"collided", _on_collided)
		_vehicle.disconnect(&"bumped", _on_bumped)
	_vehicle = vehicle
	_world = world
	_vehicle.connect(&"collided", _on_collided)
	_vehicle.connect(&"bumped", _on_bumped)
	_rng.seed = rng_seed
	RideDialogue.install()
	if save_path != "":
		store = SaveStore.new(save_path)
		store.load_all()
		if store.data.has("wallet"): wallet.restore(store.data.wallet)
		if store.data.has("rides"): _restore(store.data.rides)
	state_changed.emit(state, ride)


func tick(dt: float) -> void:
	if dt <= 0.0 or _vehicle == null: return
	_state_time += dt
	if ride != null:
		_save_in -= dt
		if _save_in <= 0.0: save_now()
	match state:
		State.ONLINE:
			if _state_time >= _limit: _make_offer()
		State.OFFERED:
			if _state_time >= _limit: _end(End.TIMED_OUT)
		State.TO_PICKUP: _tick_to_pickup(dt)
		State.WAITING:
			if _left_passenger(): _enter(State.TO_PICKUP)
			elif _state_time >= _limit: _enter(State.OTP)
		State.OTP:
			if _left_passenger(): _enter(State.TO_PICKUP)
			elif _state_time >= _limit: _passenger_cancels("DLG_CANCEL_LATE")
		State.BOARDING:
			if _left_passenger(): _enter(State.TO_PICKUP)
			elif _state_time >= _limit: boarding_finished()
		State.DRIVING: _tick_driving(dt)
		State.ARRIVED:
			if _state_time >= _limit: _enter(State.PAYMENT)
		State.PAYMENT:
			if _state_time >= _limit: collect_payment()
		State.RATING:
			if _state_time >= _limit: finish_rating(0)


# --- Player actions. Each one is ignored in a state where it makes no sense. ---

func go_online() -> void:
	_offline_after_ride = false
	if state != State.OFFLINE: return
	dirt = 0.0
	_enter(State.ONLINE)


## During a ride this takes effect when the ride is over.
func go_offline() -> void:
	match state:
		State.OFFLINE: return
		State.ONLINE: _enter(State.OFFLINE)
		State.OFFERED:
			_offline_after_ride = true
			_end(End.DECLINED)
		_: _offline_after_ride = true


func accept() -> void:
	if state == State.OFFERED: _enter(State.TO_PICKUP)


func decline() -> void:
	if state == State.OFFERED: _end(End.DECLINED)


## A wrong code never ends the ride; the passenger just repeats it.
func submit_otp(code: String) -> bool:
	if state != State.OTP: return false
	var ok: bool = code.strip_edges() == ride.otp
	ride.otp_tries += 1
	otp_checked.emit(ok)
	if ok:
		_enter(State.BOARDING)
	else:
		_state_time = 0.0
		save_now()
		passenger_said.emit("DLG_OTP_WRONG", {"otp": ride.otp})
	return ok


func boarding_finished() -> void:
	if state == State.BOARDING: _enter(State.DRIVING)


func collect_payment() -> void:
	if state != State.PAYMENT: return
	# post_ride refuses a ride it already holds, so a badly timed kill can never pay twice.
	if not wallet.has_ref(ride.ref()) and not wallet.post_ride(ride.fare, ride.payment_mode, ride.ref()):
		push_error("RideManager: fare of %s could not be booked" % ride.ref())
	var extra: String = "special-%d" % ride.id
	if ride.special_won and not wallet.has_ref(extra): wallet.post(ride.special_paise, "special", extra)
	_enter(State.RATING)


## 1 to 5, or 0 when the player gives none.
func finish_rating(stars_for_passenger: int) -> void:
	if state != State.RATING: return
	ride.passenger_stars = clampi(stars_for_passenger, 0, 5)
	rides_done += 1
	_add_rating(ride.driver_rating)
	history.append({"id": ride.id, "name": ride.passenger_name, "drop_key": ride.drop.name_key,
		"earned": ride.fare.player_paise, "stars_got": ride.driver_rating, "stars_given": ride.passenger_stars})
	if history.size() > HISTORY_SIZE: history.pop_front()
	_end(End.COMPLETED)


## Driver cancel. With the passenger already on board it also costs a one-star rating.
func cancel() -> void:
	match state:
		State.OFFERED: _end(End.DECLINED)
		State.TO_PICKUP, State.WAITING, State.OTP, State.BOARDING:
			rides_cancelled += 1
			_end(End.DRIVER_CANCELLED)
		State.DRIVING:
			rides_cancelled += 1
			_add_rating(1.0)
			_end(End.DRIVER_CANCELLED)


# --- Read by the UI ---

## Seconds until this state times out, for the offer ring. 0 when there is no time-out.
func time_left() -> float:
	if state == State.TO_PICKUP: return maxf(ride.patience_s, 0.0)
	return maxf(_limit - _state_time, 0.0)


## The stop to navigate to, or an empty Dictionary.
func target_stop() -> Dictionary:
	match state:
		State.TO_PICKUP, State.WAITING, State.OTP, State.BOARDING: return ride.pickup
		State.DRIVING, State.ARRIVED: return ride.drop
	return {}


## Average of the latest ratings, 5.0 for a new driver.
func driver_average() -> float:
	if _ratings.is_empty(): return 5.0
	var sum: int = 0
	for r in _ratings: sum += r
	return sum / 10.0 / _ratings.size()


func save_now() -> bool:
	_save_in = rules.autosave_s
	if store == null: return true
	store.data["rides"] = _snapshot()
	store.data["wallet"] = wallet.to_dict()
	return store.flush()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_WM_GO_BACK_REQUEST:
			if _vehicle != null: save_now()


# --- States ---

func _enter(next: State) -> void:
	var from: State = state
	state = next
	_state_time = 0.0
	_limit = 0.0
	var line: String = ""
	var args: Dictionary = {}
	match next:
		State.ONLINE: _limit = _rng.randf_range(rules.offer_wait_min_s, rules.offer_wait_max_s)
		State.OFFERED: _limit = rules.offer_timeout_s
		State.WAITING: _limit = _rng.randf_range(rules.notice_min_s, rules.notice_max_s)
		State.OTP:
			_limit = rules.otp_timeout_s
			line = "DLG_OTP"
			args = {"otp": ride.otp}
		State.BOARDING:
			_limit = rules.boarding_timeout_s
			line = RideDialogue.mood_line("GREET", ride.mood)
		State.DRIVING:
			_limit = _driving_limit()
			_start_tracker()
			line = RideDialogue.mood_line("START", ride.mood)
		State.ARRIVED:
			_limit = rules.arrived_s
			_close_trip()
			line = "DLG_ARRIVE_QUICK" if ride.mood == "hurry" and tracker.time_s < ride.estimate_s else "DLG_ARRIVE"
		State.PAYMENT:
			_limit = rules.payment_timeout_s
			line = "DLG_PAY_" + ride.payment_mode.to_upper()
		State.RATING:
			_limit = rules.rating_timeout_s
			line = _thanks_line()
	save_now()
	state_changed.emit(state, ride)
	# A listener may already have moved the machine on.
	if line != "" and state == next and from != next: passenger_said.emit(line, args)


func _end(reason: End) -> void:
	var ended: Ride = ride
	ride = null
	tracker = null
	var stop_shift: bool = _offline_after_ride
	_offline_after_ride = false
	_enter(State.OFFLINE if stop_shift else State.ONLINE)
	ride_ended.emit(ended, reason)


func _passenger_cancels(line: String) -> void:
	passenger_said.emit(line, {})
	_end(End.PASSENGER_CANCELLED)


func _tick_to_pickup(dt: float) -> void:
	ride.patience_s -= dt
	if _arrived_at(ride.passenger_stop()):
		if not ride.true_pickup.is_empty():
			ride.pickup = ride.true_pickup
			ride.true_pickup = {}
		_enter(State.WAITING)
	elif not ride.true_pickup.is_empty() and _arrived_at(ride.pickup):
		_correct_pin()
	elif ride.patience_s <= 0.0:
		_passenger_cancels("DLG_CANCEL_PLAN" if ride.plan_changes else "DLG_CANCEL_LATE")


## Exit "wrong pin": nobody is here, so the passenger sends a hint and the pickup moves.
func _correct_pin() -> void:
	var metres: int = roundi((ride.true_pickup.position as Vector3).distance_to(ride.pickup.position))
	ride.pickup = ride.true_pickup
	ride.true_pickup = {}
	ride.patience_s += rules.wrong_pin_patience_s
	var line: String = "DLG_PIN_%d" % (1 + ride.id % 2)
	var args: Dictionary = {"place_key": ride.pickup.name_key, "metres": metres}
	_enter(State.TO_PICKUP)
	passenger_said.emit(line, args)


func _tick_driving(dt: float) -> void:
	var speed: float = _vehicle.get(&"speed_mps")
	_lane_in -= dt
	if _lane_in <= 0.0:
		_lane_in = LANE_CHECK_S
		_check_lane(speed)
	tracker.tick(dt, speed, _vehicle.global_rotation.y, _lane_limit, _wrong_side)
	dirt = minf(1.0, dirt + rules.dirt_per_km * absf(speed) * dt / 1000.0)
	_quiet_s -= dt
	if _arrived_at(ride.drop):
		_enter(State.ARRIVED)
		return
	if _state_time >= _limit:
		_add_rating(1.0)
		_passenger_cancels("DLG_CANCEL_TRIP")
		return
	if _wrong_side: _complain("DLG_WRONG_SIDE")
	elif _lane_limit > 0.0 and absf(speed) > _lane_limit * 1.25 + RatingTracker.SPEED_MARGIN_MPS: _complain("DLG_SPEEDING")
	elif ride.chats_said < 2 and tracker.distance_m > ride.distance_m * (0.25 + 0.35 * ride.chats_said):
		ride.chats_said += 1
		_quiet_s = maxf(_quiet_s, 5.0)
		passenger_said.emit(RideDialogue.mood_line("CHAT", ride.mood, ride.chats_said), {})


func _check_lane(speed: float) -> void:
	var lane: Dictionary = _graph().call(&"nearest_lane", _vehicle.global_position)
	if lane.is_empty():  # far off the road network
		_lane_limit = 0.0
		_wrong_side = false
		return
	_lane_limit = lane.limit_mps
	var forward: Vector3 = -_vehicle.global_basis.z
	_wrong_side = speed > 3.0 and forward.dot((lane.direction as Vector3).normalized()) < -0.7


func _start_tracker() -> void:
	tracker = RatingTracker.new()
	tracker.begin(rules, ride.estimate_s, ride.distance_m, dirt)
	_lane_in = 0.0
	_quiet_s = 0.0


func _driving_limit() -> float:
	return maxf(rules.driving_timeout_min_s, ride.estimate_s * rules.driving_timeout_factor)


## Rating, tip and fare are fixed on arrival, so nothing can be re-rolled by restarting the app.
## Distance is billed by the suggested route and time is capped: detours never pay more.
func _close_trip() -> void:
	ride.driver_rating = tracker.stars(ride.mood)
	SpecialRides.settle(self)
	var tip: int = 0
	if ride.driver_rating >= 4.5: tip = rules.tips_great[_rng.randi_range(0, rules.tips_great.size() - 1)] * 100
	elif ride.driver_rating >= 3.8: tip = rules.tips_good[_rng.randi_range(0, rules.tips_good.size() - 1)] * 100
	var seconds: int = roundi(minf(tracker.time_s, ride.estimate_s * rules.billed_time_cap))
	ride.fare = FareCalculator.compute(ride.vehicle_kind, ride.distance_m, seconds, ride.surge_pct, tip)
	if ride.payment_mode == Ride.CASH:
		# Nobody pays paise in cash: the passenger rounds up to a whole rupee.
		var odd: int = ride.fare.total_due_paise() % 100
		if odd > 0: FareCalculator.set_tip(ride.fare, tip + 100 - odd)


func _thanks_line() -> String:
	if ride.driver_rating < 3.5: return "DLG_THANKS_BAD"
	if ride.fare.tip_paise >= 500: return "DLG_THANKS_TIP"
	return "DLG_THANKS_GOOD" if ride.driver_rating >= 4.5 else "DLG_THANKS_OK"


func _complain(key: String) -> void:
	if _quiet_s > 0.0: return
	_quiet_s = rules.complaint_gap_s
	passenger_said.emit(key, {})


func _on_collided(strength: float) -> void:
	if state != State.DRIVING: return
	tracker.add_collision(strength)
	_complain("DLG_CRASH")


func _on_bumped(strength: float) -> void:
	if state != State.DRIVING: return
	tracker.add_bump(strength * (1.0 - comfort))
	dirt = minf(1.0, dirt + rules.dirt_per_bump)
	if strength >= rules.complaint_bump_mps: _complain("DLG_BUMP_%d" % (1 + tracker.bumps % 2))


func _add_rating(stars: float) -> void:
	_ratings.append(roundi(stars * 10.0))
	if _ratings.size() > RATINGS_KEPT: _ratings.remove_at(0)


func _arrived_at(stop: Dictionary) -> bool:
	return absf(_vehicle.get(&"speed_mps")) * 3.6 < rules.arrive_speed_kmh and _near(stop, rules.arrive_radius_m)


func _left_passenger() -> bool:
	return not _near(ride.pickup, rules.leave_radius_m)


func _near(stop: Dictionary, radius: float) -> bool:
	var d: Vector3 = _vehicle.global_position - (stop.position as Vector3)
	return absf(d.y) <= rules.arrive_height_m and d.x * d.x + d.z * d.z <= radius * radius


# --- Offers ---

func _graph() -> Object:
	return _world.get(&"graph")


## Road distance in metres, or -1 when there is no way through.
func _road_m(from: Vector3, to: Vector3) -> float:
	var route: PackedVector3Array = _graph().call(&"find_route", from, to)
	return _graph().call(&"route_length", route) if not route.is_empty() else -1.0


## A stop, plus the road distance to it as "road_m". Tries again closer in for a small map.
func _find_stop(near: Vector3, min_m: float, max_m: float, floor_m: float) -> Dictionary:
	for i in 6:
		var stop: Dictionary = _world.call(&"random_stop", _rng, near, min_m * pow(0.6, i), max_m)
		if stop.is_empty(): continue
		var road: float = _road_m(near, stop.position)
		if road >= floor_m: return {"stop": stop, "road_m": road}
	return {}


func _make_offer() -> void:
	var here: Vector3 = _vehicle.global_position
	var to_pickup: Dictionary = _find_stop(here, rules.pickup_min_m, rules.pickup_max_m, 0.0)
	var trip: Dictionary = {}
	if not to_pickup.is_empty():
		trip = _find_stop(to_pickup.stop.position, rules.drop_min_m, rules.drop_max_m, rules.ride_floor_m)
	if trip.is_empty():
		push_warning("RideManager: no reachable stops near %s, trying again" % here)
		_state_time = 0.0
		return
	var r := Ride.new()
	r.id = _next_id
	_next_id += 1
	r.vehicle_kind = vehicle_kind
	var p: Dictionary = PassengerGenerator.generate(_rng, vehicle_kind)
	r.passenger_name = p.name
	r.mood = p.mood
	r.passenger_rating = p.rating
	r.look_seed = p.look_seed
	r.pickup = to_pickup.stop
	r.drop = trip.stop
	r.pickup_distance_m = roundi(to_pickup.road_m)
	r.distance_m = roundi(trip.road_m)
	r.estimate_s = rules.estimate_s(vehicle_kind, trip.road_m)
	r.surge_pct = rules.surge_choices[_rng.randi_range(0, rules.surge_choices.size() - 1)]
	r.fare_estimate_paise = FareCalculator.compute(vehicle_kind, r.distance_m, roundi(r.estimate_s), r.surge_pct).gross_paise
	r.otp = "%04d" % _rng.randi_range(0, 9999)
	r.payment_mode = Ride.CASH if _rng.randf() < rules.cash_chance else Ride.CHUKAVI_QR
	r.patience_s = rules.patience_base_s + rules.patience_eta_factor * rules.estimate_s(vehicle_kind, to_pickup.road_m)
	if _rng.randf() < rules.cancel_chance:
		r.plan_changes = true
		r.patience_s = _rng.randf_range(rules.cancel_min_s, rules.cancel_max_s)
	if _rng.randf() < rules.wrong_pin_chance: _misplace_pin(r)
	SpecialRides.give(r, rides_done)
	ride = r
	_enter(State.OFFERED)


## The passenger really stands at r.pickup; the pin shown to the driver is somewhere near it.
func _misplace_pin(r: Ride) -> void:
	var wrong: Dictionary = _world.call(&"random_stop", _rng, r.pickup.position, rules.wrong_pin_min_m, rules.wrong_pin_max_m)
	if wrong.is_empty(): return
	var off: float = (wrong.position as Vector3).distance_to(r.pickup.position)
	if off <= rules.arrive_radius_m or off > rules.wrong_pin_max_m: return
	if _road_m(_vehicle.global_position, wrong.position) < 0.0 or _road_m(wrong.position, r.pickup.position) < 0.0: return
	r.true_pickup = r.pickup
	r.pickup = wrong
	r.pin_was_wrong = true


# --- Saving ---

func _snapshot() -> Dictionary:
	var p: Vector3 = _vehicle.global_position
	var past: Array = []
	for h in history:
		var row: Dictionary = h.duplicate()
		row.earned = SaveStore.pack_int(h.earned)
		past.append(row)
	return {
		"state": State.keys()[state], "state_time": _state_time, "limit": _limit,
		"ride": ride.to_dict() if ride != null else {},
		"tracker": tracker.to_dict() if tracker != null else {},
		"rng": SaveStore.pack_int(_rng.state), "next_id": _next_id,
		"offline_after": _offline_after_ride, "dirt": dirt, "ratings": Array(_ratings),
		"done": rides_done, "cancelled": rides_cancelled, "history": past,
		"vehicle": [p.x, p.y, p.z, _vehicle.global_rotation.y], "city": _city(),
	}


func _restore(d: Dictionary) -> void:
	_rng.state = SaveStore.unpack_int(d.rng)
	_next_id = int(d.next_id)
	dirt = d.dirt
	rides_done = int(d.done)
	rides_cancelled = int(d.cancelled)
	_ratings = PackedInt32Array(d.ratings)
	history.clear()
	for row: Dictionary in d.history:
		history.append({"id": int(row.id), "name": row.name, "drop_key": row.drop_key,
			"earned": SaveStore.unpack_int(row.earned), "stars_got": float(row.stars_got), "stars_given": int(row.stars_given)})
	var saved: State = State.get(d.state, State.OFFLINE)
	# Another city: money, ratings and history go along, the ride and the place on the map stay behind.
	if d.get("city", _city()) != _city(): return
	if saved == State.OFFLINE: return
	if saved == State.ONLINE:
		_resume_at(saved, d)
		return
	var r: Ride = Ride.from_dict(d.ride)
	if r == null or not _can_continue(r, saved, d.vehicle):
		# The map changed since the save. The money is safe; only this ride is dropped.
		push_warning("RideManager: the saved ride no longer fits this map")
		state = State.ONLINE
		_limit = rules.offer_wait_min_s
		return
	ride = r
	resumed = true
	_offline_after_ride = d.offline_after
	_resume_at(saved, d)
	if not (d.tracker as Dictionary).is_empty():
		_start_tracker()
		tracker.restore(d.tracker)


func _city() -> String:
	var pack: Variant = _world.get(&"pack")
	return str(pack.id) if pack is CityPack else ""


func _resume_at(saved: State, d: Dictionary) -> void:
	state = saved
	_state_time = d.state_time
	_limit = d.limit
	_save_in = rules.autosave_s
	var at := Vector3(d.vehicle[0], d.vehicle[1], d.vehicle[2])
	var lane: Dictionary = _graph().call(&"nearest_lane", at)
	if lane.is_empty() or float(lane.distance) > rules.resume_road_m: return
	_vehicle.call(&"teleport", Transform3D(Basis(Vector3.UP, d.vehicle[3]), at))


func _can_continue(r: Ride, saved: State, at: Array) -> bool:
	if saved >= State.ARRIVED: return true
	var here := Vector3(at[0], at[1], at[2])
	var goal: Vector3 = r.drop.position if saved == State.DRIVING else r.pickup.position
	return _road_m(here, goal) >= 0.0 and _road_m(r.pickup.position, r.drop.position) >= 0.0
