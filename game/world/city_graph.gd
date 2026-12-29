class_name CityGraph
extends RoadGraph
## Lanes around the player in full detail, streets of the whole city for routing. A new one is made in the background
## whenever the player has moved on; it is never changed afterwards, so nobody can catch it half built.

var net: RoadNet
var centre: Vector2
var radius: float

func _init(p: CityPack, n: RoadNet, c: Vector2, r: float) -> void:
	net = n; centre = c; radius = r
	super(RoadLayout.new(p, n, n.edges_near(c, r)))

## A lane by its place in the city, to move traffic from one graph to the next.
func twin(s: Seg) -> Seg:
	if s == null: return null
	if not s.is_conn:
		var set_: Array = _by_edge.get([s.edge.id, s.forward], [])
		return set_[s.index] if s.index < set_.size() else null
	var from := twin(s.from_lane); var to := twin(s.to_lane)
	if from == null or to == null: return null
	for c in from.outs: if c.to_lane == to: return c
	return null

func nearest_lane(p: Vector3, heading: Vector3 = Vector3.ZERO) -> Dictionary:
	if Vector2(p.x, p.z).distance_to(centre) < radius * 0.8:
		var o := super(p, heading)
		if not o.is_empty(): return o
	var q := net.nearest(Vector2(p.x, p.z), Vector2(heading.x, heading.z))
	if q.is_empty(): return {}
	var l := _lane(q.dir, 0, 0.0, INF, 6.0); var at := 0.0; var i := 0
	while i < l.size() - 2 and at + l[i].distance_to(l[i + 1]) < q.s: at += l[i].distance_to(l[i + 1]); i += 1
	var d := (l[i + 1] - l[i]).normalized()
	return {"point": l[i] + d * clampf(q.s - at, 0.0, l[i].distance_to(l[i + 1])), "direction": d, "limit_mps": net.pack.road_classes[net.class_names[net.edge_class[q.dir >> 1]]].limit_kmh / 3.6, "distance": q.d}

func find_route(from: Vector3, to: Vector3, heading: Vector3 = Vector3.ZERO) -> PackedVector3Array:
	var a := _place(from, heading); var b := _place(to, Vector3.ZERO)
	if a.is_empty() or b.is_empty(): return []
	var dirs: PackedInt64Array = [a.dir]
	if a.dir != b.dir or b.s < a.s: dirs = net.path(a.dir, b.dir)
	if dirs.is_empty(): return []
	var out: PackedVector3Array = []; var n := dirs.size(); var lane: int = a.get("lane", 0)
	for i in n:
		var d := dirs[i]; var e := d >> 1; var lanes := net.edge_lanes[e]
		## Lane for the next turning: kerb lane for left, inner lane for right. The goal is always at the kerb.
		var goal_lane := mini(lane, lanes - 1)
		if i == n - 1: goal_lane = 0
		elif lanes > 1 and net.arm_count(net.end_of(d)) > 2:
			var t := _turn(d, dirs[i + 1])
			if t < -0.7: goal_lane = 0
			elif t > 0.7: goal_lane = lanes - 1
		var l := _cut(d); var s0 := maxf(l.x, a.s) if i == 0 else l.x; var s1 := minf(l.y, b.s) if i == n - 1 else l.y
		s1 = maxf(s1, s0 + 0.1)
		if s1 - s0 < 12.0: lane = goal_lane      # no room to change lane: use the needed one from the start
		var p := _lane(d, mini(lane, lanes - 1), s0, s1, 4.0 if i < 6 else 9.0)
		if goal_lane != mini(lane, lanes - 1):
			var q := _lane(d, goal_lane, s0, s1, 4.0 if i < 6 else 9.0)
			for k in p.size(): p[k] = p[k].lerp(q[k], smoothstep(0.2, 0.8, float(k) / maxi(p.size() - 1, 1)))
		lane = goal_lane
		if out.size() > 1 and p.size() > 1:
			var p0 := out[-1]; var p3 := p[0]; var g := p0.distance_to(p3)
			if g > 1.0:
				var u0 := (p0 - out[-2]).normalized(); var u1 := (p[1] - p[0]).normalized(); var m := maxi(2, int(g / 2.5))
				for k in range(1, m): out.append(p0.bezier_interpolate(p0 + u0 * g * 0.39, p3 - u1 * g * 0.39, p3, float(k) / m))
		for v in p: if out.is_empty() or out[-1].distance_to(v) > 0.4: out.append(v)
	return out

func _place(p: Vector3, heading: Vector3) -> Dictionary:
	if Vector2(p.x, p.z).distance_to(centre) < radius * 0.7:
		var h := _nearest(p, heading)
		if not h.is_empty():
			var s: Seg = h.seg; var e := s.edge
			return {"dir": e.id * 2 + int(not s.forward), "s": (e.cut_a if s.forward else e.cut_b) + h.s, "lane": s.index}
	return net.nearest(Vector2(p.x, p.z), Vector2(heading.x, heading.z))

func _turn(d: int, n: int) -> float:
	var a := _ends(d, false); var b := _ends(n, true)
	return a.angle_to(b)

## Direction of travel at the start or the end of a directed street.
func _ends(d: int, start: bool) -> Vector2:
	var e := d >> 1; var a := net.edge_start[e]; var b := net.edge_start[e + 1]; var p := net.node_pos[net.edge_a[e]]; var q := net.node_pos[net.edge_b[e]]
	if d & 1: return (p - (net.points[a] if b > a else q)).normalized() if not start else ((net.points[b - 1] if b > a else p) - q).normalized()
	return (q - (net.points[b - 1] if b > a else p)).normalized() if not start else ((net.points[a] if b > a else q) - p).normalized()

var _far: Dictionary = {}
func _edge(e: int, step: float) -> RoadLayout.Edge:
	if layout.by_id.has(e): return layout.by_id[e]
	if not _far.has(e):
		if _far.size() > 400: _far.clear()
		_far[e] = RoadLayout.net_edge(net, e, maxf(step, 9.0))
	return _far[e]

## Usable stretch of a directed street between its junctions.
func _cut(d: int) -> Vector2:
	var e := d >> 1; var l := net.length_of(e); var a := 1.0 if net.arm_count(net.start_of(d)) == 2 else minf(11.0, l * 0.4); var b := 1.0 if net.arm_count(net.end_of(d)) == 2 else minf(11.0, l * 0.4)
	if layout.by_id.has(e):
		var q: RoadLayout.Edge = layout.by_id[e]; l = q.length; a = q.cut_b if d & 1 else q.cut_a; b = q.cut_a if d & 1 else q.cut_b
	return Vector2(a, maxf(l - b, a + 0.1))

func _lane(d: int, index: int, s0: float, s1: float, step: float) -> PackedVector3Array:
	var e := _edge(d >> 1, step); var o: PackedVector3Array = []; var back := d & 1 != 0
	var x := e.median * 0.5 + (e.lanes - index - 0.5) * e.lane_w - (e.lanes * e.lane_w * 0.5 if e.one_way else 0.0)
	s1 = minf(s1, e.length); var n := maxi(1, int(ceilf((s1 - s0) / step)))
	for i in n + 1:
		var s := lerpf(s0, s1, float(i) / n); var p := e.off(e.length - s if back else s, x if back else -x); o.append(Vector3(p.x, 0, p.y))
	return o
