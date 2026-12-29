class_name DailyGoals
extends Node
## Three small goals a day. The date chooses them, so they are the same however often the game is started.
## No UI: the owner calls setup() after RideManager.setup() and tick() every physics tick.
## Rewards go through the wallet once, and everything is kept in the save file.

signal step(goal: Goal)            ## one more ride, or halfway
signal done(goal: Goal)            ## the reward is already in the wallet
signal failed(goal: Goal)          ## this attempt is spoiled; the goal itself can still be reached today
signal record(paise: int)          ## the best day so far, told once a day
signal changed                     ## other goals, or a new day

## kind, how many, reward in paise. Amounts of "earn" are paise, of "calm" seconds, of "far" metres.
const TABLE: Dictionary = {
	"rides_2": ["rides", 2, 1500], "rides_3": ["rides", 3, 2500], "rides_5": ["rides", 5, 4000],
	"earn_100": ["earn", 10000, 1500], "earn_150": ["earn", 15000, 2000], "earn_250": ["earn", 25000, 3500],
	"calm_2": ["calm", 120, 1000], "calm_4": ["calm", 240, 2000],
	"stars_1": ["stars", 1, 1500], "stars_2": ["stars", 2, 3000],
	"quiet_1": ["quiet", 1, 1500], "quiet_2": ["quiet", 2, 2500],
	"clean_1": ["clean", 1, 1500], "clean_2": ["clean", 2, 2500],
	"far_2": ["far", 2000, 1500], "far_4": ["far", 4000, 2500],
}
const A_DAY := 3
const FIVE_STARS := 4.75             ## shown as five
const HARD_HIT_MPS := 1.2
const SPOILED_FROM := 0.25           ## a lost run counts as failed when at least this much of it was done
const COUNTED: PackedStringArray = ["rides", "stars", "quiet", "clean"]
const LOOK_S := 3.0
const SAVE_KEY := "goals"

class Goal:
	var id: String
	var kind: String
	var need: int
	var reward_paise: int
	var have := 0.0
	var is_done := false
	var half_told := false
	var spoiled := false            ## the present ride does not count any more
	func share() -> float: return clampf(have / need, 0.0, 1.0)

var goals: Array[Goal] = []
var today_paise := 0
var best_paise := 0
var _to_beat := 0                   ## the best of all days before today
## Tests put their own day here. func() -> String
var date: Callable = Time.get_date_string_from_system

var _rides: RideManager
var _vehicle: Node3D
var _day := ""
var _record_told := false
var _last_ride := -1
var _state := -1
var _look_in := 0.0


func setup(rides: RideManager, vehicle: Node3D, rules: TrafficRules) -> void:
	_rides = rides
	_vehicle = vehicle
	_state = rides.state
	rides.state_changed.connect(_on_state)
	rules.memo_issued.connect(func(_m: Memo) -> void: _on_memo())
	vehicle.connect(&"collided", _on_collided)
	if rides.store != null and rides.store.data.get(SAVE_KEY) is Dictionary: _restore(rides.store.data[SAVE_KEY])
	_new_day()


func tick(dt: float) -> void:
	if _rides == null: return
	_look_in -= dt
	if _look_in <= 0.0:
		_look_in = LOOK_S
		_new_day()
		_keep()
	var speed := absf(float(_vehicle.get(&"speed_mps")))
	var riding := _rides.state == RideManager.State.DRIVING
	var horn: bool = (_vehicle.get(&"input") as DriverInput).horn
	for g in goals:
		if g.is_done: continue
		match g.kind:
			"calm": if speed > 2.0: _add(g, dt)
			"far": if riding: _add(g, speed * dt)
			"quiet": if riding and horn: _spoil(g)


# --- What counts ---

func _on_state(state: int, ride: Ride) -> void:
	var before := _state
	_state = state
	if state == RideManager.State.DRIVING and before != RideManager.State.DRIVING:
		for g in goals: g.spoiled = false
	# The fare has just been booked. A ride that comes back from the save file counts only once.
	if state != RideManager.State.RATING or before != RideManager.State.PAYMENT or ride == null or ride.id == _last_ride: return
	_last_ride = ride.id
	_new_day()
	today_paise += ride.fare.player_paise
	for g in goals:
		if g.is_done: continue
		match g.kind:
			"rides": _add(g, 1.0)
			"earn": _add(g, ride.fare.player_paise)
			"stars": if ride.driver_rating >= FIVE_STARS: _add(g, 1.0)
			"quiet", "clean": if not g.spoiled: _add(g, 1.0)
	best_paise = maxi(best_paise, today_paise)
	if _to_beat > 0 and today_paise > _to_beat and not _record_told:
		_record_told = true
		record.emit(today_paise)
	_save()


func _on_memo() -> void:
	for g in goals:
		if g.is_done or g.kind != "calm": continue
		var lost := g.share()
		g.have = 0.0
		g.half_told = false
		if lost >= SPOILED_FROM: failed.emit(g)


func _on_collided(strength: float) -> void:
	if strength < HARD_HIT_MPS or _rides.state != RideManager.State.DRIVING: return
	for g in goals: if g.kind == "clean" and not g.is_done: _spoil(g)


func _spoil(g: Goal) -> void:
	if g.spoiled: return
	g.spoiled = true
	failed.emit(g)


func _add(g: Goal, much: float) -> void:
	g.have = minf(g.have + much, g.need)
	if g.have >= g.need:
		g.is_done = true
		var ref := "goal-%s-%s" % [_day, g.id]
		if not _rides.wallet.has_ref(ref): _rides.wallet.post(g.reward_paise, "goal", ref)
		_save()
		done.emit(g)
	elif COUNTED.has(g.kind): step.emit(g)
	elif g.have * 2.0 >= g.need and not g.half_told:
		g.half_told = true
		step.emit(g)


# --- The day ---

func _new_day() -> void:
	var now := str(date.call())
	if now == _day: return
	_day = now
	today_paise = 0
	_to_beat = best_paise
	_record_told = false
	goals.clear()
	for id in for_day(now): goals.append(_make(id))
	changed.emit()
	_save()


## Three goals of three different kinds.
static func for_day(day: String) -> PackedStringArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(day)
	var ids := TABLE.keys()
	var out: PackedStringArray = []
	var kinds := {}
	while out.size() < A_DAY:
		var id: String = ids[rng.randi() % ids.size()]
		if kinds.has(TABLE[id][0]): continue
		kinds[TABLE[id][0]] = true
		out.append(id)
	return out


static func _make(id: String) -> Goal:
	var g := Goal.new()
	g.id = id
	g.kind = TABLE[id][0]
	g.need = TABLE[id][1]
	g.reward_paise = TABLE[id][2]
	return g


# --- The save file ---

func _keep() -> void:
	if _rides.store == null: return
	var rows: Array = []
	for g in goals: rows.append([g.id, g.have, g.is_done, g.half_told, g.spoiled])
	_rides.store.data[SAVE_KEY] = {"day": _day, "goals": rows, "today": SaveStore.pack_int(today_paise), "best": SaveStore.pack_int(best_paise), "beat": SaveStore.pack_int(_to_beat),
		"told": _record_told, "ride": SaveStore.pack_int(_last_ride)}


func _save() -> void:
	_keep()
	_rides.save_now()


func _restore(d: Dictionary) -> void:
	_day = str(d.get("day", ""))
	today_paise = SaveStore.unpack_int(d.get("today", "0"))
	best_paise = SaveStore.unpack_int(d.get("best", "0"))
	_to_beat = SaveStore.unpack_int(d.get("beat", "0"))
	_last_ride = SaveStore.unpack_int(d.get("ride", "-1"))
	_record_told = bool(d.get("told", false))
	goals.clear()
	for row: Array in d.get("goals", []):
		if row.size() < 5 or not TABLE.has(row[0]): continue
		var g := _make(row[0])
		g.have = clampf(float(row[1]), 0.0, g.need)
		g.is_done = bool(row[2])
		g.half_told = bool(row[3])
		g.spoiled = bool(row[4])
		goals.append(g)
	if goals.size() != A_DAY: _day = ""       # a goal has left the table: choose again
