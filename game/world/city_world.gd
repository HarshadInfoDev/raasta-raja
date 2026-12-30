class_name CityWorld
extends Node3D
## Builds and runs one city district from a CityPack. Nothing outside world/ needs to know which city it is.

const TEX := "res://assets/world/tex/"
const SHADERS := "res://world/shaders/"
const MIRROR_LAYER := 1 << 24         ## what the reflections may draw; above the 20 layers normal cameras see
const MAP_SIZE := 512                ## lamp picture; twice that for a plan wider than 1500 m
const LOD_AT := 136.0                 ## metres to a 118 m piece's middle where plain blocks replace full facades
const HAZE := 1000.0                  ## nothing of a house is left in the haze beyond this

@export var auto_pack: CityPack       ## set in demo scenes that build themselves
@export var auto_seed: int = 7

var pack: CityPack
var layout: RoadLayout
var graph: RoadGraph
var builder: CityBuilder
var sky: SkyRig
var ropes: RopeField
var traffic: TrafficField
var crowd: CrowdField
var is_night: bool = false
var quality: int = 1
var fine: bool = true
var progress := Callable()         ## told the name of every finished part of build(), for the loading page
var build_ms: Dictionary = {}
var layout_print: Dictionary = {}    ## see _fingerprint, debug builds only
var stats: Dictionary = {}           ## triangles in the whole district by group
var _rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}
var _near: Array[GeometryInstance3D] = []
var _beams: MultiMeshInstance3D
var _beam_mat: ShaderMaterial
var _signal_mm: MultiMesh
var _signal_state: PackedInt32Array = []
var _mirror: SubViewport
var _mirror_cam: Camera3D
var _mirror_wanted := false
var _volumetrics := true
var _player: Node3D
var _hour := 9.0
var _rain := 0.0

func _ready() -> void:
	if auto_pack != null and pack == null: build(auto_pack, auto_seed)

func build(p: CityPack, seed: int) -> void:
	pack = p; _rng.seed = seed
	var t := Time.get_ticks_msec(); var t0 := t
	_register_texts()
	layout = RoadLayout.new(p); graph = RoadGraph.new(layout); var plans: Array[RoadLayout] = []
	for level in layout.levels: plans.append(RoadLayout.new(p, level))
	plans.append(layout)
	t = _lap("roads", t)
	var ch := CityChunks.new()
	var roads := RoadMesher.new(layout, ch, _rng); roads.build(plans); roads.land()
	t = _lap("road_mesh", t)
	builder = CityBuilder.new(p, plans[0], ch, _rng)
	builder.old_town(layout, roads.median_spots)
	for level in range(1, plans.size()): builder.new_streets(plans[level], layout, level, roads.late_spots[level - 1])
	if p.river.get("far_land", false): _far_railing(roads)
	_name_boards()
	t = _lap("buildings", t)
	## Where people can walk takes long to find out and needs only the finished plan: a second core does it meanwhile.
	var seeds := [_rng.randi(), _rng.randi()]; var found: Array = [null]
	var job := WorkerThreadPool.add_task(func() -> void: found[0] = CrowdPaths.new(self, seeds[1]), true)
	if OS.is_debug_build(): _count(ch); layout_print = _fingerprint(ch)
	_make_materials(); _make_meshes(ch); _make_water(); _make_ropes(); _make_beams(); _make_signals()
	t = _lap("meshes", t)
	_make_collision(ch)
	t = _lap("collision", t)
	sky = SkyRig.new(); add_child(sky); sky.setup(_mats.noise)
	for k: String in ["city", "moving", "asphalt", "paint", "leaf", "water", "bulb"]: sky.materials.append(_mats[k])
	_make_mirror()
	traffic = TrafficField.new(); add_child(traffic); traffic.setup(self, _mats.moving, seeds[0])
	WorkerThreadPool.wait_for_task_completion(job)
	crowd = CrowdField.new(); add_child(crowd); crowd.setup(self, _mats.moving, seeds[1], found[0])
	set_quality(quality); set_time(p.start_hour)
	t = _lap("life", t)
	build_ms["total"] = Time.get_ticks_msec() - t0

var kites: KiteField
## Names on public buildings, in Gujarati and English, and the kites over the river.
func _name_boards() -> void:
	if not builder.kites.is_empty(): kites = KiteField.new(); add_child(kites); kites.setup(builder.kites, 14)
	if builder.signs.is_empty(): return
	var f := (load("res://assets/fonts/mukta-vaani-gujarati-700.ttf") as FontFile).duplicate() as FontFile; f.fallbacks = [load("res://assets/fonts/mukta-vaani-latin-700.ttf")]
	for s: Array in builder.signs:
		var l := Label3D.new(); var names: Dictionary = pack.place_texts[s[1]]
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED; l.text = ("%s\n%s" if s[4] else "%s  ·  %s") % [names.get("gu", names.en), (names.en as String).to_upper()]; l.font = f; l.font_size = 72; l.line_spacing = -26.0; l.outline_size = 0
		l.pixel_size = s[3]; l.modulate = s[2]; l.visibility_range_end = 75.0; l.alpha_cut = Label3D.ALPHA_CUT_DISCARD; l.double_sided = false; l.transform = s[0]; add_child(l)

## The same embankment on the far side as on this one, between and beside the bridges.
func _far_railing(roads: RoadMesher) -> void:
	var w := RoadMesher.far_line(pack.river); var along := (w[1] - w[0]).normalized(); var cuts: Array[Vector2] = []
	for d in layout.decks:
		var hit: Vector2 = Geometry2D.line_intersects_line(d[0], d[1], w[0], along)
		var h: float = float(d[3]) / absf((d[1] as Vector2).cross(along)); var s := (hit - w[0]).dot(along); cuts.append(Vector2(s - h, s + h))
	## Paved from the street to the wall.
	var pc := MeshBuf.lay(Color(1.08, 1.03, 0.96), MeshBuf.PAVER); var h := RoadMesher.KERB_H - 0.005
	for e in layout.edges:
		if not e.late or e.deck: continue
		var side := -signf(RoadLayout.right(e.dir(e.length * 0.5)).dot(pack.river.water_dir))
		if not builder.waterside(e, e.length * 0.5, side): continue
		var n := maxi(1, int(e.length / 6.0)); var prev: Array = []
		for i in n + 1:
			var a := e.off(lerpf(e.cut_a, e.length - e.cut_b, float(i) / n), side * (e.half + e.pavement - 0.02)); var b := w[0] + along * (a - w[0]).dot(along)
			if not prev.is_empty():
				roads._up(roads.ch.f(a).ground, RoadMesher.v3(prev[0], h), RoadMesher.v3(a, h), RoadMesher.v3(b, h), RoadMesher.v3(prev[1], h), prev[0] * 0.5, a * 0.5, b * 0.5, (prev[1] as Vector2) * 0.5, pc, pc, pc, pc)
				roads._up(roads.ch.solid, RoadMesher.v3(prev[0], h), RoadMesher.v3(a, h), RoadMesher.v3(b, h), RoadMesher.v3(prev[1], h), a, b, b, a, pc, pc, pc, pc)
			prev = [a, b]
	cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var from := 0.0
	for c in cuts + [Vector2(w[0].distance_to(w[1]), 0.0)]:
		if c.x - from > 1.0: roads.railing(PackedVector2Array([w[0] + along * from, w[0] + along * c.x]), -(pack.river.water_dir as Vector2).normalized(), pack.river.water_y)
		from = c.y

func _lap(k: String, t: int) -> int:
	var n := Time.get_ticks_msec(); build_ms[k] = n - t
	if progress.is_valid(): progress.call(k)
	return n

func _register_texts() -> void:
	for lang in pack.languages:
		var tr_ := Translation.new(); tr_.locale = lang
		for k: String in pack.place_texts:
			if (pack.place_texts[k] as Dictionary).has(lang): tr_.add_message(k, pack.place_texts[k][lang])
		TranslationServer.add_translation(tr_)

# ---- contract ----

func spawn_transform() -> Transform3D:
	var loc := layout.locate(pack.spawn.road, pack.spawn.at); var e: RoadLayout.Edge = loc[0]
	var fwd: bool = pack.spawn.dir > 0
	var m := e.off(loc[1], (-1.0 if fwd else 1.0) * (e.half - e.shoulder - e.lane_w * 0.5)); var d := e.dir(loc[1]) * (1.0 if fwd else -1.0)
	return Transform3D(Basis.looking_at(Vector3(d.x, 0, d.y), Vector3.UP), Vector3(m.x, 0.0, m.y))

## A place to pick up or drop somebody. Distances are straight-line from `near`. If nothing lies in the band,
## the stop closest to the band is returned, so callers always get a valid one.
func random_stop(rng: RandomNumberGenerator, near: Vector3, min_d: float, max_d: float) -> Dictionary:
	var fit: Array[Dictionary] = []; var best: Dictionary = {}; var miss := INF
	for s in builder.stops:
		var d := near.distance_to(s.position)
		if d >= min_d and d <= max_d: fit.append(s)
		else:
			var m := min_d - d if d < min_d else d - max_d
			if m < miss: miss = m; best = s
	return (fit[rng.randi() % fit.size()] if not fit.is_empty() else best).duplicate()

## A box round `at` for things drawn in one go wherever they are. Small, so that shadows stay sharp and nothing is
## drawn behind the camera's back; without a player it holds the whole district.
func draw_box(at: Vector3, r: float) -> AABB:
	if r <= 0.0: var g := layout.bounds.grow(60.0); return AABB(Vector3(g.position.x, -5, g.position.y), Vector3(g.size.x, 30, g.size.y))
	return AABB(at - Vector3(r, 5.0 + at.y, r), Vector3(r * 2.0, 30, r * 2.0))

func set_player(p: Node3D) -> void:
	_player = p; ropes.target = p; traffic.player = p; crowd.player = p

func set_time(hours: float) -> void:
	_hour = fposmod(hours, 24.0); _look_again()
func set_rain(amount: float) -> void:
	_rain = clampf(amount, 0.0, 1.0); _look_again()

## Every change of sun or sky makes the engine redraw the reflection map, so small changes are collected:
## the sun moves about half a degree at a time, every five seconds at normal game speed.
const HOUR_STEP := 0.04
const RAIN_STEP := 0.05
var _shown := Vector2(0, -1)         ## hour and rain on screen now
var sky_updates := 0
func _look_again() -> void:
	var dh := absf(_hour - _shown.x); dh = minf(dh, 24.0 - dh)
	var dr := absf(_rain - _shown.y)
	var rain_ends := dr > 0.0 and (_rain == 0.0 or _rain == 1.0)
	if dh < HOUR_STEP and dr < RAIN_STEP and not rain_ends: return
	_shown = Vector2(_hour, _rain); sky_updates += 1
	_refresh_sky()

func _refresh_sky() -> void:
	sky.apply(_hour, _rain)
	is_night = sky.night > 0.5
	if kites != null: kites.set_weather(sky.night, _rain)
	(_mats.leaf as ShaderMaterial).set_shader_parameter("wind", 1.0 + _rain * 1.5)
	traffic.set_density(pack.traffic_at(_hour) * (1.0 - 0.25 * _rain)); crowd.set_density(pack.traffic_at(_hour) * (1.0 - 0.7 * _rain))
	_update_beams(); _update_mirror()

## 0 low, 1 medium, 2 high. Only flips switches on things that already exist, so it can be called while driving.
func set_quality(level: int) -> void:
	quality = clampi(level, 0, 2)
	sky.set_shadow_quality(quality > 0, 46.0 if quality == 2 else 32.0)
	sky.env.glow_enabled = quality > 0
	for n in _near: n.visibility_range_end = [48.0, 60.0, 80.0][quality]
	ropes.live = quality > 0
	traffic.set_limit([0.6, 1.0, 1.15][quality]); crowd.set_limit([0.35, 0.8, 1.0][quality]); crowd.set_shadows(quality == 2)
	set_volumetrics(quality > 0); set_reflections(quality == 2)

## Light cards under street lamps and headlight haze.
func set_volumetrics(on: bool) -> void:
	_volumetrics = on; _update_beams()
## Fine surfaces read many textures per pixel: grain, wear, streaks and relief. Without them walls and roads keep
## their base picture, colours, big stains and lamp light, at well under half the texture reads.
func set_fine(on: bool) -> void:
	fine = on
	for k: String in ["city", "moving", "asphalt", "paint"]: (_mats[k] as ShaderMaterial).set_shader_parameter("fine", on)
## Mirrored picture on wet roads and the river. Off falls back to the sky reflection.
func set_reflections(on: bool) -> void:
	_mirror_wanted = on; _update_mirror()

# ---- materials and meshes ----

func _tex(f: String) -> Texture:
	var r: Texture = load(TEX + f)
	if r == null: push_error("Missing world texture " + f)
	return r

func _make_materials() -> void:
	_mats.noise = _tex("noise.png")
	var lamp_tex := ImageTexture.create_from_image(_lamp_image())
	var g := layout.bounds.grow(25.0); var side := maxf(g.size.x, g.size.y); var rect := Vector4(g.position.x, g.position.y, side, side)
	for k: String in ["city", "moving", "asphalt", "paint", "leaf"]:
		var m := ShaderMaterial.new(); m.shader = load(SHADERS + {"city": "city", "moving": "city", "asphalt": "asphalt", "paint": "paint", "leaf": "cutout"}[k] + ".gdshader")
		m.set_shader_parameter("noise_tex", _mats.noise); m.set_shader_parameter("lamp_map", lamp_tex); m.set_shader_parameter("map_rect", rect); m.set_shader_parameter("dust", pack.dust)
		_mats[k] = m
	for k: String in ["city", "moving"]:
		_mats[k].set_shader_parameter("albedo_tex", _tex("city_albedo.png")); _mats[k].set_shader_parameter("nr_tex", _tex("city_nr.png")); _mats[k].set_shader_parameter("sign_tex", pack.sign_sheet)
	_mats.moving.set_shader_parameter("moving", true)
	_mats.asphalt.set_shader_parameter("albedo_tex", _tex("asphalt_albedo.png")); _mats.asphalt.set_shader_parameter("nr_tex", _tex("asphalt_nr.png")); _mats.asphalt.set_shader_parameter("wear_tex", _tex("road_wear.png"))
	_mats.leaf.set_shader_parameter("albedo_tex", _tex("cutout.png"))
	_mats.water = ShaderMaterial.new(); _mats.water.shader = load(SHADERS + "water.gdshader"); _mats.water.set_shader_parameter("noise_tex", _mats.noise)

## Every lamp is painted into one top-down picture that all ground and wall shaders read. No real lights needed.
func _lamp_image() -> Image:
	var g := layout.bounds.grow(25.0); var side := maxf(g.size.x, g.size.y); var n := MAP_SIZE if side < 1500.0 else MAP_SIZE * 2; var k := n / side
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8); img.fill(Color(0, 0, 0, 1))
	var stamps: Dictionary = {}
	for l: Array in builder.lamps:
		var c: Color = l[1]; var s: float = l[2]; var key := [c, snappedf(s, 0.05)]
		var r := int((5.0 + 13.0 * s) * k)
		if not stamps.has(key):
			var st := Image.create(r * 2 + 1, r * 2 + 1, false, Image.FORMAT_RGBA8)
			for x in r * 2 + 1:
				for y in r * 2 + 1:
					var d := Vector2(x - r, y - r).length() / r; var a := clampf(1.0 - d, 0.0, 1.0)
					st.set_pixel(x, y, Color(c.r, c.g, c.b, clampf(a * a * (0.35 + 0.65 * a) * minf(s, 1.25) * 0.8, 0.0, 1.0)))
			stamps[key] = st
		var p := (Vector2(l[0].x, l[0].z) - g.position) * k
		img.blend_rect(stamps[key], Rect2i(0, 0, r * 2 + 1, r * 2 + 1), Vector2i(p) - Vector2i(r, r))
	img.convert(Image.FORMAT_RGB8)
	return img

func _instance(m: Mesh, shadow: bool, layers_: int = 1) -> MeshInstance3D:
	var n := MeshInstance3D.new(); n.mesh = m; n.layers = layers_
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(n)
	return n

func _make_meshes(ch: CityChunks) -> void:
	for l: Array in builder.garlands: _garland(ch, l[0], l[1])
	## Buildings are cut into 118 m pieces. Road, paint and leaves are light, so four pieces share one draw.
	var wide: Dictionary = {}
	for k: Vector2i in ch.far:
		var b: CityChunks.Bucket = ch.far[k]; var q := Vector2i(floori(k.x / 2.0), floori(k.y / 2.0))
		if b.city.quads() > 0: var m := ArrayMesh.new(); b.city.surface(m, _mats.city); _instance(m, false).visibility_range_end = LOD_AT
		var t := ArrayMesh.new(); b.mid.surface(t, _mats.city); b.mid_leaf.surface(t, _mats.leaf)
		if t.get_surface_count() > 0: var mi := _instance(t, true); mi.visibility_range_end = 112.0
		if not wide.has(q): wide[q] = CityChunks.Bucket.new()
		var w: CityChunks.Bucket = wide[q]
		w.ground.add(b.ground, Transform3D.IDENTITY); w.asphalt.add(b.asphalt, Transform3D.IDENTITY); w.paint.add(b.paint, Transform3D.IDENTITY); w.leaf.add(b.leaf, Transform3D.IDENTITY)
	for w: CityChunks.Bucket in wide.values():
		var g := ArrayMesh.new(); w.asphalt.surface(g, _mats.asphalt); w.ground.surface(g, _mats.city)
		if g.get_surface_count() > 0: _instance(g, false)
		if w.paint.quads() > 0: var m := ArrayMesh.new(); w.paint.surface(m, _mats.paint); _instance(m, false).visibility_range_end = 420.0
		if w.leaf.quads() > 0: var m := ArrayMesh.new(); w.leaf.surface(m, _mats.leaf); _instance(m, true)
	_make_light_city(ch); _make_shadow_blocks(ch)
	for b: CityChunks.Bucket in ch.near.values():
		if b.city.quads() > 0: var m := ArrayMesh.new(); b.city.surface(m, _mats.city); _near.append(_instance(m, true))
		var t := ArrayMesh.new(); b.trim.surface(t, _mats.city); b.leaf.surface(t, _mats.leaf)
		if t.get_surface_count() > 0: _near.append(_instance(t, false))

## A light copy of the street: whatever shines, windows, trunks, and one plain block per building. It stands in
## for the full facades in the haze, and it is all the mirror camera draws.
func _make_light_city(ch: CityChunks) -> void:
	for b: CityChunks.Bucket in ch.far.values():
		var m := MeshBuf.new(); m.add(b.masses, Transform3D.IDENTITY)
		var src := b.city
		for i in range(0, src.v.size(), 4):
			var l := roundi(src.c[i].a * 255.0 / MeshBuf.STEP)
			if l < MeshBuf.WINDOW or (l > MeshBuf.MEDICAL and l < MeshBuf.SIGNS and l != MeshBuf.BARK): continue
			for k in 4: m.v.append(src.v[i + k]); m.n.append(src.n[i + k]); m.uv.append(src.uv[i + k]); m.c.append(src.c[i + k])
		if m.quads() == 0: continue
		var a := ArrayMesh.new(); m.surface(a, _mats.city)
		_instance(a, false, MIRROR_LAYER); var far := _instance(a, false); far.visibility_range_begin = LOD_AT; far.visibility_range_end = HAZE

## Buildings, poles and walls throw their shadows through plain blocks: same outline, a fraction of the triangles.
func _make_shadow_blocks(ch: CityChunks) -> void:
	var out: Dictionary = {}
	for b: Array in ch.blocks:
		var t: Transform3D = b[0]; var h: Vector3 = (b[1] as Vector3) * 0.5
		if h.y < 0.7 or h.x * h.z < 0.35: continue
		var m := _bucket(out, t.origin); var q := MeshBuf.new(); q.box(-h, h, Color.WHITE, MeshBuf.PLAIN, "d"); m.add(q, t)
	for p: Array in ch.posts:
		var m := _bucket(out, p[0]); m.tube(p[0], (p[0] as Vector3) + Vector3(0, p[2] * 1.5, 0), p[1] * 0.6, p[1] * 0.5, 4, Color.WHITE, MeshBuf.PLAIN)
	for m: MeshBuf in out.values():
		var a := ArrayMesh.new(); m.surface(a, _mats.city); _instance(a, true).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY

func _bucket(d: Dictionary, p: Vector3) -> MeshBuf:
	var k := Vector2i((Vector2(p.x, p.z) / 80.0).floor())
	if not d.has(k): d[k] = MeshBuf.new()
	return d[k]

func _garland(ch: CityChunks, a: Vector3, b: Vector3) -> void:
	var l := a.distance_to(b); var n := maxi(1, int(roundf(l / 1.1))); var u := Vector2(0.002, 0.752)
	for i in n:
		var p := a.lerp(b, float(i) / n); var q := a.lerp(b, float(i + 1) / n); var dn := Vector3(0, -0.62, 0)
		ch.nr3(p).leaf.quad(p + dn, q + dn, q, p, u + Vector2(0, 0.246), u + Vector2(0.246, 0.246), u + Vector2(0.246, 0), u, Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0))

## Numbers that change if any building, road, kerb, prop, stop or lamp moves. Colours and textures do not matter.
func _fingerprint(ch: CityChunks) -> Dictionary:
	var boxes: Array = []; var lots: Array = []; var stops: Array = []; var lamps: Array = []
	for b: Array in ch.blocks: boxes.append([(b[0] as Transform3D).origin.snappedf(0.001), (b[0] as Transform3D).basis.x.snappedf(0.001), (b[1] as Vector3).snappedf(0.001)])
	for l in builder.lots: lots.append([l.center.snappedf(0.001), l.half.snappedf(0.001)])
	for s in builder.stops: stops.append([(s.position as Vector3).snappedf(0.001), s.name_key])
	for l: Array in builder.lamps: lamps.append((l[0] as Vector3).snappedf(0.001))
	var hull: Array = []
	for k: Vector2i in ch.far:
		var v: PackedVector3Array = ch.far[k].city.v + ch.far[k].mid.v + ch.far[k].ground.v
		if v.is_empty(): continue
		var lo := v[0]; var hi := v[0]
		for q in v: lo = lo.min(q); hi = hi.max(q)
		hull.append([k, lo.snappedf(0.01), hi.snappedf(0.01)])
	return {"boxes": boxes.size(), "boxes_hash": hash(boxes), "posts_hash": hash(ch.posts), "ground_hash": hash(ch.solid.v), "lots_hash": hash(lots), "stops_hash": hash(stops), "lamps_hash": hash(lamps), "hull_hash": hash(hull)}

func _count(ch: CityChunks) -> void:
	var o := {"far_city": 0, "far_ground": 0, "far_mid": 0, "far_mid_leaf": 0, "far_asphalt": 0, "far_leaf": 0, "far_paint": 0, "near_city": 0, "near_trim": 0, "near_leaf": 0}
	for b: CityChunks.Bucket in ch.far.values(): o.far_city += b.city.quads() * 2; o.far_ground += b.ground.quads() * 2; o.far_mid += b.mid.quads() * 2; o.far_mid_leaf += b.mid_leaf.quads() * 2; o.far_asphalt += b.asphalt.quads() * 2; o.far_leaf += b.leaf.quads() * 2; o.far_paint += b.paint.quads() * 2
	for b: CityChunks.Bucket in ch.near.values(): o.near_city += b.city.quads() * 2; o.near_trim += b.trim.quads() * 2; o.near_leaf += b.leaf.quads() * 2
	var by: Dictionary = {}
	for b: CityChunks.Bucket in ch.far.values():
		for i in range(0, b.city.c.size(), 4): var l := roundi(b.city.c[i].a * 255.0 / MeshBuf.STEP); by[l] = by.get(l, 0) + 2
	o["by_layer"] = by; o["ropes"] = [builder.wires.size(), builder.bunting.size(), builder.lights.size()]
	stats = o

func _make_water() -> void:
	if pack.river.is_empty(): return
	var bank: PackedVector2Array = pack.river.bank; var wd: Vector2 = pack.river.water_dir; var wy: float = pack.river.water_y
	var c := (bank[0] + bank[-1]) * 0.5; var al := (bank[-1] - bank[0]).normalized()
	var b := MeshBuf.new(); var reach := 640.0 if pack.river.get("far_land", false) else 420.0
	var p := c - wd * 6.0 - al * reach; var q := c - wd * 6.0 + al * reach; var f: Vector2 = wd * (float(pack.river.far) + 8.0)
	b.quad_to(Vector3.UP, RoadMesher.v3(p, wy), RoadMesher.v3(q, wy), RoadMesher.v3(q + f, wy), RoadMesher.v3(p + f, wy), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Color.WHITE, Color.WHITE)
	var m := ArrayMesh.new(); b.surface(m, _mats.water); _instance(m, false)

func _make_ropes() -> void:
	ropes = RopeField.new(); add_child(ropes)
	var line := ArrayMesh.new(); var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3.ZERO, Vector3(0, 0, 1)]); line.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, a)
	var wm := StandardMaterial3D.new(); wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; wm.albedo_color = Color(0.035, 0.035, 0.04)
	ropes.add(builder.wires, line, wm, 0.8)
	var fl := MeshBuf.new(); var u := Vector2(0.252, 0.752); var k := Color(1, 1, 1, 0)
	fl.quad(Vector3(0, -0.42, 0), Vector3(0, -0.42, 1), Vector3(0, 0, 1), Vector3.ZERO, u + Vector2(0, 0.16), u + Vector2(0.246, 0.16), u + Vector2(0.246, 0), u, k, k)
	var fm := ArrayMesh.new(); fl.surface(fm, _mats.leaf); ropes.add(builder.bunting, fm, _mats.leaf, 5.0)
	var bl := MeshBuf.new(); var cols := [Color(1.0, 0.28, 0.12), Color(1.0, 0.78, 0.25), Color(0.25, 0.95, 0.40), Color(0.30, 0.55, 1.0)]
	var wk := Color(0.03, 0.03, 0.03, 0.0)
	bl.quad(Vector3(0.008, 0, 0), Vector3(0.008, 0, 1), Vector3(-0.008, 0.008, 1), Vector3(-0.008, 0.008, 0), Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, wk, wk)
	for i in 4:
		var o := Vector3(0, -0.10, 0.12 + i * 0.25); var d := Vector3(0.022, 0, 0.022); var up := Vector3(0, 0.085, 0); var lk := Color(cols[i], 1.0)
		bl.quad(o - d, o + d, o + d + up, o - d + up, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO, lk, lk)
	## The segment is stretched along z only, so bulbs widen a little on long strings; not visible from the road.
	var bm := ArrayMesh.new(); _mats.bulb = ShaderMaterial.new(); _mats.bulb.shader = load(SHADERS + "bulb.gdshader"); bl.surface(bm, _mats.bulb); ropes.add(builder.lights, bm, _mats.bulb, 3.0, 1 | MIRROR_LAYER)

func _make_beams() -> void:
	_beam_mat = ShaderMaterial.new(); _beam_mat.shader = load(SHADERS + "additive.gdshader")
	var m := ArrayMesh.new(); var a := []; a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-0.35, 0, 0), Vector3(0.35, 0, 0), Vector3(3.0, -6.3, 0), Vector3(-3.0, -6.3, 0)])
	a[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(-1, 0), Vector2(1, 0), Vector2(1, 1), Vector2(-1, 1)]); a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = m; mm.instance_count = builder.beams.size()
	for i in builder.beams.size(): mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, builder.beams[i]))
	_beams = MultiMeshInstance3D.new(); _beams.multimesh = mm; _beams.material_override = _beam_mat; _beams.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(_beams)

func _update_beams() -> void:
	if _beams == null: return
	var s := sky.night * (0.10 + 0.10 * _rain)
	_beams.visible = _volumetrics and s > 0.01
	_beam_mat.set_shader_parameter("strength", s)
	if traffic != null: traffic.set_beams(_volumetrics and sky.night > 0.4, 0.05 + 0.07 * _rain)

func _make_signals() -> void:
	var b := MeshBuf.new(); b.tube(Vector3.ZERO, Vector3(0, 0, 0.02), 0.135, 0.13, 12, Color.WHITE, MeshBuf.PLAIN, true)
	var m := ArrayMesh.new(); b.surface(m, null)
	_signal_mm = MultiMesh.new(); _signal_mm.transform_format = MultiMesh.TRANSFORM_3D; _signal_mm.use_colors = true; _signal_mm.mesh = m; _signal_mm.instance_count = builder.signal_heads.size() * 6
	for i in builder.signal_heads.size():
		_signal_state.append(-1)
		for k in 6: _signal_mm.set_instance_transform(i * 6 + k, builder.signal_heads[i][0] * Transform3D(Basis.IDENTITY if k < 3 or not builder.signal_heads[i][3] else Basis.from_scale(Vector3.ONE * 0.001), PropKit.SIGNAL_LAMPS[k if k < 3 or not builder.signal_heads[i][3] else 0]))
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.vertex_color_use_as_albedo = true
	var n := MultiMeshInstance3D.new(); n.multimesh = _signal_mm; n.material_override = mat; n.layers = 1 | MIRROR_LAYER; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(n)
	_glow_mm = MultiMesh.new(); _glow_mm.transform_format = MultiMesh.TRANSFORM_3D; _glow_mm.use_colors = true; _glow_mm.mesh = QuadMesh.new(); (_glow_mm.mesh as QuadMesh).size = Vector2(2, 2); _glow_mm.instance_count = builder.signal_heads.size() * 2
	var glow := ShaderMaterial.new(); glow.shader = load(SHADERS + "signal_glow.gdshader")
	var g := MultiMeshInstance3D.new(); g.multimesh = _glow_mm; g.material_override = glow; g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; g.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var town := layout.bounds.grow(60.0); g.custom_aabb = AABB(Vector3(town.position.x, -5, town.position.y), Vector3(town.size.x, 40, town.size.y)); add_child(g)
var _glow_mm: MultiMesh
const GLOWS: Array[Color] = [Color(0.10, 1.0, 0.42), Color(1.0, 0.62, 0.08), Color(1.0, 0.12, 0.08)]

func _physics_process(dt: float) -> void:
	if graph == null: return
	graph.advance_signals(dt)
	for i in builder.signal_heads.size():
		var h: Array = builder.signal_heads[i]; var st := graph.arm_light(layout.nodes[h[1]], h[2])
		if st == _signal_state[i]: continue
		_signal_state[i] = st
		for k in 2:
			var up: bool = k == 1 and not h[3]
			_glow_mm.set_instance_transform(i * 2 + k, (h[0] as Transform3D) * Transform3D(Basis.IDENTITY if k == 0 or up else Basis.from_scale(Vector3.ONE * 0.0001), PropKit.SIGNAL_LAMPS[st + (3 if up else 0)] if k == 0 or up else Vector3(0, -50, 0))); _glow_mm.set_instance_color(i * 2 + k, GLOWS[st])
		for k in 6:
			var on := (k % 3) == st      # 0 green, 1 yellow, 2 red, the same order as the lamps
			_signal_mm.set_instance_color(i * 6 + k, ([Color(0.1, 2.2, 0.7), Color(2.4, 1.5, 0.1), Color(2.8, 0.18, 0.08)][k % 3]) if on else ([Color(0.02, 0.09, 0.04), Color(0.10, 0.07, 0.01), Color(0.10, 0.02, 0.015)][k % 3]))

func _make_collision(ch: CityChunks) -> void:
	var g := StaticBody3D.new(); g.collision_layer = 1; g.collision_mask = 0; g.name = "Ground"
	var sh := ConcavePolygonShape3D.new(); sh.set_faces(ch.solid.faces()); var cs := CollisionShape3D.new(); cs.shape = sh; g.add_child(cs)
	var base := BoxShape3D.new(); base.size = Vector3(maxf(1200.0, layout.bounds.size.x + 520.0), 2, maxf(1200.0, layout.bounds.size.y + 520.0)); var bs := CollisionShape3D.new(); bs.shape = base; bs.position = Vector3(layout.bounds.get_center().x, RoadMesher.BASE_Y - 1.0, layout.bounds.get_center().y); g.add_child(bs)
	var s := StaticBody3D.new(); s.collision_layer = 2; s.collision_mask = 0; s.name = "Solids"
	var cache: Dictionary = {}
	for b: Array in ch.blocks:
		var key := (b[1] as Vector3).snappedf(0.05)
		if not cache.has(key): var bx := BoxShape3D.new(); bx.size = key.maxf(0.05); cache[key] = bx
		var o := s.create_shape_owner(s); s.shape_owner_add_shape(o, cache[key]); s.shape_owner_set_transform(o, b[0])
	for p: Array in ch.posts:
		var key := [p[1], p[2]]
		if not cache.has(key): var cy := CylinderShape3D.new(); cy.radius = p[1]; cy.height = p[2]; cache[key] = cy
		var o := s.create_shape_owner(s); s.shape_owner_add_shape(o, cache[key]); s.shape_owner_set_transform(o, Transform3D(Basis.IDENTITY, p[0] + Vector3(0, p[2] * 0.5, 0)))
	## Into the tree last: adding shapes to a live body rebuilds it every time.
	add_child(g); add_child(s)

# ---- mirrored view for wet roads and water ----

func _make_mirror() -> void:
	_mirror = SubViewport.new(); _mirror.size = Vector2i(320, 144); _mirror.render_target_update_mode = SubViewport.UPDATE_DISABLED; _mirror.msaa_3d = Viewport.MSAA_DISABLED; _mirror.positional_shadow_atlas_size = 0; _mirror.mesh_lod_threshold = 4.0
	add_child(_mirror)
	_mirror_cam = Camera3D.new(); _mirror_cam.cull_mask = MIRROR_LAYER; _mirror_cam.far = 110.0; _mirror_cam.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var e := Environment.new(); e.background_mode = Environment.BG_SKY; e.sky = sky.env.sky; e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	_mirror_cam.environment = e; _mirror.add_child(_mirror_cam); _mirror_cam.current = true
	for k: String in ["asphalt", "water"]: _mats[k].set_shader_parameter("mirror_tex", _mirror.get_texture())

func _update_mirror() -> void:
	if _mirror == null: return
	## Only worth its cost when something shines and something reflects.
	var want := clampf(maxf(_rain * 1.6 - 0.2, 0.0) + (0.4 if sky.night > 0.6 else 0.0), 0.0, 1.0) if _mirror_wanted else 0.0
	_mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS if want > 0.0 else SubViewport.UPDATE_DISABLED
	for k: String in ["asphalt", "water"]: _mats[k].set_shader_parameter("mirror", want)
	_mirror_cam.environment.ambient_light_color = sky.env.ambient_light_color; _mirror_cam.environment.ambient_light_energy = sky.env.ambient_light_energy

var head_strength := 11.0
var _head_on := false
## Lights the road in front of the player's lamp. Costs nothing while it is off.
func set_headlight(lamp: Transform3D, on: bool) -> void:
	if not on and not _head_on: return
	_head_on = on
	var d := -lamp.basis.z; var flat := Vector2(d.x, d.z).normalized()
	for k: String in ["asphalt", "paint"]:
		var m: ShaderMaterial = _mats[k]
		m.set_shader_parameter("head_at", Vector4(lamp.origin.x, lamp.origin.y, lamp.origin.z, head_strength if on else 0.0)); m.set_shader_parameter("head_dir", flat)

func _process(_dt: float) -> void:
	if _mirror == null or _mirror.render_target_update_mode == SubViewport.UPDATE_DISABLED: return
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	var vs := get_viewport().get_visible_rect().size; var want := Vector2i(vs * 0.25).max(Vector2i(16, 16))
	if _mirror.size != want: _mirror.size = want
	var t := cam.get_global_transform_interpolated() if cam.is_inside_tree() else cam.global_transform
	var f := Vector3(1, -1, 1)
	_mirror_cam.global_transform = Transform3D(Basis(t.basis.x * f, -(t.basis.y * f), t.basis.z * f), t.origin * f)
	_mirror_cam.fov = cam.fov; _mirror_cam.near = cam.near; _mirror_cam.keep_aspect = cam.keep_aspect
