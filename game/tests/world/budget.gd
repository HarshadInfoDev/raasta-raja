extends Node
## Prints what every group of the real game costs at the start view. Run res://tests/world/budget.tscn -- <hour> <rain>
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var m: Node = (load("res://core/main.tscn") as PackedScene).instantiate()
	add_child(m); await get_tree().process_frame
	await m.start("auto"); m.governor.enabled = false; m.set_weather(float(a[0]), float(a[1]))
	for i in 20: await get_tree().process_frame
	var w: CityWorld = m.world
	print("SHOT quality ", w.quality, " near ", w._near.size(), " at ", m.vehicle.global_position)
	var info := func() -> PackedInt32Array:
		for i in 3: await get_tree().process_frame
		var v := get_viewport(); var o: PackedInt32Array = []
		for t in 3: for k: int in [Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME]: o.append(v.get_render_info(t, k))
		o.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)); o.append(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		return o
	var all: PackedInt32Array = await info.call(); print("SHOT all  [view draws, tris, shadow draws, tris, 2d draws, tris, total draws, tris] ", all)
	var far: Array = []; var mid: Array = []
	for c in w.get_children(): if c is MeshInstance3D and not w._near.has(c): (mid if (c as MeshInstance3D).visibility_range_end > 0.0 else far).append(c)
	var groups := {"far": far, "mid": mid, "near": w._near, "traffic": [w.traffic], "crowd mm+persons": [w.crowd], "ropes": [w.ropes], "vehicle": [m.vehicle], "driver": [m.driver], "hud": [m.hud]}
	for g: String in groups:
		for n: Node in groups[g]: n.set("visible", false)
		var b: PackedInt32Array = await info.call(); var d := ""
		for i in all.size(): d += " %7d" % (all[i] - b[i])
		print("SHOT %-18s%s" % [g, d])
		for n: Node in groups[g]: n.set("visible", true)
	get_viewport().get_texture().get_image().save_png("/home/claude/run/world_shots/budget.png")
	get_tree().quit()
