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
const LATE_SEED := 90210
var late_spots: Array = []       ## per level of late roads: the same as median_spots
var median_spots: Array = []     ## [Vector2 position, Vector2 direction, kind] for lamps and plants

func _init(l: RoadLayout, c: CityChunks, r: RandomNumberGenerator) -> void:
	lay = l; ch = c; rng = r

static func v3(p: Vector2, y: float = 0.0) -> Vector3: return Vector3(p.x, y, p.y)
## The same, on top of a bridge where there is one.
func on(p: Vector2, y: float = 0.0) -> Vector3: return Vector3(p.x, y + lay.lift(p), p.y)

## plans[0] is the plan without late roads, plans[1] with the first ones added, and so on. Random numbers are drawn in
## its order, then from an own stream for every level, so that everything after this step falls where it always did.
func build(plans: Array[RoadLayout]) -> void:
	var old := plans[0]
	for e in lay.edges:
		_surface(e)
		_marks(e)
		for side: float in [-1.0, 1.0]: _pavement_line(e, side)
		if e.median > 0.0: _median(e)
	for e in old.edges:
		if e.median > 0.0: _median_things(old, e)
		_wear(e)
	var own := rng; var first := median_spots.size()
	for level in range(1, plans.size()):
		rng = RandomNumberGenerator.new(); rng.seed = LATE_SEED + level - 1
		for e in plans[level].edges:
			if e.late != level or e.deck: continue
			if e.median > 0.0: _median_things(plans[level], e)
			_wear(e)
		late_spots.append(median_spots.slice(first)); median_spots.resize(first)
	rng = own
	for n: String in lay.nodes: _junction(lay.nodes[n])

## Where the planted median starts and ends.
func _median_ends(l: RoadLayout, e: RoadLayout.Edge) -> Array[float]:
	var na: RoadLayout.JNode = l.nodes[e.a]; var nb: RoadLayout.JNode = l.nodes[e.b]
	return [(e.cut_a + (4.6 if _zebra(na) else 0.5)) if na.median_open else 0.0, e.length - ((e.cut_b + (4.6 if _zebra(nb) else 0.5)) if nb.median_open else 0.0)]

func _median_things(l: RoadLayout, e: RoadLayout.Edge) -> void:
	var ab := _median_ends(l, e); var s := ab[0] + 2.0
	while s < ab[1] - 1.5:
		median_spots.append([e.at(s), e.dir(s), "plant"]); s += rng.randf_range(1.2, 2.0)
	s = ab[0] + 6.0
	while s < ab[1] - 4.0:
		median_spots.append([e.at(s), e.dir(s), "lamp"]); s += 27.0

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
			row.append([on(o + rt * x, h.x), Vector2(x, s), Color(edge, h.y, h.z, code)])
		if r > 0:
			var b := ch.f(o).asphalt
			for i in xs.size() - 1:
				var p: Array = prev[i]; var q: Array = prev[i + 1]; var t: Array = row[i + 1]; var u: Array = row[i]
				_up(b, p[0], q[0], t[0], u[0], p[1], q[1], t[1], u[1], p[2], q[2], t[2], u[2])
				_up(ch.solid, p[0], q[0], t[0], u[0], p[1], q[1], t[1], u[1], p[2], q[2], t[2], u[2])
		prev = row

func _surface(e: RoadLayout.Edge) -> void:
	var r: Dictionary = lay.pack.roads[e.road]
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
	_patch(e, s0, s1, xs, maxi(1, int(ceilf((s1 - s0) / (2.0 if e.deck else (3.0 if bend > 0.1 else 6.0))))), Callable())

# ---- kerbs and pavements ----

func _ribbon(inner: PackedVector2Array, outer: PackedVector2Array, painted: bool, start: float, back_wall: bool) -> void:
	var along := start
	for i in inner.size() - 1:
		var a := inner[i]; var b := inner[i + 1]; var ao := outer[i]; var bo := outer[i + 1]
		var l := a.distance_to(b)
		if l < 0.02 and ao.distance_to(bo) < 0.02: continue
		var to_road := v3(((a + b) - (ao + bo)).normalized())
		var ka := a + (ao - a).normalized() * 0.16; var kb := b + (bo - b).normalized() * 0.16
		var buf := ch.f((a + b) * 0.5).ground
		var lay_k := MeshBuf.KERB if painted else MeshBuf.CONCRETE
		var kc := MeshBuf.lay(Color(1, 1, 1) if painted else Color(1.1, 1.06, 0.98), lay_k)
		var t := 1.0 if painted else 3.0
		buf.quad_to(to_road, on(a, -0.02), on(b, -0.02), on(b, KERB_H), on(a, KERB_H), Vector2(along / t, 1.0), Vector2((along + l) / t, 1.0), Vector2((along + l) / t, 0.2), Vector2(along / t, 0.2), MeshBuf.shade(kc, 0.55), kc)
		_up(buf, on(a, KERB_H), on(b, KERB_H), on(kb, KERB_H), on(ka, KERB_H), Vector2(along / t, 0.2), Vector2((along + l) / t, 0.2), Vector2((along + l) / t, 0.0), Vector2(along / t, 0.0), kc, kc, kc, kc)
		var pc := MeshBuf.lay(Color(1, 1, 1), MeshBuf.PAVER)
		var pd := MeshBuf.lay(Color(0.60, 0.58, 0.55), MeshBuf.PAVER)
		_up(buf, on(ka, KERB_H), on(kb, KERB_H), on(bo, KERB_H), on(ao, KERB_H), ka * 0.5, kb * 0.5, bo * 0.5, ao * 0.5, pc, pc, pd, pd)
		_up(ch.solid, on(a, KERB_H), on(b, KERB_H), on(bo, KERB_H), on(ao, KERB_H), a, b, bo, ao, pc, pc, pc, pc)
		ch.solid.quad_to(to_road, on(a, -0.02), on(b, -0.02), on(b, KERB_H), on(a, KERB_H), a, b, b, a, pc, pc)
		if back_wall: buf.quad_to(-to_road, on(ao, BASE_Y), on(bo, BASE_Y), on(bo, KERB_H), on(ao, KERB_H), Vector2(along / 3.0, 0.1), Vector2((along + l) / 3.0, 0.1), Vector2((along + l) / 3.0, 0), Vector2(along / 3.0, 0), pd, pd)
		along += l

func _pavement_line(e: RoadLayout.Edge, side: float) -> void:
	var s0 := e.cut_a; var s1 := e.length - e.cut_b
	var n := maxi(1, int(ceilf((s1 - s0) / (2.0 if e.deck else 4.0))))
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
			_up(b, on(p), on(q), on(j.pos), on(j.pos.lerp(p, 0.001)), p, q, j.pos, j.pos, c0, c0, c0, c0)
			_up(ch.solid, on(p), on(q), on(j.pos), on(j.pos.lerp(p, 0.001)), p, q, j.pos, j.pos, c0, c0, c0, c0)
		else:
			_up(b, on(p), on(q), on(qi), on(pi), p, q, qi, pi, cp, cp, c0, c0)
			_up(b, on(pi), on(qi), on(j.pos), on(j.pos.lerp(pi, 0.001)), pi, qi, j.pos, j.pos, c0, c0, c0, c0)
			_up(ch.solid, on(p), on(q), on(j.pos), on(j.pos.lerp(p, 0.001)), p, q, j.pos, j.pos, c0, c0, c0, c0)
	for i in j.arms.size(): _arm_marks(j, j.arms[i])

# ---- paint ----

func stripe(p: Vector2, q: Vector2, w: float, col: Color, y: float = PAINT_Y) -> void:
	var d := (q - p).normalized(); var r := RoadLayout.right(d) * w * 0.5
	var u := Vector2(10, 0)
	_up(ch.f((p + q) * 0.5).paint, on(p - r, y), on(p + r, y), on(q + r, y), on(q - r, y), u, u, u, u, col, col, col, col)

func _blob(p: Vector2, d: Vector2, hx: float, hy: float, col: Color, hard: bool, y: float = PAINT_Y - 0.004) -> void:
	var r := RoadLayout.right(d) * hx; var f := d * hy
	var o := Vector2(-10, 0) if hard else Vector2.ZERO
	_up(ch.f(p).paint, on(p - r - f, y), on(p + r - f, y), on(p + r + f, y), on(p - r + f, y), o + Vector2(-1, -1), o + Vector2(1, -1), o + Vector2(1, 1), o + Vector2(-1, 1), col, col, col, col)

func _dashes(e: RoadLayout.Edge, x: float, w: float, on: float, off: float, col: Color, a: float, b: float) -> void:
	var s := a
	while s < b - 0.5:
		var t := minf(s + on, b)
		var mid := (s + t) * 0.5
		var clear := true
		for br: float in lay.pack.roads[e.road].get("breakers", []):
			if absf(br - e.road_s - mid) < on * 0.5 + 1.1: clear = false
		if clear: _line(e, s, t, x, w, col)
		s += on + off

## A painted line that follows the curve: neighbouring pieces share their corners, so no facets or gaps show.
func _line(e: RoadLayout.Edge, s0: float, s1: float, x: float, w: float, col: Color) -> void:
	var bend := absf(e.dir(s0).angle_to(e.dir(s1)))
	var n := maxi(1, int(ceilf((s1 - s0) / 0.9))) if bend > 0.012 or e.deck else 1
	var u := Vector2(10, 0); var b := ch.f(e.at((s0 + s1) * 0.5)).paint
	var a0 := _smooth(e, s0, x - w * 0.5); var b0 := _smooth(e, s0, x + w * 0.5)
	for i in n:
		var t := lerpf(s0, s1, float(i + 1) / n); var a1 := _smooth(e, t, x - w * 0.5); var b1 := _smooth(e, t, x + w * 0.5)
		_up(b, on(a0, PAINT_Y), on(b0, PAINT_Y), on(b1, PAINT_Y), on(a1, PAINT_Y), u, u, u, u, col, col, col, col)
		a0 = a1; b0 = b1

## The centreline is made of 3 m chords; averaging a few of its points takes the corners out of thin lines.
func _smooth(e: RoadLayout.Edge, s: float, x: float) -> Vector2:
	var r := minf(2.0, minf(s, e.length - s))
	var p := Vector2.ZERO; var d := Vector2.ZERO
	for k: Array in [[-1.0, 1.0], [-0.5, 2.0], [0.0, 2.0], [0.5, 2.0], [1.0, 1.0]]: p += e.at(s + k[0] * r) * k[1]; d += e.dir(s + k[0] * r) * k[1]
	return p / 8.0 + RoadLayout.right(d.normalized()) * x

func _marks(e: RoadLayout.Edge) -> void:
	var a := e.cut_a + (7.0 if _zebra(lay.nodes[e.a]) else 1.5); var b := e.length - e.cut_b - (7.0 if _zebra(lay.nodes[e.b]) else 1.5)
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
	if j.uturn: return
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
	_up(ch.f(p).paint, on(p - r, PAINT_Y), on(p + r, PAINT_Y), on(p + d * 0.75 + r * 0.02, PAINT_Y), on(p + d * 0.75, PAINT_Y), u, u, u, u, col, col, col, col)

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
	var ab := _median_ends(lay, e); var a := ab[0]; var b := ab[1]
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
			buf.quad_to(face, on(p, -0.02), on(q, -0.02), on(q, h), on(p, h), Vector2(s0, 1), Vector2(s1, 1), Vector2(s1, 0.05), Vector2(s0, 0.05), MeshBuf.shade(k, 0.55), k)
			ch.solid.quad_to(face, on(p, -0.02), on(q, -0.02), on(q, h), on(p, h), p, q, q, p, k, k)
			var pi := e.off(s0, side * maxf(w0 - 0.18, 0.0)); var qi := e.off(s1, side * maxf(w1 - 0.18, 0.0))
			_up(buf, on(p, h), on(q, h), on(qi, h), on(pi, h), Vector2(s0, 0) / 3.0, Vector2(s1, 0) / 3.0, Vector2(s1, 0.2) / 3.0, Vector2(s0, 0.2) / 3.0, cc, cc, cc, cc)
			_up(buf, on(pi, h - 0.01), on(qi, h - 0.01), on(e.at(s1), h + 0.05), on(e.at(s0), h + 0.05), pi / 3.0, qi / 3.0, e.at(s1) / 3.0, e.at(s0) / 3.0, soil, soil, soil, soil)
			_up(ch.solid, on(p, h), on(q, h), on(e.at(s1), h), on(e.at(s0), h), p, q, q, p, k, k, k, k)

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
	if r.get("far_land", false):
		## Firm ground on the other side too. Its water line is straight.
		var w := far_line(r); var along := (w[1] - w[0]).normalized(); var p := w[0]; var q := w[1]
		var deep := 420.0
		for c: Vector2 in [lay.bounds.position, lay.bounds.end, Vector2(lay.bounds.end.x, lay.bounds.position.y), Vector2(lay.bounds.position.x, lay.bounds.end.y)]: deep = maxf(deep, (c - w[0]).dot(wd.normalized()) + 260.0)
		for k in 8:
			var a := p.lerp(q, k / 8.0); var b := p.lerp(q, (k + 1) / 8.0); var d := wd.normalized() * deep
			_up(ch.f((a + b) * 0.5 + wd * 20.0).ground, v3(a, BASE_Y), v3(b, BASE_Y), v3(b + d, BASE_Y), v3(a + d, BASE_Y), a / 3.0, b / 3.0, (b + d) / 3.0, (a + d) / 3.0, soil, soil, soil, soil)
	_river_edge(bank, wd, r.water_y)

## The wall on the far side: its two ends.
static func far_line(r: Dictionary) -> PackedVector2Array:
	var bank: PackedVector2Array = r.bank; var along := (bank[-1] - bank[0]).normalized(); var mid := (bank[0] + bank[-1]) * 0.5 + (r.water_dir as Vector2) * float(r.far)
	return PackedVector2Array([mid - along * 640.0, mid + along * 640.0])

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
	railing(bank, wd, wy)

## Embankment wall, low parapet and steel railing. wd points to the water.
func railing(bank: PackedVector2Array, wd: Vector2, wy: float) -> void:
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
			## Low under a bridge, or it would stand across the road up there.
			var low := lay.lift(p) + lay.lift(m) + lay.lift(q) > 0.0
			ch.blocks.append([Transform3D(Basis(d2, Vector3.UP, d2.cross(Vector3.UP)), v3(m + wi * 0.5, 1.4 if not low else 0.2)), Vector3(l / n + 0.1, 3.6 if not low else 1.2, 0.3)])

## Applies a transform to the last `q` quads plus the box bottom that box() also writes.
func _move_last(b: MeshBuf, _q: int, t: Transform3D) -> void:
	var from := b.v.size() - 24
	for i in range(from, b.v.size()):
		b.v[i] = t * b.v[i]; b.n[i] = t.basis * b.n[i]
