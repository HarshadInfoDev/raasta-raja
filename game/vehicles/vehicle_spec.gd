class_name VehicleSpec
extends Resource
## Every tuning number of one vehicle. RideVehicle holds the logic, this holds the feel.

enum Kind { AUTO, BIKE, CAR }

@export var id: String = "auto_rickshaw"
@export var kind: Kind = Kind.AUTO
@export_file("*.glb") var model_path: String = ""

@export_group("Body")
@export var mass_kg: float = 420.0                       ## with driver
@export var wheelbase_m: float = 2.0
@export var rear_track_m: float = 1.15                   ## 0 for a bike
@export var front_track_m: float = 0.0                   ## 0 = one front wheel
@export var wheel_radius_m: float = 0.23
@export var com: Vector3 = Vector3(0.0, 0.62, 0.3)       ## origin = ground, wheelbase centre
@export var inertia: Vector3 = Vector3(280.0, 260.0, 140.0) ## pitch, yaw, roll (kg m2)
@export var hull_half_width_m: float = 0.62
@export var hull_front_m: float = 1.28
@export var hull_back_m: float = 1.30
@export var hull_bottom_m: float = 0.20
@export var hull_top_m: float = 1.70

@export_group("Suspension")
@export var static_deflection_m: float = 0.05            ## sag at rest, sets spring rate
@export var travel_up_m: float = 0.08
@export var damping_ratio: float = 0.55
@export var antiroll_n_per_m: float = 6000.0             ## bar on every axle with two wheels
@export_range(0.0, 1.0) var roll_influence: float = 1.0  ## 0 = tyre side force never rolls the body
@export_range(0.0, 1.0) var pitch_influence: float = 1.0
@export var max_load_factor: float = 5.0                 ## spring force cap, times static load

@export_group("Grip")
@export var mu: float = 0.95
@export var slip_peak_deg: float = 6.5                   ## slip angle at peak grip
@export var slide_grip: float = 0.85                     ## share of the peak left when fully sliding
@export var yaw_assist_rate: float = 5.0                 ## 1/s pull of yaw rate to the steered path
@export var yaw_assist_max: float = 6.0                  ## rad/s2

@export_group("Steering")
@export var max_steer_deg: float = 42.0
@export var steer_rate_low: float = 7.0                  ## full stick per second, walking pace
@export var steer_rate_high: float = 3.6                 ## same at top speed
@export var steer_return_gain: float = 1.5
@export var steer_expo: float = 0.25                     ## 0 linear, 1 cubic
@export var hand_ratio: float = 1.0                      ## turn of the bars or steering wheel per turn of the road wheels, looks only
@export var lateral_g_assist: float = 0.50               ## full stick lateral g, assist on
@export var lateral_g_free: float = 0.80                 ## full stick lateral g, assist off

@export_group("Engine")
@export var electric: bool = false                       ## a battery instead of a tank: other words, and it is silent at rest
@export var peak_torque_nm: float = 15.0
@export var torque_curve: PackedFloat32Array = PackedFloat32Array([0.7, 0.85, 0.95, 1.0, 0.95, 0.75, 0.0]) ## over rpm 0..max
@export var idle_rpm: float = 1100.0
@export var clutch_rpm: float = 2700.0                   ## held while the clutch slips at launch
@export var max_rpm: float = 6200.0
@export var gear_ratios: PackedFloat32Array = PackedFloat32Array([30.0, 17.5, 11.5, 8.5]) ## engine turns per wheel turn
@export var driveline_efficiency: float = 0.9
@export var front_drive: bool = false                    ## engine drives and brakes the front wheels
@export var shift_up: float = 0.86                       ## rpm share, full throttle
@export var shift_up_easy: float = 0.60                  ## rpm share, light throttle
@export var shift_down: float = 0.40
@export var shift_time_s: float = 0.14
@export var throttle_rate: float = 9.0                   ## full travel per second
@export var engine_brake_mps2: float = 0.7
@export var reverse_kmh: float = 9.0
@export var reverse_accel: float = 1.6
@export var top_speed_kmh: float = 55.0

@export_group("Resistance and brakes")
@export var brake_mps2: float = 7.0
@export var brake_rate: float = 10.0                     ## full travel per second
@export var hold_mps2: float = 6.0                       ## automatic hold when stopped
@export var drag_area_m2: float = 1.9
@export var rolling_resistance: float = 0.015

@export_group("Balance")
@export var max_lean_deg: float = 42.0                   ## bike
@export var lean_frequency: float = 10.5                 ## rad/s, bike lean response
@export_range(0.0, 1.0) var direct_steer: float = 0.3    ## bike: share of the path that does not wait for the lean
@export var lean_rate_max: float = 2.8                   ## rad/s
@export var foot_down_kmh: float = 8.0
@export var foot_lean_deg: float = 3.5                   ## rests on the left foot
@export var tip_assist_start_deg: float = 6.5            ## auto: roll where the assist takes over
@export var tip_assist_rate: float = 9.0                 ## 1/s
@export var tip_assist_max: float = 40.0                 ## rad/s2

@export_group("Events")
@export var bump_threshold: float = 0.35                 ## m/s of wheel kick
@export var collision_threshold: float = 0.6             ## m/s

@export_group("Lamps and eyes")
@export var headlight_pos: Vector3 = Vector3(0.0, 0.80, -1.24)
@export var indicator_front: Vector3 = Vector3(0.45, 0.80, -1.10) ## right side, mirrored for left
@export var indicator_rear: Vector3 = Vector3(0.43, 0.61, 1.39)
@export var reverse_lamp: Vector3 = Vector3(0.43, 0.56, 1.39) ## right side, mirrored; zero = none fitted
@export var charm_pos: Vector3 = Vector3(0.24, 1.53, -0.66) ## top of the windscreen, inside; the bike has none
@export var headlight_spread_m: float = 0.0              ## 0 = one lamp, else the distance between two
@export var eye: Vector3 = Vector3(0.0, 1.38, -0.25)
@export var eye_down_deg: float = 4.0                    ## first-person view below the horizon
@export var cockpit_eye: Vector3 = Vector3(0.0, 1.40, 0.16)   ## further back: dashboard, steering and windscreen frame in view
@export var cockpit_down_deg: float = 8.0
@export var bonnet_eye: Vector3 = Vector3(0.0, 1.05, -1.30)   ## in front of the windscreen, over the nose
@export var bonnet_down_deg: float = 4.0
@export var camera_distance: float = 4.6
@export var camera_height: float = 2.2


func static_load(front: bool) -> float:
	## Newtons on one wheel at rest.
	var rear_share: float = 0.5 + com.z / wheelbase_m
	var w: float = mass_kg * 9.81
	if front: return w * (1.0 - rear_share) / (2.0 if front_track_m > 0.0 else 1.0)
	return w * rear_share / (2.0 if rear_track_m > 0.0 else 1.0)


func torque_at(rpm: float) -> float:
	## Full-throttle torque in Nm.
	var x: float = clampf(rpm / max_rpm, 0.0, 1.0) * float(torque_curve.size() - 1)
	var i: int = mini(int(x), torque_curve.size() - 2)
	return peak_torque_nm * lerpf(torque_curve[i], torque_curve[i + 1], x - float(i))


func min_radius() -> float:
	return wheelbase_m / tan(deg_to_rad(max_steer_deg))
