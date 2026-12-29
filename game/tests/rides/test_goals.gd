extends TestCase
## The three goals of the day: progress, rewards, spoiled attempts, a new day, and the save file.
const FakeVehicle := preload("res://tests/rides/fake_vehicle.gd")
const S := RideManager.State
const SAVE := "user://test_goals.json"
var rides: RideManager
var car: FakeVehicle
var rules: TrafficRules
var day := "2026-12-29"
var log_: Array = []


func _start(ids: PackedStringArray = []) -> DailyGoals:
	if rides != null: rides.free()
	rides = RideManager.new()
	add_child(rides)
	rides.store = SaveStore.new(SAVE)
	rides.store.load_all()
	if rides.store.data.has("wallet"): rides.wallet.restore(rides.store.data.wallet)
	car = FakeVehicle.new()
	add_child(car)
	rides._vehicle = car
	rides._world = preload("res://tests/rides/fake_world.gd").new()
	rides.add_child(rides._world)
	rules = TrafficRules.new()
	add_child(rules)
	var g := DailyGoals.new()
	add_child(g)
	g.date = func() -> String: return day
	g.setup(rides, car, rules)
	if not ids.is_empty():
		g.goals.clear()
		for id in ids: g.goals.append(DailyGoals._make(id))
	log_.clear()
	g.step.connect(func(x: DailyGoals.Goal) -> void: log_.append(["step", x.id]))
	g.done.connect(func(x: DailyGoals.Goal) -> void: log_.append(["done", x.id]))
	g.failed.connect(func(x: DailyGoals.Goal) -> void: log_.append(["failed", x.id]))
	g.record.connect(func(p: int) -> void: log_.append(["record", p]))
	return g


func _wipe() -> void: SaveStore.new(SAVE).erase()


func _enter(state: int) -> void:
	rides.state = state
	rides.state_changed.emit(state, rides.ride)


## One ride from the first metre to the stars.
func _ride(g: DailyGoals, id: int, paise: int, stars: float, on_the_way := Callable()) -> void:
	rides.ride = Ride.new()
	rides.ride.id = id
	rides.ride.driver_rating = stars
	rides.ride.fare = FareBreakdown.new()
	rides.ride.fare.player_paise = paise
	_enter(S.BOARDING)
	_enter(S.DRIVING)
	if on_the_way.is_valid(): on_the_way.call()
	g.tick(0.1)
	_enter(S.ARRIVED)
	_enter(S.PAYMENT)
	_enter(S.RATING)
	_enter(S.ONLINE)


func test_three_kinds_every_day() -> void:
	var seen := {}
	for i in 400:
		var ids := DailyGoals.for_day("day-%d" % i)
		equal(ids.size(), 3, "three")
		equal(ids, DailyGoals.for_day("day-%d" % i), "the same all day")
		var kinds := {}
		for id in ids:
			kinds[DailyGoals.TABLE[id][0]] = true
			seen[id] = true
		equal(kinds.size(), 3, "three different kinds")
	equal(seen.size(), DailyGoals.TABLE.size(), "every goal has its day")
	for id: String in DailyGoals.TABLE:
		check(DailyGoals.TABLE[id][2] >= 1000 and DailyGoals.TABLE[id][2] <= 5000, "fair reward for " + id)
		check(PhoneEarnings.GOAL_TEXTS.has(DailyGoals.TABLE[id][0]), "words for " + id)


func test_rides_money_and_stars() -> void:
	_wipe()
	var g := _start(["rides_2", "earn_100", "stars_1"])
	_ride(g, 1, 4000, 4.5)
	equal(log_, [["step", "rides_2"]], "first ride")
	_ride(g, 2, 4000, 5.0)
	equal(log_.slice(1), [["done", "rides_2"], ["step", "earn_100"], ["done", "stars_1"]], "second ride")
	equal(rides.wallet.balance_paise, 1500 + 1500, "two rewards")
	_ride(g, 3, 4000, 5.0)
	equal(log_.slice(4), [["done", "earn_100"]], "each goal once")
	equal(rides.wallet.balance_paise, 4500, "and one reward each")
	equal(PhoneEarnings.entries(rides)[0].title, UiText.t("ui_goal_reward"), "named in the wallet")
	_wipe()


func test_spoiled_attempts() -> void:
	_wipe()
	var g := _start(["quiet_1", "clean_1", "calm_2"])
	_ride(g, 1, 100, 4.0, func() -> void:
		car.input.horn = true
		car.collided.emit(3.0)
		for i in 5: g.tick(0.1)
		car.input.horn = false)
	equal(log_, [["failed", "clean_1"], ["failed", "quiet_1"]], "told once each")
	_ride(g, 2, 100, 4.0)
	equal(log_.slice(2), [["done", "quiet_1"], ["done", "clean_1"]], "the next ride is a new chance")
	log_.clear()
	car.speed_mps = 6.0
	for i in 200: g.tick(0.1)
	rules.memo_issued.emit(Memo.make("signal", 1, 100, 0))
	equal(log_, [], "20 s are no great loss")
	for i in 500: g.tick(0.1)
	rules.memo_issued.emit(Memo.make("signal", 2, 100, 0))
	equal(log_, [["failed", "calm_2"]], "50 s are")
	for i in 1201: g.tick(0.1)
	equal(log_.slice(1), [["step", "calm_2"], ["done", "calm_2"]], "halfway, then done")
	_wipe()


func test_saved_and_a_new_day() -> void:
	_wipe()
	day = "2026-12-29"
	var g := _start()
	var ids := g.goals.map(func(x: DailyGoals.Goal) -> String: return x.id)
	g.goals.assign([DailyGoals._make("rides_2"), DailyGoals._make("earn_250"), DailyGoals._make("clean_1")])
	_ride(g, 1, 6000, 4.0)
	var paid := rides.wallet.balance_paise
	g = _start()
	equal(g.goals.map(func(x: DailyGoals.Goal) -> Array: return [x.id, x.have, x.is_done]), [["rides_2", 1.0, false], ["earn_250", 6000.0, false], ["clean_1", 1.0, true]], "after a restart")
	equal([rides.wallet.balance_paise, g.today_paise, g.best_paise], [paid, 6000, 6000], "money")
	_ride(g, 1, 6000, 4.0)
	equal(g.today_paise, 6000, "a ride from the save file counts once")
	day = "2026-12-30"
	for i in 40: g.tick(0.1)
	check(g.goals.size() == 3 and g.goals.all(func(x: DailyGoals.Goal) -> bool: return x.have == 0.0 and not x.is_done), "new goals at midnight")
	equal(g.today_paise, 0, "a new day")
	log_.clear()
	_ride(g, 2, 5000, 4.0)
	check(not log_.any(func(e: Array) -> bool: return e[0] == "record"), "not the best yet")
	_ride(g, 3, 5000, 4.0)
	_ride(g, 4, 5000, 4.0)
	equal(log_.filter(func(e: Array) -> bool: return e[0] == "record"), [["record", 10000]], "best day, told once")
	day = "2026-12-29"
	equal(DailyGoals.for_day(day), PackedStringArray(ids), "the date decides")
	rides.store.data["goals"] = {"day": day, "goals": [["gone", 1, true, false, false]]}
	rides.store.flush()
	g = _start()
	equal(g.goals.size(), 3, "a goal that no longer exists is replaced")
	_wipe()
