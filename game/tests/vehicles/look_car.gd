extends Node3D
## Pictures of the car with people in it. CAR_VIEW: front, rear, drive (first person), side, wheel, inside, door.
const LOOK := {
	"front": [Vector3(2.6, 1.6, -4.6), Vector3(0.0, 0.68, -0.1), 40.0], "rear": [Vector3(-2.9, 1.7, 4.6), Vector3(0.0, 0.70, 0.1), 40.0],
	"side": [Vector3(4.2, 1.35, -0.7), Vector3(0.2, 0.92, -0.05), 26.0], "kerb": [Vector3(-4.2, 1.35, 1.0), Vector3(-0.2, 0.92, 0.45), 26.0],
	"hands": [Vector3(-0.25, 1.35, 0.35), Vector3(0.36, 0.86, -0.35), 62.0], "through": [Vector3(0.5, 1.5, -3.2), Vector3(0.1, 1.0, 0.0), 30.0],
	"grip": [Vector3(0.10, 1.38, -0.02), Vector3(0.36, 0.93, -0.22), 52.0],
	"seats": [Vector3(0.05, 1.30, -0.45), Vector3(-0.05, 0.95, 0.9), 78.0], "door": [Vector3(-4.6, 1.7, 2.6), Vector3(-0.8, 0.8, 0.5), 38.0]}
var car: RideVehicle


func _ready() -> void:
	var view := OS.get_environment("CAR_VIEW") if OS.has_environment("CAR_VIEW") else "front"
	_scenery()
	car = (load("res://vehicles/car.tscn") as PackedScene).instantiate() as RideVehicle
	add_child(car)
	car.teleport(Transform3D.IDENTITY)
	var driver := Person.new()
	add_child(driver)
	driver.setup(1, "driver")
	driver.play("drive_car")
	driver.sit_at(car.mount_point("SeatDriver"))
	driver.set_hand_targets(car.mount_point("HandL"), car.mount_point("HandR"))
	var rider := Person.new()
	add_child(rider)
	rider.setup(4, "passenger", int(OS.get_environment("CAR_LOOK")) if OS.has_environment("CAR_LOOK") else 2)
	rider.play("sit_car")
	rider.sit_at(car.mount_point("SeatPassenger"))
	car.input.steer = float(OS.get_environment("CAR_STEER")) if OS.has_environment("CAR_STEER") else 0.0
	car.input.headlight = OS.has_environment("CAR_LAMPS")
	if view == "door": car.visual.door_goal = 1.0
	if view == "drive":
		driver.visible = false
		var cam := ChaseCamera.new()
		add_child(cam)
		cam.target = car
		cam.mode = ChaseCamera.FIRST_PERSON
		cam.make_current()
		return
	var c := Camera3D.new()
	c.near = 0.05
	c.fov = LOOK[view][2]
	add_child(c)
	c.look_at_from_position(LOOK[view][0], LOOK[view][1])
	c.make_current()


func _scenery() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_horizon_color = Color(0.85, 0.80, 0.72)
	mat.ground_horizon_color = mat.sky_horizon_color
	sky.sky_material = mat
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 145, 0)
	sun.light_energy = 1.4
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.shadow_enabled = true
	add_child(sun)
	var ground := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	ground.add_child(shape)
	var plane := MeshInstance3D.new()
	plane.mesh = PlaneMesh.new()
	(plane.mesh as PlaneMesh).size = Vector2(80, 80)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.32, 0.31, 0.30)
	grey.roughness = 0.95
	plane.material_override = grey
	ground.add_child(plane)
	add_child(ground)
