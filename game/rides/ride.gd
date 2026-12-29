class_name Ride
extends RefCounted
## One ride, from offer to rating. Plain data that can be saved at any moment.

const CASH: String = "cash"
const CHUKAVI_QR: String = "chukavi_qr"

var id: int = 0
var vehicle_kind: String = "auto"

var passenger_name: String = ""
var mood: String = "calm"
var passenger_rating: float = 5.0
## For Person.setup(), so the same passenger looks the same after a resume.
var look_seed: int = 1

## Stops as given by CityWorld.random_stop(): position, kerb, heading, name_key.
var pickup: Dictionary = {}
var drop: Dictionary = {}
## Only filled when the pin is wrong and not yet corrected: where the passenger really stands.
var true_pickup: Dictionary = {}
var pin_was_wrong: bool = false

## Suggested road distance from pickup to drop.
var distance_m: int = 0
var pickup_distance_m: int = 0
var estimate_s: float = 0.0
var surge_pct: int = 100
## Gross fare shown on the offer card.
var fare_estimate_paise: int = 0
## Set when the passenger arrives; null before that.
var fare: FareBreakdown = null
var otp: String = ""
var otp_tries: int = 0
var payment_mode: String = CASH
## Stars from the passenger, 1.0 to 5.0. 0 until arrival.
var driver_rating: float = 0.0
## Stars from the player, 1 to 5. 0 when not given.
var passenger_stars: int = 0

## Seconds the passenger still waits for the pickup.
var patience_s: float = 0.0
## True when the passenger will change plans instead of waiting out normal patience.
var plan_changes: bool = false
var chats_said: int = 0

## The passenger's special wish, a key of SpecialRides.TABLE, or empty.
var special: String = ""
var special_paise: int = 0
var special_lost: bool = false     ## broken on the way
var special_won: bool = false      ## fixed on arrival


## Key used in the wallet ledger, so a ride is never paid twice.
func ref() -> String:
	return "ride-%d" % id


## Where the passenger stands before boarding.
func passenger_stop() -> Dictionary:
	return pickup if true_pickup.is_empty() else true_pickup


func to_dict() -> Dictionary:
	return {
		"id": id, "vehicle_kind": vehicle_kind, "passenger_name": passenger_name, "mood": mood,
		"passenger_rating": passenger_rating, "look_seed": look_seed,
		"pickup": _stop_out(pickup), "drop": _stop_out(drop), "true_pickup": _stop_out(true_pickup),
		"pin_was_wrong": pin_was_wrong, "distance_m": distance_m, "pickup_distance_m": pickup_distance_m,
		"estimate_s": estimate_s, "surge_pct": surge_pct,
		"fare_estimate": SaveStore.pack_int(fare_estimate_paise),
		"fare": fare.to_dict() if fare != null else {},
		"otp": otp, "otp_tries": otp_tries, "payment_mode": payment_mode, "driver_rating": driver_rating,
		"passenger_stars": passenger_stars, "patience_s": patience_s, "plan_changes": plan_changes,
		"chats_said": chats_said,
		"special": special, "special_paise": SaveStore.pack_int(special_paise), "special_lost": special_lost, "special_won": special_won,
	}


## Null when the data is not a usable ride.
static func from_dict(d: Dictionary) -> Ride:
	if not FareCalculator.has_kind(str(d.get("vehicle_kind"))): return null
	var r := Ride.new()
	r.pickup = _stop_in(d.get("pickup", {}))
	r.drop = _stop_in(d.get("drop", {}))
	if r.pickup.is_empty() or r.drop.is_empty(): return null
	r.true_pickup = _stop_in(d.get("true_pickup", {}))
	r.id = int(d.id)
	r.vehicle_kind = d.vehicle_kind
	r.passenger_name = d.passenger_name
	r.mood = d.mood
	r.passenger_rating = d.passenger_rating
	r.look_seed = int(d.look_seed)
	r.pin_was_wrong = d.pin_was_wrong
	r.distance_m = int(d.distance_m)
	r.pickup_distance_m = int(d.pickup_distance_m)
	r.estimate_s = d.estimate_s
	r.surge_pct = int(d.surge_pct)
	r.fare_estimate_paise = SaveStore.unpack_int(d.fare_estimate)
	r.fare = FareBreakdown.from_dict(d.fare) if not (d.fare as Dictionary).is_empty() else null
	r.otp = d.otp
	r.otp_tries = int(d.otp_tries)
	r.payment_mode = d.payment_mode
	r.driver_rating = d.driver_rating
	r.passenger_stars = int(d.passenger_stars)
	r.patience_s = d.patience_s
	r.plan_changes = d.plan_changes
	r.chats_said = int(d.chats_said)
	# Saves from before the wishes have none of these.
	if SpecialRides.TABLE.has(d.get("special", "")):
		r.special = d.special
		r.special_paise = SaveStore.unpack_int(d.special_paise)
		r.special_lost = d.special_lost
		r.special_won = d.special_won
	return r


static func _stop_out(s: Dictionary) -> Dictionary:
	if s.is_empty(): return {}
	var p: Vector3 = s.position
	var k: Vector3 = s.kerb
	return {"p": [p.x, p.y, p.z], "k": [k.x, k.y, k.z], "h": s.heading, "n": s.name_key}


static func _stop_in(d: Dictionary) -> Dictionary:
	if d.is_empty(): return {}
	return {"position": Vector3(d.p[0], d.p[1], d.p[2]), "kerb": Vector3(d.k[0], d.k[1], d.k[2]),
		"heading": float(d.h), "name_key": str(d.n)}
