extends SceneTree
## Samples clips that are already in the library, so that new ones can be built on them without the first sources.
## Usage: godot --headless --path <any project> --script <this file> -- <folder with clips.res and clips.json> <out folder> [clip ...]
func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var lib := ResourceLoader.load(a[0] + "/clips.res") as AnimationLibrary
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0] + "/clips.json"))
	var raw: PackedFloat32Array = []
	var out := {}
	for id: String in (a.slice(2) if a.size() > 2 else PackedStringArray(lib.get_animation_list())):
		var an := lib.get_animation(id)
		var n := int(roundf(an.length * 30.0)) + 1
		var bones: Array = []
		out[id] = {"offset": raw.size(), "frames": n, "facts": facts.clips[id]}
		for t in an.get_track_count():
			var turns := an.track_get_type(t) == Animation.TYPE_ROTATION_3D
			bones.append(str(an.track_get_path(t).get_concatenated_subnames()) if turns else "hips")
			for f in n:
				var at := minf(f / 30.0, an.length)
				if f == n - 1 and an.loop_mode != Animation.LOOP_NONE: at = 0.0
				if turns:
					var q := an.rotation_track_interpolate(t, at)
					raw.append_array([q.x, q.y, q.z, q.w])
				else:
					var p := an.position_track_interpolate(t, at)
					raw.append_array([p.x, p.y, p.z])
		out[id].tracks = bones
	FileAccess.open(a[1] + "/old.json", FileAccess.WRITE).store_string(JSON.stringify(out))
	FileAccess.open(a[1] + "/old.bin", FileAccess.WRITE).store_buffer(raw.to_byte_array())
	print("DUMP %d clips" % out.size())
	quit()
