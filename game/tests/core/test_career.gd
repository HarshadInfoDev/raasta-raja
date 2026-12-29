extends TestCase
## Garage and special wishes inside the real game, with real physics.
const S := RideManager.State
var main: Node

func _begin(fresh := true) -> void:
	if fresh:
		for f in ["user://raasta_raja_save.json", "user://raasta_raja_save.json.bak"]:
			if FileAccess.file_exists(f): DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	main = (load("res://core/main.tscn") as PackedScene).instantiate()
	main.session_seed = 77; main.city = "sabarpur"
	add_child(main)
	await ticks(2)
	await main.start("auto")
	await ticks(30)

func _end() -> void:
	main.queue_free()
	await ticks(3)

## Metres driven with full throttle from a standstill in this many seconds, along the first lane.
func _sprint(seconds: float) -> float:
	var v: RideVehicle = main.vehicle
	v.teleport(main.world.spawn_transform())
	await ticks(30)
	var from := v.global_position
	main.hud.driver_input.throttle = 1.0
	await ticks(roundi(seconds * 60.0))
	main.hud.driver_input.throttle = 0.0
	return v.global_position.distance_to(from)

func test_garage_changes_the_real_vehicle() -> void:
	await _begin()
	main.hud.controls.set_process(false)
	main.hud.controls.set_physics_process(false)
	main.hud.close_phone()
	var g: Garage = main.garage
	var plain := await _sprint(4.0)
	check(plain > 5.0, "it drives: %.1f m" % plain)
	check(g.mine.fuel < 1.0 and g.mine.wear > 0.0, "driving costs fuel and wear")
	main.rides.wallet.post(1000000, "goal")
	for i in 3: check(g.upgrade("engine"), "engine %d" % (i + 1))
	var strong := await _sprint(4.0)
	check(strong > plain * 1.03, "a better engine is felt: %.1f and %.1f m" % [plain, strong])
	g.mine.fuel = 0.0000001
	var dry := await _sprint(4.0)
	check(g.mine.fuel == 0.0, "the tank ran dry")
	await ticks(240)
	check(not main.vehicle.stalled, "the engine came back")
	var weak := await _sprint(4.0)
	check(weak < plain * 0.9 and weak > 1.5, "weak on the last drops, but it moves: %.1f m (plain %.1f, dry %.1f)" % [weak, plain, dry])
	check(g.fill() and g.paint("kite"), "filled and painted")
	print("      sprint 4 s: plain %.1f m, engine 3 %.1f m, empty %.1f m" % [plain, strong, weak])
	var money: int = main.rides.wallet.balance_paise
	await _end()
	await _begin(false)
	equal([main.garage.mine.levels.engine, main.garage.mine.paint, main.rides.wallet.balance_paise], [3, "kite", money], "all is there after a restart")
	near(main.vehicle.spec.peak_torque_nm, (load("res://vehicles/specs/auto_rickshaw.tres") as VehicleSpec).peak_torque_nm * 1.21, 0.05, "and works at once")
	check(main.vehicle.visual.paint().is_equal_approx(Garage.PAINTS.kite), "and is seen")
	await _end()

func test_a_wish_in_the_real_game() -> void:
	await _begin()
	var r: RideManager = main.rides
	r.go_online()
	var t := 0
	while r.state != S.OFFERED and t < 900:
		await get_tree().physics_frame
		t += 1
	equal(r.state, S.OFFERED, "an offer")
	r.ride.special = "cake"; r.ride.special_paise = 3000
	r.accept()
	r.state = S.BOARDING
	r.boarding_finished()
	await ticks(30)
	await get_tree().process_frame
	check(main.hud.wish.visible, "the wish stands beside the map")
	var told := []
	main.voices.senses.happened.connect(func(event: String, _p: Variant) -> void: told.append(event))
	main.vehicle.bumped.emit(3.0)
	check(r.ride.special_lost, "broken")
	check(told.has("mission_failed"), "and the voices hear of it")
	await ticks(20)
	equal(main.hud.wish.label.text, UiText.t("ui_wish_lost"), "and the tag says so")
	await _end()
