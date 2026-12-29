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


## sex, height, old, side_saddle, shares and whatever else people.json says.
static func facts(id: String) -> Dictionary:
	if _ids.is_empty(): _load()
	return _people.get(id, {})


static func _load() -> void:
	var j := load(DIR + "people.json") as JSON
	if j == null:
		push_error("HumanBody: people.json is missing")
		return
	_people = (j.data as Dictionary).get("people", j.data)
	for id: String in _people: _ids.append(id)


## Index into ids() for a role. The driver has a uniform; everybody else is anybody but the driver.
static func pick(rng: RandomNumberGenerator, role: String) -> int:
	var all := ids()
	var driver := all.find(DRIVER_ID)
	if role == "driver" and driver >= 0: return driver
	var i := rng.randi_range(0, all.size() - (2 if driver >= 0 else 1))
	return i + 1 if driver >= 0 and i >= driver else i


static func make(id: String, _rng: RandomNumberGenerator) -> Node3D:
	if not _scenes.has(id):
		_scenes[id] = load(DIR + str(facts(id).get("file", id + ".glb")))
		if _scenes[id] == null:
			push_error("HumanBody: no model for " + id)
			return null
	return (_scenes[id] as PackedScene).instantiate() as Node3D


static func add_helmet(_skeleton: Skeleton3D, _rng: RandomNumberGenerator) -> Node3D:
	return null


static func show_helmet(_rig: Node3D, helmet: Node3D, on: bool) -> void:
	if helmet != null: helmet.visible = on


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
