extends TestCase
## Fuel, wear, upgrades and paint: what they cost, what they do, and that nothing is lost or paid twice.
const FakeVehicle := preload("res://tests/rides/fake_vehicle.gd")
const S := RideManager.State
const SAVE := "user://test_garage.json"
const SCENES: Dictionary = {"auto": "res://vehicles/auto_rickshaw.tscn", "bike": "res://vehicles/bike.tscn", "car": "res://vehicles/car.tscn", "erick": "res://vehicles/e_rickshaw.tscn"}

class Dents:
	extends Node
	var level := 0.5
	func repair() -> void: level = 0.0

var rides: RideManager
var car: Node3D
var heard: Array = []


func _start(kind := "auto", money := 100000, real := false) -> Garage:
	if rides != null: rides.free()
	if car != null: car.free()
	rides = RideManager.new()
	add_child(rides)
	rides.store = SaveStore.new(SAVE)
	rides.store.load_all()
	if rides.store.data.has("wallet"): rides.wallet.restore(rides.store.data.wallet)
	elif money > 0: rides.wallet.post(money, "goal")
	car = (load(SCENES[kind]) as PackedScene).instantiate() if real else FakeVehicle.new()
	add_child(car)
	rides._vehicle = car
	rides._world = preload("res://tests/rides/fake_world.gd").new()
	rides.add_child(rides._world)
	var g := Garage.new()
	rides.add_child(g)
	g.setup(rides, car, kind)
	heard.clear()
	g.fuel_low.connect(func() -> void: heard.append("low"))
	g.fuel_empty.connect(func() -> void: heard.append("empty"))
	g.worn.connect(func() -> void: heard.append("worn"))
	return g


func _wipe() -> void: SaveStore.new(SAVE).erase()


func _drive(g: Garage, km: float) -> void:
	car.set(&"speed_mps", 10.0)
	for i in roundi(km * 1000.0): g.tick(0.1)
	car.set(&"speed_mps", 0.0)


func test_new_player_has_a_full_tank_and_pays_nothing() -> void:
	_wipe()
	var g := _start()
	equal(g.fuel_price(), 0, "nothing to fill")
	equal(g.service_price(), 0, "nothing to mend")
	check(not g.fill() and not g.service(), "and nothing is sold")
	equal(rides.wallet.balance_paise, 100000, "money untouched")


func test_fuel_runs_down_warns_and_never_strands() -> void:
	_wipe()
	var g := _start()
	_drive(g, 25.0)
	near(g.mine.fuel, 1.0 - 25.0 / 30.0, 0.002, "fuel after 25 km")
	equal(heard, ["worn"], "a service is due after 24 km, the fuel is not low yet")
	_drive(g, 1.0)
	equal(heard, ["worn", "low"], "one warning after 25.5 km")
	_drive(g, 5.0)
	equal(heard, ["worn", "low", "empty"], "then empty, each told once")
	near(g.power(), Garage.EMPTY_POWER * lerpf(1.0, Garage.WORN_POWER, clampf((g.mine.wear - 0.6) / 0.4, 0.0, 1.0)), 0.001, "weak, but it runs")
	check(g.power() > 0.3, "still enough to reach the kerb")


func test_engine_coughs_once_when_the_tank_runs_dry() -> void:
	_wipe()
	var g := _start("auto", 100000, true)
	g.mine.fuel = 0.00001
	car.set(&"speed_mps", 10.0)
	g.tick(0.1)
	check(car.get(&"stalled"), "the engine stops")
	g.tick(2.0)
	check(car.get(&"stalled"), "for a moment")
	g.tick(1.1)
	check(not car.get(&"stalled"), "and comes back by itself")
	g.tick(5.0)
	check(not car.get(&"stalled"), "it does not happen again")
	equal(heard, ["empty"], "told once, and no warning after the fact")


func test_filling_ends_the_cough() -> void:
	_wipe()
	var g := _start("auto", 100000, true)
	g.mine.fuel = 0.00001
	car.set(&"speed_mps", 10.0)
	g.tick(0.1)
	check(g.fill(), "filled")
	check(not car.get(&"stalled"), "the engine runs at once")


func test_price_of_fuel_is_the_running_cost_of_the_design() -> void:
	_wipe()
	var g := _start()
	_drive(g, 15.0)
	equal(g.fuel_price(), 3500, "15 km at 60 percent of 3.80 rupees, in whole rupees")
	var before := rides.wallet.balance_paise
	check(g.fill(), "filled")
	equal(rides.wallet.balance_paise, before - 3500, "paid exactly that")
	equal(g.mine.fuel, 1.0, "full")
	equal(rides.wallet.ledger_sum(), rides.wallet.balance_paise, "ledger agrees")


func test_little_money_buys_a_little_fuel() -> void:
	_wipe()
	var g := _start("auto", 1050)
	g.mine.fuel = 0.0
	check(g.fill(), "sold")
	equal(rides.wallet.balance_paise, 50, "whole rupees only")
	near(g.mine.fuel, 10.0 / 69.0, 0.001, "as much as ten rupees buy")
	check(not g.fill(), "fifty paise buy nothing")
	equal(rides.wallet.balance_paise, 50, "and cost nothing")


func test_service_heals_wear_and_dents() -> void:
	_wipe()
	var g := _start()
	var dents := Dents.new()
	rides.add_child(dents)
	g.damage = dents
	g.mine.wear = 1.0
	near(g.power(), Garage.WORN_POWER, 0.001, "worn engine")
	near(g.braking(), Garage.WORN_BRAKES, 0.001, "worn brakes")
	equal(g.service_price(), 6100 + 7500, "wear and half a wreck")
	check(g.service(), "done")
	equal(g.mine.wear, 0.0, "as new")
	equal(dents.level, 0.0, "dents out")
	near(g.power(), 1.0, 0.001, "full power")


func test_hard_hits_wear_soft_ones_do_not() -> void:
	_wipe()
	var g := _start()
	car.emit_signal(&"collided", 1.0)
	equal(g.mine.wear, 0.0, "a touch")
	car.emit_signal(&"collided", 8.0)
	near(g.mine.wear, 8.0 * Garage.HIT_WEAR, 0.0001, "a hit")


func test_upgrades_cost_more_each_time_and_change_only_this_vehicle() -> void:
	for kind: String in SCENES:
		_wipe()
		var shared: VehicleSpec = load("res://vehicles/specs/%s.tres" % {"auto": "auto_rickshaw", "erick": "e_rickshaw"}.get(kind, kind))
		var torque := shared.peak_torque_nm
		var brakes := shared.brake_mps2
		var mu := shared.mu
		var g := _start(kind, 2000000, true)
		var last := 0
		for what in Garage.UPGRADES:
			last = 0
			for i in Garage.MAX_LEVEL:
				var price := g.upgrade_price(what)
				check(price > last, "%s %s level %d costs more" % [kind, what, i + 1])
				last = price
				var before := rides.wallet.balance_paise
				check(g.upgrade(what), "sold")
				equal(rides.wallet.balance_paise, before - price, "at its price")
			check(not g.upgrade(what), "three is the end")
		var s := (car as RideVehicle).spec
		near(s.peak_torque_nm, torque * 1.21, 0.01, kind + " torque")
		near(s.brake_mps2, brakes * 1.18, 0.01, kind + " brakes")
		near(s.mu, mu * 1.12, 0.001, kind + " grip")
		near(rides.comfort, 0.45, 0.001, "seats")
		equal([shared.peak_torque_nm, shared.brake_mps2, shared.mu], [torque, brakes, mu], "the data sheet itself is untouched")


func test_nothing_is_sold_without_money_or_with_a_passenger() -> void:
	_wipe()
	var g := _start("auto", 1000)
	check(not g.upgrade("engine") and not g.paint("plum"), "too dear")
	equal(rides.wallet.balance_paise, 1000, "money untouched")
	equal([g.mine.levels.engine, g.mine.paint], [0, "factory"], "vehicle untouched")
	rides.wallet.post(100000, "goal")
	g.mine.wear = 0.5
	g.mine.fuel = 0.5
	rides.state = S.DRIVING
	check(not g.upgrade("engine") and not g.paint("plum") and not g.service(), "not with somebody on board")
	check(g.fill(), "but fuel always")


func test_paint_is_paid_once() -> void:
	_wipe()
	var g := _start("bike", 100000, true)
	var look := (car as RideVehicle).visual
	var new_look := look.paint()
	check(g.paint("kite"), "painted")
	equal(rides.wallet.balance_paise, 100000 - 10500, "bike price")
	check(look.paint().is_equal_approx(Garage.PAINTS.kite), "and seen")
	check(not g.paint("kite"), "the same again is not sold")
	check(g.paint("factory"), "back to the old colour")
	check(look.paint().is_equal_approx(new_look), "exactly as it was")
	check(g.paint("kite"), "and red again")
	equal(rides.wallet.balance_paise, 100000 - 10500, "for free")


func test_every_paint_can_be_told_from_the_factory_colour() -> void:
	for kind: String in SCENES:
		_wipe()
		var f := _start(kind, 0, true).factory_color()
		for id: String in Garage.PAINTS:
			if id == Garage.FACTORY: continue
			var c: Color = Garage.PAINTS[id]
			var d := Vector3(c.r - f.r, c.g - f.g, c.b - f.b).length()
			check(d > 0.2, "%s %s is only %.2f from the factory colour" % [kind, id, d])


func test_all_is_kept_for_each_vehicle() -> void:
	_wipe()
	var g := _start("auto", 200000)
	_drive(g, 3.0)
	check(g.upgrade("brakes") and g.paint("sky"), "bought")
	var money := rides.wallet.balance_paise
	var fuel := g.mine.fuel
	g = _start("car")
	equal([g.mine.fuel, g.mine.levels.brakes, g.mine.paint], [1.0, 0, "factory"], "the car is another vehicle")
	check(g.paint("brick"), "painted")
	money -= 24000
	g = _start("auto")
	equal(rides.wallet.balance_paise, money, "money")
	near(g.mine.fuel, fuel, 0.0001, "fuel")
	equal([g.mine.levels.brakes, g.mine.paint, g.mine.owned], [1, "sky", ["factory", "sky"]], "the auto as it was left")


func test_damaged_or_old_save_is_repaired() -> void:
	_wipe()
	var g := _start()
	rides.store.data["garage"] = {"auto": {"fuel": 7.0, "wear": -3, "levels": {"engine": 99, "nonsense": 2}, "paint": "gold", "owned": ["gold", "plum"]}}
	rides.save_now()
	g = _start()
	equal([g.mine.fuel, g.mine.wear, g.mine.levels.engine, g.mine.paint], [1.0, 0.0, 3, "factory"], "limits hold")
	equal(g.mine.owned, ["factory", "plum"], "known colours stay")


func test_seats_soften_bumps_in_the_rating() -> void:
	_wipe()
	var g := _start("auto", 1000000)
	var smooth: Array[float] = []
	for i in 2:
		rides.tracker = RatingTracker.new()
		rides.tracker.begin(rides.rules, 60.0, 500.0, 0.0)
		rides.ride = Ride.new()
		rides.state = S.DRIVING
		for k in 5: rides._on_bumped(2.5)
		smooth.append(rides.tracker.smoothness())
		rides.state = S.ONLINE
		if i == 0: for k in 3: check(g.upgrade("seats"), "better seats")
	check(smooth[1] > smooth[0] + 0.05, "smoother with good seats: %.2f and %.2f" % smooth)


func test_cost() -> void:
	_wipe()
	var g := _start()
	car.set(&"speed_mps", 10.0)
	var t := Time.get_ticks_usec()
	for i in 6000: g.tick(1.0 / 60.0)
	var us := (Time.get_ticks_usec() - t) / 6000.0
	print("      garage tick %.1f us" % us)
	check(us < 60.0, "cheap: %.1f us" % us)
