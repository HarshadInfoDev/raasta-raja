class_name MotionBlur
extends MeshInstance3D
## Full-screen quad that blurs the distance while driving fast. Add as a child of the camera.
## Costs nothing while hidden: it hides itself below START_KMH and when switched off.

const START_KMH := 28.0
const FULL_KMH := 50.0
const SHUTTER := 0.55  ## share of a frame the virtual shutter stays open

var enabled := true
var _camera: Camera3D
var _vehicle: RideVehicle
var _before := Projection.IDENTITY
var _have_before := false
var _mat: ShaderMaterial

func bind(camera: Camera3D, vehicle: RideVehicle) -> void:
	_camera = camera
	_vehicle = vehicle
	vehicle.teleported.connect(func() -> void: _have_before = false)

func _init() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(2.0, 2.0)
	quad.flip_faces = true
	mesh = quad
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://core/motion_blur.gdshader")
	_mat.render_priority = 100
	material_override = _mat
	extra_cull_margin = 16384.0
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false
	process_priority = 1000  # after the camera has moved

static func amount(speed_mps: float) -> float:
	return smoothstep(START_KMH, FULL_KMH, absf(speed_mps) * 3.6)

func _process(_dt: float) -> void:
	if _camera == null or not is_instance_valid(_vehicle): return
	var a := amount(_vehicle.speed_mps) if enabled else 0.0
	var view_to_world := _camera.get_global_transform_interpolated()
	var now := _camera.get_camera_projection() * Projection(view_to_world.affine_inverse())
	visible = a > 0.01 and _have_before
	if visible:
		_mat.set_shader_parameter("now_to_before", _before * Projection(view_to_world))
		_mat.set_shader_parameter("strength", a * SHUTTER)
	_before = now
	_have_before = true
