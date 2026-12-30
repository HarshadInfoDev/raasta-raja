extends Node
## Every view of a vehicle in the real game, waiting at a signal, with the whole screen as the player sees it. Not part of the APK.
## Arguments after "--": <vehicle> <out_prefix> <modes like 0,1,2> [metres before the line] [hour] [step of quality]
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	RenderingServer.render_loop_enabled = false        # needs --fixed-fps; pictures are drawn only for the shots
	var m: Node = (load("res://core/main.tscn") as PackedScene).instantiate()
	add_child(m); await get_tree().process_frame
	await m.start(a[0])
	m.governor.enabled = false; m.governor.step = int(a[5]) if a.size() > 5 else 1; m.apply_quality(); m.set_weather(float(a[4]) if a.size() > 4 else 10.0, 0.0)
	m.rides.go_online(); m.hud.close_phone()
	var before: float = float(a[3]) if a.size() > 3 else 14.0
	var best: RoadGraph.Seg = null; var best_d := INF
	for l: RoadGraph.Seg in m.world.graph.lanes:
		if l.index != 0 or not m.world.layout.nodes[l.end_node].signalled or l.length < 90.0: continue
		var d: float = l.at(l.stop_s).distance_to(m.vehicle.global_position)
		if d < best_d: best_d = d; best = l
	var s: float = best.stop_s - m.vehicle.spec.hull_front_m - before
	m.vehicle.teleport(Transform3D(Basis.looking_at(best.dir(s), Vector3.UP), best.at(s) + Vector3.UP * 0.1)); m.world.traffic._filled = false; m.director.seat_now(5)
	for mode in a[2].split(","):
		m.hud.set_camera(int(mode))
		m.hud.picker.visible = false
		for i in 70: await get_tree().process_frame
		if m.rides.state == RideManager.State.OFFERED: m.rides.decline()
		RenderingServer.render_loop_enabled = true
		for i in 4: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%s.png" % [a[1], mode])
		RenderingServer.render_loop_enabled = false
		printerr("SHOT ", mode, " light ", m.hud.signal_chip.light, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()
