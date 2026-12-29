extends Node
## Usage: godot --headless --path . res://tests/runner.tscn -- <area|all>
func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var want: String = args[0] if args.size() > 0 else "all"
	var passed := 0
	var failed := 0
	for area in DirAccess.get_directories_at("res://tests"):
		if want != "all" and want != area: continue
		for f in DirAccess.get_files_at("res://tests/" + area):
			if not (f.begins_with("test_") and f.ends_with(".gd")): continue
			var script: GDScript = load("res://tests/%s/%s" % [area, f])
			if script == null or not script.can_instantiate():
				failed += 1; print("FAIL  %s/%s does not compile" % [area, f]); continue
			for m in script.get_script_method_list():
				if not str(m.name).begins_with("test_"): continue
				if args.size() > 1 and not str(m.name).contains(args[1]): continue
				var t: TestCase = script.new()
				add_child(t)
				await t.call(m.name)
				if t._errors.is_empty(): passed += 1; print("PASS  %s/%s" % [f, m.name])
				else:
					failed += 1; print("FAIL  %s/%s" % [f, m.name])
					for e in t._errors: print("      ", e)
				t.queue_free()
				await get_tree().process_frame
	print("RESULT %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 or passed == 0 else 0)
