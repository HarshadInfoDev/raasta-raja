class_name HumanClips
extends RefCounted
## The shared animation library and its facts. Every body uses the same bone names and rest directions, so one
## library fits all; Skeleton3D.motion_scale adapts the hip movement to the leg length.

const LIBRARY := "res://assets/people/clips.res"
const FACTS := "res://assets/people/clips.json"

static var _library: AnimationLibrary
static var _facts: Dictionary = {}


static func library() -> AnimationLibrary:
	if _library == null:
		_library = load(LIBRARY) as AnimationLibrary
		if _library == null: push_error("HumanClips: %s is missing" % LIBRARY)
	return _library


## loop, seconds, and where they apply: speed (m/s the feet are made for), turn (degrees/s), seat, start, start_yaw, shift, shift_yaw, shift_time,
## floor ("lie", "sit" or "kneel": the origin is under the hips, on the ground), seat_yaw, grip (middle of the left fist).
static func facts(clip: String) -> Dictionary:
	if _facts.is_empty():
		var j := load(FACTS) as JSON
		if j == null:
			push_error("HumanClips: %s is missing" % FACTS)
			return {}
		_facts = j.data
	return (_facts.clips as Dictionary).get(clip, {})


## Hip height of the rig the clips were made on.
static func hips() -> float:
	facts("idle")
	return float(_facts.get("hips", 0.9))


static func has(clip: String) -> bool:
	return not facts(clip).is_empty()


static func vec(a: Variant) -> Vector3:
	return Vector3(a[0], a[1], a[2]) if a is Array and (a as Array).size() == 3 else Vector3.ZERO
