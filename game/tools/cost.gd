extends Node
## Measures what the game's own scripts cost per frame, system by system, with the real game running and driving.
## godot --headless --fixed-fps 60 --path . res://tools/cost.tscn -- [city] [seconds]
class Mark extends Node:
	var other: Mark
	var t0 := 0
	var p0 := 0
	var ms := 0.0
	var pms := 0.0
	func _process(_d: float) -> void:
		if other == null: t0 = Time.get_ticks_usec()
		else: ms += (Time.get_ticks_usec() - other.t0) / 1000.0
	func _physics_process(_d: float) -> void:
		if other == null: p0 = Time.get_ticks_usec()
		else: pms += (Time.get_ticks_usec() - other.p0) / 1000.0
var main: Node
func _ready() -> void:
	var a := OS.get_cmdline_user_args(); var city := a[0] if a.size() > 0 else "ahmedabad"
	main = (load("res://core/main.tscn") as PackedScene).instantiate(); main.session_seed = 61; main.city = city
	add_child(main); await get_tree().process_frame; await main.start("auto")
	var first := Mark.new(); first.process_priority = -9999; first.process_physics_priority = -9999; add_child(first)
	var last := Mark.new(); last.process_priority = 9999; last.process_physics_priority = 9999; last.other = first; add_child(last)
	var pilot := (load("res://tests/core/autopilot.gd") as GDScript).new() as Node; add_child(pilot); pilot.begin(main)
	pilot.set_goal(main.world.graph.nearest_lane(Vector3(-200, 0, 100), Vector3(0, 0, 1)).point if a.size() < 2 else Vector3(1343, 0, 100))
	main.world.set_time(18.5)
	for i in 240: await get_tree().physics_frame
	var base := await _run(first, last, 300)
	print("COST all: process %.2f ms, physics %.2f ms per step" % base)
	for q: Array in [["traffic", main.world.traffic], ["crowd", main.world.crowd], ["world", main.world], ["ropes", main.world.ropes], ["vehicle", main.vehicle], ["driver", main.driver], ["camera", main.camera], ["director", main.director], ["hud", main.hud], ["voices", main.voices], ["incidents", main.incidents], ["pilot", pilot], ["main", main]]:
		var n: Node = q[1]; var list: Array = []
		_collect(n, list) if n != main else list.append(main)
		for m: Node in list: m.set_meta("was", [m.is_processing(), m.is_physics_processing()]); m.set_process(false); m.set_physics_process(false)
		var r := await _run(first, last, 120)
		for m: Node in list: m.set_process(m.get_meta("was")[0]); m.set_physics_process(m.get_meta("was")[1])
		var b := await _run(first, last, 120)
		print("COST %-10s process %.2f  physics %.2f" % [q[0], b[0] - r[0], b[1] - r[1]])
	get_tree().quit()
func _collect(n: Node, o: Array) -> void:
	o.append(n)
	for c in n.get_children(): _collect(c, o)
func _run(f: Mark, l: Mark, n: int) -> Array:
	l.ms = 0.0; l.pms = 0.0
	for i in n: await get_tree().process_frame
	return [l.ms / n, l.pms / n]
