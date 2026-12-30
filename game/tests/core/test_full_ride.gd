extends TestCase
## Drives the real game from start to rating with real physics, traffic and people.
const S := RideManager.State
func _run(kind: String, day: int, city := "sabarpur") -> void:
	for f in ["user://raasta_raja_save.json", "user://raasta_raja_save.json.bak"]:
		if FileAccess.file_exists(f): DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	var main: Node = (load("res://core/main.tscn") as PackedScene).instantiate()
	main.session_seed = day; main.city = city
	add_child(main)
	await ticks(2)
	await main.start(kind)
	var pilot := Autopilot.new(); add_child(pilot); pilot.begin(main)
	var seen: Dictionary = {}
	var rides: RideManager = main.rides
	await ticks(60)
	near(main.vehicle.speed_mps, 0.0, 0.1, "stands still at the start")
	check(main.driver.get_parent() != main, "driver sits in the vehicle")
	rides.go_online()
	var log_line := ""
	var t := 0
	while t < 60 * 60 * 9:
		await get_tree().physics_frame
		t += 1
		if not seen.has(rides.state):
			seen[rides.state] = t; log_line += " %s@%.0fs" % [S.keys()[rides.state], t / 60.0]
		match rides.state:
			S.OFFERED: if t % 30 == 0: rides.accept()
			S.TO_PICKUP: pilot.set_goal(rides.ride.pickup["position"]) if pilot.goal != rides.ride.pickup["position"] else null
			S.WAITING, S.BOARDING, S.ARRIVED: pilot.goal = Vector3.INF
			S.OTP:
				pilot.goal = Vector3.INF
				if t % 60 == 0:
					if not seen.has("wrong"):
						seen["wrong"] = true
						check(not rides.submit_otp("%04d" % ((int(rides.ride.otp) + 1) % 10000)), "wrong code refused")
					else: check(rides.submit_otp(rides.ride.otp), "right code accepted")
			S.DRIVING:
				check(main.director.phase() == 4, "passenger is seated while driving")
				if pilot.goal != rides.ride.drop["position"]: pilot.set_goal(rides.ride.drop["position"])
			S.PAYMENT: if t % 60 == 0: rides.collect_payment()
			S.RATING: if t % 60 == 0: rides.finish_rating(5)
			S.ONLINE: if seen.has(S.RATING): break
	for l in pilot.log_lines.slice(0, 8): print("        ", l)
	print("      %s day %d:%s | hits %d hardest %.1f m/s | balance %d paise | wall %.0fs" % [kind, day, log_line, pilot.hits, pilot.hardest, rides.wallet.balance_paise, t / 60.0])
	check(seen.has(S.RATING) and rides.rides_done == 1, "one ride completed, reached" + log_line)
	if not seen.has(S.RATING):
		for l in pilot.trail.slice(-30): print("        trail ", l)
	check(rides.wallet.balance_paise > 0, "player was paid")
	check(not main.vehicle.is_overturned(), "vehicle upright")
	check(pilot.hardest < 6.0, "no violent crash")
	main.queue_free()
	await ticks(3)
func test_auto_full_ride() -> void: await _run("auto", 11)
func test_auto_second_day() -> void: await _run("auto", 12)
func test_auto_third_day() -> void: await _run("auto", 13)
func test_bike_full_ride() -> void: await _run("bike", 21)
func test_bike_second_day() -> void: await _run("bike", 22)
func test_car_full_ride() -> void: await _run("car", 31)
func test_erick_full_ride() -> void: await _run("erick", 51)
func test_auto_in_ahmedabad() -> void: await _run("auto", 41, "ahmedabad")
