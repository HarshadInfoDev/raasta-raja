class_name HumanIk
extends SkeletonModifier3D
## Everything that is laid over the animation: hands on grips, eyes on somebody, feet on a kerb, breath.
## Works in skeleton space: the person faces +Z there, their left is +X. Costs nothing while `active` is false.

const FADE := 0.25                 ## seconds for a hand to take or leave a grip
const PALM_REACH := 0.082          ## wrist to the middle of the closed fist, along the hand
const PALM_DEPTH := 0.030          ## and from the palm to the middle of the bar
const LOOK_YAW := 1.15             ## about 66 degrees; beyond NECK_LIMIT the person stops looking
const NECK_LIMIT := 2.0
const LOOK_PITCH := 0.45
const LOOK_RATE := 4.5

class Limb:
	var a: int
	var b: int
	var c: int
	var target: Node3D
	var weight := 0.0
	var turn_from: Basis            ## grip direction when the hand closed on it
	var last: Transform3D
	var along: Vector3              ## of the hand, in the hand bone's space
	var palm: Vector3
	var off := 0.0                  ## feet: ground height under the foot, against the root
	var goal := 0.0

var arms: Array[Limb] = []
var legs: Array[Limb] = []
var gaze: Node3D                ## who to look at, or null
var gaze_offset := Vector3(0, 0, 0)
var breath := 0.0                  ## 0 off, 1 calm
var error := [0.0, 0.0]            ## metres each hand could not reach
var _neck := -1
var _head := -1
var _chest := -1
var _pelvis := -1
var _look := Vector2.ZERO
var _t := 0.0
var _rate := 1.0
var _fist: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _ankle: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _facing := Vector3.BACK
var _chest_rest := Basis.IDENTITY   ## from the bone's own axes to upright ones
var _head_rest := Basis.IDENTITY


func build(s: Skeleton3D, seed_value: int) -> void:
	_t = float(seed_value % 1000) * 0.37
	_rate = 1.35 + 0.35 * float(seed_value % 97) / 97.0      # radians per second: 13 to 16 breaths a minute
	_neck = s.find_bone("neck_01"); _head = s.find_bone("head"); _chest = s.find_bone("spine_03"); _pelvis = s.find_bone("pelvis")
	_chest_rest = s.get_bone_global_rest(_chest).basis.transposed()
	_head_rest = s.get_bone_global_rest(_head).basis.transposed()
	arms.clear(); legs.clear()
	for side: String in ["_l", "_r"]:
		var l := Limb.new()
		l.a = s.find_bone("upperarm" + side); l.b = s.find_bone("lowerarm" + side); l.c = s.find_bone("hand" + side)
		var h := s.get_bone_global_rest(l.c)
		var along := (s.get_bone_global_rest(s.find_bone("middle_01" + side)).origin - h.origin).normalized()
		var across := s.get_bone_global_rest(s.find_bone("index_01" + side)).origin - s.get_bone_global_rest(s.find_bone("pinky_01" + side)).origin
		across = (across - along * across.dot(along)).normalized()
		var palm := along.cross(across) * (1.0 if side == "_l" else -1.0)
		l.along = h.basis.transposed() * along; l.palm = h.basis.transposed() * palm
		arms.append(l)
		var f := Limb.new()
		f.a = s.find_bone("thigh" + side); f.b = s.find_bone("calf" + side); f.c = s.find_bone("foot" + side)
		legs.append(f)
		if mini(mini(l.a, l.b), mini(l.c, mini(f.a, mini(f.b, f.c)))) < 0: push_error("HumanIk: bones missing for side " + side)


func set_hand(side: int, target: Node3D) -> void:
	var l := arms[side]
	l.target = target
	if target != null:
		l.last = _local(target)
		l.turn_from = l.last.basis.orthonormalized()


## Ground height under each foot against the person's own floor, in metres.
func set_ground(left: float, right: float) -> void:
	legs[0].goal = left; legs[1].goal = right


func wanted() -> bool:
	return arms[0].target != null or arms[1].target != null or arms[0].weight > 0.0 or arms[1].weight > 0.0 or gaze != null \
		or _look.length_squared() > 1e-5 or breath > 0.0 or legs[0].goal != 0.0 or legs[1].goal != 0.0 or legs[0].off != 0.0 or legs[1].off != 0.0


## After the last update, in the world: middle of a fist (0 left, 1 right), an ankle, and where the face points.
func fist(side: int) -> Vector3:
	return get_skeleton().global_transform * _fist[side]


func ankle(side: int) -> Vector3:
	return get_skeleton().global_transform * _ankle[side]


func facing() -> Vector3:
	return (get_skeleton().global_transform.basis * _facing).normalized()


func _local(n: Node3D) -> Transform3D:
	return get_skeleton().get_global_transform_interpolated().affine_inverse() * n.get_global_transform_interpolated()


func _process_modification_with_delta(dt: float) -> void:
	var s := get_skeleton()
	if s == null: return
	if legs[0].goal != 0.0 or legs[1].goal != 0.0 or legs[0].off != 0.0 or legs[1].off != 0.0: _stand(s, dt)
	if breath > 0.0:
		_t += dt * _rate
		var k := sin(_t) * 0.6 + sin(_t * 2.0 - 0.7) * 0.12
		_turn(s, _chest, Vector3.RIGHT, -0.016 * k * breath)
	if gaze != null or _look.length_squared() > 1e-5: _face(s, dt)
	if arms[0].weight > 0.0 and arms[1].weight > 0.0: _follow_bars(s)
	for i in 2:
		var l := arms[i]
		var on := l.target != null and is_instance_valid(l.target) and l.target.is_inside_tree()
		l.weight = move_toward(l.weight, 1.0 if on else 0.0, dt / FADE)
		if on: l.last = _local(l.target)
		if l.weight > 0.0:
			error[i] = _reach(s, l, smoothstep(0.0, 1.0, l.weight))
			var h := s.get_bone_global_pose(l.c)
			_fist[i] = h.origin + h.basis.orthonormalized() * (l.along * PALM_REACH + l.palm * PALM_DEPTH) * s.motion_scale


## Turns a bone about an axis given in skeleton space.
func _turn(s: Skeleton3D, bone: int, axis: Vector3, angle: float) -> void:
	var p := s.get_bone_global_pose(bone)
	s.set_bone_global_pose(bone, Transform3D(Basis(axis, angle) * p.basis, p.origin))


## The shoulders go some of the way with the handlebar.
func _follow_bars(s: Skeleton3D) -> void:
	var v := arms[0].last.origin - arms[1].last.origin
	var a := atan2(-v.z, v.x) * 0.5 * minf(arms[0].weight, arms[1].weight)
	if absf(a) > 0.01: _turn(s, _chest, Vector3.UP, clampf(a, -0.35, 0.35))


func _face(s: Skeleton3D, dt: float) -> void:
	var up := s.get_bone_global_pose(_chest).basis * _chest_rest
	var head := s.get_bone_global_pose(_head)
	var goal := Vector2.ZERO
	if gaze != null and is_instance_valid(gaze) and gaze.is_inside_tree():
		var d := up.transposed() * (_local(gaze) * gaze_offset - head.origin)
		var yaw := atan2(d.x, d.z)
		if absf(yaw) < NECK_LIMIT:
			## what is missing between where the animation makes the face point and where it should point
			var f := up.transposed() * (head.basis * (_head_rest * Vector3.BACK))
			goal.x = clampf(yaw, -LOOK_YAW, LOOK_YAW) - atan2(f.x, f.z)
			goal.y = clampf(-atan2(d.y, Vector2(d.x, d.z).length()), -LOOK_PITCH, LOOK_PITCH) + atan2(f.y, Vector2(f.x, f.z).length())
	_look = _look.lerp(goal, 1.0 - exp(-LOOK_RATE * dt))
	if goal == Vector2.ZERO and _look.length_squared() < 1e-5: _look = Vector2.ZERO
	var share := 0.4
	for bone: int in [_neck, _head]:
		var p := s.get_bone_global_pose(bone)
		s.set_bone_global_pose(bone, Transform3D(Basis(up.y, _look.x * share) * Basis(up.x, _look.y * share) * p.basis, p.origin))
		share = 1.0 - share
	_facing = s.get_bone_global_pose(_head).basis * (_head_rest * Vector3.BACK)


func _reach(s: Skeleton3D, l: Limb, w: float) -> float:
	var hand := s.get_bone_global_pose(l.c)
	var hb := hand.basis.orthonormalized()
	var turned := (l.last.basis.orthonormalized() * l.turn_from.transposed()) * hb
	var k := s.motion_scale
	var wrist := l.last.origin - turned * (l.along * PALM_REACH + l.palm * PALM_DEPTH) * k
	var up := s.get_bone_global_pose(l.a)
	var lo := s.get_bone_global_pose(l.b)
	var far := up.origin.distance_to(lo.origin) + lo.origin.distance_to(hand.origin)
	var short := up.origin.distance_to(wrist) - far * 0.985
	if short > 0.0:       # the shoulder comes along, as it does in life
		var clav := s.get_bone_parent(l.a)
		var c := s.get_bone_global_pose(clav)
		var from := up.origin - c.origin
		var to := from + (wrist - up.origin).normalized() * minf(short, 0.08) * 1.25 * w
		s.set_bone_global_pose(clav, Transform3D(Basis(Quaternion(from.normalized(), to.normalized())) * c.basis, c.origin))
	return _bend(s, l, hand.origin.lerp(wrist, w), Basis(hb.get_rotation_quaternion().slerp(turned.get_rotation_quaternion(), w)))


func _bend(s: Skeleton3D, l: Limb, goal: Vector3, end: Basis) -> float:
	var up := s.get_bone_global_pose(l.a)
	var lo := s.get_bone_global_pose(l.b)
	var e := s.get_bone_global_pose(l.c)
	var l1 := up.origin.distance_to(lo.origin)
	var l2 := lo.origin.distance_to(e.origin)
	var to := goal - up.origin
	var d := clampf(to.length(), absf(l1 - l2) + 0.002, (l1 + l2) * 0.9995)
	var dir := to.normalized()
	var side := lo.origin - up.origin
	side = side - dir * side.dot(dir)
	if side.length_squared() < 1e-8: side = up.basis.z - dir * up.basis.z.dot(dir)
	side = side.normalized()
	var c := (l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d)
	var mid := up.origin + (dir * c + side * sqrt(maxf(0.0, 1.0 - c * c))) * l1
	var tip := up.origin + dir * d
	s.set_bone_global_pose(l.a, Transform3D(Basis(Quaternion((lo.origin - up.origin).normalized(), (mid - up.origin).normalized())) * up.basis, up.origin))
	s.set_bone_global_pose(l.b, Transform3D(Basis(Quaternion((e.origin - lo.origin).normalized(), (tip - mid).normalized())) * lo.basis, mid))
	s.set_bone_global_pose(l.c, Transform3D(end, tip))
	return absf(to.length() - d)


## One foot on the pavement, one on the road: hips go down to the lower foot, each leg bends to its own ground.
func _stand(s: Skeleton3D, dt: float) -> void:
	for l in legs: l.off = move_toward(l.off, l.goal, dt * 0.9)
	var low := minf(legs[0].off, legs[1].off)
	var feet: Array[Transform3D] = [s.get_bone_global_pose(legs[0].c), s.get_bone_global_pose(legs[1].c)]
	var p := s.get_bone_global_pose(_pelvis)
	s.set_bone_global_pose(_pelvis, Transform3D(p.basis, p.origin + Vector3.UP * low))
	for i in 2:
		_bend(s, legs[i], feet[i].origin + Vector3.UP * legs[i].off, feet[i].basis)
		_ankle[i] = s.get_bone_global_pose(legs[i].c).origin
