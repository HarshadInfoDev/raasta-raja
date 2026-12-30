class_name TrafficRules
extends Node
## Watches the player's driving and writes memos: red light, wrong side, speeding.
## No UI and no Bus. The owner calls setup() after RideManager.setup(), then tick() every physics tick.
##
## Red light: the nose must cross the stop line while the light is red and then go on past
## rules.signal_over_m. So stopping a little over the line is free, and so is crossing on yellow.
## A crossing counts only when the player drove it: see _own_mps.

signal memo_issued(memo: Memo)

const LOOK_EVERY_S: float = 0.2
const JUMP_M: float = 3.0            ## moving further than this in one tick is a teleport, not driving
const DEFAULT_NOSE_M: float = 1.28   ## when the vehicle has no hull data
const NEVER: float = 1.0e9

## Set before setup() when the defaults are not wanted.
var rules: RideRules = RideRules.new()
var world: Node

var _vehicle: Node3D
var _wallet: Wallet
var _graph: RoadGraph
var _nose_m: float = DEFAULT_NOSE_M
var _look_in: float = 0.0
var _lane: RoadGraph.Seg            ## the lane that runs the player's way, even when driving beside it
var _station: float = 0.0           ## of the vehicle's origin on _lane, at the last look
var _side_m: float = 0.0            ## metres to the right of _lane, at the last look
var _nose: Vector3
var _nose_s: float = 0.0            ## station of the nose on _lane
var _last_pos: Vector3 = Vector3.INF
## The part of the speed that comes from the player's own throttle. A push from behind raises the
## real speed but not this one, whoever does the pushing and however gently.
var _own_mps: float = 0.0
var _over: RoadGraph.Seg            ## its line was crossed on red, but not yet by signal_over_m
var _judged: RoadGraph.Seg          ## its crossing is settled, until the player has left the place
var _wrong_s: float = 0.0
var _wrong_m: float = 0.0
var _right_s: float = 0.0
var _wrong_told: bool = false
var _fast_s: float = 0.0
var _slow_s: float = 0.0
var _fast_limit: float = 0.0
var _fast_told: bool = false
var _since_memo_s: float = NEVER


func setup(vehicle: Node3D, p_world: Node, wallet: Wallet) -> void:
	_graph = p_world.get(&"graph") as RoadGraph
	if _graph == null:
		push_error("TrafficRules: the world has no RoadGraph")
		return
	if is_instance_valid(_vehicle) and _vehicle.has_signal(&"teleported"): _vehicle.disconnect(&"teleported", _forget)
	world = p_world
	_vehicle = vehicle
	_wallet = wallet
	var spec: Variant = vehicle.get(&"spec")
	var front: Variant = (spec as Object).get(&"hull_front_m") if spec is Object else null
	_nose_m = float(front) if front != null else DEFAULT_NOSE_M
	if vehicle.has_signal(&"teleported"): vehicle.connect(&"teleported", _forget)
	RideDialogue.install()
	_forget()


func tick(dt: float) -> void:
	if dt <= 0.0 or _vehicle == null: return
	var speed: float = _vehicle.get(&"speed_mps")
	var pos: Vector3 = _vehicle.global_position
	if _last_pos != Vector3.INF and pos.distance_to(_last_pos) > absf(speed) * dt + JUMP_M: _forget()
	var fresh: bool = _last_pos == Vector3.INF
	_last_pos = pos
	_since_memo_s += dt
	_track_own_speed(speed)
	var forward: Vector3 = -_vehicle.global_basis.z
	var nose_before: Vector3 = _nose
	_nose = pos + forward * _nose_m
	_look_in -= dt
	if fresh or _look_in <= 0.0: _look(pos, forward, _nose if fresh else nose_before)
	if _lane != null and not fresh: _check_signal(forward)
	_check_wrong_side(dt, speed)
	_check_speed(dt, speed)


# --- Read by DriverQuips ---

## Standing in the queue of a red light.
func waiting_at_red() -> bool:
	if _lane == null or absf(float(_vehicle.get(&"speed_mps"))) > 1.0: return false
	var left: float = _lane.stop_s - _nose_s
	return left < 40.0 and left > -rules.signal_over_m and _graph.light_for(_lane) == 2


## On or just past a speed breaker, which kicks the wheels like a pothole does.
func at_breaker() -> bool:
	if _lane == null: return false
	for b in _lane.breakers:
		if absf(b - _nose_s + _nose_m) < 4.0: return true
	return false


# --- Watching ---

func _forget() -> void:
	_last_pos = Vector3.INF
	_look_in = 0.0
	_lane = null
	_over = null
	_judged = null
	_own_mps = 0.0
	_wrong_s = 0.0
	_wrong_m = 0.0
	_fast_s = 0.0


func _track_own_speed(speed: float) -> void:
	var forward: float = maxf(speed, 0.0)
	var throttle: float = (_vehicle.get(&"input") as DriverInput).throttle
	_own_mps = forward if throttle > 0.05 else minf(_own_mps, forward)


## What the road ahead asks for: limit in km/h (0 unknown), and the next signal: light (-1 none), metres, seconds left.
func ahead() -> Dictionary:
	if _lane == null: return {"limit": 0, "light": -1}
	var out := {"limit": roundi(_lane.limit * 3.6), "light": -1}
	var j: RoadLayout.JNode = _graph.layout.nodes[_lane.end_node]
	var metres := _lane.stop_s - _nose_s
	if not j.signalled or metres < -2.5: return out
	out.light = _graph.arm_light(j, _lane.arm)
	out.light_m = metres
	out.light_s = _graph.light_left(j, _lane.arm)
	return out


func _pushed() -> bool:
	return _own_mps < maxf(float(_vehicle.get(&"speed_mps")), 0.0) * 0.5


## Finds the lane a few times a second; between looks only that one lane is measured.
func _look(pos: Vector3, forward: Vector3, nose_before: Vector3) -> void:
	_look_in = LOOK_EVERY_S
	var hit: Dictionary = _graph.nearest_lane(pos, forward)
	var lane: RoadGraph.Seg = null
	if not hit.is_empty():
		lane = hit.lane
		var q: Vector3 = lane.project(pos)
		_station = q.x
		_side_m = q.y
		# Off the road altogether, or facing the wrong way on a one-way street that has no other lane.
		if q.z > lane.edge.half * 2.0 + lane.edge.pavement: lane = null
	if lane != null and lane != _lane: _nose_s = lane.project(nose_before).x
	_lane = lane


func _check_signal(forward: Vector3) -> void:
	var before: float = _nose_s
	_nose_s = _lane.project(_nose, before).x
	if _judged != null and _nose.distance_to(_judged.at(_judged.stop_s)) > rules.signal_leave_m: _judged = null
	if _over == null:
		var crossed: bool = before < _lane.stop_s and _nose_s >= _lane.stop_s
		if crossed and _graph.light_for(_lane) == 2 and forward.dot(_lane.dir(_lane.stop_s)) > 0.5 and not _same_way(_judged, _lane):
			_over = _lane
	if _over == null: return
	var past: float = _over.project(_nose, _over.stop_s).x - _over.stop_s
	if past < 0.0:
		_over = null  # backed off again
	elif past >= rules.signal_over_m:
		# Settled here once and for all: whoever was pushed this far may clear the junction in peace.
		var guilty: bool = _graph.light_for(_over) == 2 and not _pushed()
		_judged = _over
		_over = null
		if guilty: _issue(Memo.SIGNAL_JUMP, rules.fine_signal_paise)


static func _same_way(a: RoadGraph.Seg, b: RoadGraph.Seg) -> bool:
	return a != null and a.edge == b.edge and a.forward == b.forward


## Passing something on an undivided road is normal, so this needs both time and distance.
func _check_wrong_side(dt: float, speed: float) -> void:
	if speed < 2.0 and _wrong_s > 0.0: return  # standing still proves nothing either way
	if _on_wrong_side():
		_right_s = 0.0
		_wrong_s += dt
		_wrong_m += speed * dt
	else:
		_right_s += dt
		if _right_s > rules.wrong_side_forget_s:
			_wrong_s = 0.0
			_wrong_m = 0.0
			_wrong_told = false
		return
	if _wrong_told or _since_memo_s < rules.memo_gap_s: return
	var far_enough: float = rules.wrong_side_divided_m if _lane.edge.median > 0.0 or _lane.edge.one_way else rules.wrong_side_m
	if _wrong_s >= rules.wrong_side_s and _wrong_m >= far_enough:
		_wrong_told = true
		_issue(Memo.WRONG_SIDE, rules.fine_wrong_side_paise)


func _on_wrong_side() -> bool:
	if _lane == null or float(_vehicle.get(&"speed_mps")) < 2.0: return false
	if _lane.limit * 3.6 < rules.wrong_side_min_limit_kmh: return false  # narrow streets are shared by all
	if _station < rules.junction_free_m or _station > _lane.length - rules.junction_free_m: return false
	var e: RoadLayout.Edge = _lane.edge
	var along: float = (-_vehicle.global_basis.z).dot(_lane.dir(_station))
	if e.one_way: return along < -0.7
	if along < 0.7: return false
	# From this lane's middle to the first oncoming lane's near edge, then a quarter lane more.
	var to_oncoming: float = (e.lanes - _lane.index - 0.5) * e.lane_w + e.median
	return _side_m > to_oncoming + e.lane_w * 0.25


## The passenger complains at the same speed, so there is always a warning before the memo.
func _check_speed(dt: float, speed: float) -> void:
	if _lane == null: return
	if _lane.limit < _fast_limit: _fast_s = 0.0  # a lower limit begins with a fresh chance
	_fast_limit = _lane.limit
	var allowed: float = maxf(_lane.limit * 1.25 + RatingTracker.SPEED_MARGIN_MPS, rules.speeding_floor_mps)
	if speed <= allowed:
		_fast_s = 0.0
		_slow_s += dt
		if _slow_s > rules.speeding_forget_s: _fast_told = false
		return
	_slow_s = 0.0
	_fast_s += dt
	if _fast_told or _fast_s < rules.speeding_s or _since_memo_s < rules.memo_gap_s: return
	_fast_told = true
	_issue(Memo.SPEEDING, rules.fine_speeding_paise, {"speed": roundi(speed * 3.6), "limit": roundi(_lane.limit * 3.6)})


## A fine from outside, for example by the police after a crash.
func fine(kind: String, fine_paise: int, args: Dictionary = {}) -> void:
	_issue(kind, fine_paise, args)


func _issue(kind: String, fine_paise: int, args: Dictionary = {}) -> void:
	_since_memo_s = 0.0
	var unpaid: int = _wallet.charge_fine(fine_paise)
	memo_issued.emit(Memo.make(kind, _wallet.memo_count, fine_paise, unpaid, args))
