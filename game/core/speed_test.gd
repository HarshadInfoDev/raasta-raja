class_name SpeedTest
extends CanvasLayer
## Test builds only. A small line with frame rate, CPU and GPU time. Tapping it runs a 35 second test that
## switches parts of the game off one by one, and shows how long a frame takes each time.
## The owner has only a phone, so the result is one screen to photograph.

const SETTLE_S := 1.0
const MEASURE_S := 2.2

var main: Node
var results: PackedStringArray = []
var running := false
var _line := Button.new()
var _panel := PanelContainer.new()
var _text := Label.new()
var _vp: RID
var _next := 0.0

func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)
	_line.flat = true
	_line.focus_mode = Control.FOCUS_NONE
	_line.add_theme_font_size_override("font_size", 20)
	_line.add_theme_constant_override("outline_size", 6)
	_line.add_theme_color_override("font_outline_color", Color.BLACK)
	_line.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_line.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_line.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_line.pressed.connect(run)
	add_child(_line)
	_text.add_theme_font_size_override("font_size", 24)
	_panel.add_child(_text)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel.visible = false
	_panel.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and not running: _panel.visible = false)
	add_child(_panel)

func _process(dt: float) -> void:
	_next -= dt
	if _next > 0.0 or running: return
	_next = 1.0
	_line.text = "v%s   %d FPS   step %d   cpu %.0f  gpu %.0f ms   (tap: speed test)" % [
		ProjectSettings.get_setting("application/config/version"), Engine.get_frames_per_second(),
		main.governor.step, _cpu(), RenderingServer.viewport_get_measured_render_time_gpu(_vp)]

func _cpu() -> float:
	return RenderingServer.viewport_get_measured_render_time_cpu(_vp) + RenderingServer.get_frame_setup_time_cpu()

func run() -> void:
	if running: return
	running = true
	results.clear()
	var vp := get_viewport()
	var was := {"scale": vp.scaling_3d_scale, "msaa": vp.msaa_3d, "fps": Engine.max_fps, "auto": main.governor.enabled}
	main.governor.enabled = false
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var size := DisplayServer.window_get_size()
	results.append("%s  %s  %dx%d  %s" % [OS.get_model_name(), RenderingServer.get_video_adapter_name(), size.x, size.y, ProjectSettings.get_setting("application/config/version")])
	_panel.visible = true
	_line.text = "..."
	await _measure("as played, scale %.2f" % vp.scaling_3d_scale)
	vp.scaling_3d_scale = 0.3
	await _measure("very few 3D pixels")
	vp.scaling_3d_scale = was.scale
	vp.msaa_3d = Viewport.MSAA_DISABLED
	await _measure("no edge smoothing")
	vp.msaa_3d = was.msaa
	var lights: Array[Node] = main.find_children("*", "Light3D", true, false).filter(func(l: Node) -> bool: return (l as Light3D).shadow_enabled)
	for l: Light3D in lights: l.shadow_enabled = false
	await _measure("no shadows")
	for l: Light3D in lights: l.shadow_enabled = true
	await _without("no traffic", [main.world.traffic])
	await _without("no people", [main.world.crowd])
	await _without("no HUD", [main.hud])
	await _without("no city at all", [main.world])
	vp.scaling_3d_scale = was.scale
	Engine.max_fps = was.fps
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	main.governor.enabled = was.auto
	results.append("Done. Please send a screenshot. Tap to close.")
	_text.text = "\n".join(results)
	print(_text.text)
	running = false

func _without(what: String, nodes: Array) -> void:
	var modes: Array[int] = []
	for n: Node in nodes:
		modes.append(n.process_mode)
		n.set("visible", false)
		n.process_mode = Node.PROCESS_MODE_DISABLED
	await _measure(what)
	for i in nodes.size():
		nodes[i].set("visible", true)
		nodes[i].process_mode = modes[i]

func _measure(what: String) -> void:
	_text.text = "\n".join(results) + "\ntesting: " + what
	await get_tree().create_timer(SETTLE_S).timeout
	var times: PackedFloat32Array = []
	var cpu := 0.0
	var gpu := 0.0
	var script := 0.0
	var t0 := Time.get_ticks_usec()
	var last := t0
	while last - t0 < MEASURE_S * 1000000.0:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		times.append((now - last) / 1000.0)
		last = now
		cpu += _cpu()
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
		script += (Performance.get_monitor(Performance.TIME_PROCESS) + Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0
	times.sort()
	var n := times.size()
	results.append("%-26s %5.1f ms  (%2.0f fps)  cpu %4.1f  gpu %4.1f  game %4.1f  draws %d  tris %dk" % [
		what, times[n / 2], 1000.0 / maxf(times[n / 2], 0.1), cpu / n, gpu / n, script / n,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0)])
