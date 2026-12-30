class_name HumanCrowd
extends Node3D
## Many people for few draws: one MultiMesh for each body, posed on the graphics card. Use HumanAvatar up close.
##
## Every frame, or whenever something changed:
##     crowd.begin()
##     crowd.put(body, transform, HumanCrowd.WALK, phase, rate, tint)   # for each person in range
##     crowd.commit()
## body is an index into HumanBody.ids(). phase is 0 to 1 and means now; rate is turns of the clip a second, so the
## card keeps the legs going by itself between two calls. rate_for() gives the rate that suits a walking speed.
## For a clip that plays once (STEP_LEFT, STEP_RIGHT, STARTLE, SHOCK, POINT) pass rate 0 and your own phase, and move the person by
## shift(). The person faces -Z of the transform, feet at its origin; scale the transform by 0.97 to 1.03 for variety.

const DIR := "res://assets/people/crowd/"
const CLIPS: PackedStringArray = ["idle", "idle_b", "phone", "talk", "walk", "walk_fast", "run", "step_aside_l", "step_aside_r", "startle", "film_phone", "shock", "point"]
const IDLE := 0
const IDLE_B := 1
const PHONE := 2
const TALK := 3
const WALK := 4
const HURRY := 5
const RUN := 6
const STEP_LEFT := 7
const STEP_RIGHT := 8
const STARTLE := 9
const FILM := 10
const SHOCK := 11
const POINT := 12
const WRAP := 256.0                ## seconds after which the clock starts again, so that the numbers stay exact

var _mm: Array[MultiMesh] = []
var _mat: Array[ShaderMaterial] = []
var _n: PackedInt32Array = []
var _cards: MultiMesh               ## the dark ground under each of them, all in one draw
var _card_node: MultiMeshInstance3D
var _card_n := 0
var _now := 0.0
static var _data: Array[HumanCrowdBody] = []


## The library clip behind a crowd clip, which depends on who it is.
static func clip_for(name: String, who: Dictionary) -> String:
	var female: bool = who.get("sex", "m") == "f"
	match name:
		"idle_b": return "idle_3" if female else ("idle_4" if who.get("old", false) else "idle_2")
		"walk": return "walk_old" if who.get("old", false) else ("walk_f" if female else "walk")
		"walk_fast": return "walk" if who.get("old", false) else name      # elders do not stride, they walk quicker
	return name


static func bodies() -> Array[HumanCrowdBody]:
	if _data.is_empty():
		for id in HumanBody.ids():
			if HumanBody.facts(id).get("duty", "") != "": continue      # police and paramedics come last in the list and never mingle
			var d := load(DIR + id + ".res") as HumanCrowdBody
			if d == null: push_error("HumanCrowd: %s is not baked" % id)
			_data.append(d)
	return _data


## capacity: most people of one body that can be shown at once.
func setup(capacity: int = 24) -> void:
	for i in bodies().size():
		var d := _data[i]
		var m := ShaderMaterial.new()
		m.shader = preload("res://people/human_crowd.gdshader")
		m.set_shader_parameter("albedo_tex", load(HumanBody.DIR + d.id + "_albedo.webp"))
		m.set_shader_parameter("bones_tex", ImageTexture.create_from_image(d.poses))
		var c := d.clips.duplicate()
		c.resize(16)
		m.set_shader_parameter("clips", c)
		var looks := HumanBody.looks(d.id)
		var a: PackedColorArray = []
		var b: PackedColorArray = []
		for k in 8:
			a.append(looks[k % looks.size()][0])
			b.append(looks[k % looks.size()][1])
		m.set_shader_parameter("tints_a", a)
		m.set_shader_parameter("tints_b", b)
		_mat.append(m)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = d.mesh
		mm.instance_count = capacity
		mm.visible_instance_count = 0
		_mm.append(mm)
		var node := MultiMeshInstance3D.new()
		node.multimesh = mm
		node.material_override = m
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		node.custom_aabb = AABB(Vector3(-600, -5, -600), Vector3(1200, 30, 1200))
		add_child(node)
	_n.resize(_mm.size())
	_cards = MultiMesh.new(); _cards.transform_format = MultiMesh.TRANSFORM_3D; _cards.mesh = ShadeCard.person_mesh(); _cards.instance_count = capacity * 4; _cards.visible_instance_count = 0
	_card_node = MultiMeshInstance3D.new(); _card_node.multimesh = _cards; _card_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; _card_node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_card_node.custom_aabb = AABB(Vector3(-600, -5, -600), Vector3(1200, 30, 1200)); add_child(_card_node)


func set_shadows(on: bool) -> void:
	for n: MultiMeshInstance3D in get_children(): if n != _card_node: n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func set_box(b: AABB) -> void:
	for n: MultiMeshInstance3D in get_children(): n.custom_aabb = b


func begin() -> void:
	_n.fill(0)
	_card_n = 0


## Returns false when this body's list is full. tint is any number from tint_for().
func put(body: int, xf: Transform3D, clip: int, phase: float, rate: float, tint: int) -> bool:
	var n := _n[body]
	var mm := _mm[body]
	if n >= mm.instance_count: return false
	mm.set_instance_transform(n, xf)
	mm.set_instance_custom_data(n, Color(clip, fposmod(phase - rate * _now, 1.0) if rate != 0.0 else phase, rate, tint))
	_n[body] = n + 1
	if _card_n < _cards.instance_count: _cards.set_instance_transform(_card_n, xf); _card_n += 1
	return true


func commit() -> void:
	if _cards.visible_instance_count != _card_n: _cards.visible_instance_count = _card_n
	for i in _mm.size(): if _mm[i].visible_instance_count != _n[i]: _mm[i].visible_instance_count = _n[i]


## Bodies on screen now and the shade under all of them: this many draws.
func draws() -> int:
	var k := 0
	for n in _n: if n > 0: k += 1
	return k + (1 if _card_n > 0 else 0)


## Turns of a clip a second. For walking clips give the speed over the ground in m/s and the feet stay planted.
static func rate_for(body: int, clip: int, mps: float = 0.0) -> float:
	var who := HumanBody.facts(HumanBody.ids()[body])
	var f := HumanClips.facts(clip_for(CLIPS[clip], who))
	var r := 1.0 / float(f.seconds)
	if f.has("speed") and mps > 0.0: r *= mps / (float(f.speed) * float(who.hip) / HumanClips.hips())
	return r


## Speed over the ground in m/s at which this body walks or runs most naturally.
static func natural_speed(body: int, clip: int) -> float:
	var who := HumanBody.facts(HumanBody.ids()[body])
	return float(HumanClips.facts(clip_for(CLIPS[clip], who)).get("speed", 0.0)) * float(who.hip) / HumanClips.hips()


static func seconds(body: int, clip: int) -> float:
	return float(HumanClips.facts(clip_for(CLIPS[clip], HumanBody.facts(HumanBody.ids()[body]))).seconds)


## How far a person has been carried by STEP_LEFT, STEP_RIGHT or STARTLE at a phase, in the person's own space.
static func shift(body: int, clip: int, phase: float) -> Vector3:
	var who := HumanBody.facts(HumanBody.ids()[body])
	var f := HumanClips.facts(CLIPS[clip])
	if not f.has("shift"): return Vector3.ZERO
	var v := HumanClips.vec(f.shift) * smoothstep(float(f.shift_time[0]), float(f.shift_time[1]), phase * float(f.seconds)) * float(who.hip) / HumanClips.hips()
	return Vector3(-v.x, 0.0, -v.z)


static func tint_for(rng: RandomNumberGenerator) -> int:
	return rng.randi() % 8


func _process(dt: float) -> void:
	_now += dt
	if _now > WRAP:       # everything on the card is shifted at the next put(); callers refill every frame or every few
		_now -= WRAP
	for m in _mat: m.set_shader_parameter("now", _now)
