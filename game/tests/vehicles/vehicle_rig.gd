class_name VehicleRig
extends TestCase
## Shared helpers for the vehicle tests. Real scenes on the real test track, no fakes.
const AUTO: String = "res://vehicles/auto_rickshaw.tscn"
const BIKE: String = "res://vehicles/bike.tscn"
const CAR: String = "res://vehicles/car.tscn"
var track: VehicleTestTrack
var car: RideVehicle

func spawn(path: String, at: Transform3D = Transform3D.IDENTITY) -> RideVehicle:
	if track == null:
		track = VehicleTestTrack.new()
		track.with_player = false
		add_child(track)
	if car != null:
		car.free()
	car = (load(path) as PackedScene).instantiate() as RideVehicle
	add_child(car)
	car.teleport(at)
	await ticks(30)
	return car

func at(x: float, z: float, yaw_deg: float = 0.0, y: float = 0.0) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), Vector3(x, y, z))

func say(text: String) -> void:
	print("      [m] ", text)

func kind_name(path: String) -> String:
	return path.get_file().get_basename()

func roll_deg() -> float:
	var b: Basis = car.global_transform.basis
	return rad_to_deg(acos(clampf(b.y.y, -1.0, 1.0)))

## Accelerates in a straight line until the speed is reached.
func reach(kmh: float, max_ticks: int = 1800) -> bool:
	car.input.brake = 0.0
	for i in max_ticks:
		car.input.throttle = 1.0
		await ticks(1)
		if car.speed_mps * 3.6 >= kmh: return true
	return false

## One tick of a cruise controller.
func cruise(kmh: float) -> void:
	var err: float = kmh / 3.6 - car.speed_mps
	car.input.throttle = clampf(0.35 + err * 1.2, 0.0, 1.0)
	car.input.brake = clampf(-err * 0.4 - 0.2, 0.0, 1.0)

## Holds a right-hand circle: steers on the measured path radius. Returns averages of the last ticks.
func circle(kmh: float, radius: float, n: int, settle: int) -> Dictionary:
	var steer: float = 0.0
	var sums := {"lean": 0.0, "speed": 0.0, "yaw": 0.0, "inner": 0.0, "count": 0}
	for i in n:
		cruise(kmh)
		var yaw_rate: float = -car.angular_velocity.y
		var want: float = car.speed_mps / radius
		steer = clampf(steer + (want - yaw_rate) * 0.04, 0.0, 1.0)
		car.input.steer = steer
		await ticks(1)
		if i >= settle:
			sums.lean += car.lean
			sums.speed += car.linear_velocity.length()
			sums.yaw += -car.angular_velocity.y
			sums.count += 1
			if car.wheels.size() == 3: sums.inner += car.wheels[2].load / car.wheels[2].static_load
	var c: float = sums.count
	return {"lean": rad_to_deg(sums.lean / c), "kmh": sums.speed / c * 3.6, "radius": sums.speed / sums.yaw, "inner": sums.inner / c}
