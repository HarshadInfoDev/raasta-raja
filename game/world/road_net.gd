class_name RoadNet
extends Resource
## Compact road map of a whole city, written by tools/import_osm.py. Everything is in packed arrays, so a city of many
## square kilometres costs a few megabytes. Detailed roads (RoadLayout) are made from it only where they are needed.
## When it comes from OpenStreetMap it is a derived database under the ODbL: keep game data out of it and show `credit`.

const ONEWAY := 1
const BRIDGE := 2
const ROUND := 4
const SIGNAL := 1
const JOINT := 2
const CELL := 128.0

@export var id: StringName
@export var credit: String
@export var half_size: float
@export var class_names: PackedStringArray
@export var class_lane_w: PackedFloat32Array
@export var node_pos: PackedVector2Array
@export var node_flags: PackedByteArray
@export var edge_a: PackedInt32Array
@export var edge_b: PackedInt32Array
@export var edge_class: PackedByteArray
@export var edge_flags: PackedByteArray
@export var edge_lanes: PackedByteArray
@export var edge_median_dm: PackedByteArray
@export var edge_name: PackedInt32Array
@export var edge_start: PackedInt32Array
@export var points: PackedVector2Array
@export var names: Array[PackedStringArray]          ## en, gu, hi
@export var land_cell: float = 16.0
@export var land_width: int
@export var land: PackedByteArray
@export var water: Array[PackedVector2Array]
@export var landmarks: Array[Dictionary]

var pack: CityPack
var _arm_start: PackedInt32Array       ## node -> first index in _arm_edge
var _arm_edge: PackedInt32Array
var _cells: Dictionary = {}            ## Vector2i -> PackedInt32Array of edges whose middle lies there
var _astar: AStar3D
var _len: PackedFloat32Array

## Call once on the main thread before anything else; afterwards the net is read-only and safe to use from threads.
func prepare(p: CityPack) -> void:
	pack = p
	var n := node_pos.size(); var count: PackedInt32Array = []; count.resize(n + 1)
	for i in edge_a.size(): count[edge_a[i]] += 1; count[edge_b[i]] += 1
	_arm_start.resize(n + 1); var at := 0
	for i in n: _arm_start[i] = at; at += count[i]
	_arm_start[n] = at; _arm_edge.resize(at); var fill := _arm_start.duplicate(); _len.resize(edge_a.size())
	var lists: Dictionary = {}
	for i in edge_a.size():
		_arm_edge[fill[edge_a[i]]] = i; fill[edge_a[i]] += 1; _arm_edge[fill[edge_b[i]]] = i; fill[edge_b[i]] += 1
		var l := 0.0; var prev := node_pos[edge_a[i]]
		for k in range(edge_start[i], edge_start[i + 1]): l += prev.distance_to(points[k]); prev = points[k]
		_len[i] = l + prev.distance_to(node_pos[edge_b[i]])
		var c := Vector2i((middle(i) / CELL).floor())
		if not lists.has(c): lists[c] = []
		lists[c].append(i)
	for c: Vector2i in lists: _cells[c] = PackedInt32Array(lists[c])
	_make_astar()

func middle(e: int) -> Vector2:
	var a := edge_start[e]; var b := edge_start[e + 1]
	return points[(a + b) / 2] if b > a else (node_pos[edge_a[e]] + node_pos[edge_b[e]]) * 0.5
func arms(n: int) -> PackedInt32Array: return _arm_edge.slice(_arm_start[n], _arm_start[n + 1])
func arm_count(n: int) -> int: return _arm_start[n + 1] - _arm_start[n]
func length_of(e: int) -> float: return _len[e]
func one_way(e: int) -> bool: return edge_flags[e] & ONEWAY != 0
func bounds() -> Rect2: return Rect2(-half_size, -half_size, half_size * 2.0, half_size * 2.0)

func edges_in(c: Vector2i) -> PackedInt32Array: return _cells.get(c, PackedInt32Array())
## Every edge whose middle lies within r of p, in a stable order.
func edges_near(p: Vector2, r: float) -> PackedInt32Array:
	var o: PackedInt32Array = []; var lo := Vector2i(((p - Vector2(r, r)) / CELL).floor()); var hi := Vector2i(((p + Vector2(r, r)) / CELL).floor())
	for x in range(lo.x, hi.x + 1):
		for y in range(lo.y, hi.y + 1):
			for e in edges_in(Vector2i(x, y)): if middle(e).distance_squared_to(p) <= r * r: o.append(e)
	o.sort()
	return o

func land_at(p: Vector2) -> int:
	var x := int((p.x + half_size) / land_cell); var y := int((p.y + half_size) / land_cell)
	return land[y * land_width + x] if x >= 0 and y >= 0 and x < land_width and y < land_width else 0
func is_water(p: Vector2) -> bool: return land_at(p) == 7

func name_key(e: int) -> String:
	return "ROAD_%s_%d" % [id, edge_name[e]] if edge_name[e] >= 0 else "ROAD_CLASS_" + class_names[edge_class[e]].to_upper()

# ---- whole-city routing ----
## One point per direction of every edge (2 * edge, +1 against the drawing), linked by allowed turns. The search itself
## runs in the engine's own AStar3D; distances between middles stand for the metres driven.

func _make_astar() -> void:
	_astar = AStar3D.new(); _astar.reserve_space(edge_a.size() * 2)
	for e in edge_a.size():
		var m := middle(e); var w := 1.0 + 0.09 * edge_class[e]
		_astar.add_point(e * 2, Vector3(m.x, 0, m.y), w)
		if not one_way(e): _astar.add_point(e * 2 + 1, Vector3(m.x, 0, m.y), w)
	for d in edge_a.size() * 2:
		if d & 1 and one_way(d >> 1): continue
		for t in next_of(d): _astar.connect_points(d, t, false)

func end_of(d: int) -> int: return edge_a[d >> 1] if d & 1 else edge_b[d >> 1]
func start_of(d: int) -> int: return edge_b[d >> 1] if d & 1 else edge_a[d >> 1]

func next_of(d: int) -> PackedInt32Array:
	var o: PackedInt32Array = []; var v := end_of(d); var n := arm_count(v)
	for k in range(_arm_start[v], _arm_start[v + 1]):
		var e := _arm_edge[k]
		if edge_a[e] == v and (e != d >> 1 or n == 1 and d & 1 or edge_a[e] == edge_b[e] and not d & 1): if not o.has(e * 2): o.append(e * 2)
		if edge_b[e] == v and not one_way(e) and (e != d >> 1 or n == 1 and not d & 1 or edge_a[e] == edge_b[e] and d & 1): if not o.has(e * 2 + 1): o.append(e * 2 + 1)
	return o

## Directed edges from start to goal, both included. A goal equal to the start means once round the block.
func path(start: int, goal: int) -> PackedInt64Array:
	if start != goal: return _astar.get_id_path(start, goal)
	var best: PackedInt64Array = []; var bl := INF
	for n in next_of(start):
		var p := _astar.get_id_path(n, goal); var l := 0.0
		for d in p: l += _len[d >> 1]
		if p.size() > 0 and l < bl: bl = l; best = p
	best.insert(0, start)
	return best

## Nearest street to p: {dir: directed edge, s: metres from where that direction starts, d: distance}
func nearest(p: Vector2, heading: Vector2 = Vector2.ZERO) -> Dictionary:
	var best: Dictionary = {}; var bs := INF
	for r: float in [CELL, CELL * 3.0, CELL * 8.0, half_size * 3.0]:
		for e in edges_near(p, r):
			var prev := node_pos[edge_a[e]]; var run := 0.0
			for k in range(edge_start[e], edge_start[e + 1] + 1):
				var q := points[k] if k < edge_start[e + 1] else node_pos[edge_b[e]]
				var c := Geometry2D.get_closest_point_to_segment(p, prev, q); var d := c.distance_to(p); var along := (q - prev).normalized()
				var back := (p - prev).cross(along) < 0.0 and not one_way(e)      # on the right of the drawing: traffic runs the other way
				if heading != Vector2.ZERO and not one_way(e): back = along.dot(heading) < 0.0
				if d < bs: bs = d; best = {"dir": e * 2 + int(back), "s": run + prev.distance_to(c), "d": d}
				run += prev.distance_to(q); prev = q
		if bs < r * 0.5: break
	if not best.is_empty() and int(best.dir) & 1: best.s = _len[int(best.dir) >> 1] - float(best.s)
	return best
