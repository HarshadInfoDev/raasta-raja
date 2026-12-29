extends TestCase
## Memos, judged on the real road graph of the city, with a vehicle that is moved by hand.
const FakeVehicle := preload("res://tests/rides/fake_vehicle.gd")
const DT := 1.0 / 60.0

class RoadsOnly extends Node:
	var graph: RoadGraph

var car: FakeVehicle
var roads: RoadsOnly
var g: RoadGraph
var law: TrafficRules
var wallet: Wallet
var memos: Array[Memo] = []


func _begin(start_paise: int = 100000) -> void:
	roads = RoadsOnly.new()
	roads.graph = RoadGraph.new(RoadLayout.new(load("res://world/packs/sabarpur.tres") as CityPack))
	add_child(roads)
	g = roads.graph
	car = FakeVehicle.new()
	add_child(car)
	wallet = Wallet.new()
	if start_paise > 0: wallet.post(start_paise, "gift")
	law = TrafficRules.new()
	add_child(law)
	law.setup(car, roads, wallet)
	law.memo_issued.connect(func(m: Memo) -> void: memos.append(m))


func _signal_lane() -> RoadGraph.Seg:
	for s in g.lanes:
		if (g.layout.nodes[s.end_node] as RoadLayout.JNode).signalled and s.length > 40.0: return s
	check(false, "the city has no signal")
	return null


func _set_light(lane: RoadGraph.Seg, want: int) -> void:
	for i in 1000:
		g.signal_time = i * 0.1
		if g.light_for(lane) == want:
			# a little into the phase, so that it does not change at once
			g.signal_time += 0.3
			if g.light_for(lane) == want: return
	check(false, "the light never shows %d" % want)


## Puts the vehicle's nose at `nose_s` of the lane, `side` metres right of its middle.
func _put(lane: RoadGraph.Seg, nose_s: float, side: float = 0.0, back: bool = false) -> void:
	var s := nose_s - TrafficRules.DEFAULT_NOSE_M
	var d := lane.dir(s)
	car.global_transform = Transform3D(Basis.looking_at(-d if back else d, Vector3.UP), lane.at(s) + Vector3(-d.z, 0, d.x) * side)


## Moves the nose from one station to another. Throttle as given. Returns where it stopped.
func _roll(lane: RoadGraph.Seg, from: float, to: float, mps: float, throttle: float = 1.0, side: float = 0.0) -> void:
	car.input.throttle = throttle
	var s := from
	while absf(to - s) > 0.001:
		s = move_toward(s, to, mps * DT)
		car.speed_mps = mps * signf(to - from)
		_put(lane, s, side)
		law.tick(DT)
	car.speed_mps = 0.0


func _wait(seconds: float) -> void:
	car.input.throttle = 0.0
	car.speed_mps = 0.0
	for i in int(seconds / DT): law.tick(DT)


func test_red_gives_one_memo_at_once() -> void:
	_begin()
	var lane := _signal_lane()
	_set_light(lane, 2)
	_roll(lane, lane.stop_s - 15.0, lane.stop_s + law.rules.signal_over_m - 0.2, 8.0)
	equal(memos.size(), 0, "not before the vehicle is clearly over")
	_roll(lane, lane.stop_s + law.rules.signal_over_m - 0.2, lane.stop_s + law.rules.signal_over_m + 0.2, 8.0)
	equal(memos.size(), 1, "memo within half a metre more")
	if memos.is_empty(): return
	equal([memos[0].kind, memos[0].number, memos[0].fine_paise, memos[0].unpaid_paise], ["signal", 1, law.rules.fine_signal_paise, 0], "memo")
	equal(wallet.balance_paise, 100000 - law.rules.fine_signal_paise, "fine paid")
	equal([wallet.ledger()[-1].reason, wallet.ledger()[-1].amount], ["fine", -law.rules.fine_signal_paise], "through the ledger")
	equal(wallet.ledger_sum(), wallet.balance_paise, "ledger adds up")


func test_not_twice_for_one_crossing() -> void:
	_begin()
	var lane := _signal_lane()
	_set_light(lane, 2)
	var line := lane.stop_s
	_roll(lane, line - 10.0, line + 5.0, 6.0)
	equal(memos.size(), 1, "first")
	_roll(lane, line + 5.0, line - 6.0, 3.0, 0.0)  # backs up and tries again
	_roll(lane, line - 6.0, line + 6.0, 6.0)
	equal(memos.size(), 1, "the same crossing is not fined twice")
	_roll(lane, line - 35.0, line + 5.0, 6.0)
	equal(memos.size(), 2, "a new crossing after leaving is")


func test_green_and_yellow_are_free() -> void:
	for light: int in [0, 1]:
		_begin()
		var lane := _signal_lane()
		_set_light(lane, light)
		_roll(lane, lane.stop_s - 10.0, lane.stop_s + 8.0, 8.0)
		equal(memos.size(), 0, "light %d" % light)


func test_yellow_that_turns_red_behind_the_line_is_free() -> void:
	_begin()
	var lane := _signal_lane()
	_set_light(lane, 1)
	_roll(lane, lane.stop_s - 5.0, lane.stop_s + 0.5, 8.0)
	_set_light(lane, 2)
	_roll(lane, lane.stop_s + 0.5, lane.stop_s + 9.0, 8.0)
	equal(memos.size(), 0, "crossed on yellow")


func test_stopping_just_over_the_line_is_free() -> void:
	_begin()
	var lane := _signal_lane()
	_set_light(lane, 2)
	_roll(lane, lane.stop_s - 10.0, lane.stop_s + 1.5, 5.0)
	_wait(3.0)
	equal(memos.size(), 0, "standing 1.5 m over")
	_set_light(lane, 0)
	_roll(lane, lane.stop_s + 1.5, lane.stop_s + 9.0, 5.0)
	equal(memos.size(), 0, "and going on green")


func test_going_on_from_just_over_the_line_on_red_is_not_free() -> void:
	_begin()
	var lane := _signal_lane()
	_set_light(lane, 2)
	_roll(lane, lane.stop_s - 10.0, lane.stop_s + 1.0, 5.0)
	_wait(1.0)
	_roll(lane, lane.stop_s + 1.0, lane.stop_s + 5.0, 5.0)
	equal(memos.size(), 1, "stopped, then jumped it")


func test_being_pushed_is_free() -> void:
	_begin()
	var lane := _signal_lane()
	_set_light(lane, 2)
	_roll(lane, lane.stop_s - 10.0, lane.stop_s - 0.5, 5.0)
	_wait(1.0)
	_roll(lane, lane.stop_s - 0.5, lane.stop_s + 4.0, 3.0, 0.0)  # moving without any throttle
	equal(memos.size(), 0, "shoved over the line")
	_roll(lane, lane.stop_s + 4.0, lane.stop_s + 9.0, 5.0)
	equal(memos.size(), 0, "and may clear the junction")


func test_coasting_over_is_not_being_pushed() -> void:
	_begin()
	var lane := _signal_lane()
	_set_light(lane, 2)
	_roll(lane, lane.stop_s - 12.0, lane.stop_s - 6.0, 8.0)
	car.speed_mps = 8.0
	_roll(lane, lane.stop_s - 6.0, lane.stop_s + 4.0, 7.5, 0.0)
	equal(memos.size(), 1, "own speed carried it over")


func test_driving_beside_the_lane_does_not_dodge_the_light() -> void:
	_begin()
	var lane := _signal_lane()
	_set_light(lane, 2)
	_roll(lane, lane.stop_s - 10.0, lane.stop_s + 4.0, 6.0, 1.0, lane.edge.half)
	equal(memos.size(), 1, "crossed on the other side of the road")


func test_teleport_is_free() -> void:
	_begin()
	var lane := _signal_lane()
	_set_light(lane, 2)
	_put(lane, lane.stop_s - 10.0)
	law.tick(DT)
	_put(lane, lane.stop_s + 5.0)
	law.tick(DT)
	_wait(0.5)
	equal(memos.size(), 0, "a rescue over the line")


func test_every_signalled_arm_is_watched() -> void:
	_begin()
	var seen := 0
	for lane in g.lanes:
		if not (g.layout.nodes[lane.end_node] as RoadLayout.JNode).signalled: continue
		seen += 1
		law.setup(car, roads, wallet)
		memos.clear()
		_set_light(lane, 2)
		_roll(lane, lane.stop_s - 8.0, lane.stop_s + 4.0, 8.0)
		equal(memos.size(), 1, "lane %d" % lane.id)
	check(seen >= 4, "only %d arms" % seen)


# --- Wrong side ---

func _long_lane(limit_kmh: float, divided: bool, one_way: bool = false) -> RoadGraph.Seg:
	for s in g.lanes:
		if s.length > 75.0 and s.index == s.count - 1 and s.edge.one_way == one_way and (s.edge.median > 0.0) == divided and s.limit * 3.6 >= limit_kmh: return s
	check(false, "no such road")
	return null


func _oncoming_side(lane: RoadGraph.Seg) -> float:
	return lane.edge.lane_w + lane.edge.median


func test_wrong_side() -> void:
	_begin()
	var lane := _long_lane(38.0, false)
	_roll(lane, 12.0, 12.0 + law.rules.wrong_side_m - 6.0, 9.0, 1.0, _oncoming_side(lane))
	equal(memos.size(), 0, "a long overtake is allowed")
	_begin()
	lane = _long_lane(38.0, false)
	_roll(lane, 12.0, 12.0 + law.rules.wrong_side_m + 12.0, 9.0, 1.0, _oncoming_side(lane))
	equal([memos.size(), memos[0].kind if memos.size() > 0 else ""], [1, "wrong_side"], "staying there is not")


func test_overtake_and_return_is_free() -> void:
	_begin()
	var lane := _long_lane(38.0, false)
	var side := _oncoming_side(lane)
	for i in 3:
		_roll(lane, 10.0, 40.0, 8.0, 1.0, side)
		_roll(lane, 40.0, 60.0, 8.0, 1.0, 0.0)
	equal(memos.size(), 0, "three honest overtakes")


func test_own_side_is_free() -> void:
	_begin()
	for lane in g.lanes:
		if lane.length > 60.0: _roll(lane, 5.0, lane.stop_s - 1.0, 9.0)
	equal(memos.size(), 0, "own lanes of the whole city")


func test_divided_road_is_stricter_and_one_memo_per_time() -> void:
	_begin()
	var lane := _long_lane(38.0, true)
	_roll(lane, 12.0, lane.length - 12.0, 7.0, 1.0, _oncoming_side(lane))
	equal(memos.size(), 1, "one memo, however far it goes on")


func test_small_streets_are_shared() -> void:
	_begin()
	var narrow: RoadGraph.Seg = null
	for s in g.lanes: if s.length > 75.0 and not s.edge.one_way and s.limit * 3.6 < 30.0: narrow = s
	check(narrow != null, "the city has a small street")
	if narrow != null: _roll(narrow, 10.0, 70.0, 6.0, 1.0, _oncoming_side(narrow))
	equal(memos.size(), 0, "everybody uses the middle of a small street")


func test_against_a_big_one_way_road() -> void:
	_begin()
	var lane := _long_lane(0.0, false, true)
	for s in g.lanes: if s.edge.one_way: s.limit = 40.0 / 3.6  # the city's own one-way street is a small one
	car.input.throttle = 1.0
	for i in int(50.0 / (7.0 * DT)):
		car.speed_mps = 7.0
		_put(lane, 65.0 - i * 7.0 * DT, 0.0, true)
		law.tick(DT)
	equal([memos.size(), memos[0].kind if memos.size() > 0 else ""], [1, "wrong_side"], "driving against the arrow")


# --- Speeding ---

func test_speeding_needs_time_and_a_clear_excess() -> void:
	_begin()
	var lane := _long_lane(38.0, true)
	var allowed := lane.limit * 1.25 + 2.0
	_roll(lane, 0.0, lane.length - 20.0, allowed - 0.3)
	equal(memos.size(), 0, "a little over the limit")
	law.setup(car, roads, wallet)
	_roll(lane, 0.0, (allowed + 3.0) * (law.rules.speeding_s - 0.4), allowed + 3.0)
	equal(memos.size(), 0, "a short burst")
	_loop(lane, allowed + 3.0, 12.0)
	equal([memos.size(), memos[0].kind if memos.size() > 0 else ""], [1, "speeding"], "holding it: one memo")
	if memos.size() > 0: equal(memos[0].args, {"speed": roundi((allowed + 3.0) * 3.6), "limit": roundi(lane.limit * 3.6)}, "the slip can name both speeds")
	_loop(lane, 5.0, law.rules.speeding_forget_s + 7.0)
	_loop(lane, allowed + 3.0, 5.0)
	equal(memos.size(), 2, "a second time after slowing down")


## Holds a speed on the spot, as on a road that never ends.
func _loop(lane: RoadGraph.Seg, mps: float, seconds: float) -> void:
	car.input.throttle = 1.0
	_put(lane, lane.length * 0.4)
	for i in int(seconds / DT):
		car.speed_mps = mps
		law.tick(DT)


func test_no_speeding_memo_at_town_speed() -> void:
	_begin()
	for s in g.lanes:
		if s.limit * 3.6 < 23.0:
			_loop(s, law.rules.speeding_floor_mps - 0.2, 5.0)
			break
	equal(memos.size(), 0, "35 km/h in a lane")


# --- Money ---

func test_fine_never_goes_below_zero_and_dues_come_from_the_next_fare() -> void:
	var w := Wallet.new()
	w.post(2000, "gift")
	equal(w.charge_fine(5000), 3000, "unpaid part")
	equal([w.balance_paise, w.dues_paise, w.memo_count], [0, 3000, 1], "empty, not negative")
	equal(w.charge_fine(5000), 5000, "nothing left for the second")
	equal([w.balance_paise, w.dues_paise], [0, 8000], "dues add up")
	var fare := FareCalculator.compute("bike", 2000, 300, 100, 500)
	check(w.post_ride(fare, Ride.CASH, "ride-1"), "fare booked")
	var half: int = fare.player_paise / 2
	equal([w.balance_paise, w.dues_paise], [fare.player_paise - half, 8000 - half], "half of the first fare, the driver keeps the rest")
	for i in 6: w.post_ride(fare, Ride.CASH, "ride-%d" % (i + 2))
	equal([w.balance_paise, w.dues_paise], [7 * fare.player_paise - 8000, 0], "paid off to the paisa, and no more")
	equal(w.ledger_sum(), w.balance_paise, "ledger adds up")


func test_wallet_signals_match_the_balance() -> void:
	var w := Wallet.new()
	var sum := [0]
	w.changed.connect(func(balance: int, delta: int, _r: String) -> void:
		sum[0] += delta
		check(balance >= 0, "balance below zero"))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 500:
		if rng.randf() < 0.5: w.post_ride(FareCalculator.compute("auto", rng.randi_range(100, 4000), rng.randi_range(30, 900), 100, 0), Ride.CASH, "ride-%d" % i)
		else: w.charge_fine(rng.randi_range(1, 20000))
		if w.balance_paise != sum[0] or w.balance_paise != w.ledger_sum() or w.dues_paise < 0:
			check(false, "wrong after change %d" % i)
			return


func test_dues_are_saved_and_old_saves_load() -> void:
	var w := Wallet.new()
	w.post(1000, "gift")
	w.charge_fine(5000)
	var copy := Wallet.new()
	copy.restore(JSON.parse_string(JSON.stringify(w.to_dict())))
	equal([copy.balance_paise, copy.dues_paise, copy.memo_count], [0, 4000, 1], "after a restart")
	var old: Dictionary = {"balance": "700", "ledger": [["1", "700", "gift", "", "0"]]}
	copy.restore(JSON.parse_string(JSON.stringify(old)))
	equal([copy.balance_paise, copy.dues_paise, copy.memo_count], [700, 0, 0], "a save from version 0.1.1")


func test_memo_texts() -> void:
	RideDialogue.install()
	var before := TranslationServer.get_locale()
	for locale in RideDialogue.LOCALES:
		TranslationServer.set_locale(locale)
		for kind in Memo.KINDS:
			var jokes := {}
			for n in Memo.JOKES:
				var m := Memo.make(kind, n + 1, 5000, 0, {"speed": 62, "limit": 45})
				var title := RideDialogue.text(m.title_key, m.args)
				check(title != m.title_key and not title.contains("{"), "%s in %s" % [m.title_key, locale])
				jokes[RideDialogue.text(m.joke_key)] = true
				check(RideDialogue.text(m.joke_key) != m.joke_key, "%s in %s" % [m.joke_key, locale])
			equal(jokes.size(), Memo.JOKES, "different jokes for %s in %s" % [kind, locale])
	TranslationServer.set_locale(before)
