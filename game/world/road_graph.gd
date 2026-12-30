class_name RoadGraph
extends RefCounted
## Directed lanes and junction connectors for left-hand traffic. No scene access, so it is testable.

enum Turn {LEFT = -1, STRAIGHT = 0, RIGHT = 1, UTURN = 2}

class Seg:
	var id: int
	var pts: PackedVector3Array
	var cum: PackedFloat32Array
	var length: float
	var limit: float                 ## metres per second
	var rank: int
	var bus_ok: bool
	## Lane only
	var edge: RoadLayout.Edge
	var forward: bool                ## runs from edge.a to edge.b
	var index: int                   ## 0 is the kerb lane
	var count: int
	var left_lane: Seg
	var right_lane: Seg
	var outs: Array[Seg] = []        ## connectors
	var stop_s: float                ## where to wait before the junction ahead
	var breakers: PackedFloat32Array = []
	var arm: int = -1                ## signal arm at the end node
	var end_node: String
	## Connector only
	var is_conn: bool = false
	var node: String
	var from_lane: Seg
	var to_lane: Seg
	var turn: int
	var conflicts: Dictionary = {}   ## connector id -> true
	var users: Array = []            ## traffic bookkeeping, sorted by the traffic system
	func at(s: float) -> Vector3:
		if s <= 0.0: return pts[0] + (pts[1] - pts[0]).normalized() * s
		if s >= length: return pts[-1] + (pts[-1] - pts[-2]).normalized() * (s - length)
		var i := clampi(cum.bsearch(s, false) - 1, 0, pts.size() - 2)
		return pts[i].lerp(pts[i + 1], (s - cum[i]) / maxf(cum[i + 1] - cum[i], 0.0001))
	func dir(s: float) -> Vector3:
		var i := clampi(cum.bsearch(clampf(s, 0.0, length), false) - 1, 0, pts.size() - 2)
		return (pts[i + 1] - pts[i]).normalized()
	## at() moved `lat` metres to the right, with one search instead of two. Traffic asks this twice per vehicle and tick.
	func beside(s: float, lat: float) -> Vector3:
		var i := clampi(cum.bsearch(clampf(s, 0.0, length), false) - 1, 0, pts.size() - 2)
		var a := pts[i]; var d := (pts[i + 1] - a).normalized()
		return a + d * (s - cum[i]) + Vector3(-d.z, 0, d.x) * lat
	## x = station, y = metres to the right of the line, z = distance. Station may lie past the ends.
	func project(p: Vector3, hint: float = -1.0) -> Vector3:
		var best := Vector3(0, 0, 1e9)
		var i0 := 0; var i1 := pts.size() - 1
		if hint >= 0.0:
			var h := clampi(cum.bsearch(hint, false) - 1, 0, pts.size() - 2)
			i0 = maxi(0, h - 4); i1 = mini(pts.size() - 1, h + 14)
		for i in range(i0, i1):
			var a := pts[i]; var ab := pts[i + 1] - a
			var l2 := ab.x * ab.x + ab.z * ab.z
			var t := ((p.x - a.x) * ab.x + (p.z - a.z) * ab.z) / maxf(l2, 1e-6)
			if i > 0: t = maxf(t, 0.0)
			if i < pts.size() - 2: t = minf(t, 1.0)
			var dx := p.x - a.x - ab.x * t; var dz := p.z - a.z - ab.z * t
			var d := sqrt(dx * dx + dz * dz)
			if d < best.z:
				var l := sqrt(l2)
				best = Vector3(cum[i] + l * t, (dz * ab.x - dx * ab.z) / maxf(l, 1e-6), d)
		return best

var layout: RoadLayout
var segs: Array[Seg] = []
var lanes: Array[Seg] = []
var connectors: Array[Seg] = []
var signal_time: float = 0.0
var _by_edge: Dictionary = {}        ## [edge id, forward] -> Array[Seg] by lane index
var _grid: Dictionary = {}
const CELL := 14.0
const LANE_CHANGE_COST := 8.0

func _init(l: RoadLayout) -> void:
	layout = l
	for e in l.edges:
		for f: bool in ([true] if e.one_way else [true, false]): _make_lanes(e, f)
	for n: String in l.nodes: _make_connectors(l.nodes[n])
	for s in lanes:
		for i in s.pts.size():
			var c := Vector2i(int(floorf(s.pts[i].x / CELL)), int(floorf(s.pts[i].z / CELL)))
			if not _grid.has(c): _grid[c] = {}
			_grid[c][s] = true

## Places on the lanes between lo and hi metres from `at`, one every 40 m: [lane, station].
func places_between(at: Vector3, lo: float, hi: float) -> Array[Array]:
	var o: Array[Array] = []
	for l in lanes:
		var n := maxi(1, int((l.length - 20.0) / 40.0))
		for i in n:
			var s := l.length * (i + 0.5) / n; var d := l.at(s).distance_to(at)
			if d > lo and d < hi: o.append([l, s])
	return o

static func _line(s: Seg) -> void:
	s.cum = PackedFloat32Array([0.0])
	for i in range(1, s.pts.size()): s.cum.append(s.cum[-1] + s.pts[i].distance_to(s.pts[i - 1]))
	s.length = s.cum[-1]

func _make_lanes(e: RoadLayout.Edge, f: bool) -> void:
	var c: Dictionary = layout.pack.road_classes[e.cls]
	var set_: Array[Seg] = []
	for i in e.lanes:
		var s := Seg.new()
		s.id = segs.size(); s.edge = e; s.forward = f; s.index = i; s.count = e.lanes
		s.limit = c.limit_kmh / 3.6; s.rank = c.rank; s.bus_ok = c.bus; s.end_node = e.b if f else e.a
		## Metres to the left of travel.
		var o := e.median * 0.5 + (e.lanes - i - 0.5) * e.lane_w - (e.lanes * e.lane_w * 0.5 if e.one_way else 0.0)
		var s0 := e.cut_a; var s1 := e.length - e.cut_b
		var n := maxi(2, int(ceilf((s1 - s0) / 3.0)) + 1)
		for k in n:
			var t := lerpf(s0, s1, float(k) / (n - 1))
			var q := e.off(t if f else s0 + s1 - t, -o if f else o)
			s.pts.append(Vector3(q.x, layout.lift(q) if e.deck else 0.0, q.y))
		_line(s)
		var node: RoadLayout.JNode = layout.nodes[s.end_node]
		s.stop_s = s.length - (4.6 if node.signalled else (1.5 if node.uturn else 2.6))
		for b: float in layout.pack.roads[e.road].get("breakers", []):
			var ls := b - e.road_s
			if ls > e.cut_a and ls < e.length - e.cut_b: s.breakers.append(s.project(Vector3(e.at(ls).x, 0, e.at(ls).y)).x)
		segs.append(s); lanes.append(s); set_.append(s)
	for i in set_.size():
		if i > 0: set_[i].left_lane = set_[i - 1]
		if i + 1 < set_.size(): set_[i].right_lane = set_[i + 1]
	_by_edge[[e.id, f]] = set_

func _make_connectors(j: RoadLayout.JNode) -> void:
	var made: Array[Seg] = []
	for ai in j.arms.size():
		var a := j.arms[ai]
		var fin: bool = not a.starts                       # travel into the node
		if a.edge.one_way and not fin: continue
		var ins: Array = _by_edge[[a.edge.id, fin]]
		for lane: Seg in ins: lane.arm = ai
		for b in j.arms:
			if b.edge.one_way and not b.starts: continue
			var outs: Array = _by_edge[[b.edge.id, b.starts]]
			var turn: int = Turn.STRAIGHT
			if a == b: turn = Turn.UTURN
			else:
				## Heading in is -a.out, heading out is b.out. Positive cross is a right turn here.
				var h := -a.out; var cr := h.cross(b.out); var dt := h.dot(b.out)
				if absf(atan2(cr, dt)) > deg_to_rad(40.0): turn = Turn.RIGHT if cr > 0.0 else Turn.LEFT
			if turn == Turn.UTURN and not j.uturn: continue
			if j.uturn and turn != Turn.UTURN and turn != Turn.STRAIGHT: continue
			if turn == Turn.RIGHT and not j.median_open: continue
			if turn == Turn.STRAIGHT and not j.median_open and a.edge.road != b.edge.road: continue
			for lane: Seg in ins:
				var target: Seg = null
				match turn:
					Turn.LEFT: if lane.index == 0: target = outs[0]
					Turn.RIGHT: if lane.index == lane.count - 1: target = outs[-1]
					Turn.UTURN: if lane.index == lane.count - 1: target = outs[0]
					_: target = outs[mini(lane.index, outs.size() - 1)] if lane.count <= outs.size() or lane.index < outs.size() else null
				if target == null: continue
				var c := Seg.new()
				c.id = segs.size(); c.is_conn = true; c.node = j.name; c.from_lane = lane; c.to_lane = target; c.turn = turn
				c.rank = lane.rank; c.bus_ok = lane.bus_ok and target.bus_ok; c.index = lane.index; c.count = lane.count
				_curve(c, lane, target)
				c.limit = minf(lane.limit, target.limit)
				if turn != Turn.STRAIGHT: c.limit = clampf(c.length * 0.42, 3.0, 6.5)
				c.stop_s = c.length
				lane.outs.append(c); segs.append(c); connectors.append(c); made.append(c)
	for x in made:
		for y in made:
			if x.id < y.id and _cross(x, y): x.conflicts[y.id] = true; y.conflicts[x.id] = true

func _curve(c: Seg, a: Seg, b: Seg) -> void:
	var p0 := a.pts[-1]; var p3 := b.pts[0]
	var d0 := (a.pts[-1] - a.pts[-2]).normalized(); var d1 := (b.pts[1] - b.pts[0]).normalized()
	var k := p0.distance_to(p3) * (0.39 if c.turn != Turn.UTURN else 0.72)
	var p1 := p0 + d0 * k; var p2 := p3 - d1 * k
	var n := 14 if c.turn != Turn.STRAIGHT else 7
	for i in n + 1: c.pts.append(p0.bezier_interpolate(p1, p2, p3, float(i) / n))
	_line(c)

func _cross(x: Seg, y: Seg) -> bool:
	## Connectors that share a source lane are handled as following, not crossing.
	if x.from_lane == y.from_lane: return false
	for p in x.pts:
		for q in y.pts:
			if absf(p.x - q.x) < 2.5 and absf(p.z - q.z) < 2.5 and p.distance_to(q) < 2.5: return true
	return false

# ---- public contract ----

## heading is optional; with it, lanes running the other way are strongly avoided.
func nearest_lane(p: Vector3, heading: Vector3 = Vector3.ZERO) -> Dictionary:
	var hit := _nearest(p, heading)
	if hit.is_empty(): return {}
	var s: Seg = hit.seg
	return {"point": s.at(clampf(hit.s, 0.0, s.length)), "direction": s.dir(hit.s), "limit_mps": s.limit, "distance": hit.d, "lane": s, "station": hit.s}

func _nearest(p: Vector3, heading: Vector3 = Vector3.ZERO) -> Dictionary:
	var c := Vector2i(int(floorf(p.x / CELL)), int(floorf(p.z / CELL)))
	var seen: Dictionary = {}
	for r in [1, 3, 40]:
		for x in range(-r, r + 1):
			for y in range(-r, r + 1):
				if _grid.has(c + Vector2i(x, y)): seen.merge(_grid[c + Vector2i(x, y)])
		if seen.size() > 0: break
	var best := {}
	var bs := 1e9
	for s: Seg in seen:
		var q := s.project(p)
		var st := clampf(q.x, 0.0, s.length)
		var d := Vector2(p.x, p.z).distance_to(Vector2(s.at(st).x, s.at(st).z))
		var score := d
		if heading != Vector3.ZERO: score += (1.0 - s.dir(st).dot(heading.normalized())) * 8.0
		if score < bs: bs = score; best = {"seg": s, "s": st, "d": d}
	return best

func route_length(r: PackedVector3Array) -> float:
	var l := 0.0
	for i in range(1, r.size()): l += r[i].distance_to(r[i - 1])
	return l

## Points along the correct lanes, about 3 m apart. Empty only if there is no road at all.
## heading is optional: pass the vehicle's forward vector so the route never starts with a U-turn on the spot.
func find_route(from: Vector3, to: Vector3, heading: Vector3 = Vector3.ZERO) -> PackedVector3Array:
	var a := _nearest(from, heading); var b := _nearest(to)
	if a.is_empty() or b.is_empty(): return []
	var goal: Seg = b.seg
	var start: Seg = a.seg
	if start.edge == goal.edge and start.forward == goal.forward and b.s >= a.s:
		var out: PackedVector3Array = []
		_emit(out, start, goal, a.s, b.s)
		return out
	## Dijkstra. An entry is [cost, lane, came by connector or null, parent entry, still on the first road].
	## The first road is its own kind of state, so a goal just behind the start gives a drive round the block.
	var entries: Array = [[start.length - a.s, start, null, -1, true]]
	var best: Dictionary = {start.id * 2 + 1: entries[0][0]}
	var open: Array[int] = [0]
	var final := -1
	while not open.is_empty():
		var oi := 0
		for i in open.size():
			if entries[open[i]][0] < entries[open[oi]][0]: oi = i
		var ei := open[oi]
		open.remove_at(oi)
		var cur: Seg = entries[ei][1]
		var first: bool = entries[ei][4]
		var cc: float = entries[ei][0]
		if cc > best[cur.id * 2 + int(first)] + 0.001: continue
		if cur == goal and not first: final = ei; break
		var next: Array = []
		for c in cur.outs:
			var t := c.to_lane
			var part := b.s as float if t.edge == goal.edge and t.forward == goal.forward else t.length
			next.append([cc + c.length + part + (15.0 if c.turn == Turn.UTURN else 0.0), t, c, ei, false])
		## The driver's own lane: a late change is still better than a drive round the block.
		if (entries[ei][0] if first else cur.length) > (3.0 if first else 22.0):
			for t: Seg in [cur.left_lane, cur.right_lane]:
				if t != null: next.append([cc + LANE_CHANGE_COST, t, null, ei, first])
		for e: Array in next:
			var key: int = (e[1] as Seg).id * 2 + int(e[4])
			if best.has(key) and best[key] <= e[0]: continue
			best[key] = e[0]; open.append(entries.size()); entries.append(e)
	if final < 0: return []
	var chain: Array = []
	while final >= 0: chain.push_front(entries[final]); final = entries[final][3]
	var res: PackedVector3Array = []
	var i := 0
	while i < chain.size():
		var k := i
		while k + 1 < chain.size() and chain[k + 1][2] == null: k += 1
		var x: Seg = chain[i][1]; var y: Seg = chain[k][1]
		if chain[i][2] != null: var c: Seg = chain[i][2]; _emit(res, c, c, 0.0, c.length)
		## Late lane change on the first road: draw the line in the lane the driver needs, not across the road.
		if i == 0 and x != y and k < chain.size() - 1 and x.length - a.s < 12.0: x = y
		_emit(res, x, y, a.s if i == 0 else 0.0, b.s if k == chain.size() - 1 else x.length)
		i = k + 1
	return res

## Adds points of a drive that starts on lane x and ends on lane y of the same road, sliding over in the middle.
func _emit(out: PackedVector3Array, x: Seg, y: Seg, s0: float, s1: float) -> void:
	var l := maxf(s1 - s0, 0.0)
	if l < 12.0: y = x      ## no room to change lane: end alongside instead of swerving
	var n := maxi(1, int(ceilf(l / 3.0)))
	for i in n + 1:
		var t := float(i) / n
		var s := s0 + l * t
		var p := x.at(minf(s, x.length))
		if x != y: p = p.lerp(y.at(clampf(s / x.length * y.length if x.length > 0.0 else s, 0.0, y.length)), smoothstep(0.2, 0.8, t))
		if out.size() > 0 and out[-1].distance_to(p) < 0.4: continue
		out.append(p)

# ---- signals ----

func advance_signals(dt: float) -> void: signal_time += dt

## 0 green, 1 yellow, 2 red for traffic arriving on this lane. Always 0 where there is no signal.
func light_for(lane: Seg) -> int:
	var j: RoadLayout.JNode = layout.nodes[lane.end_node]
	return arm_light(j, lane.arm) if j.signalled else 0

func arm_light(j: RoadLayout.JNode, arm: int) -> int:
	var t := layout.pack.signal_times
	var each := t.x + t.y + t.z
	var u := fposmod(signal_time + j.pos.x * 0.13, each * j.arms.size()) - arm * each
	if u < 0.0 or u >= t.x + t.y: return 2
	return 0 if u < t.x else 1

## Seconds until the light for this arm changes.
func light_left(j: RoadLayout.JNode, arm: int) -> float:
	var t := layout.pack.signal_times
	var each := t.x + t.y + t.z
	var whole := each * j.arms.size()
	var u := fposmod(signal_time + j.pos.x * 0.13 - arm * each, whole)
	return t.x - u if u < t.x else (t.x + t.y - u if u < t.x + t.y else whole - u)
