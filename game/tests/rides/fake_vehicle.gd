extends Node3D
## Stands in for RideVehicle: the contract's fields and signals, moved by a simple autopilot.
signal collided(strength: float)
signal bumped(strength: float)

class FakeSpec:
	var id: String = "auto_rickshaw"
	var max_rpm: float = 6200.0
	var idle_rpm: float = 1100.0
	var hull_front_m: float = 1.28

var spec := FakeSpec.new()
var input := DriverInput.new()
var speed_mps: float = 0.0
var rpm_norm: float = 0.0
var engine_load: float = 0.0
var is_grounded: bool = true
var teleports: int = 0


func teleport(t: Transform3D) -> void:
	global_transform = t
	speed_mps = 0.0
	teleports += 1


## Drives along X, then along Z, and stops on the goal. Returns true when standing there.
func drive_to(goal: Vector3, top_mps: float, dt: float) -> bool:
	var d := goal - global_position
	d.y = 0.0
	var left: float = absf(d.x) + absf(d.z)
	if left < 0.5:
		speed_mps = 0.0
		return true
	var dir := Vector3(signf(d.x), 0, 0) if absf(d.x) > 0.2 else Vector3(0, 0, signf(d.z))
	var want: float = minf(top_mps, sqrt(2.0 * 1.8 * left))
	speed_mps = move_toward(speed_mps, want, 2.0 * dt) if want > speed_mps else want
	var leg: float = absf(d.x) if absf(d.x) > 0.2 else absf(d.z)
	global_position += dir * minf(speed_mps * dt, leg)
	rotation.y = atan2(-dir.x, -dir.z)
	return false
