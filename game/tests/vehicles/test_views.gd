extends VehicleRig
## The seven views on every vehicle: where they stand, that they glide, look round and come back.
const ALL := ["res://vehicles/auto_rickshaw.tscn", "res://vehicles/bike.tscn", "res://vehicles/car.tscn", "res://vehicles/e_rickshaw.tscn"]

func _cam() -> ChaseCamera:
	var c := ChaseCamera.new(); add_child(c); c.shake_enabled = false; c.target = car; return c

func test_every_view_on_every_vehicle() -> void:
	for path: String in ALL:
		await spawn(path, at(200, 200)); var cam := _cam()
		for m: int in ChaseCamera.ORDER:
			cam.mode = m; cam.snap(); await ticks(4); cam.snap(); await ticks(3)
			var p := car.to_local(cam.global_position); var fwd := (car.global_basis.inverse() * -cam.global_basis.z); var name_: String = path.get_file() + " " + ChaseCamera.NAMES[m]
			check(cam.global_transform.is_finite() and cam.fov > 27.0 and cam.fov < 86.0, name_ + " is sound")
			match m:
				ChaseCamera.CHASE: check(p.z > 3.0 and p.y > 1.7 and fwd.z < -0.9, "%s at %s" % [name_, p])
				ChaseCamera.WIDE: check(p.z > car.spec.camera_distance * 1.4 and p.y > 2.4, "%s at %s" % [name_, p])
				ChaseCamera.FIRST_PERSON, ChaseCamera.COCKPIT: check(absf(p.x) < 0.6 and p.y > 1.0 and p.y < 1.75 and fwd.z < -0.9, "%s at %s" % [name_, p])
				ChaseCamera.BONNET: check(p.z < car.spec.eye.z - 0.3 and p.z > -car.spec.hull_front_m - 0.35 and fwd.z < -0.9, "%s at %s" % [name_, p])
				ChaseCamera.CINEMATIC: check(p.length() > 2.5, "%s at %s" % [name_, p])
			if ChaseCamera.is_inside(m): check(not cam.sees_driver(), name_ + " would show the inside of the driver")
			elif m != ChaseCamera.BONNET: check(cam.sees_driver(), name_ + " shows the driver")
		var a := car.spec.cockpit_eye; check(a.z > car.spec.eye.z + 0.15, "cockpit is further back"); cam.free()

func test_views_glide() -> void:
	await spawn(ALL[0], at(200, 200)); await reach(30.0); var cam := _cam(); await ticks(30)
	for m: int in ChaseCamera.ORDER.slice(1) + PackedInt32Array([0]):
		var was := cam.global_position - car.global_position; cam.mode = m; var worst := 0.0; var far := 0.0
		for i in 45:
			cruise(30.0); await ticks(1); var now := cam.global_position - car.get_global_transform_interpolated().origin
			worst = maxf(worst, now.distance_to(was)) if i > 0 else worst; far += now.distance_to(was); was = now
		check(worst < maxf(far * 0.16, 0.12), "to %s: a jump of %.2f m on a way of %.2f m" % [ChaseCamera.NAMES[m], worst, far])
	cam.free()

func test_look_round_and_back() -> void:
	await spawn(ALL[0], at(200, 200)); var cam := _cam(); await ticks(20); var home := cam.global_basis.z
	for m: int in [ChaseCamera.CHASE, ChaseCamera.FIRST_PERSON]:
		cam.mode = m; await ticks(60); home = cam.global_basis.z
		cam.look_by(Vector2(0.4, 0.0)); await ticks(5); check(rad_to_deg(home.angle_to(cam.global_basis.z)) > 40.0, "looks aside"); cam.look_released()
		await ticks(200); check(rad_to_deg(home.angle_to(cam.global_basis.z)) < 1.5, "and comes back by itself")
	cam.mode = ChaseCamera.FREE; await ticks(60); cam.look_by(Vector2(0.6, 0.1)); cam.look_released(); await ticks(240)
	check(absf(cam._look.x) > 80.0, "free look stays"); var p := car.to_local(cam.global_position); check(absf(p.x) > 3.0, "it stands beside the vehicle: %s" % p)
	for i in 20: cam.look_by(Vector2(0, 0.3)); await ticks(1)
	check(cam.global_position.y > 3.0, "from above"); cam.look_by(Vector2(0, -9.0)); await ticks(30); check(cam.global_position.y > 0.1, "never under the road: %.2f" % cam.global_position.y); cam.free()

func test_distance_and_lens() -> void:
	await spawn(ALL[2], at(200, 200)); var cam := _cam(); await ticks(30); var near_ := cam.global_position.distance_to(car.global_position); var lens := cam.fov
	cam.zoom = 1.5; cam.fov_wish = 10.0; cam.snap(); await ticks(30); var far := cam.global_position.distance_to(car.global_position)
	check(far > near_ * 1.3, "%.1f m to %.1f m" % [near_, far]); near(cam.fov, lens + 10.0, 1.0, "wider lens"); cam.free()

## The film goes round the vehicle and never stands inside of it or in a wall; the driver loses the road only for a moment.
func test_film() -> void:
	await spawn(ALL[3], at(200, 200)); var cam := _cam(); cam._rng.seed = 4; cam.mode = ChaseCamera.CINEMATIC; cam.snap(); var front := 0; var shots := {}; var closest := 99.0
	for i in 60 * 45:
		cruise(20.0); await ticks(1); shots[cam._shot] = true; closest = minf(closest, cam.global_position.distance_to(car.global_position + Vector3.UP))
		if (car.global_basis.inverse() * -cam.global_basis.z).z > 0.0: front += 1
	say("shots %s, never nearer than %.1f m, away from the road %.0f %% of the time" % [shots.keys(), closest, front / 27.0]); check(shots.size() >= 4, "it changes"); check(closest > 1.6, "keeps clear"); check(front < 60 * 12, "mostly the road is in view"); cam.free()
