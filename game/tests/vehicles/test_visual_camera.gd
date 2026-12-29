extends VehicleRig

func _mock_model() -> Node3D:
	## Minimal model with the contract nodes at auto-rickshaw positions.
	var root := Node3D.new()
	var mesh := BoxMesh.new()
	for d: Array in [["Body", Vector3.ZERO], ["WheelRL", Vector3(-0.575, 0.23, 1.0)], ["WheelRR", Vector3(0.575, 0.23, 1.0)]]:
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.name = d[0]
		mi.position = d[1]
		root.add_child(mi)
	for n: String in ["SeatDriver", "SeatPassenger", "FootL", "FootR", "HeadlightPoint", "TailPoint", "MeterPoint"]:
		var e := Node3D.new()
		e.name = n
		root.add_child(e)
	var pivot := Node3D.new()
	pivot.name = "SteerPivot"
	pivot.position = Vector3(0.0, 0.8, -0.8)
	pivot.rotation.x = deg_to_rad(15.0)
	root.add_child(pivot)
	for n: String in ["Handlebar", "WheelF", "HandL", "HandR"]:
		var e := Node3D.new()
		e.name = n
		pivot.add_child(e)
	return root

func test_model_nodes_move() -> void:
	await spawn(AUTO, at(100.0, 150.0))
	car.visual.attach_model(_mock_model())
	var wheel: Node3D = car.mount_point("WheelRL")
	var pivot: Node3D = car.mount_point("SteerPivot")
	var rest_y: float = wheel.position.y
	near(rest_y, 0.23, 0.004, "wheel at rest height")
	await reach(20.0)
	car.input.steer = 1.0
	car.input.indicator = 1
	var spin: Basis = wheel.basis
	await ticks(3)
	check(not wheel.basis.is_equal_approx(spin), "wheel does not spin")
	var top: Vector3 = Basis(Vector3.RIGHT, -0.1) * Vector3.UP
	check(top.z < 0.0, "forward spin convention")
	await ticks(40)
	# Turning right: the front of the bars (-Z) swings to +X.
	check((pivot.basis * Vector3.FORWARD).x > 0.05, "bars turn the wrong way")
	check(wheel.position.y > rest_y + 0.005, "outer spring does not compress")
	check(car.mount_point("WheelRR").position.y < rest_y - 0.005, "inner spring does not extend")
	check(car.visual.indicators_left[0].visible == false, "wrong indicator")
	var on: int = 0
	for i in 60:
		await ticks(1)
		if car.visual.indicators_right[0].visible: on += 1
	check(on > 15 and on < 45, "indicator does not blink (%d of 60)" % on)
	car.input.headlight = true
	await ticks(2)
	check(car.visual.headlight.visible and car.visual.beam.visible, "headlight and beam")
	check(not car.visual.headlight.shadow_enabled, "headlight must not cast shadows")

func test_charm_and_dust() -> void:
	await spawn(AUTO, at(200.0, 200.0))
	var charm: HangingCharm = car.visual.charm
	check(rad_to_deg(charm.swing()) < 1.0, "charm must hang still at rest")
	check(not car.visual.dust.emitting, "dust at rest")
	await reach(35.0)
	check(car.visual.dust.emitting, "no dust at 35 km/h")
	car.input.throttle = 0.0
	car.input.brake = 1.0
	var most: float = 0.0
	for i in 60:
		await ticks(1)
		most = maxf(most, rad_to_deg(charm.swing()))
	car.input.brake = 0.0
	say("charm swings %.0f deg under full braking" % most)
	check(most > 12.0 and most < 100.0, "charm swing %.1f" % most)
	await ticks(480)
	check(rad_to_deg(charm.swing()) < 3.0, "charm never settles")
	VehicleVisual.high_detail = false
	await ticks(2)
	check(not charm.visible and not car.visual.dust.emitting, "low quality must switch them off")
	VehicleVisual.high_detail = true
	await spawn(BIKE)
	check(car.visual.charm == null, "no charm on the bike")

func test_real_models_when_present() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		await spawn(path)
		if not ResourceLoader.exists(car.spec.model_path):
			say("%s: GLB not there yet, drives without a visual" % kind_name(path))
			check(car.visual.model == null, "model from nowhere")
			continue
		say("%s: GLB loaded" % kind_name(path))
		for w in car.wheels:
			var n: Node3D = car.mount_point(w.node_name)
			check(n != null, "no node " + w.node_name)
			if n == null: continue
			var local: Vector3 = car.global_transform.affine_inverse() * n.global_position
			if car.spec.kind == VehicleSpec.Kind.BIKE: local = local.rotated(Vector3.BACK, car.lean)
			say("  %s at %s, spec %s" % [w.node_name, local, w.pos])
			check(local.distance_to(w.pos) < 0.06, "%s is off the physics wheel" % w.node_name)

func test_bike_leans_right_visually() -> void:
	await spawn(BIKE, at(100.0, 150.0))
	await reach(30.0)
	car.input.steer = 1.0
	await ticks(60)
	var up: Vector3 = car.visual.global_transform.basis.y
	check(up.dot(car.global_transform.basis.x) > 0.3, "visual must lean to the right")
	check(car.lean > 0.3, "lean must be positive")

func test_camera_follows_smoothly() -> void:
	# 30 physics ticks under 60 rendered frames: without interpolation every second frame would stand still.
	for mode: int in [0, 1]:
		await spawn(AUTO, at(200.0, 200.0))
		var cam := ChaseCamera.new()
		add_child(cam)
		cam.shake_enabled = false
		cam.mode = mode
		cam.target = car
		Engine.physics_ticks_per_second = 30
		await reach(35.0)
		var steps: Array[float] = []
		var offs: Array[float] = []
		var last: Vector3 = cam.global_position
		for i in 90:
			await get_tree().process_frame
			steps.append(cam.global_position.distance_to(last))
			last = cam.global_position
			offs.append(cam.global_position.distance_to(car.get_global_transform_interpolated().origin))
		Engine.physics_ticks_per_second = 60
		steps.pop_front()
		var worst: float = 0.0
		var mean: float = 0.0
		for i in range(1, steps.size()):
			worst = maxf(worst, absf(steps[i] - steps[i - 1]))
			mean += steps[i] / (steps.size() - 1)
		say("camera mode %d: mean step %.4f m, worst change between frames %.4f m, fov %.1f" % [mode, mean, worst, cam.fov])
		check(mean > 0.1, "camera does not follow")
		check(worst < mean * 0.08, "jitter")
		cam.free()

func test_camera_view_and_collision() -> void:
	await spawn(AUTO, at(200.0, 200.0))
	var cam := ChaseCamera.new()
	add_child(cam)
	cam.target = car
	await ticks(60)
	var still: float = cam.fov
	var back: Vector3 = cam.global_position - car.global_position
	check(back.z > 3.5 and back.y > 1.5, "camera must be behind and above, is at %s" % back)
	check(-cam.global_transform.basis.z.z > 0.9 or cam.global_transform.basis.z.z > 0.9, "camera must look ahead")
	await reach(50.0)
	check(cam.fov > still + 6.0, "fov must grow (%.1f to %.1f)" % [still, cam.fov])
	# Parked with its back to the wall: the arm must shorten and stay on the near side.
	car.teleport(at(VehicleTestTrack.WALL_X + 2.2, -50.0, -90.0))
	car.input.throttle = 0.0
	await ticks(60)
	say("camera x %.2f, wall face %.2f" % [cam.global_position.x, VehicleTestTrack.WALL_X + 0.2])
	check(cam.global_position.x > VehicleTestTrack.WALL_X + 0.3, "camera is in the wall")
	cam.shake_enabled = false
	cam._on_collided(5.0)
	await ticks(2)
	var a: Basis = cam.global_transform.basis
	await ticks(2)
	check(a.is_equal_approx(cam.global_transform.basis), "shake with the switch off")
	cam.shake_enabled = true
	cam._on_collided(5.0)
	await ticks(2)
	check(not a.is_equal_approx(cam.global_transform.basis), "no shake with the switch on")
