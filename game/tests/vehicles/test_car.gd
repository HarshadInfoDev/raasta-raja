extends VehicleRig

func _pitch_deg() -> float:
	return rad_to_deg(asin(clampf(-car.global_transform.basis.z.y, -1.0, 1.0)))

func test_roll_and_dive() -> void:
	await spawn(CAR, at(-100.0, 150.0))
	await reach(30.0)
	var r: Dictionary = await circle(30.0, 15.0, 540, 360)
	say("car %.1f km/h on %.1f m: body roll %.1f deg" % [r.kmh, r.radius, r.lean])
	near(r.radius, 15.0, 0.75, "radius")
	check(r.lean < -0.8 and r.lean > -5.0, "roll must be light and to the outside, is %.1f" % r.lean)
	await spawn(CAR, at(100.0, 150.0))
	await reach(45.0)
	car.input.throttle = 0.0
	await ticks(20)
	var level: float = _pitch_deg()
	car.input.brake = 1.0
	var dive: float = 0.0
	for i in 60:
		await ticks(1)
		dive = minf(dive, _pitch_deg() - level)
	say("car nose dive %.1f deg under full braking" % -dive)
	check(dive < -1.2 and dive > -5.0, "dive %.1f" % dive)

func test_turning_circle() -> void:
	await spawn(CAR, at(-100.0, 150.0))
	car.input.steer = 1.0
	var path := PackedVector2Array()
	for i in 900:
		cruise(6.0)
		await ticks(1)
		if i > 200:
			var p: Vector3 = car.global_transform * car.wheels[0].pos # outer front wheel in a right turn
			path.append(Vector2(p.x, p.z))
	var box := Rect2(path[0], Vector2.ZERO)
	for p in path: box = box.expand(p)
	var radius: float = (box.size.x + box.size.y) * 0.25
	say("car turning radius %.2f m (outer front wheel), wheels turned %.1f and %.1f deg" % [radius, rad_to_deg(car.wheels[0].steer), rad_to_deg(car.wheels[1].steer)])
	near(radius, 4.8, 0.25, "turning radius")
	check(car.wheels[1].steer > car.wheels[0].steer + 0.05, "inner wheel must turn further")

func test_full_lock_never_rolls() -> void:
	for with_assist: bool in [true, false]:
		for kmh: float in [10.0, 40.0, 70.0, 100.0]:
			for side: float in [1.0, -1.0]:
				await spawn(CAR, at(0.0, 400.0))
				car.assist = with_assist
				check(await reach(kmh, 3000), "%.0f km/h not reached" % kmh)
				car.input.throttle = 1.0
				car.input.steer = side
				var worst: float = 0.0
				for i in 360:
					await ticks(1)
					worst = maxf(worst, roll_deg())
					if i == 180: car.input.steer = -side
				if side > 0.0: say("car assist %s, full lock flick at %.0f km/h: worst tilt %.1f deg" % ["on" if with_assist else "off", kmh, worst])
				check(worst < 12.0, "tilt %.1f" % worst)

func _mock_car() -> Node3D:
	var root := Node3D.new()
	var spots: Dictionary = {"Body": Vector3.ZERO, "SeatDriver": Vector3(0.36, 0.5, 0.1), "SeatPassenger": Vector3(-0.36, 0.5, 0.8),
		"FootL": Vector3.ZERO, "FootR": Vector3.ZERO, "HeadlightPoint": Vector3(0.0, 0.7, -1.8), "TailPoint": Vector3.ZERO,
		"MeterPoint": Vector3.ZERO, "SteerFL": Vector3(-0.725, 0.29, -1.2), "SteerFR": Vector3(0.725, 0.29, -1.2),
		"WheelRL": Vector3(-0.725, 0.29, 1.2), "WheelRR": Vector3(0.725, 0.29, 1.2), "SteerPivot": Vector3(0.36, 0.9, -0.4)}
	for n: String in spots:
		var node := Node3D.new()
		node.name = n
		node.position = spots[n]
		root.add_child(node)
	root.get_node("SteerPivot").rotation.x = deg_to_rad(60.0)
	for pair: Array in [["SteerPivot", "Handlebar"], ["SteerPivot", "HandL"], ["SteerPivot", "HandR"], ["SteerFL", "WheelFL"], ["SteerFR", "WheelFR"]]:
		var child := Node3D.new()
		child.name = pair[1]
		root.get_node(str(pair[0])).add_child(child)
	return root

func test_front_wheels_and_steering_wheel_turn() -> void:
	await spawn(CAR, at(100.0, 150.0))
	car.visual.attach_model(_mock_car())
	await reach(12.0)
	var spin: Basis = car.mount_point("WheelFL").basis
	car.input.steer = 1.0
	await ticks(40)
	check(not car.mount_point("WheelFL").basis.is_equal_approx(spin), "front wheel does not spin")
	for n: String in ["SteerFL", "SteerFR"]:
		check((car.mount_point(n).basis * Vector3.FORWARD).x > 0.2, "%s turns the wrong way" % n)
	# Seen from the seat, the top of the steering wheel moves to the right.
	var rim: Vector3 = car.mount_point("SteerPivot").basis * Vector3.FORWARD
	check(rim.x > 0.5, "steering wheel must turn right and further than the wheels (%s)" % rim)
	check(car.visual.beams.size() == 2, "a car has two beams")

func test_driver_eye_is_on_the_right() -> void:
	await spawn(CAR, at(200.0, 200.0))
	var cam := ChaseCamera.new()
	add_child(cam)
	cam.mode = ChaseCamera.FIRST_PERSON
	cam.target = car
	await ticks(10)
	var local: Vector3 = car.global_transform.affine_inverse() * cam.global_position
	check(local.x > 0.25 and local.x < 0.55 and local.y > 1.0 and local.y < 1.35, "eye at %s" % local)

func test_teleport_never_reports_a_crash() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		await spawn(path, at(VehicleTestTrack.WALL_X + 16.0, -50.0, 90.0))
		var hits: Array[float] = []
		car.collided.connect(func(s: float) -> void: hits.append(s))
		car.input.throttle = 1.0
		# Out of the middle of a real crash, and three times straight against the wall.
		for i in 600:
			await ticks(1)
			if not hits.is_empty(): break
		check(not hits.is_empty(), "%s: control crash is missing" % path)
		car.input.throttle = 0.0
		hits.clear()
		for gap: float in [8.0, car.spec.hull_front_m + 0.2, car.spec.hull_front_m + 0.1]:
			car.linear_velocity = Vector3(-12.0, 0.0, 0.0)
			car.teleport(at(VehicleTestTrack.WALL_X + gap, -50.0, 90.0))
			check(car.just_reset, "just_reset must be true after teleport")
			await ticks(60)
		check(not car.just_reset, "just_reset must end")
		check(hits.is_empty(), "%s: teleport reported %s" % [path, hits])
