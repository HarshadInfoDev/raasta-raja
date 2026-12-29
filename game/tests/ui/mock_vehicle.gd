class_name UiMockVehicle
extends RideVehicle
## Follows the RideVehicle contract without physics: the test sets position and speed.
func _ready() -> void:
	freeze = true
	set_physics_process(false)
func _integrate_forces(_s: PhysicsDirectBodyState3D) -> void: pass
func teleport(t: Transform3D) -> void: global_transform = t
