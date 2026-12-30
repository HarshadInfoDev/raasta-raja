extends TestCase
## Distant people: the baked poses against the real skeleton, one draw per body, feet that keep up with the ground, cost.

## The shader's arithmetic: matrix of a kept bone at a phase of a clip.
func _bone(d: HumanCrowdBody, b: int, clip: int, phase: float) -> Transform3D:
	var c := d.clips[clip]
	var f := phase * (c.y - 1.0)
	var r0 := int(c.x + floorf(f))
	var r1 := int(c.x + minf(floorf(f) + 1.0, c.y - 1.0))
	var get_m := func(row: int) -> Transform3D:
		var x := d.poses.get_pixel(b * 3, row); var y := d.poses.get_pixel(b * 3 + 1, row); var z := d.poses.get_pixel(b * 3 + 2, row)
		return Transform3D(Vector3(x.r, y.r, z.r), Vector3(x.g, y.g, z.g), Vector3(x.b, y.b, z.b), Vector3(x.a, y.a, z.a))
	var a: Transform3D = get_m.call(r0); var z: Transform3D = get_m.call(r1); var t := f - floorf(f)
	return Transform3D(a.basis.x.lerp(z.basis.x, t), a.basis.y.lerp(z.basis.y, t), a.basis.z.lerp(z.basis.z, t), a.origin.lerp(z.origin, t))


func _vertex(d: HumanCrowdBody, a: Array, i: int, clip: int, phase: float) -> Vector3:
	var cu: PackedFloat32Array = a[Mesh.ARRAY_CUSTOM0]
	var v: Vector3 = a[Mesh.ARRAY_VERTEX][i]
	var w := cu[i * 4 + 2]
	return _bone(d, int(cu[i * 4]), clip, phase) * v * w + _bone(d, int(cu[i * 4 + 1]), clip, phase) * v * (1.0 - w)


func test_baked_poses_match_the_skeleton() -> void:
	for body in HumanCrowd.bodies().size():
		var d := HumanCrowd.bodies()[body]
		var h := HumanAvatar.new(); add_child(h); h.setup(1, "pedestrian", body); h.set_process(false)
		h.height_scale = 1.0; h._rig.basis = Basis(Vector3.UP, PI)
		var s := h.skeleton()
		var mi := h.find_child("LOD2", true, false) as MeshInstance3D
		var src := mi.mesh.surface_get_arrays(0)
		var baked := d.mesh.surface_get_arrays(0)
		var count: int = (src[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		var per := (src[Mesh.ARRAY_BONES] as PackedInt32Array).size() / count
		var worst := 0.0; var sum := 0.0; var k := 0; var all: PackedFloat32Array = []
		for clip in HumanCrowd.CLIPS.size():
			var id := HumanCrowd.clip_for(HumanCrowd.CLIPS[clip], HumanBody.facts(d.id))
			h.animation_player().play(id, 0.0)
			for phase: float in [0.13, 0.62]:
				h.animation_player().seek(phase * float(HumanClips.facts(id).seconds), true)
				for i in range(3, count, 29):
					var real := Vector3.ZERO
					for j in per:
						var w: float = src[Mesh.ARRAY_WEIGHTS][i * per + j]
						if w > 0.0:
							var bind: int = src[Mesh.ARRAY_BONES][i * per + j]
							var b := s.find_bone(mi.skin.get_bind_name(bind)) if mi.skin.get_bind_name(bind) != &"" else mi.skin.get_bind_bone(bind)
							## fingers are left out of the crowd on purpose
							while s.get_bone_name(b).contains("_0") and not s.get_bone_name(b).begins_with("spine") and not s.get_bone_name(b).begins_with("neck"): b = s.get_bone_parent(b)
							real += s.get_bone_global_pose(b) * s.get_bone_global_rest(b).affine_inverse() * (src[Mesh.ARRAY_VERTEX][i] as Vector3) * w
					real = Basis(Vector3.UP, PI) * real
					var e := real.distance_to(_vertex(d, baked, i, clip, phase))
					worst = maxf(worst, e); sum += e; k += 1; all.append(e)
		all.sort()
		var p95 := all[int(all.size() * 0.95)]
		print("      [m] %s: crowd against skeleton, mean %.1f mm, 95%% within %.1f mm, worst %.1f mm of %d points" % [d.id, sum / k * 1000.0, p95 * 1000.0, worst * 1000.0, k])
		## the worst points are skirt folds between two running legs, which hang on more than two bones
		check(sum / k < 0.008 and p95 < 0.03 and worst < 0.15, "%s: crowd pose is off by up to %.1f cm" % [d.id, worst * 100.0])
		h.queue_free()


func test_loops_and_facts() -> void:
	for d in HumanCrowd.bodies():
		equal(d.clips.size(), HumanCrowd.CLIPS.size(), d.id + " clips")
		check(d.mesh.get_surface_count() == 1, d.id + " needs more than one draw")
		var tris := (d.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
		check(tris > 300 and tris < 1000, "%s has %d triangles in the crowd" % [d.id, tris])
		for c in d.clips.size():
			var v := d.clips[c]
			check(v.x + v.y <= d.poses.get_height(), "%s clip %d leaves the texture" % [d.id, c])
			if v.z > 0.5: for x in range(0, d.poses.get_width(), 7): check(d.poses.get_pixel(x, int(v.x)).is_equal_approx(d.poses.get_pixel(x, int(v.x + v.y) - 1)), "%s: %s does not close" % [d.id, HumanCrowd.CLIPS[c]])


func test_feet_keep_up_with_the_ground() -> void:
	for body in HumanCrowd.bodies().size():
		var d := HumanCrowd.bodies()[body]
		var h := HumanAvatar.new(); add_child(h); h.setup(1, "pedestrian", body); h.set_process(false)
		var s := h.skeleton()
		for clip: int in [HumanCrowd.WALK, HumanCrowd.HURRY, HumanCrowd.RUN]:
			var v := HumanCrowd.natural_speed(body, clip) * 0.9
			var rate := HumanCrowd.rate_for(body, clip, v)
			var worst := 0.0
			var touched := 0
			for side: int in 2:
				## the point of the sole under the ball of the foot; the heel lifts before it
				var under := s.get_bone_global_rest(s.find_bone(["ball_l", "ball_r"][side])).origin * Vector3(1, 0, 1)
				var held: Variant = null
				for i in 90:
					var t := i / 45.0
					var p := _bone(d, [16, 20][side], clip, fposmod(t * rate, 1.0)) * under + Vector3(0, 0, -v * t)
					if p.y > 0.012: held = null; continue
					touched += 1
					if held == null: held = p
					worst = maxf(worst, Vector2(p.x - held.x, p.z - held.z).length())
			print("      [m] %s %s at %.2f m/s: a planted sole moves %.1f cm" % [d.id, HumanCrowd.CLIPS[clip], v, worst * 100.0])
			check(touched > 10, "%s: soles never touch the ground" % d.id)
			check(worst < 0.05, "%s %s: feet slide %.1f cm" % [d.id, HumanCrowd.CLIPS[clip], worst * 100.0])
		h.queue_free()


func test_a_hundred_people_are_few_draws() -> void:
	var c := HumanCrowd.new(); add_child(c); c.setup(30)
	var bodies := HumanCrowd.bodies().size()
	var rng := RandomNumberGenerator.new(); rng.seed = 4
	var t := 1 << 30
	var shown := 0
	for r in 5:
		var t0 := Time.get_ticks_usec()
		c.begin()
		shown = 0
		for i in 100: if c.put(i % bodies, Transform3D(Basis.IDENTITY, Vector3(i, 0, 0)), HumanCrowd.WALK, 0.3, 0.8, HumanCrowd.tint_for(rng)): shown += 1
		c.commit()
		t = mini(t, Time.get_ticks_usec() - t0)
	equal(shown, mini(100, 30 * bodies), "people shown")
	check(c.draws() <= bodies + 1 and c.get_child_count() == bodies + 1, "%d draws for %d bodies" % [c.draws(), bodies])
	check(not c.put(0, Transform3D.IDENTITY, 0, 0, 0, 0) or bodies > 3, "a full list still takes people")
	print("      [m] placing 100 people takes %d us, %d draws" % [t, c.draws()])
	check(t < 500, "placing 100 people takes %d us" % t)
	c.queue_free()


func test_steps_carry_the_person() -> void:
	check(HumanCrowd.shift(0, HumanCrowd.STEP_LEFT, 0.0).length() < 0.001, "moved before the step")
	var l := HumanCrowd.shift(0, HumanCrowd.STEP_LEFT, 1.0)
	var r := HumanCrowd.shift(0, HumanCrowd.STEP_RIGHT, 1.0)
	check(l.x < -0.4 and r.x > 0.4, "steps go %s and %s" % [l, r])       # facing -Z, left is -X
	check(HumanCrowd.shift(0, HumanCrowd.STARTLE, 1.0).z > 0.3, "startled people do not step back")
