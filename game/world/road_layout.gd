class_name RoadLayout
extends RefCounted
## Turns the pack's road list into measured geometry: smooth centrelines split at nodes, how far each
## junction cuts into its arms, and kerb lines. Used by the lane graph and by the mesh builder.
## All plan positions are Vector2(x, z). For a direction d, left is (d.y, -d.x) and right is (-d.y, d.x).

const STEP := 3.0

class Edge:
	var id: int
	var road: int
	var a: String
	var b: String
	var pts: PackedVector2Array
	var cum: PackedFloat32Array
	var length: float
	var cut_a: float = 0.0
	var cut_b: float = 0.0
	var road_s: float = 0.0          ## distance along the whole road where this edge starts
	var one_way: bool
	var lanes: int
	var lane_w: float
	var median: float
	var shoulder: float
	var half: float                  ## centreline to kerb
	var pavement: float
	var cls: String
	var late: int = 0                ## 0 = first plan; 1, 2 ... = added later, in this order, see CityPack.roads
	var deck: bool = false           ## a bridge
	func at(s: float) -> Vector2:
		var i := _i(s)
		return pts[i].lerp(pts[i + 1], (s - cum[i]) / (cum[i + 1] - cum[i]))
	func dir(s: float) -> Vector2:
		## Blended so that kerbs and lanes have no kinks.
		var i := _i(s)
		var t := clampf((s - cum[i]) / (cum[i + 1] - cum[i]), 0.0, 1.0)
		var d := (pts[i + 1] - pts[i]).normalized()
		if t < 0.5 and i > 0: d = d.lerp((pts[i] - pts[i - 1]).normalized(), 0.5 - t)
		elif t > 0.5 and i + 2 < pts.size(): d = d.lerp((pts[i + 2] - pts[i + 1]).normalized(), t - 0.5)
		return d.normalized()
	func off(s: float, right: float) -> Vector2:
		var d := dir(s)
		return at(s) + Vector2(-d.y, d.x) * right
	func _i(s: float) -> int:
		return clampi(cum.bsearch(s, false) - 1, 0, pts.size() - 2)

class Arm:
	var edge: Edge
	var starts: bool                 ## true when the edge starts at this node
	var out: Vector2                 ## direction away from the node
	var ang: float
	var cut: float = 0.0
	## Station on the edge that lies d metres from the node.
	func s(d: float) -> float: return d if starts else edge.length - d
	## Kerb point d metres out; side +1 is right when looking away from the node.
	func kerb(d: float, side: float, extra: float = 0.0) -> Vector2:
		return edge.off(s(d), (edge.half + extra) * (side if starts else -side))

class JNode:
	var name: String
	var pos: Vector2
	var arms: Array[Arm] = []
	var signalled: bool
	var median_open: bool
	var uturn: bool
	var reach: float = 0.0
	## Kerb polylines between neighbouring arms: {pts, outer, i, j, corner}
	var corners: Array[Dictionary] = []

var pack: CityPack
var edges: Array[Edge] = []
var nodes: Dictionary = {}           ## name -> JNode
var road_edges: Array = []           ## per road: Array[Edge] in order
var bounds: Rect2
## Bridges: [start, direction, length, half width, rise, flat, ramp]. The road network stays flat everywhere else.
var decks: Array[Array] = []
var levels := 0                      ## the highest `late` on the plan
var _grid: Dictionary = {}           ## Vector2i -> Array of [Edge, station]
const CELL := 12.0

static func left(d: Vector2) -> Vector2: return Vector2(d.y, -d.x)
static func right(d: Vector2) -> Vector2: return Vector2(-d.y, d.x)

## upto gives the district as it was before roads with a higher `late` were added. The builder places everything
## that existed then on that plan, so nothing old ever moves when a road is added.
func _init(p: CityPack, upto := 99) -> void:
	pack = p
	for r in p.roads: levels = maxi(levels, int(r.get("late", 0)))
	for n: String in p.nodes:
		if int(p.nodes[n].get("late", 0)) > upto: continue
		var j := JNode.new()
		var d: Dictionary = p.nodes[n]
		j.name = n; j.pos = d.pos; j.signalled = d.get("signal", false) or (upto > 0 and d.get("late_signal", false)); j.uturn = d.get("uturn", false)
		j.median_open = d.get("median_open", true)
		nodes[n] = j
	for ri in p.roads.size():
		if int(p.roads[ri].get("late", 0)) <= upto: _add_road(ri)
	for n: String in nodes: _junction(nodes[n])
	bounds = Rect2(edges[0].pts[0], Vector2.ZERO)
	for e in edges:
		var s := 0.0
		while s <= e.length:
			var q := e.at(s)
			bounds = bounds.expand(q)
			var c := Vector2i((q / CELL).floor())
			if not _grid.has(c): _grid[c] = []
			_grid[c].append([e, s, q, e.dir(s), e.half])
			s += 2.0

func _add_road(ri: int) -> void:
	var r: Dictionary = pack.roads[ri]
	if not pack.road_classes.has(r.cls): push_error("Road %s has unknown class %s" % [r.id, r.cls]); return
	var c: Dictionary = pack.road_classes[r.cls]
	var ctl: PackedVector2Array = []
	var names: Array = []
	for item: Variant in r.path:
		if item is Vector2: ctl.append(item); names.append("")
		else: ctl.append(nodes[item].pos); names.append(item)
	var closed: bool = names[0] == names[-1]
	var list: Array[Edge] = []
	var e: Edge = null
	var road_s := 0.0
	var n := ctl.size()
	for i in n - 1:
		if names[i] != "":
			e = Edge.new()
			e.id = edges.size(); e.road = ri; e.a = names[i]; e.cls = r.cls
			e.late = int(r.get("late", 0)); e.deck = r.has("deck")
			e.one_way = r.get("one_way", false); e.lanes = c.lanes; e.lane_w = c.lane_w; e.median = c.median
			e.shoulder = c.shoulder; e.pavement = c.pavement
			e.half = c.median * 0.5 + c.lanes * c.lane_w * (0.5 if e.one_way else 1.0) + c.shoulder
			e.pts.append(ctl[i]); e.cum.append(0.0); e.road_s = road_s
			edges.append(e); list.append(e)
		var p0 := ctl[i - 1] if i > 0 else (ctl[n - 2] if closed else ctl[0] * 2.0 - ctl[1])
		var p3 := ctl[i + 2] if i + 2 < n else (ctl[1] if closed else ctl[n - 1] * 2.0 - ctl[n - 2])
		var p1 := ctl[i]; var p2 := ctl[i + 1]
		var span := p1.distance_to(p2)
		## Hermite form of a Catmull-Rom with tangents scaled to the span, so uneven spacing does not overshoot.
		var m1 := ((p1 - p0) / maxf(p0.distance_to(p1), 0.1)).lerp((p2 - p1) / span, p0.distance_to(p1) / (p0.distance_to(p1) + span)).normalized() * span
		var m2 := ((p2 - p1) / span).lerp((p3 - p2) / maxf(p2.distance_to(p3), 0.1), span / (span + p2.distance_to(p3))).normalized() * span
		var k := maxi(1, int(ceilf(span / STEP)))
		for j in range(1, k + 1):
			var t := float(j) / k
			var t2 := t * t; var t3 := t2 * t
			var q := p1 * (2 * t3 - 3 * t2 + 1) + m1 * (t3 - 2 * t2 + t) + p2 * (3 * t2 - 2 * t3) + m2 * (t3 - t2)
			e.cum.append(e.cum[-1] + e.pts[-1].distance_to(q)); e.pts.append(q)
		if names[i + 1] != "":
			e.b = names[i + 1]; e.length = e.cum[-1]; road_s += e.length
			for starts: bool in [true, false]:
				var arm := Arm.new()
				arm.edge = e; arm.starts = starts
				arm.out = (e.at(5.0) - e.pts[0]).normalized() if starts else (e.at(e.length - 5.0) - e.pts[-1]).normalized()
				arm.ang = arm.out.angle()
				(nodes[e.a if starts else e.b] as JNode).arms.append(arm)
	road_edges.append(list)
	if not r.has("deck"): return
	if list.size() != 1 or list[0].pts.size() < 2: push_error("Bridge %s must run straight between two junctions" % r.id); return
	var k: Dictionary = r.deck; var o := list[0]
	decks.append([o.pts[0], (o.pts[-1] - o.pts[0]).normalized(), o.length, o.half + o.pavement + 0.6, float(k.rise), float(k.flat), float(k.ramp)])

## How high the road lies above the street level at p. Zero everywhere but on a bridge.
func lift(p: Vector2) -> float:
	for d in decks:
		var r: Vector2 = p - d[0]; var l := r.dot(d[1])
		if l <= d[5] or l >= d[2] - d[5] or absf(r.cross(d[1])) > d[3]: continue
		return d[4] * smoothstep(0.0, d[6], minf(l, d[2] - l) - d[5])
	return 0.0
func lift3(p: Vector3) -> float: return lift(Vector2(p.x, p.z)) if not decks.is_empty() else 0.0

func _junction(j: JNode) -> void:
	j.arms.sort_custom(func(x: Arm, y: Arm) -> bool: return x.ang < y.ang)
	var n := j.arms.size()
	for arm in j.arms: arm.cut = 7.5 if j.uturn else 1.0
	var plan: Array[Dictionary] = []
	for i in n:
		var a := j.arms[i]; var b := j.arms[(i + 1) % n]
		var gap := fposmod(b.ang - a.ang, TAU)
		if gap < deg_to_rad(160.0):
			var hit: Variant = Geometry2D.line_intersects_line(j.pos + right(a.out) * a.edge.half, a.out, j.pos + left(b.out) * b.edge.half, b.out)
			var ta := ((hit as Vector2) - j.pos).dot(a.out); var tb := ((hit as Vector2) - j.pos).dot(b.out)
			var r := maxf(a.edge.pavement, b.edge.pavement) + 1.0
			var tl := r / tan(gap * 0.5)
			a.cut = maxf(a.cut, ta + tl); b.cut = maxf(b.cut, tb + tl)
			plan.append({"i": i, "j": (i + 1) % n, "corner": true, "da": ta + tl, "db": tb + tl})
		else: plan.append({"i": i, "j": (i + 1) % n, "corner": false})
	for arm in j.arms:
		if arm.starts: arm.edge.cut_a = arm.cut
		else: arm.edge.cut_b = arm.cut
		j.reach = maxf(j.reach, arm.cut + arm.edge.half * 0.5)
	for c in plan:
		var a := j.arms[c.i]; var b := j.arms[c.j]
		var inner: PackedVector2Array = []
		var outer: PackedVector2Array = []
		inner.append(a.kerb(a.cut, 1.0)); outer.append(a.kerb(a.cut, 1.0, a.edge.pavement))
		if c.corner:
			var p0 := a.kerb(c.da, 1.0); var p1 := b.kerb(c.db, -1.0)
			var ctl: Vector2 = Geometry2D.line_intersects_line(p0, a.out, p1, b.out)
			for k in 7:
				var t := k / 6.0
				var q := p0.lerp(ctl, t).lerp(ctl.lerp(p1, t), t)
				var tan_ := (ctl.lerp(p1, t) - p0.lerp(ctl, t)).normalized()
				if a.cut - c.da > 0.3 or k > 0: 
					if b.cut - c.db > 0.3 or k < 6:
						inner.append(q); outer.append(q + right(tan_) * lerpf(a.edge.pavement, b.edge.pavement, t) * -1.0)
		else:
			inner.append(j.pos + right(a.out) * a.edge.half); outer.append(j.pos + right(a.out) * (a.edge.half + a.edge.pavement))
		inner.append(b.kerb(b.cut, -1.0)); outer.append(b.kerb(b.cut, -1.0, b.edge.pavement))
		## Outward is away from the road: on the right of arm a. Fix the sign for the curved part.
		for k in range(1, inner.size() - 1):
			if (outer[k] - inner[k]).dot(inner[k] - j.pos) < 0.0: outer[k] = inner[k] * 2.0 - outer[k]
		c.pts = inner; c.outer = outer
		j.corners.append(c)

## Distance from the nearest centreline minus that road's half width: negative on the road surface.
## Returns [clearance, Edge, station]. With `above`, only roads added after that level count.
func clearance(p: Vector2, max_d: float = 30.0, above := -1) -> Array:
	var best := [max_d, null, 0.0]
	var c := Vector2i((p / CELL).floor())
	var k := int(ceilf(max_d / CELL))
	for x in range(-k, k + 1):
		for y in range(-k, k + 1):
			for it: Array in _grid.get(c + Vector2i(x, y), []):
				if (it[0] as Edge).late <= above: continue
				var d: Vector2 = it[3]
				var rel: Vector2 = p - it[2]
				if absf(rel.dot(d)) > 2.2: continue
				var cl: float = absf(rel.cross(d)) - it[4]
				if cl < best[0]: best = [cl, it[0], it[1]]
	return best

func road_index(id: String) -> int:
	for i in pack.roads.size():
		if pack.roads[i].id == id: return i
	push_error("Unknown road " + id)
	return -1

## Edge and local station for a distance along a whole road.
func locate(road: String, at: float) -> Array:
	var list: Array = road_edges[road_index(road)]
	for e: Edge in list:
		if at <= e.road_s + e.length: return [e, at - e.road_s]
	return [list[-1], (list[-1] as Edge).length]
