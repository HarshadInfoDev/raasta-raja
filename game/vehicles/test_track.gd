class_name VehicleTestTrack
extends Node3D
## Driving range for tuning. Keys: W/Up go, S/Down brake and reverse, A/D or Left/Right steer, C camera,
## V change vehicle, H headlight, Q/E indicators, X tip assist, R back to the start.

const BREAKER_Z: float = -60.0
const BREAKER_LENGTH: float = 1.5
const BREAKER_HEIGHT: float = 0.10
const POTHOLE_Z: float = -90.0
const POTHOLE_SIZE: Vector3 = Vector3(1.5, 0.07, 0.9)
const WET_FROM_Z: float = -110.0
const WET_TO_Z: float = -150.0
const WET_GRIP: float = 0.7
const SLOPE_X: float = 30.0
const SLOPE_DEG: float = 8.0
const SLOPE_LENGTH: float = 30.0
const CIRCLE_CENTRE: Vector3 = Vector3(-70.0, 0.0, 0.0)
const RADII: Array[float] = [8.0, 15.0, 30.0]
const KERB_X: float = 8.0
const KERB_HEIGHT: float = 0.15
const WALL_X: float = -12.0

@export var with_player: bool = true

var vehicle: RideVehicle
var camera: ChaseCamera
var _label: Label
var _asphalt: ShaderMaterial
var _kind: int = 0


func _ready() -> void:
	_asphalt = ShaderMaterial.new()
	_asphalt.shader = Shader.new()
	_asphalt.shader.code = """shader_type spatial;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 g = abs(fract(wp.xz / 5.0 - 0.5) - 0.5) * 5.0;
	vec2 w = fwidth(wp.xz);
	float line = 1.0 - smoothstep(0.03, 0.03 + max(w.x, w.y) * 1.5, min(g.x, g.y));
	float tile = mod(floor(wp.x / 5.0) + floor(wp.z / 5.0), 2.0);
	ALBEDO = mix(vec3(0.17, 0.17, 0.18) + tile * 0.02, vec3(0.42), line * 0.6);
	ROUGHNESS = 0.92;
}"""
	_build_ground()
	_build_breaker()
	_build_wet_patch()
	_build_slope()
	_build_kerb_and_wall()
	for r in RADII: _ring(r)
	if with_player:
		_build_sky()
		_build_player_view()
		_spawn(0)


func start_transform() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.0))


func _build_ground() -> void:
	# Four slabs around the pothole, and the pothole floor.
	var hx: float = POTHOLE_SIZE.x * 0.5
	var z0: float = POTHOLE_Z - POTHOLE_SIZE.z * 0.5
	var z1: float = POTHOLE_Z + POTHOLE_SIZE.z * 0.5
	var e: float = 400.0
	_slab(Vector3(-e, 0.0, z1), Vector3(e, 0.0, e), _asphalt)
	_slab(Vector3(-e, 0.0, -e), Vector3(e, 0.0, z0), _asphalt)
	_slab(Vector3(-e, 0.0, z0), Vector3(-hx, 0.0, z1), _asphalt)
	_slab(Vector3(hx, 0.0, z0), Vector3(e, 0.0, z1), _asphalt)
	_slab(Vector3(-hx, -POTHOLE_SIZE.y, z0), Vector3(hx, -POTHOLE_SIZE.y, z1), _flat(Color(0.10, 0.08, 0.07)))


func _slab(from: Vector3, to: Vector3, material: Material, layer: int = 1, thickness: float = 1.0) -> StaticBody3D:
	## Box whose top face spans from..to at height from.y.
	var size: Vector3 = Vector3(to.x - from.x, thickness, to.z - from.z)
	return _box(size, Transform3D(Basis.IDENTITY, Vector3((from.x + to.x) * 0.5, from.y - thickness * 0.5, (from.z + to.z) * 0.5)), material, layer)


func _box(size: Vector3, at: Transform3D, material: Material, layer: int) -> StaticBody3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var shape := BoxShape3D.new()
	shape.size = size
	return _body(mesh, shape, at, layer)


func _body(mesh: Mesh, shape: Shape3D, at: Transform3D, layer: int) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	body.collision_mask = 0
	body.transform = at
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	add_child(body)
	return body


func _flat(color: Color, rough: float = 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	return m


func _build_breaker() -> void:
	# Rounded hump: height follows a parabola along the road.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 12
	for i in n:
		var a: float = float(i) / n
		var b: float = float(i + 1) / n
		var pa := Vector2((a - 0.5) * BREAKER_LENGTH, 4.0 * BREAKER_HEIGHT * a * (1.0 - a))
		var pb := Vector2((b - 0.5) * BREAKER_LENGTH, 4.0 * BREAKER_HEIGHT * b * (1.0 - b))
		var quad: Array[Vector3] = [Vector3(-4, pa.y, pa.x), Vector3(4, pa.y, pa.x), Vector3(4, pb.y, pb.x), Vector3(-4, pb.y, pb.x)]
		for k: int in [0, 1, 2, 0, 2, 3]: st.add_vertex(quad[k])
	st.generate_normals()
	st.set_material(_flat(Color(0.85, 0.65, 0.12)))
	var mesh: ArrayMesh = st.commit()
	_body(mesh, mesh.create_trimesh_shape(), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, BREAKER_Z)), 1)


func _build_wet_patch() -> void:
	var length: float = WET_FROM_Z - WET_TO_Z
	var at := Vector3(0.0, 0.0, (WET_FROM_Z + WET_TO_Z) * 0.5)
	var mi := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(10.0, length)
	plane.material = _flat(Color(0.07, 0.09, 0.12), 0.08)
	mi.mesh = plane
	mi.position = at + Vector3.UP * 0.006
	add_child(mi)
	var area := Area3D.new()
	area.collision_layer = 0
	area.collision_mask = 4
	area.position = at + Vector3.UP
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(10.0, 2.0, length)
	cs.shape = box
	area.add_child(cs)
	add_child(area)
	area.body_entered.connect(func(b: Node3D) -> void: if b is RideVehicle: (b as RideVehicle).grip_scale = WET_GRIP)
	area.body_exited.connect(func(b: Node3D) -> void: if b is RideVehicle: (b as RideVehicle).grip_scale = 1.0)


func _build_slope() -> void:
	# Up, a flat top, and down again. The ramp slabs are laid so that their top edges meet exactly.
	var a: float = deg_to_rad(SLOPE_DEG)
	var rise: float = sin(a) * SLOPE_LENGTH
	var run: float = cos(a) * SLOPE_LENGTH
	var mat: StandardMaterial3D = _flat(Color(0.34, 0.31, 0.28))
	var size := Vector3(8.0, 0.5, SLOPE_LENGTH)
	for down: float in [0.0, 1.0]:
		var tilt: Basis = Basis(Vector3.RIGHT, a if down == 0.0 else -a)
		var mid := Vector3(SLOPE_X, rise * 0.5, -20.0 - run * 0.5 - down * (run + 15.0))
		_box(size, Transform3D(tilt, mid - tilt.y * 0.25), mat, 1)
	_slab(Vector3(SLOPE_X - 4.0, rise, -20.0 - run - 15.0), Vector3(SLOPE_X + 4.0, rise, -20.0 - run), mat, 1, 0.5)


func _build_kerb_and_wall() -> void:
	_slab(Vector3(KERB_X, KERB_HEIGHT, -100.0), Vector3(KERB_X + 4.0, KERB_HEIGHT, -20.0), _flat(Color(0.55, 0.52, 0.48)), 1, KERB_HEIGHT)
	_box(Vector3(0.4, 2.5, 60.0), Transform3D(Basis.IDENTITY, Vector3(WALL_X, 1.25, -50.0)), _flat(Color(0.72, 0.45, 0.33)), 2)


func _ring(radius: float) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 96
	for i in n:
		var a := Vector3.FORWARD.rotated(Vector3.UP, TAU * i / n)
		var b := Vector3.FORWARD.rotated(Vector3.UP, TAU * (i + 1) / n)
		var quad: Array[Vector3] = [a * (radius - 0.08), a * (radius + 0.08), b * (radius + 0.08), b * (radius - 0.08)]
		for k: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.add_vertex(quad[k])
	var mat: StandardMaterial3D = _flat(Color(0.95, 0.65, 0.11))
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.position = CIRCLE_CENTRE + Vector3.UP * 0.01
	add_child(mi)


func _build_sky() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, 35.0, 0.0)
	sun.light_energy = 1.3
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 60.0
	add_child(sun)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	env.sky = sky
	env.background_mode = Environment.BG_SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	we.environment = env
	add_child(we)


func _build_player_view() -> void:
	camera = ChaseCamera.new()
	add_child(camera)
	camera.make_current()
	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(24.0, 18.0)
	_label.add_theme_font_size_override("font_size", 24)
	layer.add_child(_label)


func _spawn(kind: int) -> void:
	_kind = kind
	if vehicle != null: vehicle.queue_free()
	var path: String = ["res://vehicles/auto_rickshaw.tscn", "res://vehicles/bike.tscn", "res://vehicles/car.tscn"][kind]
	vehicle = (load(path) as PackedScene).instantiate() as RideVehicle
	add_child(vehicle)
	vehicle.teleport(start_transform())
	camera.target = vehicle


func _physics_process(_dt: float) -> void:
	if not with_player or vehicle == null: return
	var i: DriverInput = vehicle.input
	i.throttle = 1.0 if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) else 0.0
	i.brake = 1.0 if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) else 0.0
	var right: float = 1.0 if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) else 0.0
	var left: float = 1.0 if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) else 0.0
	i.steer = right - left
	_label.text = "%d km/h  gear %d  rpm %d%%  lean %.1f deg  grip %.1f  tip %d%%  assist %s" % [
		roundi(absf(vehicle.speed_mps) * 3.6), vehicle.gear + 1 if vehicle.gear >= 0 else -1, roundi(vehicle.rpm_norm * 100.0),
		rad_to_deg(vehicle.lean), vehicle.grip_scale, roundi(vehicle.tip_warning * 100.0), "on" if vehicle.assist else "off"]


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if key == null or not key.pressed or key.echo or not with_player: return
	match key.keycode:
		KEY_C: camera.mode = camera.next_mode()
		KEY_V: _spawn((_kind + 1) % 3)
		KEY_H: vehicle.input.headlight = not vehicle.input.headlight
		KEY_Q: vehicle.input.indicator = 0 if vehicle.input.indicator < 0 else -1
		KEY_E: vehicle.input.indicator = 0 if vehicle.input.indicator > 0 else 1
		KEY_X: vehicle.assist = not vehicle.assist
		KEY_R: vehicle.teleport(start_transform())
