class_name SpecialRides
extends Node
## Missions: now and then a passenger has a wish, and pays extra when it is kept.
## The offer already says what is wanted, so nobody is surprised. A broken wish costs nothing but the extra money.
## RideManager keeps the wish with the ride; this node watches the driving. The owner calls tick() every physics tick.

signal done(ride: Ride)            ## on arrival, the bonus comes with the payment
signal failed(ride: Ride)          ## told once, when the wish is broken

## bonus: percent of the fare estimate.
const TABLE: Dictionary = {
	"train": {"bonus": 50},        ## be there in time
	"cake": {"bonus": 60},         ## no hard bump, no hit
	"call": {"bonus": 40},         ## no horn
	"slow": {"bonus": 45},         ## never above SLOW_KMH
	"rules": {"bonus": 55},        ## no memo, no hit
}
const FROM_RIDE := 2               ## the first rides are plain ones
const ONE_IN := 3
const LEAST_PAISE := 2500
const SPARE_S := 25.0              ## on top of the estimate, for "train"
const TIME_FACTOR := 1.15
const BUMP_MPS := 1.8
const HIT_MPS := 1.0
const SLOW_KMH := 30.0
const SLOW_S := 1.5
const HORN_S := 0.25               ## a slip of the finger is forgiven

var _rides: RideManager
var _vehicle: Node3D
var _fast := 0.0
var _horn := 0.0
var _told := -1


func setup(rides: RideManager, vehicle: Node3D, rules: TrafficRules) -> void:
	_rides = rides
	_vehicle = vehicle
	rides.state_changed.connect(_on_state)
	rules.memo_issued.connect(func(_m: Memo) -> void: _spoil(["rules"]))
	vehicle.connect(&"collided", func(s: float) -> void: if s >= HIT_MPS: _spoil(["cake", "rules"]))
	vehicle.connect(&"bumped", func(s: float) -> void: if s >= BUMP_MPS: _spoil(["cake"]))


func tick(dt: float) -> void:
	if _rides == null or _rides.state != RideManager.State.DRIVING or _rides.ride.special == "" or _rides.ride.special_lost: return
	match _rides.ride.special:
		"train": if time_left(_rides) <= 0.0: _spoil(["train"])
		"slow":
			_fast = _fast + dt if absf(float(_vehicle.get(&"speed_mps"))) * 3.6 > SLOW_KMH + 1.0 else 0.0
			if _fast >= SLOW_S: _spoil(["slow"])
		"call":
			_horn = _horn + dt if (_vehicle.get(&"input") as DriverInput).horn else 0.0
			if _horn >= HORN_S: _spoil(["call"])


func _spoil(kinds: Array) -> void:
	if _rides.state != RideManager.State.DRIVING or _rides.ride.special_lost or not kinds.has(_rides.ride.special): return
	_rides.ride.special_lost = true
	failed.emit(_rides.ride)


func _on_state(state: int, ride: Ride) -> void:
	_fast = 0.0
	_horn = 0.0
	if state != RideManager.State.ARRIVED or ride == null or not ride.special_won or ride.id == _told: return
	_told = ride.id
	done.emit(ride)


# --- Used by RideManager ---

## Decides whether this ride has a wish. No random numbers of its own, so the rides of a given day stay as they were.
static func give(r: Ride, rides_done: int) -> void:
	if rides_done < FROM_RIDE: return
	var dice := absi(hash("wish %d %d" % [r.id, r.look_seed]))
	if dice % ONE_IN != 0: return
	var ids := TABLE.keys()
	r.special = ids[(dice / ONE_IN) % ids.size()]
	r.special_paise = maxi(r.fare_estimate_paise * int(TABLE[r.special].bonus) / 100, LEAST_PAISE) / 100 * 100


static func limit_s(r: Ride) -> float:
	return r.estimate_s * TIME_FACTOR + SPARE_S


## Seconds until the train leaves.
static func time_left(rides: RideManager) -> float:
	return limit_s(rides.ride) - (rides.tracker.time_s if rides.tracker != null else 0.0)


## Called once on arrival.
static func settle(rides: RideManager) -> void:
	var r := rides.ride
	r.special_won = r.special != "" and not r.special_lost and (r.special != "train" or time_left(rides) > 0.0)
