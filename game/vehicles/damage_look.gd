class_name DamageLook
extends Node
## Dents, scratches, cracked glass and smoke for the player's vehicle, on the models and materials that exist.
## Dents move vertices of a copy of the mesh, so they cost no draw call. Scratches and cracks are one thin skin over the
## body (one draw call), smoke is one small fixed pool (one more). Undamaged there is nothing: the original meshes are shown.

const PARTS: PackedStringArray = ["Body", "DoorRL", "Handlebar"]  ## handlebar only on the bike, elsewhere it is indoors
const NO_DENT: PackedStringArray = ["Seat"]
const NO_SCRATCH: PackedStringArray = ["Seat", "Rubber", "Glass", "LightFront", "LightRear"]
const CELL: float = 0.25
const WEAKEST: float = 1.0        ## m/s, below it nothing shows
const DEEPEST: float = 0.13       ## metres a vertex can move in all
const MAX_HITS: int = 8           ## patches of scratches kept, the oldest goes first
const GLASS_FROM: float = 5.0     ## m/s
const GLASS_REACH: float = 1.5
const SMOKE_FROM: float = 0.6     ## level
const SMOKE_PUFFS: int = 14
const LIFT: float = 0.0025        ## of the skin above the paint
const MASK := "res://assets/props/damage_mask.png"
## r scratch cover, g its brightness, b cracks. COLOR.r says which of the two, gb where down is in the picture, a how strong.
const SKIN_SHADER: String = """shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D mask : filter_linear_mipmap, repeat_disable;
void fragment() {
	vec3 t = texture(mask, UV).rgb;
	vec2 e = step(abs(UV - 0.5), vec2(0.5));
	float crack = step(0.5, COLOR.r);
	// The hollow: dark under its upper rim, light on the lower one. The models are too coarse to show it by themselves.
	vec2 q = UV * 2.0 - 1.0;
	float low = dot(q, COLOR.gb * 2.0 - 1.0);
	float bowl = max(1.0 - dot(q, q) * 1.9, 0.0);
	float shade = bowl * smoothstep(0.30, -0.40, low) * 0.60;
	float shine = bowl * bowl * (1.0 - bowl) * smoothstep(0.0, 0.5, low) * 1.5;
	float base = shade + shine;
	float a = t.r + base * (1.0 - t.r);
	vec3 metal = mix(vec3(0.035), vec3(0.50, 0.50, 0.49), t.g);
	vec3 hollow = vec3(shine / max(base, 0.001) * 0.75);
	ALBEDO = mix(mix(hollow, metal, t.r / max(a, 0.001)), vec3(0.80, 0.86, 0.86), crack);
	ALPHA = mix(a, t.b, crack) * COLOR.a * e.x * e.y;
	ROUGHNESS = mix(0.75, 0.25, crack);
}"""

static var _sources: Dictionary = {}  ## Mesh -> Array[Surf], read once a model
static var _skin_mat: ShaderMaterial

var level: float = 0.0            ## 0 as new, 1 wreck

var _vehicle: RideVehicle
var _parts: Array[Part] = []
var _hits: Array[Dictionary] = []
var _cracks: Array[Dictionary] = []
var _skin: MeshInstance3D
var _smoke: GPUParticles3D
var _waiting: bool = false
var _rng := RandomNumberGenerator.new()


class Surf:
	var name: String
	var material: Material
	var arrays: Array
	var pos: PackedVector3Array
	var verts: Dictionary = {}        ## cell -> PackedInt32Array of vertices
	var tris: Dictionary = {}         ## cell of the centre -> PackedInt32Array of first index


class Part:
	var node: MeshInstance3D
	var original: Mesh
	var surfs: Array                  ## of Surf
	var now: Array = []               ## per surface [positions, normals, colours], empty while untouched
	var dirty: bool = false
	var box: AABB
	var rest: Transform3D             ## part to vehicle


## Call once after the vehicle is in the tree, best while a loading screen is up: the meshes are read back here.
func bind(v: RideVehicle) -> void:
	if _vehicle != null: repair()
	if is_instance_valid(_skin): _skin.queue_free()
	if is_instance_valid(_smoke): _smoke.queue_free()
	_skin = null
	_smoke = null
	_parts.clear()
	_vehicle = v
	_rng.seed = 7
	if v == null or v.visual == null or v.visual.model == null: return
	for n in PARTS:
		if n == "Handlebar" and v.spec.kind != VehicleSpec.Kind.BIKE: continue
		var mi := v.visual.model.find_child(n, true, false) as MeshInstance3D
		if mi == null or mi.mesh == null: continue
		var p := Part.new()
		p.node = mi
		p.original = mi.mesh
		p.surfs = _read(mi.mesh)
		p.box = mi.mesh.get_aabb()
		p.rest = _to_vehicle(mi)
		_parts.append(p)


## at: where it was hit, in the vehicle's own space. strength: m/s of the impact.
func add(at: Vector3, strength: float) -> void:
	if _parts.is_empty() or strength < WEAKEST: return
	level = 1.0 - (1.0 - level) * (1.0 - 0.75 * smoothstep(1.5, 12.0, strength))
	var t: float = clampf(inverse_lerp(2.0, 12.0, strength), 0.0, 1.0)
	var small: float = 0.6 if _vehicle.spec.kind == VehicleSpec.Kind.BIKE else 1.0
	var radius: float = lerpf(0.26, 0.62, t) * small
	var depth: float = lerpf(0.012, 0.125, t) * small
	# The contact point can be a little off the skin: the nearest vertex of all parts is the middle of the dent.
	var best: float = INF
	var middle: Vector3 = at
	var hit_part: Part = null
	for p in _parts:
		var q: Vector3 = _nearest(p, p.rest.affine_inverse() * at, NO_DENT)
		if q.is_finite():
			var w: Vector3 = p.rest * q
			if w.distance_squared_to(at) < best:
				best = w.distance_squared_to(at)
				middle = w
				hit_part = p
	if hit_part == null: return
	var body: Part = _parts[0]
	var half: Vector3 = body.box.size * 0.5
	var from: Vector3 = (body.rest.affine_inverse() * middle - body.box.get_center()) / half
	var out: Vector3 = (body.rest.basis * Vector3(from.x * absf(from.x), from.y * absf(from.y) * 0.4, from.z * absf(from.z))).normalized()
	if not out.is_finite() or out == Vector3.ZERO: out = Vector3.FORWARD
	for p in _parts:
		var inv: Transform3D = p.rest.affine_inverse()
		_dent(p, inv * middle, (inv.basis * -out).normalized(), radius, depth)
	var binv: Transform3D = body.rest.affine_inverse()
	_hits.append({"at": binv * middle, "out": (binv.basis * out).normalized(), "size": radius * 1.25, "turn": _rng.randf() * TAU, "force": lerpf(0.55, 1.0, t)})
	if _hits.size() > MAX_HITS: _hits.pop_front()
	if strength >= GLASS_FROM: _crack(body, binv * middle, t)
	if not _waiting:
		_waiting = true
		_commit.call_deferred()


## Everything as it was built: the very same meshes, nothing left over.
func repair() -> void:
	level = 0.0
	_waiting = false
	_hits.clear()
	_cracks.clear()
	for p in _parts:
		p.now = []
		p.dirty = false
		if is_instance_valid(p.node): p.node.mesh = p.original
	if is_instance_valid(_skin):
		_skin.visible = false
		_skin.mesh = null
	if is_instance_valid(_smoke):
		_smoke.emitting = false
		_smoke.visible = false


## Draw calls this adds right now, for the tests and the F3 overlay.
func draw_calls() -> int:
	var n: int = 0
	if is_instance_valid(_skin) and _skin.visible and _skin.mesh != null: n += _skin.mesh.get_surface_count()
	if is_instance_valid(_smoke) and _smoke.visible: n += 1
	return n


func _exit_tree() -> void:
	repair()


func _dent(p: Part, c: Vector3, push: Vector3, radius: float, depth: float) -> void:
	if not p.box.grow(radius).has_point(c): return
	for i in p.surfs.size():
		var s: Surf = p.surfs[i]
		if NO_DENT.has(s.name): continue
		var near: PackedInt32Array = _around(s.verts, c, radius)
		if near.is_empty(): continue
		if p.now.is_empty(): p.now.resize(p.surfs.size())
		if p.now[i] == null: p.now[i] = [s.pos.duplicate(), (s.arrays[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate(), _colors(s)]
		var pos: PackedVector3Array = p.now[i][0]
		var nrm: PackedVector3Array = p.now[i][1]
		var col: PackedColorArray = p.now[i][2]
		var r2: float = radius * radius
		for k in near:
			var q: Vector3 = s.pos[k]
			var d: Vector3 = q - c
			var u: float = 1.0 - d.length_squared() / r2
			if u <= 0.0: continue
			# A bowl with creases: sheet metal folds, it does not melt.
			var a: float = q.x * 23.0 + q.y * 11.0
			var b: float = q.z * 19.0 - q.y * 17.0
			var fold: float = 0.72 + 0.28 * sin(a) * cos(b)
			var h: float = depth * u * u * fold
			var slope: Vector3 = d * (-4.0 * depth * u * fold / r2) + Vector3(23.0 * cos(a) * cos(b), 11.0 * cos(a) * cos(b) + 17.0 * sin(a) * sin(b), -19.0 * sin(a) * sin(b)) * (0.28 * depth * u * u)
			pos[k] = q + (pos[k] + push * h - q).limit_length(DEEPEST)
			nrm[k] = (nrm[k] - slope * (push.dot(nrm[k]) / maxf(1.0 + push.dot(slope), 0.35))).normalized()
			var scuff: float = 1.0 - 0.38 * u * minf(depth / 0.05, 1.0) * (0.6 + 0.4 * sin(a * 1.7 + b))
			col[k] = Color(col[k].r * scuff, col[k].g * scuff, col[k].b * scuff, col[k].a)
		p.now[i][0] = pos
		p.now[i][1] = nrm
		p.now[i][2] = col
		p.dirty = true


func _crack(p: Part, c: Vector3, t: float) -> void:
	# The pane nearest to the hit, if it is near enough.
	for s: Surf in p.surfs:
		if s.name != "Glass": continue
		var idx: PackedInt32Array = s.arrays[Mesh.ARRAY_INDEX]
		var best: float = GLASS_REACH * GLASS_REACH
		var found: int = -1
		for i in range(0, idx.size(), 3):
			var m: Vector3 = (s.pos[idx[i]] + s.pos[idx[i + 1]] + s.pos[idx[i + 2]]) / 3.0
			if m.distance_squared_to(c) < best:
				best = m.distance_squared_to(c)
				found = i
		if found < 0: return
		var a: Vector3 = s.pos[idx[found]]
		var out: Vector3 = (s.pos[idx[found + 2]] - a).cross(s.pos[idx[found + 1]] - a).normalized()
		var mid: Vector3 = (a + s.pos[idx[found + 1]] + s.pos[idx[found + 2]]) / 3.0
		for old in _cracks:
			if (old.at as Vector3).distance_to(mid) < 0.15:      # the same spot again: the crack grows
				old.size = minf(old.size * 1.3, 0.75)
				return
		if _cracks.size() < 4: _cracks.append({"at": mid, "out": out, "size": lerpf(0.26, 0.55, t), "turn": _rng.randf() * TAU, "force": 0.95})


func _commit() -> void:
	if not _waiting or not is_inside_tree(): return
	_waiting = false
	for p in _parts:
		if not p.dirty or not is_instance_valid(p.node): continue
		p.dirty = false
		var m := ArrayMesh.new()
		for i in p.surfs.size():
			var s: Surf = p.surfs[i]
			var arrays: Array = s.arrays
			if p.now[i] != null:
				arrays = s.arrays.duplicate()
				arrays[Mesh.ARRAY_VERTEX] = p.now[i][0]
				arrays[Mesh.ARRAY_NORMAL] = p.now[i][1]
				arrays[Mesh.ARRAY_COLOR] = p.now[i][2]
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			m.surface_set_material(i, s.material)
			m.surface_set_name(i, s.name)
		p.node.mesh = m
	_make_skin()
	_run_smoke()


## Copies the triangles around each hit, lifts them a little and lays the picture on them from outside.
func _make_skin() -> void:
	var body: Part = _parts[0]
	var v: PackedVector3Array = []
	var n: PackedVector3Array = []
	var uv: PackedVector2Array = []
	var col: PackedColorArray = []
	for crack: bool in [false, true]:
		for h: Dictionary in (_cracks if crack else _hits):
			var out: Vector3 = h.out
			var side: Vector3 = out.cross(Vector3.UP if absf(out.y) < 0.9 else Vector3.RIGHT).normalized().rotated(out, h.turn)
			var up: Vector3 = side.cross(out)
			var size: float = h.size
			var down := Vector2(-side.y, -up.y).limit_length(1.0) * 0.5 + Vector2(0.5, 0.5)
			for i in body.surfs.size():
				var s: Surf = body.surfs[i]
				if crack != (s.name == "Glass") or (not crack and NO_SCRATCH.has(s.name)): continue
				var idx: PackedInt32Array = s.arrays[Mesh.ARRAY_INDEX]
				var touched: bool = not body.now.is_empty() and body.now[i] != null
				var pos: PackedVector3Array = body.now[i][0] if touched else s.pos
				var nrm: PackedVector3Array = body.now[i][1] if touched else s.arrays[Mesh.ARRAY_NORMAL]
				var flat: PackedVector3Array = s.arrays[Mesh.ARRAY_NORMAL]
				for f in _around(s.tris, h.at, size + CELL):
					var deep: float = (s.pos[idx[f]] - (h.at as Vector3)).dot(out)
					if not crack and (flat[idx[f]].dot(out) < 0.2 or deep < -0.20): continue
					if crack and absf(flat[idx[f]].dot(out)) < 0.5: continue
					var seen: bool = false
					for k in 3:
						var d: Vector3 = s.pos[idx[f + k]] - (h.at as Vector3)
						seen = seen or absf(d.dot(side)) < size and absf(d.dot(up)) < size
					if not seen and (s.pos[idx[f]] - (h.at as Vector3)).length() > size * 1.5: continue
					for k in 3:
						var j: int = idx[f + k]
						var d: Vector3 = s.pos[j] - (h.at as Vector3)
						v.append(pos[j] + nrm[j] * LIFT)
						n.append(nrm[j])
						uv.append(Vector2(d.dot(side), d.dot(up)) / (2.0 * size) + Vector2(0.5, 0.5))
						col.append(Color(1.0 if crack else 0.0, down.x, down.y, h.force))
	if v.is_empty(): return
	if not is_instance_valid(_skin):
		_skin = MeshInstance3D.new()
		_skin.name = "DamageSkin"
		_skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_skin.layers = body.node.layers
		body.node.add_child(_skin)
	if _skin_mat == null:
		_skin_mat = ShaderMaterial.new()
		_skin_mat.shader = Shader.new()
		_skin_mat.shader.code = SKIN_SHADER
		_skin_mat.set_shader_parameter("mask", load(MASK))
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_COLOR] = col
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, _skin_mat)
	_skin.mesh = m
	_skin.visible = true


func _run_smoke() -> void:
	if level < SMOKE_FROM: return
	if not is_instance_valid(_smoke):
		# A relative of the tyre smoke, so its material and pipeline are already loaded.
		_smoke = _vehicle.visual.smoke.duplicate() as GPUParticles3D
		_smoke.name = "EngineSmoke"
		_smoke.amount = SMOKE_PUFFS
		_smoke.lifetime = 2.2
		var pm := _smoke.process_material.duplicate() as ParticleProcessMaterial
		pm.direction = Vector3.UP
		pm.spread = 14.0
		pm.initial_velocity_min = 0.5
		pm.initial_velocity_max = 0.9
		pm.emission_box_extents = Vector3(0.16, 0.03, 0.10)
		pm.gravity = Vector3(0.15, 0.25, 0.0)
		pm.color = Color(0.62, 0.62, 0.64, 0.9)
		_smoke.process_material = pm
		match _vehicle.spec.kind:
			VehicleSpec.Kind.CAR: _smoke.position = Vector3(0.0, 0.90, -1.45)
			VehicleSpec.Kind.BIKE: _smoke.position = Vector3(0.0, 0.45, -0.10)
			_: _smoke.position = Vector3(0.0, 0.75, 1.20)      # the auto has its engine at the back
		_vehicle.visual.add_child(_smoke)
	_smoke.visible = true
	_smoke.emitting = true
	_smoke.amount_ratio = lerpf(0.5, 1.0, clampf((level - SMOKE_FROM) / (1.0 - SMOKE_FROM), 0.0, 1.0))


func _to_vehicle(n: Node3D) -> Transform3D:
	var t: Transform3D = n.transform
	var p: Node = n.get_parent()
	while p != null and p != _vehicle and p != _vehicle.visual:      # the lean of the bike is not part of it
		if p is Node3D: t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


static func _cell(p: Vector3) -> Vector3i:
	return Vector3i((p / CELL).floor())


static func _around(cells: Dictionary, c: Vector3, r: float) -> PackedInt32Array:
	var o: PackedInt32Array = []
	var a: Vector3i = _cell(c - Vector3.ONE * r)
	var b: Vector3i = _cell(c + Vector3.ONE * r)
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			for z in range(a.z, b.z + 1):
				var got: Variant = cells.get(Vector3i(x, y, z))
				if got != null: o.append_array(got)
	return o


static func _nearest(p: Part, at: Vector3, without: PackedStringArray) -> Vector3:
	var best: float = INF
	var o := Vector3(INF, INF, INF)
	for s: Surf in p.surfs:
		if without.has(s.name): continue
		var close: float = INF
		for c: Vector3i in s.verts: close = minf(close, ((Vector3(c) + Vector3.ONE * 0.5) * CELL).distance_to(at))
		if close == INF or close - CELL * 0.87 > sqrt(best): continue
		for c: Vector3i in s.verts:
			if ((Vector3(c) + Vector3.ONE * 0.5) * CELL).distance_to(at) > close + CELL * 1.74: continue
			for k: int in s.verts[c]:
				var d: float = s.pos[k].distance_squared_to(at)
				if d < best:
					best = d
					o = s.pos[k]
	return o


static func _colors(s: Surf) -> PackedColorArray:
	if s.arrays[Mesh.ARRAY_COLOR] != null: return (s.arrays[Mesh.ARRAY_COLOR] as PackedColorArray).duplicate()
	var o: PackedColorArray = []
	o.resize(s.pos.size())
	o.fill(Color.WHITE)
	return o


static func _read(mesh: Mesh) -> Array:
	if _sources.has(mesh): return _sources[mesh]
	var all: Array = []
	for i in mesh.get_surface_count():
		var s := Surf.new()
		s.material = mesh.surface_get_material(i)
		s.name = s.material.resource_name if s.material != null else ""
		s.arrays = mesh.surface_get_arrays(i)
		s.pos = s.arrays[Mesh.ARRAY_VERTEX]
		for k in s.pos.size(): _put(s.verts, _cell(s.pos[k]), k)
		var idx: PackedInt32Array = s.arrays[Mesh.ARRAY_INDEX]
		if not NO_SCRATCH.has(s.name) or s.name == "Glass":
			for k in range(0, idx.size(), 3): _put(s.tris, _cell((s.pos[idx[k]] + s.pos[idx[k + 1]] + s.pos[idx[k + 2]]) / 3.0), k)
		for cells: Dictionary in [s.verts, s.tris]:
			for c: Vector3i in cells: cells[c] = PackedInt32Array(cells[c])
		all.append(s)
	_sources[mesh] = all
	return all


static func _put(cells: Dictionary, c: Vector3i, k: int) -> void:
	if not cells.has(c): cells[c] = []
	(cells[c] as Array).append(k)
