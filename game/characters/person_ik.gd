class_name PersonIk
extends SkeletonModifier3D
## Two-bone IK for both arms. Keeps the animated elbow side and closes the hand round a grip.

const FADE_SECONDS := 0.25
const PALM_REACH := 0.082   ## wrist to the middle of the closed fist, along the hand
const SHOULDER_TRAVEL := 0.08
const PALM_DEPTH := 0.029   ## and from the palm to the bar's centre

class Arm:
	var bones: PackedInt32Array
	var target: Node3D
	var weight: float = 0.0
	var hand_dir: Vector3
	var palm: Vector3
	var rest_target: Basis      ## target orientation when it was assigned, in skeleton space
	var last: Transform3D       ## last target, so a released hand eases out
	var error: float = 0.0      ## metres the hand could not reach

var arms: Array[Arm] = []
var hand_scale: float = 1.0


func build(skeleton: Skeleton3D, hand_dir: Vector3, palm: Vector3, p_hand_scale: float) -> void:
	hand_scale = p_hand_scale
	arms.clear()
	for side: String in ["L", "R"]:
		var a := Arm.new()
		for b: String in ["UpperArm", "ForeArm", "Hand"]:
			var i := skeleton.find_bone(b + side)
			if i < 0: push_error("PersonIk: bone missing: " + b + side)
			a.bones.append(i)
		var flip := Vector3(-1, 1, 1) if side == "L" else Vector3.ONE
		a.hand_dir = hand_dir * flip
		a.palm = palm * flip
		arms.append(a)


func set_target(side: int, target: Node3D) -> void:
	var a := arms[side]
	a.target = target
	if target != null:
		a.last = _in_skeleton(target)
		a.rest_target = a.last.basis.orthonormalized()


func _in_skeleton(n: Node3D) -> Transform3D:
	return get_skeleton().get_global_transform_interpolated().affine_inverse() * n.get_global_transform_interpolated()


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null: return
	for a in arms:
		var on := is_instance_valid(a.target) and a.target.is_inside_tree()
		a.weight = move_toward(a.weight, 1.0 if on else 0.0, delta / FADE_SECONDS)
		if on: a.last = _in_skeleton(a.target)
		if a.weight <= 0.0: continue
		_solve(sk, a, smoothstep(0.0, 1.0, a.weight))


func _solve(sk: Skeleton3D, a: Arm, w: float) -> void:
	_lean_shoulder(sk, a, w)
	var up := sk.get_bone_global_pose(a.bones[0])
	var fore := sk.get_bone_global_pose(a.bones[1])
	var hand := sk.get_bone_global_pose(a.bones[2])
	var turn := a.last.basis.orthonormalized() * a.rest_target.transposed()
	var hand_basis := turn * hand.basis.orthonormalized()
	var wrist := a.last.origin - hand_basis * (a.hand_dir * PALM_REACH + a.palm * PALM_DEPTH) * hand_scale
	wrist = hand.origin.lerp(wrist, w)
	hand_basis = Basis(hand.basis.get_rotation_quaternion().slerp(hand_basis.get_rotation_quaternion(), w))
	var l1 := up.origin.distance_to(fore.origin)
	var l2 := fore.origin.distance_to(hand.origin)
	var to := wrist - up.origin
	var dist := clampf(to.length(), absf(l1 - l2) + 0.002, (l1 + l2) * 0.9995)
	a.error = absf(to.length() - dist)
	var dir := to.normalized()
	var side := fore.origin - up.origin
	side = side - dir * side.dot(dir)
	if side.length_squared() < 1e-8: side = Vector3.DOWN - dir * Vector3.DOWN.dot(dir)
	side = side.normalized()
	var c := (l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist)
	var elbow := up.origin + (dir * c + side * sqrt(maxf(0.0, 1.0 - c * c))) * l1
	wrist = up.origin + dir * dist
	var q1 := Quaternion((fore.origin - up.origin).normalized(), (elbow - up.origin).normalized())
	var q2 := Quaternion((hand.origin - fore.origin).normalized(), (wrist - elbow).normalized())
	sk.set_bone_global_pose(a.bones[0], Transform3D(Basis(q1) * up.basis, up.origin))
	sk.set_bone_global_pose(a.bones[1], Transform3D(Basis(q2) * fore.basis, elbow))
	sk.set_bone_global_pose(a.bones[2], Transform3D(hand_basis, wrist))


## When the arm alone is too short (full lock on the handlebar) the shoulder moves towards the grip, as people do.
func _lean_shoulder(sk: Skeleton3D, a: Arm, w: float) -> void:
	var clav := sk.get_bone_parent(a.bones[0])
	var pose := sk.get_bone_global_pose(clav)
	var shoulder := sk.get_bone_global_pose(a.bones[0]).origin
	var hand := sk.get_bone_global_pose(a.bones[2])
	var elbow := sk.get_bone_global_pose(a.bones[1]).origin
	var turn := a.last.basis.orthonormalized() * a.rest_target.transposed()
	var wrist := a.last.origin - turn * hand.basis.orthonormalized() * (a.hand_dir * PALM_REACH + a.palm * PALM_DEPTH) * hand_scale
	var short := shoulder.distance_to(wrist) - (shoulder.distance_to(elbow) + elbow.distance_to(hand.origin)) * 0.985
	if short <= 0.0: return
	var moved := shoulder + (wrist - shoulder).normalized() * minf(short, SHOULDER_TRAVEL) * 1.25 * w
	var q := Quaternion((shoulder - pose.origin).normalized(), (moved - pose.origin).normalized())
	sk.set_bone_global_pose(clav, Transform3D(Basis(q) * pose.basis, pose.origin))
