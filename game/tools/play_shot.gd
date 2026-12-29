extends Node
## Pictures of the real game. Usage: ... res://tools/play_shot.tscn -- <auto|bike|car> <out_prefix> <list like noon:12:0,night:21:0,rain:21:1> [hud 0|1]
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var m: Node = (load("res://core/main.tscn") as PackedScene).instantiate()
	add_child(m)
	await get_tree().process_frame
	await m.start(a[0])
	m.governor.enabled = false
	m.hud.visible = a.size() < 4 or a[3] == "1"
	for spec in a[2].split(","):
		var p := spec.split(":")
		m.set_weather(float(p[1]), float(p[2]))
		for i in 40: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s_%s.png" % [a[1], p[0]])
		print("SHOT ", p[0], " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), " video MB ", int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0))
	get_tree().quit()
