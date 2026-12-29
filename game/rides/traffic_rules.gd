class_name TrafficRules
extends Node
## Watches the player and writes memos: red light, wrong side, speeding. The owner calls setup() once,
## after RideManager.setup() has loaded the wallet, and tick() every physics tick.
## Fair play: any doubt is decided for the driver.

signal memo_issued(memo: Memo)

const LOOK_S: float = 0.125       ## lane searches are the costly part: one at a time, each four times a second
const MOVING_MPS: float = 1.5
const LANE_HALF_M: float = 1.9    ## this close to a lane's middle means driving in that lane
const MOUTH_M: float = 6.0        ## near a junction lanes of different roads overlap, so nothing is judged

var rules: RideRules = RideRules.new()

var _vehicle: Node3D
var _world: Node
var _wallet: Wallet
var _nose: float = 1.2
var _clock: float = 0.0
var _look_in: float = 0.0
var _look_side_next: bool = false
var _last_at: Vector3
var _pushed_left: float = 0.0
var _own_drive: bool = false      ## the driver has used the throttle since the last standstill

# Red light
var _approach: RoadGraph.Seg = null
var _over_line: bool = false
var _guilty_start: bool = false   ## passed the line on red, or set off on red from beyond it
var _red_for: float = 0.0
var _booked_at: Vector3 = Vector3.INF

# Wrong side and speeding
var _wrong_now: bool = false
var _wrong_for: float = 0.0
var _limit: float = 0.0
var _fast_for: float = 0.0
var _last_memo: Dictionary = {}   ## kind -> clock


func setup(vehicle: Node3D, world: Node, wallet: Wallet) -> void:
	if is_instance_valid(_vehicle): _vehicle.disconnect(&"collided", _on_collided)
	_vehicle = vehicle
	_world = world
	_wallet = wallet
	_nose = _vehicle.get(&"spec").get(&"hull_front_m")
	_vehicle.connect(&"collided", _on_collided)
	_last_at = _vehicle.global_position
	RideDialogue.install()
	_forget()


func tick(dt: float) -> void:
	if dt <= 0.0 or not is_instance_valid(_vehicle): return
	_clock += dt
	_pushed_left -= dt
	var at: Vector3 = _vehicle.global_position
	var speed: float = _vehicle.get(&"speed_mps")
	if at.distance_to(_last_at) > 4.0 + absf(speed) * dt * 2.0: _forget()  # teleport or rescue
	_last_at = at
	if absf(speed) < 0.3: _own_drive = false
	elif (_vehicle.get(&"input") as DriverInput).throttle > 0.05: _own_drive = true
	if _booked_at.is_finite() and at.distance_to(_booked_at) > rules.same_crossing_m: _booked_at = Vector3.INF
	_look_in -= dt
	if _look_in <= 0.0:
		_look_in = LOOK_S
		if _look_side_next: _look_side(at)
		else: _look_ahead(at)
		_look_side_next = not _look_side_next
	_watch_signal(at, speed, dt)
	_watch_side(speed, dt)
	_watch_speed(speed, dt)


func _on_collided(_strength: float) -> void:
	_pushed_left = rules.pushed_s


func _pushed() -> bool:
	return _pushed_left > 0.0 or not _own_drive


func _forget() -> void:
	_approach = null
	_over_line = false
	_red_for = 0.0
	_wrong_now = false
	_wrong_for = 0.0
	_limit = 0.0
	_fast_for = 0.0
	_look_in = 0.0


## The lane the driver follows: its speed limit and the stop line at its end.
func _look_ahead(at: Vector3) -> void:
	var ahead: Vector3 = -_vehicle.global_basis.z
	_limit = 0.0
	var own: Dictionary = (_world.get(&"graph") as RoadGraph).nearest_lane(at, ahead)
	if own.is_empty(): return
	var lane: RoadGraph.Seg = own.lane
	if (own.direction as Vector3).dot(ahead) > 0.5 and float(own.distance) < 5.0:
		if float(own.distance) < LANE_HALF_M * 1.5: _limit = lane.limit
		# Only a line that was seen from the front can be crossed.
		if not _over_line and lane != _approach and lane.project(at).x + _nose < lane.stop_s:
			_approach = lane
			_red_for = 0.0


## The lane under the wheels, whichever way it runs.
func _look_side(at: Vector3) -> void:
	var ahead: Vector3 = -_vehicle.global_basis.z
	_wrong_now = false
	var near: Dictionary = (_world.get(&"graph") as RoadGraph).nearest_lane(at)
	if near.is_empty(): return
	var s: float = near.station
	_wrong_now = (near.direction as Vector3).dot(ahead) < -0.7 and float(near.distance) < LANE_HALF_M \
		and s > MOUTH_M and s < (near.lane as RoadGraph.Seg).length - MOUTH_M


func _watch_signal(at: Vector3, speed: float, dt: float) -> void:
	if _approach == null: return
	var red: bool = (_world.get(&"graph") as RoadGraph).light_for(_approach) == 2
	_red_for = _red_for + dt if red else 0.0
	var p: Vector3 = _approach.project(at)
	var past_line: float = p.x + _nose - _approach.stop_s
	if not _over_line:
		if past_line > 0.0:
			_over_line = true
			_guilty_start = _red_for >= rules.red_grace_s
		return
	if past_line < -0.5:  # backed off again
		_over_line = false
		return
	if absf(speed) < 0.5: _guilty_start = red  # waiting just over the line is fine, leaving on red is not
	var depth: float = p.x - _approach.length - rules.crossing_depth_m
	if depth < 0.0: return
	if red and speed < MOVING_MPS and depth < 5.0: return  # creeping: not decided yet
	var into: bool = speed > 0.0 and (-_vehicle.global_basis.z).dot(_approach.dir(_approach.length)) > 0.2
	_approach = null
	_over_line = false
	if red and _guilty_start and into and not _pushed() and not _booked_at.is_finite():
		_booked_at = at
		_issue("signal")


func _watch_side(speed: float, dt: float) -> void:
	if not _wrong_now:
		_wrong_for = 0.0
		return
	if speed > MOVING_MPS and not _pushed(): _wrong_for += dt
	if _wrong_for > rules.wrong_side_s and _may_issue("wrong_side"):
		_wrong_for = 0.0
		_issue("wrong_side")


func _watch_speed(speed: float, dt: float) -> void:
	if _limit <= 0.0 or speed <= maxf(_limit * rules.speeding_factor, _limit + rules.speeding_extra_mps) or _pushed_left > 0.0:
		_fast_for = 0.0
		return
	_fast_for += dt
	if _fast_for > rules.speeding_s and _may_issue("speeding"):
		_fast_for = 0.0
		_issue("speeding")


func _may_issue(kind: String) -> bool:
	for k: String in _last_memo:
		if _clock - float(_last_memo[k]) < (rules.same_kind_gap_s if k == kind else rules.memo_gap_s): return false
	return true


func _issue(kind: String) -> void:
	_last_memo[kind] = _clock
	_wallet.memos_issued += 1
	var memo := Memo.make(kind, rules.fines_paise[kind], _wallet.memos_issued)
	memo.unpaid_paise = memo.fine_paise - _wallet.post_fine(memo.fine_paise, kind, memo.ref())
	memo_issued.emit(memo)
