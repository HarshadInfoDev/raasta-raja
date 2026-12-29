extends TestCase
## Special wishes and the driver's level, through the real RideManager.
const FakeVehicle := preload("res://tests/rides/fake_vehicle.gd")
const FakeWorld := preload("res://tests/rides/fake_world.gd")
const S := RideManager.State
const SAVE := "user://test_special.json"
var rides: RideManager
var car: FakeVehicle
var rules: TrafficRules
var special: SpecialRides
var log_: Array = []


func _start() -> void:
	if rides != null: rides.free()
	if car != null: car.free()
	car = FakeVehicle.new()
	add_child(car)
	var world := FakeWorld.new()
	world.graph.vehicle = car
	rides = RideManager.new()
	add_child(rides)
	rides.add_child(world)
	rides.save_path = SAVE
	rides.setup(car, world, 5)
	rules = TrafficRules.new()
	rides.add_child(rules)
	special = SpecialRides.new()
	rides.add_child(special)
	special.setup(rides, car, rules)
	log_.clear()
	special.done.connect(func(_r: Ride) -> void: log_.append("done"))
	special.failed.connect(func(_r: Ride) -> void: log_.append("failed"))


func _wipe() -> void: SaveStore.new(SAVE).erase()


## A new ride with this wish, up to the point where the passenger sits in the vehicle.
func _board(kind: String) -> void:
	_wipe()
	_start()
	rides.go_online()
	rides.tick(20.0)
	equal(rides.state, S.OFFERED, "an offer")
	rides.ride.special = kind
	rides.ride.special_paise = 3000
	rides.accept()
	rides.state = S.BOARDING
	rides.boarding_finished()
	equal(rides.state, S.DRIVING, "driving")


func _drive(seconds: float, mps: float) -> void:
	car.speed_mps = mps
	for i in roundi(seconds * 10.0):
		rides.tick(0.1)
		special.tick(0.1)


func _arrive() -> void:
	car.global_position = rides.ride.drop.position
	car.speed_mps = 0.0
	rides.tick(0.1)
	equal(rides.state, S.ARRIVED, "there")
	rides.tick(4.0)
	rides.collect_payment()


func _bonus() -> int:
	var sum := 0
	for e in rides.wallet.ledger(): if e.reason == "special": sum += int(e.amount)
	return sum


func test_each_wish_is_kept_by_driving_well() -> void:
	for kind: String in SpecialRides.TABLE:
		_board(kind)
		_drive(20.0, 7.0)
		_arrive()
		equal(log_, ["done"], kind)
		equal(_bonus(), 3000, kind + " pays once")
		equal(rides.wallet.ledger_sum(), rides.wallet.balance_paise, "ledger agrees")


func test_each_wish_is_broken_by_its_own_fault_only() -> void:
	var faults: Dictionary = {
		"train": func() -> void: _drive(SpecialRides.limit_s(rides.ride) + 1.0, 5.0),
		"cake": func() -> void: car.bumped.emit(2.5),
		"call": func() -> void:
			car.input.horn = true
			_drive(0.6, 5.0)
			car.input.horn = false,
		"slow": func() -> void: _drive(2.5, 11.0),
		"rules": func() -> void: rules.memo_issued.emit(Memo.make("signal", 7, 5000, 2000)),
	}
	for kind: String in SpecialRides.TABLE:
		for fault: String in faults:
			if fault == "train" and kind != "train": continue   # being late is no fault of the others, but the ride ends in between
			_board(kind)
			(faults[fault] as Callable).call()
			var want := ["failed"] if kind == fault else []
			equal(log_, want, "%s with the fault of %s" % [kind, fault])
			(faults[fault] as Callable).call() if fault != "train" else null
			equal(log_, want, "told once")
			if rides.state != S.DRIVING: continue
			_arrive()
			equal(_bonus(), 0 if kind == fault else 3000, "%s after the fault of %s" % [kind, fault])


func test_a_hit_spoils_cake_and_rules() -> void:
	for kind: String in SpecialRides.TABLE:
		_board(kind)
		car.collided.emit(0.5)
		equal(log_, [], "a touch is forgiven")
		car.collided.emit(3.0)
		equal(log_, ["failed"] if kind in ["cake", "rules"] else [], kind)


func test_a_slip_on_the_horn_is_forgiven() -> void:
	_board("call")
	car.input.horn = true
	special.tick(0.1)
	car.input.horn = false
	special.tick(0.1)
	equal(log_, [], "a tenth of a second")


func test_broken_wish_never_takes_money() -> void:
	_board("cake")
	car.bumped.emit(3.0)
	_arrive()
	check(rides.wallet.balance_paise > 0, "the fare is paid")
	equal(_bonus(), 0, "without the extra")


func test_wish_survives_the_save_file_and_pays_only_once() -> void:
	_board("cake")
	car.bumped.emit(3.0)
	var r := Ride.from_dict(JSON.parse_string(JSON.stringify(rides.ride.to_dict())))
	equal([r.special, r.special_paise, r.special_lost, r.special_won], ["cake", 3000, true, false], "kept")
	_board("slow")
	_drive(5.0, 6.0)
	_arrive()
	equal(_bonus(), 3000, "paid")
	rides.state = S.PAYMENT
	rides.collect_payment()
	equal(_bonus(), 3000, "a second time pays nothing")
	var old := rides.ride.to_dict()
	for k in ["special", "special_paise", "special_lost", "special_won"]: old.erase(k)
	check(Ride.from_dict(old) != null and Ride.from_dict(old).special == "", "older saves load")


func test_how_often_and_how_much() -> void:
	var count := 0
	var seen := {}
	for i in 3000:
		var r := Ride.new()
		r.id = i
		r.look_seed = i * 7919 + 13
		r.fare_estimate_paise = 4000 + i * 10
		SpecialRides.give(r, 0)
		equal(r.special, "", "never on the first ride")
		SpecialRides.give(r, 5)
		if r.special == "": continue
		count += 1
		seen[r.special] = int(seen.get(r.special, 0)) + 1
		check(r.special_paise >= SpecialRides.LEAST_PAISE and r.special_paise % 100 == 0, "a fair, whole sum")
	check(count > 850 and count < 1150, "about one in three: %d" % count)
	for k: String in SpecialRides.TABLE: check(int(seen.get(k, 0)) > 120, "%s comes up: %s" % [k, seen])


func test_levels_pay_once() -> void:
	_wipe()
	_start()
	var ups: Array = []
	var c := Career.new()
	rides.add_child(c)
	c.setup(rides)
	c.level_up.connect(func(n: int, p: int) -> void: ups.append([n, p]))
	equal(c.level, 1, "new driver")
	rides.rides_done = 2
	rides.ride_ended.emit(null, 0)
	rides.ride_ended.emit(null, 0)
	equal(ups, [[2, 10000]], "level 2 once")
	equal(rides.wallet.balance_paise, 10000, "and its prize")
	rides.rides_done = 12
	rides.ride_ended.emit(null, 0)
	equal(ups.size(), 3, "two more at once")
	equal(rides.wallet.balance_paise, 10000 + 15000 + 20000, "all prizes")
	rides.save_now()
	_start()
	c = Career.new()
	rides.add_child(c)
	c.setup(rides)
	equal([c.level, rides.wallet.balance_paise], [4, 45000], "nothing is paid again after a restart")


func test_old_player_gets_the_level_without_a_shower_of_prizes() -> void:
	_wipe()
	_start()
	rides.rides_done = 60
	var c := Career.new()
	rides.add_child(c)
	c.setup(rides)
	equal([c.level, rides.wallet.balance_paise], [7, 0], "level 7, no money")
	equal(Career.to_next(60), 20, "rides to the next one")
	equal(Career.to_next(500), 0, "the top")
	equal(PhoneHome.TITLES.size(), Career.NEEDS.size(), "a title for every level")
