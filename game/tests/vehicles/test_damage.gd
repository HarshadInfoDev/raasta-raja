extends VehicleRig
## DamageLook on the real models of all three vehicles.

func _look(path: String) -> DamageLook:
	await spawn(path)
	var d := DamageLook.new()
	add_child(d)
	d.bind(car)
	return d

func _part(n: String) -> MeshInstance3D:
	return car.visual.model.find_child(n, true, false) as MeshInstance3D

func _draws(root: Node) -> int:
	var n: int = 0
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if m.mesh != null and m.is_visible_in_tree(): n += m.mesh.get_surface_count()
	for p: GPUParticles3D in root.find_children("*", "GPUParticles3D", true, false):
		if p.name == "EngineSmoke" and p.visible: n += 1
	return n

func _front(path: String) -> Vector3:
	return {AUTO: Vector3(0.1, 0.7, -1.4), BIKE: Vector3(0.0, 0.7, -0.5), CAR: Vector3(0.45, 0.6, -1.88)}[path]

func test_nothing_until_hit_and_exact_repair() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		var d: DamageLook = await _look(path)
		var body: MeshInstance3D = _part("Body")
		var mesh: Mesh = body.mesh
		var over: Array = []
		for i in mesh.get_surface_count(): over.append(body.get_surface_override_material(i))
		var draws: int = _draws(car.visual)
		equal(d.draw_calls(), 0, "%s: draws while undamaged" % kind_name(path))
		d.add(_front(path), 0.5)
		await ticks(2)
		check(body.mesh == mesh and d.level == 0.0, "%s: a touch must not show" % kind_name(path))
		var t: int = Time.get_ticks_usec()
		d.add(_front(path), 11.0)
		var t_add: int = Time.get_ticks_usec() - t
		await ticks(2)
		check(body.mesh != mesh, "%s: no dent" % kind_name(path))
		equal(body.mesh.get_surface_count(), mesh.get_surface_count(), "%s: surfaces" % kind_name(path))
		for i in mesh.get_surface_count(): check(body.get_surface_override_material(i) == over[i], "%s: lamp or paint material lost" % kind_name(path))
		for i in 11: d.add(_front(path) + Vector3(0.1 * (i % 3), 0.05 * (i % 4), 0.3 * i), 9.0)
		await ticks(2)
		say("%s: hit %.1f ms, level %.2f, extra draws %d" % [kind_name(path), t_add / 1000.0, d.level, _draws(car.visual) - draws])
		check(d.draw_calls() <= 2 and _draws(car.visual) - draws <= 2, "%s: too many draw calls" % kind_name(path))
		check(d.level > 0.9 and d.level <= 1.0, "%s: level %.2f" % [kind_name(path), d.level])
		d.repair()
		await ticks(2)
		check(body.mesh == mesh, "%s: repair must bring back the very same mesh" % kind_name(path))
		for i in mesh.get_surface_count(): check(body.get_surface_override_material(i) == over[i], "%s: material after repair" % kind_name(path))
		equal(_draws(car.visual), draws, "%s: draws after repair" % kind_name(path))
		equal(d.level, 0.0, "level after repair")
		d.free()

func test_dents_go_in_and_stay_small() -> void:
	for path: String in [AUTO, BIKE, CAR]:
		var d: DamageLook = await _look(path)
		var body: MeshInstance3D = _part("Body")
		var before: Mesh = body.mesh
		var side := Vector3(0.8 if path != BIKE else 0.25, 0.6, 0.2)
		for i in 6: d.add(side, 12.0)
		await ticks(2)
		var most: float = 0.0
		var outward: float = 0.0
		for s in before.get_surface_count():
			var a: PackedVector3Array = before.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var b: PackedVector3Array = body.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = body.mesh.surface_get_arrays(s)[Mesh.ARRAY_NORMAL]
			equal(a.size(), b.size(), "vertex count")
			for k in a.size():
				most = maxf(most, a[k].distance_to(b[k]))
				if a[k].x > 0.05: outward = maxf(outward, b[k].x - a[k].x)
				if not n[k].is_finite() or absf(n[k].length() - 1.0) > 0.02:
					check(false, "%s: broken normal" % kind_name(path))
					break
		say("%s: deepest %.3f m" % [kind_name(path), most])
		check(most > 0.03 and most <= DamageLook.DEEPEST + 0.002, "%s: dent %.3f m" % [kind_name(path), most])
		check(outward < 0.002, "%s: dent bulges out %.3f" % [kind_name(path), outward])
		d.free()

func test_smoke_and_glass_only_when_serious() -> void:
	var d: DamageLook = await _look(CAR)
	d.add(_front(CAR), 3.0)
	await ticks(2)
	check(d.level > 0.0 and d.level < 0.2, "bump level %.2f" % d.level)
	check(d._cracks.is_empty() and d._smoke == null, "a bump must not crack glass or smoke")
	d.add(_front(CAR) + Vector3(-0.3, 0.3, 0.7), 10.5)
	await ticks(2)
	check(not d._cracks.is_empty(), "windscreen should crack")
	check(d._smoke != null and d._smoke.emitting, "engine should smoke")
	d.repair()
	check(not d._smoke.emitting and not d._smoke.visible, "smoke after repair")
	d.free()

func test_ordinary_people_never_wear_uniform() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	equal(HumanBody.on_duty("police").size(), 2, "police bodies")
	equal(HumanBody.on_duty("medic").size(), 2, "medic bodies")
	for role: String in ["driver", "passenger", "pedestrian"]:
		for i in 400:
			check(not HumanBody.facts(HumanBody.ids()[HumanBody.pick(rng, role)]).has("duty"), "%s in uniform" % role)
	for i in 20: check(HumanBody.on_duty("police").has(HumanBody.ids()[HumanBody.pick(rng, "police")]), "police role")
	equal(HumanBody.ordinary(), HumanBody.ids().size() - 4, "ordinary people come first")
