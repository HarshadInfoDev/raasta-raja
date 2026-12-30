class_name CityBuilder
extends RefCounted
## Puts buildings, trees, poles, stalls and parked vehicles along the roads. Works only on data and buffers.

class Lot:
	var center: Vector2
	var x: Vector2                 ## unit vector along the front
	var half: Vector2              ## half width, half depth
	var h: float

var pack: CityPack
var lay: RoadLayout
var ch: CityChunks
var rng: RandomNumberGenerator
var kit: BuildingKit
var props: PropKit
var lots: Array[Lot] = []
var stops: Array[Dictionary] = []
var lamps: Array = []              ## [Vector3 head position, Color, strength]
var beams: Array[Vector3] = []     ## street lamp heads that get a light card
var wires: Array = []              ## [from, to, sag]
var bunting: Array = []            ## [from, to, sag]
var lights: Array = []             ## [from, to, sag] strings of small bulbs
var garlands: Array = []           ## [from, to]
var signal_heads: Array = []       ## [Transform3D, node name, arm]
var parked_boxes: Array = []       ## [Transform3D, size] also used by tests
var _lot_grid: Dictionary = {}
var _busy: Dictionary = {}         ## [edge id, side, "road"|"path"] -> Array of Vector2(s0, s1)
var late_blocks: Array = []        ## bridge parapets: these belong where late roads run
var late_lamps: Array = []
var _near_places: Array = []       ## [Vector2, name_key]
const LG := 16.0
var todo: Array[RoadLayout.Edge] = []  ## the streets being furnished now
var area: Rect2                        ## where the second row of houses goes
var final: RoadLayout                  ## the plan with every road
var level := 0                         ## which additions are being furnished: 0 = the first plan

func _init(pk: CityPack, l: RoadLayout, c: CityChunks, r: RandomNumberGenerator) -> void:
	pack = pk; lay = l; ch = c; rng = r; todo = l.edges; area = l.bounds.grow(26.0)
	kit = BuildingKit.new(pk, r); props = PropKit.new(pk, r)

# ---- frames ----

## Transform at the back of the pavement, facing the road. local +X along the front, +Z to the road.
func front(e: RoadLayout.Edge, s: float, side: float, back: float = 0.0, y: float = 0.15) -> Transform3D:
	var p := e.off(s, side * (e.half + e.pavement + back)); var n := RoadLayout.right(e.dir(s)) * side
	var z := Vector3(-n.x, 0, -n.y)
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(p.x, y, p.y))
## Same but measured from the kerb; positive goes onto the pavement.
func kerb(e: RoadLayout.Edge, s: float, side: float, out: float, y: float) -> Transform3D:
	return front(e, s, side, out - e.pavement, y)

func _free(e: RoadLayout.Edge, side: float, what: String, a: float, b: float) -> bool:
	for v: Vector2 in _busy.get([e.id, side, what], []): if a < v.y and b > v.x: return false
	return true
func _take(e: RoadLayout.Edge, side: float, what: String, a: float, b: float) -> void:
	var k := [e.id, side, what]
	if not _busy.has(k): _busy[k] = []
	_busy[k].append(Vector2(a, b))

func waterside(e: RoadLayout.Edge, s: float, side: float) -> bool:
	if pack.river.is_empty(): return false
	var p := e.off(s, side * (e.half + e.pavement)); var wd: Vector2 = pack.river.water_dir
	if e.late and not e.deck and (RoadLayout.right(e.dir(s)) * side).dot(wd) < -0.6:
		var w := RoadMesher.far_line(pack.river); return Geometry2D.segment_intersects_segment(p, p - wd.normalized() * 34.0, w[0], w[1]) != null
	if (RoadLayout.right(e.dir(s)) * side).dot(wd) < 0.6: return false
	var bank: PackedVector2Array = pack.river.bank
	for i in bank.size() - 1:
		if Geometry2D.segment_intersects_segment(p, p + wd * 34.0, bank[i], bank[i + 1]) != null: return true
	return false

func _zone(p: Vector2) -> Dictionary:
	for z in pack.zones: if int(z.get("late", 0)) <= level and (z.rect as Rect2).has_point(p): return z
	return pack.default_zone

func _over_water(p: Vector2) -> bool:
	if pack.river.is_empty(): return false
	var wd: Vector2 = pack.river.water_dir; var bank: PackedVector2Array = pack.river.bank
	for i in bank.size() - 1:
		if Geometry2D.segment_intersects_segment(p, p - wd * 700.0, bank[i], bank[i + 1]) != null:
			if not pack.river.get("far_land", false): return true
			var w := RoadMesher.far_line(pack.river)
			return Geometry2D.segment_intersects_segment(p, p + wd * 700.0, w[0], w[1]) != null
	return false

## The district of today: everything on the plan without late roads. What stands where a late road now runs is left out.
## `full` is the plan with all roads.
func old_town(full: RoadLayout, median_spots: Array) -> void:
	final = full
	if full.levels > 1: ch.gone = _taken
	for d in full.decks:
		for back: bool in [false, true]:
			var at: Vector2 = d[0] if not back else d[0] + d[1] * d[2]
			ch.holes.append([at, d[1] if not back else -d[1], 60.0, d[3] + 3.7])
	landmarks(); make_stops(); buildings(); street(); median(median_spots); far_bank(); river_garden(); bridges(full)
	if ch.holes.is_empty() and not ch.gone.is_valid(): lamps.append_array(late_lamps); return
	_clear_away(); ch.holes.clear(); ch.blocks.append_array(late_blocks); lamps.append_array(late_lamps)

## Something of a later addition stands at p. Bridges have their own rule, the holes at their ends.
func _taken(p: Vector2, grow := 0.6) -> bool:
	if not _later_box().has_point(p): return false
	var hit := final.clearance(p, 12.0, maxi(level, 1))
	return hit[1] != null and hit[0] < (hit[1] as RoadLayout.Edge).pavement + grow

var _box_of := -1
var _box: Rect2
## Where the later additions are, so that the rest of the town can skip the question.
func _later_box() -> Rect2:
	if _box_of == level: return _box
	_box_of = level; _box = Rect2()
	for e in final.edges:
		if e.late <= maxi(level, 1): continue
		if _box.size == Vector2.ZERO: _box = Rect2(e.pts[0], Vector2.ONE * 0.01)
		for q in e.pts: _box = _box.expand(q)
	_box = _box.grow(24.0); return _box

func _lot_taken(l: Lot) -> bool:
	if not _later_box().grow(12.0).has_point(l.center): return false
	var yy := Vector2(-l.x.y, l.x.x)
	for a: float in [-1.0, -0.5, 0.0, 0.5, 1.0]:
		for b: float in [-1.0, 0.0, 1.0]: if _taken(l.center + l.x * l.half.x * a + yy * l.half.y * b, 0.0): return true
	return false

## Takes out what stands in the way of the next additions. The geometry never got into the buffers, see CityChunks.
func _clear_away() -> void:
	var keep := func(p: Vector3) -> bool: return not ch.in_hole(Vector2(p.x, p.z))
	ch.blocks = ch.blocks.filter(func(b: Array) -> bool: return keep.call((b[0] as Transform3D).origin))
	ch.posts = ch.posts.filter(func(q: Array) -> bool: return keep.call(q[0]))
	lamps = lamps.filter(func(l: Array) -> bool: return keep.call(l[0]))
	beams = beams.filter(keep)
	stops = stops.filter(func(q: Dictionary) -> bool: return keep.call(q.position))
	if not ch.gone.is_valid(): return
	var ends := func(w: Array) -> bool: return keep.call(w[0]) and keep.call(w[1])
	wires = wires.filter(ends); bunting = bunting.filter(ends); lights = lights.filter(ends); garlands = garlands.filter(ends)
	parked_boxes = parked_boxes.filter(func(b: Array) -> bool: return keep.call((b[0] as Transform3D).origin))
	lots = lots.filter(func(l: Lot) -> bool: return not _lot_taken(l)); _lot_grid.clear()
	for l in lots: _occupy(l)

## Roads that came later get their own houses, trees, lamps and stops, with their own random numbers.
func new_streets(plan: RoadLayout, full: RoadLayout, which: int, spots: Array) -> void:
	lay = plan; final = full; level = which; todo = plan.edges.filter(func(e: RoadLayout.Edge) -> bool: return e.late == which and not e.deck)
	ch.gone = _taken if full.levels > which else Callable()
	if which > 1: for l in skyline: _occupy(l)
	var own := rng; rng = RandomNumberGenerator.new(); rng.seed = RoadMesher.LATE_SEED + which - 1; kit.rng = rng; props.rng = rng
	area = Rect2(todo[0].pts[0], Vector2.ZERO) if not todo.is_empty() else Rect2()
	for e in todo: for q in e.pts: area = area.expand(q)
	area = area.grow(70.0); lawns.clear(); gardens.clear()
	monuments(); if which > 1: landmarks()
	_signals(pack.nodes.keys().filter(func(n: String) -> bool: return pack.nodes[n].get("late_signal", false) if which == 1 else int(pack.nodes[n].get("late", 0)) == which))
	make_stops(); buildings(); street(); median(spots)
	for n: String in pack.nodes:
		if which == 1 and int(pack.nodes[n].get("late", 0)) == 1: _green(pack.nodes[n].pos)
	for q in lawns: _green(q, 4)
	for g: Dictionary in gardens: _green(g.pos, g.cells)
	if ch.gone.is_valid(): _clear_away()
	rng = own; kit.rng = own; props.rng = own

var homeless: PackedStringArray = []  ## sights that found no room; must stay empty
var signs: Array = []              ## [Transform3D, name key, ink, metres per pixel]
var kites: PackedVector3Array = []
var lawns: Array[Vector2] = []
var gardens: Array[Dictionary] = []

## A gate that stands across a street. The houses keep clear of its two ends.
func _over_street(mk: MonumentKit, m: Dictionary) -> void:
	var loc := lay.locate(m.road, m.at); var e: RoadLayout.Edge = loc[0]; var p := e.at(loc[1]); var d := e.dir(loc[1]); var z := Vector3(d.x, 0, d.y)
	var t := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(p.x, -0.02, p.y)); var s := mk.make(m.type)
	ch.fr3(t.origin).city.add(s.full, t); ch.fr3(t.origin).masses.add(s.plain, t)
	for b: Array in s.blocks: ch.blocks.append([t * Transform3D(Basis.IDENTITY, b[0]), b[1]])
	for q: Array in s.lamps: lamps.append([t * (q[0] as Vector3), q[1], q[2]])
	for side: float in [-1.0, 1.0]:
		var in_ := e.half + e.pavement + 0.1; var out := s.size.x * 0.5 + 0.2
		if out > in_: var f := front(e, loc[1], side); f.origin -= f.basis.x * 3.0; claim(lot_at(f, 6.0, -(out - in_), -0.1, 9.0))
		_take(e, side, "road", loc[1] - 9.0, loc[1] + 9.0); _take(e, side, "path", loc[1] - 4.5, loc[1] + 4.5)
	_near_places.append([p, m.name_key])

## Houses in a row with their fronts on a square. The front line runs from a to b with the square on its left hand.
func _row(a: Vector2, b: Vector2) -> void:
	var x := (b - a).normalized(); var z := Vector3(x.y, 0, -x.x); var s := 0.0; var l := a.distance_to(b); var y := Basis(Vector3.UP.cross(z), Vector3.UP, z)
	while s < l - 4.0:
		var mix: Array = pack.building_mix.get(_zone(a + x * (s + 4.0) - Vector2(z.x, z.z) * 9.0).kind, [])
		if mix.is_empty(): s += 6.0; continue
		var kind := _pick_type(mix); var w: float = WIDTHS[kind][rng.randi() % WIDTHS[kind].size()]; var pf := _choose(kind, w)
		var p := a + x * s - Vector2(z.x, z.z) * (pf.setback + 0.1); var t := Transform3D(y, Vector3(p.x, 0.05, p.y))
		if y.x.dot(Vector3(x.x, 0, x.y)) < 0.0: t.origin += Vector3(x.x, 0, x.y) * w
		var lot := lot_at(t, w, -pf.d, pf.setback, pf.h)
		if s + w <= l + 2.0 and fits(lot, 0.05, 0.3): claim(lot); _stamp(pf, t); s += w + rng.randf_range(0.02, 0.4)
		else: s += 1.5

## A paved square: with trees and market barrows, or with shelters and waiting buses. `rows` are the sides with houses.
func _yard(m: Dictionary) -> void:
	var r: Rect2 = m.rect; var buses: int = m.get("buses", 0); var trees: int = m.get("trees", 0); var c := r.end
	for side: String in m.get("rows", ""):
		match side:
			"n": _row(Vector2(c.x, r.position.y), r.position)
			"s": _row(Vector2(r.position.x, c.y), c)
			"w": _row(r.position, Vector2(r.position.x, c.y))
			"e": _row(c, Vector2(c.x, r.position.y))
	var step := 6.0; var nx := maxi(1, roundi(r.size.x / step)); var nz := maxi(1, roundi(r.size.y / step)); var k := MeshBuf.lay(Color(0.94, 0.90, 0.84), MeshBuf.PAVER)
	for i in nx:
		for j in nz:
			var a := r.position + Vector2(r.size.x * i / nx, r.size.y * j / nz); var b := a + Vector2(r.size.x / nx, r.size.y / nz); var l := Lot.new(); l.center = (a + b) * 0.5; l.x = Vector2.RIGHT; l.half = (b - a) * 0.5
			if fits(l, 0.0, 0.0): _flat([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)], -0.02, k, 0.5)
	for i in buses:
		var z := r.position.y + r.size.y * (i + 0.5) / buses
		for h: Array in [[0.90, props.bus_stop(), Vector3(3.6, 2.4, 1.4)], [0.66, null, Vector3(2.6, 2.6, 10.0)], [0.36, null, Vector3(2.6, 2.6, 10.0)]]:
			if h[1] == null and (i + int((h[0] as float) * 10.0)) % 3 == 2: continue
			var at := Vector3(r.position.x + r.size.x * (h[0] as float), -0.02, z); var t := Transform3D(Basis(Vector3.UP, PI * 0.5), at); var l := lot_at(t.translated_local(Vector3(-h[2].x * 0.5, 0, 0)), h[2].x, -h[2].z * 0.5, h[2].z * 0.5, 3.0)
			if not fits(l, 0.3, 1.0): continue
			claim(l)
			if h[1] != null: _put(h[1], t); lamps.append([t * Vector3(0, 2.4, 0.2), Color(0.85, 0.95, 1.0), 0.6])
			else: ch.f3(at).city.add(_bus(), t)
			ch.blocks.append([t * Transform3D(Basis.IDENTITY, Vector3(0, 1.3, 0)), h[2]])
	## Barrows in rows with lanes to stroll between them.
	for i in int(m.get("barrows", 0)):
		var at := r.position + Vector2(r.size.x * 0.30 + (i / 4) * 5.2 + rng.randf_range(-0.5, 0.5), r.size.y * [0.25, 0.42, 0.62, 0.78][i % 4]); var t := Transform3D(Basis(Vector3.UP, (PI if i % 2 == 0 else 0.0) + rng.randf_range(-0.15, 0.15)), Vector3(at.x, -0.02, at.y)); var l := lot_at(t.translated_local(Vector3(-1.2, 0, 0)), 2.4, -0.9, 0.9, 2.4)
		if not fits(l, 0.4, 1.0): continue
		claim(l); _put(props.cart(), t); _block(t, Vector3(2.0, 1.2, 1.1), 0.6)
		if i % 2 == 0: lamps.append([t * Vector3(0, 2.2, 0.3), Color(1.0, 0.92, 0.75), 0.45])
	for i in trees:
		var at := r.position + Vector2(rng.randf_range(4.0, r.size.x - 4.0), 5.0 if i % 2 == 0 else r.size.y - 5.0); var l := Lot.new(); l.center = at; l.x = Vector2.RIGHT; l.half = Vector2.ONE * 1.2; l.h = 5.0
		if fits(l, 1.5, 1.0) and not _in_view(at): claim(l); _tree(["neem", "peepal", "neem"][rng.randi() % 3], Vector3(at.x, -0.05, at.y))

var _parked_bus: MeshBuf
func _bus() -> MeshBuf:
	if _parked_bus == null: _parked_bus = props.bus().painted(Color(0.80, 0.16, 0.12))
	return _parked_bus
var views: Array[Vector2] = []     ## no trees in front of these
func _in_view(p: Vector2) -> bool:
	for q in views: if p.distance_to(q) < 21.0: return true
	return false

func monuments() -> void:
	var mk := MonumentKit.new()
	for m in pack.monuments:
		if int(m.get("late", 1)) != level: continue
		if m.type == "kite_bridge": _kite_bridge(mk, m.from, m.to); continue
		if m.type == "kites": for q: Vector2 in m.spots: kites.append(Vector3(q.x, 0, q.y))
		if m.type == "kites": continue
		if m.type == "garden": gardens.append(m); continue
		if m.type == "yard": _yard(m); _near_places.append([(m.rect as Rect2).get_center(), m.name_key]); continue
		if m.type == "three_gates": _over_street(mk, m); continue
		var t: Transform3D
		if m.has("road"): var loc := lay.locate(m.road, m.at); t = front(loc[0], loc[1], m.side, m.get("back", 0.3), -0.1)
		else: t = Transform3D(Basis(Vector3.UP, deg_to_rad(m.yaw)), Vector3(m.pos.x, -0.1, m.pos.y))
		var s := mk.make(m.type)
		if s == null: continue
		var tl := t; tl.origin -= t.basis.x * s.size.x * 0.5
		var l := lot_at(tl, s.size.x, -s.size.z, 0.0, s.size.y)
		if not fits(l, 0.1, 0.0): homeless.append(m.type); push_error("No room for %s at %s" % [m.type, t.origin]); continue
		claim(l); ch.fr3(t.origin).city.add(s.full, t); ch.fr3(t.origin).masses.add(s.plain, t)
		for b: Array in s.blocks: ch.blocks.append([t * Transform3D(Basis.IDENTITY, b[0]), b[1]])
		for q: Array in s.lamps: lamps.append([t * (q[0] as Vector3), q[1], q[2]])
		if m.get("open", false): views.append(l.center + Vector2(t.basis.z.x, t.basis.z.z) * 14.0)
		if m.get("lawn", false): lawns.append(l.center)
		if m.has("name_key"):
			_near_places.append([Vector2(t.origin.x, t.origin.z), m.name_key])
			if s.sign_at != Vector3.ZERO: signs.append([t * Transform3D(Basis.IDENTITY, s.sign_at), m.name_key, s.sign_ink, s.sign_px, s.two_lines])

## A footbridge across the river in a gentle bow. To look at: its ends are closed by the railing of the promenade.
func _kite_bridge(mk: MonumentKit, a: Vector2, b: Vector2) -> void:
	var n := maxi(4, roundi(a.distance_to(b) / 12.0)); var bow := RoadLayout.right((b - a).normalized()) * 9.0
	var at := func(u: float) -> Vector3: var p := a.lerp(b, u) + bow * sin(u * PI); return Vector3(p.x, 1.1 + 1.6 * sin(u * PI), p.y)
	for i in n:
		var p: Vector3 = at.call(float(i) / n); var q: Vector3 = at.call(float(i + 1) / n); var x := (q - p).normalized(); var z := x.cross(Vector3.UP).normalized()
		var bay := mk.kite_bay(p.distance_to(q), sin((i + 0.5) / n * PI), i); var t := Transform3D(Basis(x, z.cross(x), z), p)
		ch.fr3((p + q) * 0.5).city.add(bay, t); ch.fr3((p + q) * 0.5).masses.add(bay, t)
		if i % 4 == 2:
			for s: float in [-1.0, 1.0]: ch.fr3(p).city.tube(Vector3(p.x, float(pack.river.water_y) - 1.0, p.z) + z * s * 1.4, p + z * s * 2.4 - Vector3.UP * 0.4, 0.45, 0.35, 8, Color(0.9, 0.9, 0.88), MeshBuf.CONCRETE)

## A small park round a corner where nothing else stands: grass wherever there is room, trees and flowers on it.
func _green(at: Vector2, N := 8) -> void:
	const CELL := 7.0
	for i in range(-N, N):
		for k in range(-N, N):
			var q := at + Vector2(i, k) * CELL; var c := q + Vector2.ONE * CELL * 0.5
			if c.distance_to(at) > N * CELL or _over_water(q) or _over_water(q + Vector2.ONE * CELL) or _over_water(q + Vector2(0, CELL)) or _over_water(q + Vector2(CELL, 0)): continue
			var l := Lot.new(); l.center = c; l.x = Vector2.RIGHT; l.half = Vector2.ONE * CELL * 0.5; l.h = 0.2
			if not fits(l, 0.0, 0.4): continue
			ch.off = ch.gone.is_valid() and _taken(c, 5.2)
			_flat([q, q + Vector2(CELL, 0), q + Vector2.ONE * CELL, q + Vector2(0, CELL)], -0.1, MeshBuf.lay(GRASS * rng.randf_range(0.94, 1.06), MeshBuf.DIRT), 0.33)
			var spot := c + Vector2(rng.randf_range(-2.0, 2.0), rng.randf_range(-2.0, 2.0)); var g := Vector3(spot.x, -0.12, spot.y)
			if rng.randf() < 0.34 and not _in_view(c): _tree(["neem", "neem", "peepal", "palm", "ashoka"][rng.randi() % 5], g)
			elif rng.randf() < 0.4: _shrubs(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), g), 4)
	ch.off = false

# ---- lots ----

static func overlap(a: Lot, b: Lot, gap: float = 0.0) -> bool:
	var d := b.center - a.center
	if d.length() > a.half.length() + b.half.length() + gap: return false
	var ay := Vector2(-a.x.y, a.x.x); var by := Vector2(-b.x.y, b.x.x)
	for ax: Vector2 in [a.x, ay, b.x, by]:
		var ra := absf(a.x.dot(ax)) * a.half.x + absf(ay.dot(ax)) * a.half.y; var rb := absf(b.x.dot(ax)) * b.half.x + absf(by.dot(ax)) * b.half.y
		if absf(d.dot(ax)) > ra + rb + gap: return false
	return true

func fits(l: Lot, gap: float, road_gap: float) -> bool:
	var c := Vector2i((l.center / LG).floor())
	for x in range(-2, 3):
		for y in range(-2, 3):
			for o: Lot in _lot_grid.get(c + Vector2i(x, y), []): if overlap(l, o, gap): return false
	var yy := Vector2(-l.x.y, l.x.x)
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(0, 1), Vector2(0, -1), Vector2(1, 0), Vector2(-1, 0), Vector2(0.5, 1), Vector2(-0.5, 1), Vector2(0.5, -1), Vector2(-0.5, -1)]:
		var p := l.center + l.x * l.half.x * q.x + yy * l.half.y * q.y
		var hit := lay.clearance(p, 5.0 + road_gap)
		if hit[1] != null and hit[0] < (hit[1] as RoadLayout.Edge).pavement + road_gap - 0.1: return false
		if _over_water(p): return false
	return true

func claim(l: Lot) -> void: _occupy(l); lots.append(l)
func _occupy(l: Lot) -> void:
	var c := Vector2i((l.center / LG).floor())
	if not _lot_grid.has(c): _lot_grid[c] = []
	_lot_grid[c].append(l)

func lot_at(t: Transform3D, w: float, z0: float, z1: float, h: float, x0: float = 0.0) -> Lot:
	var l := Lot.new(); var c := t * Vector3(x0 + w * 0.5, 0, (z0 + z1) * 0.5)
	l.center = Vector2(c.x, c.z); l.x = Vector2(t.basis.x.x, t.basis.x.z); l.half = Vector2(w * 0.5, (z1 - z0) * 0.5); l.h = h
	return l

const WIDTHS := {"shops_flats": [7.0, 9.5, 12.5], "office": [10.0, 14.0], "market": [5.5, 8.5], "pol": [4.6, 6.0, 7.6], "flats": [10.0, 13.5], "house": [9.0, 12.0], "backdrop": [11.0, 15.0]}
const VARIANTS := {"shops_flats": 3, "office": 2, "market": 4, "pol": 4, "flats": 3, "house": 2, "backdrop": 3}
var _prefabs: Dictionary = {}

func _choose(kind: String, w: float) -> BuildingKit.Prefab:
	var k := kind + str(w)
	if not _prefabs.has(k):
		var list := []
		for i in VARIANTS[kind]: list.append(kit.make(kind, w))
		_prefabs[k] = list
	return _prefabs[k][rng.randi() % (_prefabs[k] as Array).size()]

func _pick_type(mix: Array) -> String:
	var sum := 0.0
	for m: Array in mix: sum += m[1]
	var r := rng.randf() * sum
	for m: Array in mix:
		r -= m[1]
		if r <= 0.0: return m[0]
	return mix[-1][0]

func buildings() -> void:
	for e in todo:
		for side: float in [-1.0, 1.0]:
			var s := e.cut_a - 3.0; var end := e.length - e.cut_b + 3.0
			while s < end - 4.0:
				var z := _zone(e.off(s + 4.0, side * (e.half + e.pavement + 1.0)))
				var mix: Array = pack.building_mix.get(z.kind, [])
				if mix.is_empty(): s += 6.0; continue
				var kind := _pick_type(mix)
				var widths: Array = WIDTHS[kind]
				var i := rng.randi() % widths.size()
				var done := false
				while i >= 0:
					var w: float = widths[i]
					if s + w <= end + 2.0:
						var pf := _choose(kind, w)
						var mid := s + w * 0.5
						var t := front(e, clampf(mid, 0.0, e.length), side, pf.setback + 0.08)
						t.origin -= t.basis.x * (w * 0.5)
						var l := lot_at(t, w, -pf.d, pf.setback, pf.h)
						if fits(l, 0.05, 0.0):
							claim(l); _stamp(pf, t); s += w + (rng.randf_range(0.02, 0.12) if rng.randf() < 0.7 else rng.randf_range(0.6, 1.6)); done = true
							break
					i -= 1
				if not done: s += 1.5
	_second_row()

func _stamp(pf: BuildingKit.Prefab, t: Transform3D) -> void:
	if not ch.gone.is_valid() or not _lot_taken(lots[-1]): _raise(pf, t); return
	## A later street runs here: draw the same random numbers, but build nothing.
	var n := [ch.blocks.size(), lamps.size(), lights.size(), garlands.size()]; ch.off = true
	_raise(pf, t)
	ch.off = false; ch.blocks.resize(n[0]); lamps.resize(n[1]); lights.resize(n[2]); garlands.resize(n[3])

func _raise(pf: BuildingKit.Prefab, t: Transform3D) -> void:
	var c := t * Vector3(pf.w * 0.5, 0, 0)
	var f := ch.f3(c); var n := ch.nr3(c)
	f.city.add(pf.core, t); f.mid.add(pf.mid, t); n.trim.add(pf.trim, t); n.leaf.add(pf.leaf, t)
	f.masses.add(_mass(pf), t)
	ch.blocks.append([t * Transform3D(Basis.IDENTITY, Vector3(pf.w * 0.5, pf.h * 0.5 - 0.2, -pf.d * 0.5)), Vector3(pf.w, pf.h + 0.4, pf.d)])
	if pf.setback > 0.0: ch.blocks.append([t * Transform3D(Basis.IDENTITY, Vector3(pf.w * 0.5, 0.8, pf.setback - 0.1)), Vector3(pf.w, 1.9, 0.25)])
	for q: Array in pf.signs:
		var r: Rect2 = q[0]; var fit: Array = []
		for g in pack.shop_signs: if g.trade == q[2]: fit.append(g)
		if fit.is_empty(): continue
		var g: Dictionary = fit[rng.randi() % fit.size()]
		var a := t * Vector3(r.position.x, r.position.y, q[1]); var x := t.basis.x * r.size.x; var y := Vector3(0, r.size.y, 0)
		f.city.pic(a, a + x, a + x + y, a + y, MeshBuf.lay(Color.WHITE, MeshBuf.SIGNS + g.slice), (g.rect as Rect2).grow(-0.0015))
		if r.position.y < 4.0:
			lamps.append([a + x * 0.5 + t.basis.z * 1.2, Color(1.0, 0.86, 0.66), 0.35])
			if pack.neon_signs.size() > 0 and rng.randf() < 0.30: _neon(f.city, t, r, q[1])
			if rng.randf() < 0.16: lights.append([a + y * 1.02 + t.basis.z * 0.1, a + x + y * 1.02 + t.basis.z * 0.1, 0.22])
	for q: Array in pf.tassels: garlands.append([t * (q[0] as Vector3), t * (q[1] as Vector3)])

var _mass_cache: Dictionary = {}
func _mass(pf: BuildingKit.Prefab) -> MeshBuf:
	if not _mass_cache.has(pf):
		var m := MeshBuf.new(); m.box(Vector3(0, -0.3, -pf.d), Vector3(pf.w, pf.h + 0.9, 0.0), pf.tint, MeshBuf.PLASTER, "d"); _mass_cache[pf] = m
	return _mass_cache[pf]

## Tube-light board sticking out from the wall above the shop sign, readable along the street from both sides.
func _neon(b: MeshBuf, t: Transform3D, r: Rect2, z: float) -> void:
	var g: Dictionary = pack.neon_signs[rng.randi() % pack.neon_signs.size()]
	var w := 1.7; var h := w / 4.0 * 1.15; var y := r.end.y + rng.randf_range(0.25, 0.8); var x := r.position.x + rng.randf_range(0.1, maxf(r.size.x - 0.2, 0.2)); var k := MeshBuf.lay(Color.WHITE, MeshBuf.NEON)
	var u := (g.rect as Rect2).grow(-0.0015)
	for s: float in [1.0, -1.0]:
		var near := t * Vector3(x + s * 0.04, y, z + 0.12); var far := t * Vector3(x + s * 0.04, y, z + 0.12 + w)
		## Text runs left to right for whoever looks at that face.
		if s > 0.0: b.pic(far, near, near + Vector3(0, h, 0), far + Vector3(0, h, 0), k, u)
		else: b.pic(near, far, far + Vector3(0, h, 0), near + Vector3(0, h, 0), k, u)
	var fr := MeshBuf.new(); fr.box(Vector3(x - 0.035, y - 0.03, z), Vector3(x + 0.035, y + h + 0.03, z + 0.15 + w), Color(0.12, 0.12, 0.12), MeshBuf.PLAIN); b.add(fr, t)
	lamps.append([t * Vector3(x, y, z + 1.4), Color(1.0, 0.45, 0.55) if rng.randf() < 0.5 else Color(0.4, 0.8, 1.0), 0.45])

func _second_row() -> void:
	var g := area; var made := 0
	for tries in 900:
		var p := Vector2(rng.randf_range(g.position.x, g.end.x), rng.randf_range(g.position.y, g.end.y))
		if _over_water(p): continue
		var z := _zone(p)
		if z.get("backdrop", 0) <= 0: continue
		var hit := lay.clearance(p, 48.0)
		if hit[1] == null or hit[0] < 16.0: continue
		var e: RoadLayout.Edge = hit[1]
		var pf := _choose("backdrop", [11.0, 15.0][rng.randi() % 2])
		var side := signf((p - e.at(hit[2])).dot(RoadLayout.right(e.dir(hit[2]))))
		var t := front(e, hit[2], side, hit[0] - e.pavement, -0.14); t.origin -= t.basis.x * pf.w * 0.5
		var l := lot_at(t, pf.w, -pf.d, 0.0, pf.h)
		if not fits(l, 1.4, 6.0): continue
		claim(l); _stamp(pf, t); made += 1
		if made > 95: break
	for tries in 260:       # trees in the yards between
		var p := Vector2(rng.randf_range(g.position.x, g.end.x), rng.randf_range(g.position.y, g.end.y))
		if _over_water(p): continue
		var l := Lot.new(); l.center = p; l.x = Vector2.RIGHT; l.half = Vector2(1.2, 1.2); l.h = 5.0
		if fits(l, 0.6, 1.0): claim(l); _tree(["neem", "neem", "peepal", "ashoka", "palm"][rng.randi() % 5], Vector3(p.x, -0.14, p.y))

# ---- landmarks and signals, placed before the buildings ----

func landmarks() -> void:
	for lm in pack.landmarks:
		if int(lm.get("late", 0)) != level: continue
		var loc := lay.locate(lm.road, lm.at); var e: RoadLayout.Edge = loc[0]; var s: float = loc[1]; var side: float = lm.side
		var fr := front(e, s, side, 0.1)
		if lm.has("name_key"): _near_places.append([e.at(s), lm.name_key])
		match lm.type:
			"tea_stall":
				var t := fr * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.9))
				_put(props.tea_stall(), t); claim(lot_at(fr, 5.0, -2.2, 0.0, 2.6, -2.5)); ch.blocks.append([t * Transform3D(Basis.IDENTITY, Vector3(0, 0.6, -0.1)), Vector3(2.6, 1.6, 1.2)])
				lamps.append([t * Vector3(0, 2.3, 0.6), Color(1.0, 0.9, 0.7), 0.6]); lights.append([t * Vector3(-1.6, 2.2, 1.3), t * Vector3(1.6, 2.2, 1.3), 0.15])
			"temple":
				var t := fr * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.9)); _put(props.temple(), t); claim(lot_at(fr, 4.4, -4.6, 0.0, 6.0, -2.2)); ch.blocks.append([t * Transform3D(Basis.IDENTITY, Vector3(0, 1.4, -1.6)), Vector3(3.4, 3.2, 3.4)])
				lamps.append([t * Vector3(0, 2.4, 0.4), Color(1.0, 0.72, 0.4), 0.9])
				for x: float in [-1.5, 1.5]: lights.append([t * Vector3(x, 2.75, 0.3), t * Vector3(0, 5.2, -1.6), 0.2])
			"hoarding":
				var t := fr * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.7)); _put_buf(props.hoarding(lm.sign), t); claim(lot_at(fr, 7.4, -2.6, 0.0, 8.0, -3.7)); lamps.append([t * Vector3(0, 4.5, 1.2), Color(1, 0.95, 0.85), 0.5])
				for x: float in [-2.6, 2.6]: ch.posts.append([t * Vector3(x, 0, -0.25), 0.15, 4.0])
				_shrubs(t, 5)
			"bus_stop":
				var t := kerb(e, s, side, 1.35, 0.15); _put(props.bus_stop(), t); _take(e, side, "path", s - 3.2, s + 3.2); _take(e, side, "road", s - 7.0, s + 7.0); lamps.append([t * Vector3(0, 2.4, 0.2), Color(0.85, 0.95, 1.0), 0.6])
				ch.blocks.append([t * Transform3D(Basis.IDENTITY, Vector3(0, 1.2, -0.95)), Vector3(3.6, 2.4, 0.15)])
			"cart":
				var on_road := e.shoulder >= 0.9
				var t := kerb(e, s, side, -0.45 if on_road else 0.5, 0.0 if on_road else 0.15); _put(props.cart(), t); _take(e, side, "road", s - 2.2, s + 2.2)
				if not on_road: _take(e, side, "path", s - 1.6, s + 1.6)
				_block(t, Vector3(2.0, 1.2, 1.1), 0.6); lamps.append([t * Vector3(0, 2.2, 0.3), Color(1.0, 0.92, 0.75), 0.35])
			"transformer":
				var t := kerb(e, s, side, maxf(e.pavement - 0.7, 0.45), 0.15); _put(props.transformer(), t); _take(e, side, "path", s - 1.8, s + 1.8); _block(t, Vector3(2.6, 3.0, 0.9), 1.5)
			"direction":
				var t := kerb(e, s, side, 0.55, 0.15); _put_buf(props.direction(lm.board), _face_traffic(t)); _take(e, side, "path", s - 1.0, s + 1.0)
			_: push_error("Unknown landmark type %s" % lm.type)
	if level == 0: _signals(lay.nodes.keys())

func _signals(names: Array) -> void:
	for n: String in names:
		var j: RoadLayout.JNode = lay.nodes[n]
		if not j.signalled: continue
		var posts: Array[Transform3D] = []
		for i in j.arms.size():
			var a := j.arms[i]; var e := a.edge
			## On the left kerb of arriving traffic, looking at it.
			var side := 1.0 if a.starts else -1.0; var s := a.s(a.cut + 3.9)
			var p := e.off(s, side * (e.half + 0.45)); var z := Vector3(a.out.x, 0, a.out.y)
			var t := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(p.x, 0.15, p.y))
			_put_buf(props.signal_post(), t); signal_heads.append([t, n, i, false]); posts.append(t); ch.posts.append([t.origin, 0.12, 5.0]); _take(e, side, "path", s - 1.2, s + 1.2)
			_near_places.append([j.pos, "PLACE_CIRCLE"])
		## Who waits at the line stands under the own signal and cannot see it: every arm has a second head on the post that
		## is farthest ahead, over that post's own head and turned to the waiting ones.
		for i in posts.size():
			var out := j.arms[i].out; var z := Vector3(out.x, 0, out.y); var best := -1; var far := 4.0
			for k in posts.size():
				var ahead := (posts[k].origin - posts[i].origin).dot(-z); var aside := absf((posts[k].origin - posts[i].origin).cross(z).y)
				if k != i and ahead - aside * 0.5 > far: far = ahead - aside * 0.5; best = k
			if best < 0: continue
			var t := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), posts[best].origin + Vector3(0, 1.15, 0))
			_put_buf(props.signal_head(), t); signal_heads.append([t, n, i, true])

## Turns a kerb-side frame so its board looks at the traffic on this side. In left-hand traffic the kerb is on
## the left of arriving drivers, which is local +X here on both sides of the road.
func _face_traffic(t: Transform3D) -> Transform3D:
	var z := -t.basis.x
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), t.origin)

func _put(o: PropKit.Prop, t: Transform3D) -> void:
	ch.f3(t.origin).city.add(o.solid, t); ch.f3(t.origin).mid.add(o.mid, t); ch.nr3(t.origin).leaf.add(o.leaf, t)
func _put_buf(b: MeshBuf, t: Transform3D) -> void: ch.f3(t.origin).city.add(b, t)
func _block(t: Transform3D, size: Vector3, y: float) -> void:
	var b := [t * Transform3D(Basis.IDENTITY, Vector3(0, y, 0)), size]; ch.blocks.append(b); parked_boxes.append(b)
	## Contact shadow: a soft dark patch, a little larger than the thing standing on it.
	var h := Vector3(size.x * 0.5 + 0.28, 0, size.z * 0.5 + 0.28); var c := Color(0.012, 0.012, 0.015, 0.78); var g := ch.f3(t.origin).paint; var o := Vector3(0, 0.017, 0)
	g.quad(t * (Vector3(-h.x, 0, h.z) + o), t * (Vector3(h.x, 0, h.z) + o), t * (Vector3(h.x, 0, -h.z) + o), t * (Vector3(-h.x, 0, -h.z) + o), Vector2(-3, -1), Vector2(-1, -1), Vector2(-1, 1), Vector2(-3, 1), c, c)

var _trees: Dictionary = {}
func _tree(kind: String, at: Vector3) -> void:
	if not _trees.has(kind):
		_trees[kind] = []
		for i in (4 if kind != "peepal" else 2): _trees[kind].append(props.tree(kind))
	var o: PropKit.Prop = _trees[kind][rng.randi() % (_trees[kind] as Array).size()]
	var k := rng.randf_range(0.85, 1.15); var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(k, k, k)), at)
	ch.f3(at).city.add(o.solid, t); ch.f3(at).mid.add(o.mid, t); ch.f3(at).leaf.add(o.leaf, t); ch.f3(at).mid_leaf.add(o.mid_leaf, t); ch.posts.append([at, 0.3, 3.0])

var _shrub: Array = []
func _shrubs(t: Transform3D, n: int) -> void:
	if _shrub.is_empty(): _shrub = [props.shrub(true), props.shrub(false), props.shrub(false), props.shrub(true), props.tuft(), props.tuft()]
	for i in n:
		var q := t * Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(rng.randf_range(-3.4, 3.4), -0.05, rng.randf_range(-1.6, -0.4)))
		ch.nr3(q.origin).leaf.add(_shrub[rng.randi() % 6], q)

# ---- stops ----

func make_stops() -> void:
	for e in todo:
		var r: Dictionary = pack.roads[e.road]
		for side: float in ([-1.0] if e.one_way else [-1.0, 1.0]):
			var s := e.cut_a + 16.0
			while s < e.length - e.cut_b - 16.0:
				var ok := _free(e, side, "road", s - 4.0, s + 4.0)
				for b: float in r.get("breakers", []): if absf(b - e.road_s - s) < 6.0: ok = false
				for h: Array in r.get("potholes", []): if absf(h[0] - e.road_s - s) < 4.0: ok = false
				if ok:
					var p := e.off(s, side * (e.half - 0.95)); var k := e.off(s, side * (e.half + (0.7 if e.pavement > 1.2 else 0.4))); var d := e.dir(s) * -side
					var key: String = r.name_key; var best := 32.0
					for q: Array in _near_places: if p.distance_to(q[0]) < best: best = p.distance_to(q[0]); key = q[1]
					stops.append({"position": Vector3(p.x, 0, p.y), "kerb": Vector3(k.x, 0.15, k.y), "heading": atan2(-d.x, -d.y), "name_key": key})
					_take(e, side, "road", s - 5.0, s + 5.0); _take(e, side, "path", s - 1.3, s + 1.3)
					s += 30.0
				else: s += 2.0

# ---- kerb side things, after the buildings ----

func street() -> void:
	var pole := [props.pole(true), props.pole(false)]
	var rl := props.river_lamp()
	var bin := props.bin(); var rub := [props.rubble(), props.rubble()]; var tufts := [props.tuft(), props.tuft()]
	for e in todo:
		var c: Dictionary = pack.road_classes[e.cls]
		for side: float in [-1.0, 1.0]:
			var a := e.cut_a + 1.0; var b := e.length - e.cut_b - 1.0
			var water := waterside(e, e.length * 0.5, side)
			if c.poles and side > 0.0 and not water: _pole_line(e, side, a + 1.5, b, pole)
			if water: _promenade(e, side, a, b, rl)
			var s := a + 2.0
			while s < b - 1.0 and c.trees > 0.0 and e.pavement >= 1.4:
				if rng.randf() < c.trees and _free(e, side, "path", s - 1.0, s + 1.0):
					var kind: String = ["neem", "neem", "neem", "peepal", "ashoka", "ashoka", "palm"][rng.randi() % 7]
					if e.pavement < 2.0: kind = "ashoka"
					_tree(kind, kerb(e, s, side, 0.62, 0.13).origin); _take(e, side, "path", s - 1.0, s + 1.0)
				s += rng.randf_range(6.5, 11.0)
			_park(e, side, a, b, c)
			s = a
			while s < b:       # small clutter
				if not water and e.pavement > 1.2 and _free(e, side, "path", s - 0.7, s + 0.7):
					var t := kerb(e, s, side, rng.randf_range(0.4, 0.8), 0.15); var n := ch.nr3(t.origin)
					match rng.randi() % 9:
						0: n.city.add(bin, t); _take(e, side, "path", s - 0.7, s + 0.7)
						1: n.city.add(rub[rng.randi() % 2], kerb(e, s, side, e.pavement - 0.7, 0.15))
						2, 3: n.leaf.add(tufts[rng.randi() % 2], kerb(e, s, side, -0.05, 0.0))
						4, 5: _litter(kerb(e, s, side, -0.8, 0.02))
				s += rng.randf_range(3.5, 9.0)
		if e.half < 4.5 and c.lamps == "wall": _overhead(e)

func _litter(t: Transform3D) -> void:
	var b := ch.nr3(t.origin).leaf; var s := rng.randf_range(0.8, 1.5); var u := Vector2(0.502, 0.502); var k := Color(0.9, 0.88, 0.85, 0)
	b.quad(t * Vector3(-s, 0, s * 0.6), t * Vector3(s, 0, s * 0.6), t * Vector3(s, 0, -s * 0.6), t * Vector3(-s, 0, -s * 0.6), u + Vector2(0, 0.246), u + Vector2(0.246, 0.246), u + Vector2(0.246, 0), u, k, k)

func _pole_line(e: RoadLayout.Edge, side: float, a: float, b: float, kinds: Array) -> void:
	var gap := 27.0 if e.half > 4.6 else 23.0
	var n := maxi(1, int(roundf((b - a) / gap))); var prev: Variant = null
	for i in n + 1:
		var s := lerpf(a, b - 1.5, float(i) / n)
		for tries in 6:
			if _free(e, side, "path", s - 0.4, s + 0.4): break
			s += 0.9
		var t := kerb(e, s, side, 0.32, 0.12)
		var lit := i % 3 != 2 or e.half < 4.6
		var o: PropKit.Prop = kinds[0 if lit else 1]
		ch.f3(t.origin).city.add(o.solid, t); ch.f3(t.origin).mid.add(o.mid, t); ch.nr3(t.origin).leaf.add(o.leaf, t); ch.posts.append([t.origin, 0.17, 5.0]); _take(e, side, "path", s - 0.5, s + 0.5)
		if lit: lamps.append([t * Vector3(0, 6.6, 1.7), Color(1.0, 0.72, 0.42), 1.0]); beams.append(t * Vector3(0, 6.6, 1.7))
		if prev != null:
			for q: Array in [[-0.68, 7.55], [-0.25, 7.55], [0.25, 7.55], [0.68, 6.95], [-0.68, 6.95]]:
				wires.append([(prev as Transform3D) * Vector3(q[0], q[1], 0), t * Vector3(q[0], q[1], 0), rng.randf_range(0.45, 0.9)])
		## Service lines into the nearest houses.
		for k in 2: wires.append([t * Vector3(0, 6.9, 0), t * Vector3(rng.randf_range(-6, 6), rng.randf_range(4.2, 6.0), -e.pavement + 0.2), rng.randf_range(0.15, 0.5)])
		prev = t

func _overhead(e: RoadLayout.Edge) -> void:
	var s := e.cut_a + 6.0; var festive := e.cls == "market"
	var i := 0
	while s < e.length - e.cut_b - 5.0:
		var a := front(e, s, -1.0, 0.0, 0.0).origin; var b := front(e, clampf(s + rng.randf_range(-4, 4), 0, e.length), 1.0, 0.0, 0.0).origin
		var ya := Vector3(0, rng.randf_range(5.0, 5.9), 0); var yb := Vector3(0, rng.randf_range(5.0, 5.9), 0)
		if i % 3 == 0: bunting.append([a + ya, b + yb, rng.randf_range(0.5, 0.9)])
		elif i % 3 == 1 and festive: lights.append([a + ya, b + yb, rng.randf_range(0.5, 0.9)]); lamps.append([(a + b) * 0.5 + ya, Color(1.0, 0.70, 0.45), 0.5])
		else:
			for k in 3: wires.append([a + Vector3(0, rng.randf_range(4.6, 6.6), 0), b + Vector3(0, rng.randf_range(4.6, 6.6), 0), rng.randf_range(0.2, 0.7)])
		s += rng.randf_range(8.0, 12.0) if festive else rng.randf_range(13.0, 20.0); i += 1

func _promenade(e: RoadLayout.Edge, side: float, a: float, b: float, rl: MeshBuf) -> void:
	var s := a + 4.0; var i := 0
	var bench := MeshBuf.new()
	bench.box(Vector3(-0.9, 0.42, -0.22), Vector3(0.9, 0.50, 0.24), Color(1.05, 1, 0.95), MeshBuf.CONCRETE); bench.box(Vector3(-0.9, 0.5, -0.3), Vector3(0.9, 0.95, -0.22), Color(1.05, 1, 0.95), MeshBuf.CONCRETE)
	for x: float in [-0.75, 0.6]: bench.box(Vector3(x, 0, -0.2), Vector3(x + 0.15, 0.42, 0.2), Color(0.9, 0.86, 0.8), MeshBuf.CONCRETE)
	while s < b - 2.0:
		if _free(e, side, "path", s - 0.8, s + 0.8):
			var t := kerb(e, s, side, 0.6, 0.15)
			if i % 2 == 0: ch.f3(t.origin).city.add(rl, t); lamps.append([t * Vector3(0, 4.0, 0), Color(1.0, 0.80, 0.50), 1.0]); ch.posts.append([t.origin, 0.14, 4.0])
			else: _tree(["palm", "neem", "ashoka", "palm"][rng.randi() % 4], t * Vector3(0, -0.02, -2.6))
			if i % 4 == 1:      # bench looking at the water
				var q := t * Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -5.4))
				ch.nr3(q.origin).city.add(bench, q); ch.blocks.append([q * Transform3D(Basis.IDENTITY, Vector3(0, 0.4, 0)), Vector3(1.8, 0.9, 0.5)])
			_take(e, side, "path", s - 0.8, s + 0.8)
		s += 9.0; i += 1

# ---- garden between a riverside road and the water ----

const WALK_W := 7.0        ## metres of paved walk along the railing
const GRASS := Color(0.40, 0.92, 0.26)
## Grass, trees, flower beds, cross paths and a lit walk along the railing, for packs whose river has "garden": true.
## Uses its own generator, so nothing else in the city changes.
func river_garden() -> void:
	if pack.river.is_empty() or not pack.river.get("garden", false): return
	var own := rng; rng = RandomNumberGenerator.new(); rng.seed = 4711
	var bank: PackedVector2Array = pack.river.bank; var wd := (pack.river.water_dir as Vector2).normalized()
	var rl := props.river_lamp(); var bench := _bench(); var y := 0.04
	for e in lay.edges:
		var side := signf(RoadLayout.right(e.dir(e.length * 0.5)).dot(wd))
		if absf(RoadLayout.right(e.dir(e.length * 0.5)).dot(wd)) < 0.7: continue
		var prev: Array = []; var n := maxi(1, int(e.length / 6.0)); var last_tree := Vector2.INF
		for i in n + 1:
			var s := e.length * i / n; var p := e.off(s, side * (e.half + e.pavement + 0.05)); var q := _bank_at(bank, wd, p)
			if _under_bridge(p) or q == Vector2.INF or p.distance_to(q) < 34.0 or lay.clearance(p + wd * 6.0, 12.0)[0] < 0.4: prev = []; continue
			var w := q - (q - p).normalized() * WALK_W
			if not prev.is_empty():
				var m := (p + w) * 0.5; var path := i % 11 == 0
				_flat([prev[0], p, w, prev[1]], y, MeshBuf.lay(Color.WHITE, MeshBuf.PAVER) if path else MeshBuf.lay(GRASS * rng.randf_range(0.92, 1.08), MeshBuf.DIRT), 0.5 if path else 0.33)
				_flat([prev[1], w, q, prev[2]], y + 0.03, MeshBuf.lay(Color(1.08, 1.03, 0.96), MeshBuf.PAVER), 0.5)
				var along := (p - prev[0] as Vector2).normalized(); var out := (w - p).normalized(); var deep := p.distance_to(w)
				var at := func(u: float, v: float) -> Vector3: var g: Vector2 = (prev[0] as Vector2).lerp(p, u) + out * v; return Vector3(g.x, y, g.y)
				if not path:
					## A row of trees along the walk, one along the road, and loose groups between.
					if i % 2 == 0: _tree(["neem", "peepal", "neem", "palm"][rng.randi() % 4], at.call(0.5, deep - 2.5))
					if i % 3 == 1: _tree(["ashoka", "neem"][rng.randi() % 2], at.call(0.5, 2.8))
					if rng.randf() < 0.55: _tree(["neem", "neem", "peepal", "palm"][rng.randi() % 4], at.call(rng.randf(), rng.randf_range(9.0, maxf(deep - 9.0, 10.0))))
					for k in 3:
						var f: Vector3 = at.call(rng.randf(), rng.randf_range(5.0, maxf(deep - 4.0, 6.0))); _shrubs(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), f), 3)
				else:
					for k in int(deep / 5.0):
						for h: float in [0.0, 1.0]: _shrubs(Transform3D(Basis(Vector3.UP, atan2(-out.x, -out.y)), at.call(h, 2.0 + k * 5.0)), 2)
				var walk := (w + q) * 0.5; var face := Basis(Vector3.UP, atan2(-out.x, -out.y) + PI)
				if i % 4 == 0:
					var t := Transform3D(face, Vector3(w.x, y, w.y)); ch.f3(t.origin).city.add(rl, t); lamps.append([t * Vector3(0, 4.0, 0), Color(1.0, 0.80, 0.50), 1.0]); ch.posts.append([t.origin, 0.14, 4.0])
				elif i % 4 == 2:
					var t := Transform3D(face, Vector3(walk.x, y + 0.03, walk.y)); ch.nr3(t.origin).city.add(bench, t); ch.blocks.append([t * Transform3D(Basis.IDENTITY, Vector3(0, 0.4, 0)), Vector3(1.8, 0.9, 0.5)])
			prev = [p, w, q]
	rng = own

# ---- bridges over the river, seen from the bank ----

## pack.river.bridges: [{at: Vector2 on the riverside road, style: "arch" or "flat", road: id of the road on it}].
## Without a road it is scenery and concrete blocks stand at its head.
func bridges(full: RoadLayout) -> void:
	for d: Dictionary in pack.river.get("bridges", []):
		var wd := (pack.river.water_dir as Vector2).normalized(); var at: Vector2 = d.at; var bank := _bank_at(pack.river.bank, wd, at)
		if bank == Vector2.INF: push_error("Bridge without a bank at %s" % at); continue
		var edge := 9.0
		while lay.clearance(at + wd * edge, 30.0)[0] < 0.3 and edge < 40.0: edge += 0.5
		var near := at + wd * (edge + 1.0); var over := near.distance_to(bank) + 215.0; var dry := near.distance_to(bank); var wet := INF
		var up := func(l: float) -> float: return 0.12 + 2.1 * smoothstep(0.0, 34.0, l)
		var drive: bool = d.has("road"); var rail := 1.0; var half := 5.2; var span := 48.0; var step := 8.0
		if drive:
			var e: RoadLayout.Edge = full.road_edges[full.road_index(d.road)][0]
			wd = e.dir(e.length * 0.5); near = e.at(e.cut_a); over = e.length - e.cut_a - e.cut_b; half = e.half + e.pavement; rail = 1.35; step = 4.0
			var from := near; dry = near.distance_to(bank)
			var w := RoadMesher.far_line(pack.river); var hit: Variant = Geometry2D.line_intersects_line(near, wd, w[0], w[1] - w[0]); wet = near.distance_to(hit)
			up = func(l: float) -> float: return full.lift(from + wd * l) - 0.3
		var x := Vector3(wd.x, 0, wd.y); var z := Vector3(-wd.y, 0, wd.x); var o := Vector3(near.x, 0, near.y)
		var steel := Color(0.50, 0.52, 0.53) if d.style == "arch" else Color(1.0, 0.96, 0.90)
		var deck := MeshBuf.lay(Color(0.62, 0.61, 0.60), MeshBuf.CONCRETE); var stone := MeshBuf.lay(Color(0.95, 0.92, 0.86), MeshBuf.STONE)
		var l := 0.0
		while l < over - 0.01:
			var m := minf(l + step, over); var y0: float = up.call(l); var y1: float = up.call(m); var a := o + x * l; var b := o + x * m
			for buf: MeshBuf in [ch.fr3((a + b) * 0.5).city, ch.fr3((a + b) * 0.5).masses]:
				buf.quad_to(Vector3.UP, a - z * half + Vector3.UP * y0, b - z * half + Vector3.UP * y1, b + z * half + Vector3.UP * y1, a + z * half + Vector3.UP * y0, Vector2(l, 0) / 3.0, Vector2(m, 0) / 3.0, Vector2(m, half * 2.0) / 3.0, Vector2(l, half * 2.0) / 3.0, deck, deck)
				for side: float in [-1.0, 1.0]:
					var p := a + z * half * side; var q := b + z * half * side; var low := -3.4 if l < dry or m > wet else -0.9
					buf.quad_to(z * side, p + Vector3.UP * minf(y0 + low, y0 - 0.9), q + Vector3.UP * minf(y1 + low, y1 - 0.9), q + Vector3.UP * (y1 + rail), p + Vector3.UP * (y0 + rail), Vector2(l, 1.6) / 2.4, Vector2(m, 1.6) / 2.4, Vector2(m, 0) / 2.4, Vector2(l, 0) / 2.4, stone, stone)
					var ip := p - z * side * (0.14 if drive else 0.0); var iq := q - z * side * (0.14 if drive else 0.0)
					buf.quad_to(-z * side, ip + Vector3.UP * y0, iq + Vector3.UP * y1, iq + Vector3.UP * (y1 + rail), ip + Vector3.UP * (y0 + rail), Vector2(l, 1) / 2.4, Vector2(m, 1) / 2.4, Vector2(m, 0) / 2.4, Vector2(l, 0) / 2.4, stone, stone)
					if drive: buf.quad_to(Vector3.UP, p + Vector3.UP * (y0 + rail), q + Vector3.UP * (y1 + rail), iq + Vector3.UP * (y1 + rail), ip + Vector3.UP * (y0 + rail), Vector2(l, 0) / 2.4, Vector2(m, 0) / 2.4, Vector2(m, 0.1) / 2.4, Vector2(l, 0.1) / 2.4, stone, stone)
			if drive:
				for side: float in [-1.0, 1.0]:
					late_blocks.append([Transform3D(Basis(z, Vector3.UP, -x), (a + b) * 0.5 + z * side * (half + 0.12) + Vector3.UP * ((y0 + y1) * 0.5 + 0.9)), Vector3(0.3, 2.4, m - l + 0.05)])
			l = m
		## Piers in the water, and over each span two bowed steel ribs with hangers and cross bracing.
		var first := 9.0 if d.style == "arch" else maxf(dry - 4.0, 20.0); l = first
		while l < over - (6.0 if not drive else 20.0):
			var e := minf(l + span, over); var a := o + x * l; var top: float = up.call(l); var c := ch.fr3(a).city
			if drive and over - e < 20.0: e = over - 9.0
			if l < wet:
				for side: float in [-1.0, 1.0]:
					c.tube(a + z * side * 3.6 + Vector3(0, float(pack.river.water_y) - 1.0, 0), a + z * side * 3.6 + Vector3.UP * (top - 0.6), 0.9, 0.75, 8, Color(0.92, 0.89, 0.84), MeshBuf.STONE)
					ch.fr3(a).masses.tube(a + z * side * 3.6 + Vector3(0, float(pack.river.water_y) - 1.0, 0), a + z * side * 3.6 + Vector3.UP * (top - 0.6), 0.9, 0.75, 4, Color(0.92, 0.89, 0.84), MeshBuf.STONE)
			if d.style == "arch":
				var n := 12
				for i in n:
					var u := float(i) / n; var v := float(i + 1) / n; var hu := 1.0 + 10.5 * 4.0 * u * (1.0 - u); var hv := 1.0 + 10.5 * 4.0 * v * (1.0 - v)
					var pu := o + x * lerpf(l, e, u); var pv := o + x * lerpf(l, e, v); var buf := ch.fr3(pu).city; var plain := ch.fr3(pu).masses
					for side: float in [-1.0, 1.0]:
						var w := z * side * (half - 0.15 if not drive else half + 0.25); var p0 := pu + w + Vector3.UP * (top + hu); var p1 := pv + w + Vector3.UP * (top + hv)
						buf.tube(p0, p1, 0.36, 0.36, 4, steel, MeshBuf.PLAIN); plain.tube(p0, p1, 0.28, 0.28, 3, steel, MeshBuf.PLAIN)
						if i > 0: buf.tube(pu + w + Vector3.UP * top, p0, 0.07, 0.07, 3, steel, MeshBuf.PLAIN)
						if i > 0: buf.tube(pu + w + Vector3.UP * (top + 0.9), p1, 0.05, 0.05, 3, steel, MeshBuf.PLAIN)
					if i > 2 and i < n - 1: buf.tube(pu - z * half + Vector3.UP * (top + hu), pu + z * half + Vector3.UP * (top + hu), 0.12, 0.12, 4, steel, MeshBuf.PLAIN)
			l = e
			if drive and e >= over - 9.5: break
		if not drive:
			## Closed to traffic: painted concrete blocks across the head.
			for i in 6:
				var t := Transform3D(Basis(z, Vector3.UP, -x), o + x * 1.4 + z * (i - 2.5) * 1.7 + Vector3.UP * 0.12); var b := MeshBuf.new()
				b.box(Vector3(-0.78, 0, -0.28), Vector3(0.78, 0.9, 0.28), Color(0.95, 0.72, 0.12) if i % 2 == 0 else Color(0.25, 0.25, 0.25), MeshBuf.CONCRETE)
				ch.f3(t.origin).city.add(b, t)
			ch.blocks.append([Transform3D(Basis(z, Vector3.UP, -x), o + x * 1.4 + Vector3.UP * 0.6), Vector3(half * 2.0, 1.1, 0.7)])
		for side: float in [-1.0, 1.0]:
			for k in (4 if not drive else int((over - 20.0) / 40.0) + 1):
				var along := 18.0 + k * (46.0 if not drive else 40.0)
				var t := Transform3D(Basis(Vector3.UP, 0.0), o + x * along + z * side * (half + 0.1) + Vector3.UP * (float(up.call(along)) + rail)); var rl := props.river_lamp()
				ch.fr3(t.origin).city.add(rl, t); late_lamps.append([t * Vector3(0, 4.0, 0), Color(1.0, 0.80, 0.50), 1.0])

func _under_bridge(p: Vector2) -> bool:
	for d: Dictionary in pack.river.get("bridges", []):
		var wd := (pack.river.water_dir as Vector2).normalized()
		if absf((p - (d.at as Vector2)).dot(Vector2(-wd.y, wd.x))) < 15.0: return true
	return false

func _bank_at(bank: PackedVector2Array, wd: Vector2, p: Vector2) -> Vector2:
	for i in bank.size() - 1:
		var hit: Variant = Geometry2D.segment_intersects_segment(p, p + wd * 160.0, bank[i], bank[i + 1])
		if hit != null: return hit
	return Vector2.INF

func _flat(c: Array, y: float, col: Color, scale: float) -> void:
	var v: Array[Vector3] = []; for q: Vector2 in c: v.append(Vector3(q.x, y, q.y))
	ch.f(c[0]).ground.quad_to(Vector3.UP, v[0], v[1], v[2], v[3], c[0] * scale, c[1] * scale, c[2] * scale, c[3] * scale, col, col)

func _bench() -> MeshBuf:
	var b := MeshBuf.new(); var c := Color(1.05, 1, 0.95)
	b.box(Vector3(-0.9, 0.42, -0.22), Vector3(0.9, 0.50, 0.24), c, MeshBuf.CONCRETE); b.box(Vector3(-0.9, 0.5, -0.3), Vector3(0.9, 0.95, -0.22), c, MeshBuf.CONCRETE)
	for x: float in [-0.75, 0.6]: b.box(Vector3(x, 0, -0.2), Vector3(x + 0.15, 0.42, 0.2), Color(0.9, 0.86, 0.8), MeshBuf.CONCRETE)
	return b

var _parked: Dictionary = {}
func _vehicle(kind: String) -> MeshBuf:
	if not _parked.has(kind):
		var cols := [Color(0.72, 0.72, 0.70), Color(0.13, 0.14, 0.16), Color(0.48, 0.08, 0.07), Color(0.12, 0.20, 0.38), Color(0.52, 0.50, 0.46), Color(0.80, 0.79, 0.74)]
		var base: MeshBuf
		match kind:
			"scooter": base = props.scooter(false)
			"bike": base = props.bike(false)
			"car": base = props.car(false)
			"car_tall": base = props.car(true)
			"auto": base = props.auto()
			_: base = props.tempo()
		_parked[kind] = []
		for c: Color in (cols if kind != "auto" else [cols[0]]): _parked[kind].append(base.painted(c))
	return _parked[kind][rng.randi() % (_parked[kind] as Array).size()]

func _park(e: RoadLayout.Edge, side: float, a: float, b: float, c: Dictionary) -> void:
	var s := a + 2.0; var wide := e.shoulder >= 1.9
	while s < b - 3.0:
		if rng.randf() > c.parked: s += rng.randf_range(4.0, 9.0); continue
		if wide and rng.randf() < 0.42:
			var kind: String = ["car", "car_tall", "car", "auto", "tempo"][rng.randi() % 5]
			if _free(e, side, "road", s, s + 4.4):
				var t := kerb(e, s + 2.2, side, -0.92 if kind != "auto" else -0.8, 0.0)
				## Point it along the traffic on this side.
				var d := e.dir(s + 2.2) * (-side if not e.one_way else 1.0); var f := Vector3(-d.x, 0, -d.y); var q := Transform3D(Basis(Vector3.UP.cross(f), Vector3.UP, f), t.origin)
				ch.nr3(q.origin).city.add(_vehicle(kind), q); _block(q, Vector3(1.64 if kind != "auto" else 1.34, 1.5, 3.72 if kind != "auto" else 2.65), 0.75); _take(e, side, "road", s - 0.4, s + 4.6)
			s += 5.2
		else:
			var n := rng.randi_range(2, 6); var step := 0.82
			var on_path := not wide; var flat := e.pavement < 1.4
			if flat: n = rng.randi_range(1, 2); step = 2.1
			for i in n:
				var q := s + i * step; var what := "path" if on_path else "road"
				if q > b - 1.0 or not _free(e, side, what, q - step * 0.5, q + step * 0.5): continue
				var kind: String = "scooter" if rng.randf() < 0.55 else "bike"
				var t := kerb(e, q, side, (0.36 if flat else 0.98) if on_path else -0.98, 0.15 if on_path else 0.0)
				var yaw := (PI * 0.5 if flat else 0.30) + rng.randf_range(-0.10, 0.10) + (PI if rng.randf() < 0.3 else 0.0)
				var m := t * Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.FORWARD, 0.10), Vector3.ZERO)
				ch.nr3(m.origin).city.add(_vehicle(kind), m); _block(t * Transform3D(Basis(Vector3.UP, yaw), Vector3.ZERO), Vector3(0.55, 1.1, 1.7), 0.55)
				_take(e, side, what, q - step * 0.5, q + step * 0.5)
			s += n * step + rng.randf_range(1.5, 6.0)

func median(spots: Array) -> void:
	var lamp := props.twin_lamp()
	_shrubs(Transform3D.IDENTITY, 0)
	for q: Array in spots:
		var p: Vector2 = q[0]; var d: Vector2 = q[1]; var z := Vector3(d.x, 0, d.y); var t := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), Vector3(p.x, 0.26, p.y))
		if q[2] == "lamp":
			ch.f3(t.origin).city.add(lamp, t); ch.posts.append([t.origin, 0.15, 6.0])
			for s: float in [-2.15, 2.15]: lamps.append([t * Vector3(s * 1.2, 8.6, 0), Color(1.0, 0.74, 0.40), 1.25]); beams.append(t * Vector3(s, 8.6, 0))
		else:
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.25))
			ch.f3(t.origin).leaf.add(_shrub[rng.randi() % 5], Transform3D(b, t.origin + t.basis.x * rng.randf_range(-0.3, 0.3)))

var skyline: Array[Lot] = []        ## the tall backdrop of the far side, for streets that come to stand among it
## Whether a backdrop house may stay, and a note of where it stands.
func _sky_house(pf: BuildingKit.Prefab, t: Transform3D) -> bool:
	if final.levels < 2: return true
	var l := lot_at(t, pf.w, -pf.d, 0.0, pf.h * t.basis.y.length()); l.half.x *= t.basis.x.length()
	l.x = l.x.normalized()
	if _lot_taken(l): return false
	skyline.append(l); ch.blocks.append([Transform3D(t.basis.orthonormalized(), Vector3(l.center.x, 5.0, l.center.y)), Vector3(l.half.x * 2.0, 10.0, l.half.y * 2.0)]); return true

func far_bank() -> void:
	if pack.river.is_empty(): return
	var bank: PackedVector2Array = pack.river.bank; var wd: Vector2 = pack.river.water_dir; var far: float = pack.river.far; var wy: float = pack.river.water_y
	var along := (bank[-1] - bank[0]).normalized(); var mid := (bank[0] + bank[-1]) * 0.5 + wd * far
	var land: bool = pack.river.get("far_land", false)
	var st := MeshBuf.lay(Color(0.9, 0.9, 0.9), MeshBuf.STONE); var L := 420.0
	if not land: ch.f(mid).city.quad_to(Vector3(-wd.x, 0, -wd.y), RoadMesher.v3(mid - along * L, wy - 1), RoadMesher.v3(mid + along * L, wy - 1), RoadMesher.v3(mid + along * L, 0.6), RoadMesher.v3(mid - along * L, 0.6), Vector2(0, 2), Vector2(L, 2) / 1.2, Vector2(L, 0) / 1.2, Vector2.ZERO, st, st)
	var s := -L
	if _trees.is_empty(): _trees["neem"] = [props.tree("neem")]
	while s < L:
		var pf := _choose("backdrop", 15.0 if rng.randf() < 0.6 else 11.0)
		var z := Vector3(-wd.x, 0, -wd.y); var p := mid + along * s + wd * rng.randf_range(14.0, 40.0)
		## Where there is a street on that side now, the skyline stands behind its houses.
		var back := Vector2.ZERO
		if land: back = wd.normalized() * 62.0; p += back
		var b := ch.f(mid + along * (floorf(s / 210.0) * 210.0))
		var st_ := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z) * Basis.from_scale(Vector3(1.25, rng.randf_range(0.8, 1.7), 1.0)), RoadMesher.v3(p, 0.2))
		if not land or _sky_house(pf, st_): b.city.add(pf.core, st_)
		if rng.randf() < 0.7: b.leaf.add((_trees.values()[0][0] as PropKit.Prop).leaf, Transform3D(Basis(Vector3.UP, rng.randf() * 6.0).scaled(Vector3.ONE * 1.3), RoadMesher.v3(mid + along * (s + 9.0) + wd * 5.0 + back, 0.3)))
		s += rng.randf_range(20.0, 34.0)
	if not land: return
	## The skyline goes on along the longer water.
	var own := RandomNumberGenerator.new(); own.seed = RoadMesher.LATE_SEED
	for sign_: float in [-1.0, 1.0]:
		s = L
		while s < 600.0:
			var pf: BuildingKit.Prefab = _prefabs["backdrop" + str(15.0)][own.randi() % (_prefabs["backdrop" + str(15.0)] as Array).size()]
			var z := Vector3(-wd.x, 0, -wd.y).normalized(); var p := mid + along * s * sign_ + wd.normalized() * own.randf_range(86.0, 130.0)
			var t := Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z) * Basis.from_scale(Vector3(1.25, own.randf_range(0.8, 1.7), 1.0)), RoadMesher.v3(p, 0.2))
			if _sky_house(pf, t): ch.f(p).city.add(pf.core, t)
			s += own.randf_range(20.0, 34.0)
