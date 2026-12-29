extends VehicleRig

func test_fuzz_60_s() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		await _fuzz(path, at(0.0, 0.0), 370.0, 0.10, "open road")

func test_fuzz_60_s_among_obstacles() -> void:
	# Kerb, wall, breaker, pothole and ramp sides, sent back whenever it leaves that corner of the track.
	for path: String in [AUTO, BIKE, CAR]:
		await _fuzz(path, at(0.0, -40.0), 90.0, 0.25, "obstacles")

func _fuzz(path: String, home: Transform3D, reach_m: float, brake_share: float, label: String) -> void:
		await spawn(path, home)
		var rng := RandomNumberGenerator.new()
		rng.seed = 20261
		var worst: float = 0.0
		var low: float = 0.0
		var high: float = 0.0
		var far: float = 0.0
		var bad: bool = false
		var fast: float = 0.0
		var steepest: float = 0.0
		var homes: int = 0
		var hold: int = 20 if label == "obstacles" else 40
		for i in 3600:
			if i % hold == 0:
				car.input.throttle = [1.0, 1.0, 1.0, rng.randf(), 0.0][rng.randi() % 5]
				car.input.brake = rng.randf() if rng.randf() < brake_share else 0.0
				car.input.steer = [-1.0, 1.0, 0.0, 0.0, rng.randf_range(-0.3, 0.3), rng.randf_range(-1.0, 1.0)][rng.randi() % 6]
				car.grip_scale = 0.7 if rng.randf() < 0.3 else 1.0
			await ticks(1)
			var t: Transform3D = car.global_transform
			if not (t.is_finite() and car.linear_velocity.is_finite() and car.angular_velocity.is_finite() and is_finite(car.lean)):
				bad = true
				break
			worst = maxf(worst, roll_deg())
			low = minf(low, t.origin.y)
			high = maxf(high, t.origin.y)
			far = maxf(far, Vector2(t.origin.x, t.origin.z).length())
			steepest = maxf(steepest, car.tip_warning)
			fast = maxf(fast, car.speed_mps * 3.6)
			if maxf(absf(t.origin.x), absf(t.origin.z - home.origin.z)) > reach_m or (label == "obstacles" and i % 600 == 599):
				homes += 1
				car.teleport(home * Transform3D(Basis(Vector3.UP, rng.randf_range(-1.2, 1.2)), Vector3.ZERO))
		say("%s fuzz on %s: worst tilt %.1f deg, height %.2f..%.2f m, top %.0f km/h, %.0f m out, %d resets, tip warning %.2f" % [kind_name(path), label, worst, low, high, fast, far, homes, steepest])
		check(not bad, "NaN")
		check(low > -0.25, "fell through the ground")
		check(worst < 40.0, "flipped")
		check(far > 30.0, "fuzz never went anywhere")
		check(fast > 25.0, "fuzz never went fast")

func test_speed_breaker_at_30() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		await spawn(path, at(0.0, VehicleTestTrack.BREAKER_Z + 40.0))
		var bumps: Array[float] = []
		await reach(30.0)
		check(car.global_position.z > VehicleTestTrack.BREAKER_Z + 2.0, "too late for the breaker")
		car.bumped.connect(func(s: float) -> void: bumps.append(s))
		var worst: float = 0.0
		var air: float = 0.0
		while car.global_position.z > VehicleTestTrack.BREAKER_Z - 12.0:
			cruise(30.0)
			await ticks(1)
			worst = maxf(worst, roll_deg())
			air = maxf(air, car.global_position.y)
		say("%s breaker at 30: bumps %s m/s, worst tilt %.1f deg, highest %.2f m, leaves at %.0f km/h, x %.2f" % [kind_name(path), bumps, worst, air, car.speed_mps * 3.6, car.global_position.x])
		check(not bumps.is_empty(), "no bumped signal")
		check(worst < 16.0, "tilt %.1f" % worst)
		check(car.speed_mps > 6.0, "stopped by the breaker")
		check(absf(car.global_position.x) < 0.4, "thrown sideways")

func test_pothole_and_kerb() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		await spawn(path, at(0.0, VehicleTestTrack.POTHOLE_Z + 20.0))
		var bumps: Array[float] = []
		car.bumped.connect(func(s: float) -> void: bumps.append(s))
		await reach(25.0)
		for i in 150:
			cruise(25.0)
			await ticks(1)
		say("%s pothole at 25: bumps %s" % [kind_name(path), bumps])
		check(not bumps.is_empty(), "no bump from the pothole")
		check(roll_deg() < 5.0, "unsettled")
		# Up the kerb at an angle, slowly, as people park.
		await spawn(path, at(VehicleTestTrack.KERB_X - 4.0, -50.0, -60.0))
		var worst: float = 0.0
		for i in 240:
			cruise(12.0)
			await ticks(1)
			worst = maxf(worst, roll_deg())
			if car.global_position.x > VehicleTestTrack.KERB_X + 2.0: break
		say("%s kerb climb: x %.1f y %.2f, worst tilt %.1f deg" % [kind_name(path), car.global_position.x, car.global_position.y, worst])
		check(car.global_position.x > VehicleTestTrack.KERB_X + 1.0, "cannot climb a 15 cm kerb")
		check(worst < 25.0, "tilt %.1f" % worst)

func test_wall_scrape_and_hit() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		# Glancing, then head-on.
		await spawn(path, at(VehicleTestTrack.WALL_X + 5.0, -20.0, 20.0))
		var hits: Array[float] = []
		car.collided.connect(func(s: float) -> void: hits.append(s))
		car.input.throttle = 1.0
		var worst: float = 0.0
		for i in 240:
			await ticks(1)
			worst = maxf(worst, roll_deg())
		say("%s glancing wall: hits %s, still %.0f km/h, tilt %.1f" % [kind_name(path), hits, car.speed_mps * 3.6, worst])
		check(not hits.is_empty(), "no collided signal")
		check(car.speed_mps > 3.0, "sticks to the wall")
		check(car.global_position.x > VehicleTestTrack.WALL_X, "went through the wall")
		check(worst < 25.0, "tilt %.1f" % worst)
		await spawn(path, at(VehicleTestTrack.WALL_X + 25.0, -50.0, 90.0))
		hits.clear()
		car.collided.connect(func(s: float) -> void: hits.append(s))
		car.input.throttle = 1.0
		var speed: float = 0.0
		worst = 0.0
		for i in 360:
			await ticks(1)
			speed = maxf(speed, car.speed_mps)
			worst = maxf(worst, roll_deg())
		say("%s head-on: %.1f m/s gives %s, tilt %.1f" % [kind_name(path), speed, hits, worst])
		check(not hits.is_empty() and absf(hits[0] - speed) < 1.5, "strength should be near the impact speed")
		check(worst < 40.0, "tilt %.1f" % worst)

func test_wet_patch_sets_grip() -> void:
	await spawn(AUTO, at(0.0, VehicleTestTrack.WET_FROM_Z + 4.0))
	near(car.grip_scale, 1.0, 0.001, "dry")
	car.input.throttle = 1.0
	while car.global_position.z > VehicleTestTrack.WET_FROM_Z - 6.0: await ticks(1)
	near(car.grip_scale, 0.7, 0.001, "wet")

func test_teleport() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		await spawn(path)
		await reach(35.0)
		car.input.steer = 1.0
		await ticks(30)
		car.input.throttle = 0.0
		car.input.steer = 0.0
		var goal: Transform3D = at(60.0, 80.0, 135.0)
		car.teleport(goal)
		check(car.global_position.distance_to(goal.origin) < 0.001, "not there at once")
		await ticks(60)
		say("%s teleport: off by %.4f m, %.3f m/s" % [kind_name(path), car.global_position.distance_to(goal.origin), car.linear_velocity.length()])
		check(car.global_position.distance_to(goal.origin) < 0.02, "moved after teleport")
		check(car.linear_velocity.length() < 0.02, "kept speed")
		near(rad_to_deg(car.global_rotation.y), 135.0, 0.5, "heading")
