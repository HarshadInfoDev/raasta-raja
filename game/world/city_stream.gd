class_name CityStream
extends Node
## Keeps the pieces around the player loaded. Work is made in worker threads and put into the scene a little per frame.

const RINGS := 2                 ## pieces on each side of the player's own
const BUDGET_US := 1800          ## main-thread time per frame for new pieces
const REGION := 330.0            ## metres of full lane detail around the player
const REGION_STEP := 70.0
const JOBS := 2

var world: CityWorld
var net: RoadNet
var lib: CityBuilder
var seed_ := 1
var pieces: Dictionary = {}      ## Vector2i -> CityPiece that is in the scene or on its way there
var worst_us := 0                ## slowest frame of our own work since reset
var made := 0
var _tasks: Dictionary = {}      ## task id -> CityPiece
var _region_task := -1
var _region_next: CityGraph
var _region_us := 0
var _lamp_task := -1
var _lamp_next: Array = []
var _lamps_dirty := false
var _drop: Array[Node] = []

func setup(w: CityWorld, n: RoadNet, l: CityBuilder, seed: int) -> void: world = w; net = n; lib = l; seed_ = seed
static func key_of(p: Vector2) -> Vector2i: return Vector2i((p / CityPiece.SIZE).floor())

## Loading screen: everything near `at` at once, using all cores.
func fill_now(at: Vector2) -> void:
	var c := key_of(at); var list: Array[CityPiece] = []
	for x in range(-RINGS, RINGS + 1):
		for y in range(-RINGS, RINGS + 1): list.append(CityPiece.new(c + Vector2i(x, y)))
	var g := WorkerThreadPool.add_group_task(func(i: int) -> void: list[i].make(world.pack, net, lib, world.mats(), seed_, false), list.size(), -1, true)
	WorkerThreadPool.wait_for_group_task_completion(g)
	for p in list:
		pieces[p.key] = p; p.plan(world); made += 1
		while not p.steps.is_empty(): (p.steps.pop_front() as Callable).call()
	_apply_lamps(world.lamp_picture(_all_lamps(), _window(at)), _window(at))

func _exit_tree() -> void:
	for p: CityPiece in pieces.values(): p.cancelled = true
	for t: int in _tasks: WorkerThreadPool.wait_for_task_completion(t)
	if _region_task >= 0: WorkerThreadPool.wait_for_task_completion(_region_task)
	if _lamp_task >= 0: WorkerThreadPool.wait_for_task_completion(_lamp_task)

func update(at: Vector2) -> void:
	var t0 := Time.get_ticks_usec()
	_finish()
	var c := key_of(at)
	for k: Vector2i in pieces.keys():
		if maxi(absi(k.x - c.x), absi(k.y - c.y)) > RINGS + 1: _remove(k)
	if _tasks.size() < JOBS:
		var best: Variant = null; var bd := INF
		for x in range(-RINGS, RINGS + 1):
			for y in range(-RINGS, RINGS + 1):
				var k := c + Vector2i(x, y)
				if pieces.has(k): continue
				var d := ((Vector2(k) + Vector2(0.5, 0.5)) * CityPiece.SIZE).distance_to(at)
				if d < bd: bd = d; best = k
		if best != null:
			var p := CityPiece.new(best); pieces[best] = p
			_tasks[WorkerThreadPool.add_task(p.make.bind(world.pack, net, lib, world.mats(), seed_, true), false, "city piece")] = p
	if _region_task < 0 and at.distance_to((world.graph as CityGraph).centre) > REGION_STEP:
		_region_task = WorkerThreadPool.add_task(func() -> void: _region_next = CityGraph.new(world.pack, net, at, REGION), true, "lanes")
	if _lamps_dirty and _lamp_task < 0:
		_lamps_dirty = false; var l := _all_lamps(); var w := _window(at)
		_lamp_task = WorkerThreadPool.add_task(func() -> void: _lamp_next = [world.lamp_picture(l, w), w], false, "lamp light")
	## Put new pieces into the scene, nearest first, until this frame's share is used up. Always at least one step.
	while true:
		var next: CityPiece = null; var nd := INF
		for p: CityPiece in pieces.values():
			if p.steps.is_empty(): continue
			var d := p.rect.get_center().distance_squared_to(at)
			if d < nd: nd = d; next = p
		if next == null: break
		(next.steps.pop_front() as Callable).call()
		if next.steps.is_empty(): _lamps_dirty = true
		if Time.get_ticks_usec() - t0 > BUDGET_US: break
	if not _drop.is_empty() and Time.get_ticks_usec() - t0 < BUDGET_US:
		var n: Node = _drop.pop_back()
		if is_instance_valid(n): n.free()
	worst_us = maxi(worst_us, Time.get_ticks_usec() - t0)

func _finish() -> void:
	for t: int in _tasks.keys():
		if not WorkerThreadPool.is_task_completed(t): continue
		WorkerThreadPool.wait_for_task_completion(t); var p: CityPiece = _tasks[t]; _tasks.erase(t)
		if pieces.get(p.key) == p and p.ready: p.plan(world); made += 1
		return                       # one per frame
	if _region_task >= 0 and WorkerThreadPool.is_task_completed(_region_task):
		WorkerThreadPool.wait_for_task_completion(_region_task); _region_task = -1; world.swap_graph(_region_next); _region_next = null
	elif _lamp_task >= 0 and WorkerThreadPool.is_task_completed(_lamp_task):
		WorkerThreadPool.wait_for_task_completion(_lamp_task); _lamp_task = -1; _apply_lamps(_lamp_next[0], _lamp_next[1]); _lamp_next = []

func _remove(k: Vector2i) -> void:
	var p: CityPiece = pieces[k]; pieces.erase(k); _lamps_dirty = true
	## Hide at once, free its nodes one at a time.
	if p.root != null and p.root.is_inside_tree(): p.root.visible = false; _drop.append(p.root); _drop.append_array(p.root.get_children()); p.root = null
	p.free_nodes()

func _window(at: Vector2) -> Rect2: return Rect2((Vector2(key_of(at)) + Vector2(0.5, 0.5)) * CityPiece.SIZE - Vector2(330, 330), Vector2(660, 660))
func _all_lamps() -> Array:
	var o: Array = []
	for p: CityPiece in pieces.values(): if p.steps.is_empty() and p.root != null: o.append_array(p.lamps)
	return o
func _apply_lamps(img: Image, w: Rect2) -> void: world.set_lamp_picture(img, w)
func idle() -> bool:
	if _tasks.size() > 0 or _region_task >= 0 or _lamp_task >= 0 or _drop.size() > 0: return false
	for p: CityPiece in pieces.values(): if not p.steps.is_empty(): return false
	return true
