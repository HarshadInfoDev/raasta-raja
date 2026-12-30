extends TestCase
## Builds the real district once and checks it.
const PACK := "res://world/packs/sabarpur.tres"
static var _w: CityWorld
func world() -> CityWorld:
	if _w == null or not is_instance_valid(_w):
		CrowdField.person_allowed = false
		_w = CityWorld.new(); get_tree().root.add_child(_w); _w.build(load(PACK), 7)
	return _w

func test_build_time_and_geometry() -> void:
	var w := world(); print("      build ms ", w.build_ms, " tris ", w.stats)
	check(w.build_ms.total < 6000, "build took %d ms on this machine" % w.build_ms.total)
	check(w.builder.lots.size() > 300, "only %d lots" % w.builder.lots.size())
	check(w.pack.sign_sheet != null, "sign sheet missing")

func test_layout_has_not_moved() -> void:
	## Read from the 0.8.0 APK on 30 December 2026: the district as people play it. (Until then the project itself had
	## slightly different houses, because the export had dropped the wall colours.) Change these only when a layout change
	## was asked for.
	var want := {"boxes": 1497, "boxes_hash": 2313974961, "posts_hash": 2611242424, "ground_hash": 3333051733, "lots_hash": 2571405650, "stops_hash": 2607674581, "lamps_hash": 1384312169, "hull_hash": 2279594212}
	for k: String in want: equal(world().layout_print[k], want[k], "layout " + k)

func test_no_building_overlaps_a_road_or_pavement() -> void:
	var w := world(); var bad := 0
	for l in w.builder.lots:
		var y := Vector2(-l.x.y, l.x.x)
		for i in 7:
			for j in 7:
				var p := l.center + l.x * l.half.x * (i / 3.0 - 1.0) + y * l.half.y * (j / 3.0 - 1.0); var hit := w.layout.clearance(p, 4.0)
				if hit[1] != null and hit[0] < 0.2: bad += 1
	equal(bad, 0, "building sample points on a road")

func test_buildings_do_not_overlap_each_other() -> void:
	var w := world(); var bad := 0
	for i in w.builder.lots.size():
		for j in range(i + 1, w.builder.lots.size()): if CityBuilder.overlap(w.builder.lots[i], w.builder.lots[j], -0.05): bad += 1
	equal(bad, 0, "overlapping lots")

func test_stops_are_reachable_and_at_the_left_kerb() -> void:
	var w := world(); var rng := RandomNumberGenerator.new(); rng.seed = 3
	var from := w.spawn_transform().origin
	for n in 60:
		var s := w.random_stop(rng, from, 60.0, 260.0); var p: Vector3 = s.position; var k: Vector3 = s.kerb
		var d := from.distance_to(p); check(d >= 60.0 and d <= 260.0, "stop %.0f m away" % d)
		var hit := w.layout.clearance(Vector2(p.x, p.z), 8.0); var e: RoadLayout.Edge = hit[1]
		check(e != null and hit[0] < -0.5 and hit[0] > -1.6, "stop is not beside the kerb: %s" % hit[0])
		var kh := w.layout.clearance(Vector2(k.x, k.z), 8.0); check(kh[0] > 0.1 and kh[0] < e.pavement, "kerb point not on the pavement: %.2f" % kh[0])
		var h := Vector2(-sin(s.heading), -cos(s.heading)); var c := e.at(hit[2])
		check((Vector2(p.x, p.z) - c).dot(RoadLayout.left(h)) > 0.0, "stop is on the right")
		check((Vector2(k.x, k.z) - Vector2(p.x, p.z)).dot(RoadLayout.left(h)) > 0.5, "kerb is not on the left of the stop")
		var r := w.graph.find_route(from, p); check(r.size() > 1, "stop cannot be reached from %s" % from)
		if r.size() > 1:
			check(r[-1].distance_to(p) < 3.5, "route ends %.1f m from the stop" % r[-1].distance_to(p))
			var last := (r[-1] - r[-2]).normalized(); check(Vector2(last.x, last.z).dot(h) > 0.7, "route arrives against the stop's heading")
		check(TranslationServer.translate(s.name_key) != s.name_key, "no text for " + s.name_key)
		for b: Array in w.builder.parked_boxes: check((b[0] as Transform3D).origin.distance_to(p) > 2.2, "something is parked on a stop")
		from = p

func test_lanes_are_clear_of_solid_things() -> void:
	var w := world(); await ticks(2)
	var sp := w.get_world_3d().direct_space_state; var q := PhysicsShapeQueryParameters3D.new(); var b := BoxShape3D.new(); b.size = Vector3(1.6, 1.0, 3.0); q.shape = b; q.collision_mask = 2
	for s in w.graph.segs:
		var x := 0.0
		while x < s.length:
			q.transform = Transform3D(Basis.looking_at(s.dir(x), Vector3.UP), s.at(x) + Vector3(0, 0.8, 0))
			if not sp.intersect_shape(q, 1).is_empty(): check(false, "%s blocked at %s" % ["connector" if s.is_conn else "lane", s.at(x)]); break
			x += 3.0

func test_ground_is_solid_everywhere_on_lanes() -> void:
	var w := world(); await ticks(2); var sp := w.get_world_3d().direct_space_state; var miss := 0
	for s in w.graph.segs:
		for i in 9:
			## Not exactly on the seams between strips, where a ray may slip between two triangles.
			var p := s.at(s.length * (0.013 + i * 0.121)); var r := sp.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1, 0), p - Vector3(0, 1, 0), 1))
			if r.is_empty() or absf(r.position.y) > 0.11:
				miss += 1
				if miss < 4: print("      no road at ", p, " conn ", s.is_conn, " i ", i, " hit ", r.get("position"))
	equal(miss, 0, "holes or steps in the road")

static func _rect(a: TrafficField.Agent, shrink: float) -> CityBuilder.Lot:
	var l := CityBuilder.Lot.new(); l.center = Vector2(a.xf.origin.x, a.xf.origin.z); l.x = Vector2(a.xf.basis.x.x, a.xf.basis.x.z).normalized(); l.half = Vector2(a.width * 0.5 - shrink, a.length * 0.5 - shrink)
	return l

func _run(w: CityWorld, seconds: float, each: Callable = Callable()) -> Dictionary:
	var t := w.traffic; var hits := 0; var worst := 0.0; var moved := {}; var seen := {}; var first := ""; var cost := 0
	for i in int(seconds * 60.0):
		w.graph.advance_signals(1.0 / 60.0)
		if each.is_valid(): each.call(i)
		var t0 := Time.get_ticks_usec(); t.tick(1.0 / 60.0); cost += Time.get_ticks_usec() - t0
		if i % 6: continue
		for a in t.agents:
			worst = maxf(worst, a.stuck); seen[a] = true
			if a.v > 1.0: moved[a] = true
		for x in t.agents.size():
			for y in range(x + 1, t.agents.size()):
				var p := t.agents[x]; var q := t.agents[y]
				if p.xf.origin.distance_squared_to(q.xf.origin) < 60.0 and CityBuilder.overlap(_rect(p, 0.04), _rect(q, 0.04)):
					hits += 1
					if first == "": first = "%s/%s at %s t=%.1f conn %s/%s lat %.2f/%.2f v %.1f/%.1f ghost %s/%s" % [p.kind, q.kind, p.xf.origin, i / 60.0, p.seg.is_conn, q.seg.is_conn, p.lat, q.lat, p.v, q.v, p.ghost != null, q.ghost != null]
	return {"hits": hits, "worst": worst, "seen": seen.size(), "moved": moved.size(), "first": first, "us": cost / (seconds * 60.0)}

func test_traffic_runs_without_collisions_or_deadlock() -> void:
	var w := world(); w.traffic.enabled = false; w.set_time(19.0); w.set_physics_process(false)
	for at: String in ["mc", "mp", "ec", "ms"]:
		var me := Node3D.new(); add_child(me); me.position = Vector3(w.layout.nodes[at].pos.x, 60, w.layout.nodes[at].pos.y); w.set_player(me)
		w.traffic._filled = false
		var r := _run(w, 60.0); print("      traffic at ", at, ": ", r)
		equal(r.hits, 0, "overlapping vehicles near %s, first: %s" % [at, r.first]); check(r.worst < 25.0, "a vehicle stood %.0f s near %s without a red light" % [r.worst, at]); check(r.seen >= 15, "only %d vehicles" % r.seen); check(r.moved >= r.seen * 0.8, "only %d of %d moved" % [r.moved, r.seen])
		w.set_player(null); me.free()

func test_traffic_passes_a_player_parked_at_the_kerb() -> void:
	var w := world(); w.traffic.enabled = false; w.set_physics_process(false); var rng := RandomNumberGenerator.new(); rng.seed = 9
	for n in 3:
		var s := w.random_stop(rng, Vector3(5, 0, 60), 20.0 + 40.0 * n, 80.0 + 50.0 * n); var me := Node3D.new(); add_child(me); me.position = s.position; w.set_player(me); w.traffic._filled = false
		var box := CityBuilder.Lot.new(); box.center = Vector2(s.position.x, s.position.z); var h := Vector2(-sin(s.heading), -cos(s.heading)); box.x = RoadLayout.right(h); box.half = Vector2(0.67, 1.3); var touched := [0]
		var r := _run(w, 45.0, func(_i: int) -> void:
			for a in w.traffic.agents: if a.v > 0.1 and CityBuilder.overlap(box, _rect(a, 0.0)): touched[0] += 1)
		equal(touched[0], 0, "vehicle frames touching a parked player at %s" % s.name_key); equal(r.hits, 0, "traffic hit itself: " + r.first); check(r.worst < 30.0, "stuck %.0f s behind a parked player at %s" % [r.worst, s.name_key])
		w.set_player(null); me.free()

## The player catches up with a vehicle from behind. It must drive on, not stop dead in front of him.
func test_traffic_drives_on_when_the_player_comes_up_behind() -> void:
	var w := world(); var t := w.traffic; w.set_physics_process(false); var worst := 0.0; var met := 0
	var me := Mover.new(); add_child(me); w.set_player(me)
	for lane: RoadGraph.Seg in w.graph.lanes:
		if lane.length < 80.0: continue
		me.position = lane.at(5.0) + Vector3(0, 0, 0); me.linear_velocity = Vector3.ZERO
		while not t.agents.is_empty(): t._remove(t.agents.size() - 1)
		t.set_limit(0.0); t._filled = true; var a := t._add("scooter", lane, 24.0, me.position)
		met += 1; var s := 6.0
		for i in 150:
			w.graph.advance_signals(1.0 / 60.0)
			s += 10.0 / 60.0; me.position = lane.at(s); me.linear_velocity = lane.dir(s) * 10.0
			var v := a.v; t.tick(1.0 / 60.0)
			if a.seg != lane or lane.stop_s - a.s < 22.0 or a.s - s < 2.0: break
			worst = maxf(worst, v - a.v)
	check(met >= 5, "only %d lanes tried" % met); check(worst < 0.4, "lost %.1f m/s in one step with the player behind" % worst)
	w.set_player(null); me.free(); t.set_limit(1.0); w.set_physics_process(true)
class Mover extends Node3D: var linear_velocity := Vector3.ZERO

func test_beside_matches_at_and_dir() -> void:
	for sg in world().graph.segs:
		for i in 7:
			var s := sg.length * (i / 6.0); var d := sg.dir(s)
			near(sg.beside(s, 1.5).distance_to(sg.at(s) + Vector3(-d.z, 0, d.x) * 1.5), 0.0, 0.01, "point beside the lane")

## Each redraw of sun and sky also redraws the reflection map, so a minute of play may cause only a few.
func test_sky_is_not_redrawn_every_second() -> void:
	var w := world(); w.set_rain(0.0); w.set_time(9.0); var n := w.sky_updates; var h := 9.0
	for i in 60: h += 24.0 / (48.0 * 60.0); w.set_rain(0.0); w.set_time(h)
	var made := w.sky_updates - n; check(made >= 8 and made <= 15, "%d sky updates in a minute" % made)
	near(w.sky.hour, h, CityWorld.HOUR_STEP, "the sky follows the clock")
	w.set_rain(0.97); w.set_rain(1.0); near(w.sky.rain, 1.0, 0.0001, "full rain is reached"); w.set_rain(0.02); w.set_rain(0.0); near(w.sky.rain, 0.0, 0.0001, "rain stops fully")
	w.set_time(23.99); n = w.sky_updates; w.set_time(0.0); equal(w.sky_updates, n, "midnight is a small step, not a jump")

func test_traffic_bodies_stand_only_near_the_player() -> void:
	var w := world(); w.traffic.enabled = false; w.set_physics_process(false); w.set_time(19.0)
	var me := Node3D.new(); add_child(me); me.position = w.spawn_transform().origin; w.set_player(me); w.traffic._filled = false
	var close := 0; var away := 0
	for i in 600:
		w.traffic.tick(1.0 / 60.0)
		for a in w.traffic.agents:
			var d := a.xf.origin.distance_to(me.position); var off := a.body.global_position.distance_to(a.xf.origin)
			if d < TrafficField.SOLID - 1.0: close += 1; check(off < 0.01, "body %.1f m from its vehicle, %.0f m from the player" % [off, d])
			elif d > TrafficField.SOLID + 1.0: away += 1; check(a.body.global_position.y < -100.0, "far body still in the street")
		if not _errors.is_empty(): break
	check(close > 0 and away > 0, "both cases seen"); w.set_player(null); me.free()

func test_headlight_lights_the_road_only_while_on() -> void:
	var w := world(); var t := Transform3D(Basis.IDENTITY, Vector3(3, 1, 5))
	w.set_headlight(t, true)
	for k: String in ["asphalt", "paint"]:
		var h: Vector4 = w._mats[k].get_shader_parameter("head_at"); check(h.w > 0.0 and is_equal_approx(h.x, 3.0), k + " is lit")
		equal(w._mats[k].get_shader_parameter("head_dir"), Vector2(0, -1), "ahead of the lamp")
	w.set_headlight(t, false)
	for k: String in ["asphalt", "paint"]: equal((w._mats[k].get_shader_parameter("head_at") as Vector4).w, 0.0, k + " is dark again")

func test_quality_and_weather_switches() -> void:
	var w := world()
	for q in 3:
		var t0 := Time.get_ticks_usec(); w.set_quality(q); w.set_volumetrics(q % 2 == 0); w.set_reflections(q % 2 == 0); var us := Time.get_ticks_usec() - t0
		check(us < 8000, "switching to level %d took %d us" % [q, us]); print("      switch to ", q, " us ", us)
		w.set_quality(q); equal(w.sky.env.glow_enabled, q > 0, "glow at level %d" % q)
	w.set_time(23.0); check(w.is_night, "23:00 is night"); w.set_reflections(true); check(w._mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS, "mirror runs at night when asked"); w.set_reflections(false); check(w._mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED, "mirror stops")
	w.set_volumetrics(true); check(w._beams.visible, "beams at night"); w.set_volumetrics(false); check(not w._beams.visible, "beams off")
	w.set_time(12.0); check(not w.is_night, "noon is day"); w.set_rain(1.0); check(w.sky.rain_node.visible, "rain falls"); w.set_rain(0.0); check(not w.sky.rain_node.visible, "rain stops")
	w.set_fine(false)
	for k: String in ["city", "moving", "asphalt", "paint"]: equal((w._mats[k] as ShaderMaterial).get_shader_parameter("fine"), false, "cheap surface " + k)
	w.set_fine(true); equal((w._mats.city as ShaderMaterial).get_shader_parameter("fine"), true, "fine surfaces back")
	w.set_quality(1); w.queue_free(); _w = null; await get_tree().process_frame
