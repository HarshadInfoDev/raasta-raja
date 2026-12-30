extends VehicleRig
## The battery rickshaw: model contract, manners on the road, its silence at rest, words, fare and people on board.
const ERICK := "res://vehicles/e_rickshaw.tscn"

func test_model_contract() -> void:
	await spawn(ERICK)
	var model: Node3D = car.visual.model; check(model != null, "no model")
	if model == null: return
	var tris := 0; var names: Dictionary = {}; var box := AABB()
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		tris += m.mesh.get_faces().size() / 3
		for i in m.mesh.get_surface_count():
			names[m.mesh.surface_get_material(i).resource_name] = true
			for v: Vector3 in m.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
				var at_: Vector3 = model.global_transform.affine_inverse() * m.global_transform * v
				box = AABB(at_, Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(at_)
	var got: Array = names.keys(); got.sort()
	equal(got, ["Glass", "LightFront", "LightRear", "Metal", "Paint", "Rubber", "Seat", "Trim"], "materials")
	say("e-rickshaw %d triangles, size %s at %s" % [tris, box.size, box.position]); check(tris > 15000 and tris <= 25000, "%d triangles" % tris)
	near(box.position.y, 0.0, 0.03, "stands on the ground"); check(box.size.z > 2.7 and box.size.z < 3.0 and box.size.y < 1.85, "size %s" % box.size)
	var s := car.spec
	check(-box.position.z <= s.hull_front_m + 0.04 and box.end.z <= s.hull_back_m + 0.04 and box.end.y <= s.hull_top_m + 0.04, "hull holds the body: %s to %s" % [box.position, box.end])

func test_slow_strong_and_steady() -> void:
	await spawn(ERICK); await ticks(90)
	for w in car.wheels: check(w.grounded, w.node_name + " hangs in the air")
	car.input.throttle = 1.0; var at5 := 0.0; var top := 0.0
	for i in 60 * 25:
		await get_tree().physics_frame
		if at5 == 0.0 and car.speed_mps * 3.6 >= 15.0: at5 = i / 60.0
		top = maxf(top, car.speed_mps * 3.6)
		equal(car.gear, 0, "one gear only") if i % 300 == 0 else null
	say("15 km/h after %.1f s, top %.1f km/h" % [at5, top]); check(at5 > 0.8 and at5 < 5.0, "15 km/h after %.1f s" % at5); near(top, 25.0, 2.0, "top speed")
	car.input.throttle = 0.0; car.input.brake = 1.0; var from := car.global_position; var t := 0
	while car.speed_mps > 0.2 and t < 600: await get_tree().physics_frame; t += 1
	var way := from.distance_to(car.global_position); say("stops from %.0f km/h in %.1f m" % [top, way]); check(way < 8.0, "braking distance %.1f m" % way)

func test_does_not_fall_over() -> void:
	await spawn(ERICK); await ticks(60)
	car.input.throttle = 1.0; await ticks(60 * 9); var worst := 0.0
	for side: float in [1.0, -1.0]:
		car.input.steer = side
		for i in 60 * 5: await get_tree().physics_frame; worst = maxf(worst, absf(rad_to_deg(car.global_rotation.z)))
	say("leans at most %.1f degrees" % worst); check(worst < 16.0 and not car.is_overturned(), "leaned %.1f degrees" % worst)

func test_sounds() -> void:
	await spawn(ERICK)
	var a := VehicleAudio.new(); car.add_child(a); a.bind(car, "erick"); await ticks(60)
	var loud := func() -> float:
		var best := -99.0
		for p in a._engine: best = maxf(best, p.volume_db)
		return best
	check(loud.call() < -40.0, "silent at rest, %.0f dB" % loud.call())
	car.input.throttle = 1.0; await ticks(60 * 5); check(loud.call() > -22.0, "whines under way, %.0f dB" % loud.call())
	check((load("res://assets/audio/horn_erick.wav") as AudioStreamWAV).loop_mode != AudioStreamWAV.LOOP_DISABLED, "the horn can be held")

func test_chosen_and_paid_like_the_others() -> void:
	await spawn(ERICK)
	check(car.spec.electric and not (load("res://vehicles/specs/auto_rickshaw.tres") as VehicleSpec).electric, "only this one has a battery")
	equal(RideManager.KIND_OF_SPEC.get(car.spec.id), "erick", "ride kind"); check(UiSettings.VEHICLES.has("erick"), "can be chosen")
	var b := FareCalculator.compute("erick", 2000, 300); check(b.gross_paise > FareCalculator.compute("bike", 2000, 300).gross_paise and b.gross_paise < FareCalculator.compute("auto", 2000, 300).gross_paise, "fare lies between bike and auto")
	check(FareCalculator.RATES.erick.running_per_km * 4 < FareCalculator.RATES.auto.running_per_km, "a charge costs far less than fuel")
	check(RideRules.new().estimate_s("erick", 1000.0) > RideRules.new().estimate_s("auto", 1000.0), "the app knows it is slow")
	check(UiKit.ICON_CELLS.has("erick"), "icon")
	var csv := FileAccess.get_file_as_string("res://audio/voice/lines.csv")
	for id in VoiceDirector.PETROL_LINES: check(csv.contains("\n%s," % id), "line %s exists" % id)

## A passenger gets on from the kerb, sits on the bench without touching the roof and gets off again.
func test_passenger_on_board() -> void:
	await spawn(ERICK); await ticks(30)
	var seat := car.mount_point("SeatPassenger"); var worst := 0.0
	for look in 12:
		var h := HumanAvatar.new(); add_child(h); h.setup(40 + look, "passenger", look)
		h.global_transform = h.board_from(seat, "erick"); check(car.to_local(h.global_position).x < -0.6, "starts beside the vehicle")
		h.board(seat, "erick"); var t := 0
		while h.is_climbing() and t < 400: await get_tree().process_frame; t += 1
		check(t < 400, "gets on"); equal(h.current_anim, "sit_auto", "sits"); await ticks(20)
		var head := car.to_local(h.head_position() if h.has_method("head_position") else h.skeleton().to_global(h.skeleton().get_bone_global_pose(h.skeleton().find_bone("head")).origin)); worst = maxf(worst, head.y)
		check(absf(head.x) < 0.48 and head.y < 1.62, "body %d: head at %s" % [look, head]); h.queue_free()
	say("highest head joint %.2f m, roof from 1.69 m" % worst)
