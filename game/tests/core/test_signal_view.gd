extends TestCase
## Can the driver see the signal? For every vehicle, view, distance and screen: a lamp of the own direction must be in the
## picture, in front of the lens, and under no button, map or strip.
const VEHICLES := {"auto": "res://vehicles/auto_rickshaw.tscn", "bike": "res://vehicles/bike.tscn", "car": "res://vehicles/car.tscn", "erick": "res://vehicles/e_rickshaw.tscn"}
const SCREENS := {"phone 20:9": [Vector2i(1600, 720), 1.0], "phone 16:9": [Vector2i(1600, 900), 1.0], "tablet 16:10": [Vector2i(1600, 1000), 0.8], "tablet 4:3": [Vector2i(1600, 1200), 0.8]}
const METRES: Array[float] = [1.5, 6.0, 15.0, 40.0]

func _covers(size: Vector2i, zoom: float) -> Array[Rect2]:
	var v := SubViewport.new(); v.size = size; add_child(v); UiKit.zoom_override = zoom
	var hud := (load("res://ui/hud.tscn") as PackedScene).instantiate() as Hud; hud.settings = UiSettings.new(); hud.settings.path = "user://test_view.cfg"; v.add_child(hud)
	hud.controls.set_active(true); hud.layout()
	var out: Array[Rect2] = []
	for c: Control in [hud.turn_card, hud.signal_chip, hud.minimap, hud.meter, hud.pause_button, hud.camera_button, hud.phone_button]: out.append(Rect2(c.position * zoom, c.size * zoom))
	for z: String in hud.controls.zones(): var r: Rect2 = hud.controls.zones()[z]; out.append(Rect2(r.position * zoom, r.size * zoom))
	out[0].size = TurnCard.WIDE * zoom
	v.queue_free(); UiKit.zoom_override = 0.0; UiKit.zoom = 1.0
	return out

func test_signal_is_never_hidden() -> void:
	var main: Node = (load("res://core/main.tscn") as PackedScene).instantiate(); main.session_seed = 5; add_child(main); await get_tree().process_frame; await main.start("auto")
	main.set_process(false); main.set_physics_process(false); main.world.traffic.enabled = false
	var world: CityWorld = main.world; var heads: Array = world.builder.signal_heads
	var covers := {}
	for s: String in SCREENS: covers[s] = _covers(SCREENS[s][0], SCREENS[s][1])
	var lanes: Array[RoadGraph.Seg] = []
	for l: RoadGraph.Seg in world.graph.lanes: if l.index == 0 and l.length > 60.0 and world.layout.nodes[l.end_node].signalled: lanes.append(l)
	check(lanes.size() >= 8, "%d lanes with a signal" % lanes.size())
	var cam: ChaseCamera = main.camera; var seen := 0; var all := 0; var bad := {}; var second := 0
	for h: Array in heads: if h[3]: second += 1
	print("      %d lanes, %d signal heads, %d of them across the junction" % [lanes.size(), heads.size(), second])
	for kind: String in VEHICLES:
		var car: RideVehicle = main.vehicle if kind == "auto" else (load(VEHICLES[kind]) as PackedScene).instantiate()
		if kind != "auto": main.add_child(car); car.input = DriverInput.new()
		car.freeze = true; cam.target = car
		for n in range(0, lanes.size(), maxi(1, lanes.size() / 8)):
			var l := lanes[n]
			var lamps: Array[Vector3] = []; var z := Vector3.ZERO
			for h: Array in heads:
				if h[3] and OS.get_environment("NEAR_ONLY") != "": continue      # as it was before the second heads: this test must then fail
				if h[1] != l.end_node or h[2] != l.arm: continue
				z = (h[0] as Transform3D).basis.z
				for k in ([2] if h[3] else [2, 5]): lamps.append((h[0] as Transform3D) * (PropKit.SIGNAL_LAMPS[k] as Vector3))
			for m: float in METRES:
				var s: float = maxf(l.stop_s - car.spec.hull_front_m - m, 1.0)
				car.global_transform = Transform3D(Basis.looking_at(l.dir(s), Vector3.UP), l.at(s)); car.reset_physics_interpolation()
				for mode: int in [ChaseCamera.CHASE, ChaseCamera.WIDE, ChaseCamera.FIRST_PERSON, ChaseCamera.COCKPIT, ChaseCamera.BONNET, ChaseCamera.FREE]:
					cam.mode = mode; cam.snap(); cam._process(0.0)
					for sc: String in SCREENS:
						var size: Vector2i = SCREENS[sc][0]; var free := false
						for p in lamps:
							var q := cam.global_transform.affine_inverse() * p
							if q.z > -1.0: continue
							var f := 1.0 / tan(deg_to_rad(cam.fov) * 0.5)
							var at := Vector2(size) * 0.5 + Vector2(q.x, -q.y) / -q.z * f * size.y * 0.5
							if not Rect2(Vector2.ZERO, size).grow(-4.0).has_point(at): continue
							var under := false
							for r: Rect2 in covers[sc]: under = under or r.has_point(at)
							if not under: free = true; break
						all += 1; seen += 1 if free else 0
						if not free: var key := "%s %s %s at %.0f m" % [kind, ChaseCamera.NAMES[mode], sc, m]; bad[key] = int(bad.get(key, 0)) + 1
	print("      signal in free view in %d of %d situations" % [seen, all])
	for k: String in bad.keys().slice(0, 25): print("      hidden: ", k, " x", bad[k])
	check(float(seen) / all > 0.97, "hidden in %d of %d" % [all - seen, all])
	main.queue_free(); await ticks(2)

## The small signal on the glass says the same as the lamp outside, and counts down to the change.
func test_chip_tells_the_truth() -> void:
	var main: Node = (load("res://core/main.tscn") as PackedScene).instantiate(); main.session_seed = 5; add_child(main); await get_tree().process_frame; await main.start("auto")
	var g: RoadGraph = main.world.graph; var l: RoadGraph.Seg
	for q: RoadGraph.Seg in g.lanes: if q.index == 0 and q.length > 90.0 and main.world.layout.nodes[q.end_node].signalled: l = q; break
	var s := l.stop_s - 30.0; main.vehicle.teleport(Transform3D(Basis.looking_at(l.dir(s), Vector3.UP), l.at(s) + Vector3.UP * 0.1)); main.rides.go_online(); main.hud.close_phone()
	main.vehicle.input = DriverInput.new(); main.vehicle.input.brake = 0.0; await ticks(60)
	check(main.hud.signal_chip.visible, "shown 30 m before the line"); var j: RoadLayout.JNode = main.world.layout.nodes[l.end_node]
	var changes := 0
	for i in 3:
		var now := g.arm_light(j, l.arm); var left := g.light_left(j, l.arm)
		equal(main.traffic_rules.ahead().light, now, "same light"); g.advance_signals(left - 0.05); equal(g.arm_light(j, l.arm), now, "still"); g.advance_signals(0.1); check(g.arm_light(j, l.arm) != now, "changed when it said"); changes += 1
		await ticks(20); equal(main.hud.signal_chip.light, g.arm_light(j, l.arm), "chip follows")
	main.queue_free(); await ticks(2)
