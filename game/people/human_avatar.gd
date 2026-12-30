class_name HumanAvatar
extends Node3D
## One near person: body, clothes, animation, eyes, hands and feet. Same calls as Person, so it can take its place.
## Origin on the ground between the feet, faces -Z. Give it a seed and a role, then play(), sit_at() or board().

signal boarded                      ## the person has finished getting on, after board()
signal alighted                     ## and off, after alight(); the person now stands on the ground
signal clip_finished(clip: String)

const WALK_SPEED := 1.20
const BLEND := 0.30
## Names other areas may play. Everything in HumanClips works too.
const ANIMS: PackedStringArray = ["idle", "walk", "run", "wave", "phone", "call", "talk", "look_around", "startle", "step_aside_l", "step_aside_r",
	"turn_l", "turn_r", "sit_down", "sit", "sit_talk", "stand_up", "pay", "pay_auto", "pay_car", "sit_bike", "sit_auto", "sit_car", "drive_bike", "drive_auto", "drive_car",
	"stumble", "fall_side_l", "fall_side_r", "fall_back", "lie", "sit_up", "sit_hurt", "get_up", "limp", "kneel_help", "shock", "point", "film_phone", "wave_over", "argue",
	"stop_hand", "wave_on", "notebook", "salute", "carry", "carry_idle", "lie_stretcher"]
const HELMET_CLIPS: PackedStringArray = ["drive_bike", "sit_bike", "sit_bike_side", "get_on_bike", "get_on_bike_side"]
## After one of these the person goes back to standing.
const ONCE: PackedStringArray = ["wave", "look_around", "startle", "step_aside_l", "step_aside_r", "pay", "stand_up",
	"stumble", "get_up", "shock", "point", "stop_hand", "salute"]
const NEXT := {"sit_down": "sit", "pay_auto": "sit_auto", "pay_car": "sit_car",
	"fall_side_l": "lie", "fall_side_r": "lie", "fall_back": "lie", "sit_up": "sit_hurt"}
const SMILES: PackedStringArray = ["wave", "talk", "sit_talk"]
const HOLDS_PHONE: PackedStringArray = ["phone", "call", "pay", "pay_auto", "pay_car", "film_phone"]
## Distance in metres up to which: every frame, 30, 15 and 8 updates a second.
const RATE_AT: PackedFloat32Array = [9.0, 22.0, 45.0]
const RATE_STEP: PackedFloat32Array = [0.0, 1.0 / 30.0, 1.0 / 15.0, 1.0 / 8.0]
const DETAIL_M := 16.0              ## breath, gaze, blinking and uneven ground up to here
const GROUND_MASK := 1
const WIDE_HIPS_M := 0.02           ## women are as deep as the men the clips were made on, though their hips lie lower
## Lip sync: `mouth` strings carry 20 digits a second, 9 is wide open.
const LIP_HZ := 20.0
const LIP_OPEN := 0.4
const LIP_SPEED := 22.0             ## how quickly the jaw follows

var look_id: int = -1               ## index into HumanBody.ids()
var role: String = ""
var current_anim: String = ""       ## the name that was asked for
var clip: String = ""               ## the clip that plays, for example walk_f for "walk"
var auto_helmet := true
var height_scale := 1.0
var body_id := ""

var _rig: Node3D
var _skeleton: Skeleton3D
var _player: AnimationPlayer
var _ik: HumanIk
var _info: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _seat: Node3D
var _shade: MeshInstance3D          ## dark ground under the feet
var _helmet: Node3D
var _phone: Node3D
var _faces: Array[MeshInstance3D] = []
var _blink_i := -1
var _mouth_i := -1
var _smile_i := -1
var _style := {}                    ## this person's own idle, walk and pace
var _held := 0.0                    ## time not yet given to the animation
var _step := 0.0
var _look_in := 0.0                 ## seconds to the next distance check
var _near := true
var _seen := true
var _blink := 2.0
var _shut := 0.0
var _idle_left := 8.0
var _ground_at := Vector3.INF
var _boarding := ""                 ## "on" or "off" while climbing
var _from: Transform3D
var _clip_t := 0.0
var _rate := 1.0
var _lips: PackedByteArray = []     ## what is being said, empty when silent
var _lips_t := -1.0                 ## seconds into it, -1 = the mouth belongs to the clip
var _lips_rate := 1.0
var _lips_v := 0.0
var _lips_talk := false             ## stands and talks with the hands for as long as it lasts
var _lips_smile := false
var _head_bone := -1


## Ground speed in m/s at which "walk" keeps the feet planted, for every person.
static func walk_speed() -> float:
	return WALK_SPEED


## p_role is driver, passenger or pedestrian. force_look overrides the seeded choice.
func setup(rng_seed: int, p_role: String, force_look: int = -1) -> void:
	role = p_role
	_rng.seed = hash(rng_seed)
	look_id = HumanBody.pick(_rng, p_role) if force_look < 0 else clampi(force_look, 0, HumanBody.ids().size() - 1)
	_build(rng_seed)
	_shade = MeshInstance3D.new(); _shade.mesh = ShadeCard.person_mesh(); _shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; add_child(_shade)
	play("idle")
	_player.seek(_rng.randf() * _player.current_animation_length, true)
	_clip_t = _player.current_animation_position


func play(anim: String) -> void:
	if _player == null:
		push_error("HumanAvatar: call setup() before play()")
		return
	var id := _choose(anim)
	if not HumanClips.has(id):
		push_error("HumanAvatar: unknown animation " + anim)
		return
	if anim == current_anim and _player.is_playing(): return
	_start(anim, id, 0.15 if NEXT.get(id, "") == "lie" else BLEND)


## Somebody is knocked over and then lies there, awake: "l", "r" (the person's own sides) or "back". See fall_side().
func fall(side: String = "back") -> void:
	play("fall_back" if side == "back" else "fall_side_" + side)


## Which way to fall when pushed towards a direction in the world.
func fall_side(push: Vector3) -> String:
	var v := global_transform.basis.inverse() * push
	return "back" if v.z > absf(v.x) else ("l" if v.x < 0.0 else "r")


## From lying, over sitting, or from sitting back to standing: 5.9 or 3.6 seconds, then clip_finished("get_up").
func get_up() -> void:
	play("get_up")


## Lies or sits on the ground, or is on the way down or up.
func is_down() -> bool:
	return ["lie", "sit"].has(HumanClips.facts(clip).get("floor", ""))


func _start(anim: String, id: String, fade: float = BLEND) -> void:
	var first := clip.is_empty()
	current_anim = anim
	clip = id
	var f := HumanClips.facts(id)
	_rate = _style.pace if f.loop else 1.0
	## taller people take longer steps, so the cadence changes to keep the same speed over the ground
	if f.has("speed"): _rate = WALK_SPEED / (float(f.speed) * size()) if anim == "walk" else 1.0 / sqrt(size())
	_player.speed_scale = _rate
	_player.play(id, 0.0 if first else fade)
	var at := _rng.randf() * float(f.seconds) if f.loop and not f.has("speed") and not f.has("seat") and not f.has("floor") else 0.0
	_player.seek(at, first)
	_clip_t = _player.current_animation_position
	_idle_left = _rng.randf_range(7.0, 16.0)
	_ground_at = Vector3.INF
	if f.has("floor"): _ik.set_ground(0.0, 0.0)
	if _phone != null: _phone.visible = HOLDS_PHONE.has(id)
	for m in _faces:
		if _smile_i >= 0: m.set_blend_shape_value(_smile_i, 0.7 if SMILES.has(id) else 0.0)
		if _mouth_i >= 0 and _lips_t < 0.0: m.set_blend_shape_value(_mouth_i, 0.0)
	if auto_helmet: wear_helmet(HELMET_CLIPS.has(id))
	if _boarding.is_empty(): _place_on_seat()


## Walking or running at another speed than walk_speed(): keeps the feet planted. Call after play().
func set_ground_speed(mps: float) -> void:
	var f := HumanClips.facts(clip)
	if not f.has("speed"): return
	_rate = mps / (float(f.speed) * size())
	_player.speed_scale = _rate


## Speed over the ground that the walking or running clip is showing now.
func shown_speed() -> float:
	return float(HumanClips.facts(clip).get("speed", 0.0)) * size() * _rate


## This body against the one the clips were made on: hip height times the person's own height factor.
func size() -> float:
	return _skeleton.motion_scale * height_scale if _skeleton != null else 1.0


## The person's own version of a general movement.
func _choose(anim: String) -> String:
	match anim:
		"idle": return _style.idle
		"walk": return _style.walk
		"sit_bike": return "sit_bike_side" if _info.get("side_saddle", false) else "sit_bike"
		"get_up": return "sit_up" if clip == "lie" or NEXT.get(clip, "") == "lie" else "get_up"
	return anim


## Moves the lips to a recorded line: digits 0 to 9, 20 a second. Stops and shuts the mouth by itself.
## Somebody who just stands there also talks with the hands. Seated, walking or climbing people only move the mouth.
func speak(mouth: String, mood: String = "", rate: float = 1.0) -> void:
	if _player == null:
		push_error("HumanAvatar: call setup() before speak()")
		return
	_lips = mouth.to_ascii_buffer()
	_lips_t = 0.0
	_lips_rate = rate
	_lips_smile = mood == "happy" or mood == "laugh"
	if _seat == null and _boarding.is_empty() and current_anim == "idle":
		play("talk")
		_lips_talk = true
	elif _lips_smile: _smile(0.7)


## Falls silent now; the jaw still closes softly.
func hush() -> void:
	if _lips_t < 0.0: return
	_lips = PackedByteArray()
	_end_gesture()


func is_speaking() -> bool:
	return not _lips.is_empty()


## Between the ears, in the world. Voices come from here.
func head_point() -> Vector3:
	if _skeleton == null or not is_inside_tree(): return global_position if is_inside_tree() else position
	if _head_bone < 0: _head_bone = _skeleton.find_bone("head")
	return _skeleton.global_transform * _skeleton.get_bone_global_pose(_head_bone).origin


func _end_gesture() -> void:
	if _lips_talk and current_anim == "talk" and _seat == null and _boarding.is_empty(): play("idle")
	_lips_talk = false
	if _lips_smile: _smile(0.7 if SMILES.has(clip) else 0.0)
	_lips_smile = false


func _smile(v: float) -> void:
	if _smile_i < 0: return
	for m in _faces: m.set_blend_shape_value(_smile_i, v)


func _move_lips(dt: float) -> void:
	var i := int(_lips_t * LIP_HZ)
	var goal := 0.0
	if i < _lips.size(): goal = clampf((_lips[i] - 48) / 9.0, 0.0, 1.0) * LIP_OPEN
	elif not _lips.is_empty():
		_lips = PackedByteArray()
		_end_gesture()
	_lips_v = lerpf(_lips_v, goal, 1.0 - exp(-LIP_SPEED * dt))
	if _lips.is_empty() and _lips_v < 0.01:
		_lips_v = 0.0
		_lips_t = -1.0
	if _mouth_i >= 0:
		for m in _faces: m.set_blend_shape_value(_mouth_i, _lips_v)


## Hands follow these nodes (grip centres). Pass null to give a hand back to the animation.
func set_hand_targets(l: Node3D, r: Node3D) -> void:
	if _ik == null:
		push_error("HumanAvatar: call setup() before set_hand_targets()")
		return
	_ik.set_hand(0, l)
	_ik.set_hand(1, r)
	_wake()


## Turns head and neck towards somebody or something, as far as a neck goes. offset is in the target's own space.
func look_towards(target: Node3D, offset := Vector3.ZERO) -> void:
	_ik.gaze = target
	_ik.gaze_offset = offset
	_wake()


## Seats the person at once on a vehicle's seat marker and rides along with it. Works in any order with play().
func sit_at(seat: Node3D) -> void:
	if seat == null:
		push_error("HumanAvatar: sit_at() needs a seat")
		return
	_seat = seat
	if get_parent() == null: seat.add_child(self)
	elif get_parent() != seat: reparent(seat, false)
	_place_on_seat()


func leave_seat(new_parent: Node, where: Transform3D) -> void:
	_seat = null
	set_hand_targets(null, null)
	if get_parent() != new_parent: reparent(new_parent, false)
	global_transform = where
	reset_physics_interpolation()


## Vehicles that are sat in, driven and climbed into like another one share its clips.
const SAME_POSE := {"erick": "auto"}
static func pose_kind(kind: String) -> String: return SAME_POSE.get(kind, kind)


## Where to stand and look before board(): a transform next to the seat. kind is auto, bike, car or erick.
func board_from(seat: Node3D, kind: String) -> Transform3D:
	var id := _climb("get_on_", kind)
	var f := HumanClips.facts(id)
	var at := HumanClips.vec(f.get("start")) - HumanClips.vec(f.get("seat"))
	var yaw := deg_to_rad(float(f.get("start_yaw", 0.0)))
	## clip space faces +Z with the left at +X; the vehicle and this node face -Z
	var b := seat.global_transform.orthonormalized()
	return Transform3D(b.basis * Basis(Vector3.UP, yaw), b * Vector3(-at.x, at.y, -at.z))


## Gets on by itself in about two seconds: from wherever the person stands, best from board_from(). Then `boarded`.
func board(seat: Node3D, kind: String) -> void:
	_from = global_transform.orthonormalized()
	var id := _climb("get_on_", kind)
	_boarding = "on"
	_seat = seat
	_start("sit_" + pose_kind(kind), id, 0.18)
	if get_parent() != seat: reparent(seat, true)
	_from = seat.global_transform.orthonormalized().affine_inverse() * _from
	_climb_step(0.0)
	reset_physics_interpolation()
	_wake()


## Gets off on the left side and ends standing under new_parent. Then `alighted`.
func alight(new_parent: Node, kind: String) -> void:
	if _seat == null:
		push_error("HumanAvatar: alight() without a seat")
		return
	set_hand_targets(null, null)
	_boarding = "off"
	_start("idle", _climb("get_off_", kind), 0.18)
	set_meta("alight_to", new_parent)
	_wake()


func is_climbing() -> bool:
	return not _boarding.is_empty()


func _climb(prefix: String, kind: String) -> String:
	var id := prefix + pose_kind(kind)
	return id + "_side" if kind == "bike" and _info.get("side_saddle", false) else id


## Where the person's origin is during a climb: from the road beside the vehicle to the seat, in the seat's space.
func _on_path(f: Dictionary, t: float) -> Transform3D:
	var u := t / float(f.seconds)
	if f.get("off", false): u = 1.0 - u
	var e := 1.0 - smoothstep(float(f.path[0]), float(f.path[1]), u)
	var at := HumanClips.vec(f.start)
	## the road is where it is, however tall the person: only the way sideways scales
	at = Vector3(at.x * size(), at.y + float(f.seat[1]) * (size() - 1.0), at.z * size()) * e
	return Transform3D(Basis.IDENTITY, -_seat_point(clip)) * Transform3D(Basis(Vector3.UP, deg_to_rad(float(f.start_yaw)) * e), Vector3(-at.x, at.y, -at.z))


func _climb_step(_dt: float) -> void:
	var f := HumanClips.facts(clip)
	transform = _on_path(f, _clip_t)
	if _boarding != "on": return
	## ease out the difference between where the person stood and where the clip begins
	var begin := _on_path(f, 0.0)
	var w := 1.0 - smoothstep(0.0, 0.5, _clip_t / float(f.seconds))
	if w <= 0.0: return
	var yaw := wrapf(_from.basis.get_euler().y - begin.basis.get_euler().y, -PI, PI) * w
	transform = Transform3D(Basis(Vector3.UP, yaw) * transform.basis, transform.origin + (_from.origin - begin.origin) * w)


func _finish_climb() -> void:
	_clip_t = float(HumanClips.facts(clip).seconds)
	_climb_step(0.0)
	if _boarding == "on":
		_boarding = ""
		_start(current_anim, _choose(current_anim), 0.15)
		boarded.emit()
		return
	_boarding = ""
	var where := global_transform.orthonormalized()
	where.basis = Basis(Vector3.UP, atan2(where.basis.z.x, where.basis.z.z))
	leave_seat(get_meta("alight_to") as Node, where)
	remove_meta("alight_to")
	_start("idle", _choose("idle"), 0.25)
	alighted.emit()


## Point between hips and seat for a seated animation, in this node's space.
func seat_point(anim: String) -> Vector3:
	return _seat_point(_choose(anim))


func _seat_point(id: String) -> Vector3:
	var v := HumanClips.vec(HumanClips.facts(id).get("seat"))
	return Vector3(-v.x, v.y, -v.z) * size()


func _place_on_seat() -> void:
	if not is_instance_valid(_seat) or get_parent() != _seat: return
	var turn := Basis(Vector3.UP, deg_to_rad(float(HumanClips.facts(clip).get("seat_yaw", 0.0))))      # head end of a stretcher
	transform = Transform3D(turn, turn * -_seat_point(clip))


func wear_helmet(on: bool) -> void:
	if _helmet != null: _helmet.visible = on


func height() -> float:
	return float(_info.get("height", 1.7)) * height_scale


func info() -> Dictionary:
	return _info


func skeleton() -> Skeleton3D:
	return _skeleton


func animation_player() -> AnimationPlayer:
	return _player


func ik() -> HumanIk:
	return _ik


func _build(rng_seed: int) -> void:
	if _rig != null:
		remove_child(_rig)
		_rig.queue_free()
	current_anim = ""; clip = ""; _head_bone = -1
	body_id = HumanBody.ids()[look_id]
	_info = HumanBody.facts(body_id)
	_rig = HumanBody.make(body_id, _rng, role)
	if _rig == null: return
	add_child(_rig)
	height_scale = _rng.randf_range(0.97, 1.035)
	_rig.basis = Basis(Vector3.UP, PI).scaled(Vector3.ONE * height_scale)      # bodies face +Z in their files
	_skeleton = _rig.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_skeleton.modifier_callback_mode_process = Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL
	var own_hips := _skeleton.get_bone_global_rest(_skeleton.find_bone("pelvis")).origin.y
	_skeleton.motion_scale = own_hips / HumanClips.hips()
	for old in _rig.find_children("*", "AnimationPlayer", true, false): old.queue_free()
	_player = AnimationPlayer.new()
	_player.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	_skeleton.add_child(_player)
	_player.root_node = _player.get_path_to(_skeleton)
	_player.add_animation_library("", HumanClips.library())
	_player.animation_finished.connect(_on_finished)
	_ik = HumanIk.new()
	_ik.name = "Ik"
	_skeleton.add_child(_ik)
	_ik.build(_skeleton, rng_seed)
	_faces.clear()
	for m: MeshInstance3D in _rig.find_children("*", "MeshInstance3D", true, false):
		if m.mesh == null: continue
		var b := m.find_blend_shape_by_name("blink")
		if b >= 0:
			_faces.append(m); _blink_i = b; _mouth_i = m.find_blend_shape_by_name("mouth_open"); _smile_i = m.find_blend_shape_by_name("smile")
	_helmet = HumanBody.add_helmet(_skeleton, _info, _rng)
	_phone = HumanBody.add_phone(_skeleton)
	var old_age: bool = _info.get("old", false)
	var female: bool = _info.get("sex", "m") == "f"
	var idles: Array = ["idle", "idle_2", "idle_4"] if not female else ["idle", "idle_3", "idle_4"]
	_style = {"idle": "idle" if old_age or role == "driver" else idles[_rng.randi() % 3], "walk": "walk_old" if old_age else ("walk_f" if female else ("walk_fast" if _rng.randf() < 0.18 and role == "pedestrian" else "walk")),
		"pace": _rng.randf_range(0.88, 1.12), "idles": idles}
	_blink = _rng.randf_range(0.3, 4.0)
	_look_in = _rng.randf() * 0.25
	var gate := VisibleOnScreenNotifier3D.new()
	gate.aabb = AABB(Vector3(-0.9, -0.5, -0.9), Vector3(1.8, 2.6, 1.8))
	add_child(gate)
	gate.screen_entered.connect(func() -> void: _seen = true; _wake())
	gate.screen_exited.connect(func() -> void: _seen = false)


func _wake() -> void:
	_look_in = 0.0
	_step = 0.0


func _on_finished(id: StringName) -> void:
	clip_finished.emit(str(id))
	if not _boarding.is_empty(): return
	if clip == "sit_up" and current_anim == "get_up": _start("get_up", "get_up", 0.1)
	elif NEXT.has(clip): play(NEXT[clip])
	elif ONCE.has(clip): play("idle")


func _process(dt: float) -> void:
	if _player == null: return
	_shade.visible = _seat == null and global_basis.y.y > 0.9
	_held += dt
	if _lips_t >= 0.0: _lips_t += dt * _lips_rate       # the sound does not wait for a person who is out of sight
	if _held < _step: return
	if not is_visible_in_tree(): _held = minf(_held, 0.5); return
	_look_in -= _held
	if _look_in <= 0.0: _judge()
	## Out of sight only the clock runs, so that boarding still ends and nobody jumps when they come back.
	## Somebody who falls or gets up out of sight does so all the same.
	if not _seen and _boarding.is_empty() and not HumanClips.facts(clip).has("shift") and clip != "sit_up":
		_step = 0.25
		if _held > 2.0: _held = fmod(_held, 2.0)
		return
	var t := _held
	_held = 0.0
	advance(t)


## How far is the camera? Sets the update rate and whether small detail is worth it.
func _judge() -> void:
	_look_in = 0.25
	var cam := get_viewport().get_camera_3d()
	var d := cam.global_position.distance_to(global_position) if cam != null else 0.0
	var i := 0
	while i < RATE_AT.size() and d > RATE_AT[i]: i += 1
	_step = RATE_STEP[i] if _boarding.is_empty() else 0.0
	_near = d < DETAIL_M
	_ik.breath = 1.0 if _near else 0.0
	if _near and _boarding.is_empty() and _seat == null and HumanClips.facts(clip).loop and not HumanClips.facts(clip).has("speed") and not HumanClips.facts(clip).has("floor"): _feel_ground()
	_ik.active = _ik.wanted()


## Moves the animation on by dt seconds. _process calls it; tests and tools may too.
func advance(dt: float) -> void:
	var f := HumanClips.facts(clip)
	var before := _clip_t
	_player.advance(dt)
	_clip_t += dt * _rate
	if f.has("shift"): _shift(f, before)
	if _info.get("sex", "m") == "f" and (_rig.position.y > 0.0 or f.has("floor")):
		_rig.position.y = move_toward(_rig.position.y, WIDE_HIPS_M if f.has("floor") and f.floor != "kneel" and f.get("shift_time", [0.0, 0.0])[0] <= _clip_t and clip != "get_up" else 0.0, dt * 0.06)
	if not _boarding.is_empty():
		if _clip_t >= float(f.seconds) - 0.001: _finish_climb()
		else: _climb_step(dt)
	elif f.loop and current_anim == "idle":
		_idle_left -= dt
		if _idle_left <= 0.0: _vary()
	if _ik.active: _skeleton.advance(dt)
	if _near and not _faces.is_empty(): _eyes(dt)


## Startle, side steps, falls and getting up really move the person: the node travels, and turns, as the clip says.
func _shift(f: Dictionary, before: float) -> void:
	var a: float = f.shift_time[0]
	var b: float = f.shift_time[1]
	var was := smoothstep(a, b, before)
	var k := smoothstep(a, b, _clip_t) - was
	if k <= 0.0: return
	var v := HumanClips.vec(f.shift) * k * size()
	var yaw := deg_to_rad(float(f.get("shift_yaw", 0.0)))
	global_position += global_transform.basis.orthonormalized() * Basis(Vector3.UP, -yaw * was) * Vector3(-v.x, 0.0, -v.z)
	if yaw != 0.0: rotate_object_local(Vector3.UP, yaw * k)


## Nobody stands the same way for ever.
func _vary() -> void:
	_idle_left = _rng.randf_range(7.0, 16.0)
	var r := _rng.randf()
	if r < 0.25 and _ik.gaze == null:
		_start("idle", "look_around", 0.4)
		current_anim = "look_around"
		return
	var next: String = _style.idles[_rng.randi() % (_style.idles as Array).size()]
	if next != clip: _start("idle", next, 0.6)


func _eyes(dt: float) -> void:
	_blink -= dt
	if _blink <= 0.0:
		_blink = _rng.randf_range(0.15, 0.3) if _rng.randf() < 0.12 else _rng.randf_range(1.8, 6.0)
		_shut = 0.20
	if _shut > 0.0:
		_shut = maxf(_shut - dt, 0.0)
		var v := clampf(sin((1.0 - _shut / 0.20) * PI) * 1.35, 0.0, 1.0) if _shut > 0.0 else 0.0
		for m in _faces: m.set_blend_shape_value(_blink_i, v)
	## lips follow a recorded line, or move by themselves in a talking clip: two uneven beats, never quite the same
	if _lips_t >= 0.0: _move_lips(dt)
	elif _mouth_i >= 0 and (clip == "talk" or clip == "call" or clip == "sit_talk"):
		var v := maxf(0.0, sin(_clip_t * 11.0) * sin(_clip_t * 3.1 + 0.5)) * 0.35
		for m in _faces: m.set_blend_shape_value(_mouth_i, v)


func _feel_ground() -> void:
	if not is_inside_tree() or global_position.distance_squared_to(_ground_at) < 0.0009: return
	_ground_at = global_position
	var space := get_world_3d().direct_space_state
	var h: Array[float] = [0.0, 0.0]
	for i in 2:
		var p := global_transform * Vector3(-0.11 if i == 0 else 0.11, 0.0, -0.06)
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.35, p + Vector3.DOWN * 0.35, GROUND_MASK)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var y := (hit.position as Vector3).y - global_position.y
			if absf(y) > 0.012: h[i] = y
	_ik.set_ground(h[0], h[1])
