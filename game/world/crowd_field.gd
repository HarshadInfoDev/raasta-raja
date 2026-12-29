class_name CrowdField
extends Node3D
## People on the pavements. Everybody is one instance in a few MultiMeshes; the handful nearest the player is
## swapped for full `Person` characters when that class is part of the project. They only ever use pavements
## and step back from the player.

class Walker:
	var edge: RoadLayout.Edge
	var side: float
	var s: float
	var out: float
	var speed: float               ## 0 stands
	var dir: float
	var kind: int
	var rank: float               ## 0..1, people with a rank above the density stay at home
	var phase: float
	var push := Vector3.ZERO
	var pos: Vector3
	var yaw: float
	var stand_yaw: float
	var twin: Node3D
	var xf: Transform3D
	var tint: Color
	var out_now := true
const NEAR := 24.0
const FAR := 95.0                  ## nobody is drawn beyond this
const POOL := 6
var player: Node3D
var walkers: Array[Walker] = []
## Set false before build to keep only the instanced crowd (tests and low-end phones).
static var person_allowed := true
var uses_person := false
var _mm: Array[MultiMesh] = []
var _nodes: Array[MultiMeshInstance3D] = []
var _rng := RandomNumberGenerator.new()
var _pool: Array[Node3D] = []
var _density := 1.0
var _limit := 1.0
var _turn := 0
var _n: PackedInt32Array = [0, 0, 0, 0]
var _swap := 0.0

func setup(w: CityWorld, mat: Material, seed: int) -> void:
	_rng.seed = seed
	var n := w.pack.crowd; var places: Array = []
	for e in w.layout.edges:
		for side: float in [-1.0, 1.0]:
			var weight := {"market": 3.0, "main": 2.0, "cross": 1.8, "lane": 1.6, "pol": 1.4}.get(e.cls, 0.9) as float
			places.append([e, side, (e.length - e.cut_a - e.cut_b) * weight])
	var sum := 0.0
	for p: Array in places: sum += p[2]
	var counts := [0, 0, 0, 0]
	for i in n:
		var r := _rng.randf() * sum; var pick: Array = places[-1]
		for p: Array in places:
			r -= p[2]
			if r <= 0.0: pick = p; break
		var k := Walker.new(); k.edge = pick[0]; k.side = pick[1]; k.s = _rng.randf_range(k.edge.cut_a, k.edge.length - k.edge.cut_b)
		k.out = maxf(k.edge.pavement - 0.5 - _rng.randf() * maxf(k.edge.pavement - 1.6, 0.0) * 0.35, 0.4); k.kind = _rng.randi() % 4
		k.speed = 0.0 if _rng.randf() < 0.32 else _rng.randf_range(0.75, 1.35); k.dir = 1.0 if _rng.randf() < 0.5 else -1.0; k.phase = _rng.randf(); k.stand_yaw = _rng.randf() * TAU; k.tint = Color.from_hsv(_rng.randf(), _rng.randf_range(0.2, 0.7), _rng.randf_range(0.42, 0.8))
		k.rank = _rng.randf(); counts[k.kind] += 1; walkers.append(k)
	for k in 4:
		var m := ArrayMesh.new(); w.builder.props.walker(k).surface(m, mat)
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = m; mm.instance_count = maxi(counts[k], 1); mm.visible_instance_count = 0; _mm.append(mm)
		var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.custom_aabb = AABB(Vector3(-400, -5, -400), Vector3(800, 20, 800)); node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON; add_child(node); _nodes.append(node)
	for k in walkers: _step(k, 0.0)
	if not person_allowed: return
	for c in ProjectSettings.get_global_class_list():
		if c["class"] == &"Person":
			var script: GDScript = load(c.path)
			for i in POOL:
				var p: Node3D = script.new(); add_child(p); p.call("setup", seed + i * 31, "pedestrian"); p.visible = false; _pool.append(p)
			uses_person = true

func set_density(d: float) -> void: _density = d; _apply()
func set_limit(l: float) -> void: _limit = l; _apply()
func set_shadows(on: bool) -> void:
	for n in _nodes: n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
func _apply() -> void:
	var share := clampf(_density * _limit, 0.0, 1.0)
	for k in walkers:
		k.out_now = k.rank < share
		if not k.out_now and k.twin != null: k.twin.visible = false; _pool.append(k.twin); k.twin = null

func _process(dt: float) -> void:
	var h := minf(dt, 0.05)
	## Far walkers move every fourth frame, near ones every frame. Only those in range fill the instance lists.
	_turn = (_turn + 1) % 4
	var at := player.global_position if player != null and is_instance_valid(player) else Vector3.ZERO
	_n.fill(0)
	for i in walkers.size():
		var k := walkers[i]
		if not k.out_now: continue
		var dx := absf(k.pos.x - at.x); var dz := absf(k.pos.z - at.z)
		if dx < 40.0 and dz < 40.0 and player != null:
			var d := k.pos - at; d.y = 0.0
			if d.length() < 2.4: k.push += (d.normalized() if d.length() > 0.01 else Vector3.RIGHT) * 2.2 * h
			else: k.push = k.push.move_toward(Vector3.ZERO, 0.5 * h)
			_step(k, h)
		elif i % 4 == _turn: _step(k, h * 4.0)
		if k.twin == null and dx < FAR and dz < FAR:
			var mm := _mm[k.kind]; var n := _n[k.kind]; _n[k.kind] = n + 1
			mm.set_instance_transform(n, k.xf); mm.set_instance_custom_data(n, Color(k.tint.r, k.tint.g, k.tint.b, k.phase if k.speed > 0.0 else 0.0))
	for i in _mm.size(): _mm[i].visible_instance_count = _n[i]
	_swap -= dt
	if uses_person and player != null and _swap <= 0.0: _swap = 0.4; _assign(at)

func _step(k: Walker, dt: float) -> void:
	k.s += k.speed * k.dir * dt
	if k.s > k.edge.length - k.edge.cut_b - 0.5: k.dir = -1.0
	elif k.s < k.edge.cut_a + 0.5: k.dir = 1.0
	k.phase = fposmod(k.phase + k.speed * dt * 0.75, 1.0)
	var p := k.edge.off(k.s, k.side * (k.edge.half + k.out)); k.pos = Vector3(p.x, 0.15, p.y) + k.push.limit_length(1.2)
	var d := k.edge.dir(k.s) * k.dir; var yaw := atan2(-d.x, -d.y) if k.speed > 0.0 else k.stand_yaw
	k.yaw = rotate_toward(k.yaw, yaw, 4.0 * dt) if dt > 0.0 else yaw
	k.xf = Transform3D(Basis(Vector3.UP, k.yaw), k.pos)
	if k.twin != null: k.twin.global_transform = k.xf

func _assign(at: Vector3) -> void:
	for k in walkers:
		if k.twin != null and k.pos.distance_to(at) > NEAR + 3.0: k.twin.visible = false; _pool.append(k.twin); k.twin = null
	if _pool.is_empty(): return
	for k in walkers:
		if k.twin == null and k.out_now and k.pos.distance_to(at) < NEAR:
			k.twin = _pool.pop_back(); k.twin.visible = true; k.twin.call("play", "walk" if k.speed > 0.0 else "idle")
			if _pool.is_empty(): return
