class_name RideVehicle
extends RigidBody3D
## Raycast-wheel vehicle: spring-damper suspension, slip-curve grip limited by wheel load, geared engine.
## Forces are solved in two substeps inside _integrate_forces. The bike body stays upright on the road and
## its lean is a simulated state shown on the visual; the auto-rickshaw and the car roll for real.

signal collided(strength: float)   ## metres/second of impact
signal bumped(strength: float)     ## metres/second of upward wheel kick
signal teleported

const SUBSTEPS: int = 2
const GROUND_MASK: int = 1 | 2
const RAY_OFFSETS: Array[float] = [0.0, -0.7, 0.7] ## share of wheel radius, so that edges come on gradually
const AIR_DENSITY: float = 1.2
const GRAVITY: Vector3 = Vector3(0.0, -9.81, 0.0) ## solved here together with the springs, not by Jolt

class Wheel:
	var node_name: String
	var front: bool
	var pos: Vector3              ## hub at rest, vehicle space
	var stiffness: float
	var damping: float
	var static_load: float
	var x: float = 0.0            ## compression from full droop, metres
	var x_cast: float = 0.0       ## the same as last measured by the rays
	var load: float = 0.0         ## newtons
	var grounded: bool = false
	var contact: Vector3
	var normal: Vector3 = Vector3.UP
	var skid: float = 0.0         ## 0 gripping, 1 sliding
	var spin: float = 0.0         ## radians turned
	var steer: float = 0.0        ## radians, positive right; the two front wheels of a car differ in a turn
	var mate: int = -1            ## index of the other wheel on the axle, -1 when alone
	var bar: float = 0.0          ## newtons from the anti-roll bar

@export var spec: VehicleSpec
var stalled: bool = false         ## the engine has died after a crash: steering and brakes still work
@export var assist: bool = true   ## auto: tip-over assist. Balance of the bike is always on.

var input: DriverInput = DriverInput.new()

# Read-only for others.
var speed_mps: float = 0.0
var rpm_norm: float = 0.0
var engine_load: float = 0.0
var lean: float = 0.0             ## positive leans right
var steer_angle: float = 0.0      ## positive right
var grip_scale: float = 1.0       ## settable: 1 dry, 0.7 wet
var is_grounded: bool = false
var gear: int = 0                 ## 0-based, -1 reverse
var foot_down: bool = false       ## bike rider has a foot on the road
var tip_warning: float = 0.0      ## 0..1, inner wheel going light (auto: rear one, car: both on that side)
var skid: float = 0.0             ## 0..1, worst wheel
var wheels: Array[Wheel] = []
var visual: VehicleVisual

var _steer: float = 0.0
var _throttle: float = 0.0
var _brake: float = 0.0
var _drive: float = 0.0           ## newtons at the driven wheels
var _rpm: float = 0.0
var _shift_left: float = 0.0
var _shift_lock: float = 0.0
var _reversing: bool = false
var _stop_time: float = 0.0
var _lean_rate: float = 0.0
var _kappa: float = 0.0           ## steered path curvature, positive right
var _rear_from: int = 1           ## index of the first rear wheel
var _ground_up: Vector3 = Vector3.UP
var _prev_v: Vector3 = Vector3.ZERO
var _prev_w: Vector3 = Vector3.ZERO
var _bump_quiet: float = 0.0
var _hit_quiet: float = 0.0
var _touching: bool = false
var _settling: float = 0.0        ## seconds after spawn or teleport without events


func _ready() -> void:
	if spec == null:
		push_error("RideVehicle %s has no spec" % name)
		set_physics_process(false)
		freeze = true
		return
	mass = spec.mass_kg
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = spec.com
	inertia = spec.inertia
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	gravity_scale = 0.0
	angular_damp = 0.05
	can_sleep = false
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 6
	collision_layer = 4
	collision_mask = 1 | 2 | 8
	var slick := PhysicsMaterial.new()
	slick.friction = 0.12
	slick.bounce = 0.0
	physics_material_override = slick
	_build_wheels()
	_build_hull()
	visual = VehicleVisual.new()
	visual.name = "Visual"
	add_child(visual)
	visual.setup(self)
	_reset_state()


func _build_wheels() -> void:
	wheels.clear()
	var half: float = spec.wheelbase_m * 0.5
	if spec.front_track_m > 0.0:
		_add_wheel("WheelFL", true, Vector3(-spec.front_track_m * 0.5, spec.wheel_radius_m, -half))
		_add_wheel("WheelFR", true, Vector3(spec.front_track_m * 0.5, spec.wheel_radius_m, -half))
		_pair_last_two()
	else:
		_add_wheel("WheelF", true, Vector3(0.0, spec.wheel_radius_m, -half))
	_rear_from = wheels.size()
	if spec.rear_track_m > 0.0:
		_add_wheel("WheelRL", false, Vector3(-spec.rear_track_m * 0.5, spec.wheel_radius_m, half))
		_add_wheel("WheelRR", false, Vector3(spec.rear_track_m * 0.5, spec.wheel_radius_m, half))
		_pair_last_two()
	else:
		_add_wheel("WheelR", false, Vector3(0.0, spec.wheel_radius_m, half))


func _pair_last_two() -> void:
	var n: int = wheels.size()
	wheels[n - 2].mate = n - 1
	wheels[n - 1].mate = n - 2


func _add_wheel(node_name: String, front: bool, pos: Vector3) -> void:
	var w := Wheel.new()
	w.node_name = node_name
	w.front = front
	w.pos = pos
	w.static_load = spec.static_load(front)
	w.stiffness = w.static_load / spec.static_deflection_m
	w.damping = 2.0 * spec.damping_ratio * sqrt(w.stiffness * w.static_load / 9.81)
	wheels.append(w)


func _build_hull() -> void:
	## Convex hull with cut corners and raised ends: slides along walls and clears kerbs and breakers.
	var pts := PackedVector3Array()
	var hw: float = spec.hull_half_width_m
	var f: float = -spec.hull_front_m
	var b: float = spec.hull_back_m
	var y0: float = spec.hull_bottom_m
	var y1: float = spec.hull_top_m
	for sx: float in [-1.0, 1.0]:
		for y: float in [y0 + 0.18, y1]:
			pts.append(Vector3(sx * hw * 0.35, y, f))
			pts.append(Vector3(sx * hw, y, f * 0.45))
			pts.append(Vector3(sx * hw, y, b * 0.85))
			pts.append(Vector3(sx * hw * 0.7, y, b))
		pts.append(Vector3(sx * hw * 0.8, y0, f * 0.4))
		pts.append(Vector3(sx * hw * 0.8, y0, b * 0.6))
	var shape := ConvexPolygonShape3D.new()
	shape.points = pts
	shape.margin = 0.02
	var node := CollisionShape3D.new()
	node.name = "Hull"
	node.shape = shape
	add_child(node)


## Puts the vehicle at t (origin on the ground) at a standstill.
func teleport(t: Transform3D) -> void:
	var clean := t.orthonormalized()
	global_transform = clean
	PhysicsServer3D.body_set_state(get_rid(), PhysicsServer3D.BODY_STATE_TRANSFORM, clean)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_reset_state()
	if visual != null: visual.update_visual(0.0)
	if is_inside_tree(): reset_physics_interpolation()
	teleported.emit()


func is_overturned() -> bool:
	return global_transform.basis.y.y < 0.5


## A node of the loaded model by contract name (SeatDriver, HandL...), or null when there is no model.
func mount_point(node_name: String) -> Node3D:
	return visual.find_part(node_name) if visual != null else null


func _reset_state() -> void:
	speed_mps = 0.0
	lean = 0.0
	steer_angle = 0.0
	gear = 0
	engine_load = 0.0
	tip_warning = 0.0
	skid = 0.0
	_steer = 0.0
	_throttle = 0.0
	_brake = 0.0
	_drive = 0.0
	_rpm = spec.idle_rpm
	rpm_norm = _rpm / spec.max_rpm
	_shift_left = 0.0
	_shift_lock = 0.0
	_reversing = false
	_stop_time = 0.0
	_lean_rate = 0.0
	_kappa = 0.0
	_ground_up = Vector3.UP
	_prev_v = Vector3.ZERO
	_prev_w = Vector3.ZERO
	_touching = false
	_settling = 0.3
	for w in wheels:
		w.x = spec.static_deflection_m
		w.x_cast = w.x
		w.load = w.static_load
		w.steer = 0.0
		w.grounded = false


func _physics_process(dt: float) -> void:
	for w in wheels:
		var locked: bool = _brake > 0.9 and w.skid > 0.95
		if not locked:
			w.spin = fposmod(w.spin + speed_mps / spec.wheel_radius_m * dt, TAU)
	visual.update_visual(dt)


func _integrate_forces(state: PhysicsDirectBodyState3D) -> void:
	if spec == null or wheels.is_empty(): return
	var dt: float = state.step
	var xf: Transform3D = state.transform
	var b: Basis = xf.basis
	var up: Vector3 = b.y
	var fwd: Vector3 = -b.z
	var right: Vector3 = b.x
	var v: Vector3 = state.linear_velocity
	var w: Vector3 = state.angular_velocity
	var com: Vector3 = xf * spec.com
	var inv_i: Basis = b * Basis.from_scale(Vector3.ONE / spec.inertia) * b.transposed()
	_settling = maxf(0.0, _settling - dt)

	_report_contacts(state, dt)

	speed_mps = v.dot(fwd)
	_update_controls(dt)
	_update_steering(dt)
	_cast_wheels(state, xf, com, dt)
	_update_engine(dt)

	var h: float = dt / float(SUBSTEPS)
	for step in SUBSTEPS:
		v -= v * minf(0.5 * AIR_DENSITY * spec.drag_area_m2 * v.length() / spec.mass_kg * h, 0.5)
		# Suspension.
		var v0: Vector3 = v
		var w0: Vector3 = w
		v += GRAVITY * h
		for wh in wheels:
			wh.bar = (wh.x - wheels[wh.mate].x) * spec.antiroll_n_per_m if wh.mate >= 0 else 0.0
		for i in wheels.size():
			var wh: Wheel = wheels[i]
			if not wh.grounded:
				wh.load = 0.0
				continue
			var r: Vector3 = wh.contact - com
			var closing: float = -(v0 + w0.cross(r)).dot(wh.normal)
			wh.x += closing * h
			var force: float = wh.stiffness * wh.x + wh.damping * closing
			var stop: float = wh.x - (spec.static_deflection_m + spec.travel_up_m * 0.6)
			if stop > 0.0: force += stop * wh.stiffness * 5.0
			force += wh.bar
			wh.load = clampf(force, 0.0, wh.static_load * spec.max_load_factor) if wh.x > 0.0 else 0.0
			var j: Vector3 = wh.normal * wh.load * h
			v += j / spec.mass_kg
			w += inv_i * r.cross(j)
		# Tyres.
		var load_sum: float = 0.0
		var driven_sum: float = 0.0
		for wh in wheels:
			load_sum += wh.load
			if wh.front == spec.front_drive: driven_sum += wh.load
		var v1: Vector3 = v
		var w1: Vector3 = w
		for i in wheels.size():
			var wh: Wheel = wheels[i]
			# Both wheels of an axle answer the same motion, so neither side is favoured.
			if i == 0 or i == _rear_from:
				v1 = v
				w1 = w
			var relax: float = 0.5 if wh.mate >= 0 else 1.0
			var solo_front: bool = wh.front and wh.mate < 0
			if wh.load <= 0.0: continue
			var dir: Vector3 = fwd
			if wh.front: dir = fwd * cos(wh.steer) + right * sin(wh.steer)
			dir = (dir - wh.normal * dir.dot(wh.normal)).normalized()
			var side: Vector3 = dir.cross(wh.normal)
			var arm: Vector3 = wh.contact - com
			var height: Vector3 = up * arm.dot(up)
			var arm_x: Vector3 = arm - height * (1.0 - spec.pitch_influence)
			var arm_y: Vector3 = arm - height * (1.0 - spec.roll_influence)
			var limit: float = spec.mu * grip_scale * wh.load * h
			# Side force: slip curve at speed, plain static friction near standstill.
			var vp: Vector3 = v1 + w1.cross(arm_y)
			var v_side: float = vp.dot(side)
			var v_long: float = vp.dot(dir)
			var slip: float = atan2(absf(v_side), maxf(absf(v_long), 1.5)) / deg_to_rad(spec.slip_peak_deg)
			var curve: float = 2.0 * slip / (1.0 + slip * slip)
			if slip > 1.0: curve = maxf(curve, spec.slide_grip)
			curve = lerpf(1.0, curve, smoothstep(0.5, 2.5, absf(v_long)))
			var j_side: float = clampf(-v_side * relax * _eff_mass(arm_y, side, inv_i), -limit * curve * 0.92, limit * curve * 0.92)
			v += side * j_side / spec.mass_kg
			w += inv_i * arm_y.cross(side * j_side)
			# Drive, brake and rolling loss share what is left of the friction circle.
			var room: float = sqrt(maxf(limit * limit - j_side * j_side, 0.0))
			var share: float = wh.load / load_sum
			var j_drive: float = 0.0
			var j_brake: float = _brake_force() * share * h + spec.rolling_resistance * wh.load * h
			if wh.front == spec.front_drive:
				j_drive = _drive * wh.load / driven_sum * h
				if _drive == 0.0:
					j_brake += spec.engine_brake_mps2 * spec.mass_kg * wh.load / driven_sum * h * clampf(absf(speed_mps) / 6.0, 0.3, 1.0)
			var m_eff: float = _eff_mass(arm_x, dir, inv_i)
			v_long = ((v if solo_front else v1) + (w if solo_front else w1).cross(arm_x)).dot(dir) + j_drive / m_eff
			if _drive > 0.0 and v_long < 0.0 or _drive < 0.0 and v_long > 0.0:
				j_brake += spec.brake_mps2 * spec.mass_kg * share * h # no rolling back on a hill start
			var want: float = j_drive + clampf(-v_long * relax * m_eff, -j_brake, j_brake)
			var j_long: float = clampf(want, -room, room)
			v += dir * j_long / spec.mass_kg
			w += inv_i * arm_x.cross(dir * j_long)
			wh.skid = maxf(smoothstep(1.2, 3.0, slip) * smoothstep(1.0, 3.0, absf(speed_mps)),
				1.0 if absf(want) > room * 1.05 and absf(speed_mps) > 1.0 else 0.0)
		w = _apply_assists(w, up, fwd, h)

	# Parked: static friction leaves no creep. A real push is faster than this and still moves it.
	if _holding() and is_grounded and _ground_up.y > 0.8:
		var creep: Vector3 = v - _ground_up * v.dot(_ground_up)
		if creep.length() < 0.03: v -= creep
	state.linear_velocity = v
	state.angular_velocity = w
	_prev_v = v
	_prev_w = w
	_after_step(up, right, dt)


func _eff_mass(arm: Vector3, dir: Vector3, inv_i: Basis) -> float:
	return 1.0 / (1.0 / spec.mass_kg + (inv_i * arm.cross(dir)).cross(arm).dot(dir))


func _brake_force() -> float:
	var f: float = _brake * spec.brake_mps2 * spec.mass_kg
	if _holding(): f = maxf(f, spec.hold_mps2 * spec.mass_kg)
	return f


func _holding() -> bool:
	return absf(speed_mps) < 0.45 and _drive == 0.0


# --- Controls -------------------------------------------------------------------------------------

func _update_controls(dt: float) -> void:
	var gas: float = clampf(input.throttle, 0.0, 1.0)
	var stop: float = clampf(input.brake, 0.0, 1.0)
	if stop > 0.05 or stalled: gas = 0.0
	if absf(speed_mps) < 0.4 and stop > 0.3: _stop_time += dt
	elif absf(speed_mps) >= 0.4: _stop_time = 0.0
	if stop <= 0.05: _stop_time = 0.0
	if not _reversing and _stop_time > 0.3: _reversing = true
	if _reversing and (speed_mps > 0.8 or (gas > 0.0 and speed_mps > -0.3)): _reversing = false
	if _reversing:
		var swap: float = gas
		gas = stop
		stop = swap
		if stop > 0.05: gas = 0.0
	_throttle = move_toward(_throttle, gas, (spec.throttle_rate if gas > _throttle else 16.0) * dt)
	_brake = move_toward(_brake, stop, (spec.brake_rate if stop > _brake else 16.0) * dt)


func _update_steering(dt: float) -> void:
	var v: float = absf(speed_mps)
	var pace: float = clampf(v / (spec.top_speed_kmh / 3.6), 0.0, 1.0)
	var target: float = clampf(input.steer, -1.0, 1.0)
	var rate: float = lerpf(spec.steer_rate_low, spec.steer_rate_high, sqrt(pace))
	if absf(target) < absf(_steer) or target * _steer < 0.0: rate *= spec.steer_return_gain
	_steer = move_toward(_steer, target, rate * dt)
	var shaped: float = lerpf(_steer, _steer * _steer * _steer, spec.steer_expo)

	# Full stick means the tightest turn the vehicle can hold at this speed.
	var g_limit: float = spec.lateral_g_free
	if assist or spec.kind == VehicleSpec.Kind.BIKE: g_limit = spec.lateral_g_assist
	g_limit = minf(g_limit, spec.mu * grip_scale * 0.88)
	var k_geo: float = 1.0 / spec.min_radius()
	var k_grip: float = g_limit * 9.81 / maxf(v * v, 0.01)
	var k_max: float = pow(pow(k_geo, -4.0) + pow(k_grip, -4.0), -0.25)
	var k_want: float = shaped * k_max

	if spec.kind == VehicleSpec.Kind.BIKE:
		# The rider leans first and the path follows the lean; near walking pace the bars steer directly.
		var moving: float = smoothstep(1.2, 3.2, v) if speed_mps > 0.0 else 0.0
		foot_down = v < spec.foot_down_kmh / 3.6
		var rest: float = -deg_to_rad(spec.foot_lean_deg) * (1.0 - smoothstep(0.2, 1.6, v))
		var limit: float = deg_to_rad(spec.max_lean_deg)
		var target_lean: float = clampf(atan(v * v * k_want / 9.81), -limit, limit) * moving + rest
		var f: float = spec.lean_frequency
		_lean_rate += (f * f * (target_lean - lean) - 2.0 * f * _lean_rate) * dt
		_lean_rate = clampf(_lean_rate, -spec.lean_rate_max, spec.lean_rate_max)
		lean += _lean_rate * dt
		var k_lean: float = clampf(9.81 * tan(lean) / maxf(v * v, 1.0), -k_geo, k_geo)
		# A share of direct bar steering makes the first tenth of a second answer the thumb.
		var by_lean: float = smoothstep(2.2, 5.0, v) * (1.0 - spec.direct_steer)
		_kappa = lerpf(k_want, k_lean, by_lean if speed_mps > 0.0 else 0.0)
	else:
		_kappa = k_want
	steer_angle = atan(spec.wheelbase_m * _kappa)
	for wh in wheels:
		# Every front wheel points along its own circle, so that tight turns do not scrub.
		if wh.front: wh.steer = steer_angle if wh.mate < 0 else atan(spec.wheelbase_m * _kappa / (1.0 - _kappa * wh.pos.x))


func _update_engine(dt: float) -> void:
	_shift_left = maxf(0.0, _shift_left - dt)
	_shift_lock = maxf(0.0, _shift_lock - dt)
	var gears: PackedFloat32Array = spec.gear_ratios
	var wheel_rpm: float = absf(speed_mps) / spec.wheel_radius_m * 60.0 / TAU
	if _reversing:
		gear = -1
		var room: float = clampf((spec.reverse_kmh / 3.6 + speed_mps) / 0.6, 0.0, 1.0)
		_drive = -_throttle * spec.reverse_accel * spec.mass_kg * room
	else:
		if gear < 0: gear = 0
		var ratio: float = gears[gear]
		var share: float = wheel_rpm * ratio / spec.max_rpm
		if _shift_lock <= 0.0 and is_grounded:
			var up_at: float = lerpf(spec.shift_up_easy, spec.shift_up, _throttle)
			if share > up_at and gear < gears.size() - 1:
				_shift_to(gear + 1)
			elif gear > 0 and share < spec.shift_down and wheel_rpm * gears[gear - 1] / spec.max_rpm < up_at * 0.92:
				_shift_to(gear - 1)
		ratio = gears[gear]
		var rpm: float = maxf(wheel_rpm * ratio, lerpf(spec.idle_rpm, spec.clutch_rpm, _throttle))
		var force: float = spec.torque_at(rpm) * _throttle * ratio * spec.driveline_efficiency / spec.wheel_radius_m
		if _shift_left > 0.0: force *= 0.35
		_drive = force
	if _throttle < 0.01: _drive = 0.0
	var show_ratio: float = gears[maxi(gear, 0)]
	var target_rpm: float = clampf(maxf(wheel_rpm * show_ratio, lerpf(spec.idle_rpm, spec.clutch_rpm, _throttle)), 0.0, spec.max_rpm)
	_rpm = lerpf(_rpm, target_rpm, 1.0 - exp(-14.0 * dt))
	rpm_norm = _rpm / spec.max_rpm
	engine_load = lerpf(engine_load, _throttle * (0.4 if _shift_left > 0.0 else 1.0), 1.0 - exp(-18.0 * dt))


func _shift_to(g: int) -> void:
	gear = g
	_shift_left = spec.shift_time_s
	_shift_lock = 0.45


# --- Road contact ---------------------------------------------------------------------------------

func _cast_wheels(state: PhysicsDirectBodyState3D, xf: Transform3D, com: Vector3, dt: float) -> void:
	var space: PhysicsDirectSpaceState3D = state.get_space_state()
	var up: Vector3 = xf.basis.y
	var radius: float = spec.wheel_radius_m
	var top: float = radius * 2.0 + spec.travel_up_m + 0.3
	var kick: float = 0.0
	var normals: Vector3 = Vector3.ZERO
	var count: int = 0
	_bump_quiet = maxf(0.0, _bump_quiet - dt)
	for wh in wheels:
		var roll_dir: Vector3 = -xf.basis.z
		if wh.front: roll_dir = roll_dir.rotated(up, -wh.steer)
		var base: Vector3 = xf * Vector3(wh.pos.x, 0.0, wh.pos.z)
		var best: float = -1.0
		for share in RAY_OFFSETS:
			var from: Vector3 = base + roll_dir * (share * radius) + up * top
			var q := PhysicsRayQueryParameters3D.create(from, from - up * (top + 0.4), GROUND_MASK, [get_rid()])
			var hit: Dictionary = space.intersect_ray(q)
			if hit.is_empty(): continue
			var n: Vector3 = hit.normal
			if n.dot(up) < 0.4: continue
			var hub: float = top - from.distance_to(hit.position) + radius * sqrt(1.0 - share * share)
			var x: float = hub - radius + spec.static_deflection_m
			if x > best:
				best = x
				wh.contact = hit.position
				wh.normal = n
		var was: bool = wh.grounded
		wh.grounded = best > 0.0
		if wh.grounded:
			best = minf(best, spec.static_deflection_m + spec.travel_up_m * 1.5)
			var vp: Vector3 = _prev_v + _prev_w.cross(base - com)
			# Speed at which the road itself rises under the wheel; zero on any even surface, also when diving.
			if was: kick = maxf(kick, (best - wh.x_cast) / dt + vp.dot(_ground_up))
			else: kick = maxf(kick, -vp.dot(wh.normal) - 0.8)
			normals += wh.normal
			count += 1
		wh.x = best if wh.grounded else 0.0
		wh.x_cast = wh.x
		if not wh.grounded: wh.skid = 0.0
	is_grounded = count >= mini(2, wheels.size())
	var target_up: Vector3 = normals.normalized() if count > 0 else Vector3.UP
	_ground_up = _ground_up.lerp(target_up, 1.0 - exp(-12.0 * dt)).normalized()
	if kick > spec.bump_threshold and _bump_quiet <= 0.0 and _settling <= 0.0:
		_bump_quiet = 0.18
		bumped.emit(kick)


func _report_contacts(state: PhysicsDirectBodyState3D, dt: float) -> void:
	_hit_quiet = maxf(0.0, _hit_quiet - dt)
	var worst: float = 0.0
	for i in state.get_contact_count():
		var n: Vector3 = state.get_contact_local_normal(i)
		var closing: float = -(_prev_v - state.get_contact_collider_velocity_at_position(i)).dot(n)
		worst = maxf(worst, closing)
	if worst > spec.collision_threshold and _hit_quiet <= 0.0 and _settling <= 0.0:
		_hit_quiet = 0.25
		collided.emit(worst)


# --- Assists --------------------------------------------------------------------------------------

func _apply_assists(w: Vector3, up: Vector3, fwd: Vector3, h: float) -> Vector3:
	var right: Vector3 = fwd.cross(up)
	# Yaw follows the steered path; weaker when grip is low, off in the air.
	if is_grounded:
		var want: float = -speed_mps * _kappa
		var err: float = want - w.dot(up)
		var cap: float = spec.yaw_assist_max * grip_scale * h
		w += up * clampf(err * spec.yaw_assist_rate * h, -cap, cap)
	else:
		w -= up * w.dot(up) * minf(1.5 * h, 1.0)
	var roll: float = _roll_of(up, right)
	var roll_rate: float = w.dot(fwd)  # about forward: positive drops the right side
	if spec.kind == VehicleSpec.Kind.BIKE:
		w += fwd * clampf(-roll * 12.0 - roll_rate, -80.0 * h, 80.0 * h)
	elif assist:
		var start: float = deg_to_rad(spec.tip_assist_start_deg)
		if absf(roll) > start:
			var over: float = roll - signf(roll) * start
			var want_rate: float = clampf(-over * spec.tip_assist_rate, -3.0, 3.0)
			if roll_rate * signf(roll) > want_rate * signf(roll):
				var cap_r: float = spec.tip_assist_max * h
				w += fwd * clampf(want_rate - roll_rate, -cap_r, cap_r)
	if not is_grounded and (assist or spec.kind == VehicleSpec.Kind.BIKE):
		# Keep the nose near level in the air so that it lands on its wheels.
		var pitch: float = asin(clampf(fwd.dot(_ground_up), -1.0, 1.0))
		w += right * clampf(-pitch * 3.0 - w.dot(right), -8.0 * h, 8.0 * h)
	return w


func _roll_of(up: Vector3, right: Vector3) -> float:
	## Positive when the right side is down, measured against the road. Goes past 90 degrees when overturned.
	return atan2(-right.dot(_ground_up), up.dot(_ground_up))


func _after_step(up: Vector3, right: Vector3, dt: float) -> void:
	skid = 0.0
	for wh in wheels: skid = maxf(skid, wh.skid)
	if spec.kind != VehicleSpec.Kind.BIKE:
		lean = _roll_of(up, right)
		var light: float = minf(wheels[_rear_from].load, wheels[_rear_from + 1].load) / wheels[_rear_from].static_load
		if _rear_from == 2: # a light rear wheel is normal on a front-driven car, both on one side are not
			light = minf(wheels[0].load + wheels[2].load, wheels[1].load + wheels[3].load) / (wheels[0].static_load + wheels[2].static_load)
		var warn: float = (1.0 - smoothstep(0.05, 0.45, light)) if absf(speed_mps) > 2.0 else 0.0
		tip_warning = lerpf(tip_warning, warn, 1.0 - exp(-10.0 * dt))
