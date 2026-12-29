extends SceneTree
## Turns clips.json + clips.bin into one AnimationLibrary. Usage (from any project folder):
## godot --headless --path <project copy> --script <this file> -- <folder with clips.*> <out folder> [add]
## With `add` the library in the out folder stays as it is and only gets the new clips; a clip of the same name is replaced.
const KEEP_DEG := 0.18    ## a key is dropped when the neighbours already give this bone within this angle
const KEEP_LEG_DEG := 0.05 ## legs are exact, or planted feet would tremble
const KEEP_M := 0.0004
const LONGEST := 10       ## frames between two keys at most

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var facts: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0] + "/clips.json"))
	var raw := FileAccess.get_file_as_bytes(a[0] + "/clips.bin").to_float32_array()
	var bones: Array = facts.bones
	var width := bones.size() * 4 + 3
	var add := a.size() > 2 and a[2] == "add"
	var lib := ResourceLoader.load(a[1] + "/clips.res", "", ResourceLoader.CACHE_MODE_IGNORE) as AnimationLibrary if add else AnimationLibrary.new()
	var kept := 0
	var all := 0
	for id: String in facts.clips:
		var c: Dictionary = facts.clips[id]
		var n := int(c.frames)
		var an := Animation.new()
		an.length = (n - 1) / float(facts.fps)
		an.step = 1.0 / float(facts.fps)
		an.loop_mode = Animation.LOOP_LINEAR if c.loop else Animation.LOOP_NONE
		for b in bones.size():
			var q: Array[Quaternion] = []
			for f in n:
				var o := int(c.offset) + f * width + b * 4
				q.append(Quaternion(raw[o], raw[o + 1], raw[o + 2], raw[o + 3]).normalized())
			var near := deg_to_rad(KEEP_LEG_DEG if ["pelvis", "thigh_l", "thigh_r", "calf_l", "calf_r", "foot_l", "foot_r"].has(bones[b]) else KEEP_DEG)
			var t := an.add_track(Animation.TYPE_ROTATION_3D)
			an.track_set_path(t, NodePath(".:" + str(bones[b])))
			an.track_set_interpolation_loop_wrap(t, true)
			for f in _keys(n, func(i: int, j: int, k: int) -> bool: return q[i].slerp(q[k], float(j - i) / (k - i)).angle_to(q[j]) < near):
				an.rotation_track_insert_key(t, f / float(facts.fps), q[f])
				kept += 1
			all += n
		var p: Array[Vector3] = []
		for f in n:
			var o := int(c.offset) + f * width + bones.size() * 4
			p.append(Vector3(raw[o], raw[o + 1], raw[o + 2]))
		var t := an.add_track(Animation.TYPE_POSITION_3D)
		an.track_set_path(t, NodePath(".:pelvis"))
		for f in _keys(n, func(i: int, j: int, k: int) -> bool: return p[i].lerp(p[k], float(j - i) / (k - i)).distance_to(p[j]) < KEEP_M):
			an.position_track_insert_key(t, f / float(facts.fps), p[f])
		if lib.has_animation(id): lib.remove_animation(id)
		lib.add_animation(id, an)
	var err := ResourceSaver.save(lib, a[1] + "/clips.res", ResourceSaver.FLAG_COMPRESS)
	for id: String in facts.clips:
		facts.clips[id].seconds = snappedf((int(facts.clips[id].frames) - 1) / float(facts.fps), 0.001)
		facts.clips[id].erase("offset")
		facts.clips[id].erase("frames")
	facts.erase("bones")
	if add:
		var was: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[1] + "/clips.json"))
		was.clips.merge(facts.clips, true)
		facts = was
	var out := FileAccess.open(a[1] + "/clips.json", FileAccess.WRITE)
	out.store_string(JSON.stringify(facts, " "))
	out.close()
	print("LIBRARY %d clips, %d of %d keys kept, error %d" % [facts.clips.size(), kept, all, err])
	quit()

## Greedy: from each kept key reach as far as every frame in between is still close enough.
func _keys(n: int, fits: Callable) -> PackedInt32Array:
	var out: PackedInt32Array = [0]
	var i := 0
	while i < n - 1:
		var k := i + 1
		while k + 1 < n and k + 1 - i <= LONGEST:
			var ok := true
			for j in range(i + 1, k + 1):
				if not fits.call(i, j, k + 1): ok = false; break
			if not ok: break
			k += 1
		out.append(k)
		i = k
	return out
