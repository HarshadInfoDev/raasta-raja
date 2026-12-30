class_name Garage
extends Node
## Fuel, wear, upgrades and paint of the player's vehicle, paid from the wallet. Every kind of vehicle keeps its own state.
## No UI: the owner calls setup() after RideManager.setup() and tick() every physics tick.
## Nobody can get stuck: with an empty tank the engine still runs on its last drops, only weaker.

signal changed                    ## anything the garage page shows
signal fuel_low
signal fuel_empty
signal worn                       ## a service would do good

const SAVE_KEY := "garage"
const RANGE_KM := 30.0            ## one full tank
const SERVICE_KM := 40.0          ## from new to fully worn, without a scratch
const FUEL_SHARE := 0.6           ## of the running costs in GAME_DESIGN.md; the rest is wear
const LOW := 0.15
const WORN := 0.6                 ## from here on the vehicle gets weaker
const EMPTY_POWER := 0.45
const WORN_POWER := 0.82
const WORN_BRAKES := 0.88
const HIT_FROM_MPS := 2.0
const HIT_WEAR := 0.012           ## per m/s of a hit
const COUGH_S := 3.0              ## the engine stops once when the tank runs dry
const KEEP_EVERY_S := 1.0
const MAX_LEVEL := 3
const UPGRADES: PackedStringArray = ["engine", "brakes", "tyres", "seats"]
## Gain per level: engine torque, braking, grip; and how much less the passenger feels a bump.
const GAIN: Dictionary = {"engine": 0.07, "brakes": 0.06, "tyres": 0.04, "seats": 0.15}
const PRICES: Dictionary = {"engine": [25000, 60000, 140000], "brakes": [15000, 40000, 90000],
	"tyres": [18000, 45000, 100000], "seats": [12000, 30000, 70000]}
## Repairs of a wreck, and the factor for upgrades.
const KINDS: Dictionary = {"bike": {"repair": 9000, "factor": 70}, "auto": {"repair": 15000, "factor": 100}, "car": {"repair": 32000, "factor": 160}, "erick": {"repair": 11000, "factor": 75}}
const PAINT_PAISE := 15000
const FACTORY := "factory"
const PAINTS: Dictionary = {"factory": Color.WHITE, "marigold": Color("D98A12"), "plum": Color("6A2C6C"), "kite": Color("A3203F"),
	"charcoal": Color("26282F"), "sky": Color("3F8FB8"), "ivory": Color("DDD3BE"), "brick": Color("9A4A2C")}

class Kept:
	var fuel := 1.0
	var wear := 0.0
	var levels: Dictionary = {"engine": 0, "brakes": 0, "tyres": 0, "seats": 0}
	var paint := FACTORY
	var owned: Array = [FACTORY]

var kind := "auto"
var all: Dictionary = {}           ## kind -> Kept
var mine: Kept:
	get: return all[kind]
## DamageLook, when there is one: a service takes the dents out.
var damage: Node

var _rides: RideManager
var _vehicle: Node3D
var _base: VehicleSpec
var _factory_paint := Color.WHITE
var _cough := 0.0
var _keep_in := 0.0
var _told_low := false
var _told_worn := false


func setup(rides: RideManager, vehicle: Node3D, p_kind: String) -> void:
	if not KINDS.has(p_kind):
		push_error("Garage: unknown vehicle kind '%s'" % p_kind)
		return
	kind = p_kind
	_rides = rides
	_vehicle = vehicle
	for k: String in KINDS: all[k] = Kept.new()
	if rides.store != null and rides.store.data.has(SAVE_KEY): _restore(rides.store.data[SAVE_KEY])
	# Its own copy: the file that all vehicles of this kind share stays as it is.
	var v := vehicle as RideVehicle
	if v != null and v.spec != null:
		_base = v.spec
		v.spec = _base.duplicate() as VehicleSpec
		if v.visual != null:
			v.visual.use_spec(v.spec)
			_factory_paint = v.visual.paint()
	vehicle.connect(&"collided", _on_collided)
	_told_low = mine.fuel <= LOW
	_told_worn = mine.wear >= WORN
	_apply()
	_apply_paint()


func tick(dt: float) -> void:
	if _rides == null: return
	if _cough > 0.0:
		_cough -= dt
		if _cough <= 0.0: _vehicle.set(&"stalled", false)
	var km: float = absf(float(_vehicle.get(&"speed_mps"))) * dt / 1000.0
	if km > 0.00001:
		var had := mine.fuel
		mine.fuel = maxf(mine.fuel - km / RANGE_KM, 0.0)
		_wear(km / SERVICE_KM)
		if had > 0.0 and mine.fuel <= 0.0: _run_dry()
		elif mine.fuel <= LOW and not _told_low:
			_told_low = true
			fuel_low.emit()
	_keep_in -= dt
	if _keep_in > 0.0: return
	_keep_in = KEEP_EVERY_S
	_apply()
	_keep()


# --- What it costs, in paise. Always whole rupees. ---

## A battery instead of a tank.
func is_electric() -> bool: return _base != null and _base.electric


func fuel_price() -> int:
	return _rupees((1.0 - mine.fuel) * RANGE_KM * float(FareCalculator.RATES[kind].running_per_km) * FUEL_SHARE)


func service_price() -> int:
	return _rupees(mine.wear * SERVICE_KM * float(FareCalculator.RATES[kind].running_per_km) * (1.0 - FUEL_SHARE) + _dents() * float(KINDS[kind].repair))


## 0 when there is nothing left to improve.
func upgrade_price(what: String) -> int:
	var level: int = mine.levels[what]
	return int(PRICES[what][level]) * int(KINDS[kind].factor) / 100 if level < MAX_LEVEL else 0


func paint_price(id: String) -> int:
	return 0 if mine.owned.has(id) else PAINT_PAISE * int(KINDS[kind].factor) / 100


## Work on the vehicle only without a passenger; fuel at any time.
func is_free() -> bool:
	return _rides.state <= RideManager.State.OFFERED


# --- What the player can do. Each returns whether it was done. ---

## Fills up as far as the money goes.
func fill() -> bool:
	var price := fuel_price()
	var pay := mini(price, _rides.wallet.balance_paise / 100 * 100)
	if price <= 0 or pay <= 0 or not _rides.wallet.post(-pay, "fuel"): return false
	mine.fuel = 1.0 if pay == price else minf(mine.fuel + (1.0 - mine.fuel) * pay / price, 1.0)
	_told_low = mine.fuel <= LOW
	_end_cough()
	_done()
	return true


func service() -> bool:
	var price := service_price()
	if price <= 0 or not is_free() or not _rides.wallet.post(-price, "service"): return false
	mine.wear = 0.0
	_told_worn = false
	if damage != null: damage.call(&"repair")
	_done()
	return true


func upgrade(what: String) -> bool:
	if not UPGRADES.has(what): return false
	var price := upgrade_price(what)
	if price <= 0 or not is_free() or not _rides.wallet.post(-price, "upgrade"): return false
	mine.levels[what] += 1
	_done()
	return true


## Pays for a new colour, or puts one on again that was paid for before.
func paint(id: String) -> bool:
	if not PAINTS.has(id) or id == mine.paint or not is_free(): return false
	var price := paint_price(id)
	if price > 0:
		if not _rides.wallet.post(-price, "paint"): return false
		mine.owned.append(id)
	mine.paint = id
	_apply_paint()
	_done()
	return true


func _done() -> void:
	_apply()
	_keep()
	_rides.save_now()
	changed.emit()


# --- What it does to the vehicle ---

func power() -> float:
	return (1.0 + GAIN.engine * mine.levels.engine) * lerpf(1.0, WORN_POWER, _weak()) * (EMPTY_POWER if mine.fuel <= 0.0 else 1.0)


func braking() -> float:
	return (1.0 + GAIN.brakes * mine.levels.brakes) * lerpf(1.0, WORN_BRAKES, _weak())


## What the vehicle looked like when it was new.
func factory_color() -> Color:
	return _factory_paint


func grip() -> float:
	return 1.0 + GAIN.tyres * mine.levels.tyres


## 0 up to WORN, 1 when nothing was ever serviced.
func _weak() -> float:
	return clampf(inverse_lerp(WORN, 1.0, mine.wear), 0.0, 1.0)


func _apply() -> void:
	_rides.comfort = GAIN.seats * mine.levels.seats
	if _base == null: return
	var s := (_vehicle as RideVehicle).spec
	s.peak_torque_nm = _base.peak_torque_nm * power()
	s.brake_mps2 = _base.brake_mps2 * braking()
	s.mu = _base.mu * grip()


func _apply_paint() -> void:
	var v := _vehicle as RideVehicle
	if v != null and v.visual != null: v.visual.set_paint(_factory_paint if mine.paint == FACTORY else PAINTS[mine.paint])


func _run_dry() -> void:
	_told_low = true
	_cough = COUGH_S
	_vehicle.set(&"stalled", true)
	_apply()
	fuel_empty.emit()
	changed.emit()


func _end_cough() -> void:
	if _cough <= 0.0: return
	_cough = 0.0
	_vehicle.set(&"stalled", false)


func _wear(by: float) -> void:
	mine.wear = minf(mine.wear + by, 1.0)
	if mine.wear < WORN or _told_worn: return
	_told_worn = true
	worn.emit()


func _on_collided(strength: float) -> void:
	if strength >= HIT_FROM_MPS: _wear(strength * HIT_WEAR)


func _dents() -> float:
	return float(damage.get(&"level")) if damage != null else 0.0


static func _rupees(paise: float) -> int:
	return ceili(paise / 100.0 - 0.001) * 100


# --- The save file ---

func _keep() -> void:
	if _rides.store == null: return
	var out: Dictionary = {}
	for k: String in all:
		var v: Kept = all[k]
		out[k] = {"fuel": v.fuel, "wear": v.wear, "levels": v.levels.duplicate(), "paint": v.paint, "owned": v.owned.duplicate()}
	_rides.store.data[SAVE_KEY] = out


func _restore(d: Dictionary) -> void:
	for k: String in KINDS:
		if not d.get(k) is Dictionary: continue
		var from: Dictionary = d[k]
		var v: Kept = all[k]
		v.fuel = clampf(float(from.get("fuel", 1.0)), 0.0, 1.0)
		v.wear = clampf(float(from.get("wear", 0.0)), 0.0, 1.0)
		for u: String in UPGRADES: v.levels[u] = clampi(int((from.get("levels", {}) as Dictionary).get(u, 0)), 0, MAX_LEVEL)
		v.owned = (from.get("owned", []) as Array).filter(func(id: Variant) -> bool: return PAINTS.has(id))
		if not v.owned.has(FACTORY): v.owned.push_front(FACTORY)
		v.paint = str(from.get("paint", FACTORY))
		if not v.owned.has(v.paint): v.paint = FACTORY
