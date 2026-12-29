extends TestCase
## Near people: every clip on every body, feet that do not slide, hands on the grips, getting on and off, and the cost.

const LOOPING_MOVES: PackedStringArray = ["walk", "walk_f", "walk_old", "walk_fast", "run"]


func _avatar(look: int = 0, role: String = "passenger", rng_seed: int = 5) -> HumanAvatar:
	var h := HumanAvatar.new()
	add_child(h)
	h.setup(rng_seed, role, look)
	h.set_process(false)
	return h


## Heel, ball and toe tip of one foot in the space of the foot and ball bones, from the rest pose.
func _sole(s: Skeleton3D, side: String) -> Array:
	var f := s.find_bone("foot" + side)
	var b := s.find_bone("ball" + side)
	var ankle := s.get_bone_global_rest(f)
	var ball := s.get_bone_global_rest(b)
	var fwd := ball.origin - ankle.origin
	fwd = Vector3(fwd.x, 0, fwd.z).normalized()
	var k := s.motion_scale
	var under := Vector3(ball.origin.x, 0, ball.origin.z)
	return [[f, ankle.affine_inverse() * (Vector3(ankle.origin.x, 0, ankle.origin.z) - fwd * 0.055 * k)], [f, ankle.affine_inverse() * under], [b, ball.affine_inverse() * (under + fwd * 0.062 * k)]]


func _points(s: Skeleton3D, sole: Array) -> PackedVector3Array:
	var o: PackedVector3Array = []
	for p: Array in sole: o.append(s.get_bone_global_pose(p[0]) * (p[1] as Vector3))
	return o


func _set_pose(h: HumanAvatar, id: String, t: float) -> void:
	var p := h.animation_player()
	if p.current_animation != id: p.play(id, 0.0)
	p.seek(t, true)


func test_every_clip_on_every_body() -> void:
	var clips := HumanClips.library().get_animation_list()
	check(clips.size() >= 38, "only %d clips" % clips.size())
	for a in HumanAvatar.ANIMS: check(HumanClips.has(a), "no clip for " + a)
	for look in HumanBody.ids().size():
		var h := _avatar(look)
		var s := h.skeleton()
		for id: String in clips:
			var an := HumanClips.library().get_animation(id)
			for t in an.get_track_count():
				if s.find_bone(an.track_get_path(t).get_concatenated_subnames()) < 0: check(false, "%s lacks bone %s" % [h.body_id, an.track_get_path(t)])
			for k in 3:
				_set_pose(h, id, an.length * k / 2.0)
				var head := s.get_bone_global_pose(s.find_bone("head")).origin
				var hips := s.get_bone_global_pose(s.find_bone("pelvis")).origin
				check(head.is_finite() and hips.is_finite(), "%s %s is not a number" % [h.body_id, id])
				check(head.y - hips.y > 0.25 * s.motion_scale, "%s %s: head %.2f m above the hips" % [h.body_id, id, head.y - hips.y])
		h.queue_free()


func test_feet_do_not_slide() -> void:
	for look in HumanBody.ids().size():
		var h := _avatar(look)
		var s := h.skeleton()
		for id in LOOPING_MOVES:
			if id == "walk_fast" and HumanBody.facts(HumanBody.ids()[look]).get("old", false): continue      # never played by elders, see HumanCrowd.clip_for
			var f := HumanClips.facts(id)
			var v := float(f.speed) * s.motion_scale
			var n := int(roundf(float(f.seconds) * 60.0))
			var worst := 0.0
			var under := 0.0
			for side: String in ["_l", "_r"]:
				var sole := _sole(s, side)
				var touched := 0
				## one entry per sole point: where it first touched, as seen from the ground
				var held: Array = [null, null, null]
				for i in n * 2:
					_set_pose(h, id, fmod(i / 60.0, float(f.seconds)))
					var p := _points(s, sole)
					var low := minf(p[0].y, minf(p[1].y, p[2].y))
					under = minf(under, low)
					if low < 0.012: touched += 1
					for k in 3:
						if p[k].y > 0.004 or p[k].y > low + 0.002: held[k] = null; continue
						var w := Vector2(p[k].x, p[k].z + v * i / 60.0)
						if held[k] == null: held[k] = w
						worst = maxf(worst, (held[k] as Vector2).distance_to(w) * 100.0)
				check(touched > n * 2 * (0.45 if id != "run" else 0.25), "%s %s%s touches the ground in only %d of %d frames" % [h.body_id, id, side, touched, n * 2])
			print("      [m] %s %s: %.2f m/s, largest slide of a planted point %.1f cm, deepest %.1f cm" % [h.body_id, id, v, worst, under * 100.0])
			check(worst < 2.5, "%s %s slides %.1f cm in a step" % [h.body_id, id, worst])
			check(under > -0.025, "%s %s goes %.1f cm into the ground" % [h.body_id, id, -under * 100.0])
		h.queue_free()


func test_loops_close() -> void:
	var h := _avatar()
	var s := h.skeleton()
	for id: String in HumanClips.library().get_animation_list():
		var f := HumanClips.facts(id)
		if not f.loop: continue
		var len_s := float(f.seconds)
		var pose := func(t: float) -> Array:
			_set_pose(h, id, t)
			var o: Array = []
			for b: String in ["pelvis", "head", "hand_l", "hand_r", "foot_l", "foot_r"]: o.append(s.get_bone_global_pose(s.find_bone(b)).origin)
			return o
		var a: Array = pose.call(0.0)
		var z: Array = pose.call(len_s - 0.0005)
		var a1: Array = pose.call(0.05)
		var z1: Array = pose.call(len_s - 0.05)
		for i in a.size():
			check(a[i].distance_to(z[i]) < 0.012, "%s: seam of %.1f cm" % [id, a[i].distance_to(z[i]) * 100.0])
			## speed just before and just after the seam
			var dv: Vector3 = (a1[i] - a[i]) / 0.05 - (z[i] - z1[i]) / 0.05
			check(dv.length() < (0.9 if f.has("speed") or f.has("turn") else 0.35), "%s: speed jumps by %.2f m/s at the seam" % [id, dv.length()])
	h.queue_free()


func test_nobody_is_symmetric_or_in_step() -> void:
	var a := _avatar(0, "passenger", 1)
	var b := _avatar(0, "passenger", 2)
	a.play("walk"); b.play("walk"); a.play("idle"); b.play("idle")
	check(absf(a.animation_player().current_animation_position - b.animation_player().current_animation_position) > 0.02 or a.clip != b.clip, "two people idle in step")
	var s := a.skeleton()
	var worst := 0.0
	for i in 20:
		_set_pose(a, "idle", i * 0.35)
		var l := s.get_bone_global_pose(s.find_bone("hand_l")).origin
		var r := s.get_bone_global_pose(s.find_bone("hand_r")).origin
		worst = maxf(worst, (l * Vector3(-1, 1, 1)).distance_to(r))
	check(worst > 0.03, "standing is a mirror image: %.3f m" % worst)
	a.queue_free(); b.queue_free()


func _vehicle(kind: String) -> Node3D:
	var v := (load("res://assets/vehicles/%s.glb" % {"auto": "auto_rickshaw", "bike": "bike", "car": "car"}[kind]) as PackedScene).instantiate() as Node3D
	v.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF      # the test moves it between frames
	add_child(v)
	return v


func _kinds() -> PackedStringArray:
	return ["auto", "bike", "car"] if ResourceLoader.exists("res://assets/vehicles/car.glb") else ["auto", "bike"]


func test_hands_hold_the_grips() -> void:
	for kind in _kinds():
		var v := _vehicle(kind)
		var h := _avatar(0, "driver")
		h.play("drive_" + kind)
		h.sit_at(v.find_child("SeatDriver", true, false) as Node3D)
		h.set_hand_targets(v.find_child("HandL", true, false) as Node3D, v.find_child("HandR", true, false) as Node3D)
		var pivot := v.find_child("SteerPivot", true, false) as Node3D
		var rest := pivot.transform
		var s := h.skeleton()
		h.ik().active = true
		var worst := 0.0
		for i in 40:
			pivot.transform = rest * Transform3D(Basis(Vector3.UP, deg_to_rad(28.0 * sin(maxf(i - 12, 0) * 0.25))), Vector3.ZERO)
			h.animation_player().advance(0.05)
			s.advance(0.05)
			await get_tree().process_frame      # modifiers run at the end of the frame
			if i < 10: continue
			for k in 2: worst = maxf(worst, float(h.ik().error[k]))
			for side in 2:
				var probe := _probe(h, side)
				worst = maxf(worst, probe.distance_to((v.find_child("HandL" if side == 0 else "HandR", true, false) as Node3D).global_position))
		print("      [m] %s: worst distance of a fist from its grip %.1f cm" % [kind, worst * 100.0])
		check(worst < 0.03, "%s: a hand is %.1f cm off its grip" % [kind, worst * 100.0])
		h.queue_free(); v.queue_free()


## Middle of the fist after all modifiers, in the world.
func _probe(h: HumanAvatar, side: int) -> Vector3:
	return h.ik().fist(side)


func test_getting_on_and_off() -> void:
	for kind in _kinds():
		var looks: Array = [1]
		for i in HumanBody.ids().size(): if HumanBody.facts(HumanBody.ids()[i]).get("side_saddle", false): looks.append(i); break
		for look: int in looks:
			var v := _vehicle(kind)
			v.position = Vector3(3, 0, 2); v.rotation.y = 0.7
			var seat := v.find_child("SeatPassenger", true, false) as Node3D
			var h := _avatar(look)
			h.global_transform = h.board_from(seat, kind)
			check(absf(h.global_position.y) < 0.03, "%s: stands %.2f m off the road" % [kind, h.global_position.y])
			check((v.global_transform.affine_inverse() * h.global_position).x < -0.35, "%s: boards from the wrong side" % kind)
			h.global_position += Vector3(0.08, 0, -0.06)      # nobody stops exactly on the mark
			var s := h.skeleton()
			var done := [false, false]
			h.boarded.connect(func() -> void: done[0] = true)
			h.alighted.connect(func() -> void: done[1] = true)
			var hips := func() -> Vector3: return (s.global_transform * s.get_bone_global_pose(s.find_bone("pelvis"))).origin
			var was: Vector3 = hips.call()
			var jump := 0.0
			var low := 9.0
			h.board(seat, kind)
			for i in 200:
				h.advance(1.0 / 60.0)
				var now: Vector3 = hips.call()
				jump = maxf(jump, now.distance_to(was)); was = now
				for side: String in ["_l", "_r"]: low = minf(low, (s.global_transform * s.get_bone_global_pose(s.find_bone("foot" + side))).origin.y)
				if done[0]: break
			check(done[0], "%s: never sat down" % kind)
			check(h.get_parent() == seat, "%s: does not ride along" % kind)
			var rest_on := seat.global_transform.affine_inverse() * was
			check(Vector2(rest_on.x, rest_on.z).length() < 0.07 and rest_on.y > 0.05 and rest_on.y < 0.16, "%s: hips end %s from the seat" % [kind, rest_on])
			check(low > 0.02, "%s: a foot goes under the road, ankle at %.2f m" % [kind, low])
			for i in 30: h.advance(1.0 / 60.0)
			was = hips.call()
			h.alight(self, kind)
			for i in 200:
				h.advance(1.0 / 60.0)
				var now: Vector3 = hips.call()
				jump = maxf(jump, now.distance_to(was)); was = now
				if done[1]: break
			check(done[1], "%s: never got off" % kind)
			check(h.get_parent() == self and h.global_transform.basis.y.y > 0.999, "%s: does not stand upright on the ground" % kind)
			check(absf(h.global_position.y) < 0.06, "%s: ends %.2f m off the road" % [kind, h.global_position.y])
			print("      [m] %s, %s: largest move of the hips in one frame %.1f cm, lowest ankle %.1f cm" % [kind, h.body_id, jump * 100.0, low * 100.0])
			check(jump < 0.06, "%s: jumps %.1f cm in a frame" % [kind, jump * 100.0])
			h.queue_free(); v.queue_free()
			await ticks(1)


func test_steps_really_move() -> void:
	for id: String in ["startle", "step_aside_l", "step_aside_r"]:
		var h := _avatar()
		h.rotation.y = 0.9
		var s := h.skeleton()
		h.play(id)
		var from := h.global_position
		var planted := 0.0
		var sole := {"_l": _sole(s, "_l"), "_r": _sole(s, "_r")}
		var before := {}
		for i in 130:
			h.advance(1.0 / 60.0)
			for side: String in sole:
				var p := _points(s, sole[side])
				for k in 3: p[k] = s.global_transform * p[k]
				if i > 20 and before.has(side):
					for k in 3: if p[k].y < 0.006 and before[side][k].y < 0.006 and h.clip == id: planted = maxf(planted, Vector2(p[k].x - before[side][k].x, p[k].z - before[side][k].z).length())
				before[side] = p
		var moved := h.global_transform.basis.transposed() * (h.global_position - from)
		var want := HumanClips.vec(HumanClips.facts(id).shift) * Vector3(-1, 0, -1) * h.size()
		check(moved.distance_to(want) < 0.02, "%s: moved %s, wanted %s" % [id, moved, want])
		check(planted < 0.012, "%s: a planted foot slips %.1f cm in a frame" % [id, planted * 100.0])
		equal(h.current_anim, "idle", id + " ends in standing")
		h.queue_free()


func test_gaze_turns_the_head() -> void:
	var h := _avatar()
	var t := Node3D.new(); add_child(t)
	t.global_position = Vector3(2.0, 1.5, -2.0)          # ahead and to the person's right
	var s := h.skeleton()
	h.animation_player().play("idle", 0.0)
	h.look_towards(t)
	h.ik().active = true
	for i in 60: h.animation_player().advance(0.03); s.advance(0.03); await get_tree().process_frame
	var seen := h.ik().facing()
	var want := (t.global_position - Vector3(0, 1.5, 0)).normalized()
	check(rad_to_deg(seen.angle_to(want)) < 12.0, "head looks to %s, the target is at %s" % [seen, want])
	h.look_towards(null)
	for i in 80: h.animation_player().advance(0.03); s.advance(0.03); await get_tree().process_frame
	check(absf(h.ik().facing().x) < 0.35, "head does not come back: %s" % h.ik().facing())
	h.queue_free(); t.queue_free()


func test_feet_find_the_kerb() -> void:
	var step := StaticBody3D.new(); step.collision_layer = 1
	var c := CollisionShape3D.new(); var b := BoxShape3D.new(); b.size = Vector3(1, 0.15, 2); c.shape = b
	step.add_child(c); add_child(step); step.position = Vector3(0.5, 0.075, 0)      # pavement on the right
	var road := StaticBody3D.new(); road.collision_layer = 1
	var c2 := CollisionShape3D.new(); var b2 := BoxShape3D.new(); b2.size = Vector3(4, 0.2, 4); c2.shape = b2
	road.add_child(c2); add_child(road); road.position.y = -0.1
	await ticks(3)
	var h := _avatar()
	h.global_position = Vector3(0, 0.15, 0)
	h._feel_ground()
	h.ik().active = true
	for i in 40: h.animation_player().advance(0.03); h.skeleton().advance(0.03); await get_tree().process_frame
	var l := h.ik().ankle(0).y
	var r := h.ik().ankle(1).y
	check(absf(r - l - 0.15) < 0.03, "right ankle is %.2f m above the left, the kerb is 0.15 m" % (r - l))
	h.queue_free(); step.queue_free(); road.queue_free()


func test_far_and_hidden_people_cost_little() -> void:
	var cam := Camera3D.new(); add_child(cam); cam.make_current()
	var h := _avatar()
	h.global_position = Vector3(0, 0, -60)
	h.set_process(true)
	h._seen = true
	await ticks(20)
	check(h._step > 0.10, "60 m away and still updated every %.3f s" % h._step)
	check(not h.ik().active, "60 m away and still doing hands and eyes")
	var t := h._clip_t
	h._seen = false
	h._held = 0.0
	await ticks(10)
	equal(h._clip_t, t, "a person nobody sees is still animated")
	h.queue_free(); cam.queue_free()


func test_ten_near_people_fit_the_budget() -> void:
	var list: Array[HumanAvatar] = []
	var target := Node3D.new(); add_child(target); target.position = Vector3(0, 1.4, -4)
	for i in 10:
		var h := _avatar(-1, "pedestrian", i * 7)
		h.position = Vector3(i - 5, 0, -6)
		if i < 3: h.look_towards(target)
		if i > 6: h.play("walk")
		h._near = true; h.ik().breath = 1.0; h.ik().active = true
		list.append(h)
	for h in list: for i in 5: h.advance(0.016)
	var best := 1e9
	for r in 6:
		var t := Time.get_ticks_usec()
		for i in 30:
			for h in list:
				h.advance(0.016)
				h.ik()._process_modification_with_delta(0.016)      # the engine calls it at the end of the frame
		best = minf(best, (Time.get_ticks_usec() - t) / 30.0)
	var plain := 1e9
	for r in 6:
		var t := Time.get_ticks_usec()
		for i in 30: for h in list: h.animation_player().advance(0.016)
		plain = minf(plain, (Time.get_ticks_usec() - t) / 30.0)
	print("      [m] 10 near people: %.0f us a frame, of which %.0f us is the engine's own animation" % [best, plain])
	check(best - plain < 500.0, "scripts of ten people take %.0f us" % (best - plain))
	for h in list: h.queue_free()
	target.queue_free()
