extends TestCase
## People: animation coverage, planted feet, seating, hands, budgets, repeatability.

const STEP := 1.0 / 60.0


func _person(look: int, rng_seed: int = 5, role: String = "passenger") -> Person:
	var p := Person.new()
	add_child(p)
	p.setup(rng_seed, role, look)
	return p


## Poses the skeleton at a time of a clip without any blending.
func _pose(p: Person, anim: String, t: float) -> void:
	var a := p.animation_player()
	a.play(anim, 0.0)
	a.seek(t, true)
	a.advance(0.0)
	p.skeleton().force_update_all_bone_transforms()


## Skinned positions, in the person's space, of the mesh vertices listed in `ids` (all when empty).
func _skin(p: Person, mesh_name: String, ids: PackedInt32Array = []) -> PackedVector3Array:
	var mi := p.find_child(mesh_name, true, false) as MeshInstance3D
	var arr := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var b: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var sk := p.skeleton()
	var m: Array[Transform3D] = []
	var to_person := p.global_transform.affine_inverse() * sk.global_transform
	for i in mi.skin.get_bind_count():
		var bone := mi.skin.get_bind_bone(i)
		if bone < 0: bone = sk.find_bone(mi.skin.get_bind_name(i))
		m.append(to_person * sk.get_bone_global_pose(bone) * mi.skin.get_bind_pose(i))
	var out: PackedVector3Array = []
	var list := ids
	if list.is_empty(): list = PackedInt32Array(range(v.size()))
	for i in list:
		var q := Vector3.ZERO
		for k in 4: q += m[b[i * 4 + k]] * v[i] * w[i * 4 + k]
		out.append(q)
	return out


## Vertices near the ground in the rest pose, split by side: [left, right].
func _soles(p: Person) -> Array[PackedInt32Array]:
	var v: PackedVector3Array = (p.find_child("Full", true, false) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = (p.find_child("Full", true, false) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var l: PackedInt32Array = []
	var r: PackedInt32Array = []
	for i in v.size():
		if v[i].y < 0.012 and roundi(c[i].r * 255.0 / 32.0) == 4:
			if v[i].x < 0.0: l.append(i)
			else: r.append(i)
	return [l, r]


func test_every_look_has_every_animation() -> void:
	for i in Person.LOOKS.size():
		var p := _person(i)
		for a in Person.ANIMS:
			var pl := p.animation_player()
			check(pl.has_animation(a), "%s lacks %s" % [Person.LOOKS[i], a])
			if not pl.has_animation(a): continue
			check(pl.get_animation(a).length > 0.5, "%s %s is empty" % [Person.LOOKS[i], a])
			check(pl.get_animation(a).loop_mode == Animation.LOOP_LINEAR, "%s %s does not loop" % [Person.LOOKS[i], a])
			check(pl.get_animation(a).get_track_count() >= 25, "%s %s has too few tracks" % [Person.LOOKS[i], a])
			p.play(a)
			equal(p.current_anim, a, "current animation")
		p.free()


func test_feet_on_ground_in_idle() -> void:
	for i in Person.LOOKS.size():
		var p := _person(i)
		var soles := _soles(p)
		check(soles[0].size() > 5 and soles[1].size() > 5, "%s has no soles" % Person.LOOKS[i])
		for k in 12:
			_pose(p, "idle", k * 0.5)
			for s in 2:
				var low := 9.0
				var high := -9.0
				for q in _skin(p, "Full", soles[s]):
					low = minf(low, q.y)
					high = maxf(high, q.y)
				check(absf(low) < 0.02 and high < 0.03, "%s idle t=%.1f foot %d spans %.3f..%.3f m" % [Person.LOOKS[i], k * 0.5, s, low, high])
		p.free()


func test_walk_feet_do_not_slide() -> void:
	near(Person.walk_speed(), 1.2, 0.3, "walk speed is a normal walking pace")
	for i in Person.LOOKS.size():
		var p := _person(i, 40 + i)
		var pl := p.animation_player()
		p.play("walk")
		var rate := pl.get_playing_speed()      # what play() chose for this height
		var length := pl.get_animation("walk").length
		var soles := _soles(p)
		var worst := 0.0
		var lowest := 9.0
		var touched := [0, 0]
		var n := int(length / rate / STEP * 2.0)
		for s in 2:
			var start: Dictionary = {}
			for k in n:
				var t := k * STEP
				_pose(p, "walk", fmod(t * rate, length))
				var pts := _skin(p, "Full", soles[s])
				var any := false
				for j in pts.size():
					var world := pts[j] + Vector3(0, 0, -Person.walk_speed() * t)
					lowest = minf(lowest, pts[j].y)
					if pts[j].y < 0.006:
						any = true
						if not start.has(j): start[j] = world
						worst = maxf(worst, Vector2(world.x - start[j].x, world.z - start[j].z).length())
					else: start.erase(j)
				if any: touched[s] += 1
		print("      %s: worst stance drift %.1f mm, lowest sole point %.1f mm, stance %.0f %%" % [Person.LOOKS[i], worst * 1000, lowest * 1000, 100.0 * touched[0] / n])
		check(worst < 0.03, "%s foot drifts %.3f m in stance" % [Person.LOOKS[i], worst])
		check(lowest > -0.02, "%s foot sinks %.3f m" % [Person.LOOKS[i], lowest])
		for s in 2: check(touched[s] > n * 0.45, "%s foot %d hardly touches the ground" % [Person.LOOKS[i], s])
		p.free()


func test_setup_is_repeatable() -> void:
	var seen := {}
	for s in 40:
		var a := Person.new()
		var b := Person.new()
		add_child(a)
		add_child(b)
		a.setup(s, "pedestrian")
		b.setup(s, "pedestrian")
		equal(a.look_id, b.look_id, "look for seed %d" % s)
		equal(a.outfit_index, b.outfit_index, "outfit for seed %d" % s)
		equal(a.height_scale, b.height_scale, "height for seed %d" % s)
		var fa := a.find_child("Full", true, false) as MeshInstance3D
		var fb := b.find_child("Full", true, false) as MeshInstance3D
		for c: String in ["skin_color", "hair_color", "top_color", "bottom_color", "accent_color"]:
			equal(fa.get_instance_shader_parameter(c), fb.get_instance_shader_parameter(c), "%s for seed %d" % [c, s])
		check(a.height() >= 1.549 and a.height() <= 1.801, "height %.3f outside 1.55..1.80" % a.height())
		check(a.look_id != Person.DRIVER_LOOK, "pedestrian wears the driver uniform")
		seen["%d/%d/%s" % [a.look_id, a.outfit_index, fa.get_instance_shader_parameter("skin_color")]] = true
		a.free()
		b.free()
	check(seen.size() > 25, "only %d different people in 40 seeds" % seen.size())
	var d := Person.new()
	add_child(d)
	d.setup(3, "driver")
	equal(d.look_id, Person.DRIVER_LOOK, "driver look")
	d.free()


func test_budgets() -> void:
	for i in Person.LOOKS.size():
		var p := _person(i)
		var helmet := 0
		for m: MeshInstance3D in p.find_children("*", "MeshInstance3D", true, false):
			check(m.mesh.get_surface_count() <= 4, "too many materials")
			if m.mesh.get_faces().size() / 3 > 0 and m.name == "Helmet": helmet = m.mesh.get_faces().size() / 3
		var full := (p.find_child("Full", true, false) as MeshInstance3D).mesh.get_faces().size() / 3
		var lod := (p.find_child("Lod", true, false) as MeshInstance3D).mesh.get_faces().size() / 3
		print("      %s: %d triangles, light %d, helmet %d" % [Person.LOOKS[i], full, lod, helmet])
		check(full > 1500 and full <= 5000, "%s has %d triangles" % [Person.LOOKS[i], full])
		check(lod > 400 and lod <= 1300, "%s light mesh has %d triangles" % [Person.LOOKS[i], lod])
		check(helmet > 100, "helmet missing")
		var bones := p.skeleton().get_bone_count()
		check(bones >= 22 and bones <= 30, "%d bones" % bones)
		p.free()


func test_sitting_rests_on_the_seat() -> void:
	var seat := Node3D.new()
	add_child(seat)
	seat.position = Vector3(3, 0.8, -2)
	seat.rotation.y = 0.7
	# Zones: 0 skin, 3 lower garment. Loose cloth (long tops, dupatta, sari) may fold into the pad further than the body.
	for i in Person.LOOKS.size():
		var sari := Person.LOOKS[i] == "sari"
		for a in Person.SEATED:
			if sari and a == "drive_bike": continue      # only role driver rides in front, and never wears a sari
			var p := _person(i, 20 + i)
			p.play(a)
			p.sit_at(seat)
			_pose(p, a, 0.5)
			equal(p.get_parent(), seat, "parent after sit_at")
			var col: PackedColorArray = (p.find_child("Full", true, false) as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
			var body := 9.0
			var cloth := 9.0
			var inv := seat.global_transform.affine_inverse() * p.global_transform
			var pts := _skin(p, "Full")
			for k in pts.size():
				var s := inv * pts[k]
				if Vector2(s.x, s.z).length() >= 0.10: continue
				cloth = minf(cloth, s.y)
				if not sari and roundi(col[k].r * 255.0 / 32.0) == 3: body = minf(body, s.y)
			var name_ := "%s %s" % [Person.LOOKS[i], a]
			# under a long tunic the hidden trouser top is not modelled, then the tunic is all there is to check
			if body < 9.0: check(body > -0.055 and body < 0.03, "%s: body is %.3f m from the seat" % [name_, body])
			check(cloth > -0.12 and cloth < 0.03, "%s: cloth reaches %.3f m under the seat top" % [name_, cloth])
			p.free()
	# order must not matter
	var one := _person(0, 9)
	one.sit_at(seat)
	one.play("sit_auto")
	var two := _person(0, 9)
	two.play("sit_auto")
	two.sit_at(seat)
	near(one.global_position.distance_to(two.global_position), 0.0, 0.0001, "sit_at and play order")
	var spot := Transform3D(Basis.IDENTITY, Vector3(1, 0, 1))
	one.leave_seat(self, spot)
	near(one.global_position.distance_to(spot.origin), 0.0, 0.0001, "leaving the seat")
	seat.free()
	one.free()


func test_hands_reach_their_targets() -> void:
	for a: String in ["drive_bike", "drive_auto", "drive_car"]:
		var p := _person(5, 77, "driver")
		p.play(a)
		var s := p.seat_point(a)
		var off: Vector3 = {"drive_bike": Vector3(0.302, 0.174, -0.437), "drive_auto": Vector3(0.334, 0.306, -0.434), "drive_car": Vector3(0.177, 0.495, -0.334)}[a]
		var t: Array[Node3D] = []
		for g: float in [-1.0, 1.0]:
			var n := Node3D.new()
			p.add_child(n)
			n.position = s + Vector3(off.x * g, off.y, off.z)
			t.append(n)
		p.set_hand_targets(t[0], t[1])
		for k in 30: await get_tree().process_frame
		var ik := p.find_child("ArmIk", true, false) as PersonIk
		for k in 2:
			# steer a little and look again
			for i in 2: t[i].position += Vector3(0, 0, 0.05 if i == k else -0.05) * float(k)
			for f in 4: await get_tree().process_frame
			await p.skeleton().skeleton_updated
			for i in 2:
				check(ik.arms[i].weight > 0.99, "%s hand %d never took hold" % [a, i])
				check(ik.arms[i].error < 0.01, "%s hand %d is %.3f m short" % [a, i, ik.arms[i].error])
		p.set_hand_targets(null, null)
		for k in 30: await get_tree().process_frame
		near(ik.arms[0].weight, 0.0, 0.001, "hand released")
		p.free()


## The tallest version of every look, seated in the real auto: each head point must be under the hood above it.
func test_heads_clear_the_auto_roof() -> void:
	_heads_under("res://assets/vehicles/auto_rickshaw.glb", "drive_auto", "sit_auto")


func test_heads_clear_the_car_roof() -> void:
	_heads_under("res://assets/vehicles/car.glb", "drive_car", "sit_car")


func _heads_under(model: String, drive: String, sit: String) -> void:
	var auto := (load(model) as PackedScene).instantiate() as Node3D
	add_child(auto)
	var body := auto.find_child("Body", true, false) as MeshInstance3D
	var hood := body.mesh.generate_triangle_mesh()
	var to_hood := body.global_transform.affine_inverse()
	for i in Person.LOOKS.size():
		for a: String in [drive, sit]:
			var p := _person(i)
			p.height_scale = 1.045
			(p.skeleton().get_parent() as Node3D).scale = Vector3.ONE * 1.045
			p.play(a)
			p.sit_at(auto.find_child("SeatDriver" if a == drive else "SeatPassenger", true, false) as Node3D)
			var room := 9.0
			for t: float in [0.0, 1.0, 2.0, 3.0]:
				_pose(p, a, t)
				var neck := (p.global_transform.affine_inverse() * p.skeleton().global_transform * p.skeleton().get_bone_global_pose(p.skeleton().find_bone("Head"))).origin
				for q in _skin(p, "Full"):
					if q.y < neck.y + 0.10 or Vector2(q.x - neck.x, q.z - neck.z).length() > 0.13: continue
					var v := to_hood * p.global_transform * q
					var hit := hood.intersect_ray(Vector3(v.x, v.y - 0.16, v.z), Vector3.UP)
					if not hit.is_empty(): room = minf(room, (hit.position as Vector3).y - v.y)
			print("      %s %s: %.0f mm under the hood" % [Person.LOOKS[i], a, room * 1000])
			check(room > 0.015 and room < 1.0, "%s %s: %.3f m between head and hood" % [Person.LOOKS[i], a, room])
			p.free()
	auto.free()


## In the real car, with the wheel turned from lock to lock: both fists stay on the rim and the elbows stay inside.
func test_hands_hold_the_steering_wheel() -> void:
	var car := (load("res://vehicles/car.tscn") as PackedScene).instantiate() as RideVehicle
	add_child(car)
	car.freeze = true
	var p := _person(5, 3, "driver")
	p.play("drive_car")
	p.sit_at(car.mount_point("SeatDriver"))
	var t: Array[Node3D] = [car.mount_point("HandL"), car.mount_point("HandR")]
	p.set_hand_targets(t[0], t[1])
	for k in 30: await get_tree().process_frame
	var ik := p.find_child("ArmIk", true, false) as PersonIk
	var sk := p.skeleton()
	var worst := 0.0
	for lock: float in [0.0, 0.5, 1.0, 0.0, -0.5, -1.0]:
		car.steer_angle = deg_to_rad(car.spec.max_steer_deg) * lock
		car.visual.update_visual(0.0)
		car.reset_physics_interpolation()
		for f in 3: await get_tree().process_frame
		await sk.skeleton_updated
		for i in 2:
			worst = maxf(worst, ik.arms[i].error)
			var hand := sk.global_transform * sk.get_bone_global_pose(ik.arms[i].bones[2])
			var fist := hand * ((ik.arms[i].hand_dir * PersonIk.PALM_REACH + ik.arms[i].palm * PersonIk.PALM_DEPTH) * ik.hand_scale)
			check(fist.distance_to(t[i].global_position) < 0.02, "lock %.1f: fist %d is %.3f m off the rim" % [lock, i, fist.distance_to(t[i].global_position)])
			var elbow := car.global_transform.affine_inverse() * (sk.global_transform * sk.get_bone_global_pose(ik.arms[i].bones[1]).origin)
			check(elbow.x > -0.1 and elbow.x < 0.76, "lock %.1f: elbow %d at x %.2f is outside the driver's space" % [lock, i, elbow.x])
	check(worst < 0.01, "a hand is %.3f m short" % worst)
	await get_tree().process_frame     # not from inside the skeleton's own signal
	car.free()
