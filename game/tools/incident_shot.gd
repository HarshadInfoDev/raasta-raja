extends Node
## Pictures of a serious accident at several moments: res://tools/incident_shot.tscn -- <folder> [city]
var m: Node; var cam := Camera3D.new(); var n := 0
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	m = (load("res://core/main.tscn") as PackedScene).instantiate(); m.session_seed = 51; m.city = a[1] if a.size() > 1 else "sabarpur"; add_child(m)
	await get_tree().process_frame
	await m.start("auto"); m.governor.enabled = false; m.hud.visible = false; m.set_weather(16.0, 0.0)
	for c in m.get_children(): if c is CanvasLayer: c.visible = false
	RenderingServer.render_loop_enabled = false
	for i in 60: await get_tree().physics_frame
	var best: CrowdField.Walker = null; var near := 1e9
	for k: CrowdField.Walker in m.world.crowd.walkers:
		if not k.out_now or k.state != 0 or k.party.members.size() > 1: continue
		var d: float = k.pos.distance_to(m.vehicle.global_position)
		if d < near: near = d; best = k
	var l: Dictionary = m.world.graph.nearest_lane(best.pos)
	m.vehicle.teleport(Transform3D(Basis.looking_at(l.direction, Vector3.UP), (l.point as Vector3) + (l.direction as Vector3) * 5.5 + Vector3.UP * 0.05))
	for i in 30: await get_tree().physics_frame
	cam.fov = 52.0; add_child(cam); cam.make_current()
	m.incidents._speed_was = 9.0; m.incidents.report("person", best.pos, 9.0, best)
	var inc: Incident = m.incidents.incident
	for t: float in [2.2, 14.0, 40.0, 50.0, 58.0, 66.0]:
		while inc.age < t and m.incidents.incident != null: await get_tree().physics_frame
		var focus: Vector3 = m.incidents.victims[0].pos if not m.incidents.victims.is_empty() else inc.at
		if t == 40.0 and m.incidents.police != null: focus = m.incidents.police.global_position
		var off := -inc.left * 5.0 - inc.dir * 3.0 + Vector3.UP * 2.2
		if t == 40.0: off = -inc.left * 5.0 - inc.dir * 8.0 + Vector3.UP * 2.8
		cam.look_at_from_position(focus + off, focus + Vector3.UP * 0.7)
		RenderingServer.render_loop_enabled = true
		for i in 3: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/i%d.png" % [a[0], n]); n += 1
		RenderingServer.render_loop_enabled = false
		print("PIC ", t, " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()
