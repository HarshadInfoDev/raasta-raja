class_name SpeedTest
extends Node
## Finds out what makes this phone slow: the camera circles the standing vehicle a few times, and each time one part
## of the picture is switched off. The time that saves is what the part costs. Ends with one page of text that the
## player can copy or photograph. Everything is put back as it was.

signal finished(report: String)

## [name, what is off]. The first lap only lets the phone prepare its shaders and is not reported.
## The phone runs without a limit meanwhile, else it slows its graphics chip down and every number looks alike.
## "now" is the picture as the game shows it at the moment, all others start from the full picture with shadows.
const PHASES: Array[Array] = [["warm", ""], ["now", "now"], ["all", ""], ["no shadows", "shadows"], ["half pixels", "pixels"], ["no traffic", "traffic"], ["no people", "people"], ["no screens", "screens"], ["empty", "all"]]
const SETTLE := 0.35              ## share of each phase that is not measured

var seconds := 4.5                ## per phase
var results: Array[Dictionary] = []
var _main: Node
var _cam := Camera3D.new()
var _was: Camera3D
var _input: DriverInput
var _label := Label.new()
var _layer := CanvasLayer.new()
var _phase := -1
var _t := 0.0
var _last := 0
var _ms: PackedFloat32Array = []
var _cpu := 0.0
var _gpu := 0.0
var _script := 0.0
var _draws := 0
var _tris := 0
var _step := 0
var _choice := ""               ## what the game does with the result
var _enabled := true


func begin(main: Node) -> void:
	_main = main
	process_mode = Node.PROCESS_MODE_ALWAYS
	_step = main.governor.step; _enabled = main.governor.enabled; main.governor.enabled = false
	_was = get_viewport().get_camera_3d()
	add_child(_cam); _cam.fov = 65.0; _cam.make_current()
	_input = main.vehicle.input
	main.vehicle.input = DriverInput.new(); main.vehicle.input.headlight = _input.headlight
	main.hud.close_phone(); main.hud.controls.set_active(false)
	_layer.layer = 60; add_child(_layer); _layer.add_child(_label)
	_label.add_theme_font_override("font", UiKit.bold_font()); _label.add_theme_font_size_override("font_size", 32); _label.add_theme_constant_override("outline_size", 10); _label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED; _label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 24); _label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_next()


func _process(_dt: float) -> void:
	if _main == null or _phase >= PHASES.size(): return
	var now := Time.get_ticks_usec(); var ms := (now - _last) / 1000.0; _last = now
	_t += ms / 1000.0
	_main.vehicle.input.brake = 1.0 if absf(_main.vehicle.speed_mps) > 0.4 else 0.0
	var a: float = _t / seconds * TAU * 0.6 + _main.vehicle.global_rotation.y; var at: Vector3 = _main.vehicle.global_position
	_cam.look_at_from_position(at + Vector3(sin(a) * 7.0, 2.6, cos(a) * 7.0), at + Vector3(0, 1.4, 0))
	if _t < seconds * SETTLE: return
	var rid := get_viewport().get_viewport_rid()
	_ms.append(ms); _cpu += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu(); _gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
	_script += _main.clock.take()
	_draws = maxi(_draws, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)); _tris = maxi(_tris, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	if _t >= seconds: _close_phase(); _next()


func _close_phase() -> void:
	var n := _ms.size(); var sorted := _ms.duplicate(); sorted.sort(); var sum := 0.0
	for v in _ms: sum += v
	results.append({"name": PHASES[_phase][0], "fps": 1000.0 * n / maxf(sum, 0.001), "avg": sum / n, "p95": sorted[mini(int(n * 0.95), n - 1)], "cpu": _cpu / n, "gpu": _gpu / n, "script": _script / n, "draws": _draws, "tris": _tris})


func _next() -> void:
	_phase += 1; _t = 0.0; _ms.clear(); _cpu = 0.0; _gpu = 0.0; _script = 0.0; _draws = 0; _tris = 0; _last = Time.get_ticks_usec()
	if _phase >= PHASES.size(): _finish(); return
	_switch(PHASES[_phase][1])
	_label.text = "%s  %d / %d" % [UiText.t("ui_speed_test"), _phase + 1, PHASES.size()]


func _switch(off: String) -> void:
	var every := off == "all"
	_main.governor.step = _step if off == "now" else 1
	_main.apply_quality(); Engine.max_fps = 0
	if off == "shadows" or every: _main.world.sky.set_shadow_quality(false, 32.0)
	if off == "pixels" or every: get_viewport().scaling_3d_scale *= 0.5
	_show(_main.world.traffic, not (off == "traffic" or every))
	_show(_main.world.crowd, not (off == "people" or every))
	_main.hud.visible = not (off == "screens" or every)


static func _show(n: Node3D, on: bool) -> void:
	n.visible = on
	n.process_mode = Node.PROCESS_MODE_INHERIT if on else Node.PROCESS_MODE_DISABLED


func _finish() -> void:
	_switch("now")
	_main.vehicle.input = _input; _main.hud.controls.set_active(true)
	if _was != null and is_instance_valid(_was): _was.make_current()
	_main.governor.step = _step; _main.governor.enabled = _enabled; _main.apply_quality()
	if _enabled: _choose()
	_layer.visible = false
	finished.emit(report())


## The full picture was measured, so the game need not guess: the fastest pace that leaves a fifth of the time free.
func _choose() -> void:
	var g: QualityGovernor = _main.governor
	for r in results:
		if r.name != "all" or r.gpu <= 0.0 or _main.governor.target_fps <= QualityGovernor.STEADY_FPS: continue
		for rate: float in g.rates:
			var room := 800.0 / rate
			if r.gpu > room or r.cpu + r.script > room or r.p95 > 1150.0 / rate: continue
			g.settle(rate, 1); _choice = "set to %d FPS with shadows" % int(rate)
			return


func report() -> String:
	var w := get_window().size; var info := RenderingServer.get_video_adapter_name()
	var out: PackedStringArray = [
		"RideWala %s   %s   %s" % [ProjectSettings.get_setting("application/config/version"), OS.get_model_name(), OS.get_version()],
		"%s   %d x %d   %d Hz   graphics %d   step %d   %d lines" % [info, w.x, w.y, roundi(maxf(DisplayServer.screen_get_refresh_rate(), 0.0)), int(_main._settings.value("graphics")), _step, roundi(w.y * get_viewport().scaling_3d_scale)],
		"%d cores   %d MB used" % [OS.get_processor_count(), int(Performance.get_monitor(Performance.MEMORY_STATIC) + Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) / 1048576], ""]
	for r in results.slice(1):
		out.append("%s:  %d FPS   %.0f ms, worst %.0f   code %.0f   draw %.0f   gpu %s   %d / %dk" % [r.name, roundi(r.fps), r.avg, r.p95, r.script, r.cpu, "%.0f" % r.gpu if r.gpu > 0.0 else "?", r.draws, r.tris / 1000])
	if _choice != "": out.append_array(["", _choice])
	return "\n".join(out)
