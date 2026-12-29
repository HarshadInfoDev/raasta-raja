extends VehicleRig

func test_settles_at_rest_without_drift() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		await spawn(path)
		var p: Vector3 = car.global_position
		await ticks(600)
		var d: Vector3 = car.global_position - p
		say("%s drift in 10 s: %.5f m, height %.4f m, tilt %.3f deg" % [kind_name(path), Vector2(d.x, d.z).length(), car.global_position.y, roll_deg()])
		check(Vector2(d.x, d.z).length() < 0.005, "%s drifts" % path)
		near(car.global_position.y, 0.0, 0.01, "rest height")
		check(car.linear_velocity.length() < 0.01, "still moving")
		check(car.is_grounded, "not grounded")

func test_holds_on_slope() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		for yaw: float in [0.0, 180.0, 90.0]:
			var a: float = deg_to_rad(VehicleTestTrack.SLOPE_DEG)
			var s: float = 12.0
			var pos := Vector3(VehicleTestTrack.SLOPE_X, sin(a) * s, -20.0 - cos(a) * s)
			await spawn(path, Transform3D(Basis(Vector3.RIGHT, a) * Basis(Vector3.UP, deg_to_rad(yaw)), pos))
			await ticks(60)
			var p: Vector3 = car.global_position
			await ticks(600)
			var d: float = car.global_position.distance_to(p)
			say("%s on %d deg slope, heading %d: moved %.4f m in 10 s" % [kind_name(path), VehicleTestTrack.SLOPE_DEG, yaw, d])
			check(d < 0.03, "%s creeps on the slope" % path)
			check(car.is_grounded, "left the slope")

func test_hill_start() -> void:
	var a: float = deg_to_rad(VehicleTestTrack.SLOPE_DEG)
	for path: String in [AUTO, BIKE, CAR]:
		await spawn(path, Transform3D(Basis(Vector3.RIGHT, a), Vector3(VehicleTestTrack.SLOPE_X, sin(a) * 5.0, -20.0 - cos(a) * 5.0)))
		var z: float = car.global_position.z
		var back: float = 0.0
		car.input.throttle = 1.0
		for i in 180:
			await ticks(1)
			back = maxf(back, car.global_position.z - z)
		say("%s hill start: %.1f km/h after 3 s, rolled back %.3f m" % [kind_name(path), car.speed_mps * 3.6, back])
		check(back < 0.05, "rolled back")
		check(car.speed_mps > 2.5, "cannot climb")

func test_top_speed() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		var long: float = 850.0 if path == CAR else 390.0
		await spawn(path, at(200.0, long))
		var t30: float = 0.0
		car.input.throttle = 1.0
		var top: float = 0.0
		for i in 3600 if path == CAR else 2100:
			await ticks(1)
			if t30 == 0.0 and car.speed_mps * 3.6 >= 40.0: t30 = i / 60.0
			top = maxf(top, car.speed_mps * 3.6)
			if car.global_position.z < -long: break
		say("%s top %.1f km/h (spec %.0f), 0-40 km/h in %.1f s, sideways %.2f m" % [kind_name(path), top, car.spec.top_speed_kmh, t30, absf(car.global_position.x - 200.0)])
		near(top, car.spec.top_speed_kmh, car.spec.top_speed_kmh * 0.05, "top speed")
		check(absf(car.global_position.x - 200.0) < 0.5, "does not run straight")

func _brake_run(path: String, grip: float) -> float:
	await spawn(path, at(100.0, 150.0))
	car.grip_scale = grip
	var bumps: Array[float] = []
	car.bumped.connect(func(s: float) -> void: bumps.append(s))
	check(await reach(41.5), "never reached 41.5 km/h")
	car.input.throttle = 0.0
	while car.speed_mps * 3.6 > 40.0: await ticks(1)
	# Counted from the first tick of the brake pedal at 40 km/h.
	var from: Vector3 = car.global_position
	car.input.brake = 1.0
	var worst: float = 0.0
	for i in 600:
		await ticks(1)
		worst = maxf(worst, roll_deg())
		if car.speed_mps < 0.05: break
	check(worst < 12.0, "dives %.1f deg" % worst)
	check(bumps.is_empty(), "%d false bumps on flat road" % bumps.size())
	return from.distance_to(car.global_position)

func test_braking_distance() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		var dry: float = await _brake_run(path, 1.0)
		var wet: float = await _brake_run(path, 0.7)
		say("%s 40-0 km/h: dry %.1f m, wet %.1f m" % [kind_name(path), dry, wet])
		check(dry > 7.5 and dry < 11.0, "dry distance %.1f" % dry)
		check(wet > dry * 1.08, "wet %.1f not longer than dry %.1f" % [wet, dry])

func test_reverse_from_brake() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		await spawn(path)
		car.input.brake = 1.0
		await ticks(180)
		say("%s reverse %.1f km/h" % [kind_name(path), car.speed_mps * 3.6])
		near(car.speed_mps * 3.6, -car.spec.reverse_kmh, 1.5, "reverse speed")
		car.input.brake = 0.0
		car.input.throttle = 1.0
		await ticks(120)
		check(car.speed_mps > 1.5, "does not drive off after reverse")

func test_response_within_six_ticks() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		await spawn(path, at(100.0, 150.0))
		car.input.throttle = 1.0
		await ticks(6)
		say("%s from rest, 6 ticks of throttle: %.2f m/s, rpm %.2f, load %.2f" % [kind_name(path), car.speed_mps, car.rpm_norm, car.engine_load])
		check(car.speed_mps > 0.08, "throttle is late")
		check(await reach(30.0), "30 km/h")
		var yaw0: float = car.global_rotation.y
		var x0: float = car.global_position.x
		car.input.steer = 1.0
		await ticks(6)
		var turned: float = rad_to_deg(yaw0 - car.global_rotation.y)
		say("%s at 30 km/h, 6 ticks of full right: bars %.2f deg, yaw %.2f deg, yaw rate %.1f deg/s, lean %.1f deg" % [kind_name(path), rad_to_deg(car.steer_angle), turned, -rad_to_deg(car.angular_velocity.y), rad_to_deg(car.lean)])
		check(-rad_to_deg(car.angular_velocity.y) > 4.0, "yaw rate is late")
		check(car.steer_angle > 0.02, "bars are late")
		if path == BIKE: check(rad_to_deg(car.lean) > 2.0, "lean is late")
		await ticks(54)
		check(car.global_position.x > x0 + 0.5, "right steer must move to +X")
		check(car.angular_velocity.y < 0.0, "right steer must turn clockwise")

func test_left_mirrors_right() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		var ends: Array[Vector3] = []
		for side: float in [1.0, -1.0]:
			await spawn(path, at(100.0, 150.0))
			await reach(25.0)
			car.input.steer = side
			await ticks(90)
			ends.append(car.global_position - Vector3(100.0, 0.0, 150.0))
		say("%s right end %s, left end %s" % [kind_name(path), ends[0], ends[1]])
		near(ends[0].x, -ends[1].x, 0.15, "left and right differ")
		near(ends[0].z, ends[1].z, 0.15, "left and right differ along the road")
