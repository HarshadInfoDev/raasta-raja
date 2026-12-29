extends Node3D
## Takes many screenshots in one run. RR_SHOTS="name@road,at,dir,hour,rain[,quality[,height[,yaw]]];..." RR_SETTLE=frames
func _ready() -> void:
	CrowdField.person_allowed = OS.has_environment("RR_PERSON")
	var w := CityWorld.new(); w.name = "World"; add_child(w)
	w.build(load("res://world/packs/sabarpur.tres"), 7)
	print("BUILD ms ", w.build_ms, " stops ", w.builder.stops.size(), " lots ", w.builder.lots.size(), " traffic wanted ", w.traffic.wanted(), " person ", w.crowd.uses_person)
	print("BUILD tris ", w.stats, " far ", w.get_children().size())
	var pk := w.builder.props
	for q: Array in [["car", pk.car(false)], ["auto", pk.auto()], ["bike+rider", pk.bike(true)], ["bike", pk.bike(false)], ["scooter", pk.scooter(false)], ["bus", pk.bus()], ["tempo", pk.tempo()], ["cow", pk.cow()], ["walker", pk.walker(0)], ["cart", pk.cart().solid], ["tea", pk.tea_stall().solid], ["pole", pk.pole(true).solid], ["neem", pk.tree("neem").solid], ["neem_leaf", pk.tree("neem").leaf], ["bin", pk.bin()], ["rubble", pk.rubble()], ["twin", pk.twin_lamp()], ["temple", pk.temple().solid]]: print("BUILD tri ", q[0], " ", (q[1] as MeshBuf).quads() * 2)
	print("BUILD signs ", w.pack.sign_sheet, " n ", w.pack.shop_signs.size(), " neon ", w.pack.neon_signs.size())
	var me := Node3D.new(); add_child(me); w.set_player(me)
	var cam := Camera3D.new(); cam.fov = 62; cam.far = 700; cam.near = 0.1; add_child(cam); cam.current = true
	me.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	for item in OS.get_environment("RR_SHOTS").split(";", false):
		var nm := item.get_slice("@", 0); var a := item.get_slice("@", 1).split(",")
		var hit := w.layout.locate(a[0], float(a[1])); var e: RoadLayout.Edge = hit[0]; var fwd := int(a[2]) > 0
		w.set_quality(int(a[5]) if a.size() > 5 else 2); w.set_time(float(a[3])); w.set_rain(float(a[4]))
		var q := e.off(hit[1], (-1.0 if fwd else 1.0) * (e.median * 0.5 + e.lane_w * 0.5)) if not e.one_way else e.at(hit[1])
		var d := e.dir(hit[1]) * (1.0 if fwd else -1.0)
		me.position = Vector3(q.x, 0, q.y); w.traffic._filled = false
		cam.position = Vector3(q.x, float(a[6]) if a.size() > 6 else 1.4, q.y); cam.look_at(cam.position + Vector3(d.x, 0.03, d.y)); cam.rotate_y(deg_to_rad(float(a[7])) if a.size() > 7 else 0.0)
		for i in int(OS.get_environment("RR_SETTLE")) if OS.has_environment("RR_SETTLE") else 25: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/home/claude/run/world_shots/%s.png" % nm)
		var vp := get_viewport(); var ri := func(t: int, k: int) -> int: return vp.get_render_info(t, k)
		print("SHOT   view tris %d draws %d | shadow tris %d draws %d" % [ri.call(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), ri.call(0, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME), ri.call(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME), ri.call(1, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)])
		print("SHOT %s draws %d tris %d cars %d" % [nm, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), w.traffic.agents.size()])
	get_tree().quit()
