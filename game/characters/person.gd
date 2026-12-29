class_name Person
extends Node3D
## An everyday adult. Origin on the ground between the feet, faces -Z.
## setup() picks look, colours and height from the seed; play() cross-fades; sit_at() seats the person on a vehicle's seat marker.

const DIR := "res://assets/characters/"
const LOOKS: PackedStringArray = ["shirt", "kurta", "salwar", "sari", "student", "driver"]
const ANIMS: PackedStringArray = ["idle", "walk", "wave", "phone", "sit_bike", "sit_auto", "drive_bike", "drive_auto", "drive_car", "sit_car"]
const SEATED: PackedStringArray = ["sit_bike", "sit_auto", "drive_bike", "drive_auto", "drive_car", "sit_car"]
const DRIVER_LOOK := 5
const BLEND_SECONDS := 0.30
const WALK_SPEED := 1.20
## Beyond this many metres the light mesh takes over.
const LOD_DISTANCE := {"driver": 22.0, "passenger": 14.0, "pedestrian": 9.0}

var look_id: int = -1
var role: String = ""
var current_anim: String = ""
## People on two-wheelers put a helmet on by themselves. Turn off to control it with wear_helmet().
var auto_helmet: bool = true
var height_scale: float = 1.0
var outfit_index: int = 0

var _rig: Node3D
var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _full: MeshInstance3D
var _lod: MeshInstance3D
var _ik: PersonIk
var _helmet: MeshInstance3D
var _phone: MeshInstance3D
var _seat: Node3D
var _info: Dictionary = {}
var _rng := RandomNumberGenerator.new()

static var _materials: Dictionary = {}
static var _facts: Dictionary = {}


## Ground speed in metres per second at which the walk animation's feet stay planted, for every look and height.
static func walk_speed() -> float:
	return WALK_SPEED


static func facts(look: String) -> Dictionary:
	if _facts.is_empty():
		var j := load(DIR + "people.json") as JSON
		if j == null:
			push_error("Person: people.json is missing")
			return {}
		_facts = j.data
	return _facts.get(look, {})


## p_role is driver, passenger or pedestrian. force_look (0..5) overrides the seeded choice.
func setup(rng_seed: int, p_role: String, force_look: int = -1) -> void:
	if not LOD_DISTANCE.has(p_role): push_error("Person: unknown role " + p_role)
	role = p_role
	_rng.seed = hash(rng_seed)
	var pick := _rng.randi_range(0, DRIVER_LOOK - 1)
	look_id = DRIVER_LOOK if p_role == "driver" else pick
	if force_look >= 0: look_id = clampi(force_look, 0, LOOKS.size() - 1)
	_build()
	_dress()
	play("idle")
	_player.advance(_rng.randf() * _player.current_animation_length)


func play(anim: String) -> void:
	if not ANIMS.has(anim):
		push_error("Person: unknown animation " + anim)
		return
	if _player == null:
		push_error("Person: call setup() before play()")
		return
	if anim == current_anim and _player.is_playing(): return
	var first := current_anim.is_empty()
	current_anim = anim
	# taller people take longer steps, so the cadence drops to keep the same ground speed
	_player.play(anim, 0.0 if first else BLEND_SECONDS, 1.0 / height_scale if anim == "walk" else 1.0)
	_phone.visible = anim == "phone"
	if auto_helmet: wear_helmet(anim == "drive_bike" or anim == "sit_bike")
	_place_on_seat()


## Hands follow these nodes (grip centres). Pass null to give a hand back to the animation.
func set_hand_targets(l: Node3D, r: Node3D) -> void:
	if _ik == null:
		push_error("Person: call setup() before set_hand_targets()")
		return
	_ik.set_target(0, l)
	_ik.set_target(1, r)


## Seats the person: becomes a child of `seat` (so it rides along) with the hips resting on it.
## Works in any order with play(); the offset follows the current seated animation.
func sit_at(seat: Node3D) -> void:
	if seat == null:
		push_error("Person: sit_at() needs a seat")
		return
	_seat = seat
	if get_parent() == null: seat.add_child(self)
	elif get_parent() != seat: reparent(seat, false)
	_place_on_seat()


## Leaves the seat and stands at `where` (global) under `new_parent`.
func leave_seat(new_parent: Node, where: Transform3D) -> void:
	_seat = null
	set_hand_targets(null, null)
	if get_parent() != new_parent: reparent(new_parent, false)
	global_transform = where
	reset_physics_interpolation()


## Point between hips and seat for a seated animation, in this node's space.
func seat_point(anim: String) -> Vector3:
	var s: Dictionary = _info.get("seats", {})
	if not s.has(anim): return Vector3.ZERO
	var v: Array = s[anim]
	return Vector3(v[0], v[1], v[2]) * height_scale


func wear_helmet(on: bool) -> void:
	_helmet.visible = on
	for m: MeshInstance3D in [_full, _lod]: m.set_instance_shader_parameter("hide_hair", 1.0 if on else 0.0)


func height() -> float:
	return float(_info.get("height", 1.7)) * height_scale


func skeleton() -> Skeleton3D:
	return _skeleton


func animation_player() -> AnimationPlayer:
	return _player


func _place_on_seat() -> void:
	if not is_instance_valid(_seat) or get_parent() != _seat: return
	transform = Transform3D(Basis.IDENTITY, -seat_point(current_anim))


func _build() -> void:
	if _rig != null:
		remove_child(_rig)
		_rig.queue_free()
	current_anim = ""
	var look := LOOKS[look_id]
	_info = facts(look)
	var scene := load(DIR + look + ".glb") as PackedScene
	if scene == null or _info.is_empty():
		push_error("Person: assets missing for look " + look)
		return
	_rig = scene.instantiate() as Node3D
	add_child(_rig)
	_skeleton = _rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_player = _rig.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	for a in _player.get_animation_list(): _player.get_animation(a).loop_mode = Animation.LOOP_LINEAR
	_full = _rig.find_child("Full", true, false) as MeshInstance3D
	_lod = _rig.find_child("Lod", true, false) as MeshInstance3D
	_full.material_override = _material(look)
	_lod.material_override = _material(look + "_lod")
	var far: float = LOD_DISTANCE.get(role, 9.0)
	_full.visibility_range_end = far
	_full.visibility_range_end_margin = 0.5
	_lod.visibility_range_begin = far
	_lod.visibility_range_begin_margin = 0.5
	_ik = PersonIk.new()
	_ik.name = "ArmIk"
	_skeleton.add_child(_ik)
	_ik.build(_skeleton, _vec(_info.hand_dir), _vec(_info.palm), float(_info.hand_scale))
	_attach_props()
	if role == "pedestrian":
		var gate := VisibleOnScreenEnabler3D.new()
		gate.aabb = AABB(Vector3(-0.8, 0, -0.8), Vector3(1.6, 2.1, 1.6))
		_rig.add_child(gate)
		gate.enable_node_path = gate.get_path_to(_player)


func _attach_props() -> void:
	var head := BoneAttachment3D.new()
	head.bone_name = "Head"
	_skeleton.add_child(head)
	var h := (load(DIR + "helmet.glb") as PackedScene).instantiate()
	_helmet = (h if h is MeshInstance3D else h.find_children("*", "MeshInstance3D", true, false)[0]) as MeshInstance3D
	if _helmet.get_parent() != null: _helmet.get_parent().remove_child(_helmet)
	if h != _helmet: h.queue_free()
	_helmet.owner = null
	head.add_child(_helmet)
	_helmet.scale = Vector3.ONE * float(_info.head_scale)
	_helmet.material_override = _material("helmet")
	_helmet.visible = false
	var hand := BoneAttachment3D.new()
	hand.bone_name = "HandR"
	_skeleton.add_child(hand)
	_phone = MeshInstance3D.new()
	_phone.mesh = _phone_mesh()
	var along := _vec(_info.hand_dir)
	var palm := _vec(_info.palm)
	var s := float(_info.hand_scale)
	_phone.transform = Transform3D(Basis(palm.cross(along).normalized(), along, palm), (along * 0.092 + palm * 0.030) * s)
	_phone.visible = false
	hand.add_child(_phone)


static func _phone_mesh() -> Mesh:
	if not _materials.has("phone_mesh"):
		var b := BoxMesh.new()
		b.size = Vector3(0.072, 0.150, 0.009)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("16181d")
		m.roughness = 0.25
		b.material = m
		_materials["phone_mesh"] = b
	return _materials["phone_mesh"]


static func _material(id: String) -> ShaderMaterial:
	if not _materials.has(id):
		var m := ShaderMaterial.new()
		m.shader = load("res://characters/person.gdshader") as Shader
		for t: String in ["color", "data"]:
			var tex := load("%s%s_%s.png" % [DIR, id, t]) as Texture2D
			if tex == null: push_error("Person: texture missing: %s_%s" % [id, t])
			m.set_shader_parameter(t + "_tex", tex)
		_materials[id] = m
	return _materials[id]


func _dress() -> void:
	var look := LOOKS[look_id]
	var outfits: Array = PersonPalette.OUTFITS[look]
	outfit_index = _rng.randi_range(0, outfits.size() - 1)
	var o: Dictionary = outfits[outfit_index]
	var skin := PersonPalette.SKIN[_rng.randi_range(0, PersonPalette.SKIN.size() - 1)]
	var hair := PersonPalette.HAIR[_rng.randi_range(0, PersonPalette.HAIR.size() - 1)]
	var grey := {"shirt": 0.15, "kurta": 0.4, "driver": 0.25, "sari": 0.2}
	if _rng.randf() < float(grey.get(look, 0.0)): hair = PersonPalette.GREY_HAIR[_rng.randi_range(0, PersonPalette.GREY_HAIR.size() - 1)]
	var shoe := PersonPalette.LEATHER[_rng.randi_range(0, PersonPalette.LEATHER.size() - 1)]
	if look == "student": shoe = Color("e6e2d8") if _rng.randf() < 0.6 else Color("4a4e58")
	var male: bool = _info.get("sex", "m") == "m"
	height_scale = _rng.randf_range(0.965, 1.045) if male else _rng.randf_range(0.972, 1.040)
	_rig.scale = Vector3.ONE * height_scale
	# small shifts so two people in the same outfit still differ
	var shift := _rng.randf_range(-0.05, 0.05)
	var colors := {
		"skin_color": skin, "hair_color": hair, "shoe_color": shoe,
		"top_color": _tone(o.top, shift), "bottom_color": _tone(o.bottom, -shift),
		"accent_color": Color(o.get("accent", "c9a24a")), "extra_color": Color(o.get("extra", "355f8c"))}
	for m: MeshInstance3D in [_full, _lod]:
		for k: String in colors: m.set_instance_shader_parameter(k, colors[k])
	var h: Array = PersonPalette.HELMETS[_rng.randi_range(0, PersonPalette.HELMETS.size() - 1)]
	_helmet.set_instance_shader_parameter("top_color", Color(h[0]))
	_helmet.set_instance_shader_parameter("accent_color", Color(h[1]))


func _tone(hex: String, shift: float) -> Color:
	var c := Color(hex)
	return c.lightened(shift) if shift > 0.0 else c.darkened(-shift)


static func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])
