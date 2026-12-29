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
	var info: Dictionary = {}        ## breakers, potholes and name_key, measured along the road
	var bridge: bool
	var round_: bool                 ## part of a roundabout, island on the right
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
	var joint: bool                  ## only splits a long road, nobody notices it
	var reach: float = 0.0
	## Kerb polylines between neighbouring arms: {pts, outer, i, j, corner}
	var corners: Array[Dictionary] = []

var pack: CityPack
var edges: Array[Edge] = []
var nodes: Dictionary = {}           ## name -> JNode
var road_edges: Array = []           ## per road: Array[Edge] in order
var bounds: Rect2
var _grid: Dictionary = {}           ## Vector2i -> Array of [Edge, station]
const CELL := 12.0

static func left(d: Vector2) -> Vector2: return Vector2(d.y, -d.x)
static func right(d: Vector2) -> Vector2: return Vector2(-d.y, d.x)

var by_id: Dictionary = {}           ## edge id -> Edge

## With a net, only the given edges are made, plus the neighbours their junctions need.
func _init(p: CityPack, net: RoadNet = null, ids: PackedInt32Array = []) -> void:
	pack = p
	if net != null: _from_net(net, ids); return
	for n: String in p.nodes:
		var j := JNode.new()
		var d: Dictionary = p.nodes[n]
		j.name = n; j.pos = d.pos; j.signalled = d.get("signal", false); j.uturn = d.get("uturn", false)
		j.median_open = d.get("median_open", true)
		nodes[n] = j
	for ri in p.roads.size(): _add_road(ri)
	for n: String in nodes: _junction(nodes[n])
	bounds = Rect2(edges[0].pts[0], Vector2.ZERO)
	for e in edges: _index(e); by_id[e.id] = e

func _index(e: Edge) -> void:
	var s := 0.0
	while s <= e.length:
		var q := e.at(s)
		bounds = bounds.expand(q)
		var c := Vector2i((q / CELL).floor())
		if not _grid.has(c): _grid[c] = []
		_grid[c].append([e, s, q, e.dir(s), e.half])
		s += 2.0

func _from_net(net: RoadNet, ids: PackedInt32Array) -> void:
	bounds = net.bounds()
	var want: Dictionary = {}; var all: Dictionary = {}
	for i in ids: want[net.edge_a[i]] = true; want[net.edge_b[i]] = true
	for v: int in want:
		var j := JNode.new(); j.name = str(v); j.pos = net.node_pos[v]; var f := net.node_flags[v]
		j.signalled = f & RoadNet.SIGNAL != 0; j.joint = f & RoadNet.JOINT != 0 or net.arm_count(v) == 2 and not j.signalled; j.median_open = not j.joint; nodes[j.name] = j
		for i in net.arms(v):
			if not all.has(i): all[i] = net_edge(net, i)
	for i in ids: edges.append(all[i]); by_id[i] = all[i]
	for e: Edge in all.values():
		if nodes.has(e.a): _arm(e, true)
		if nodes.has(e.b): _arm(e, false)
	for n: String in nodes: _junction(nodes[n])
	var keep := bounds
	for e: Edge in all.values(): _index(e)
	bounds = keep

func _arm(e: Edge, starts: bool) -> void:
	var arm := Arm.new(); arm.edge = e; arm.starts = starts
	var k := minf(5.0, e.length * 0.5)
	arm.out = (e.at(k) - e.pts[0]).normalized() if starts else (e.at(e.length - k) - e.pts[-1]).normalized()
	arm.ang = arm.out.angle()
	(nodes[e.a if starts else e.b] as JNode).arms.append(arm)

## One street of the net as a smooth measured edge. Pure function of the net, so every caller gets the same curve.
static func net_edge(net: RoadNet, i: int, step: float = STEP) -> Edge:
	var e := Edge.new(); var c: Dictionary = net.pack.road_classes[net.class_names[net.edge_class[i]]]; var f := net.edge_flags[i]
	e.id = i; e.road = -1; e.a = str(net.edge_a[i]); e.b = str(net.edge_b[i]); e.cls = net.class_names[net.edge_class[i]]
	e.one_way = f & RoadNet.ONEWAY != 0; e.bridge = f & RoadNet.BRIDGE != 0; e.round_ = f & RoadNet.ROUND != 0
	e.lanes = net.edge_lanes[i]; e.lane_w = net.class_lane_w[net.edge_class[i]]; e.median = net.edge_median_dm[i] * 0.1; e.shoulder = c.shoulder; e.pavement = c.pavement
	e.half = e.median * 0.5 + e.lanes * e.lane_w * (0.5 if e.one_way else 1.0) + e.shoulder
	var ctl: PackedVector2Array = [net.node_pos[net.edge_a[i]]]
	ctl.append_array(net.points.slice(net.edge_start[i], net.edge_start[i + 1])); ctl.append(net.node_pos[net.edge_b[i]])
	var n := ctl.size(); e.pts.append(ctl[0]); e.cum.append(0.0)
	for k in n - 1: _hermite(e, ctl[k - 1] if k > 0 else _beyond(net, i, net.edge_a[i], ctl[1]), ctl[k], ctl[k + 1], ctl[k + 2] if k + 2 < n else _beyond(net, i, net.edge_b[i], ctl[n - 2]), step)
	e.length = e.cum[-1]; e.info = _net_info(net, i, e)
	return e

## The point a curve comes from: the neighbour's next point across a joint, otherwise straight on.
static func _beyond(net: RoadNet, i: int, v: int, inner: Vector2) -> Vector2:
	var p := net.node_pos[v]
	if net.arm_count(v) == 2:
		for o in net.arms(v):
			if o == i: continue
			var a := net.edge_start[o]; var b := net.edge_start[o + 1]
			if net.edge_a[o] == v: return net.points[a] if b > a else net.node_pos[net.edge_b[o]]
			return net.points[b - 1] if b > a else net.node_pos[net.edge_a[o]]
	return p * 2.0 - inner

static func _hermite(e: Edge, p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, step: float) -> void:
	var span := maxf(p1.distance_to(p2), 0.01); var before := maxf(p0.distance_to(p1), 0.1); var after := maxf(p2.distance_to(p3), 0.1)
	var m1 := ((p1 - p0) / before).lerp((p2 - p1) / span, before / (before + span)).normalized() * span
	var m2 := ((p2 - p1) / span).lerp((p3 - p2) / after, span / (span + after)).normalized() * span
	var k := maxi(1, int(ceilf(span / step)))
	if absf(m1.angle_to(p2 - p1)) < 0.01 and absf(m2.angle_to(p2 - p1)) < 0.01: k = maxi(1, int(ceilf(span / 24.0)))
	for j in range(1, k + 1):
		var t := float(j) / k; var t2 := t * t; var t3 := t2 * t
		var q := p1 * (2 * t3 - 3 * t2 + 1) + m1 * (t3 - 2 * t2 + t) + p2 * (3 * t2 - 2 * t3) + m2 * (t3 - t2)
		if q.distance_to(e.pts[-1]) < 0.02: continue
		e.cum.append(e.cum[-1] + e.pts[-1].distance_to(q)); e.pts.append(q)

## Speed breakers and potholes of an imported street: always the same for the same street.
static func _net_info(net: RoadNet, i: int, e: Edge) -> Dictionary:
	var o := {"breakers": [], "potholes": [], "name_key": net.name_key(i)}
	if e.bridge or e.round_ or e.length < 60.0: return o
	var h := absi(hash(i * 7919 + 13)); var small := net.edge_class[i] >= 2
	if h % 100 < (22 if small else 8): o.breakers.append(e.length * (0.42 + 0.16 * ((h / 100) % 10) / 10.0))
	if (h / 1000) % 100 < 34:
		var s := e.length * (0.22 + 0.10 * ((h / 100000) % 10) / 10.0); var x := (e.half - 1.2) * (((h / 1000000) % 9) / 4.0 - 1.0)
		if e.median > 0.0: x = signf(x + 0.01) * maxf(absf(x), e.median * 0.5 + 1.4)
		o.potholes.append([s, x, 0.38 + 0.02 * ((h / 7) % 10)])
	return o

## Pick-up spots of an imported street. They do not depend on neighbours, so far streets can be asked too.
static func net_stops(e: Edge, net: RoadNet) -> Array[Dictionary]:
	var o: Array[Dictionary] = []
	if e.bridge or e.round_ or e.length < 62.0: return o
	for side: float in ([-1.0] if e.one_way else [-1.0, 1.0]):
		var s := 30.0 if side < 0.0 else 32.0
		while s <= e.length - 30.0:
			var ok := true
			for b: float in e.info.breakers: if absf(b - s) < 6.0: ok = false
			for h: Array in e.info.potholes: if absf(h[0] - s) < 4.0: ok = false
			var p := e.off(s, side * (e.half - 0.95))
			if ok and not net.is_water(p):
				var k := e.off(s, side * (e.half + (0.7 if e.pavement > 1.2 else 0.4))); var d := e.dir(s) * -side
				o.append({"position": Vector3(p.x, 0, p.y), "kerb": Vector3(k.x, 0.15, k.y), "heading": atan2(-d.x, -d.y), "name_key": e.info.name_key, "s": s, "side": side})
				s += 34.0
			else: s += 4.0
	return o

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
			e.one_way = r.get("one_way", false); e.lanes = c.lanes; e.lane_w = c.lane_w; e.median = c.median
			e.shoulder = c.shoulder; e.pavement = c.pavement; e.info = r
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

func _junction(j: JNode) -> void:
	j.arms.sort_custom(func(x: Arm, y: Arm) -> bool: return x.ang < y.ang)
	var n := j.arms.size()
	for arm in j.arms: arm.cut = 7.5 if j.uturn else 1.0
	if n == 1: _dead_end(j); return
	var plan: Array[Dictionary] = []
	for i in n:
		var a := j.arms[i]; var b := j.arms[(i + 1) % n]
		var gap := fposmod(b.ang - a.ang, TAU)
		if gap < deg_to_rad(8.0):          # nearly on top of each other: no corner to speak of
			a.cut = maxf(a.cut, 20.0); b.cut = maxf(b.cut, 20.0); plan.append({"i": i, "j": (i + 1) % n, "corner": true, "da": INF, "db": INF})
		elif gap < deg_to_rad(160.0):
			var hit: Variant = Geometry2D.line_intersects_line(j.pos + right(a.out) * a.edge.half, a.out, j.pos + left(b.out) * b.edge.half, b.out)
			var ta := ((hit as Vector2) - j.pos).dot(a.out); var tb := ((hit as Vector2) - j.pos).dot(b.out)
			var r := maxf(a.edge.pavement, b.edge.pavement) + 1.0
			var tl := r / tan(gap * 0.5)
			a.cut = maxf(a.cut, ta + tl); b.cut = maxf(b.cut, tb + tl)
			plan.append({"i": i, "j": (i + 1) % n, "corner": true, "da": ta + tl, "db": tb + tl})
		else: plan.append({"i": i, "j": (i + 1) % n, "corner": false})
	for arm in j.arms:
		## Short streets and sharp forks: never eat more than the street has.
		arm.cut = minf(arm.cut, minf(26.0, arm.edge.length * 0.42))
		if arm.starts: arm.edge.cut_a = arm.cut
		else: arm.edge.cut_b = arm.cut
		j.reach = maxf(j.reach, arm.cut + arm.edge.half * 0.5)
	for c in plan:
		var a := j.arms[c.i]; var b := j.arms[c.j]
		var inner: PackedVector2Array = []
		var outer: PackedVector2Array = []
		if c.corner and (c.da > a.cut + 0.05 or c.db > b.cut + 0.05):
			## The kerbs only meet further out than the arms were cut. Close the gap with plain asphalt and no pavement.
			inner = [a.kerb(a.cut, 1.0), b.kerb(b.cut, -1.0)]; c.pts = inner; c.outer = inner; j.corners.append(c); continue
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
		elif fposmod(b.ang - a.ang, TAU) > deg_to_rad(205.0):
			## Outside of a bend: run both kerbs on until they meet, or bevel when that is too far away.
			inner.append_array(_bend(j.pos, a.out, a.edge.half, b.out, b.edge.half))
			outer.append_array(_bend(j.pos, a.out, a.edge.half + a.edge.pavement, b.out, b.edge.half + b.edge.pavement))
		else:
			inner.append(j.pos + right(a.out) * a.edge.half); outer.append(j.pos + right(a.out) * (a.edge.half + a.edge.pavement))
		inner.append(b.kerb(b.cut, -1.0)); outer.append(b.kerb(b.cut, -1.0, b.edge.pavement))
		## Outward is away from the road: on the right of arm a. Fix the sign for the curved part.
		for k in range(1, inner.size() - 1):
			if (outer[k] - inner[k]).dot(inner[k] - j.pos) < 0.0: outer[k] = inner[k] * 2.0 - outer[k]
		c.pts = inner; c.outer = outer
		j.corners.append(c)

static func _bend(o: Vector2, da: Vector2, wa: float, db: Vector2, wb: float) -> PackedVector2Array:
	var p0 := o + right(da) * wa; var p1 := o + left(db) * wb
	var hit: Variant = Geometry2D.line_intersects_line(p0, da, p1, db)
	if hit != null and (hit as Vector2).distance_to(o) < 1.8 * maxf(wa, wb): return [p0.lerp(hit, 0.6), p1.lerp(hit, 0.6)]
	return [p0, p1]

func _dead_end(j: JNode) -> void:
	var a := j.arms[0]; var e := a.edge
	a.cut = minf(maxf(5.0, e.half), e.length * 0.42)
	if a.starts: e.cut_a = a.cut
	else: e.cut_b = a.cut
	j.reach = a.cut
	var r := right(a.out); var w := e.half + e.pavement; var back := -a.out * e.pavement
	j.corners.append({"i": 0, "j": 0, "corner": false, "pts": PackedVector2Array([a.kerb(a.cut, 1.0), j.pos + r * e.half, j.pos - r * e.half, a.kerb(a.cut, -1.0)]),
		"outer": PackedVector2Array([a.kerb(a.cut, 1.0, e.pavement), j.pos + r * w + back, j.pos - r * w + back, a.kerb(a.cut, -1.0, e.pavement)])})

## Distance from the nearest centreline minus that road's half width: negative on the road surface.
## Returns [clearance, Edge, station].
func clearance(p: Vector2, max_d: float = 30.0) -> Array:
	var best := [max_d, null, 0.0]
	var c := Vector2i((p / CELL).floor())
	var k := int(ceilf(max_d / CELL))
	for x in range(-k, k + 1):
		for y in range(-k, k + 1):
			for it: Array in _grid.get(c + Vector2i(x, y), []):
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
