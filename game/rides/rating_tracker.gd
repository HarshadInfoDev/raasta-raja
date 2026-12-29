class_name RatingTracker
extends RefCounted
## Watches one trip and turns it into five scores (0 to 1) and a star rating.

const SPEED_MARGIN_MPS: float = 2.0
const FILTER_S: float = 0.25

var time_s: float = 0.0
var distance_m: float = 0.0
var collisions: int = 0
var bumps: int = 0

var _rules: RideRules
var _estimate_s: float = 1.0
var _route_m: float = 1.0
var _dirt: float = 0.0
var _crash_cost: float = 0.0
var _bump_cost: float = 0.0
var _harsh: float = 0.0        ## m/s of speed change beyond the comfort limit
var _speeding_s: float = 0.0
var _wrong_side_s: float = 0.0
var _have_last: bool = false
var _last_speed: float = 0.0
var _last_heading: float = 0.0
var _accel: float = 0.0
var _lateral: float = 0.0


func begin(rules: RideRules, estimate_s: float, route_m: float, dirt: float) -> void:
	_rules = rules
	_estimate_s = maxf(estimate_s, 1.0)
	_route_m = maxf(route_m, 1.0)
	_dirt = dirt


## Heading in radians. limit_mps <= 0 means unknown.
func tick(dt: float, speed_mps: float, heading: float, limit_mps: float, wrong_side: bool) -> void:
	time_s += dt
	distance_m += absf(speed_mps) * dt
	if _have_last:
		var blend: float = 1.0 - exp(-dt / FILTER_S)
		_accel = lerpf(_accel, (speed_mps - _last_speed) / dt, blend)
		_lateral = lerpf(_lateral, speed_mps * angle_difference(_last_heading, heading) / dt, blend)
		_harsh += maxf(0.0, sqrt(_accel * _accel + _lateral * _lateral) - _rules.comfort_accel) * dt
	_have_last = true
	_last_speed = speed_mps
	_last_heading = heading
	if limit_mps > 0.0 and absf(speed_mps) > limit_mps + SPEED_MARGIN_MPS: _speeding_s += dt
	if wrong_side: _wrong_side_s += dt


## Call after a teleport or a resume, so the jump is not read as harsh driving.
func reset_motion() -> void:
	_have_last = false
	_accel = 0.0
	_lateral = 0.0


func add_collision(strength_mps: float) -> void:
	collisions += 1
	_crash_cost += clampf(0.06 + strength_mps * 0.07, 0.08, 0.6)
	_bump_cost += clampf(strength_mps * 0.05, 0.03, 0.3)


func add_bump(strength_mps: float) -> void:
	bumps += 1
	_bump_cost += clampf(strength_mps * 0.03, 0.01, 0.12)


func safety() -> float:
	var t: float = maxf(time_s, 1.0)
	return clampf(1.0 - _crash_cost - 0.8 * _speeding_s / t - 1.5 * _wrong_side_s / t, 0.0, 1.0)


func smoothness() -> float:
	# Harshness is judged per minute, so a long trip is not punished for being long.
	var per_min: float = _harsh / maxf(time_s / 60.0, 0.5)
	return clampf(1.0 - per_min / 12.0 - _bump_cost, 0.0, 1.0)


func punctuality() -> float:
	return clampf(1.0 - (time_s / _estimate_s - 1.15) / 1.1, 0.0, 1.0)


func route() -> float:
	return clampf(1.0 - (distance_m / _route_m - 1.15) / 0.85, 0.0, 1.0)


func cleanliness() -> float:
	return clampf(1.0 - _dirt, 0.0, 1.0)


## 1.0 to 5.0 in steps of 0.1, weighted by the passenger's mood.
func stars(mood: String) -> float:
	var w: PackedInt32Array = _rules.rating_weights[mood]
	var sum: float = w[0] * safety() + w[1] * smoothness() + w[2] * punctuality() + w[3] * route() + w[4] * cleanliness()
	return roundi(10.0 + 40.0 * sum / 100.0) / 10.0


func to_dict() -> Dictionary:
	return {"time_s": time_s, "distance_m": distance_m, "collisions": collisions, "bumps": bumps,
		"crash": _crash_cost, "bump": _bump_cost, "harsh": _harsh, "speeding": _speeding_s,
		"wrong_side": _wrong_side_s, "dirt": _dirt}


## Call after begin().
func restore(d: Dictionary) -> void:
	time_s = d.time_s
	distance_m = d.distance_m
	collisions = int(d.collisions)
	bumps = int(d.bumps)
	_crash_cost = d.crash
	_bump_cost = d.bump
	_harsh = d.harsh
	_speeding_s = d.speeding
	_wrong_side_s = d.wrong_side
	_dirt = d.dirt
	reset_motion()
