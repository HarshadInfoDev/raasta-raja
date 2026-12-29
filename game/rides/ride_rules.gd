class_name RideRules
extends Resource
## Every tuning number of the ride loop. All are start values, to be tuned by playing.

@export_group("Offers")
@export var offer_wait_min_s: float = 3.0
@export var offer_wait_max_s: float = 9.0
@export var offer_timeout_s: float = 15.0
@export var pickup_min_m: float = 80.0
@export var pickup_max_m: float = 500.0
@export var drop_min_m: float = 500.0
@export var drop_max_m: float = 2200.0
## Shortest road distance that still counts as a ride.
@export var ride_floor_m: float = 60.0
## Surge choices in percent; repeats set the odds. The mean is 110.
@export var surge_choices: PackedInt32Array = [100, 100, 100, 100, 110, 110, 120, 120, 120, 120]

@export_group("Stops")
@export var arrive_radius_m: float = 9.0
@export var arrive_speed_kmh: float = 3.0
## Height difference allowed, so a flyover above the stop does not count.
@export var arrive_height_m: float = 4.0
## Driving further than this from a waiting passenger sends the ride back to TO_PICKUP.
@export var leave_radius_m: float = 14.0

@export_group("Passenger")
## Time to notice the vehicle and step up. The walk to the seat belongs to BOARDING.
@export var notice_min_s: float = 1.5
@export var notice_max_s: float = 3.0
@export var patience_base_s: float = 180.0
## Patience also grows with the estimated time to the pickup, times this.
@export var patience_eta_factor: float = 3.0
@export var cancel_chance: float = 0.05
@export var cancel_min_s: float = 12.0
@export var cancel_max_s: float = 50.0
@export var wrong_pin_chance: float = 0.12
@export var wrong_pin_min_m: float = 30.0
@export var wrong_pin_max_m: float = 120.0
@export var wrong_pin_patience_s: float = 90.0
@export var cash_chance: float = 0.45
@export var complaint_gap_s: float = 14.0
## Weaker bumps lower the score without a comment.
@export var complaint_bump_mps: float = 1.2

@export_group("Time-outs")
@export var otp_timeout_s: float = 120.0
## Only a safety net: the scene normally calls boarding_finished() first.
@export var boarding_timeout_s: float = 30.0
@export var driving_timeout_min_s: float = 900.0
@export var driving_timeout_factor: float = 5.0
@export var arrived_s: float = 3.0
@export var payment_timeout_s: float = 60.0
@export var rating_timeout_s: float = 60.0
@export var autosave_s: float = 10.0
## A saved vehicle position further than this from any road is not reused.
@export var resume_road_m: float = 20.0

@export_group("Estimates")
## Average moving speed used for time estimates, km/h (GAME_DESIGN.md, pace check).
@export var average_kmh: Dictionary = {"bike": 26.0, "auto": 22.0, "car": 22.0}
@export var estimate_extra_s: float = 15.0
## The meter stops counting time here, so idling cannot farm money.
@export var billed_time_cap: float = 1.5

@export_group("Rating")
## Percent weights: safety, smoothness, time, route, cleanliness. Each row adds up to 100.
@export var rating_weights: Dictionary = {
	"calm": PackedInt32Array([35, 25, 20, 10, 10]),
	"talkative": PackedInt32Array([35, 25, 15, 10, 15]),
	"student": PackedInt32Array([35, 20, 25, 15, 5]),
	"hurry": PackedInt32Array([30, 15, 40, 10, 5]),
	"family": PackedInt32Array([35, 40, 10, 5, 10]),
}
@export var comfort_accel: float = 2.6
@export var dirt_per_km: float = 0.012
@export var dirt_per_bump: float = 0.008

@export_group("Memos")
## Fines in paise. An average auto ride earns about 6000.
@export var fines_paise: Dictionary = {"signal": 5000, "wrong_side": 4000, "speeding": 3000}
## The light must have been red for this long when the nose passes the line.
@export var red_grace_s: float = 0.35
## The middle of the vehicle has to be this far inside the junction before it counts as crossing.
@export var crossing_depth_m: float = 1.0
## No signal memo within this distance of the last one: one crossing, one memo.
@export var same_crossing_m: float = 35.0
## After a collision the driver is not blamed for where the vehicle went.
@export var pushed_s: float = 2.0
@export var wrong_side_s: float = 3.0
@export var speeding_s: float = 2.5
## Well over the limit: more than both of these.
@export var speeding_factor: float = 1.35
@export var speeding_extra_mps: float = 3.3
## Wrong side and speeding wait this long after any memo, and longer after one of their own kind.
@export var memo_gap_s: float = 5.0
@export var same_kind_gap_s: float = 25.0

@export_group("Tips, in whole rupees")
@export var tips_great: PackedInt32Array = [0, 5, 5, 10]
@export var tips_good: PackedInt32Array = [0, 0, 5]


func estimate_s(kind: String, metres: float) -> float:
	return metres / (float(average_kmh[kind]) / 3.6) + estimate_extra_s
