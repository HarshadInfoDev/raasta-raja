extends VehicleRig

func _brake_in_turn(path: String, grip: float) -> Dictionary:
	await spawn(path, at(100.0, 150.0))
	car.grip_scale = grip
	await reach(38.0)
	car.input.throttle = 0.0
	car.input.steer = 1.0
	await ticks(20)
	check(not car.visual.smoke.emitting and not car.visual.spray.emitting, "puffs without a skid")
	car.input.brake = 1.0
	var seen := {"smoke": 0, "spray": 0, "skid": 0.0}
	for i in 90:
		await ticks(1)
		seen.skid = maxf(seen.skid, car.skid)
		if car.visual.smoke.emitting: seen.smoke += 1
		if car.visual.spray.emitting: seen.spray += 1
	await ticks(120)
	check(not car.visual.smoke.emitting and not car.visual.spray.emitting, "puffs at a standstill")
	return seen

func test_skid_smoke_and_spray() -> void:
	var dry: Dictionary = await _brake_in_turn(BIKE, 1.0)
	var wet: Dictionary = await _brake_in_turn(BIKE, 0.7)
	var auto_wet: Dictionary = await _brake_in_turn(AUTO, 0.7)
	var auto_dry: Dictionary = await _brake_in_turn(AUTO, 1.0)
	say("brake in a turn: bike dry %s, bike wet %s, auto dry %s, auto wet %s" % [dry, wet, auto_dry, auto_wet])
	check(dry.smoke > 5 and dry.spray == 0, "dry skid must smoke, not spray")
	check(wet.spray > 5 and wet.smoke == 0, "wet skid must spray, not smoke")
	check(auto_wet.spray > 5, "auto must spray in the wet")
	check(car.visual.smoke.amount + car.visual.spray.amount <= 40, "over the particle cap")

func _rear_energy() -> float:
	if car.visual.model == null: return -1.0
	var mats: Array = car.visual._light_mats.get("LightRear", [])
	check(not mats.is_empty(), "model has no LightRear material")
	return (mats[0] as StandardMaterial3D).emission_energy_multiplier if not mats.is_empty() else 0.0

func test_lamps_glow() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		await spawn(path)
		var shown: bool = ResourceLoader.exists(car.spec.model_path)
		if not shown: say("%s: no GLB yet, only its bulbs are checked" % kind_name(path))
		if shown: near(_rear_energy(), 0.0, 0.001, "rear lamp off")
		car.input.headlight = true
		await ticks(2)
		var tail: float = _rear_energy()
		await reach(20.0)
		car.input.throttle = 0.0
		car.input.brake = 1.0
		await ticks(6)
		var brake: float = _rear_energy()
		if shown: check(tail > 1.0, "tail lamp too dim for glow")
		if shown: check(brake > tail * 2.0, "brake lamp not brighter")
		for m in car.visual.reverse_lamps: check(not m.visible, "reverse lamp while braking")
		await ticks(240)
		check(car.gear == -1, "not reversing")
		for m in car.visual.reverse_lamps: check(m.visible, "reverse lamp off")
		if shown: near(_rear_energy(), tail, 0.001, "brake lamp must be off in reverse")
	await spawn(AUTO)
	equal(car.visual.reverse_lamps.size(), 2, "auto reverse lamps")
	var bulb: StandardMaterial3D = (car.visual.indicators_left[0].mesh as SphereMesh).material as StandardMaterial3D
	check(bulb.emission_enabled and bulb.emission_energy_multiplier > 1.0, "indicator does not glow")

func test_beams_switch_and_fog() -> void:
	await spawn(AUTO)
	car.input.headlight = true
	await ticks(2)
	check(car.visual.beam.visible, "beam on by default")
	var clear: float = car.visual._beam_mat.get_shader_parameter("strength")
	VehicleVisual.fog_amount = 1.0
	await ticks(2)
	check(float(car.visual._beam_mat.get_shader_parameter("strength")) > clear * 2.0, "fog must strengthen the beam")
	VehicleVisual.set_beams(false)
	await ticks(2)
	check(not car.visual.beam.visible and car.visual.headlight.visible, "only the cone goes off")
	VehicleVisual.set_beams(true)
	VehicleVisual.fog_amount = 0.0
	await ticks(2)
	check(car.visual.beam.visible, "beam back on")

func test_meshes_on_layer_two() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		await spawn(path)
		var n: int = 0
		for m in car.find_children("*", "MeshInstance3D", true, false):
			if car.visual.beams.has(m): continue
			n += 1
			equal((m as MeshInstance3D).layers, 3, "layers of %s" % m.name)
		check(n > 5, "found only %d meshes" % n)
