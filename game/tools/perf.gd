extends Node
## Drawing cost: res://tools/perf.tscn -- draw <picture prefix> <governor steps, like 0,6>. Needs a renderer and --fixed-fps 60.
## Start without a saved ride (XDG_DATA_HOME=/tmp/empty), or the vehicle stands at the saved place and views differ.
## On a software renderer the milliseconds only compare two versions on one machine. They say nothing about a phone.
## Script cost per frame, by area, with the autopilot off. Run headless: res://tools/perf.tscn -- <auto|bike|car> <hour>
## Each area is stopped in turn; the drop in time is what it costs. CPU only, and only comparable with runs on the
## same machine. Godot's TIME_PROCESS is the WORST frame of the last second and changes once a second, so every
## reading waits two seconds first and then averages four of those worst cases.
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0 and a[0] == "draw": await _draw_cost(a); return
	Engine.max_fps = 0
	var m: Node = (load("res://core/main.tscn") as PackedScene).instantiate()
	add_child(m); await get_tree().process_frame
	await m.start(a[0] if a.size() > 0 else "auto"); m.governor.enabled = false; m.set_weather(float(a[1]) if a.size() > 1 else 9.0, 0.0)
	for i in 200: await get_tree().process_frame
	m.rides.go_online()
	Engine.max_fps = 60
	var w: CityWorld = m.world
	var measure := func() -> PackedFloat64Array:
		for i in 125: await get_tree().process_frame
		var p := 0.0; var q := 0.0
		for i in 4:
			for j in 61: await get_tree().process_frame
			p += Performance.get_monitor(Performance.TIME_PROCESS); q += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
		return PackedFloat64Array([p / 4.0 * 1000.0, q / 4.0 * 1000.0])
	var all: PackedFloat64Array = await measure.call()
	print("PERF all              process %.3f ms  physics %.3f ms" % [all[0], all[1]])
	var groups := {"traffic": w.traffic, "crowd": w.crowd, "ropes": w.ropes, "hud": m.hud, "vehicle": m.vehicle, "driver": m.driver, "director": m.director, "camera": m.camera, "main": m, "world": w}
	for g: String in groups:
		var n: Node = groups[g]
		if n == null: continue
		var old := n.process_mode; n.process_mode = Node.PROCESS_MODE_DISABLED
		if g in ["main", "world"]:      # only the node itself, not what hangs below it
			n.process_mode = old; n.set_process(false); n.set_physics_process(false)
		var b: PackedFloat64Array = await measure.call()
		print("PERF without %-8s process %+.3f ms  physics %+.3f ms" % [g, b[0] - all[0], b[1] - all[1]])
		n.process_mode = old; n.set_process(true); n.set_physics_process(true)
	get_tree().quit()

func _draw_cost(a: PackedStringArray) -> void:
	var m: Node = (load("res://core/main.tscn") as PackedScene).instantiate()
	m.session_seed = 5
	add_child(m); await get_tree().process_frame
	await m.start("auto"); m.governor.enabled = false; m.hud.visible = false
	Engine.max_fps = 0
	for spec: Array in [["noon", 12.0, 0.0], ["night", 21.0, 0.0], ["rain", 21.0, 1.0]]:
		m.set_weather(spec[1], spec[2])
		for s: String in a[2].split(","):
			m.governor.step = int(s); m.apply_quality()
			for i in 16: await get_tree().process_frame      # shaders compile in the first ones
			await RenderingServer.frame_post_draw
			var t := _cpu_ms()
			for i in 10: await RenderingServer.frame_post_draw
			var ms := (_cpu_ms() - t) / 10.0
			get_viewport().get_texture().get_image().save_png("%s_%s_%s.png" % [a[1], spec[0], s])
			print("PERF %-5s step %s  %.0f CPU ms per frame  draws %d  tris %d  scale %.2f" % [spec[0], s, ms, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME), get_viewport().scaling_3d_scale])
	get_tree().quit()

## Processor time used by this program, all threads (Linux). Other programs on the machine do not disturb it.
func _cpu_ms() -> float:
	var f := FileAccess.open("/proc/self/stat", FileAccess.READ)
	if f == null: return Time.get_ticks_usec() / 1000.0
	var p := f.get_line().get_slice(") ", 1).split(" ")
	return (int(p[11]) + int(p[12])) * 10.0
