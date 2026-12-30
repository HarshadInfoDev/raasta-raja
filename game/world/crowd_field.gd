class_name CrowdField
extends Node3D
## People on the pavements. They walk round the block alone, in twos and in threes, go round each other and round
## everything solid, stop at shops, bus stops and tea stalls, talk, and cross at the lights when it is safe. They
## always step clear of the player. CrowdPaths knows where there is room, CrowdLook draws them; here is only how
## they behave. All chances come from a generator of their own, so nothing else in the city depends on them.

signal touched(who: Walker)            ## the player's vehicle has reached somebody who could not get away
signal stepped_clear(who: Walker)      ## has just begun to get out of the player's way
signal horn_heard(who: Walker)         ## the nearest person in earshot, four times a second while it sounds

## In SCENE an incident moves them (game/incident); s and lat keep their place on the pavement meanwhile.
enum State {WALK, TURN, TO_SPOT, FACE, STAND, TO_KERB, WAIT, CROSS, SCENE}

class Party:
	var members: Array[Walker] = []
	var way: CrowdPaths.Way
	var run: CrowdPaths.Run
	var dir := 1.0                 ## +1 walks towards higher stations
	var pace := 1.25               ## m/s
	var keep := 0.5                ## where between kerb and wall they like to walk, 0..1
	var rank := 0.0                ## 0..1; stays at home when above the density
	var out_now := false
	var stays := false             ## stands here all day (streets too narrow for two)
	var timer := 0.0               ## seconds left standing, or until the next stop is wanted
	var spot: CrowdPaths.Spot
	var crossing: CrowdPaths.Crossing
	var passed: CrowdPaths.Crossing  ## last crossing they decided about
	var from := 0                  ## side of the crossing they start from
	var turned := 0.0              ## seconds since they last turned round

class Walker:
	var id := 0
	var party: Party
	var nr := 0                    ## place in the party, 0 leads
	var state := State.WALK
	var s := 0.0                   ## metres along the walkway
	var lat := 0.0                 ## metres from the kerb
	var pos := Vector3.ZERO
	var yaw := 0.0
	var v := 0.0
	var goal := Vector3.ZERO       ## s, lat, yaw of where to stand
	var want_lat := -1.0           ## set while going round somebody, -1 = own choice
	var want_v := 9.0              ## upper limit while somebody is in front
	var scan := 0                  ## steps until the next look around
	var think := 0.0
	var stuck := 0.0
	var aim := -1.0                ## where across the pavement they are heading, follows the wish slowly
	var detour := 0.0              ## seconds of walking along something that is in the way
	var detour_yaw := 0.0
	var wary := 0.0                ## seconds of keeping away from the kerb after a vehicle or a horn
	var alarm := 0.0               ## seconds of stepping clear
	var flee := 1.0                ## side of the vehicle's path they run to, 0 = no room
	var slip := Vector2.ZERO       ## velocity while stepping clear
	var cross_v := 0.0
	var target := Vector2.ZERO     ## far side of a crossing
	var act := -1
	var shown_v := 0.0
	## drawing
	var kind := 0
	var tint := 0
	var clip := 0
	var phase := 0.0
	var rate := 0.0
	var xf := Transform3D.IDENTITY
	var twin: Node3D
	var out_now := false

const NEAR := 24.0                 ## close-up people up to here
const CLOSE := 40.0                ## moved every frame up to here
const FAR := 95.0                  ## nobody is drawn beyond this
const TURN_RATE := 3.0             ## radians a second while walking
const ALARM_TURN := 5.0
const ALARM_SPEED := 4.2
const ALARM_PUSH := 16.0           ## m/s2
const TOUCH := 0.42                ## no step may bring two people closer than this
const APART := 0.50                ## nobody walks closer than this to another party
const FRONT := 0.62                ## closer than this sideways counts as in the way
const HORN_RANGE := 15.0

var player: Node3D
var walkers: Array[Walker] = []
var parties: Array[Party] = []
## Set false before build to keep only the instanced crowd (tests and low-end phones).
static var person_allowed := true
var uses_person := false
var paths: CrowdPaths
var look: CrowdLook
var _world: CityWorld
var _rng := RandomNumberGenerator.new()
var _on_way: Dictionary = {}       ## Way -> Array of Walkers
var _density := 1.0
var _limit := 1.0
var _hurry := 1.0
var _frame := 0
var _sweep := 0.0
var _swap := 0.0
var _age := 0.0
var _horn_in := 0.0
## the player, read once a frame
var _at := Vector3.ZERO
var _vel := Vector2.ZERO
var _fwd := Vector2(0, -1)
var _speed := 0.0
var _hw := 0.8                     ## half width and half length of the vehicle
var _hl := 1.5
var _last_at := Vector3.INF

## ready: paths that were worked out beforehand, on another thread.
func setup(w: CityWorld, mat: Material, seed: int, ready: CrowdPaths = null) -> void:
	_world = w; _rng.seed = seed
	paths = ready if ready != null else CrowdPaths.new(w, seed)
	look = CrowdLook.new(); add_child(look); look.setup(w, mat, w.pack.crowd, seed, person_allowed); uses_person = look.uses_person
	for q in paths.ways: _on_way[q] = []
	_settle(w.pack.crowd)
	_follow_rng.seed = seed + 5
	## The first plan sets how lively a street is; what is added later is as lively.
	_per_station = LIVELY * float(w.pack.crowd) / maxf(paths.first_stations, 1.0)

# ---- who lives here ----

func _settle(many: int) -> void:
	var sum := 0.0; var room: Dictionary = {}
	for r in paths.runs:
		if r.count < 16 and r.spots.is_empty(): r.weight = 0.0
		sum += r.weight; room[r] = 0
	if sum <= 0.0: return
	var left := many; var tries := 0
	while left > 0 and tries < many * 12:
		tries += 1
		var x := _rng.randf() * sum; var r := paths.runs[-1]
		for q in paths.runs:
			x -= q.weight
			if x <= 0.0: r = q; break
		var size := 1; var luck := _rng.randf()
		if left > 1 and luck < 0.34: size = 2
		if left > 2 and luck < 0.08: size = 3
		var spot := _free_spot(r, size)
		## Where two cannot pass, only one party walks, unless all go the same way round the block.
		var tight := r.narrow and not r.closed and int(room[r]) > 0 or r.count < 40
		if spot == null and (tight or int(room[r]) * 9 > r.count): continue
		var g := Party.new(); g.run = r; g.way = r.way; g.rank = _rng.randf(); g.stays = tight and spot != null
		if spot != null and not tight and _rng.randf() < 0.55 and int(room[r]) * 9 <= r.count: spot = null
		g.dir = (1.0 if _rng.randf() < 0.5 else -1.0) if not (r.narrow and r.closed) else 1.0
		g.pace = _rng.randf_range(0.95, 1.45) if size == 1 else _rng.randf_range(0.85, 1.10)
		if size == 1 and _rng.randf() < 0.14: g.pace = _rng.randf_range(1.75, 2.0)
		if not g.stays: room[r] = int(room[r]) + 1
		var s := (r.a + _rng.randf_range(3.0, maxf(r.count - 3.0, 3.1))) * CrowdPaths.STEP
		if spot == null and _crowded(r.way, s): continue
		for i in size:
			var k := Walker.new(); k.id = walkers.size(); k.party = g; k.nr = i; k.phase = _rng.randf(); k.scan = _rng.randi() % 5; k.think = _rng.randf()
			_dress(k); g.members.append(k); walkers.append(k); _on_way[r.way].append(k)
			if spot != null: k.s = spot.places[i].x; k.lat = spot.places[i].y; k.yaw = spot.places[i].z; k.goal = spot.places[i]; k.state = State.STAND
			else:
				k.s = s - g.dir * 0.9 * i; var j := paths.index(r.way, k.s)
				k.lat = CrowdPaths.lat_of(maxi(CrowdPaths.nearest(paths.valid[j], CrowdPaths.place(paths.width[j] * 0.5)), 0)); k.yaw = paths.yaw_at(j, g.dir, 0.0); k.v = g.pace
		_choose_side(g)
		if spot != null: g.spot = spot; spot.used = true; g.timer = _dwell(spot.kind)
		else: g.timer = _rng.randf_range(5.0, 60.0)
		for k in g.members: _place(k); _show(k)
		parties.append(g); left -= size

func _crowded(w: CrowdPaths.Way, s: float) -> bool:
	for o: Walker in _on_way[w]: if absf(wrapf(o.s - s, -w.length * 0.5, w.length * 0.5)) < 3.0: return true
	return false

func _free_spot(r: CrowdPaths.Run, size: int) -> CrowdPaths.Spot:
	for q in r.spots: if not q.used and q.places.size() == size: return q
	return null

## Somebody of a look that nobody else on this walkway has.
func _dress(k: Walker) -> void:
	for tries in 40:
		k.kind = _rng.randi() % look.kinds; k.tint = _rng.randi() % look.tints
		var same := false
		for m in k.party.members: if m != k and m.kind == k.kind: same = tries < 20
		if not same: for o: Walker in _on_way[k.party.way]: if o.kind == k.kind and o.tint == k.tint: same = true; break
		if not same: break

func _dwell(kind: int) -> float:
	match kind:
		CrowdPaths.Kind.TALK: return _rng.randf_range(40.0, 150.0)
		CrowdPaths.Kind.BUS: return _rng.randf_range(60.0, 200.0)
		CrowdPaths.Kind.TEA: return _rng.randf_range(50.0, 160.0)
		CrowdPaths.Kind.PHONE: return _rng.randf_range(12.0, 50.0)
	return _rng.randf_range(8.0, 30.0)

## People keep left where there is room, so that they meet fewer others head on.
func _choose_side(g: Party) -> void: g.keep = _rng.randf_range(0.62, 0.95) if g.way.side * g.dir > 0.0 else _rng.randf_range(0.10, 0.42)

# ---- how many ----

func set_density(d: float) -> void:
	_density = d
	_hurry = 1.0 + 0.2 * _world._rain if _world != null else 1.0
func set_limit(l: float) -> void: _limit = l
func set_shadows(on: bool) -> void: look.set_shadows(on)

## People arrive and leave only where nobody is looking.
func _census() -> void:
	var share := clampf(_density * _limit, 0.0, 1.0); var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for g in parties:
		var want := g.rank < share
		if want == g.out_now: continue
		var p := g.members[0].pos
		if _age > 2.0 and cam != null and cam.global_position.distance_to(p) < FAR and cam.is_position_in_frustum(p + Vector3.UP): continue
		if not want and g.crossing != null: continue
		if want and _taken(g): continue
		g.out_now = want
		for k in g.members:
			k.out_now = want
			if not want and k.twin != null: look.give_back(k)

const LIVELY := 2.0                ## times as many round the player as if they were spread over the first plan
const ROUND := 260.0               ## the people of the town live within this of the player
var _per_station := 0.0            ## how crowded the walkways are where the player is
var _follow_rng := RandomNumberGenerator.new()
var _box_at := Vector3.INF
## A town is too large to people everywhere. Whoever is far behind the player goes on living ahead, always further
## away than anybody is drawn, until it is as lively there as the pack wants it.
func _follow() -> void:
	if player == null or parties.is_empty(): return
	if _at.distance_to(_box_at) > 25.0: _box_at = _at; look.set_box(_world.draw_box(_at, FAR + 40.0))
	if _world.layout.bounds.size.length() < ROUND * 3.0: return      # a district small enough to be alive all over
	var here := 0; var away: Array[Party] = []
	for g in parties:
		var p := g.members[0].pos
		if absf(p.x - _at.x) < ROUND and absf(p.z - _at.z) < ROUND: here += g.members.size()
		elif not g.stays and g.spot == null and g.crossing == null and g.members.all(func(k: Walker) -> bool: return k.state == State.WALK and k.twin == null): away.append(g)
	if away.is_empty(): return
	var want := int(paths.stations_near(Vector2(_at.x, _at.z), ROUND) * _per_station)
	for i in mini(4, away.size()):
		if here >= want: return
		var g := away[_follow_rng.randi() % away.size()]
		if _move_in(g): here += g.members.size(); away.erase(g)

func _move_in(g: Party) -> bool:
	for tries in 6:
		var c := Vector2(_at.x, _at.z) + Vector2.from_angle(_follow_rng.randf() * TAU) * _follow_rng.randf_range(FAR + 12.0, ROUND * 0.9)
		var i := paths.any_near(c, 14.0, _follow_rng)
		if i < 0 or paths.run_of[i] < 0 or paths.p[i].distance_to(Vector2(_at.x, _at.z)) < FAR + 8.0: continue
		var r := paths.runs[paths.run_of[i]]
		if r.narrow or r.count < 40: continue
		var s := (i - r.way.first) * CrowdPaths.STEP; var ok := not _crowded(r.way, s)
		if not r.closed: var k := posmod(i - r.way.first - r.a, r.way.count); ok = ok and k > 8 and k < r.count - 8
		for k in g.members: ok = ok and paths.valid[paths.index(r.way, s - g.dir * 0.9 * k.nr)] != 0
		if not ok: continue
		for k in g.members: (_on_way[g.way] as Array).erase(k)
		g.run = r; g.way = r.way; g.passed = null; g.turned = 0.0; _choose_side(g)
		for k in g.members:
			k.s = s - g.dir * 0.9 * k.nr; var j := paths.index(r.way, k.s)
			k.lat = CrowdPaths.lat_of(CrowdPaths.nearest(paths.valid[j], CrowdPaths.place(paths.width[j] * 0.5))); k.yaw = paths.yaw_at(j, g.dir, 0.0); k.v = g.pace; k.want_lat = -1.0; k.aim = -1.0; k.stuck = 0.0; k.detour = 0.0
			_on_way[g.way].append(k); _place(k); _show(k)
		return true
	return false

func _taken(g: Party) -> bool:
	for k in g.members: for o: Walker in _on_way[g.way]: if o.out_now and o.pos.distance_squared_to(k.pos) < 1.0: return true
	return false

# ---- every frame ----

func _process(dt: float) -> void: tick(dt)

func tick(dt: float) -> void:
	var h := minf(dt, 0.05)
	_frame += 1; _age += h
	_sweep -= h
	if _sweep <= 0.0: _sweep = 0.5; _census(); _follow()
	_watch_player(maxf(dt, 0.001))
	var near := player != null
	var careful := near and _speed > 0.8
	look.begin()
	for i in walkers.size():
		var k := walkers[i]
		if not k.out_now: continue
		var dx := absf(k.pos.x - _at.x); var dz := absf(k.pos.z - _at.z)
		if k.state == State.SCENE:
			if k.twin == null and dx < FAR and dz < FAR: look.put(k)
			continue
		if dx < CLOSE and dz < CLOSE:
			if careful or k.alarm > 0.0: _guard(k, h)
			if k.alarm > 0.0: _step_clear(k, h)
			elif k.state != State.STAND or k.nr == 0: _step(k, h); if k.state <= State.TURN and k.v < 0.1: _part(k, h)
		elif dx < FAR and dz < FAR:
			if (i + _frame) & 3 == 0: _step(k, h * 4.0)
		elif dx < FAR + 12.0 and dz < FAR + 12.0:      # about to be seen: time to stop walking through each other
			if (i + _frame) & 7 == 0: _step(k, h * 8.0)
		elif (i + _frame) & 15 == 0: _step_unseen(k, h * 16.0)
		if k.twin == null and dx < FAR and dz < FAR:
			k.phase += k.rate * h
			if k.phase >= 1.0: k.phase -= 1.0
			look.put(k)
	look.commit()
	_swap -= h
	if uses_person and near and _swap <= 0.0: _swap = 0.4; _assign()

func _watch_player(dt: float) -> void:
	if player == null or not is_instance_valid(player): player = null; _speed = 0.0; return
	_at = player.global_position
	var v := Vector3.ZERO
	if "linear_velocity" in player: v = player.get("linear_velocity")
	elif _last_at != Vector3.INF: v = (_at - _last_at) / dt
	_last_at = _at; _vel = Vector2(v.x, v.z); _speed = _vel.length()
	_fwd = Vector2(-player.global_basis.z.x, -player.global_basis.z.z).normalized()
	if "spec" in player and player.get("spec") != null:
		var q: Resource = player.get("spec")
		if "hull_half_width_m" in q: _hw = float(q.get("hull_half_width_m")); _hl = maxf(float(q.get("hull_front_m")), float(q.get("hull_back_m")))
	_horn_in -= dt
	if _horn_in <= 0.0 and "input" in player and player.get("input") != null and bool(player.get("input").get("horn")): _horn_in = 0.25; _hear_horn()

## Everybody near looks round. Those at the kerb step back, those on the road hurry.
func _hear_horn() -> void:
	var first: Walker = null; var near := HORN_RANGE * HORN_RANGE
	for k in walkers:
		if not k.out_now: continue
		var d := Vector2(k.pos.x - _at.x, k.pos.z - _at.z)
		if d.length_squared() > HORN_RANGE * HORN_RANGE: continue
		if d.length_squared() < near: near = d.length_squared(); first = k
		look.look_at_node(k, player)
		if k.wary <= 0.0 and k.state == State.WAIT or k.state == State.STAND and k.lat < 0.8 and k.wary <= 0.0:
			var i := paths.index(k.party.way, k.s)
			if paths.is_free(i, k.lat + 0.35): k.alarm = 0.45; k.slip = paths.n[i] * 0.2
		k.wary = 2.5
		if k.state == State.CROSS: k.cross_v = 2.6
	if first != null: horn_heard.emit(first)

# ---- incidents ----

## Hands a whole party over to an incident. Their stop or crossing becomes free.
func take(g: Party) -> void:
	if g.spot != null: g.spot.used = false; g.spot = null
	if g.crossing != null: g.crossing.waiting[g.from] = 0; g.crossing = null
	for k in g.members: k.state = State.SCENE; k.v = 0.0; k.alarm = 0.0; k.act = -1

## Where somebody came from, to walk back to.
func home_of(k: Walker) -> Vector3:
	var q := paths.at(k.party.way, k.s, k.lat); return Vector3(q.x, 0.15 + _world.layout.lift(q), q.y)

## Back to everyday life. Best called when they stand at home_of().
func give_back(k: Walker) -> void:
	_place(k); k.state = State.TURN; k.act = -1; k.stuck = 0.0; k.v = 0.0; k.party.timer = _rng.randf_range(20.0, 60.0); look.look_at_node(k, null)

## Taken away by the ambulance: is not seen again until the census brings the party back out of sight.
func send_home(k: Walker) -> void:
	if k.twin != null: look.give_back(k)
	_place(k); k.state = State.WALK; k.act = -1; k.out_now = false

# ---- keeping clear of the player ----

## Is the vehicle about to be where this person is? Then get out of its path, sideways and away from it.
func _guard(k: Walker, h: float) -> void:
	k.alarm -= h
	if _speed < 0.8: return
	var d := Vector2(k.pos.x - _at.x, k.pos.z - _at.z); var f := _vel / _speed
	var ahead := d.dot(f); var aside := d.x * -f.y + d.y * f.x      # positive is to the right of its path
	if ahead < -_hl - 0.4 or ahead > _hl + 1.2 + _speed * 1.7: return
	if absf(aside) < _hw and absf(ahead) < _hl and _speed > 1.5: touched.emit(k)
	if k.state == State.SCENE: return
	if absf(aside) > _hw + 0.52:
		## It passes close: keep away from the kerb and watch it.
		if absf(aside) < _hw + 1.6 and _speed > 4.0 and k.wary <= 0.0: k.wary = 1.6; look.look_at_node(k, player)
		return
	var right := Vector2(-f.y, f.x)
	## Which side to run to is decided once. Without room on either side they look again on every step.
	if k.alarm <= 0.0 or k.flee == 0.0:
		k.flee = 1.0 if aside >= 0.0 else -1.0
		if k.state != State.CROSS:
			var i := paths.index(k.party.way, k.s)
			if not _room(i, k.lat, right * k.flee, _hw + 0.80 - aside * k.flee):
				k.flee = -k.flee
				if not _room(i, k.lat, right * k.flee, _hw + 0.80 - aside * k.flee): k.flee = 0.0
	var go := right * k.flee
	if k.flee == 0.0:
		## No room to either side: run along the wall, ahead of it or past its corner.
		var i := paths.index(k.party.way, k.s)
		go = (paths.t[i] * (1.6 if paths.t[i].dot(d) >= 0.0 else -1.6) + paths.n[i]).normalized()
	var fresh := k.alarm <= 0.0
	if fresh: k.slip = _facing(k) * k.v; look.look_at_node(k, player)
	k.alarm = 0.35
	k.slip = k.slip.move_toward(go * ALARM_SPEED, ALARM_PUSH * h)
	if fresh: stepped_clear.emit(k)

func _room(i: int, lat: float, go: Vector2, need: float) -> bool:
	var side := go.dot(paths.n[i])
	if absf(side) < 0.35: return false
	for q: float in [0.35, 0.7, 1.0]: if not paths.is_free(i, lat + q * need * signf(side) / maxf(absf(side), 0.5)): return false
	return true

func _step_clear(k: Walker, h: float) -> void:
	if k.alarm < 0.30: k.slip = k.slip.move_toward(Vector2.ZERO, ALARM_PUSH * h)
	var m := k.slip * h
	if k.state == State.CROSS: k.pos.x += m.x; k.pos.z += m.y
	else: _move(k, m, true)
	k.v = k.slip.length()
	if k.v > 0.4: k.yaw = rotate_toward(k.yaw, atan2(-k.slip.x, -k.slip.y), ALARM_TURN * h)
	if k.alarm <= h:
		k.alarm = 0.0; k.v = minf(k.v, 1.0); k.scan = 0
		if k.state == State.STAND or k.state == State.FACE: k.state = State.TO_SPOT
		elif k.state == State.WAIT: k.state = State.TO_KERB
	_show(k)

# ---- one person, one step ----

static func _facing(k: Walker) -> Vector2: return Vector2(-sin(k.yaw), -cos(k.yaw))

func _step(k: Walker, h: float) -> void:
	k.wary = maxf(k.wary - h, 0.0)
	match k.state:
		State.WALK: _walk(k, h)
		State.TURN: _turn_round(k, h)
		State.TO_SPOT, State.TO_KERB: _go_to(k, h)
		State.FACE: _face(k, h)
		State.STAND: _stand(k, h)
		State.WAIT: _wait(k, h)
		State.CROSS: _cross(k, h)
	_show(k)

## Far from everybody: no manners needed.
func _step_unseen(k: Walker, h: float) -> void:
	k.wary = 0.0; k.alarm = 0.0
	match k.state:
		State.STAND: _stand(k, h)
		State.CROSS, State.WAIT: _step(k, minf(h, 0.2)); return
		State.WALK:
			var g := k.party
			k.v = g.pace; k.s += g.dir * k.v * h; _wrap(k)
			if k.nr == 0: _end_of_run(k, 2)
			elif g.members[0].state == State.WALK: k.s = g.members[0].s - g.dir * 0.9 * k.nr; _wrap(k)      # one behind the other
			var i := paths.index(g.way, k.s)
			if paths.valid[i] == 0: k.s -= g.dir * k.v * h; _wrap(k); i = paths.index(g.way, k.s)
			var n := paths.index(g.way, k.s + CrowdPaths.STEP); var both := paths.valid[i] & paths.valid[n]
			var b := CrowdPaths.nearest(both if both != 0 else paths.valid[i], CrowdPaths.place(k.lat))
			if b >= 0: k.lat = CrowdPaths.lat_of(b)
			k.yaw = paths.yaw_at(i, g.dir, 0.0); _place(k)
		_: for q in 4: _step(k, h * 0.25)
	_show(k)

func _wrap(k: Walker) -> void:
	var l := k.party.way.length
	if k.s < 0.0: k.s += l
	elif k.s >= l: k.s -= l

## How far b is ahead of a, in the direction a's party walks.
func _ahead(a: Walker, b: Walker) -> float:
	var l := a.party.way.length
	return wrapf((b.s - a.s) * a.party.dir, -l * 0.5, l * 0.5)

## Turns towards a point and walks. The body always moves the way it faces, so feet never slide sideways.
func _steer(k: Walker, to: Vector2, speed: float, h: float) -> void:
	var d := Vector2(to.x - k.pos.x, to.y - k.pos.z); var want := atan2(-d.x, -d.y)
	if k.detour > 0.0: k.detour -= h; want = k.detour_yaw
	## Small corrections are made gently: a person does not twitch from side to side.
	k.yaw += clampf(angle_difference(k.yaw, want) * minf(3.0 * h, 1.0), -TURN_RATE * h, TURN_RATE * h)
	speed *= clampf(cos(angle_difference(k.yaw, want)) * 1.4 - 0.4, 0.0, 1.0)
	k.v = move_toward(k.v, speed, (2.2 if speed > k.v else 4.5) * h)
	if k.v <= 0.01: return
	var s := k.s; var lat := k.lat; var from := k.pos
	_move(k, _facing(k) * minf(k.v * h, 0.45))
	var m := Vector2(k.pos.x - from.x, k.pos.z - from.z)
	if m.length_squared() < 1e-8 or absf(_facing(k).angle_to(m)) < 0.26: return
	## The way ahead is blocked and only sideways is open: turn that way first, then walk.
	k.s = s; k.lat = lat; k.pos = from; k.v = minf(k.v, 0.3)
	k.detour = 0.8; k.detour_yaw = atan2(-m.x, -m.y)

## Moves over the pavement if there is room; along the obstacle if there is not.
func _move(k: Walker, m: Vector2, alarmed: bool = false) -> void:
	var g := k.party; var i := paths.index(g.way, k.s)
	var ds := m.dot(paths.t[i]) / maxf(1.0 + paths.bend[i] * k.lat, 0.25); var dl := m.dot(paths.n[i])
	var l := g.way.length; var s := k.s + ds
	if s < 0.0: s += l
	elif s >= l: s -= l
	var j := paths.closest(g.way, s); i = paths.closest(g.way, k.s)
	if not alarmed and player != null and _speed <= 0.8 and _in_player(paths.at(g.way, s, k.lat + dl)) and not _in_player(Vector2(k.pos.x, k.pos.z)): k.v = 0.0; k.stuck += 0.05; return
	if not alarmed and _touches(k, paths.at(g.way, s, k.lat + dl)): k.v = 0.0; return
	if paths.is_free(j, k.lat + dl): k.s = s; k.lat += dl
	elif alarmed and k.lat + dl > 0.2 and k.lat + dl < paths.width[j] - 0.25: k.s = s; k.lat += dl      # brushes past small things to save their skin
	elif paths.is_free(j, k.lat): k.s = s
	elif paths.is_free(i, k.lat + dl): k.lat += dl
	else: k.v *= 0.5
	_place(k)

## Two who came to stand in one place, for example when two parties step off a crossing: one eases aside.
func _part(k: Walker, h: float) -> void:
	for o: Walker in _on_way[k.party.way]:
		if o.id >= k.id or not o.out_now or absf(o.pos.x - k.pos.x) > TOUCH or absf(o.pos.z - k.pos.z) > TOUCH: continue
		var d := Vector2(k.pos.x - o.pos.x, k.pos.z - o.pos.z)
		if d.length() < TOUCH: _move(k, (d.normalized() if d.length() > 0.02 else paths.n[paths.index(k.party.way, k.s)]) * 0.30 * h)

## Would standing at q be closer to somebody than TOUCH, and closer than now?
func _touches(k: Walker, q: Vector2) -> bool:
	for o: Walker in _on_way[k.party.way]:
		var x := o.pos.x - q.x; var z := o.pos.z - q.y
		if x > TOUCH or x < -TOUCH or z > TOUCH or z < -TOUCH or o == k or not o.out_now: continue
		var d := x * x + z * z
		if d < TOUCH * TOUCH and d < Vector2(o.pos.x - k.pos.x, o.pos.z - k.pos.z).length_squared(): return true
	return false

func _in_player(q: Vector2) -> bool:
	var d := q - Vector2(_at.x, _at.z)
	return absf(d.dot(_fwd)) < _hl + 0.45 and absf(d.x * _fwd.y - d.y * _fwd.x) < _hw + 0.40

func _place(k: Walker) -> void:
	var q := paths.at(k.party.way, k.s, k.lat); k.pos = Vector3(q.x, 0.15 + _world.layout.lift(q), q.y)

func _show(k: Walker) -> void:
	k.xf = Transform3D(Basis(Vector3.UP, k.yaw), k.pos)
	var act := CrowdLook.Act.MOVE
	if k.v < 0.12:
		act = CrowdLook.Act.IDLE
		if k.state == State.STAND and k.party.spot != null: act = [CrowdLook.Act.SHOP, CrowdLook.Act.PHONE, CrowdLook.Act.TALK, CrowdLook.Act.IDLE, CrowdLook.Act.TALK][k.party.spot.kind]
	if act != k.act or absf(k.v - k.shown_v) > 0.07: k.act = act; k.shown_v = k.v; look.dress(k, act)
	if k.twin != null: k.twin.global_transform = k.xf

# ---- walking ----

func _walk(k: Walker, h: float) -> void:
	var g := k.party; var w := g.way; var lead := g.members[0]
	if k.nr == 0: _decide(k, h)
	if k.state != State.WALK: return
	k.scan -= 1
	if k.scan < 0: k.scan = 4; _look_ahead(k)
	var step := int(g.dir); var i := paths.index(w, k.s); var j := w.first + posmod(i - w.first + step * 3, w.count)
	var speed := g.pace * _hurry * look.pace[k.kind]; var lat := 0.0; var m := paths.valid[j]
	if m == 0: m = paths.valid[i]; j = i + 0
	if k.nr == 0 or lead.state != State.WALK: lat = _own_place(m, 0.97 if k.wary > 0.0 and g.way.side != 0.0 else g.keep)
	else:
		## Side by side where there is room, otherwise one behind the other.
		var beside := lead.lat + (-0.62 if g.keep > 0.5 else 0.62); var behind := -0.1
		if k.nr == 2: beside = lead.lat - 0.05; behind = -0.95
		if k.nr == 1 and not ((m >> maxi(CrowdPaths.place(beside), 0)) & 1 and (paths.valid[i] >> maxi(CrowdPaths.place(beside), 0)) & 1): behind = -0.9; beside = lead.lat
		elif k.nr == 2 and absf(g.members[1].lat - lead.lat) < 0.4: behind = -1.8
		lat = beside
		var gap := _ahead(lead, k) - behind
		speed = clampf(lead.v - gap * 1.1, 0.0, 2.3)
		if absf(k.lat - lead.lat) < 0.45 and _ahead(k, lead) > 0.0 and _ahead(k, lead) < 0.62: speed = 0.0
	if k.want_lat >= 0.0: lat = k.want_lat
	if k.wary > 0.0: speed *= 1.15
	speed = minf(speed, k.want_v)
	var b := CrowdPaths.nearest(m, CrowdPaths.place(lat))
	if b >= 0: lat = CrowdPaths.lat_of(b)
	## Something solid between here and there? Then take the near places first.
	var aim := j
	for q in [1, 2]:
		var c := w.first + posmod(i - w.first + step * q, w.count); var e := CrowdPaths.place(lerpf(k.lat, lat, q / 3.0))
		if paths.valid[c] != 0 and not ((paths.valid[c] >> maxi(e, 0)) & 1): lat = CrowdPaths.lat_of(CrowdPaths.nearest(paths.valid[c], e)); aim = c; break
	k.aim = move_toward(k.aim, lat, 0.7 * h) if k.aim >= 0.0 and absf(k.aim - k.lat) < 1.2 else k.lat
	if paths.valid[aim] != 0 and not ((paths.valid[aim] >> clampi(CrowdPaths.place(k.aim), 0, 61)) & 1): k.aim = lat
	_steer(k, paths.p[aim] + paths.n[aim] * k.aim, speed, h)
	if k.v < 0.1 and speed > 0.3 or k.want_v < 0.15: k.stuck += h
	else: k.stuck = maxf(k.stuck - h, 0.0)
	if k.stuck > (1.6 if k.nr == 0 else 4.0): k.stuck = 0.0; _about_turn(g)

func _own_place(m: int, share: float) -> float:
	if m == 0: return 0.6
	var lo := 0; var hi := 61
	while (m >> lo) & 1 == 0: lo += 1
	while (m >> hi) & 1 == 0: hi -= 1
	return CrowdPaths.LAT0 + CrowdPaths.LAT * lerpf(lo, hi, share)

## Who is in front? Goes round them, slows down behind them, or waits.
func _look_ahead(k: Walker) -> void:
	k.want_lat = -1.0; k.want_v = 9.0
	var g := k.party; var worst := 4.5; var who: Walker = null; var l := g.way.length
	for o: Walker in _on_way[g.way]:
		if o.party == g or not o.out_now: continue
		var d := (o.s - k.s) * g.dir
		if d > l * 0.5: d -= l
		elif d < -l * 0.5: d += l
		if d < -0.35 or d > worst: continue
		var a := absf(o.lat - k.lat)
		if d < 0.6 and a < APART + 0.1 and (d > 0.1 or k.id > o.id): k.want_v = 0.0
		if a > FRONT + 0.1: continue
		worst = d; who = o
	if who == null: return
	var theirs := who.v * (1.0 if who.party.dir == g.dir else -1.0) if who.state == State.WALK else 0.0
	var closing := g.pace - theirs
	if closing < 0.05 and worst > 1.0: return
	if worst > 1.2 and worst / maxf(closing, 0.05) > 3.0: return
	var i := paths.index(g.way, who.s); var m := paths.valid[i]; var left := g.way.side * g.dir
	for side: float in [left, -left]:
		var want := who.lat + side * 0.72
		if want < 0.0: continue
		var b := CrowdPaths.nearest(m, CrowdPaths.place(want))
		if b >= 0 and (CrowdPaths.lat_of(b) - who.lat) * side > APART + 0.05: k.want_lat = CrowdPaths.lat_of(b); break
	if k.want_lat < 0.0 or absf(who.lat - k.lat) < APART and worst < 1.3:
		k.want_v = minf(k.want_v, maxf(theirs, 0.0) + maxf(worst - 0.85, 0.0) * 0.9)
		## Head on with no room: the one with the higher number turns back.
		if k.want_lat < 0.0 and theirs <= 0.0 and worst < 1.6 and k.id < who.id and k.party.turned > 4.0 and who.party.turned > 4.0 and who.state == State.WALK: _about_turn(who.party)

func _decide(k: Walker, h: float) -> void:
	var g := k.party
	g.turned += h; g.timer -= h; k.think -= h
	if _end_of_run(k, 3): return
	var i := paths.index(g.way, k.s)
	if paths.cross_at.has(i):
		var q: Array = paths.cross_at[i]
		if q[0] != g.passed:
			g.passed = q[0]
			if g.members.size() < 3 and (q[0] as CrowdPaths.Crossing).waiting[q[1]] == 0 and _rng.randf() < 0.9 and _seen(k): _to_kerb(g, q[0], q[1]); return
	if k.think > 0.0 or g.timer > 0.0 or g.crossing != null: return
	k.think = 0.5
	## Stops at a free place a few steps ahead.
	for q in g.run.spots:
		if q.used or q.places.size() != g.members.size(): continue
		var d := wrapf((q.s - k.s) * g.dir, -g.way.length * 0.5, g.way.length * 0.5)
		if d < 1.0 or d > 6.0: continue
		q.used = true; g.spot = q; g.timer = _dwell(q.kind)
		for m in g.members: m.goal = q.places[m.nr]; m.state = State.TO_SPOT; m.stuck = 0.0
		return

func _seen(k: Walker) -> bool: return absf(k.pos.x - _at.x) < FAR and absf(k.pos.z - _at.z) < FAR

func _end_of_run(k: Walker, margin: int) -> bool:
	var g := k.party
	if g.run.closed: return false
	var q := posmod(paths.index(g.way, k.s) - g.way.first - g.run.a, g.way.count)
	if g.dir > 0.0 and q > g.run.count - 1 - margin or g.dir < 0.0 and q < margin: _about_turn(g); return true
	return false

func _about_turn(g: Party) -> void:
	g.dir = -g.dir; g.turned = 0.0; _choose_side(g)
	for m in g.members: if m.state == State.WALK: m.state = State.TURN; m.stuck = 0.0; m.want_lat = -1.0; m.want_v = 9.0

## Comes to a halt, turns on the spot, walks on.
func _turn_round(k: Walker, h: float) -> void:
	k.v = move_toward(k.v, 0.0, 5.0 * h)
	if k.v > 0.05: _move(k, _facing(k) * k.v * h); return
	var want := paths.yaw_at(paths.index(k.party.way, k.s), k.party.dir, 0.0)
	k.yaw = rotate_toward(k.yaw, want, 2.6 * h)
	if absf(angle_difference(k.yaw, want)) < 0.25: k.state = State.WALK; k.scan = 0

# ---- standing ----

func _go_to(k: Walker, h: float) -> void:
	var q := paths.at(k.party.way, k.goal.x, k.goal.y); var d := Vector2(k.pos.x, k.pos.z).distance_to(q)
	k.scan -= 1
	if k.scan < 0:
		k.scan = 4; k.want_v = 9.0
		for o: Walker in _on_way[k.party.way]:
			if o == k or not o.out_now or o.id > k.id and o.state != State.STAND: continue
			var r := Vector2(o.pos.x - k.pos.x, o.pos.z - k.pos.z)
			if r.length_squared() < 0.6 and r.dot(_facing(k)) > 0.1 and (o.party != k.party or r.length_squared() < 0.25): k.want_v = 0.0
	if d < 0.07: k.v = 0.0; k.state = State.FACE; return
	_steer(k, q, minf(minf(k.party.pace, d * 1.6 + 0.12), k.want_v), h)
	k.stuck += h
	if k.stuck > 9.0:       # cannot get there: stand where they are
		k.stuck = 0.0; k.v = 0.0
		if k.state == State.TO_KERB: _leave(k.party)
		else: k.goal.x = k.s; k.goal.y = k.lat; k.state = State.FACE

func _face(k: Walker, h: float) -> void:
	k.v = 0.0; k.yaw = rotate_toward(k.yaw, k.goal.z, 2.4 * h)
	if absf(angle_difference(k.yaw, k.goal.z)) < 0.02: k.state = State.WAIT if k.party.crossing != null else State.STAND; k.stuck = 0.0

func _stand(k: Walker, h: float) -> void:
	k.v = 0.0
	if k.nr > 0: return
	var g := k.party; g.timer -= h
	if g.timer > 0.0: return
	if g.stays: g.timer = 60.0; return
	for m in g.members: if m.state != State.STAND: g.timer = 1.0; return
	_leave(g)

func _leave(g: Party) -> void:
	if g.spot != null: g.spot.used = false; g.spot = null
	if g.crossing != null: g.crossing.waiting[g.from] = 0; g.crossing = null
	g.timer = _rng.randf_range(20.0, 90.0); g.turned = 0.0
	if not (g.run.narrow and g.run.closed) and _rng.randf() < 0.3: g.dir = -g.dir
	_choose_side(g)
	for m in g.members: m.state = State.TURN; m.stuck = 0.0; m.want_lat = -1.0; m.want_v = 9.0; look.look_at_node(m, null)

# ---- crossing the road at the lights ----

func _to_kerb(g: Party, c: CrowdPaths.Crossing, side: int) -> void:
	var other := paths.index(c.way[1 - side], c.at[1 - side])
	if paths.run_of[other] < 0: return
	var spread := 0.35 if g.members.size() > 1 else 0.0
	## Everybody keeps left on the crossing, so that people from the other side can pass.
	var over := c.along if side == 0 else -c.along; var left := 0.65 * signf(Vector2(over.y, -over.x).dot(paths.t[paths.index(g.way, c.at[side])]))
	for m in g.members:
		var s := c.at[side] + left + (spread if m.nr == 0 else -spread); var i := paths.index(g.way, s)
		var b := CrowdPaths.nearest(paths.free[i], 1)
		if b < 0 or b > 6: return
		var d := c.along if side == 0 else -c.along
		m.goal = Vector3(s, CrowdPaths.lat_of(b), atan2(-d.x, -d.y))
	g.crossing = c; g.from = side; c.waiting[side] = 1; g.timer = 45.0
	for m in g.members: m.state = State.TO_KERB; m.stuck = 0.0

func _wait(k: Walker, h: float) -> void:
	k.v = 0.0
	if k.nr > 0: return
	var g := k.party; g.timer -= h; k.think -= h
	if k.think > 0.0: return
	k.think = 0.25
	for m in g.members: if m.state != State.WAIT or m.alarm > 0.0: return
	var c := g.crossing
	if g.timer < 0.0: _leave(g); return
	if _world.graph.arm_light(c.node, c.arm) != 2: return
	## Quick enough to be off the far lanes with time to spare?
	var whole := (c.half * 2.0 + 0.8) / 1.5; var mid := (c.half + 0.5) / 1.5
	var island := c.edge.median >= 1.0 and not c.edge.one_way
	if not _clear_for(c, g.from == 0, mid + 1.4) or not island and not _clear_for(c, g.from == 1, whole + 1.4): return
	## Others on their way already? Then land beside them.
	var beside := 0.0
	for q in parties: if q != g and q.crossing == c and q.from == g.from and q.members[0].state == State.CROSS: beside += 1.2
	var over := c.along if g.from == 0 else -c.along
	for m in g.members:
		var far := c.mid + (c.along if g.from == 0 else -c.along) * (c.half + 0.55)
		var land := far + (Vector2(m.pos.x, m.pos.z) - c.mid).slide(c.along) + Vector2(over.y, -over.x) * beside
		for more: float in [0.0, 0.3, -0.3, 0.6, -0.6]:      # a place where nothing stands
			m.target = land + Vector2(over.y, -over.x) * more
			var q := paths.station(m.target)
			if q[0] == null: continue
			var i := paths.closest(q[0], q[1])
			if paths.is_free(i, (m.target - paths.p[i]).dot(paths.n[i])): break
		m.state = State.CROSS; m.cross_v = 1.5 + 0.04 * m.id / maxf(walkers.size(), 1.0)
	c.waiting[g.from] = 0

func _cross(k: Walker, h: float) -> void:
	var g := k.party; var c := g.crossing; var way := c.along if g.from == 0 else -c.along
	var here := Vector2(k.pos.x, k.pos.z); var done := (here - c.mid).dot(way)      # -half at the near kerb, +half at the far one
	var speed := k.cross_v * (1.1 if _hurry > 1.0 else 1.0)
	k.think -= h
	if k.think <= 0.0:
		k.think = 0.12
		var island := c.edge.median >= 1.0 and not c.edge.one_way; var first := done < -0.1
		if first:
			if not _clear_for(c, g.from == 0, -done / 1.6 + 0.3): k.cross_v = 3.0
			elif island: k.cross_v = minf(k.cross_v, 1.6)
		elif island and done < 0.5 and k.cross_v < 2.0:
			## On the island between the two directions: the second half is a new decision.
			k.cross_v = 1.5 if _clear_for(c, g.from == 1, (c.half - done + 0.6) / 1.5 + 1.4) else 0.0
		elif done < c.half and not _clear_for(c, g.from == 1, (c.half - done + 0.3) / 1.6 + 0.3): k.cross_v = 3.0
		elif k.cross_v == 0.0: k.cross_v = 1.5
		speed = k.cross_v
	## Behind somebody who crosses the same way: keep a step back, unless there is a reason to run.
	if speed < 2.5:
		for q in parties:
			if q.crossing != c or q == g or q.from != g.from: continue
			for o in q.members:
				var r := Vector2(o.pos.x, o.pos.z) - here
				if o.state == State.CROSS and r.length_squared() < 0.42 and (r.dot(way) > 0.05 or r.dot(way) > -0.05 and o.id > k.id): speed = 0.0
	var d := k.target - here; var want := atan2(-d.x, -d.y)
	k.yaw = rotate_toward(k.yaw, want, TURN_RATE * h); k.v = move_toward(k.v, speed * maxf(cos(angle_difference(k.yaw, want)), 0.0), (3.5 if speed > k.v else 6.0) * h)
	var m := _facing(k) * minf(k.v * h, d.length()); k.pos.x += m.x; k.pos.z += m.y
	var edge := c.half - absf(done); k.pos.y = lerpf(0.15, 0.01, smoothstep(-0.05, 0.25, edge))
	if done < c.half + 0.35 and d.length() > 0.08: return
	_arrive(k)

func _arrive(k: Walker) -> void:
	var g := k.party; var c := g.crossing
	## The whole party belongs to the new pavement as soon as its first member is there.
	var q := paths.station(Vector2(k.pos.x, k.pos.z))
	if q[0] == null: return
	k.v = minf(k.v, 1.5); k.state = State.TURN; k.want_lat = -1.0; k.want_v = 9.0
	if g.way != q[0] or g.run != paths.runs[paths.run_of[paths.index(q[0], q[1])]]:
		for m in g.members: (_on_way[g.way] as Array).erase(m); (_on_way[q[0]] as Array).append(m)
		g.way = q[0]; var r := paths.run_of[paths.index(q[0], q[1])]; g.run = paths.runs[r] if r >= 0 else g.run
	var i := paths.index(q[0], q[1]); k.s = q[1]; k.lat = maxf((Vector2(k.pos.x, k.pos.z) - paths.p[i]).dot(paths.n[i]), 0.2); _wrap(k)
	for m in g.members: if m.state == State.CROSS: return
	g.crossing = null; g.passed = c; g.timer = _rng.randf_range(10.0, 60.0); g.turned = 0.0; g.dir = 1.0 if _rng.randf() < 0.5 or g.run.narrow and g.run.closed else -1.0; _choose_side(g)

## True when nothing can reach the painted crossing within `t` seconds, on the half where traffic arrives or leaves.
func _clear_for(c: CrowdPaths.Crossing, arriving: bool, t: float) -> bool:
	var g := _world.graph; var e := c.edge
	if e.one_way: arriving = not c.starts
	if arriving and _until_green(c.node, c.arm) < t + 0.8: return false
	for a in _world.traffic.agents:
		var front := a.length * 0.5; var lane := a.seg
		if lane.is_conn:
			if arriving: continue
			if lane.to_lane.edge == e and lane.node == c.node.name: if _reach(a, lane.length - a.s + 0.5 - front) < t: return false
			continue
		if lane.edge == e and lane.end_node == c.node.name and lane.forward != c.starts:
			var d := lane.length - 3.5 - a.s - front
			if not arriving or a.s - front > lane.length - 0.5: continue
			if a.claim != null or d < 0.5 or a.v * a.v / 7.0 > d + 1.0: return false
			continue
		if arriving: continue
		if lane.edge == e and lane.forward == c.starts:
			if a.s - front < 3.6: return false
			continue
		if lane.end_node != c.node.name: continue
		var left := lane.length - a.s
		if left < 34.0 and a.conn.to_lane.edge != e: continue       # nearer than this nobody changes the plan
		var wait := 0.0 if a.claim != null or g.light_for(lane) == 0 else _until_green(c.node, lane.arm)
		if wait + _reach(a, left + (a.conn.length if left < 34.0 else 6.0) + 0.5 - front) < t: return false
	return _player_clear(c, arriving, t)

## Seconds until the vehicle has covered d metres, if it speeds up as hard as traffic does.
func _reach(a: TrafficField.Agent, d: float) -> float:
	if d <= 0.0: return 0.0
	return (sqrt(a.v * a.v + 5.2 * d) - a.v) / 2.6

func _until_green(j: RoadLayout.JNode, arm: int) -> float:
	var x := _world.pack.signal_times; var each := x.x + x.y + x.z; var round_ := each * j.arms.size()
	var u := fposmod(_world.graph.signal_time + j.pos.x * 0.13 - arm * each, round_)
	return 0.0 if u < x.x + x.y else round_ - u

## Never in front of a player who could not stop, nor right under the nose of one who stands there.
func _player_clear(c: CrowdPaths.Crossing, arriving: bool, t: float) -> bool:
	if player == null: return true
	var d := Vector2(_at.x, _at.z) - c.mid; var over := d.dot(c.along); var out := d.slide(c.along).length()
	if absf(over) > c.half + 2.0: return true
	if out < _hl + 2.2: return false
	if out > 60.0 or _speed < 0.8: return true
	var toward := -_vel.dot(d.slide(c.along)) / out
	if toward < 0.5: return true
	if (over < 0.0) != arriving and out > 12.0: return true
	return (out - _hl - 1.6) / toward > t + 1.0

# ---- close-up people ----

func _assign() -> void:
	for k in walkers:
		if k.twin != null and (not k.out_now or k.pos.distance_to(_at) > NEAR + 3.0): look.give_back(k)
	for k in walkers:
		if k.twin == null and k.out_now and absf(k.pos.x - _at.x) < NEAR and absf(k.pos.z - _at.z) < NEAR and k.pos.distance_to(_at) < NEAR:
			if look.borrow(k): look.dress(k, k.act)
