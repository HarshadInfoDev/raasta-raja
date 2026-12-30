extends Node
## Renders the picture behind the title and the loading page from the game itself: all four vehicles on an evening street
## of the invented town, so that no real city is favoured. Not part of the APK. Argument after "--": <out.png> [hour] [camera]
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false
	UiSettings.shared()._values.graphics = 2
	var m: Node = (load("res://core/main.tscn") as PackedScene).instantiate(); m.city = "sabarpur"; m.session_seed = 5
	add_child(m); await get_tree().process_frame; await m.start("auto")
	m.governor.enabled = false; m.governor.step = 0; m.apply_quality(); m.hud.visible = false; m.world.traffic.set_limit(0.35); m.set_weather(float(a[1]) if a.size() > 1 else 17.4, 0.0)
	get_viewport().scaling_3d_scale = 1.0; get_viewport().msaa_3d = Viewport.MSAA_8X; RenderingServer.directional_shadow_atlas_set_size(8192, true)
	var best: RoadGraph.Seg = null
	for l: RoadGraph.Seg in m.world.graph.lanes: if l.index == 0 and l.count >= 2 and (best == null or l.length > best.length): best = l
	var s := best.length * 0.45; var d := best.dir(s); var right := Vector3(-d.z, 0, d.x); var at := best.at(s)
	var put := func(car: Node3D, ahead: float, side: float, turn: float) -> void:
		var b := Basis.looking_at(d.rotated(Vector3.UP, deg_to_rad(turn)), Vector3.UP); car.set("freeze", true); car.global_transform = Transform3D(b, at + d * ahead + right * side + Vector3.UP * 0.02); car.reset_physics_interpolation()
	put.call(m.vehicle, 0.0, 1.2, -6.0); m.director.seat_now(5)
	for x: Array in [["car", "res://vehicles/car.tscn", -4.6, 4.3, -5.0], ["bike", "res://vehicles/bike.tscn", 0.6, -1.0, -8.0], ["erick", "res://vehicles/e_rickshaw.tscn", -5.4, -1.2, -5.0]]:
		var car := (load(x[1]) as PackedScene).instantiate() as RideVehicle; m.add_child(car); car.input = DriverInput.new(); car.input.headlight = true; put.call(car, x[2], x[3], x[4])
		var h := HumanAvatar.new(); m.add_child(h); h.setup(30 + int(x[2]), "driver", 1 + x[0].length()); h.play("drive_" + HumanAvatar.pose_kind(x[0])); h.sit_at(car.mount_point("SeatDriver")); h.set_hand_targets(car.mount_point("HandL"), car.mount_point("HandR"))
		m.add_child(ShadeCard.under(car, AABB(Vector3(-car.spec.hull_half_width_m, 0, -car.spec.hull_front_m), Vector3(car.spec.hull_half_width_m * 2.0, car.spec.hull_top_m, car.spec.hull_front_m + car.spec.hull_back_m))))
	m.vehicle.input.headlight = true
	var c := Camera3D.new(); add_child(c); c.fov = 34.0; c.far = 600.0; c.make_current()
	var p: PackedStringArray = (a[2] if a.size() > 2 else "9.5,0.6,1.05,-1.0,4.6,1.5").split(",")       # metres ahead, right, up; looks at: ahead, right, up
	c.look_at_from_position(at + d * float(p[0]) + right * float(p[1]) + Vector3.UP * float(p[2]), at + d * float(p[3]) + right * float(p[4]) + Vector3.UP * float(p[5]))
	for i in 60: await get_tree().process_frame
	RenderingServer.render_loop_enabled = true
	for i in 5: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[0]); printerr("SHOT ", a[0]); get_tree().quit()
