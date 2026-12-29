extends TestCase
## Pedestrians, stepped by hand with the traffic and the lights of the real district.
const PACK := "res://world/packs/sabarpur.tres"
const DT := 1.0 / 30.0
static var _w: CityWorld
static var _seen: Dictionary = {}
static var _solid: Dictionary = {}

class Car extends Node3D:
	var linear_velocity := Vector3.ZERO
	var input := DriverInput.new()

func world() -> CityWorld:
	if _w == null or not is_instance_valid(_w):
		CrowdField.person_allowed = false
		_w = CityWorld.new(); get_tree().root.add_child(_w); _w.build(load(PACK), 7)
		_w.crowd.set_process(false); _w.traffic.enabled = false; _w.set_physics_process(false)
		_w.set_quality(2); _w.crowd.set_density(1.0); _w.crowd.set_limit(1.0); _w.traffic.set_density(1.0)
		for b: Array in _w.builder.ch.blocks:
			var t: Transform3D = b[0]; var h: Vector3 = b[1] * 0.5
			if t.origin.y - h.y < 1.7 and t.origin.y + h.y > 0.3: _file([t.affine_inverse(), h, 0.0], Vector2(t.origin.x, t.origin.z), Vector2(h.x, h.z).length())
		for p: Array in _w.builder.ch.posts: _file([p[0], Vector3.ZERO, p[1]], Vector2(p[0].x, p[0].z), p[1])
	return _w

func _file(it: Array, c: Vector2, r: float) -> void:
	for x in range(floori((c.x - r) / 4.0), floori((c.x + r) / 4.0) + 1):
		for y in range(floori((c.y - r) / 4.0), floori((c.y + r) / 4.0) + 1):
			var k := Vector2i(x, y)
			if not _solid.has(k): _solid[k] = []
			_solid[k].append(it)

## How deep the middle of a person stands inside something, with 12 cm of the body counted.
func _inside(p: Vector3) -> bool:
	for it: Array in _solid.get(Vector2i(floori(p.x / 4.0), floori(p.z / 4.0)), []):
		if it[2] > 0.0:
			if Vector2(p.x - it[0].x, p.z - it[0].z).length() < it[2] + 0.12: return true
		else:
			var q: Vector3 = (it[0] as Transform3D) * Vector3(p.x, 1.0, p.z); var h: Vector3 = it[1]
			if absf(q.x) < h.x + 0.12 and absf(q.z) < h.z + 0.12: return true
	return false

func _tick(w: CityWorld) -> void: w.graph.advance_signals(DT); w.traffic.tick(DT); w.crowd.tick(DT)

func _spread(player_at: Vector3) -> Car:
	var w := world(); var c := Car.new(); add_child(c); c.global_position = player_at; w.set_player(c)
	return c

## Three minutes at the signalled junction, everything measured on every step.
func _watch() -> Dictionary:
	if not _seen.is_empty(): return _seen
	var w := world(); var f := w.crowd; var c := _spread(Vector3(0, 0, 0))
	var o := {"solid": 0, "close": 0, "road": 0, "red": 0, "ahead": 0, "crossed": 0, "max_v": 0.0, "max_turn": 0.0, "slide": 0.0, "jump": 0.0, "out": 0, "states": {}, "acts": {}, "least": 9.0, "first": "", "us": 0, "stuck": 0, "shake": 0}
	f._age = 0.0
	for i in 4: _tick(w)
	var was: Dictionary = {}; var last_state: Dictionary = {}; var still: Dictionary = {}; var turns: Dictionary = {}
	for n in 5400:
		w.graph.advance_signals(DT); w.traffic.tick(DT)
		var t0 := Time.get_ticks_usec(); f.tick(DT); o.us += Time.get_ticks_usec() - t0
		var grid: Dictionary = {}
		for k in f.walkers:
			if not k.out_now: continue
			var close := absf(k.pos.x) < CrowdField.CLOSE and absf(k.pos.z) < CrowdField.CLOSE
			if last_state.get(k, -1) != k.state:
				if k.state == CrowdField.State.CROSS:
					o.crossed += 1; var q := k.party.crossing
					if w.graph.arm_light(q.node, q.arm) != 2: o.red += 1
				last_state[k] = k.state; o.states[k.state] = o.states.get(k.state, 0) + 1
			o.acts[k.act] = o.acts.get(k.act, 0) + 1
			if close and was.has(k) and k.alarm <= 0.0:
				var p: Array = was[k]; var m := Vector2(k.pos.x - p[0].x, k.pos.z - p[0].z); var l := m.length()
				o.jump = maxf(o.jump, l); o.max_v = maxf(o.max_v, l / DT)
				var turn := angle_difference(p[1], k.yaw) / DT; o.max_turn = maxf(o.max_turn, absf(turn))
				if absf(turn) > 1.0 and absf(float(turns.get(k, 0.0))) > 1.0 and turn * float(turns.get(k, 0.0)) < 0.0: o.shake += 1      # swings left and right on neighbouring steps
				turns[k] = turn
				if l > 0.012: o.slide = maxf(o.slide, absf(CrowdField._facing(k).angle_to(m)))
			if close: was[k] = [k.pos, k.yaw]
			else: was.erase(k)
			## Beyond FAR nobody is drawn and people only take coarse steps, so manners count up to there.
			if n % 5 == 0 and maxf(absf(k.pos.x), absf(k.pos.z)) < CrowdField.FAR:
				if k.state != CrowdField.State.CROSS:
					if _inside(k.pos): o.solid += 1; o.first += " solid %s %s state %d lat %.2f v %.1f place %s" % [k.id, k.pos, k.state, k.lat, k.v, f.paths.is_free(f.paths.closest(k.party.way, k.s), k.lat)] if o.first.length() < 200 else ""
					var hit := w.layout.clearance(Vector2(k.pos.x, k.pos.z), 4.0)
					if hit[0] < 0.0: o.road += 1; o.first += " road %s %s" % [k.id, k.pos] if o.first.length() < 200 else ""
				var key := Vector2i(floori(k.pos.x), floori(k.pos.z))
				for x in range(-1, 2): for y in range(-1, 2): for q: CrowdField.Walker in grid.get(key + Vector2i(x, y), []):
					var d := q.pos.distance_to(k.pos)
					if d < o.least: o.least = d
					if d < 0.36: o.close += 1; o.first += " close %s/%s states %d %d %.2f" % [k.id, q.id, k.state, q.state, d] if o.first.length() < 200 else ""
				if not grid.has(key): grid[key] = []
				grid[key].append(k)
			if k.state == CrowdField.State.CROSS:
				for a in w.traffic.agents:
					if a.v < 1.5: continue
					var r := a.xf.affine_inverse() * k.pos
					if absf(r.x) < a.width * 0.5 + 0.2 and -r.z > -a.length * 0.5 and -r.z < a.length * 0.5 + a.v * 0.6: o.ahead += 1; o.first += " ahead %s of %s v %.1f" % [k.id, a.kind, a.v] if o.first.length() < 200 else ""
			if k.state == CrowdField.State.WALK and k.v < 0.1: still[k] = still.get(k, 0) + 1
			else: still.erase(k)
			if still.get(k, 0) == 300: o.stuck += 1
	for k in f.walkers: o.out += int(k.out_now)
	o.us = o.us / 5400.0; print("      crowd ", o)
	c.queue_free(); _seen = o
	return o

func test_pavements_are_found() -> void:
	await get_tree().process_frame
	var w := world(); var p := w.crowd.paths; var open := 0; var total := 0.0
	for i in p.p.size(): open += int(p.valid[i] != 0)
	for q in p.ways: total += q.length
	print("      ways %d, %.0f m, passable %.0f %%, runs %d, spots %d, crossings %d" % [p.ways.size(), total, 100.0 * open / p.p.size(), p.runs.size(), p._spots.size(), p.crossings.size()])
	check(p.ways.size() >= 6 and total > 3000.0, "walkways missing")
	check(open > p.p.size() * 0.80, "only %d of %d stations can be passed" % [open, p.p.size()])
	check(p.crossings.size() == 4, "%d signalled crossings" % p.crossings.size())
	var kinds: Dictionary = {}
	for s in p._spots: kinds[s.kind] = kinds.get(s.kind, 0) + 1
	for k in 5: check(kinds.get(k, 0) > 0, "no spot of kind %d" % k)

func test_nobody_stands_inside_anything() -> void: equal(_watch().solid, 0, "people inside solid things," + _watch().first)
func test_nobody_walks_on_the_road_outside_crossings() -> void: equal(_watch().road, 0, "people on the road," + _watch().first)
func test_people_keep_apart() -> void: equal(_watch().close, 0, "people closer than 36 cm," + _watch().first)
func test_crossing_is_lawful_and_safe() -> void:
	var o := _watch(); check(o.crossed >= 6, "only %d crossed in three minutes" % o.crossed); equal(o.red, 0, "started on a red man"); equal(o.ahead, 0, "stood in front of a moving vehicle," + o.first)
func test_movement_is_smooth() -> void:
	var o := _watch()
	check(o.max_v < 3.2, "fastest %.2f m/s" % o.max_v); check(o.jump < 0.11, "largest step %.3f m" % o.jump); check(o.max_turn < CrowdField.TURN_RATE + 0.05, "turns at %.2f rad/s" % o.max_turn)
	check(o.slide < 0.35, "moves %.2f rad beside its heading" % o.slide); check(o.shake < 40, "shook %d times" % o.shake); check(o.stuck <= 2, "%d people stuck for ten seconds" % o.stuck)
func test_life_is_varied() -> void:
	var o := _watch(); check(o.out > 90, "only %d people out" % o.out)
	for a in [CrowdLook.Act.SHOP, CrowdLook.Act.PHONE, CrowdLook.Act.TALK, CrowdLook.Act.IDLE, CrowdLook.Act.MOVE]: check(o.acts.get(a, 0) > 500, "activity %d hardly seen" % a)
	check(o.acts[CrowdLook.Act.MOVE] > 0.25 * (o.acts[CrowdLook.Act.TALK] + o.acts[CrowdLook.Act.SHOP]), "hardly anybody walks")
	var sizes: Dictionary = {}
	for g in world().crowd.parties: sizes[g.members.size()] = sizes.get(g.members.size(), 0) + 1
	check(sizes.get(1, 0) > 20 and sizes.get(2, 0) > 5 and sizes.get(3, 0) > 0, "party sizes %s" % sizes)

func test_neighbours_differ() -> void:
	var f := world().crowd; var twins := 0
	for a: CrowdField.Walker in f.walkers:
		for b in f.walkers:
			if a.id < b.id and a.kind == b.kind and a.tint == b.tint and a.pos.distance_to(b.pos) < 8.0: twins += 1
	check(twins <= 1, "%d pairs of look-alikes within 8 m" % twins)

## Drives a vehicle along pavements with people on them. Nobody may end up inside it, and all must react quickly.
func test_people_step_clear_of_the_player() -> void:
	var w := world(); var f := w.crowd; var c := _spread(Vector3(0, 0, 0)); var met := 0; var hit := 0; var late := 0; var worst := 0.0; var fast := 0.0; var note := ""
	for speed: float in [4.0, 8.0, 12.0]:
		for g in f.parties.slice(0, 40):
			var k: CrowdField.Walker = g.members[0]
			if not k.out_now or f.paths.width[f.paths.index(g.way, k.s)] < 2.2 or k.state == CrowdField.State.CROSS: continue
			var i := f.paths.index(g.way, k.s); var dir := f.paths.t[i]
			## Half on the pavement, straight at them from 25 m away.
			var at := f.paths.p[i] + f.paths.n[i] * 0.35; var from := at - dir * 25.0
			c.global_transform = Transform3D(Basis.looking_at(Vector3(dir.x, 0, dir.y), Vector3.UP), Vector3(from.x, 0, from.y)); c.linear_velocity = Vector3(dir.x, 0, dir.y) * speed
			var seen: Dictionary = {}; var since: Dictionary = {}; var before: Dictionary = {}
			## The vehicle is put down out of nowhere here, so whoever stands on that very spot does not count.
			var under: Array = f.walkers.filter(func(o: CrowdField.Walker) -> bool: return Vector2(o.pos.x - from.x, o.pos.z - from.y).length() < 3.0)
			for n in int(38.0 / speed / DT):
				c.global_position += c.linear_velocity * DT; f.tick(DT)
				var inv := c.global_transform.affine_inverse()
				for o in f.walkers:
					if not o.out_now or absf(o.pos.x - c.global_position.x) > 25.0 or absf(o.pos.z - c.global_position.z) > 25.0: continue
					var r := inv * o.pos
					## In its path and near enough to be noticed. Most have already moved when it is 1.4 s away.
					if absf(r.x) < f._hw + 0.2 and -r.z > f._hl and -r.z < f._hl + speed * 2.5 and not seen.has(o): seen[o] = true; met += 1
					## In its path and less than 1.4 s away: the clock runs until the person moves aside.
					if absf(r.x) < f._hw + 0.2 and -r.z > f._hl and -r.z < f._hl + speed * 1.4:
						if not since.has(o): since[o] = 0.0; before[o] = o.pos
						if o.alarm <= 0.0 and o.pos.distance_to(before[o]) < 0.05: since[o] += DT
						worst = maxf(worst, since[o])
					if absf(r.x) < f._hw and absf(r.z) < f._hl and not under.has(o):
						hit += 1
						if note.length() < 200: note += " #%d v%.0f lat %.2f of %.1f state %d (%.2f %.2f)" % [o.id, speed, o.lat, f.paths.width[f.paths.index(o.party.way, o.s)], o.state, r.x, r.z]
					if o.alarm > 0.0: fast = maxf(fast, o.slip.length())
	c.linear_velocity = Vector3.ZERO
	print("      met %d people, slowest reaction %.2f s, fastest %.1f m/s, inside %d" % [met, worst, fast, hit])
	check(met >= 20, "only %d people were in the way" % met); check(worst <= 0.5, "reaction took %.2f s" % worst); equal(hit, 0, "person-steps inside the vehicle," + note); check(fast <= CrowdField.ALARM_SPEED + 0.01, "%.1f m/s" % fast)
	c.queue_free()

func test_people_hear_the_horn() -> void:
	var w := world(); var f := w.crowd; var c := _spread(Vector3(400, 0, 400)); c.position = f.walkers[0].pos + Vector3(4, 0, 0)
	for i in 3: f.tick(DT)
	var near := 0; var deaf := 0; c.input.horn = true
	for i in 12: f.tick(DT)
	for k in f.walkers:
		if k.out_now and k.pos.distance_to(c.global_position) < CrowdField.HORN_RANGE - 2.0: near += 1; deaf += int(k.wary <= 0.0)
	check(near > 0, "nobody near"); equal(deaf, 0, "people who did not notice within 0.4 s"); c.queue_free()

func test_density_follows_without_popping() -> void:
	var w := world(); var f := w.crowd; f._age = 10.0; var many := 0; var few := 0
	f.set_density(1.0); f._census()
	for k in f.walkers: many += int(k.out_now)
	f.set_density(0.3); f._census()
	for k in f.walkers: few += int(k.out_now)
	check(few < many * 0.45, "%d of %d people still out" % [few, many]); f.set_density(1.0); f._census()

func test_same_seed_same_people() -> void:
	var w := world(); var a := CrowdPaths.new(w, 5); var b := CrowdPaths.new(w, 5)
	equal(hash(a.valid), hash(b.valid), "two builds differ")

## Same number of people as before: at most what the old crowd took on this machine (see the report).
func test_cost() -> void:
	var o := _watch(); check(o.us < 900.0, "%.0f us a step" % o.us)

func test_zz_clean_up() -> void:
	_w.queue_free(); _w = null; _solid.clear(); await get_tree().process_frame
