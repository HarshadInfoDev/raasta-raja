class_name CrowdLook
extends Node3D
## How the people of CrowdField are drawn. Two sets of bodies behind the same few calls:
##   CLASSIC  the simple street figures of PropKit up to the horizon, `Person` close by
##   HUMAN    the baked people of HumanCrowd up to the horizon, `HumanAvatar` close by
## The movement does not know which one is in use. Switch with CrowdLook.wanted before the city is built.

enum {CLASSIC, HUMAN}
static var wanted := CLASSIC

const HUMAN_CROWD := "res://people/human_crowd.gd"
const TINTS: PackedColorArray = [Color(0.72, 0.20, 0.17), Color(0.80, 0.48, 0.16), Color(0.78, 0.66, 0.24), Color(0.36, 0.52, 0.26), Color(0.18, 0.48, 0.46), Color(0.24, 0.40, 0.66),
	Color(0.36, 0.28, 0.58), Color(0.66, 0.28, 0.48), Color(0.76, 0.73, 0.68), Color(0.45, 0.36, 0.28), Color(0.55, 0.62, 0.70), Color(0.24, 0.25, 0.30)]
## Close-up people of the classic set: street figure (shirt, sari, kurta, salwar) and the `Person` look that fits it.
const CLOSE_UP: Array[Vector2i] = [Vector2i(0, 0), Vector2i(1, 3), Vector2i(2, 1), Vector2i(3, 2), Vector2i(0, 4), Vector2i(1, 3)]

## What a person does, for choosing a clip.
enum Act {IDLE, SHOP, PHONE, TALK, MOVE}

var style := CLASSIC
var kinds := 4                          ## bodies to choose from
var tints := TINTS.size()               ## colourings of one body
var uses_person := false
var pace: PackedFloat32Array = []       ## natural speed of each body against an average adult
var _mm: Array[MultiMesh] = []
var _nodes: Array[MultiMeshInstance3D] = []
var _n: PackedInt32Array = []
var _human: Node3D                      ## HumanCrowd
var _turns: Array[PackedFloat32Array] = []  ## [body][clip] turns a second, for walking clips per m/s
var _pool: Array = []                   ## [body] -> spare close-up people
const CLIP_IDLE := 0
const CLIP_IDLE_B := 1
const CLIP_PHONE := 2
const CLIP_TALK := 3
const CLIP_WALK := 4
const CLIP_HURRY := 5
const CLIP_RUN := 6

func setup(w: CityWorld, mat: Material, many: int, seed: int, close_up: bool) -> void:
	style = wanted
	if style == HUMAN and not ResourceLoader.exists(HUMAN_CROWD): push_error("CrowdLook: no HumanCrowd in this build"); style = CLASSIC
	if style == HUMAN: _setup_human(many)
	else:
		for k in kinds:
			var m := ArrayMesh.new(); w.builder.props.walker(k).surface(m, mat)
			var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_custom_data = true; mm.mesh = m; mm.instance_count = maxi(many, 1); mm.visible_instance_count = 0; _mm.append(mm)
			var node := MultiMeshInstance3D.new(); node.multimesh = mm; node.custom_aabb = AABB(Vector3(-600, -5, -600), Vector3(1200, 20, 1200)); node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; add_child(node); _nodes.append(node)
			pace.append([1.0, 0.92, 1.0, 0.95][k])
		_n.resize(kinds)
	for k in kinds: _pool.append([])
	if close_up: _make_twins(seed)

func set_box(b: AABB) -> void:
	if _human != null: _human.set_box(b)
	for n in _nodes: n.custom_aabb = b

func _setup_human(many: int) -> void:
	_human = (load(HUMAN_CROWD) as GDScript).new(); add_child(_human)
	_human.setup(maxi(many, 1))
	kinds = _human.bodies().size(); tints = 100
	for b in kinds:
		var r: PackedFloat32Array = []
		for c in CLIP_RUN + 1: r.append(_human.rate_for(b, c, 1.0))
		_turns.append(r); pace.append(clampf(_human.natural_speed(b, CLIP_WALK) / 1.25, 0.6, 1.1))

func _make_twins(seed: int) -> void:
	if style == HUMAN:
		var avatar := load("res://people/human_avatar.gd") as GDScript
		for b in mini(kinds, 12): _add_twin(avatar.new(), seed + b * 31, b, b)
		uses_person = true
		return
	for c in ProjectSettings.get_global_class_list():
		if c["class"] != &"Person": continue
		var script: GDScript = load(c.path); var made := 0
		for q: Vector2i in CLOSE_UP: _add_twin(script.new(), seed + made * 31, q.y, q.x); made += 1
		uses_person = true

func _add_twin(p: Node3D, seed: int, look: int, kind: int) -> void:
	add_child(p); p.call("setup", seed, "pedestrian", look); p.visible = false; _pool[kind].append(p)

func set_shadows(on: bool) -> void:
	if _human != null: _human.set_shadows(on)
	for n in _nodes: n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# ---- drawing, every frame ----

func begin() -> void:
	if _human != null: _human.begin()
	else: _n.fill(0)

func put(k: CrowdField.Walker) -> void:
	if _human != null:
		var clip := k.clip
		_human.put(k.kind, k.xf, clip, k.phase, k.rate, k.tint)
		return
	var n := _n[k.kind]; _n[k.kind] = n + 1
	var mm := _mm[k.kind]; mm.set_instance_transform(n, k.xf)
	var c := TINTS[k.tint]; mm.set_instance_custom_data(n, Color(c.r, c.g, c.b, k.phase if k.rate > 0.0 else 0.0))

func commit() -> void:
	if _human != null: _human.commit()
	else: for i in _mm.size(): _mm[i].visible_instance_count = _n[i]

## Sets the clip and how fast it turns for what the person is doing. Called when speed or activity changed.
func dress(k: CrowdField.Walker, act: int) -> void:
	if act == Act.MOVE:
		k.clip = CLIP_WALK if k.v < 1.7 else (CLIP_HURRY if k.v < 2.4 else CLIP_RUN)
		k.rate = k.v * (_turns[k.kind][k.clip] if _human != null else 0.75)
	else:
		k.clip = [CLIP_IDLE, CLIP_IDLE_B, CLIP_PHONE, CLIP_TALK][act]
		k.rate = _turns[k.kind][k.clip] if _human != null else 0.0
	if k.twin != null: _act(k, act)

## A pose for somebody in an incident: any HumanAvatar animation close by, the nearest crowd clip far away.
const FAR_POSE := {"stumble": "startle", "wave_over": "film_phone", "argue": "talk", "phone": "phone", "call": "phone", "limp": "walk", "run": "run", "walk": "walk", "film_phone": "film_phone", "shock": "shock", "point": "point", "talk": "talk"}
func pose(k: CrowdField.Walker, clip: String, speed: float) -> void:
	if _human != null:
		var i := HumanCrowd.CLIPS.find(FAR_POSE.get(clip, "idle")); k.clip = maxi(i, 0)
		k.rate = _human.rate_for(k.kind, k.clip, speed)
	if k.twin == null: return
	k.twin.call("play", clip if style == HUMAN and HumanAvatar.ANIMS.has(clip) else ("walk" if speed > 0.1 else "idle"))
	if speed > 0.1 and style == HUMAN: k.twin.call("set_ground_speed", speed)

# ---- close-up people ----

## A close-up person of the same body, or null when all of them are busy.
func borrow(k: CrowdField.Walker) -> bool:
	if (_pool[k.kind] as Array).is_empty(): return false
	k.twin = (_pool[k.kind] as Array).pop_back(); k.twin.visible = true; k.twin.global_transform = k.xf
	return true

func give_back(k: CrowdField.Walker) -> void:
	## Somebody lying on a stretcher belongs to the stretcher for the moment, and would vanish with it.
	if k.twin.get_parent() != self: k.twin.call("leave_seat", self, k.xf)
	k.twin.visible = false; look_at_node(k, null); _pool[k.kind].append(k.twin); k.twin = null

func look_at_node(k: CrowdField.Walker, who: Node3D) -> void:
	if k.twin != null and k.twin.has_method("look_towards"): k.twin.call("look_towards", who)

func _act(k: CrowdField.Walker, act: int) -> void:
	var fine := style == HUMAN
	match act:
		Act.MOVE: k.twin.call("play", "run" if fine and k.v > 2.4 else "walk")
		Act.PHONE: k.twin.call("play", "phone")
		Act.TALK: k.twin.call("play", "talk" if fine else "idle")
		_: k.twin.call("play", "idle")
	## Feet keep time with the ground.
	if not fine: (k.twin.call("animation_player") as AnimationPlayer).speed_scale = clampf(k.v / 1.2, 0.3, 2.6) if act == Act.MOVE else 1.0
	elif act == Act.MOVE: k.twin.call("set_ground_speed", k.v)
