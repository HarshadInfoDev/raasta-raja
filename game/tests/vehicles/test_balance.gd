extends VehicleRig

func test_bike_lean_on_radius() -> void:
	for c: Array in [[30.0, 15.0], [40.0, 30.0]]:
		await spawn(BIKE, at(-100.0, 150.0))
		await reach(c[0])
		var r: Dictionary = await circle(c[0], c[1], 540, 360)
		var ideal: float = rad_to_deg(atan(pow(r.kmh / 3.6, 2.0) / (9.81 * r.radius)))
		say("bike %.1f km/h on %.1f m: lean %.1f deg, formula %.1f" % [r.kmh, r.radius, r.lean, ideal])
		near(r.kmh, c[0], 1.0, "speed")
		near(r.radius, c[1], c[1] * 0.05, "radius")
		near(r.lean, rad_to_deg(atan(pow(c[0] / 3.6, 2.0) / (9.81 * c[1]))), 2.0, "lean")

func test_bike_foot_down_when_slow() -> void:
	await spawn(BIKE)
	check(car.foot_down, "foot must be down at rest")
	await reach(12.0)
	check(not car.foot_down, "foot must be up at 12 km/h")
	car.input.throttle = 0.0
	car.input.brake = 1.0
	await ticks(100)
	car.input.brake = 0.0
	await ticks(60)
	check(car.foot_down, "foot must be down again")
	check(absf(rad_to_deg(car.lean)) < 6.0, "leans %.1f at rest" % rad_to_deg(car.lean))

func test_auto_inner_wheel_unloads_without_assist() -> void:
	await spawn(AUTO, at(-100.0, 150.0))
	car.assist = false
	await reach(16.0)
	var steer: float = 0.0
	var lift: float = 0.0
	var trace: String = ""
	var next: float = 17.0
	var speed: float = 16.0
	await circle(16.0, 8.0, 240, 200)
	steer = car.input.steer
	for i in 1500:
		speed += 0.012
		cruise(speed)
		steer = clampf(steer + (car.speed_mps / 8.0 + car.angular_velocity.y) * 0.04, 0.0, 1.0)
		car.input.steer = steer
		await ticks(1)
		var share: float = car.wheels[2].load / car.wheels[2].static_load
		if car.speed_mps * 3.6 > next:
			trace += " %.0f:%.2f(r%.1f,roll%.1f)" % [next, share, car.speed_mps / -car.angular_velocity.y, rad_to_deg(car.lean)]
			next += 1.0
		if share < 0.02:
			lift = car.speed_mps * 3.6
			trace += " LIFT r%.2f roll%.1f" % [car.speed_mps / -car.angular_velocity.y, rad_to_deg(car.lean)]
			break
	say("inner wheel load by km/h:" + trace)
	say("auto inner wheel lifts at %.1f km/h on 8 m (%.2f g)" % [lift, pow(lift / 3.6, 2.0) / 8.0 / 9.81])
	near(lift, 24.0, 1.5, "lift speed")

func _tip_run(with_assist: bool, side: float, start_kmh: float) -> float:
	await spawn(AUTO, at(0.0, 150.0))
	car.assist = with_assist
	await reach(start_kmh)
	car.input.throttle = 1.0
	car.input.steer = side
	var worst: float = 0.0
	for i in 480:
		await ticks(1)
		worst = maxf(worst, roll_deg())
	return worst

func test_auto_never_rolls_with_assist() -> void:
	for side: float in [1.0, -1.0]:
		for kmh: float in [5.0, 20.0, 35.0, 50.0]:
			var worst: float = await _tip_run(true, side, kmh)
			say("assist on, full lock %+.0f full throttle from %.0f km/h: worst tilt %.1f deg" % [side, kmh, worst])
			check(worst < 15.0, "tilt %.1f" % worst)

func test_auto_can_roll_without_assist() -> void:
	# Control case: the same manoeuvre must really be dangerous, or the test above proves nothing.
	var worst: float = await _tip_run(false, 1.0, 35.0)
	say("assist off, same manoeuvre from 35 km/h: worst tilt %.1f deg" % worst)
	check(worst > 45.0, "the auto cannot tip at all")

func test_auto_slalom_with_assist() -> void:
	await spawn(AUTO, at(0.0, 200.0))
	await reach(45.0)
	var worst: float = 0.0
	var warned: float = 0.0
	for i in 600:
		car.input.throttle = 1.0
		car.input.steer = 1.0 if (i / 40) % 2 == 0 else -1.0
		await ticks(1)
		worst = maxf(worst, roll_deg())
		warned = maxf(warned, car.tip_warning)
	say("slalom flicks at 45 km/h: worst tilt %.1f deg, warning %.2f" % [worst, warned])
	check(worst < 15.0, "tilt %.1f" % worst)
	check(warned > 0.2, "no warning")
