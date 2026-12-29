class_name Career
extends Node
## The driver's level grows with the rides driven. Every new level pays a small prize, once.

signal level_up(level: int, prize_paise: int)

## Rides needed for level 1, 2, 3 ...
const NEEDS: PackedInt32Array = [0, 2, 5, 10, 18, 30, 50, 80, 120, 200]
const PRIZE_PAISE := 5000          ## times the new level
const SAVE_KEY := "career"

var level := 1

var _rides: RideManager


func setup(rides: RideManager) -> void:
	_rides = rides
	level = level_of(rides.rides_done)
	# Somebody who played before levels existed starts at the right one, without a shower of prizes.
	if rides.store != null and rides.store.data.get(SAVE_KEY) is Dictionary:
		level = clampi(int((rides.store.data[SAVE_KEY] as Dictionary).get("level", 1)), 1, NEEDS.size())
	_keep()
	rides.ride_ended.connect(func(_r: Ride, _why: int) -> void: _look())
	_look()


func _look() -> void:
	while level < level_of(_rides.rides_done):
		level += 1
		var prize := PRIZE_PAISE * level
		var ref := "level-%d" % level
		if not _rides.wallet.has_ref(ref): _rides.wallet.post(prize, "level", ref)
		_keep()
		_rides.save_now()
		level_up.emit(level, prize)


func _keep() -> void:
	if _rides.store != null: _rides.store.data[SAVE_KEY] = {"level": level}


static func level_of(rides_done: int) -> int:
	var n := 1
	while n < NEEDS.size() and rides_done >= NEEDS[n]: n += 1
	return n


## Rides still missing for the next level, 0 at the top.
static func to_next(rides_done: int) -> int:
	var n := level_of(rides_done)
	return NEEDS[n] - rides_done if n < NEEDS.size() else 0
