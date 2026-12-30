class_name TrafficField
extends Node3D
## Pooled traffic. Each vehicle follows a lane or junction connector, keeps its gap (intelligent driver model),
## waits for lights, claims a junction before entering it, goes round a stopped player or cow when there is room,
## and is moved as a kinematic body. Drawn with one MultiMesh per vehicle type.

signal cut_off(who: Agent)       ## has to brake hard for the player

## length, width, wheelbase, height, acceleration, speed factor
const KINDS: Dictionary = {
	"car": [3.76, 1.66, 2.35, 1.5, 1.9, 1.0], "car_tall": [3.76, 1.66, 2.35, 1.6, 1.9, 1.0], "auto": [2.68, 1.34, 2.0, 1.75, 1.5, 0.82],
	"bike": [1.96, 0.72, 1.28, 1.6, 2.6, 1.08], "scooter": [1.84, 0.72, 1.24, 1.6, 2.2, 0.95], "bus": [9.0, 2.40, 5.4, 2.9, 1.1, 0.85], "tempo": [3.66, 1.52, 2.35, 1.9, 1.5, 0.88]}
const TINTS: Array = [Color(0.78, 0.78, 0.76), Color(0.70, 0.71, 0.72), Color(0.10, 0.11, 0.13), Color(0.45, 0.06, 0.06), Color(0.10, 0.19, 0.38), Color(0.50, 0.47, 0.42), Color(0.30, 0.33, 0.35), Color(0.62, 0.42, 0.10)]
const SLOTS := 16                ## per vehicle type
const KEEP := 165.0              ## vehicles further from the player are recycled
const LOOK := 45.0
const SOLID := 70.0
const CUT_OFF_ACC := -5.0        ## m/s2; nobody brakes like this for a player who drives sensibly
const BRAKE := 2.6               ## comfortable braking

class Agent:
	var kind: String
	var length: float
	var width: float
	var wb: float
	var accel: float
	var pace: float
	var seg: RoadGraph.Seg
	var prev: RoadGraph.Seg
	var conn: RoadGraph.Seg      ## where to go at the end of this lane
	var ghost: RoadGraph.Seg     ## lane being left during a lane change
	var s: float
	var v: float
	var lat: float               ## metres right of the lane line
	var lat_home: float
	var lat_goal: float
	var claim: RoadGraph.Seg
	var wait: float
	var light_wait: bool
	var red_queue: bool          ## at a red light, or behind somebody who is
	var slot: int
	var body: AnimatableBody3D
	var xf: Transform3D
	var think: float
	var tint: Color
	var stuck: float             ## seconds standing still for a reason other than a red light
	var room_blocked: bool
	var acc: float               ## result of the last look
	var gap: float = 1e6
	var lead_v: float
	var odd: bool                ## which half looks around on this tick
	var eager := true            ## looks on every tick: just arrived, or waiting to enter a junction
	var brake: bool
	var hold: bool               ## stands still after a crash until the scene is cleared
	var solid := true            ## its body stands where it is drawn

class Obstacle:
	var pos: Vector3
	var vel: Vector3
	var hw: float
	var hl: float
	var owner: Object
	var soon := false               ## not there yet: where the player will be in a moment
	var now := Vector3.ZERO         ## where he is meanwhile
## A vehicle with right of way. Others pull to the left and let it by.
class Siren:
	var pos: Vector3
	var dir := Vector3.FORWARD
	var on := false
class Cow:
	var edge: RoadLayout.Edge
	var side: float
	var s: float
	var out: float
	var home: float
	var dir: float = 1.0
	var timer: float
	var walking: bool
	var body: AnimatableBody3D
	var phase: float
	var yaw: float
	var pos: Vector3

var player: Node3D
var agents: Array[Agent] = []
var cows: Array[Cow] = []
var enabled := true
var _world: CityWorld
var _g: RoadGraph
var _rng := RandomNumberGenerator.new()
var _mm: Dictionary = {}
var _slots: Dictionary = {}        ## kind -> agents in instance order, so only live instances are drawn
var _cow_mm: MultiMesh
var _claims: Dictionary = {}       ## node name -> Array[Agent]
var _pool: Dictionary = {}         ## kind -> spare bodies
var _density := 1.0
var _limit := 1.0
var _used: Array[RoadGraph.Seg] = []
var _obs: Array[Obstacle] = []
## Set by an incident: solid things on the road, a zone to crawl through (x, z, radius, m/s), vehicles with a siren.
var marks: Array[Obstacle] = []
var slow_zone := Vector4.ZERO
var sirens: Array[Siren] = []
var _last_player := Vector3.INF
var _beams: MultiMesh
var _beam_node: MultiMeshInstance3D
var _beam_mat: ShaderMaterial
var _filled := false
var _odd := false
var _born := 0
const HIDDEN := Transform3D(Basis.IDENTITY, Vector3(0, -300, 0))

func setup(w: CityWorld, mat: Material, seed: int) -> void:
	_world = w; _g = w.graph; _rng.seed = seed
	var kit := w.builder.props
	var meshes := {"car": kit.car(false), "car_tall": kit.car(true), "auto": kit.auto(), "bike": kit.bike(true), "scooter": kit.scooter(true), "bus": kit.bus(), "tempo": kit.tempo()}
	for k: String in KINDS:
		_mm[k] = _multi(meshes[k], mat, SLOTS if k != "bus" else 4); _slots[k] = []; _pool[k] = []; (_mm[k] as MultiMesh).visible_instance_count = 0
	_cow_mm = _multi(kit.cow(), mat, maxi(w.pack.cows, 1)); _nodes.pop_back()   # cows stay where they live
	for i in w.pack.cows: _add_cow(i)
	_make_beams()

func _multi(b: MeshBuf, mat: Material, n: int) -> MultiMesh:
	var m := ArrayMesh.new(); b.surface(m, mat); ShadeCard.add_to(m, m.get_aabb().grow(-0.05))
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = m; mm.instance_count = n
	for i in n: mm.set_instance_transform(i, HIDDEN); mm.set_instance_custom_data(i, Color(0.7, 0.7, 0.7, 0))
	var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.layers = 1 | CityWorld.MIRROR_LAYER; node.custom_aabb = _world.draw_box(Vector3.ZERO, 0.0); add_child(node); _nodes.append(node)
	return mm

func _make_beams() -> void:
	## A soft card of lit dust ahead of each vehicle and a warm pool on the road. Two quads each.
	_beam_mat = ShaderMaterial.new(); _beam_mat.shader = load("res://world/shaders/headbeam.gdshader")
	var m := ArrayMesh.new(); var a := []; a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.5, 0.03, -0.3), Vector3(0.5, 0.03, -0.3), Vector3(2.4, 0.03, -11), Vector3(-2.4, 0.03, -11), Vector3(0, 0.55, 0), Vector3(0, 0.85, 0), Vector3(0, 1.7, -7), Vector3(0, 0.05, -7), Vector3(-0.35, 0.7, 0), Vector3(0.35, 0.7, 0), Vector3(1.7, 0.6, -7), Vector3(-1.7, 0.6, -7)])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1), Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)])
	a[Mesh.ARRAY_COLOR] = PackedColorArray([Color(2.4, 0, 0), Color(2.4, 0, 0), Color(2.4, 0, 0), Color(2.4, 0, 0), Color(1, 0, 0), Color(1, 0, 0), Color(1, 0, 0), Color(1, 0, 0), Color(1, 0, 0), Color(1, 0, 0), Color(1, 0, 0), Color(1, 0, 0)])
	a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3, 4, 5, 6, 4, 6, 7, 8, 9, 10, 8, 10, 11])
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_beams = MultiMesh.new(); _beams.transform_format = MultiMesh.TRANSFORM_3D; _beams.mesh = m; _beams.instance_count = 40; _beams.visible_instance_count = 0
	_beam_node = MultiMeshInstance3D.new(); _beam_node.multimesh = _beams; _beam_node.material_override = _beam_mat; _beam_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _beam_node.custom_aabb = _world.draw_box(Vector3.ZERO, 0.0); _beam_node.visible = false
	_beam_node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(_beam_node)

func set_beams(on: bool, strength: float) -> void:
	_beam_node.visible = on; _beam_mat.set_shader_parameter("strength", strength)
func set_density(d: float) -> void: _density = clampf(d, 0.0, 1.2)
func set_limit(l: float) -> void: _limit = l
func wanted() -> int: return int(roundf(_world.pack.max_traffic * _density * _limit))

# ---- tick ----

func _physics_process(dt: float) -> void: if enabled: tick(dt)

func tick(dt: float) -> void:
	_populate()
	for s in _used: s.users.clear()
	_used.clear()
	for a in agents: _register(a.seg, a.s, a); if a.ghost != null: _register(a.ghost, a.ghost.project(a.xf.origin, a.s).x, a)
	_obstacles(dt)
	## Everybody moves every tick, but looks around only every second one: half of them now, half next time.
	_odd = not _odd
	for a in agents:
		if a.odd == _odd or a.eager: a.eager = false; _look(a)
		_move(a, dt)
	var at := focus()
	for a in agents: _pose(a, at)
	for c in cows: _move_cow(c, dt)
	if _beam_node.visible:
		var n := mini(agents.size(), 40); _beams.visible_instance_count = n
		for i in n: _beams.set_instance_transform(i, agents[i].xf * Transform3D(Basis.IDENTITY, Vector3(0, 0, -agents[i].length * 0.5)))

func _register(s: RoadGraph.Seg, at: float, a: Agent) -> void:
	if s.users.is_empty(): _used.append(s)
	s.users.append([at, a])

func _obstacles(dt: float) -> void:
	_obs.clear()
	if player != null and is_instance_valid(player):
		var p := player.global_position
		var o := Obstacle.new(); o.pos = p; o.hw = 0.72; o.hl = 1.35; o.owner = player
		if "linear_velocity" in player: o.vel = player.get("linear_velocity")
		elif _last_player != Vector3.INF: o.vel = (p - _last_player) / dt
		_last_player = p; _obs.append(o)
		if o.vel.length() > 2.0:       # also where the player will be in a moment
			var f := Obstacle.new(); f.pos = p + o.vel * 0.7; f.vel = o.vel; f.hw = o.hw; f.hl = o.hl; f.owner = player; f.now = p; f.soon = true; _obs.append(f)
	for c in cows:
		var o := Obstacle.new(); o.pos = c.pos; o.hw = 0.5; o.hl = 1.2; o.owner = c; _obs.append(o)
	_obs.append_array(marks)
	for a in agents:       # somebody swinging out over the middle to pass an obstacle
		if not a.seg.is_conn and a.seg.right_lane == null and a.lat > a.seg.edge.lane_w * 0.5 - a.width * 0.5 + 0.30:
			var o := Obstacle.new(); o.pos = a.xf.origin; o.hw = a.width * 0.5; o.hl = a.length * 0.5 + 2.0; o.owner = a; _obs.append(o)

## Decides: lane position to aim for, right of way, and how hard to push or brake until the next look.
func _look(a: Agent) -> void:
	var v0 := a.seg.limit * a.pace
	if slow_zone.z > 0.0 and Vector2(a.xf.origin.x - slow_zone.x, a.xf.origin.z - slow_zone.y).length_squared() < slow_zone.z * slow_zone.z: v0 = minf(v0, slow_zone.w)
	var bend := a.seg.dir(a.s + 1.0).angle_to(a.seg.dir(minf(a.s + 9.0, a.seg.length)))
	if bend > 0.08: v0 = minf(v0, sqrt(2.0 * 8.0 / bend))
	for b in a.seg.breakers:
		var d := b - a.s
		if d > -1.5 and d < 30.0: v0 = minf(v0, sqrt(12.0 + 2.0 * 1.8 * maxf(d - 1.0, 0.0)))
	var nose := a.s + a.length * 0.5
	var gap := 1e6; var lv := 0.0
	## Vehicle in front, through the junction ahead if needed.
	var best := _ahead(a, a.seg, a.s, 0.0)
	if not a.seg.is_conn:
		v0 = minf(v0, sqrt(a.conn.limit * a.conn.limit + 2.0 * 1.7 * maxf(a.seg.length - a.s, 0.0)))
		if best[1] == null and a.seg.length - a.s < LOOK:
			best = _ahead(a, a.conn, -1.0, a.seg.length - a.s)
			for c in a.seg.outs:          # neighbours that just peeled off from the same lane
				if c == a.conn: continue
				for u: Array in c.users:
					var o: Agent = u[1]
					if o != a and u[0] - o.length * 0.5 < 4.5 and a.seg.length - a.s + u[0] < best[0]: best = [a.seg.length - a.s + u[0], o]
			if best[1] == null: best = _ahead(a, a.conn.to_lane, -1.0, a.seg.length - a.s + a.conn.length)
	elif best[1] == null: best = _ahead(a, a.seg.to_lane, -1.0, a.seg.length - a.s)
	if best[1] != null: gap = best[0] - (a.length + (best[1] as Agent).length) * 0.5; lv = (best[1] as Agent).v
	## Stop line.
	a.light_wait = false; a.room_blocked = false
	if not a.seg.is_conn:
		var to_line := a.seg.stop_s - nose
		if a.claim == null and to_line < 10.0 + a.v * a.v / (2.0 * BRAKE) + 3.0:
			if to_line > -1.0 and _may_enter(a, to_line): a.claim = a.conn; _claim_list(a.conn.node).append(a)
			a.eager = a.claim == null and not a.light_wait
			if a.claim == null and to_line < gap: gap = maxf(to_line + 0.9, 0.05); lv = 0.0
		elif a.claim != null and _g.light_for(a.seg) == 2 and to_line > 1.0 and to_line > a.v * a.v / (2.0 * 5.0): _drop_claim(a)
	a.red_queue = a.light_wait or (best[1] != null and (best[1] as Agent).seg == a.seg and (best[1] as Agent).red_queue)
	## Player, cows and vehicles that swing out.
	a.lat_goal = a.lat_home; var by_player := false
	for o in _obs:
		if o.owner == a: continue
		## Where the player will be matters to whoever he comes towards or crosses, never to somebody he is catching up
		## with: that one would stop dead right in front of him.
		if o.soon and (o.now - a.xf.origin).dot(a.xf.basis.z) > 0.0 and o.vel.dot(a.xf.basis.z) < -0.7 * o.vel.length(): continue
		var dx := o.pos - a.xf.origin
		if dx.length_squared() > LOOK * LOOK or dx.dot(a.xf.basis.z) > a.length + 5.0: continue
		var base := 0.0; var sg := a.seg; var q := sg.project(o.pos, a.s if not sg.is_conn else -1.0)
		if q.x > sg.length + 0.5 or (q.z > 7.0 and sg != a.conn):
			var nx: RoadGraph.Seg = a.conn if not sg.is_conn else sg.to_lane
			base = sg.length; sg = nx; q = sg.project(o.pos)
			if q.x > sg.length + 0.5 and sg.is_conn: base += sg.length; sg = sg.to_lane; q = sg.project(o.pos)
		if q.z > 7.0 or q.x < -3.0 and base > 0.0: continue
		var ds := base + q.x - a.s
		if ds < -(a.length * 0.5 + o.hl + 0.4) or ds > LOOK: continue
		var along := o.vel.dot(sg.dir(clampf(q.x, 0.0, sg.length)))
		var need := a.width * 0.5 + o.hw + 0.38
		if absf(q.y - a.lat_home) < need and along < 2.5 and not (o.owner is Agent):
			var room := a.seg.edge.lane_w * 0.5 - a.width * 0.5 if not a.seg.is_conn else 0.4
			var go := q.y + need + 0.06
			var lim := room + 0.5
			if go > lim and ds < 30.0 and _right_clear(a): lim = room + a.seg.edge.lane_w * 0.9
			if go <= lim: a.lat_goal = maxf(a.lat_goal, go)
			elif q.y - need - 0.06 >= -room - 0.15: a.lat_goal = q.y - need - 0.06
		if absf(q.y - a.lat) < need - 0.10:
			var g2 := ds - a.length * 0.5 - o.hl
			if ds > 0.0 and g2 < gap: gap = maxf(g2, 0.02); lv = clampf(along, 0.0, 30.0); by_player = o.owner == player
	for s in sirens:
		if not s.on or a.seg.is_conn: continue
		var r := a.xf.origin - s.pos; var ahead := r.dot(s.dir)
		if ahead < -4.0 or ahead > 45.0 or (r - s.dir * ahead).length_squared() > 49.0 or a.xf.basis.z.dot(s.dir) > -0.5: continue
		a.lat_goal = -(a.seg.edge.lane_w * 0.5 - a.width * 0.5 + 0.25); v0 = minf(v0, 2.6 if ahead > 14.0 else 0.4)
	## Intelligent driver model.
	var acc: float
	var dv := a.v - lv
	var want := 1.7 + a.v * 1.05 + a.v * dv / (2.0 * sqrt(a.accel * BRAKE))
	acc = a.accel * (1.0 - pow(a.v / maxf(v0, 0.5), 4.0))
	if gap < 200.0: acc -= a.accel * pow(maxf(want, 0.0) / maxf(gap, 0.15), 2.0)
	var calm := a.acc >= CUT_OFF_ACC
	a.acc = clampf(acc, -8.0, a.accel); a.gap = gap; a.lead_v = lv
	if a.hold: a.acc = -8.0
	if by_player and calm and a.acc < CUT_OFF_ACC and a.v > 3.0: cut_off.emit(a)

func _move(a: Agent, dt: float) -> void:
	a.v = maxf(a.v + a.acc * dt, 0.0)
	if a.gap < 0.25: a.v = 0.0
	if a.gap < 200.0: a.v = minf(a.v, maxf(a.gap, 0.0) / dt)
	a.s += a.v * dt
	a.gap -= maxf(a.v - a.lead_v, 0.0) * dt      # until the next look; never assume the gap grew
	var rate := minf(0.35 + a.v * 0.32, 1.5) * dt
	a.lat = move_toward(a.lat, a.lat_goal, rate)
	if a.ghost != null and absf(a.lat - a.lat_home) < 0.5: a.ghost = null
	a.wait = a.wait + dt if a.v < 0.3 else 0.0
	a.stuck = a.stuck + dt if a.v < 0.3 and not a.red_queue else 0.0
	var brake := a.acc < -0.7 or a.v < 0.2
	if brake != a.brake: a.brake = brake; _dress(a)
	a.think -= dt
	if a.think <= 0.0: a.think = _rng.randf_range(1.5, 4.0); _consider_lane(a, a.gap, a.lead_v)
	if a.s > a.seg.length: _advance(a)
	if a.claim != null and a.claim != a.seg and a.claim != a.conn and a.s - a.length * 0.5 > 0.3: _drop_claim(a)

func _dress(a: Agent) -> void:
	(_mm[a.kind] as MultiMesh).set_instance_custom_data(a.slot, Color(a.tint.r, a.tint.g, a.tint.b, 1.0 if a.brake else 0.0))

func _ahead(a: Agent, sg: RoadGraph.Seg, from: float, base: float) -> Array:
	var bd := 1e6; var bo: Agent = null
	for u: Array in sg.users:
		if u[1] == a: continue
		var d: float = u[0] - from if base == 0.0 else base + u[0]
		if (u[0] > from or (base == 0.0 and u[0] == from and u[1].slot > a.slot)) and d < bd and d < LOOK + 10.0:
			## Slim vehicles far to one side do not block, but still share the lane.
			bd = d; bo = u[1]
	return [bd, bo]

func _advance(a: Agent) -> void:
	var over := a.s - a.seg.length
	a.prev = a.seg; a.ghost = null
	if a.seg.is_conn: a.seg = a.seg.to_lane; a.conn = _choose(a, a.seg)
	else: a.seg = a.conn
	a.s = over

func _choose(a: Agent, lane: RoadGraph.Seg) -> RoadGraph.Seg:
	var pick: Array = []; var sum := 0.0
	for c in lane.outs:
		if a.kind == "bus" and not c.bus_ok: continue
		var w := 3.0 if c.turn == RoadGraph.Turn.STRAIGHT else (1.2 if c.turn != RoadGraph.Turn.UTURN else (0.25 if a.kind != "bus" else 0.0))
		if w > 0.0: pick.append([c, w]); sum += w
	if pick.is_empty(): return lane.outs[0]
	var r := _rng.randf() * sum
	for p: Array in pick:
		r -= p[1]
		if r <= 0.0: return p[0]
	return pick[-1][0]

func _claim_list(node: String) -> Array:
	if not _claims.has(node): _claims[node] = []
	return _claims[node]

func _drop_claim(a: Agent) -> void:
	_claim_list(a.claim.node).erase(a); a.claim = null

func _may_enter(a: Agent, _to_line: float) -> bool:
	var c := a.conn
	if _g.light_for(a.seg) != 0: a.light_wait = true; return false
	var list := _claim_list(c.node)
	for s in sirens:
		if s.on and (a.xf.origin - s.pos).normalized().dot(s.dir) > -0.2 and (a.seg.dir(a.s)).dot(s.dir) < 0.7:
			var j: RoadLayout.JNode = _g.layout.nodes[c.node]
			if Vector2(s.pos.x, s.pos.z).distance_to(j.pos) < 45.0: return false
	## In turn: a vehicle behind may not take the junction first, or it and the one in front wait for each other for ever.
	for u: Array in a.seg.users:
		var o: Agent = u[1]
		if o != a and o.seg == a.seg and o.s > a.s and o.claim == null: return false
	if player != null and is_instance_valid(player):
		var p := a.seg.project(player.global_position, a.s)
		if p.x > a.s and p.x < a.seg.length and p.z < 1.0: return false
	## Never block the box: there must be space on the far side for everybody already going there and for us.
	var room := 1e6; var moving := true
	for u: Array in c.to_lane.users:
		var o: Agent = u[1]; var rear: float = u[0] - o.length * 0.5
		if rear < room: room = rear; moving = o.v > 3.5
	for o: Agent in list:
		if o.claim != null and o.claim.to_lane == c.to_lane and o.seg != c.to_lane: room -= o.length + 2.2
	if room < a.length + 2.5 and not moving: a.room_blocked = true; return false
	for o: Agent in list:
		if o.claim != null and c.conflicts.has(o.claim.id): return false
	## Whoever has waited long at another arm goes first.
	for s: RoadGraph.Seg in _used:
		if s.is_conn or s.end_node != c.node or s == a.seg: continue
		for u: Array in s.users:
			var o: Agent = u[1]
			if o.seg == s and o.wait > 6.0 and o.wait > a.wait and not o.light_wait and not o.room_blocked and o.claim == null and c.conflicts.has(o.conn.id) and s.length - o.s < 9.0: return false
	## The player inside the junction has right of way.
	if player != null and is_instance_valid(player):
		var j: RoadLayout.JNode = _g.layout.nodes[c.node]; var p := player.global_position
		if Vector2(p.x, p.z).distance_to(j.pos) < j.reach * 0.8:
			var q := c.project(p)
			if q.z < 3.0 and _obs.size() > 0 and _obs[0].vel.length() > 0.5: return false
	return true

## May this vehicle use the space on its right for a moment?
func _right_clear(a: Agent) -> bool:
	if a.seg.is_conn or a.seg.edge.one_way or a.seg.length - a.s < 14.0: return false
	if a.seg.right_lane != null:
		for u: Array in a.seg.right_lane.users: if u[1] != a and absf(u[0] - a.s) < 11.0 + a.v: return false
		return true
	if a.seg.edge.median > 0.0: return false
	var e := a.seg.edge
	for s in _used:
		if s.is_conn:
			if s.to_lane.edge == e and s.to_lane.forward != a.seg.forward and s.to_lane.right_lane == null:
				for u: Array in s.users: if a.seg.length - a.s < 45.0: return false
			continue
		if s.edge != e or s.forward == a.seg.forward or s.right_lane != null: continue
		for u: Array in s.users:
			var d: float = s.length - u[0] - a.s
			if d > -8.0 and d < 48.0: return false
	return true

func _consider_lane(a: Agent, gap: float, lv: float) -> void:
	if a.seg.is_conn or a.ghost != null or a.claim != null or a.s < 14.0 or a.seg.length - a.s < 34.0 or a.v < 1.5: return
	if absf(a.lat - a.lat_home) > 0.2: return
	if not (gap < 18.0 and lv < a.seg.limit * 0.75) and _rng.randf() > 0.08: return
	for t: RoadGraph.Seg in [a.seg.left_lane, a.seg.right_lane]:
		if t == null: continue
		var at := t.project(a.xf.origin, a.s).x; var ok := true
		for u: Array in t.users:
			var o: Agent = u[1]; var d: float = u[0] - at; var half := (a.length + o.length) * 0.5
			if d > 0.0 and d < half + 6.0 + maxf(a.v - o.v, 0.0) * 2.5: ok = false
			if d <= 0.0 and -d < half + 6.0 + maxf(o.v - a.v, 0.0) * 3.0: ok = false
		for o in _obs: if o.owner != a and o.pos.distance_to(a.xf.origin) < 16.0: ok = false
		if not ok: continue
		a.ghost = a.seg; a.prev = null
		a.lat += a.seg.edge.lane_w * (-1.0 if t.index > a.seg.index else 1.0)
		a.seg = t; a.s = at; a.conn = _choose(a, t)
		## Seen by those behind in the new lane from this very tick.
		_register(t, at, a)
		return

func _at(a: Agent, s: float) -> Vector3:
	var sg := a.seg; var q := s
	if s < 0.0 and a.prev != null: sg = a.prev; q = sg.length + s
	elif s > sg.length: q = s - sg.length; sg = a.conn if not sg.is_conn else sg.to_lane
	return sg.beside(q, a.lat)

func _pose(a: Agent, player_at: Vector3) -> void:
	var f := _at(a, a.s + a.wb * 0.5); var r := _at(a, a.s - a.wb * 0.5)
	var d := f - r
	if d.length_squared() < 0.01: d = a.seg.dir(a.s)
	f.y += _bump(a, a.s + a.wb * 0.5); r.y += _bump(a, a.s - a.wb * 0.5); d.y = f.y - r.y
	a.xf = Transform3D(Basis.looking_at(d.normalized(), Vector3.UP), (f + r) * 0.5)
	## Only the player can touch traffic, so only vehicles near the player need a body in the right place.
	if a.xf.origin.distance_squared_to(player_at) < SOLID * SOLID: a.body.global_transform = a.xf; a.solid = true
	elif a.solid: a.body.global_transform = HIDDEN; a.solid = false
	_mm[a.kind].set_instance_transform(a.slot, a.xf)

func _bump(a: Agent, s: float) -> float:
	for b in a.seg.breakers:
		if absf(b - s) < 0.9: var k := cos((b - s) / 0.9 * PI * 0.5); return RoadMesher.BREAKER_H * k * k
	return 0.0

# ---- population ----

func focus() -> Vector3: return player.global_position if player != null and is_instance_valid(player) else _world.spawn_transform().origin

var _nodes: Array[MultiMeshInstance3D] = []
var _near_lanes: Array[RoadGraph.Seg] = []
var _near_at := Vector3.INF
## The lanes a vehicle could appear on, and the box everything is drawn in, looked up again every 30 m.
func _look_round(at: Vector3) -> void:
	if at.distance_to(_near_at) < 30.0: return
	_near_at = at; _near_lanes.clear()
	for l in _g.lanes:
		if l.length < 34.0: continue
		for i in range(0, l.pts.size(), 8): if l.pts[i].distance_to(at) < KEEP + 30.0: _near_lanes.append(l); break
	var b := _world.draw_box(at, KEEP + 60.0)
	for n in _nodes: n.custom_aabb = b
	_beam_node.custom_aabb = b

func _populate() -> void:
	var at := focus(); _look_round(at)
	for i in range(agents.size() - 1, -1, -1):
		var a := agents[i]; var d := a.xf.origin.distance_to(at)
		if d > KEEP or (agents.size() > wanted() and d > 95.0) or (a.stuck > 40.0 and d > 60.0 and not _visible(a.xf.origin)): _remove(i)
	var n := wanted() - agents.size()
	if n <= 0: _filled = true; return
	for i in (n if not _filled else 1): for tries in (12 if not _filled else 3): if _spawn(at): break
	_filled = true

func _visible(p: Vector3) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam != null and cam.is_position_in_frustum(p) and cam.global_position.distance_to(p) < 120.0

func _spawn(at: Vector3) -> bool:
	if _near_lanes.is_empty(): return false
	var lane := _near_lanes[_rng.randi() % _near_lanes.size()]
	var s := _rng.randf_range(8.0, lane.length - 20.0); var p := lane.at(s); var d := p.distance_to(at)
	if d > KEEP - 12.0 or d < (14.0 if not _filled else 60.0) or (_filled and _visible(p)): return false
	var mix := _world.pack.traffic_mix; var sum := 0.0
	for k: String in mix: sum += mix[k]
	var r := _rng.randf() * sum; var kind := "car"
	for k: String in mix:
		r -= mix[k]
		if r <= 0.0: kind = k; break
	if kind == "car" and _rng.randf() < 0.5: kind = "car_tall"
	if kind == "bus" and not lane.bus_ok or (_slots[kind] as Array).size() >= (_mm[kind] as MultiMesh).instance_count: return false
	var spec: Array = KINDS[kind]
	for u in agents:
		if (u.seg == lane or u.ghost == lane) and absf(u.s - s) < (u.length + spec[0]) * 0.5 + 8.0: return false
		if u.xf.origin.distance_to(p) < 9.0: return false
	for c in cows: if c.pos.distance_to(p) < 9.0: return false
	_add(kind, lane, s, at); return true

func _add(kind: String, lane: RoadGraph.Seg, s: float, at: Vector3) -> Agent:
	var spec: Array = KINDS[kind]
	var a := Agent.new(); a.kind = kind; a.length = spec[0]; a.width = spec[1]; a.wb = spec[2]; a.accel = spec[4]; a.pace = spec[5] * _rng.randf_range(0.82, 1.08)
	a.seg = lane; a.s = s; a.v = lane.limit * 0.6; a.conn = _choose(a, lane); a.think = _rng.randf_range(1.0, 5.0)
	a.lat_home = _rng.randf_range(-0.75, 0.55) if kind in ["bike", "scooter"] else (_rng.randf_range(-0.30, 0.10) if kind == "auto" else _rng.randf_range(-0.08, 0.08))
	a.lat = a.lat_home; a.lat_goal = a.lat_home
	a.tint = TINTS[_rng.randi() % TINTS.size()]; a.slot = (_slots[kind] as Array).size(); _slots[kind].append(a); (_mm[kind] as MultiMesh).visible_instance_count = a.slot + 1
	a.body = _body(kind, spec); _born += 1; a.odd = _born % 2 == 0; agents.append(a); _dress(a); _pose(a, at)
	a.body.reset_physics_interpolation(); (_mm[kind] as MultiMesh).reset_instance_physics_interpolation(a.slot)
	return a

func _body(kind: String, spec: Array) -> AnimatableBody3D:
	if not (_pool[kind] as Array).is_empty(): return (_pool[kind] as Array).pop_back()
	var b := AnimatableBody3D.new(); b.sync_to_physics = false; b.collision_layer = 1 << 3; b.collision_mask = 0
	var sh := BoxShape3D.new(); sh.size = Vector3(spec[1], spec[3] - 0.25, spec[0]); var c := CollisionShape3D.new(); c.shape = sh; c.position = Vector3(0, spec[3] * 0.5 + 0.1, 0); b.add_child(c); add_child(b)
	return b

func _remove(i: int) -> void:
	var a := agents[i]
	if a.claim != null: _drop_claim(a)
	## The last instance moves into the gap.
	var mm: MultiMesh = _mm[a.kind]; var list: Array = _slots[a.kind]; var last: Agent = list.pop_back()
	if last != a: last.slot = a.slot; list[a.slot] = last; _dress(last); mm.set_instance_transform(a.slot, last.xf); mm.reset_instance_physics_interpolation(a.slot)
	mm.visible_instance_count = list.size()
	a.body.global_transform = HIDDEN; a.body.reset_physics_interpolation(); _pool[a.kind].append(a.body)
	agents.remove_at(i)

# ---- cows ----

func _add_cow(i: int) -> void:
	var fit: Array = []
	for e in _g.layout.edges: if e.half > 4.6 and e.half < 9.0 and e.length - e.cut_a - e.cut_b > 60.0: fit.append(e)
	if fit.is_empty(): return
	var c := Cow.new(); c.edge = fit[_rng.randi() % fit.size()]; c.side = 1.0 if _rng.randf() < 0.5 else -1.0
	c.s = _rng.randf_range(c.edge.cut_a + 25.0, c.edge.length - c.edge.cut_b - 25.0); c.home = c.edge.half - c.edge.shoulder - 0.30; c.out = c.home; c.timer = _rng.randf_range(2, 9); c.dir = -c.side
	c.body = AnimatableBody3D.new(); c.body.sync_to_physics = false; c.body.collision_layer = 1 << 4; c.body.collision_mask = 0
	var sh := BoxShape3D.new(); sh.size = Vector3(0.6, 1.4, 2.2); var cs := CollisionShape3D.new(); cs.shape = sh; cs.position.y = 0.75; c.body.add_child(cs); add_child(c.body)
	cows.append(c); var d := c.edge.dir(c.s) * c.dir; c.yaw = atan2(-d.x, -d.y)
	_cow_mm.set_instance_custom_data(i, Color(1, 1, 1, 0)); _move_cow(c, 0.0)

func _move_cow(c: Cow, dt: float) -> void:
	c.timer -= dt
	if c.timer <= 0.0: c.walking = not c.walking; c.timer = _rng.randf_range(4.0, 9.0) if c.walking else _rng.randf_range(8.0, 22.0)
	var go := c.home; var step := 0.0
	if player != null and is_instance_valid(player) and not _obs.is_empty():
		## Steps up onto the pavement before anybody can touch it.
		var rel := c.pos - player.global_position; var v := _obs[0].vel
		if rel.length() < 5.0 or (rel.length() < 5.0 + v.length() * 1.6 and v.length() > 0.5 and v.normalized().dot(rel.normalized()) > 0.85): go = c.edge.half + 0.7
	if c.walking: step = 0.45
	var lo := c.edge.cut_a + 12.0; var hi := c.edge.length - c.edge.cut_b - 12.0
	c.s += c.dir * step * dt
	if c.s > hi: c.dir = -1.0
	elif c.s < lo: c.dir = 1.0
	var old := c.out; c.out = move_toward(c.out, go, (2.4 if go > c.home else 0.4) * dt)
	var side := (c.out - old) / maxf(dt, 0.001)
	c.phase = fposmod(c.phase + (step + absf(side)) * dt * 0.9, 1.0)
	var d := c.edge.dir(c.s) * c.dir; var yaw := atan2(-d.x, -d.y)
	if absf(side) > 0.3: var n := RoadLayout.right(c.edge.dir(c.s)) * c.side * signf(side); yaw = atan2(-n.x, -n.y)
	c.yaw = rotate_toward(c.yaw, yaw, 1.4 * dt)
	var p := c.edge.off(c.s, c.side * c.out); c.pos = Vector3(p.x, smoothstep(c.edge.half - 0.3, c.edge.half + 0.2, c.out) * 0.15, p.y)
	var t := Transform3D(Basis(Vector3.UP, c.yaw), c.pos); c.body.global_transform = t
	var i := cows.find(c); _cow_mm.set_instance_transform(i, t); _cow_mm.set_instance_custom_data(i, Color(1, 1, 1, c.phase if step > 0.0 or absf(side) > 0.05 else 0.0))
