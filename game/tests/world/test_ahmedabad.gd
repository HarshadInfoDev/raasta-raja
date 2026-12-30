extends TestCase
## The real city pack built from OpenStreetMap by tools/osm/import_city.py. Same checks as the demo district, plus a
## comparison with positions copied from the raw OSM data.
const PACK := "res://world/packs/ahmedabad_zone1.tres"
static var _w: CityWorld
static var _bytes := 0
func world() -> CityWorld:
	if _w == null or not is_instance_valid(_w):
		CrowdField.person_allowed = false
		var before := OS.get_static_memory_usage()
		_w = CityWorld.new(); get_tree().root.add_child(_w); _w.build(load(PACK), 7)
		_bytes = OS.get_static_memory_usage() - before
	return _w

func test_build_time_and_geometry() -> void:
	await get_tree().process_frame
	var w := world(); print("      build ms ", w.build_ms, " tris ", w.stats, " lots ", w.builder.lots.size(), " stops ", w.builder.stops.size(), " static MB ", _bytes / 1048576, " bounds ", w.layout.bounds)
	check(w.build_ms.total < 9000, "build took %d ms on this machine" % w.build_ms.total)
	check(w.builder.lots.size() > 400, "only %d lots" % w.builder.lots.size())
	check(w.layout.bounds.size.x > 600.0 and w.layout.bounds.size.y > 900.0, "zone is only %s" % w.layout.bounds.size)

## Junction centres measured straight from raw OSM nodes on 29 December 2026: distances in metres.
func test_distances_match_openstreetmap() -> void:
	var n := world().layout.nodes
	for r: Array in KNOWN:
		var d: float = n[r[0]].pos.distance_to(n[r[1]].pos)
		check(absf(d - r[2]) < 1.0, "%s to %s is %.1f m, OSM says %.1f" % [r[0], r[1], d, r[2]])
	var a: float = (n["a_140"].pos - n["a_nehru"].pos).angle_to(n["r_nehru"].pos - n["a_nehru"].pos)
	near(absf(rad_to_deg(a)), 88.9, 3.0, "angle between Ashram Road and Nehru Bridge")
	## The old city on the east bank, places read off the raw data of 29 December 2026 in the pack's own metres.
	for o: Array in OLD_CITY: check(n[o[0]].pos.distance_to(o[1]) < 4.0, "%s is at %s, OSM says %s" % [o[0], n[o[0]].pos, o[1]])
const OLD_CITY: Array = [["r_1340", Vector2(1343, 6)], ["r_1470", Vector2(1462, 8)], ["r_east", Vector2(1759, -122)], ["g_east", Vector2(1676, 235)], ["g_1335", Vector2(1332, 225)], ["b_1338", Vector2(1338, 345)], ["st_nw", Vector2(927, 163)]]
const KNOWN: Array = [["a_nehru", "r_circle", 589.3], ["a_nehru", "w_station", 188.7], ["a_nehru", "s_malvankar", 671.7], ["m_180", "q_180_a", 119.9], ["m_270", "s_malvankar", 778.5], ["w_station", "q_circle_a", 169.8], ["m_north", "s_malvankar", 981.5], ["m_north", "a_nehru", 605.9], ["s_library", "s_malvankar", 190.8]]

func test_every_lane_reaches_every_other() -> void:
	var g := world().graph
	check(g.lanes.size() > 80, "suspiciously few lanes: %d" % g.lanes.size())
	for rev: bool in [false, true]:
		var nb: Dictionary = {}
		for s in g.lanes: nb[s] = []
		for s in g.lanes:
			for c in s.outs:
				if rev: nb[c.to_lane].append(s)
				else: nb[s].append(c.to_lane)
			for o: RoadGraph.Seg in [s.left_lane, s.right_lane]:
				if o != null: nb[s].append(o)
		var seen := {g.lanes[0]: true}; var todo: Array = [g.lanes[0]]
		while not todo.is_empty():
			for o: RoadGraph.Seg in nb[todo.pop_back()]:
				if not seen.has(o): seen[o] = true; todo.append(o)
		equal(seen.size(), g.lanes.size(), "lanes reached, reversed=%s" % rev)

## A lane that ends without a way on would strand traffic: the engine drops no lanes at corners.
func test_no_lane_ends_in_nothing() -> void:
	for l in world().graph.lanes: check(not l.outs.is_empty(), "%s lane %d stops dead at %s" % [w_name(l.edge), l.index, l.end_node])

func test_sights_stand_where_they_should() -> void:
	var w := world(); var kinds := {}
	for m in w.pack.monuments: kinds[m.type] = true
	equal(kinds.keys(), ["library", "town_hall", "station", "water_tower", "gate", "kite_bridge", "kites", "jali_mosque", "garden", "fort", "yard", "three_gates", "bastion"], "sights in the pack")
	var near := 0
	for m in w.pack.monuments:
		if m.has("road") and m.has("side"):
			var loc := w.layout.locate(m.road, m.at); var p := (loc[0] as RoadLayout.Edge).off(loc[1], float(m.side) * ((loc[0] as RoadLayout.Edge).half + 12.0))
			for l in w.builder.lots: if l.center.distance_to(p) < 14.0 and l.h >= 7.0 and l.half.x >= 5.0: near += 1; break
	equal(near, 4, "each has its own ground")
	equal(w.builder.signs.size(), 3, "names on three of them")
	for s: Array in w.builder.signs: check((w.pack.place_texts[s[1]] as Dictionary).has("gu"), "a Gujarati name")
	equal(w.builder.homeless, PackedStringArray(), "every sight found its ground")
	## The old city: every sight on its own ground, and the gate over the middle of its street.
	for o: Array in [["jali_mosque", 10.5], ["fort", 19.0], ["bastion", 5.0]]:
		var m: Dictionary = w.pack.monuments.filter(func(q: Dictionary) -> bool: return q.type == o[0])[0]; var found := false
		for l in w.builder.lots: if l.center.distance_to(m.pos) < 8.0 and l.half.x >= o[1]: found = true
		check(found, "%s stands at %s" % [o[0], m.pos])
	var gate: Dictionary = w.pack.monuments.filter(func(q: Dictionary) -> bool: return q.type == "three_gates")[0]; var at := w.layout.locate(gate.road, gate.at)
	near((at[0] as RoadLayout.Edge).at(at[1]).x, 1492.0, 12.0, "Teen Darwaja, metres east of the origin (OSM 1492)")
	check(w.kites != null, "kites"); w.set_time(12.0); check(w.kites.visible, "by day"); w.set_time(22.0); check(not w.kites.visible, "not at night"); w.set_time(9.0)

func test_junctions_leave_room_for_roads() -> void:
	var worst := 0.0
	for e in world().layout.edges:
		worst = maxf(worst, maxf(e.cut_a, e.cut_b))
		check(e.length - e.cut_a - e.cut_b > 6.0, "%s %s-%s: %.0f m long, junctions take %.0f + %.0f" % [world().pack.roads[e.road].id, e.a, e.b, e.length, e.cut_a, e.cut_b])
	check(worst < 32.0, "a junction reaches %.0f m into a street" % worst); print("      longest reach of a junction ", worst)

func w_name(e: RoadLayout.Edge) -> String: return "%s %s-%s" % [world().pack.roads[e.road].id, e.a, e.b]

## Checked against the plan, not against the lanes the route was made from.
func test_routes_stay_left_and_never_go_wrong_way() -> void:
	var g := world().graph
	var rng := RandomNumberGenerator.new(); rng.seed = 42
	var longest := 0.0
	for n in 120:
		var a := g.lanes[rng.randi() % g.lanes.size()]; var b := g.lanes[rng.randi() % g.lanes.size()]
		var from := a.at(rng.randf() * a.length); var to := b.at(rng.randf() * b.length)
		var r := g.find_route(from, to)
		if r.size() < 2: check(from.distance_to(to) < 1.0, "no route %s -> %s" % [from, to]); continue
		var near_junction := b.project(to).x < 12.0 or a.length - a.project(from).x < 12.0
		check(r[0].distance_to(from) < (3.8 if near_junction else 1.0) and r[-1].distance_to(to) < (3.6 if near_junction else 1.0), "route ends are off by %.1f / %.1f" % [r[0].distance_to(from), r[-1].distance_to(to)])
		longest = maxf(longest, g.route_length(r))
		for i in range(1, r.size()):
			var step := r[i] - r[i - 1]
			if step.length() > 6.0: check(false, "gap of %.1f m in a route at %s" % [step.length(), r[i]]); break
			var m := (r[i] + r[i - 1]) * 0.5; var p := Vector2(m.x, m.z); var hit := g.layout.clearance(p, 12.0)
			if hit[1] == null: check(false, "route leaves the road at %s" % p); break
			var e: RoadLayout.Edge = hit[1]
			if hit[2] < e.cut_a + 0.5 or hit[2] > e.length - e.cut_b - 0.5: continue
			var along := Vector2(step.x, step.z).normalized().dot(e.dir(hit[2]))
			if absf(along) < 0.6: check(false, "route crosses the road sideways at %s" % p); break
			if (p - e.at(hit[2])).dot(RoadLayout.left(e.dir(hit[2]) * signf(along))) < 0.8: check(false, "route drives on the right at %s, road %s station %.1f of %.1f cuts %.1f %.1f heading %s" % [p, w_name(e), hit[2], e.length, e.cut_a, e.cut_b, step]); break
	print("      longest route ", longest); check(longest > 900.0 and longest < 6000.0, "longest route is %.0f m" % longest)

func test_no_building_on_a_road_and_none_overlap() -> void:
	var w := world(); var bad := 0; var pairs := 0
	for l in w.builder.lots:
		var y := Vector2(-l.x.y, l.x.x)
		for i in 7:
			for j in 7:
				var hit := w.layout.clearance(l.center + l.x * l.half.x * (i / 3.0 - 1.0) + y * l.half.y * (j / 3.0 - 1.0), 4.0)
				if hit[1] != null and hit[0] < 0.2: bad += 1
	for i in w.builder.lots.size():
		for j in range(i + 1, w.builder.lots.size()): if CityBuilder.overlap(w.builder.lots[i], w.builder.lots[j], -0.05): pairs += 1
	equal(bad, 0, "building sample points on a road"); equal(pairs, 0, "overlapping lots")

func test_stops_are_reachable_and_named() -> void:
	var w := world(); var rng := RandomNumberGenerator.new(); rng.seed = 3
	var from := w.spawn_transform().origin; var names := {}
	for n in 80:
		var s := w.random_stop(rng, from, 120.0, 700.0); var p: Vector3 = s.position
		var hit := w.layout.clearance(Vector2(p.x, p.z), 8.0); var e: RoadLayout.Edge = hit[1]
		check(e != null and hit[0] < -0.5 and hit[0] > -1.6, "stop is not beside the kerb: %s" % hit[0])
		var h := Vector2(-sin(s.heading), -cos(s.heading))
		check((Vector2(p.x, p.z) - e.at(hit[2])).dot(RoadLayout.left(h)) > 0.0, "stop is on the right")
		var r := w.graph.find_route(from, p); check(r.size() > 1, "stop cannot be reached from %s" % from)
		if r.size() > 1: check(r[-1].distance_to(p) < 3.5, "route ends %.1f m from the stop on %s" % [r[-1].distance_to(p), w_name(e)])
		for lang in ["en", "gu", "hi"]: check((w.pack.place_texts.get(s.name_key, {}) as Dictionary).has(lang), "no %s name for %s" % [lang, s.name_key])
		names[s.name_key] = true; from = p
	check(names.size() >= 10, "only %d different places" % names.size()); print("      places used ", names.keys())

func test_lanes_are_clear_and_solid() -> void:
	var w := world(); await ticks(2)
	var sp := w.get_world_3d().direct_space_state; var q := PhysicsShapeQueryParameters3D.new(); var b := BoxShape3D.new(); b.size = Vector3(1.6, 1.0, 3.0); q.shape = b; q.collision_mask = 2
	var miss := 0
	for s in w.graph.segs:
		var x := 0.0
		while x < s.length:
			q.transform = Transform3D(Basis.looking_at(s.dir(x), Vector3.UP), s.at(x) + Vector3(0, 0.8, 0))
			if not sp.intersect_shape(q, 1).is_empty(): check(false, "%s blocked at %s" % ["connector" if s.is_conn else "lane", s.at(x)]); break
			x += 3.0
		for i in 9:
			var p := s.at(s.length * (0.013 + i * 0.121)); var r := sp.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3(0, 1, 0), p - Vector3(0, 1, 0), 1))
			if r.is_empty() or absf(r.position.y - p.y) > 0.11: miss += 1; if miss < 4: print("      no road at ", p, " hit ", r.get("position"))
	equal(miss, 0, "holes or steps in the road")
	## Off the road too, in every corner of the district.
	var g := w.layout.bounds.grow(20.0)
	for c: Vector2 in [g.position, g.end, Vector2(g.end.x, g.position.y), Vector2(g.position.x, g.end.y), Vector2(1700, 60), Vector2(-300, 100)]:
		check(not sp.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(c.x, 3, c.y), Vector3(c.x, -3, c.y), 1)).is_empty(), "firm ground at %s" % c)

## The town is too large to people all of it: life goes where the player is, and nobody appears in plain sight.
func test_life_follows_the_player() -> void:
	var w := world(); var c := w.crowd; w.set_time(18.0); w.set_physics_process(false); c.set_process(false); c.set_limit(1.0); c.set_density(1.0)
	var me := Node3D.new(); add_child(me); w.set_player(me); var popped := 0; var counts: Array = []
	var way := w.graph.find_route(w.spawn_transform().origin, Vector3(1400, 0, 6)); var line := RoadGraph.Seg.new(); line.pts = PackedVector3Array(way); RoadGraph._line(line)
	var s := 0.0; var was: Dictionary = {}; var i := 0; check(line.length > 1500.0, "a drive across the river, %.0f m" % line.length)
	while s < line.length:
		me.position = line.at(s); s += 9.0 / 30.0; i += 1
		c.tick(1.0 / 30.0)
		if i % 15: continue
		for k in c.walkers:
			if was.has(k) and k.pos.distance_to(me.position) < CrowdField.FAR and (was[k] as Vector3).distance_to(k.pos) > 8.0: popped += 1
			was[k] = k.pos
		if i % 300: continue
		var near_ := 0
		for k in c.walkers: if k.out_now and k.pos.distance_to(me.position) < CrowdField.FAR: near_ += 1
		counts.append(near_); w.traffic.tick(1.0 / 60.0); var box: AABB = w.traffic._nodes[0].custom_aabb
		for a in w.traffic.agents: check(box.has_point(a.xf.origin), "%s is drawn wherever it is" % a.kind)
	var sum := 0; for n: int in counts: sum += n
	print("      people in sight every 90 m: ", counts); equal(popped, 0, "people who jumped where they can be seen")
	check(float(sum) / counts.size() > 7.0, "only %.1f people in sight on average" % (float(sum) / counts.size()))
	w.set_player(null); me.free()

static func _rect(a: TrafficField.Agent) -> CityBuilder.Lot:
	var l := CityBuilder.Lot.new(); l.center = Vector2(a.xf.origin.x, a.xf.origin.z); l.x = Vector2(a.xf.basis.x.x, a.xf.basis.x.z).normalized(); l.half = Vector2(a.width * 0.5 - 0.04, a.length * 0.5 - 0.04)
	return l

func test_traffic_runs_without_collisions_or_deadlock() -> void:
	var w := world(); w.traffic.enabled = false; w.set_time(19.0); w.set_physics_process(false); var t := w.traffic
	for at: String in ["a_ellis", "a_nehru", "a_north", "r_circle", "m_circle", "q_94_b", "r_nehru", "r_ellis", "e_nehru", "e_ellis", "ss_nw", "ss_sw", "l_stand", "sv_975", "g_1335", "g_teen", "r_1340", "r_east"]:
		var me := Node3D.new(); add_child(me); me.position = Vector3(w.layout.nodes[at].pos.x, 60, w.layout.nodes[at].pos.y); w.set_player(me); t._filled = false
		var hits := 0; var worst := 0.0; var seen := {}; var moved := {}; var first := ""; var where := ""
		for i in 3600:
			w.graph.advance_signals(1.0 / 60.0); t.tick(1.0 / 60.0)
			if i % 6: continue
			for a in t.agents:
				if a.stuck > worst: worst = a.stuck; where = str(a.xf.origin)
				seen[a] = true
				if a.v > 1.0: moved[a] = true
			for x in t.agents.size():
				for y in range(x + 1, t.agents.size()):
					var p := t.agents[x]; var q := t.agents[y]
					if p.xf.origin.distance_squared_to(q.xf.origin) < 60.0 and CityBuilder.overlap(_rect(p), _rect(q)):
						hits += 1
						if first == "": first = "%s/%s at %s t=%.1f conn %s/%s v %.1f/%.1f" % [p.kind, q.kind, p.xf.origin, i / 60.0, p.seg.is_conn, q.seg.is_conn, p.v, q.v]
		print("      traffic at ", at, ": hits ", hits, " longest standstill ", worst, " ", where, " vehicles ", seen.size(), " moved ", moved.size())
		equal(hits, 0, "overlapping vehicles near %s, first: %s" % [at, first]); check(worst < 25.0, "a vehicle stood %.0f s near %s without a red light, at %s" % [worst, at, where]); check(moved.size() >= seen.size() * 0.8, "only %d of %d moved near %s" % [moved.size(), seen.size(), at]); check(seen.size() >= 10, "only %d vehicles near %s" % [seen.size(), at])
		w.set_player(null); me.free()
	w.queue_free(); _w = null; await get_tree().process_frame
