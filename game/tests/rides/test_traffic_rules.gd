extends TestCase
## Uses the real road graph of the real city pack, with a fake vehicle placed on its lanes.
const FakeVehicle := preload("res://tests/rides/fake_vehicle.gd")
const DT := 1.0 / 60.0

class City extends Node:
	var graph: RoadGraph

static var _graph: RoadGraph
var car: FakeVehicle
var city: City
var wallet: Wallet
var law: TrafficRules
var memos: Array[Memo] = []


func _begin(balance: int = 100000) -> void:
	if _graph == null: _graph = RoadGraph.new(RoadLayout.new(load("res://world/packs/sabarpur.tres") as CityPack))
	for n: Node in [law, car, city]:
		if n != null: n.free()
	memos.clear()
	city = City.new()
	city.graph = _graph
	add_child(city)
	car = FakeVehicle.new()
	add_child(car)
	car.input.throttle = 0.5
	wallet = Wallet.new()
	if balance > 0: wallet.post(balance, "start")
	law = TrafficRules.new()
	add_child(law)
	law.setup(car, city, wallet)
	law.memo_issued.connect(func(m: Memo) -> void: memos.append(m))


func _signal_lane() -> RoadGraph.Seg:
	for l in _graph.lanes:
		if _graph.layout.nodes[l.end_node].signalled and l.length > 45.0: return l
	check(false, "the city has a signal")
	return null


## Holds the light of a lane at 0 green, 1 yellow or 2 red.
func _light(lane: RoadGraph.Seg, want: int) -> void:
	for i in 4000:
		if _graph.light_for(lane) == want: return
		_graph.advance_signals(0.05)
	check(false, "light %d never came" % want)


## Moves along the lane from one station to another. flip = against the direction of the lane.
func _go(lane: RoadGraph.Seg, from: float, to: float, mps: float, flip: bool = false) -> void:
	var s := from
	while absf(s - to) > 0.001 and mps != 0.0:
		s = move_toward(s, to, absf(mps) * DT)
		_put(lane, s, mps, flip)
		law.tick(DT)


func _put(lane: RoadGraph.Seg, s: float, mps: float, flip: bool = false) -> void:
	var dir := lane.dir(s) * (-1.0 if flip else 1.0)
	car.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), lane.at(s))
	car.speed_mps = mps


func _stand(seconds: float) -> void:
	car.speed_mps = 0.0
	for i in ceili(seconds / DT): law.tick(DT)


func test_red_gives_exactly_one_memo() -> void:
	_begin()
	var lane := _signal_lane()
	_light(lane, 2)
	_go(lane, lane.length - 35.0, lane.length + 12.0, 8.0)
	equal(memos.size(), 1, "one crossing, one memo")
	if memos.is_empty(): return
	equal([memos[0].kind, memos[0].fine_paise, memos[0].number], ["signal", 5000, 1], "memo")
	equal(wallet.balance_paise, 95000, "fine paid")
	equal(wallet.ledger()[-1].reason, "memo_signal", "ledger")
	# Back over the line and across once more at the same junction.
	_go(lane, lane.length + 12.0, lane.length - 9.0, -3.0)
	_go(lane, lane.length - 9.0, lane.length + 12.0, 8.0)
	equal(memos.size(), 1, "the same crossing is not booked twice")
	# A real second offence later on is.
	_put(lane, 2.0, 0.0)
	_stand(2.0)
	_go(lane, 2.0, lane.length + 12.0, 8.0)
	equal(memos.size(), 2, "coming back round and doing it again")


func test_every_signal_lane_can_catch() -> void:
	_begin()
	var n := 0
	for lane in _graph.lanes:
		if not _graph.layout.nodes[lane.end_node].signalled or lane.length < 30.0: continue
		n += 1
		_begin()
		_light(lane, 2)
		_go(lane, lane.length - 25.0, lane.length + 8.0, 7.0)
		equal(memos.size(), 1, "lane %d into %s" % [lane.id, lane.end_node])
	check(n >= 4, "lanes tried: %d" % n)


func test_green_and_yellow_give_none() -> void:
	for want: int in [0, 1]:
		_begin()
		var lane := _signal_lane()
		_light(lane, want)
		_go(lane, lane.length - 35.0, lane.length + 12.0, 8.0)
		equal(memos.size(), 0, "light %d" % want)
	# The nose passes on yellow and the light turns red while the vehicle is still crossing.
	_begin()
	var lane := _signal_lane()
	_light(lane, 1)
	_go(lane, lane.length - 20.0, lane.stop_s + 0.5, 8.0)
	_light(lane, 2)
	_go(lane, lane.stop_s + 0.5, lane.length + 12.0, 8.0)
	equal(memos.size(), 0, "caught out by the change")


func test_stopping_just_past_the_line() -> void:
	_begin()
	var lane := _signal_lane()
	_light(lane, 2)
	_go(lane, lane.length - 35.0, lane.stop_s + 1.5, 7.0)
	_stand(3.0)
	equal(memos.size(), 0, "a little over the line is fine")
	_light(lane, 0)
	_go(lane, lane.stop_s + 1.5, lane.length + 12.0, 6.0)
	equal(memos.size(), 0, "and leaving on green too")
	_begin()
	_light(lane, 1)
	_go(lane, lane.length - 35.0, lane.stop_s + 1.5, 7.0)
	_stand(1.0)
	_light(lane, 2)
	_stand(0.5)
	_go(lane, lane.stop_s + 1.5, lane.length + 12.0, 6.0)
	equal(memos.size(), 1, "but leaving from there on red is not")


func test_reversing_and_being_pushed() -> void:
	_begin()
	var lane := _signal_lane()
	_light(lane, 2)
	_go(lane, lane.length - 20.0, lane.length + 12.0, -4.0, true)
	equal(memos.size(), 0, "backwards through the junction")
	_begin()
	_go(lane, lane.length - 35.0, lane.stop_s - 1.5, 7.0)
	_stand(1.0)
	car.input.throttle = 0.0
	_go(lane, lane.stop_s - 1.5, lane.length + 12.0, 3.0)
	equal(memos.size(), 0, "shoved while standing with the throttle closed")
	_begin()
	_go(lane, lane.length - 35.0, lane.stop_s - 1.5, 7.0)
	car.collided.emit(3.0)
	_go(lane, lane.stop_s - 1.5, lane.length + 12.0, 7.0)
	equal(memos.size(), 0, "hit from behind at the line")


func test_empty_wallet() -> void:
	_begin(0)
	var lane := _signal_lane()
	_light(lane, 2)
	_go(lane, lane.length - 35.0, lane.length + 12.0, 8.0)
	equal(memos.size(), 1, "memo all the same")
	equal([wallet.balance_paise, wallet.dues_paise], [0, 5000], "owed, not below zero")
	if not memos.is_empty(): equal(memos[0].unpaid_paise, 5000, "the slip can say so")


func _two_way_lane(min_m: float) -> RoadGraph.Seg:
	for l in _graph.lanes:
		if not l.edge.one_way and l.length > min_m: return l
	check(false, "a two-way lane")
	return null


func test_wrong_side() -> void:
	_begin()
	var lane := _two_way_lane(75.0)
	var s := lane.length - 8.0
	_go(lane, s, s - 13.0, 5.0, true)
	equal(memos.size(), 0, "2.6 s of overtaking is fine")
	_go(lane, s - 13.0, s - 50.0, 5.0, true)
	equal(memos.size(), 1, "over three seconds is not, and once only")
	if not memos.is_empty(): equal(memos[0].kind, "wrong_side", "kind")
	_begin()
	_go(lane, 8.0, lane.length - 8.0, 5.0)
	equal(memos.size(), 0, "the proper side")
	_begin()
	_go(lane, lane.length - 8.0, 10.0, -3.0)
	equal(memos.size(), 0, "reversing on the proper side")


func test_speeding() -> void:
	for case: Array in [[1.2, 0], [1.6, 1]]:
		_begin()
		var lane := _two_way_lane(75.0)
		for l in _graph.lanes:
			if l.length > lane.length: lane = l
		var mps: float = lane.limit * case[0] + (4.0 if case[1] else 0.0)
		check(lane.length > mps * 4.0, "long enough lane")
		_go(lane, 1.0, minf(lane.length - 10.0, mps * 6.0), mps)
		equal(memos.size(), case[1], "at %.0f%% of the limit" % (case[0] * 100.0))
		if not memos.is_empty(): equal(memos[0].kind, "speeding", "kind")


func test_teleport_and_empty_places() -> void:
	_begin()
	var lane := _signal_lane()
	_light(lane, 2)
	_go(lane, lane.length - 35.0, lane.stop_s - 3.0, 7.0)
	_put(lane, lane.length + 10.0, 7.0)
	law.tick(DT)
	_stand(0.2)
	equal(memos.size(), 0, "a rescue over the line is not driving")
	car.global_position = Vector3(50000, 0, 0)
	_stand(1.0)
	equal(memos.size(), 0, "no road at all")


func test_memos_and_dues_survive_a_kill() -> void:
	const PATH := "user://test_memos.json"
	SaveStore.new(PATH).erase()
	var b: Node = preload("res://tests/rides/ride_bench.gd").new()
	add_child(b)
	b.start(PATH)
	b.rides.wallet.memos_issued = 3
	b.rides.wallet.post_fine(4000, "speeding", "memo-3")
	b.rides.tick(0.05)
	b.kill()
	b.start(PATH)
	equal(b.rides.wallet.dues_paise, 4000, "dues, even when offline and without a state change")
	equal(b.rides.wallet.memos_issued, 3, "memo numbers go on")
	b.reach(RideManager.State.RATING)
	var earned: int = b.rides.ride.fare.player_paise
	equal(b.rides.wallet.dues_paise, maxi(0, 4000 - earned), "taken from the next ride")
	equal(b.rides.wallet.balance_paise, maxi(0, earned - 4000), "the rest is the driver's")
	SaveStore.new(PATH).erase()


func test_cost() -> void:
	_begin()
	var lane := _two_way_lane(75.0)
	_put(lane, 30.0, 5.0)
	var worst := 0
	var t := Time.get_ticks_usec()
	for i in 1200:
		var u := Time.get_ticks_usec()
		law.tick(DT)
		worst = maxi(worst, Time.get_ticks_usec() - u)
	print("      TrafficRules tick: %.1f us on average, %d us at worst" % [(Time.get_ticks_usec() - t) / 1200.0, worst])
