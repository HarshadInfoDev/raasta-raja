class_name RoadMesher
extends RefCounted
## Road surfaces, junctions, paint, kerbs, pavements, medians and river edge from a RoadLayout.

const KERB_H := 0.15
const BASE_Y := -0.14            ## earth level behind the pavements
const PAINT_Y := 0.012
const BREAKER_H := 0.085
const WHITE := Color(0.80, 0.78, 0.72)
const YELLOW := Color(0.80, 0.60, 0.16)
var lay: RoadLayout
var ch: CityChunks
var rng: RandomNumberGenerator
var edges: Array[RoadLayout.Edge]      ## what this mesher draws; the layout may know more
var nodes: Array[RoadLayout.JNode] = []
var piece := false                     ## part of a streamed city: other pieces draw the neighbours
var median_spots: Array = []     ## [Vector2 position, Vector2 direction, kind] for lamps and plants

func _init(l: RoadLayout, c: CityChunks, r: RandomNumberGenerator) -> void:
	lay = l; ch = c; rng = r; edges = l.edges
	for n: String in l.nodes: nodes.append(l.nodes[n])

static func v3(p: Vector2, y: float = 0.0) -> Vector3: return Vector3(p.x, y, p.y)

func build() -> void:
	for e in edges:
		_surface(e)
		_marks(e)
		for side: float in [-1.0, 1.0]: _pavement_line(e, side)
		if e.median > 0.0: _median(e)
		_wear(e)
	for n in nodes: _junction(n)

func _up(b: MeshBuf, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, u0: Vector2, u1: Vector2, u2: Vector2, u3: Vector2, c0: Color, c1: Color, c2: Color, c3: Color) -> void:
	## Any winding in, facing up out.
	var i := b.c.size()
	if (p2 - p0).cross(p3 - p1).y < 0.0:
		b.quad(p3, p2, p1, p0, u3, u2, u1, u0, c3, c1); b.c[i + 1] = c2; b.c[i + 2] = c1; b.c[i + 3] = c0
	else:
		b.quad(p0, p1, p2, p3, u0, u1, u2, u3, c0, c2); b.c[i + 1] = c1; b.c[i + 2] = c2; b.c[i + 3] = c3

## Lane width and half median packed into one byte, so the shader can bleach the wheel tracks.
static func lane_code(e: RoadLayout.Edge) -> float:
	var w := clampi(roundi((e.lane_w - 2.6) * 10.0), 0, 15)
	return (w * 16 + (15 if e.one_way else clampi(roundi(e.median * 2.5), 0, 13))) / 255.0
const NO_LANES := 14.0 / 255.0

## A patch of surface sampled over station s and offset x (right of the centreline).
func _patch(e: RoadLayout.Edge, s0: float, s1: float, xs: PackedFloat32Array, rows: int, height: Callable) -> void:
	var prev: Array = []
	var code := lane_code(e)
	for r in rows + 1:
		var s := lerpf(s0, s1, float(r) / rows)
		var o := e.at(s); var d := e.dir(s); var rt := RoadLayout.right(d)
		var row: Array = []
		for x in xs:
			var h: Vector3 = height.call(s, x) if height.is_valid() else Vector3.ZERO     # y, pothole, breaker
			var edge := clampf(1.0 - (e.half - absf(x)) / 1.3, 0.0, 1.0)
			if e.median > 0.0: edge = maxf(edge, clampf(1.0 - (absf(x) - e.median * 0.5) / 0.7, 0.0, 1.0) * 0.8)
			row.append([v3(o + rt * x, h.x), Vector2(x, s), Color(edge, h.y, h.z, code)])
		if r > 0:
			var b := ch.f(o).asphalt
			for i in xs.size() - 1:
				var p: Array = prev[i]; var q: Array = prev[i + 1]; var t: Array = row[i + 1]; var u: Array = row[i]
				_up(b, p[0], q[0], t[0], u[0], p[1], q[1], t[1], u[1], p[2], q[2], t[2], u[2])
				if not piece or height.is_valid(): _up(ch.solid, p[0], q[0], t[0], u[0], p[1], q[1], t[1], u[1], p[2], q[2], t[2], u[2])
			if piece and not height.is_valid():
				var l := xs.size() - 1; var z := Color.BLACK
				_up(ch.solid, prev[0][0], prev[l][0], row[l][0], row[0][0], Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, z, z, z, z)
		prev = row

func _surface(e: RoadLayout.Edge) -> void:
	var r := e.info
	var h := e.half
	var xs: PackedFloat32Array = [-h, -h + 0.55, -h + 1.4, 0.0, h - 1.4, h - 0.55, h]
	if e.median > 0.0: xs = [-h, -h + 0.55, -h + 1.4, -e.median * 0.5 - 0.7, -e.median * 0.5 + 0.2, e.median * 0.5 - 0.2, e.median * 0.5 + 0.7, h - 1.4, h - 0.55, h]
	elif h < 3.2: xs = [-h, -h + 0.5, 0.0, h - 0.5, h]
	## Features split the strip into bands: [start, end, kind, data]
	var bands: Array = []
	for b: float in r.get("breakers", []): bands.append([b - e.road_s - 1.0, b - e.road_s + 1.0, "breaker", null])
	for p: Array in r.get("potholes", []): bands.append([p[0] - e.road_s - p[2] - 0.35, p[0] - e.road_s + p[2] + 0.35, "hole", p])
	bands.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var s := e.cut_a; var end := e.length - e.cut_b
	for b: Array in bands:
		if b[0] < s + 0.5 or b[1] > end - 0.5: continue
		_plain(e, s, b[0], xs)
		if b[2] == "breaker":
			var mid: float = (b[0] + b[1]) * 0.5
			_patch(e, b[0], b[1], xs, 10, func(q: float, _x: float) -> Vector3:
				var k := cos(clampf((q - mid) / 0.9, -1.0, 1.0) * PI * 0.5)
				return Vector3(BREAKER_H * k * k, 0.0, 1.0 if k > 0.02 else 0.0))
		else:
			var hx: float = b[3][1]; var hr: float = b[3][2]; var hs: float = b[3][0] - e.road_s
			var cols: PackedFloat32Array = []
			for x in xs:
				if x < hx - hr - 0.4: cols.append(x)
			for i in 9: cols.append(hx + (hr + 0.3) * (i / 4.0 - 1.0))
			for x in xs:
				if x > hx + hr + 0.4: cols.append(x)
			_patch(e, b[0], b[1], cols, 8, func(q: float, x: float) -> Vector3:
				var a := atan2(x - hx, q - hs)
				var d := Vector2(q - hs, x - hx).length() / (hr * (0.86 + 0.14 * sin(a * 3.0 + hs)))
				var k := smoothstep(1.0, 0.55, d)
				var rim := smoothstep(0.75, 1.0, d) * smoothstep(1.3, 1.0, d) * 0.015
				return Vector3(rim - 0.085 * k, smoothstep(1.15, 0.7, d), 0.0))
		s = b[1]
	_plain(e, s, end, xs)

func _plain(e: RoadLayout.Edge, s0: float, s1: float, xs: PackedFloat32Array) -> void:
	if s1 - s0 < 0.05: return
	## Follow the curve closely but save triangles on straights.
	var bend := absf(e.dir(s0).angle_to(e.dir(s1))) + absf(e.dir(s0).angle_to(e.dir((s0 + s1) * 0.5)))
	_patch(e, s0, s1, xs, maxi(1, int(ceilf((s1 - s0) / (3.0 if bend > 0.1 else 6.0)))), Callable())

# ---- kerbs and pavements ----

func _ribbon(inner: PackedVector2Array, outer: PackedVector2Array, painted: bool, start: float, back_wall: bool) -> void:
	var along := start
	for i in inner.size() - 1:
		var a := inner[i]; var b := inner[i + 1]; var ao := outer[i]; var bo := outer[i + 1]
		var l := a.distance_to(b)
		if l < 0.02 and ao.distance_to(bo) < 0.02: continue
		if piece and _blocked((a + b + ao + bo) * 0.25, (ao + bo) * 0.5): along += l; continue
		var to_road := v3(((a + b) - (ao + bo)).normalized())
		var ka := a + (ao - a).normalized() * 0.16; var kb := b + (bo - b).normalized() * 0.16
		var buf := ch.f((a + b) * 0.5).ground
		var lay_k := MeshBuf.KERB if painted else MeshBuf.CONCRETE
		var kc := MeshBuf.lay(Color(1, 1, 1) if painted else Color(1.1, 1.06, 0.98), lay_k)
		var t := 1.0 if painted else 3.0
		buf.quad_to(to_road, v3(a, -0.02), v3(b, -0.02), v3(b, KERB_H), v3(a, KERB_H), Vector2(along / t, 1.0), Vector2((along + l) / t, 1.0), Vector2((along + l) / t, 0.2), Vector2(along / t, 0.2), MeshBuf.shade(kc, 0.55), kc)
		_up(buf, v3(a, KERB_H), v3(b, KERB_H), v3(kb, KERB_H), v3(ka, KERB_H), Vector2(along / t, 0.2), Vector2((along + l) / t, 0.2), Vector2((along + l) / t, 0.0), Vector2(along / t, 0.0), kc, kc, kc, kc)
		var pc := MeshBuf.lay(Color(1, 1, 1), MeshBuf.PAVER)
		var pd := MeshBuf.lay(Color(0.60, 0.58, 0.55), MeshBuf.PAVER)
		_up(buf, v3(ka, KERB_H), v3(kb, KERB_H), v3(bo, KERB_H), v3(ao, KERB_H), ka * 0.5, kb * 0.5, bo * 0.5, ao * 0.5, pc, pc, pd, pd)
		_up(ch.solid, v3(a, KERB_H), v3(b, KERB_H), v3(bo, KERB_H), v3(ao, KERB_H), a, b, bo, ao, pc, pc, pc, pc)
		ch.solid.quad_to(to_road, v3(a, -0.02), v3(b, -0.02), v3(b, KERB_H), v3(a, KERB_H), a, b, b, a, pc, pc)
		if back_wall: buf.quad_to(-to_road, v3(ao, BASE_Y), v3(bo, BASE_Y), v3(bo, KERB_H), v3(ao, KERB_H), Vector2(along / 3.0, 0.1), Vector2((along + l) / 3.0, 0.1), Vector2((along + l) / 3.0, 0), Vector2(along / 3.0, 0), pd, pd)
		along += l

## In a real street plan pavements of sharp forks would run across the neighbour road. Those bits are left out.
func _blocked(m: Vector2, o: Vector2) -> bool:
	return lay.clearance(m, 6.0)[0] < -0.05 or lay.clearance(o, 6.0)[0] < -0.3

func _pavement_line(e: RoadLayout.Edge, side: float) -> void:
	var s0 := e.cut_a; var s1 := e.length - e.cut_b
	var n := maxi(1, int(ceilf((s1 - s0) / 4.0)))
	var a: PackedVector2Array = []; var b: PackedVector2Array = []
	for i in n + 1:
		var s := lerpf(s0, s1, float(i) / n)
		a.append(e.off(s, side * e.half)); b.append(e.off(s, side * (e.half + e.pavement)))
	_ribbon(a, b, e.median > 0.0, s0, true)

func _junction(j: RoadLayout.JNode) -> void:
	var ring: PackedVector2Array = []
	var kerbside: PackedFloat32Array = []
	for c in j.corners:
		var big: bool = j.arms[c.i].edge.median > 0.0 or j.arms[c.j].edge.median > 0.0
		_ribbon(c.pts, c.outer, big, 0.0, true)
		for k in c.pts.size(): ring.append(c.pts[k]); kerbside.append(1.0)
	var b := ch.f(j.pos).asphalt
	var n := ring.size()
	for i in n:
		var p := ring[i]; var q := ring[(i + 1) % n]
		if p.distance_to(q) < 0.01: continue
		## Dust only gathers along kerbs, not across the mouths of the arms.
		var mouth := false
		var acc := 0
		for c in j.corners:
			acc += c.pts.size()
			if i == acc - 1: mouth = true
		var pi := p + (j.pos - p).limit_length(1.6); var qi := q + (j.pos - q).limit_length(1.6)
		var cp := Color(0.0 if mouth else 0.8, 0, 0, NO_LANES); var c0 := Color(0, 0, 0, NO_LANES)
		if mouth:
			_up(b, v3(p), v3(q), v3(j.pos), v3(j.pos.lerp(p, 0.001)), p, q, j.pos, j.pos, c0, c0, c0, c0)
			_up(ch.solid, v3(p), v3(q), v3(j.pos), v3(j.pos.lerp(p, 0.001)), p, q, j.pos, j.pos, c0, c0, c0, c0)
		else:
			_up(b, v3(p), v3(q), v3(qi), v3(pi), p, q, qi, pi, cp, cp, c0, c0)
			_up(b, v3(pi), v3(qi), v3(j.pos), v3(j.pos.lerp(pi, 0.001)), pi, qi, j.pos, j.pos, c0, c0, c0, c0)
			_up(ch.solid, v3(p), v3(q), v3(j.pos), v3(j.pos.lerp(p, 0.001)), p, q, j.pos, j.pos, c0, c0, c0, c0)
	for i in j.arms.size(): _arm_marks(j, j.arms[i])

# ---- paint ----

func stripe(p: Vector2, q: Vector2, w: float, col: Color, y: float = PAINT_Y) -> void:
	var d := (q - p).normalized(); var r := RoadLayout.right(d) * w * 0.5
	var u := Vector2(10, 0)
	_up(ch.f((p + q) * 0.5).paint, v3(p - r, y), v3(p + r, y), v3(q + r, y), v3(q - r, y), u, u, u, u, col, col, col, col)

func _blob(p: Vector2, d: Vector2, hx: float, hy: float, col: Color, hard: bool, y: float = PAINT_Y - 0.004) -> void:
	var r := RoadLayout.right(d) * hx; var f := d * hy
	var o := Vector2(-10, 0) if hard else Vector2.ZERO
	_up(ch.f(p).paint, v3(p - r - f, y), v3(p + r - f, y), v3(p + r + f, y), v3(p - r + f, y), o + Vector2(-1, -1), o + Vector2(1, -1), o + Vector2(1, 1), o + Vector2(-1, 1), col, col, col, col)

func _dashes(e: RoadLayout.Edge, x: float, w: float, on: float, off: float, col: Color, a: float, b: float) -> void:
	var s := a
	while s < b - 0.5:
		var t := minf(s + on, b)
		var mid := (s + t) * 0.5
		var clear := true
		for br: float in e.info.get("breakers", []):
			if absf(br - e.road_s - mid) < on * 0.5 + 1.1: clear = false
		if clear: _line(e, s, t, x, w, col)
		s += on + off

## A painted line that follows the curve: neighbouring pieces share their corners, so no facets or gaps show.
func _line(e: RoadLayout.Edge, s0: float, s1: float, x: float, w: float, col: Color) -> void:
	var bend := absf(e.dir(s0).angle_to(e.dir(s1)))
	var n := maxi(1, int(ceilf((s1 - s0) / 0.9))) if bend > 0.012 else 1
	var u := Vector2(10, 0); var b := ch.f(e.at((s0 + s1) * 0.5)).paint
	var a0 := _smooth(e, s0, x - w * 0.5); var b0 := _smooth(e, s0, x + w * 0.5)
	for i in n:
		var t := lerpf(s0, s1, float(i + 1) / n); var a1 := _smooth(e, t, x - w * 0.5); var b1 := _smooth(e, t, x + w * 0.5)
		_up(b, v3(a0, PAINT_Y), v3(b0, PAINT_Y), v3(b1, PAINT_Y), v3(a1, PAINT_Y), u, u, u, u, col, col, col, col)
		a0 = a1; b0 = b1

## The centreline is made of 3 m chords; averaging a few of its points takes the corners out of thin lines.
func _smooth(e: RoadLayout.Edge, s: float, x: float) -> Vector2:
	var r := minf(2.0, minf(s, e.length - s))
	var p := Vector2.ZERO; var d := Vector2.ZERO
	for k: Array in [[-1.0, 1.0], [-0.5, 2.0], [0.0, 2.0], [0.5, 2.0], [1.0, 1.0]]: p += e.at(s + k[0] * r) * k[1]; d += e.dir(s + k[0] * r) * k[1]
	return p / 8.0 + RoadLayout.right(d.normalized()) * x

func _marks(e: RoadLayout.Edge) -> void:
	var ja: RoadLayout.JNode = lay.nodes[e.a]; var jb: RoadLayout.JNode = lay.nodes[e.b]
	var a := (e.cut_a + (7.0 if _zebra(ja) else 1.5)) if not ja.joint else 0.0; var b := e.length - ((e.cut_b + (7.0 if _zebra(jb) else 1.5)) if not jb.joint else 0.0)
	var w := WHITE; w.a = 0.86
	var y := YELLOW; y.a = 0.85
	var fade := WHITE; fade.a = 0.5
	match e.cls:
		_ when e.lanes >= 2:
			for side: float in [-1.0, 1.0]:
				var inner := e.median * 0.5
				_dashes(e, side * (inner + e.lane_w), 0.12, 3.0, 4.5, w, a, b)
				_dashes(e, side * (e.half - e.shoulder + 0.05), 0.12, 6.0, 0.0, w, a, b)
				if e.median > 0.0: _dashes(e, side * (inner + 0.22), 0.12, 6.0, 0.0, y, a, b)
				else: _dashes(e, side * 0.14, 0.11, 6.0, 0.0, y, a, b)
		_ when e.half > 4.6:
			_dashes(e, 0.0, 0.12, 3.0, 4.5, w, a, b)
			for side: float in [-1.0, 1.0]: _dashes(e, side * (e.half - e.shoulder + 0.05), 0.1, 6.0, 0.0, fade, a, b)
		_ when e.half > 3.6:
			_dashes(e, 0.0, 0.1, 2.0, 5.0, fade, a, b)

func _zebra(j: RoadLayout.JNode) -> bool:
	if j.signalled: return true
	if j.arms.size() < 3 or not j.median_open: return false
	for a in j.arms: if (lay.pack.road_classes[a.edge.cls].rank as int) < 3: return false
	return true

func _arm_marks(j: RoadLayout.JNode, a: RoadLayout.Arm) -> void:
	var e := a.edge
	var w := WHITE; w.a = 0.9
	if j.uturn or j.joint or j.arms.size() < 3: return
	var zebra := _zebra(j)
	if zebra:
		var x := -e.half + 0.5
		while x < e.half - 0.3:
			if absf(x) > e.median * 0.5 + 0.1 or e.median == 0.0:
				stripe(e.off(a.s(a.cut + 0.6), x), e.off(a.s(a.cut + 3.4), x), 0.45, w)
			x += 0.95
	## Stop line across the lanes that arrive here. Travel towards the node has its left on the arm's right.
	var stop := a.cut + (4.4 if zebra else 2.0)
	if e.half < 3.2 or (e.one_way and a.starts): return
	var side := 1.0 if a.starts else -1.0
	stripe(e.off(a.s(stop), side * (e.median * 0.5 + 0.2)), e.off(a.s(stop), side * (e.half - 0.3)), 0.35, w)
	if j.signalled:
		for i in e.lanes:
			var x := side * (e.median * 0.5 + (e.lanes - i - 0.5) * e.lane_w)
			_arrow(e.off(a.s(a.cut + 9.0), x), -e.dir(a.s(a.cut + 9.0)) * (1.0 if a.starts else -1.0), i == 0, i == e.lanes - 1)

func _arrow(p: Vector2, d: Vector2, to_left: bool, to_right: bool) -> void:
	var w := WHITE; w.a = 0.85
	stripe(p - d * 1.6, p + d * 0.9, 0.16, w)
	_head(p + d * 0.9, d, w)
	if to_left: stripe(p - d * 0.2, p + d * 0.35 + RoadLayout.left(d) * 0.55, 0.16, w); _head(p + d * 0.35 + RoadLayout.left(d) * 0.55, (d * 0.4 + RoadLayout.left(d)).normalized(), w)
	if to_right: stripe(p - d * 0.2, p + d * 0.35 + RoadLayout.right(d) * 0.55, 0.16, w); _head(p + d * 0.35 + RoadLayout.right(d) * 0.55, (d * 0.4 + RoadLayout.right(d)).normalized(), w)

func _head(p: Vector2, d: Vector2, col: Color) -> void:
	var r := RoadLayout.right(d) * 0.3; var u := Vector2(10, 0)
	_up(ch.f(p).paint, v3(p - r, PAINT_Y), v3(p + r, PAINT_Y), v3(p + d * 0.75 + r * 0.02, PAINT_Y), v3(p + d * 0.75, PAINT_Y), u, u, u, u, col, col, col, col)

## Tar patches, cable trenches, oil under parked spots, manholes: what keeps a real road from looking new.
func _wear(e: RoadLayout.Edge) -> void:
	var s := e.cut_a + 3.0
	while s < e.length - e.cut_b - 4.0:
		var x := rng.randf_range(-e.half + 0.8, e.half - 0.8)
		if e.median > 0.0 and absf(x) < e.median * 0.5 + 0.9: x = signf(x + 0.01) * (e.median * 0.5 + 2.0)
		var d := e.dir(s)
		var dark := rng.randf_range(0.10, 0.17)
		match rng.randi() % 7:
			0, 1: _blob(e.off(s, x), d, rng.randf_range(0.4, 1.3), rng.randf_range(0.7, 3.0), Color(dark, dark, dark * 0.95, 0.50), true)
			2: 
				var a := e.off(s, -e.half + 0.2); var b := e.off(s + rng.randf_range(-1.0, 1.0), e.half - 0.2)
				if e.median > 0.0: b = e.off(s, -e.median * 0.5 - 0.2)
				_blob((a + b) * 0.5, (b - a).normalized(), 0.32, a.distance_to(b) * 0.5, Color(dark, dark, dark, 0.45), true)
			3, 4: _blob(e.off(s, x), d, rng.randf_range(0.3, 0.8), rng.randf_range(0.4, 1.4), Color(0.05, 0.045, 0.04, 0.55), false)
			5: _blob(e.off(s, signf(x) * (e.half - 0.7)), d, rng.randf_range(0.6, 1.1), rng.randf_range(1.0, 4.0), Color(lay.pack.dust, 0.75), false)
			6: 
				var m := e.off(s, x)
				for q in 2: _blob(m, d.rotated(q * PI / 4), 0.31, 0.31, Color(0.20, 0.19, 0.18, 0.95), true, PAINT_Y - 0.001 * q)
		s += rng.randf_range(4.0, 13.0)

# ---- median ----

func _median(e: RoadLayout.Edge) -> void:
	var na: RoadLayout.JNode = lay.nodes[e.a]; var nb: RoadLayout.JNode = lay.nodes[e.b]
	var a := (e.cut_a + (4.6 if _zebra(na) else 0.5)) if na.median_open else 0.0
	var b := e.length - ((e.cut_b + (4.6 if _zebra(nb) else 0.5)) if nb.median_open else 0.0)
	var st: PackedFloat32Array = []
	if na.median_open: st.append_array([a, a + 0.15, a + 0.5, a + 1.1])
	else: st.append(a)
	var n := int((b - a - 2.2) / 4.0)
	for i in range(1, n): st.append(a + 1.1 + (b - a - 2.2) * i / n)
	if nb.median_open: st.append_array([b - 1.1, b - 0.5, b - 0.15, b])
	else: st.append(b)
	var hw := e.median * 0.5; var h := 0.24
	for i in st.size() - 1:
		var s0 := st[i]; var s1 := st[i + 1]
		var w0 := _nose(s0, a, b, hw, na.median_open, nb.median_open); var w1 := _nose(s1, a, b, hw, na.median_open, nb.median_open)
		var buf := ch.f(e.at(s0)).ground
		var k := MeshBuf.lay(Color.WHITE, MeshBuf.KERB); var soil := MeshBuf.lay(Color(0.80, 0.72, 0.62), MeshBuf.DIRT); var cc := MeshBuf.lay(Color(1.1, 1.05, 0.95), MeshBuf.CONCRETE)
		for side: float in [-1.0, 1.0]:
			var p := e.off(s0, side * w0); var q := e.off(s1, side * w1)
			var face := v3(e.off(s0, side) - e.at(s0))
			if absf(w1 - w0) > 0.05: face += v3(e.dir(s0)) * (-1.0 if w1 > w0 else 1.0)
			buf.quad_to(face, v3(p, -0.02), v3(q, -0.02), v3(q, h), v3(p, h), Vector2(s0, 1), Vector2(s1, 1), Vector2(s1, 0.05), Vector2(s0, 0.05), MeshBuf.shade(k, 0.55), k)
			ch.solid.quad_to(face, v3(p, -0.02), v3(q, -0.02), v3(q, h), v3(p, h), p, q, q, p, k, k)
			var pi := e.off(s0, side * maxf(w0 - 0.18, 0.0)); var qi := e.off(s1, side * maxf(w1 - 0.18, 0.0))
			_up(buf, v3(p, h), v3(q, h), v3(qi, h), v3(pi, h), Vector2(s0, 0) / 3.0, Vector2(s1, 0) / 3.0, Vector2(s1, 0.2) / 3.0, Vector2(s0, 0.2) / 3.0, cc, cc, cc, cc)
			_up(buf, v3(pi, h - 0.01), v3(qi, h - 0.01), v3(e.at(s1), h + 0.05), v3(e.at(s0), h + 0.05), pi / 3.0, qi / 3.0, e.at(s1) / 3.0, e.at(s0) / 3.0, soil, soil, soil, soil)
			_up(ch.solid, v3(p, h), v3(q, h), v3(e.at(s1), h), v3(e.at(s0), h), p, q, q, p, k, k, k, k)
	var s := a + 2.0
	while s < b - 1.5:
		median_spots.append([e.at(s), e.dir(s), "plant"]); s += rng.randf_range(1.2, 2.0)
	s = a + 6.0
	while s < b - 4.0:
		median_spots.append([e.at(s), e.dir(s), "lamp"]); s += 27.0

func _nose(s: float, a: float, b: float, hw: float, oa: bool, ob: bool) -> float:
	var d := 9.0
	if oa: d = minf(d, s - a)
	if ob: d = minf(d, b - s)
	return hw * sqrt(clampf(1.0 - pow(1.0 - clampf(d / 1.1, 0.0, 1.0), 2.0), 0.02, 1.0))

# ---- river and base ground ----

func land() -> void:
	var r := lay.pack.river
	var g := lay.bounds.grow(260.0)
	var soil := MeshBuf.lay(Color.WHITE, MeshBuf.DIRT)
	if r.is_empty():
		var b := ch.f(g.get_center()).ground
		_up(b, v3(g.position, BASE_Y), v3(Vector2(g.end.x, g.position.y), BASE_Y), v3(g.end, BASE_Y), v3(Vector2(g.position.x, g.end.y), BASE_Y), g.position / 3.0, Vector2(g.end.x, g.position.y) / 3.0, g.end / 3.0, Vector2(g.position.x, g.end.y) / 3.0, soil, soil, soil, soil)
		return
	var bank: PackedVector2Array = r.bank
	var wd: Vector2 = r.water_dir
	for i in bank.size() - 1:
		var p := bank[i]; var q := bank[i + 1]
		var pp := p - wd * 520.0; var qq := q - wd * 520.0
		_up(ch.f(p - wd * 200.0).ground, v3(p, BASE_Y), v3(q, BASE_Y), v3(qq, BASE_Y), v3(pp, BASE_Y), p / 3.0, q / 3.0, qq / 3.0, pp / 3.0, soil, soil, soil, soil)
	_river_edge(bank, wd, r.water_y)

## Earth, water, embankments and bridge sides for one square piece of an imported city.
func land_piece(rect: Rect2, net: RoadNet, water_y: float) -> void:
	var soil := MeshBuf.lay(Color.WHITE, MeshBuf.DIRT); var c := ch.f(rect.get_center()); var near: Array[PackedVector2Array] = []
	for w in net.water: if Geometry2D.intersect_polygons(_square(rect), w).size() > 0: near.append(w)
	if near.is_empty(): _fill(c.ground, _square(rect), BASE_Y, soil); return
	## Small cells, so that a pond never lies wholly inside one: polygons with holes cannot be triangulated.
	var k := rect.size / 5.0
	for x in 5:
		for y in 5:
			var land_: Array[PackedVector2Array] = [_square(Rect2(rect.position + k * Vector2(x, y), k))]
			for w in near:
				for q in Geometry2D.intersect_polygons(land_[0] if land_.size() == 1 else _square(Rect2(rect.position + k * Vector2(x, y), k)), w): _fill(c.water, q, water_y, soil)
				var next: Array[PackedVector2Array] = []
				for g in land_: next.append_array(Geometry2D.clip_polygons(g, w))
				land_ = next
				if land_.is_empty(): break
			for g in land_: _fill(c.ground, g, BASE_Y, soil)
	for w in near:
		var n := w.size()
		for i in n:
			var hit := _inside(rect, w[i], w[(i + 1) % n])
			if hit.size() == 2: _bank(hit[0], hit[1], w, water_y)

static func _square(r: Rect2) -> PackedVector2Array:
	return [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]

func _fill(b: MeshBuf, poly: PackedVector2Array, y: float, k: Color) -> void:
	var t := Geometry2D.triangulate_polygon(poly)
	for i in range(0, t.size(), 3):
		var p := poly[t[i]]; var q := poly[t[i + 1]]; var r := poly[t[i + 2]]
		_up(b, v3(p, y), v3(q, y), v3(r, y), v3(r, y), p / 3.0, q / 3.0, r / 3.0, r / 3.0, k, k, k, k)

static func _inside(r: Rect2, a: Vector2, b: Vector2) -> PackedVector2Array:
	var t0 := 0.0; var t1 := 1.0; var d := b - a
	for k: Array in [[-d.x, a.x - r.position.x], [d.x, r.end.x - a.x], [-d.y, a.y - r.position.y], [d.y, r.end.y - a.y]]:
		if absf(k[0]) < 1e-6:
			if k[1] < 0.0: return []
		elif k[0] < 0.0: t0 = maxf(t0, k[1] / k[0])
		else: t1 = minf(t1, k[1] / k[0])
	return [a + d * t0, a + d * t1] if t1 - t0 > 1e-4 else []

func _bank(a: Vector2, b: Vector2, w: PackedVector2Array, wy: float) -> void:
	var l := a.distance_to(b); var d := (b - a) / maxf(l, 0.001); var out := RoadLayout.right(d)
	if Geometry2D.is_point_in_polygon((a + b) * 0.5 + out * 0.4, w): out = -out       # out points to the land
	var st := MeshBuf.lay(Color.WHITE, MeshBuf.STONE); var cc := MeshBuf.lay(Color(1.12, 1.08, 1.0), MeshBuf.CONCRETE); var n := maxi(1, int(l / 5.0))
	for i in n:
		var p := a.lerp(b, float(i) / n); var q := a.lerp(b, float(i + 1) / n); var m := (p + q) * 0.5
		var g := ch.f(m).ground; var u0 := i * l / n / 2.4; var u1 := (i + 1) * l / n / 2.4; var under: bool = lay.clearance(m, 6.0)[0] < 2.6
		var top := BASE_Y if under else 0.55
		g.quad_to(-v3(out), v3(p, wy - 0.6), v3(q, wy - 0.6), v3(q, top), v3(p, top), Vector2(u0, 1.6), Vector2(u1, 1.6), Vector2(u1, 0), Vector2(u0, 0), MeshBuf.shade(st, 0.5), st)
		if under: continue
		var i0 := p + out * 0.3; var i1 := q + out * 0.3
		g.quad_to(v3(out), v3(i0, BASE_Y), v3(i1, BASE_Y), v3(i1, top), v3(i0, top), Vector2(u0, 0.2), Vector2(u1, 0.2), Vector2(u1, 0), Vector2(u0, 0), MeshBuf.shade(cc, 0.6), cc)
		_up(g, v3(p, top), v3(q, top), v3(i1, top), v3(i0, top), Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 0.1), Vector2(u0, 0.1), cc, cc, cc, cc)
		var dx := v3(d); ch.blocks.append([Transform3D(Basis(dx, Vector3.UP, dx.cross(Vector3.UP)), v3(m + out * 0.15, 0.6)), Vector3(l / n + 0.05, 3.0, 0.35)])

## Deck sides and parapets where a street crosses water.
func bridges() -> void:
	for e in edges:
		if not e.bridge: continue
		var n := maxi(1, int(e.length / 5.0)); var cc := MeshBuf.lay(Color(1.05, 1.02, 0.96), MeshBuf.CONCRETE); var w := e.half + e.pavement
		for side: float in [-1.0, 1.0]:
			for i in n:
				var s0 := e.length * i / n; var s1 := e.length * (i + 1) / n
				var p := e.off(s0, side * w); var q := e.off(s1, side * w); var ip := e.off(s0, side * (w - 0.25)); var iq := e.off(s1, side * (w - 0.25)); var o := v3(e.off(s0, side) - e.at(s0)); var g := ch.f(p).ground
				g.quad_to(o, v3(p, -1.3), v3(q, -1.3), v3(q, 1.05), v3(p, 1.05), Vector2(s0, 2.3) / 3.0, Vector2(s1, 2.3) / 3.0, Vector2(s1, 0) / 3.0, Vector2(s0, 0) / 3.0, MeshBuf.shade(cc, 0.6), cc)
				g.quad_to(-o, v3(ip, KERB_H), v3(iq, KERB_H), v3(iq, 1.05), v3(ip, 1.05), Vector2(s0, 0.9) / 3.0, Vector2(s1, 0.9) / 3.0, Vector2(s1, 0) / 3.0, Vector2(s0, 0) / 3.0, MeshBuf.shade(cc, 0.6), cc)
				_up(g, v3(p, 1.05), v3(q, 1.05), v3(iq, 1.05), v3(ip, 1.05), Vector2.ZERO, Vector2(1, 0), Vector2(1, 0.1), Vector2(0, 0.1), cc, cc, cc, cc)
				var d := v3((q - p).normalized()); ch.blocks.append([Transform3D(Basis(d, Vector3.UP, d.cross(Vector3.UP)), v3((p + ip + q + iq) * 0.25, 0.9)), Vector3(p.distance_to(q) + 0.05, 1.9, 0.25)])
				if i % 5 == 2 and side > 0.0:
					var c := e.at(s0); var x := v3(RoadLayout.right(e.dir(s0))); var t := Transform3D(Basis(x, Vector3.UP, x.cross(Vector3.UP)), v3(c)); var pier := MeshBuf.new()
					pier.box(Vector3(-w * 0.7, -6.0, -0.7), Vector3(w * 0.7, -1.2, 0.7), Color(0.9, 0.88, 0.82), MeshBuf.CONCRETE, "ud"); g.add(pier, t)

func bank_x(bank: PackedVector2Array, wd: Vector2, p: Vector2) -> Vector2:
	## Where the line from p towards the water meets the bank.
	for i in bank.size() - 1:
		var hit: Variant = Geometry2D.segment_intersects_segment(p, p + wd * 60.0, bank[i], bank[i + 1])
		if hit != null: return hit
	return p

func _river_edge(bank: PackedVector2Array, wd: Vector2, wy: float) -> void:
	var pc := MeshBuf.lay(Color(1.08, 1.03, 0.96), MeshBuf.PAVER)
	## Paved promenade from the pavement's outer line to the bank, wherever a road runs beside the water.
	for e in lay.edges:
		var side := signf(RoadLayout.right(e.dir(e.length * 0.5)).dot(wd))
		if absf(RoadLayout.right(e.dir(e.length * 0.5)).dot(wd)) < 0.7: continue
		var prev: Array = []
		var n := maxi(1, int(e.length / 6.0))
		for i in n + 1:
			var p := e.off(e.length * i / n, side * (e.half + e.pavement - 0.02))
			var q := bank_x(bank, wd, p)
			if q == p or p.distance_to(q) > 34.0: prev = []; continue
			if not prev.is_empty():
				_up(ch.f(p).ground, v3(prev[0], KERB_H - 0.005), v3(p, KERB_H - 0.005), v3(q, KERB_H - 0.005), v3(prev[1], KERB_H - 0.005), prev[0] * 0.5, p * 0.5, q * 0.5, (prev[1] as Vector2) * 0.5, pc, pc, pc, pc)
				_up(ch.solid, v3(prev[0], KERB_H), v3(p, KERB_H), v3(q, KERB_H), v3(prev[1], KERB_H), p, q, q, p, pc, pc, pc, pc)
			prev = [p, q]
	## Embankment wall, low parapet and steel railing.
	for i in bank.size() - 1:
		var l := bank[i].distance_to(bank[i + 1]); var n := maxi(1, int(roundf(l / 4.0)))
		for k in n:
			var p := bank[i].lerp(bank[i + 1], float(k) / n); var q := bank[i].lerp(bank[i + 1], float(k + 1) / n)
			var m := (p + q) * 0.5
			var st := MeshBuf.lay(Color.WHITE, MeshBuf.STONE); var cc := MeshBuf.lay(Color(1.12, 1.08, 1.0), MeshBuf.CONCRETE)
			var u0 := k * l / n / 2.4; var u1 := (k + 1) * l / n / 2.4
			ch.f(m).ground.quad_to(v3(wd), v3(p, wy - 0.6), v3(q, wy - 0.6), v3(q, 0.45), v3(p, 0.45), Vector2(u0, 1.6), Vector2(u1, 1.6), Vector2(u1, 0), Vector2(u0, 0), MeshBuf.shade(st, 0.5), st)
			var wi := -wd * 0.28
			ch.f(m).ground.quad_to(v3(-wd), v3(p + wi, 0.0), v3(q + wi, 0.0), v3(q + wi, 0.45), v3(p + wi, 0.45), Vector2(u0, 0.2), Vector2(u1, 0.2), Vector2(u1, 0), Vector2(u0, 0), MeshBuf.shade(cc, 0.75), cc)
			_up(ch.f(m).ground, v3(p, 0.45), v3(q, 0.45), v3(q + wi, 0.45), v3(p + wi, 0.45), Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 0.1), Vector2(u0, 0.1), cc, cc, cc, cc)
			var pr := p + wi * 0.5; var qr := q + wi * 0.5; var ln := pr.distance_to(qr)
			var white := Color(0.62, 0.66, 0.66, 0.0); var d2 := v3((qr - pr).normalized())
			ch.f(m).leaf.quad_to(v3(-wd), v3(pr, 0.45), v3(qr, 0.45), v3(qr, 1.25), v3(pr, 1.25), Vector2(0, 0.7493), Vector2(roundf(ln / 1.0) * 0.0 + 0.25, 0.7493), Vector2(0.25, 0.5007), Vector2(0, 0.5007), white, white)
			ch.nr(m).city.box(Vector3(-0.05, 0.45, -0.05), Vector3(0.05, 1.34, 0.05), Color(0.45, 0.5, 0.5), MeshBuf.PLAIN)
			_move_last(ch.nr(m).city, 5, Transform3D(Basis(d2, Vector3.UP, d2.cross(Vector3.UP)), v3(pr)))
			ch.blocks.append([Transform3D(Basis(d2, Vector3.UP, d2.cross(Vector3.UP)), v3(m + wi * 0.5, 1.4)), Vector3(l / n + 0.1, 3.6, 0.3)])

## Applies a transform to the last `q` quads plus the box bottom that box() also writes.
func _move_last(b: MeshBuf, _q: int, t: Transform3D) -> void:
	var from := b.v.size() - 24
	for i in range(from, b.v.size()):
		b.v[i] = t * b.v[i]; b.n[i] = t.basis * b.n[i]
