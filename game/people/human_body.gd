class_name HumanBody
extends RefCounted
## Which bodies exist and how to make one. The files come from art/people (see art/people/CONTRACT.md there).

const DIR := "res://assets/people/"
const DRIVER_ID := "m1_driver"

static var _people: Dictionary = {}
static var _ids: PackedStringArray = []
static var _scenes: Dictionary = {}
static var _shared: Dictionary = {}


static func ids() -> PackedStringArray:
	if _ids.is_empty(): _load()
	return _ids


## sex, age, height, wear, hair, eye (height), tris from people.json, plus old and side_saddle.
static func facts(id: String) -> Dictionary:
	if _ids.is_empty(): _load()
	return _people.get(id, {})


static func _load() -> void:
	var j := load(DIR + "people.json") as JSON
	if j == null:
		push_error("HumanBody: people.json is missing")
		return
	_people = j.data
	for id: String in _people:
		_ids.append(id)
		var p: Dictionary = _people[id]
		p.old = float(p.get("age", 30)) >= 60.0
		p.side_saddle = (p.get("wear", []) as Array).has("saree")


## Index into ids() for a role. The driver has a uniform; everybody else is anybody but the driver.
static func pick(rng: RandomNumberGenerator, role: String) -> int:
	var all := ids()
	var driver := all.find(DRIVER_ID)
	if role == "driver" and driver >= 0: return driver
	var i := rng.randi_range(0, all.size() - (2 if driver >= 0 else 1))
	return i + 1 if driver >= 0 and i >= driver else i


## Metres up to which the full and the middle model are shown; the light one takes over beyond. Drivers are always close.
const LOD_AT := {"driver": [14.0, 40.0], "passenger": [8.0, 24.0], "pedestrian": [6.0, 18.0]}
const MARGIN := 0.6
## Multiplied onto cloth that may be tinted, so that the same shirt comes in several colours.
const TINTS: PackedColorArray = [Color(1, 1, 1), Color(1, 1, 1), Color(0.86, 0.92, 1.0), Color(1.0, 0.92, 0.84), Color(0.88, 1.0, 0.92), Color(1.0, 0.87, 0.89), Color(0.78, 0.78, 0.81), Color(0.98, 0.95, 0.84), Color(0.91, 0.86, 1.0), Color(0.62, 0.63, 0.68)]


## The model with its materials, detail levels and this person's cloth colours.
static func make(id: String, rng: RandomNumberGenerator, role: String = "pedestrian") -> Node3D:
	if not _scenes.has(id):
		_scenes[id] = load(DIR + id + ".glb")
		if _scenes[id] == null:
			push_error("HumanBody: no model for " + id)
			return null
	var root := (_scenes[id] as PackedScene).instantiate() as Node3D
	var a := TINTS[rng.randi() % TINTS.size()]
	var b := TINTS[rng.randi() % TINTS.size()]
	if role == "driver": a = Color.WHITE; b = Color.WHITE
	var far: Array = LOD_AT.get(role, LOD_AT.pedestrian)
	for m: MeshInstance3D in root.find_children("LOD*", "MeshInstance3D", true, false):
		var level := int(str(m.name).trim_prefix("LOD").left(1))
		for i in m.mesh.get_surface_count(): m.set_surface_override_material(i, material(id, i, level))
		m.set_instance_shader_parameter("tint_a", a)
		m.set_instance_shader_parameter("tint_b", b)
		if level > 0:
			m.visibility_range_begin = far[level - 1]
			m.visibility_range_begin_margin = MARGIN
		if level < 2:
			m.visibility_range_end = far[level]
			m.visibility_range_end_margin = MARGIN
	return root


## Shared by everybody with this body. surface 0 is skin and cloth, 1 is hair.
static func material(id: String, surface: int, level: int) -> ShaderMaterial:
	var key := "%s/%d/%d" % [id, surface, mini(level, 1)]
	if not _shared.has(key):
		var m := ShaderMaterial.new()
		m.shader = load(DIR + ("person_real.gdshader" if surface == 0 else "person_hair.gdshader")) as Shader
		for t: String in ["albedo", "nr"]:
			var tex := load("%s%s_%s.webp" % [DIR, id, t]) as Texture2D
			if tex == null: push_error("HumanBody: texture missing: %s_%s" % [id, t])
			m.set_shader_parameter(t + "_tex", tex)
		if surface == 0: m.set_shader_parameter("detail", level == 0)
		_shared[key] = m
	return _shared[key]


const HELMET := "res://assets/characters/helmet"
const HELMET_COLORS: Array = [["1d1f24", "8a8f98"], ["b0221f", "f0efe9"], ["1f4e8c", "e8e6df"], ["e9e7e0", "2a2c31"], ["3a3d42", "f2a71b"]]


## Sits on the head bone, 3 cm above the crown. Hidden until wear_helmet().
static func add_helmet(s: Skeleton3D, info: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	if not _shared.has("helmet_mesh"):
		var scene := load(HELMET + ".glb") as PackedScene
		if scene == null:
			push_error("HumanBody: no helmet")
			return null
		var root := scene.instantiate()
		_shared["helmet_mesh"] = ((root if root is MeshInstance3D else root.find_children("*", "MeshInstance3D", true, false)[0]) as MeshInstance3D).mesh
		root.free()
		var mat := ShaderMaterial.new()
		mat.shader = load("res://characters/person.gdshader") as Shader
		mat.set_shader_parameter("color_tex", load(HELMET + "_color.png"))
		mat.set_shader_parameter("data_tex", load(HELMET + "_data.png"))
		_shared["helmet_mat"] = mat
	var h := MeshInstance3D.new()
	h.mesh = _shared["helmet_mesh"]
	h.material_override = _shared["helmet_mat"]
	var c: Array = HELMET_COLORS[rng.randi() % HELMET_COLORS.size()]
	h.set_instance_shader_parameter("top_color", Color(c[0]))
	h.set_instance_shader_parameter("accent_color", Color(c[1]))
	var i := s.find_bone("head")
	var rest := s.get_bone_global_rest(i)
	var box := h.get_aabb()
	var crown := float(info.get("height", 1.7)) + 0.030
	const SIZE := 1.06
	## the helmet looks along -Z in its file, the skeleton along +Z
	var at := Transform3D(Basis(Vector3.UP, PI).scaled(Vector3.ONE * SIZE), Vector3(0.0, crown - box.end.y * SIZE, rest.origin.z + 0.012))
	h.transform = rest.affine_inverse() * at
	h.visible = false
	var head := BoneAttachment3D.new()
	head.bone_name = "head"
	s.add_child(head)
	head.add_child(h)
	return h


## A plain black phone in the right hand, along the fingers with the screen towards the thumb side.
static func add_phone(s: Skeleton3D) -> Node3D:
	if not _shared.has("phone"):
		var b := BoxMesh.new()
		b.size = Vector3(0.072, 0.150, 0.009)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("16181d")
		m.roughness = 0.25
		b.material = m
		_shared["phone"] = b
	var hand := BoneAttachment3D.new()
	hand.bone_name = "hand_r"
	s.add_child(hand)
	var i := s.find_bone("hand_r")
	var rest := s.get_bone_global_rest(i)
	var along := (s.get_bone_global_rest(s.find_bone("middle_01_r")).origin - rest.origin).normalized()
	var across := s.get_bone_global_rest(s.find_bone("index_01_r")).origin - s.get_bone_global_rest(s.find_bone("pinky_01_r")).origin
	across = (across - along * across.dot(along)).normalized()
	var palm := -along.cross(across)
	var p := MeshInstance3D.new()
	p.mesh = _shared["phone"]
	var b2 := rest.basis.transposed()
	p.transform = Transform3D(b2 * Basis(across, along, across.cross(along)).orthonormalized(), b2 * (along * 0.100 + palm * 0.026))
	p.visible = false
	hand.add_child(p)
	return p
