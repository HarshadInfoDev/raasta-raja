extends VehicleRig
## The hatchback: model contract, steering of four wheels, manners on the road, its door, its sounds and its fare.

const PARENTS: Dictionary = {
	"Body": "", "SteerPivot": "", "Handlebar": "SteerPivot", "HandL": "SteerPivot", "HandR": "SteerPivot", "SteerFL": "", "SteerFR": "",
	"WheelFL": "SteerFL", "WheelFR": "SteerFR", "WheelRL": "", "WheelRR": "", "DoorRL": "", "SeatDriver": "", "SeatPassenger": "",
	"FootL": "", "FootR": "", "HeadlightPoint": "", "TailPoint": "", "MeterPoint": ""}

func _local(n: Node3D) -> Transform3D:
	return car.global_transform.affine_inverse() * n.global_transform

func test_model_contract() -> void:
	await spawn(CAR)
	var model: Node3D = car.visual.model
	check(model != null, "no model")
	if model == null: return
	var found: int = 0
	for n: String in PARENTS:
		var node: Node3D = model.find_child(n, true, false) as Node3D
		check(node != null, "no node " + n)
		if node == null: continue
		found += 1
		equal("" if node.get_parent() == model else str(node.get_parent().name), PARENTS[n], "parent of " + n)
	equal(model.find_children("*", "Node3D", true, false).size(), found, "nodes beyond the contract")
	var tris: int = 0
	var names: Dictionary = {}
	var box := AABB()
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		tris += m.mesh.get_faces().size() / 3
		for i in m.mesh.get_surface_count():
			var mat: Material = m.mesh.surface_get_material(i)
			names[mat.resource_name] = true
			for v: Vector3 in m.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				var at_: Vector3 = model.global_transform.affine_inverse() * m.global_transform * v
				box = AABB(at_, Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(at_)
	var want: Array = ["Glass", "LightFront", "LightRear", "Metal", "Paint", "Rubber", "Seat", "Trim"]
	var got: Array = names.keys()
	got.sort()
	equal(got, want, "materials")
	say("car %d triangles, %d materials, size %s" % [tris, got.size(), box.size])
	check(tris > 15000 and tris <= 32000, "%d triangles" % tris)
	near(box.size.z, 3.70, 0.02, "length")
	near(box.size.x, 1.65, 0.02, "width")
	near(box.size.y, 1.50, 0.02, "height")
	check(_local(car.mount_point("SeatDriver")).origin.x > 0.25 and _local(car.mount_point("SeatDriver")).origin.z < 0.3, "driver sits on the right in front")
	check(_local(car.mount_point("SeatPassenger")).origin.x < -0.25 and _local(car.mount_point("SeatPassenger")).origin.z > 0.6, "passenger sits on the left at the back")
	check(_local(car.mount_point("SteerPivot")).origin.x > 0.25, "right-hand drive")

func test_weight_rests_on_four_wheels() -> void:
	await spawn(CAR)
	await ticks(120)
	equal(car.wheels.size(), 4, "wheels")
	var sum: float = 0.0
	for w in car.wheels:
		check(w.grounded, w.node_name + " hangs in the air")
		near(w.load, w.static_load, w.static_load * 0.03, w.node_name + " load")
		sum += w.load
	near(sum, 950.0 * 9.81, 950.0 * 9.81 * 0.01, "weight")
	near(car.wheels[0].load, car.wheels[1].load, 5.0, "left and right in front")

func test_front_wheels_follow_their_own_circles() -> void:
	await spawn(CAR, at(100.0, 150.0))
	for side: float in [1.0, -1.0]:
		car.input.steer = side
		await ticks(60)
		var inner: float = absf(car.wheels[1 if side > 0.0 else 0].steer)
		var outer: float = absf(car.wheels[0 if side > 0.0 else 1].steer)
		check(rad_to_deg(inner - outer) > 4.0, "inner wheel must turn more (%.1f, %.1f deg)" % [rad_to_deg(inner), rad_to_deg(outer)])
		# Both axes must point at one centre on the line of the rear axle.
		near(2.4 / tan(inner) + 1.45, 2.4 / tan(outer), 0.02, "one turning centre")
		for n: String in ["SteerFL", "SteerFR"]:
			var nose: Vector3 = _local(car.mount_point(n)).basis * Vector3.FORWARD
			check(nose.x * side > 0.4, "%s turns the wrong way" % n)
		# Seen by the driver the steering wheel turns clockwise for a right turn, much further than the road wheels.
		var hand: Vector3 = car.mount_point("SteerPivot").transform.basis.x
		check(-hand.y * side > 0.8, "steering wheel turns the wrong way or too little: %s" % hand)

func test_easy_to_park() -> void:
	await spawn(CAR, at(-100.0, 150.0))
	car.input.steer = 1.0
	var box := AABB(car.global_position, Vector3.ZERO)
	for i in 900:
		cruise(8.0)
		await ticks(1)
		if i > 200: box = box.expand(car.global_position) if box.size != Vector3.ZERO else AABB(car.global_position, Vector3(0.001, 0.001, 0.001))
	say("car circle at 8 km/h: %.1f m across at the middle of the car" % maxf(box.size.x, box.size.z))
	check(maxf(box.size.x, box.size.z) < 7.4, "needs %.1f m to turn round" % maxf(box.size.x, box.size.z))

func test_light_roll_in_a_bend() -> void:
	await spawn(CAR, at(-100.0, 150.0))
	await reach(40.0)
	var r: Dictionary = await circle(40.0, 25.0, 540, 360)
	say("car %.1f km/h on %.1f m (%.2f g): rolls %.1f deg" % [r.kmh, r.radius, pow(r.kmh / 3.6, 2.0) / r.radius / 9.81, r.lean])
	near(r.radius, 25.0, 1.3, "radius")
	check(r.lean < -0.8 and r.lean > -4.0, "roll must be light and to the outside, is %.1f" % r.lean)

func test_stable_without_assist() -> void:
	await spawn(CAR, at(0.0, 200.0))
	car.assist = false
	await reach(60.0)
	var worst: float = 0.0
	for i in 480:
		car.input.throttle = 1.0
		car.input.steer = 1.0 if (i / 40) % 2 == 0 else -1.0
		await ticks(1)
		worst = maxf(worst, roll_deg())
	say("car flicked left and right at 60 km/h without assist: worst tilt %.1f deg" % worst)
	check(worst > 1.5 and worst < 9.0, "tilt %.1f" % worst)

func test_quicker_than_the_auto_calmer_than_the_bike() -> void:
	var seconds: Dictionary = {}
	for path: String in [AUTO, BIKE, CAR]:
		await spawn(path, at(200.0, 390.0))
		car.input.throttle = 1.0
		for i in 1200:
			await ticks(1)
			if car.speed_mps * 3.6 >= 45.0:
				seconds[path] = i / 60.0
				break
	say("0-45 km/h: auto %.1f s, bike %.1f s, car %.1f s" % [seconds[AUTO], seconds[BIKE], seconds[CAR]])
	check(seconds[CAR] < seconds[AUTO] * 0.75, "slower than it should be")
	check(seconds[CAR] > seconds[BIKE] and seconds[CAR] > 4.0, "too quick for a small hatchback")

func test_door_swings_out_to_the_kerb() -> void:
	await spawn(CAR)
	var node: Node3D = car.mount_point("DoorRL")
	check(car.visual.has_door(), "no door")
	var shut: Transform3D = _local(node)
	car.visual.door_goal = 1.0
	await ticks(60)
	near(car.visual.door, 1.0, 0.001, "open")
	var tip: Vector3 = _local(node) * Vector3(0.0, 0.0, 0.7)
	check(tip.x < shut.origin.x - 0.6, "door must swing out to the left, its edge is at %s" % tip)
	car.visual.door_goal = 0.0
	await ticks(60)
	check(_local(node).is_equal_approx(shut), "does not shut again")
	await spawn(AUTO)
	check(not car.visual.has_door(), "the auto has no door")

func test_sounds() -> void:
	await spawn(CAR)
	var a := VehicleAudio.new()
	car.add_child(a)
	a.bind(car, "car")
	check(a.spec != null, "no sound tuning")
	if a.spec == null: return
	for n: String in ["engine_car_idle", "engine_car_low", "engine_car_mid", "engine_car_high", "horn_car"]:
		var s: AudioStreamWAV = SoundBank.stream(n)
		check(s != null and SoundBank.LOOPS.has(n), n + " is missing")
		if s == null: continue
		equal(s.loop_mode, AudioStreamWAV.LOOP_FORWARD, n + " loops")
		check(s.loop_end <= SoundBank.frames(s) - 1 and s.loop_end > SoundBank.frames(s) - 3, "%s loop end %d of %d samples" % [n, s.loop_end, SoundBank.frames(s)])
	near(a.spec.layer_rpm[0], car.spec.idle_rpm, 1.0, "idle loop is made for the idle speed")
	check(a.spec.layer_rpm[3] < car.spec.max_rpm, "top loop above the engine's range")
	var used: Dictionary = {}
	car.input.throttle = 1.0
	for i in 420:
		await ticks(1)
		a._process(1.0 / 60.0)
		for k in 4: if a.layer_gain[k] > 0.7: used[k] = true
	check(used.size() >= 3, "only layers %s are heard while pulling away" % [used.keys()])

func test_fare_and_kind() -> void:
	# Design table, hatchback: 55 + 18 per km + 2.0 per minute, 18% commission, 7.0 per km to run.
	var b: FareBreakdown = FareCalculator.compute("car", 2000, 300)
	equal(b.gross_paise, 5500 + 3600 + 1000, "gross")
	equal(b.commission_paise, 1818, "commission")
	equal(b.running_cost_paise, 1400, "running cost")
	near(RideRules.new().estimate_s("car", 1100.0), 180.0 + RideRules.new().estimate_extra_s, 0.01, "22 km/h on average")
	await spawn(CAR)
	equal(RideManager.KIND_OF_SPEC.get(car.spec.id), "car", "ride kind of this vehicle")
	check(UiSettings.VEHICLES.has("car"), "cannot be chosen")

func test_title_offers_the_car() -> void:
	var cfg := UiSettings.new()
	cfg.path = "user://test_car_settings.cfg"
	var title: TitleScreen = (load("res://ui/title.tscn") as PackedScene).instantiate()
	title.settings = cfg
	add_child(title)
	await get_tree().process_frame
	check(title.vehicle_buttons.has("car"), "no car button")
	var button: KitButton = title.vehicle_buttons.get("car")
	if button != null:
		check((title.vehicle_buttons["car"] as MenuCard).plate._mat.get_shader_parameter("picture") is Texture2D, "no picture on the car button")
		button.pressed.emit()
	equal(cfg.value("vehicle"), "car", "chosen vehicle")
	var again := UiSettings.new()
	again.path = cfg.path
	again.load_file()
	equal(again.value("vehicle"), "car", "remembered after a restart")
	title.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cfg.path))
