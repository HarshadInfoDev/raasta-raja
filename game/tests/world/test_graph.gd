extends TestCase
const PACK := "res://world/packs/sabarpur.tres"
static var _g: RoadGraph
func graph() -> RoadGraph:
	if _g == null: _g = RoadGraph.new(RoadLayout.new(load(PACK)))
	return _g

func test_every_lane_reaches_every_other() -> void:
	var g := graph()
	check(g.lanes.size() > 30, "suspiciously few lanes: %d" % g.lanes.size())
	for rev: bool in [false, true]:
		var nb: Dictionary = {}
		for s in g.lanes: nb[s] = []
		for s in g.lanes:
			for c in s.outs:
				if rev: nb[c.to_lane].append(s)
				else: nb[s].append(c.to_lane)
			for o: RoadGraph.Seg in [s.left_lane, s.right_lane]:
				if o != null: nb[s].append(o)
		var seen := {g.lanes[0]: true}
		var todo: Array = [g.lanes[0]]
		while not todo.is_empty():
			for o: RoadGraph.Seg in nb[todo.pop_back()]:
				if not seen.has(o): seen[o] = true; todo.append(o)
		equal(seen.size(), g.lanes.size(), "lanes reached, reversed=%s" % rev)

func test_lanes_are_left_of_the_centreline() -> void:
	var g := graph()
	for s in g.lanes:
		if s.edge.one_way: continue
		for i in range(0, s.pts.size(), 3):
			var p := s.pts[i]; var hit := g.layout.clearance(Vector2(p.x, p.z), 14.0)
			var e: RoadLayout.Edge = hit[1]
			if e != s.edge: continue
			var d := e.dir(hit[2]) * (1.0 if s.forward else -1.0)
			var side := (Vector2(p.x, p.z) - e.at(hit[2])).dot(RoadLayout.left(d))
			if side < e.median * 0.5 + 1.0: check(false, "lane %d on edge %d is not on the left (%.2f)" % [s.id, e.id, side]); break
			if side > e.half - e.shoulder: check(false, "lane %d runs on the shoulder" % s.id); break

## Checked against the plan, not against the lanes the route was made from.
func test_routes_stay_left_and_never_go_wrong_way() -> void:
	var g := graph()
	var rng := RandomNumberGenerator.new(); rng.seed = 42
	var longest := 0.0
	for n in 150:
		var a := g.lanes[rng.randi() % g.lanes.size()]; var b := g.lanes[rng.randi() % g.lanes.size()]
		var from := a.at(rng.randf() * a.length); var to := b.at(rng.randf() * b.length)
		var r := g.find_route(from, to)
		if r.size() < 2:
			check(from.distance_to(to) < 1.0, "no route %s -> %s" % [from, to]); continue
		## Within 12 m of a junction there is no room to change lane, so the end may be one lane beside the goal.
		var near_junction := b.project(to).x < 12.0 or a.length - a.project(from).x < 12.0
		check(r[0].distance_to(from) < (3.8 if near_junction else 1.0) and r[-1].distance_to(to) < (3.6 if near_junction else 1.0), "route ends are off by %.1f / %.1f" % [r[0].distance_to(from), r[-1].distance_to(to)])
		longest = maxf(longest, g.route_length(r))
		for i in range(1, r.size()):
			var step := r[i] - r[i - 1]
			if step.length() > 6.0: check(false, "gap of %.1f m in a route at %s" % [step.length(), r[i]]); return
			var m := (r[i] + r[i - 1]) * 0.5; var p := Vector2(m.x, m.z)
			var hit := g.layout.clearance(p, 12.0)
			if hit[1] == null: check(false, "route leaves the road at %s" % p); return
			var e: RoadLayout.Edge = hit[1]
			if hit[2] < e.cut_a + 0.5 or hit[2] > e.length - e.cut_b - 0.5: continue   # inside a junction
			var d := Vector2(step.x, step.z).normalized(); var along := d.dot(e.dir(hit[2]))
			if e.one_way:
				if along < 0.6: check(false, "wrong way on one-way road at %s" % p); return
				continue
			if absf(along) < 0.6: check(false, "route crosses the road sideways at %s" % p); return
			var ld := e.dir(hit[2]) * signf(along)
			if (p - e.at(hit[2])).dot(RoadLayout.left(ld)) < 0.8: check(false, "route drives on the right at %s" % p); return
	check(longest > 300.0 and longest < 2500.0, "longest route is %.0f m" % longest)

func test_goal_just_behind_goes_round_the_block() -> void:
	var g := graph()
	for s in g.lanes:
		if s.length > 60.0:
			var r := g.find_route(s.at(40.0), s.at(30.0))
			check(r.size() > 10 and g.route_length(r) > 100.0, "goal behind on lane %d gave %d points" % [s.id, r.size()])
			break

func test_heading_picks_the_matching_side() -> void:
	var g := graph(); var e: RoadLayout.Edge = g.layout.locate("cross", 60.0)[0]
	var mid := e.at(60.0); var d := e.dir(60.0)
	for k: float in [1.0, -1.0]:
		var h := Vector3(d.x, 0, d.y) * k
		var n := g.nearest_lane(Vector3(mid.x, 0, mid.y), h)
		check((n.direction as Vector3).dot(h) > 0.9, "nearest lane ignores heading")

func test_signals_never_give_green_to_two_arms() -> void:
	var g := graph(); var j: RoadLayout.JNode = g.layout.nodes["mc"]
	var greens := {}
	for t in 700:
		g.signal_time = t * 0.1; var n := 0
		for a in j.arms.size():
			if g.arm_light(j, a) != 2: n += 1; greens[a] = true
		if n > 1: check(false, "two arms open at %.1f s" % g.signal_time); break
	g.signal_time = 0.0
	equal(greens.size(), j.arms.size(), "every arm gets a turn")
