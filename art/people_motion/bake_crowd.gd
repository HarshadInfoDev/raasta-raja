extends SceneTree
## Bakes the light model of every body for the crowd: a mesh with two bones a vertex, and the pose of every frame as a texture.
## Usage: godot --headless --path <project copy with imported people> --script <this file> -- <out folder>
const KEEP: PackedStringArray = ["pelvis", "spine_01", "spine_02", "spine_03", "neck_01", "head", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l",
	"clavicle_r", "upperarm_r", "lowerarm_r", "hand_r", "thigh_l", "calf_l", "foot_l", "ball_l", "thigh_r", "calf_r", "foot_r", "ball_r"]
const FAST := 15.0
const SLOW := 7.5

func _init() -> void:
	await process_frame
	var out: String = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(out)
	for id in HumanBody.ids(): _bake(id, out)
	quit()

func _bake(id: String, out: String) -> void:
	var h := HumanAvatar.new()
	root.add_child(h)
	h.setup(1, "pedestrian", HumanBody.ids().find(id))
	h.set_process(false)
	var s := h.skeleton()
	var turn := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)      # the crowd faces -Z like everybody else
	var bones: PackedInt32Array = []
	for b in KEEP: bones.append(s.find_bone(b))
	## --- mesh: solid and hair in one surface, the two strongest bones of each vertex, fingers follow the hand
	var mi := h.find_child("LOD2", true, false) as MeshInstance3D
	var v: PackedVector3Array = []; var n: PackedVector3Array = []; var uv: PackedVector2Array = []; var col: PackedColorArray = []; var cu: PackedFloat32Array = []; var idx: PackedInt32Array = []
	for k in mi.mesh.get_surface_count():
		var a := mi.mesh.surface_get_arrays(k)
		var base := v.size()
		var count: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		v.append_array(a[Mesh.ARRAY_VERTEX]); n.append_array(a[Mesh.ARRAY_NORMAL]); uv.append_array(a[Mesh.ARRAY_TEX_UV])
		var c: Variant = a[Mesh.ARRAY_COLOR]
		for i in count: col.append(c[i] if c != null and k == 0 else Color(0, 0, 0))
		var bi: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var bw: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var per := bi.size() / count
		for i in count:
			var sum := {}
			for j in per:
				var w := bw[i * per + j]
				if w <= 0.0: continue
				var b := s.find_bone(mi.skin.get_bind_name(bi[i * per + j])) if mi.skin.get_bind_name(bi[i * per + j]) != &"" else mi.skin.get_bind_bone(bi[i * per + j])
				while b >= 0 and not bones.has(b): b = s.get_bone_parent(b)
				var at := maxi(bones.find(b), 0)
				sum[at] = float(sum.get(at, 0.0)) + w
			var order: Array = sum.keys()
			order.sort_custom(func(x: int, y: int) -> bool: return sum[x] > sum[y])
			var w0: float = sum[order[0]]
			var w1: float = sum[order[1]] if order.size() > 1 else 0.0
			cu.append_array([float(order[0]), float(order[1]) if order.size() > 1 else float(order[0]), w0 / (w0 + w1), 1.0 if k == 1 else 0.0])
		for i: int in a[Mesh.ARRAY_INDEX]: idx.append(base + i)
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v; arrays[Mesh.ARRAY_NORMAL] = n; arrays[Mesh.ARRAY_TEX_UV] = uv; arrays[Mesh.ARRAY_COLOR] = col; arrays[Mesh.ARRAY_CUSTOM0] = cu; arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.custom_aabb = AABB(Vector3(-0.9, -0.1, -0.9), Vector3(1.8, 2.1, 1.8))
	## --- poses
	var rows: Array[PackedColorArray] = []
	var clips: Array = []
	for name: String in HumanCrowd.CLIPS:
		var clip := HumanCrowd.clip_for(name, HumanBody.facts(id))
		var f := HumanClips.facts(clip)
		var fps := FAST if f.has("speed") or not f.loop else SLOW
		var frames := maxi(2, int(ceilf(float(f.seconds) * fps)) + 1)
		clips.append(Vector4(rows.size(), frames, 1.0 if f.loop else 0.0, 0.0))
		h.animation_player().play(clip, 0.0)
		for i in frames:
			var t := float(f.seconds) * i / (frames - 1)
			h.animation_player().seek(minf(t, float(f.seconds) - 0.0001) if not (f.loop and i == frames - 1) else 0.0, true)
			var row: PackedColorArray = []
			for b in bones:
				var m := turn * s.get_bone_global_pose(b) * s.get_bone_global_rest(b).affine_inverse()
				for r in 3: row.append(Color(m.basis.x[r], m.basis.y[r], m.basis.z[r], m.origin[r]))
			rows.append(row)
	var img := Image.create(bones.size() * 3, rows.size(), false, Image.FORMAT_RGBAH)
	for y in rows.size(): for x in rows[y].size(): img.set_pixel(x, y, rows[y][x])
	var data := HumanCrowdBody.new()
	data.id = id; data.mesh = mesh; data.poses = img; data.clips = PackedVector4Array(clips)
	var err := ResourceSaver.save(data, "%s/%s.res" % [out, id], ResourceSaver.FLAG_COMPRESS)
	print("CROWD %s: %d triangles, %d vertices, %d x %d poses, %.0f KB on disk, %.0f KB of poses in memory, error %d" % [id, idx.size() / 3, v.size(), img.get_width(), img.get_height(),
		FileAccess.get_file_as_bytes("%s/%s.res" % [out, id]).size() / 1024.0, img.get_data_size() / 1024.0, err])
	h.free()
