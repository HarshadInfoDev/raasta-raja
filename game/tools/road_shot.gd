extends Node
## The player's view at chosen places: res://tools/road_shot.tscn -- <city> <folder> <road:metres:dir,...> [hour] [height]
func _ready() -> void:
	var a := OS.get_cmdline_user_args(); var m: Node = (load("res://core/main.tscn") as PackedScene).instantiate(); m.session_seed = 11; m.city = a[0]; add_child(m)
	await get_tree().process_frame
	await m.start("auto"); m.governor.enabled = false; m.hud.visible = false; m.set_weather(float(a[3]) if a.size() > 3 else 16.5, 0.0)
	for c in m.get_children(): if c is CanvasLayer: c.visible = false
	var n := 0; var cam := Camera3D.new(); add_child(cam)
	for spot in a[2].split(","):
		var q := spot.split(":"); var loc: Array = m.world.layout.locate(q[0], float(q[1])); var e: RoadLayout.Edge = loc[0]; var d := e.dir(loc[1]) * float(q[2]); var c := e.at(loc[1])
		var l: Dictionary = m.world.graph.nearest_lane(Vector3(c.x, 0, c.y), Vector3(d.x, 0, d.y))
		m.vehicle.teleport(Transform3D(Basis.looking_at(l.direction, Vector3.UP), l.point + Vector3.UP * 0.05)); m.world.traffic._filled = false; m.camera.snap()
		RenderingServer.render_loop_enabled = false
		for i in 150: await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		if a.size() > 4: cam.make_current(); cam.fov = 60.0; cam.look_at_from_position(m.vehicle.global_position + Vector3(-6, float(a[4]), 0), m.vehicle.global_position + Vector3(40, 0, -18))
		for i in 3: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/r%d.png" % [a[1], n]); n += 1
		print("SHOT ", spot, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()
