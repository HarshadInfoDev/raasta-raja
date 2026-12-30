class_name CrowdPaths
extends RefCounted
## Where people can walk. Every pavement is joined through its corners into closed walkways and cut into stations
## half a metre apart. Each station knows, in steps of 10 cm from the kerb to the wall, which places are free of
## poles, trees, parked bikes and stalls, and which of those lead on in both directions. Reads the finished
## district and changes nothing in it.

const STEP := 0.5                ## metres between stations, along the kerb
const LAT0 := 0.25               ## metres from the kerb of the first place
const LAT := 0.10                ## and between places
const BODY := 0.22               ## what a person needs on each side
const SLIP := 3                  ## places to the side that one station forward allows
const CELL := 4.0
const ZEBRA := 2.0               ## metres from the junction mouth to the middle of the painted crossing

const PULL := {"market": 3.0, "bazaar": 2.6, "avenue": 2.0, "galli": 1.6, "main": 2.0, "cross": 1.8, "lane": 1.6, "pol": 1.4}

enum Kind {SHOP, PHONE, TALK, BUS, TEA}

class Way:
	var first: int               ## index of its first station
	var count: int
	var length: float
	var side: float              ## +1 when the kerb-to-wall direction is on the left of somebody walking forwards
class Run:
	var way: Way
	var a: int                   ## first station, counted inside the way
	var count: int
	var closed: bool             ## goes right round the block
	var narrow: bool             ## mostly too narrow for two people to pass
	var weight: float            ## how much it attracts people
	var spots: Array[Spot] = []
class Spot:
	var kind: int
	var run: Run
	var s: float
	var lat: float
	var places: Array[Vector3] = []     ## s, lat, yaw for each person
	var used: bool = false
class Crossing:
	var node: RoadLayout.JNode
	var arm: int
	var edge: RoadLayout.Edge
	var starts: bool
	var mid: Vector2             ## middle of the painted crossing
	var along: Vector2           ## unit vector across the road, from side 0 to side 1
	var half: float
	var way: Array[Way] = [null, null]      ## side 0 is where traffic arrives (its left kerb), side 1 the other
	var at: PackedFloat32Array = [0.0, 0.0] ## station in metres on each side
	var waiting: PackedInt32Array = [0, 0]

var ways: Array[Way] = []
var runs: Array[Run] = []
var crossings: Array[Crossing] = []
var p: PackedVector2Array = []       ## kerb point of each station
var n: PackedVector2Array = []       ## unit vector from the kerb to the wall
var t: PackedVector2Array = []       ## unit vector forwards
var width: PackedFloat32Array = []
var pull: PackedFloat32Array = []    ## how many people this street attracts
var bend: PackedFloat32Array = []    ## how much longer one metre along the kerb gets per metre away from it
var free: PackedInt64Array = []      ## places with nothing solid on them
var valid: PackedInt64Array = []     ## free places that lead on both ways, without those kept for standing people
var run_of: PackedInt32Array = []
var cross_at: Dictionary = {}        ## station -> [Crossing, side]
var _hash: Dictionary = {}
var _w: CityWorld
var _rng := RandomNumberGenerator.new()

func _init(w: CityWorld, seed: int) -> void:
	_w = w; _rng.seed = seed
	_trace()
	for i in p.size():
		var c := Vector2i((p[i] / CELL).floor())
		if not _hash.has(c): _hash[c] = PackedInt32Array()
		_hash[c].append(i)
		var g := Vector2i((p[i] / 64.0).floor()); _count[g] = int(_count.get(g, 0)) + 1
	_obstacles()
	_connect_runs()
	_make_crossings()
	_make_spots()
	_connect_runs()
	for r in runs: r.spots.clear()
	for s in _spots:
		var i := index(s.run.way, s.s)
		if run_of[i] >= 0: s.run = runs[run_of[i]]; s.run.spots.append(s)

var first_stations := 0.0           ## how many of them the first plan of the town has
var _count: Dictionary = {}         ## stations per 64 m square

func stations_near(c: Vector2, r: float) -> int:
	var o := 0; var a := Vector2i(((c - Vector2(r, r)) / 64.0).floor()); var b := Vector2i(((c + Vector2(r, r)) / 64.0).floor())
	for x in range(a.x, b.x + 1): for y in range(a.y, b.y + 1): o += int(_count.get(Vector2i(x, y), 0))
	return o
## Some station within r of c, or -1.
func any_near(c: Vector2, r: float, rng: RandomNumberGenerator) -> int:
	var l := _around(c, r)
	return l[rng.randi() % l.size()] if not l.is_empty() else -1

# ---- reading ----

static func place(lat: float) -> int: return roundi((lat - LAT0) / LAT)
static func lat_of(bit: int) -> float: return LAT0 + bit * LAT
func index(w: Way, s: float) -> int: return w.first + posmod(int(floorf(s / STEP)), w.count)
## The station closest to s, for asking whether a place there is free.
func closest(w: Way, s: float) -> int: return index(w, s + STEP * 0.5)
func at(w: Way, s: float, lat: float) -> Vector2:
	var f := s / STEP; var i := int(floorf(f)); f -= i
	var a := w.first + posmod(i, w.count); var b := w.first + posmod(i + 1, w.count)
	return p[a].lerp(p[b], f) + n[a].lerp(n[b], f) * lat
func is_free(i: int, lat: float) -> bool:
	var b := place(lat)
	return b >= 0 and b < 62 and (free[i] >> b) & 1 == 1

## The set place closest to `bit`, or -1 when there is none.
static func nearest(mask: int, bit: int) -> int:
	if mask == 0: return -1
	if bit < 0: bit = 0
	if (mask >> bit) & 1: return bit
	for d in range(1, 62):
		if bit - d >= 0 and (mask >> (bit - d)) & 1: return bit - d
		if bit + d < 62 and (mask >> (bit + d)) & 1: return bit + d
	return -1

# ---- walkways ----

func _trace() -> void:
	var link: Dictionary = {}       ## [edge, side, at the start] -> [next edge, side, at the start, points, outer, reversed]
	for name: String in _w.layout.nodes:
		var j: RoadLayout.JNode = _w.layout.nodes[name]
		for c: Dictionary in j.corners:
			var a := j.arms[c.i]; var b := j.arms[c.j]
			var ka := [a.edge.id, 1 if a.starts else -1, a.starts]; var kb := [b.edge.id, -1 if b.starts else 1, b.starts]
			link[ka] = [kb, c.pts, c.outer, false]; link[kb] = [ka, c.pts, c.outer, true]
	var done: Dictionary = {}
	for e in _w.layout.edges: if e.late == 0: first_stations += maxf(e.length - e.cut_a - e.cut_b, 0.0) * 2.0 / STEP
	for e in _w.layout.edges:
		for side: int in [-1, 1]:
			if done.has([e.id, side]): continue
			var pts: PackedVector2Array = []; var nor: PackedVector2Array = []; var wid: PackedFloat32Array = []; var att: PackedFloat32Array = []
			var ce := e; var cs := side; var fwd := true
			while not done.has([ce.id, cs]):
				done[[ce.id, cs]] = true
				var s0 := ce.cut_a; var s1 := ce.length - ce.cut_b; var k := maxi(1, int(ceilf((s1 - s0) / 1.5)))
				for i in k + 1:
					var s := lerpf(s0, s1, float(i) / k) if fwd else lerpf(s1, s0, float(i) / k)
					_push(pts, nor, wid, ce.off(s, cs * ce.half), RoadLayout.right(ce.dir(s)) * cs, ce.pavement)
					while att.size() < pts.size(): att.append(PULL.get(ce.cls, 0.9))
				var l: Array = link.get([ce.id, cs, not fwd], [])
				if l.is_empty(): break
				var m := (l[1] as PackedVector2Array).size()
				for i in m:
					var q := m - 1 - i if l[3] else i
					var o: Vector2 = l[2][q] - l[1][q]
					if o.length() > 0.1: _push(pts, nor, wid, l[1][q], o.normalized(), o.length())
					while att.size() < pts.size(): att.append(1.5)
				ce = _w.layout.edges[l[0][0]]; cs = l[0][1]; fwd = l[0][2]
			_resample(pts, nor, wid, att)

static func _push(pts: PackedVector2Array, nor: PackedVector2Array, wid: PackedFloat32Array, a: Vector2, b: Vector2, c: float) -> void:
	if not pts.is_empty() and pts[-1].distance_to(a) < 0.04: return
	pts.append(a); nor.append(b); wid.append(c)

func _resample(pts: PackedVector2Array, nor: PackedVector2Array, wid: PackedFloat32Array, att: PackedFloat32Array) -> void:
	if pts.size() < 3: return
	pts.append(pts[0]); nor.append(nor[0]); wid.append(wid[0])
	var total := 0.0
	for i in pts.size() - 1: total += pts[i].distance_to(pts[i + 1])
	var w := Way.new(); w.first = p.size(); w.count = int(total / STEP)
	if w.count < 12: return
	var step := total / w.count; w.length = w.count * STEP
	var i := 0; var done := 0.0; var l := pts[0].distance_to(pts[1])
	for k in w.count:
		while k * step > done + l and i < pts.size() - 2: done += l; i += 1; l = pts[i].distance_to(pts[i + 1])
		var f := clampf((k * step - done) / maxf(l, 0.001), 0.0, 1.0)
		p.append(pts[i].lerp(pts[i + 1], f)); n.append(nor[i].lerp(nor[i + 1], f).normalized()); width.append(minf(lerpf(wid[i], wid[i + 1], f), 6.0)); pull.append(att[i])
	var turn := 0.0
	for k in w.count:
		var a := w.first + k; var b := w.first + (k + 1) % w.count
		var d := (p[b] - p[a]).normalized(); t.append(d); bend.append((n[b] - n[a]).dot(d) / STEP); turn += n[a].dot(RoadLayout.left(d))
		var m := 0
		var top := int(floorf((width[a] - BODY - LAT0) / LAT))
		for q in range(0, mini(top + 1, 61)): m |= 1 << q
		free.append(m); valid.append(0); run_of.append(-1)
	w.side = signf(turn); ways.append(w)

# ---- things in the way ----

func _around(c: Vector2, r: float) -> PackedInt32Array:
	var o: PackedInt32Array = []; var a := Vector2i(((c - Vector2(r, r)) / CELL).floor()); var b := Vector2i(((c + Vector2(r, r)) / CELL).floor())
	for x in range(a.x, b.x + 1): for y in range(a.y, b.y + 1): if _hash.has(Vector2i(x, y)): o.append_array(_hash[Vector2i(x, y)])
	return o

static func _span(l0: float, l1: float) -> int:
	var a := maxi(0, int(ceilf((l0 - LAT0) / LAT))); var b := mini(61, int(floorf((l1 - LAT0) / LAT)))
	return 0 if b < a else ((1 << (b - a + 1)) - 1) << a

func _clear(m: PackedInt64Array, i: int, l0: float, l1: float) -> void: m[i] &= ~_span(l0, l1)

## A round thing: takes the places nearer than r.
func _round(m: PackedInt64Array, c: Vector2, r: float) -> void:
	for i in _around(c, r + 6.0):
		## A station speaks for the quarter metre before and behind it, so count from there.
		var d := c - p[i]; var b := d.dot(n[i]); var along := maxf(absf(d.dot(t[i])) - STEP * 0.5, 0.0); var q := r * r - along * along
		if q > 0.0: var h := sqrt(q); _clear(m, i, b - h, b + h)

func _box(x: Transform3D, size: Vector3) -> void:
	var c := Vector2(x.origin.x, x.origin.z); var ux := Vector2(x.basis.x.x, x.basis.x.z).normalized(); var uz := Vector2(x.basis.z.x, x.basis.z.z).normalized()
	if ux == Vector2.ZERO or uz == Vector2.ZERO: return
	var h := Vector2(size.x * 0.5 + BODY, size.z * 0.5 + BODY)
	for i in _around(c, h.length() + 6.0):
		## Most boxes are houses that begin where the pavement ends: nothing to take away there.
		var o := c - p[i]; var ni := n[i]; var ti := t[i]
		if o.dot(ni) - absf(ux.dot(ni)) * h.x - absf(uz.dot(ni)) * h.y > width[i] or absf(o.dot(ti)) - absf(ux.dot(ti)) * h.x - absf(uz.dot(ti)) * h.y > STEP: continue
		## The line from the kerb to the wall, cut by both pairs of sides; also a quarter metre before and behind.
		for shift: float in [-STEP * 0.5, 0.0, STEP * 0.5]:
			var d := p[i] + t[i] * shift - c; var l0 := -1.0; var l1 := 99.0; var hit := true
			for ax: Array in [[d.dot(ux), n[i].dot(ux), h.x], [d.dot(uz), n[i].dot(uz), h.y]]:
				if absf(ax[1]) < 0.001:
					if absf(ax[0]) > ax[2]: hit = false
					continue
				var a: float = (-ax[2] - ax[0]) / ax[1]; var b: float = (ax[2] - ax[0]) / ax[1]
				l0 = maxf(l0, minf(a, b)); l1 = minf(l1, maxf(a, b))
			if hit and l1 > l0: _clear(free, i, l0, l1)

func _obstacles() -> void:
	var b := _w.builder
	for q: Array in b.ch.blocks:
		var x: Transform3D = q[0]; var size: Vector3 = q[1]
		if x.origin.y - size.y * 0.5 < 1.9 and x.origin.y + size.y * 0.5 > 0.3: _box(x, size)
	for q: Array in b.ch.posts: _round(free, Vector2(q[0].x, q[0].z), q[1] + BODY)
	for s in b.stops: _round(free, Vector2(s.kerb.x, s.kerb.z), 0.62)       # a passenger may wait here
	## Bins have no box of their own. They are the only things that take 1.4 m of the pavement.
	for k: Array in b._busy:
		if k[2] != "path": continue
		var e := _w.layout.edges[k[0]]
		for v: Vector2 in b._busy[k]: if absf(v.y - v.x - 1.4) < 0.01: _round(free, e.off((v.x + v.y) * 0.5, k[1] * (e.half + 0.6)), 0.78)
	for lm in _w.pack.landmarks:
		if lm.type != "bus_stop": continue
		var loc := _w.layout.locate(lm.road, lm.at); var x := b.kerb(loc[0], loc[1], lm.side, 1.35, 0.15)
		_box(x * Transform3D(Basis.IDENTITY, Vector3(0, 0.4, -0.7)), Vector3(3.4, 0.9, 0.6))
		for q: Vector3 in [Vector3(-1.7, 0, 0.15), Vector3(1.7, 0, 0.15), Vector3(2.3, 0, 0.2)]: var o := x * q; _round(free, Vector2(o.x, o.z), 0.05 + BODY)

# ---- which places lead on ----

static func _spread(m: int) -> int: return m | m << 1 | m << 2 | m << 3 | m >> 1 | m >> 2 | m >> 3

func _connect_runs() -> void:
	runs.clear(); run_of.fill(-1); valid.fill(0)
	for w in ways:
		var open := free.slice(w.first, w.first + w.count)
		for s in _spots: if s.run.way == w: for q in s.places: _hold(open, w, q)
		## Once round to find a break. Without one the walkway is endless.
		var fwd: PackedInt64Array = []; fwd.resize(w.count)
		var from := -1; var m := open[0]
		for k in w.count * 2:
			var i := k % w.count
			m = _spread(m) & open[i] if k > 0 else open[0]
			if m == 0: from = i; break
			fwd[i] = m
		if from < 0:
			m = fwd[w.count - 1]
			for k in w.count * 2: var i := w.count - 1 - k % w.count; m = _spread(m) & fwd[i]; valid[w.first + i] = m
			_add_run(w, 0, w.count, true)
			continue
		var k := 0
		while k < w.count:
			while k < w.count and open[(from + k) % w.count] == 0: k += 1
			if k >= w.count: break
			var a := k; m = open[(from + k) % w.count]
			while k < w.count and m != 0:
				fwd[(from + k) % w.count] = m; k += 1
				if k < w.count: m = _spread(m) & open[(from + k) % w.count]
			m = -1
			for q in range(k - 1, a - 1, -1): var i := (from + q) % w.count; m = (_spread(m) if m != -1 else -1) & fwd[i]; valid[w.first + i] = m
			_add_run(w, (from + a) % w.count, k - a, false)

## open holds the whole walkway, or only as many stations as it has from number `from` on.
func _hold(open: PackedInt64Array, w: Way, q: Vector3, from := 0) -> void:
	var c := at(w, q.x, q.y)
	for d in range(-2, 4):
		var i := posmod(int(floorf(q.x / STEP)) + d, w.count); var g := w.first + i
		var rel := c - p[g]; var b := rel.dot(n[g]); var h := 0.56 * 0.56 - rel.length_squared() + b * b
		var o := posmod(i - from, w.count)
		if h > 0.0 and o < open.size(): open[o] &= ~_span(b - sqrt(h), b + sqrt(h))

func _add_run(w: Way, a: int, count: int, closed: bool) -> void:
	var r := Run.new(); r.way = w; r.a = a; r.count = count; r.closed = closed
	var tight := 0
	for k in count:
		var i := w.first + (a + k) % w.count
		run_of[i] = runs.size(); r.weight += pull[i]
		if _ends(valid[i]) < 6: tight += 1      # 60 cm between the outermost places
	r.narrow = tight * 4 > count
	runs.append(r)

static func _ends(m: int) -> int:
	if m == 0: return 0
	var a := 0; var b := 61
	while (m >> a) & 1 == 0: a += 1
	while (m >> b) & 1 == 0: b -= 1
	return b - a

# ---- places to stand ----

var _spots: Array[Spot] = []
var _by_way: Dictionary = {}         ## Way -> where along it somebody stands

## Keeps a spot only if everybody fits and people can still walk past.
func _offer(kind: int, r: Run, s: float, lat: float, places: Array[Vector3]) -> bool:
	var w := r.way
	for q in places: if not is_free(index(w, q.x), q.y) or not is_free(index(w, q.x + STEP), q.y): return false
	var there: Array = _by_way.get_or_add(w, [])
	for o: float in there: if absf(wrapf(o - s, -w.length * 0.5, w.length * 0.5)) < 2.4: return false
	## Only the seven metres round it matter, not the whole walkway.
	var i0 := int(floorf(s / STEP)) - 7; var open: PackedInt64Array = []
	for k in 14: open.append(free[w.first + posmod(i0 + k, w.count)])
	for q in places: _hold(open, w, q, i0)
	var m := valid[w.first + posmod(i0, w.count)]
	for k in 14: m = _spread(m) & open[k] & valid[w.first + posmod(i0 + k, w.count)]
	if m == 0: return false
	var o := Spot.new(); o.kind = kind; o.run = r; o.s = s; o.lat = lat; o.places = places; _spots.append(o); there.append(s)
	return true

func yaw_at(i: int, forwards: float, outwards: float) -> float:
	var d := t[i] * forwards + n[i] * outwards
	return atan2(-d.x, -d.y)

func _make_spots() -> void:
	## Around things people wait at, first.
	for lm in _w.pack.landmarks:
		if not lm.type in ["bus_stop", "tea_stall"]: continue
		var loc := _w.layout.locate(lm.road, lm.at); var e: RoadLayout.Edge = loc[0]; var bus: bool = lm.type == "bus_stop"
		for d: float in ([-1.0, 0.1, 1.1, -2.9, 3.1] if bus else [-0.8, 0.5, -2.8, 2.7]):
			var q := e.off(loc[1] + d, lm.side * (e.half + 0.5)); var g := station(q)
			if g[0] == null: continue
			var i := index(g[0], g[1])
			if run_of[i] < 0: continue
			var lat := (0.95 if bus else width[i] - 0.32) + _rng.randf_range(-0.05, 0.05); var yaw := yaw_at(i, _rng.randf_range(-0.6, 0.6), -1.0 if bus else 1.0)
			var one: Array[Vector3] = [Vector3(g[1], lat, yaw)]
			_offer(Kind.BUS if bus else Kind.TEA, runs[run_of[i]], g[1], lat, one)
	for r in runs:
		var s := r.a * STEP + _rng.randf_range(2.0, 6.0); var end := (r.a + r.count) * STEP - 2.0
		while s < end:
			var i := index(r.way, s); var wall := width[i] - 0.34; var places: Array[Vector3] = []
			var roll := _rng.randf(); var kind := Kind.SHOP
			if roll < 0.34 and width[i] > 1.9:
				kind = Kind.TALK
				var many := 3 if _rng.randf() < 0.35 and width[i] > 2.2 else 2; var turn := _rng.randf() * TAU; var rad := 0.40 if many == 2 else 0.50
				var c := wall - rad * 0.8
				for k in many:
					var a := turn + TAU * k / many; var x := cos(a) * rad; var y := sin(a) * rad
					places.append(Vector3(s + x, c + y, yaw_at(i, -x, -y)))
			elif roll < 0.58: kind = Kind.PHONE; places.append(Vector3(s, wall, yaw_at(i, _rng.randf_range(-1.0, 1.0), -0.7)))
			else: places.append(Vector3(s, wall - _rng.randf_range(0.0, 0.15), yaw_at(i, _rng.randf_range(-0.35, 0.35), 1.0)))
			_offer(kind, r, s, wall, places)
			s += _rng.randf_range(4.0, 11.0)

## [Way, metres along] of the station nearest to a point, or [null, 0].
func station(q: Vector2) -> Array:
	var best := 9.0; var g := -1
	for i in _around(q, 4.0):
		var d := p[i].distance_squared_to(q)
		if d < best: best = d; g = i
	if g < 0: return [null, 0.0]
	for w in ways: if g >= w.first and g < w.first + w.count: return [w, (g - w.first) * STEP + (q - p[g]).dot(t[g])]
	return [null, 0.0]

# ---- painted crossings with a signal ----

func _make_crossings() -> void:
	for name: String in _w.layout.nodes:
		var j: RoadLayout.JNode = _w.layout.nodes[name]
		if not j.signalled: continue
		for k in j.arms.size():
			var a := j.arms[k]; var c := Crossing.new(); c.node = j; c.arm = k; c.edge = a.edge; c.starts = a.starts; c.half = a.edge.half
			var s := a.s(a.cut + ZEBRA); c.mid = a.edge.at(s)
			var p0 := a.kerb(a.cut + ZEBRA, 1.0); var p1 := a.kerb(a.cut + ZEBRA, -1.0); c.along = (p1 - p0).normalized()
			var g0 := station(p0); var g1 := station(p1)
			if g0[0] == null or g1[0] == null: continue
			c.way = [g0[0], g1[0]]; c.at = PackedFloat32Array([g0[1], g1[1]])
			crossings.append(c)
			for side in 2: for d in 3: cross_at[index(c.way[side], c.at[side] + (d - 1) * STEP)] = [c, side]
