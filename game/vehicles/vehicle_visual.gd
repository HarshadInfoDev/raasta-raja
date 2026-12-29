class_name VehicleVisual
extends Node3D
## Shows a RideVehicle: loads the GLB by contract node names and drives wheels, steering, lean and lamps.
## Works with no model at all: the lamps still run and one push_error names the missing file.

const BLINK_HZ: float = 1.4
const COUNTER_STEER: float = 0.05 ## bike bars turn briefly against a fast lean, looks only
const LIGHT_MATERIALS: Dictionary = {"LightFront": Color(1.0, 0.95, 0.82), "LightRear": Color(1.0, 0.07, 0.03)}

const BEAM_SHADER: String = """shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
void fragment() {
	float facing = abs(dot(normalize(NORMAL), VIEW)); // soft silhouette instead of a hard cone edge
	ALBEDO = COLOR.rgb * facing * facing * smoothstep(0.3, 2.0, -VERTEX.z);
}"""
const DUST_FROM_MPS: float = 4.0
const DUST_FULL_MPS: float = 14.0

## Hanging charm and dust. Set false for low quality; applies to vehicles already spawned too.
static var high_detail: bool = true

static var _reported: Dictionary = {}

var model: Node3D
var headlight: SpotLight3D
var beam: MeshInstance3D
var charm: HangingCharm           ## auto only, null on the bike
var dust: GPUParticles3D
var indicators_left: Array[MeshInstance3D] = []
var indicators_right: Array[MeshInstance3D] = []

var _vehicle: RideVehicle
var _spec: VehicleSpec
var _parts: Dictionary = {}       ## name -> Node3D
var _rest: Dictionary = {}        ## name -> Transform3D at rest
var _light_mats: Dictionary = {}  ## material name -> Array[StandardMaterial3D]
var _paint_mats: Array[StandardMaterial3D] = []
var _blink: float = 0.0


func setup(vehicle: RideVehicle) -> void:
	_vehicle = vehicle
	_spec = vehicle.spec
	_make_lamps()
	_make_dust()
	if _spec.kind == VehicleSpec.Kind.AUTO:
		charm = HangingCharm.new()
		charm.name = "Charm"
		charm.position = _spec.charm_pos
		add_child(charm)
		_vehicle.teleported.connect(charm.reset)
	if _spec.model_path != "" and ResourceLoader.exists(_spec.model_path):
		var packed: PackedScene = load(_spec.model_path) as PackedScene
		if packed != null:
			attach_model(packed.instantiate() as Node3D)
			return
	if not _reported.has(_spec.model_path):
		_reported[_spec.model_path] = true
		push_error("Vehicle model missing: '%s' (%s drives without a visual)" % [_spec.model_path, _spec.id])


## Uses node as the visible model. Nodes are found by the contract names.
func attach_model(node: Node3D) -> void:
	if model != null: model.queue_free()
	model = node
	add_child(node)
	_parts.clear()
	_rest.clear()
	_light_mats.clear()
	_paint_mats.clear()
	var missing: PackedStringArray = []
	var names: PackedStringArray = ["Body", "SteerPivot", "Handlebar", "SeatDriver", "SeatPassenger",
		"HandL", "HandR", "FootL", "FootR", "HeadlightPoint", "TailPoint", "MeterPoint"]
	for w in _vehicle.wheels: names.append(w.node_name)
	for n in names:
		var part: Node3D = node.find_child(n, true, false) as Node3D
		if part == null:
			missing.append(n)
			continue
		_parts[n] = part
		_rest[n] = part.transform
	if not missing.is_empty():
		push_error("Vehicle model of %s lacks contract nodes: %s" % [_spec.id, ", ".join(missing)])
	_own_materials(node)
	if _parts.has("HeadlightPoint"):
		var lamp: Node3D = _parts["HeadlightPoint"]
		headlight.position = _relative_to_model(lamp).origin
		beam.position = headlight.position
	update_visual(0.0)


func find_part(node_name: String) -> Node3D:
	return _parts.get(node_name) as Node3D


func set_paint(color: Color) -> void:
	for m in _paint_mats: m.albedo_color = color


func update_visual(dt: float) -> void:
	# The bike leans about the tyre contact line. The auto is already rolled by the physics.
	rotation.z = -_vehicle.lean if _spec.kind == VehicleSpec.Kind.BIKE else 0.0
	var bars: float = _vehicle.steer_angle
	if _spec.kind == VehicleSpec.Kind.BIKE: bars -= _vehicle._lean_rate * COUNTER_STEER
	for w in _vehicle.wheels:
		var travel: float = w.x - _spec.static_deflection_m
		if w.front:
			if _parts.has("SteerPivot"):
				var rest: Transform3D = _rest["SteerPivot"]
				var pivot: Node3D = _parts["SteerPivot"]
				pivot.transform = Transform3D(rest.basis * Basis(Vector3.UP, -bars), rest.origin)
				# Only the wheel rides up and down; the bars, and the driver's hands on them, stay put.
				_spin(w, pivot.basis.transposed() * Vector3.UP * travel)
		else:
			_spin(w, Vector3.UP * travel)
	_update_lamps(dt)
	_update_details(dt)


func _spin(w: RideVehicle.Wheel, offset: Vector3) -> void:
	if not _parts.has(w.node_name): return
	var rest: Transform3D = _rest[w.node_name]
	var node: Node3D = _parts[w.node_name]
	node.transform = Transform3D(rest.basis * Basis(Vector3.RIGHT, -w.spin), rest.origin + offset)


func _relative_to_model(node: Node3D) -> Transform3D:
	var t: Transform3D = node.transform
	var p: Node = node.get_parent()
	while p != null and p != self:
		if p is Node3D: t = (p as Node3D).transform * t
		p = p.get_parent()
	return t


func _own_materials(root: Node) -> void:
	## Lamps and paint change per vehicle, so those materials are copied; all others stay shared.
	var copies: Dictionary = {}
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null: continue
		for i in mi.mesh.get_surface_count():
			var m: StandardMaterial3D = mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m == null: continue
			var key: String = m.resource_name
			if key != "Paint" and not LIGHT_MATERIALS.has(key): continue
			if not copies.has(key):
				var copy: StandardMaterial3D = m.duplicate() as StandardMaterial3D
				copies[key] = copy
				if key == "Paint":
					_paint_mats.append(copy)
				else:
					copy.emission_enabled = true
					copy.emission = LIGHT_MATERIALS[key]
					copy.emission_energy_multiplier = 0.0
					_light_mats[key] = [copy]
			mi.set_surface_override_material(i, copies[key])


func _make_lamps() -> void:
	headlight = SpotLight3D.new()
	headlight.name = "Headlight"
	headlight.position = _spec.headlight_pos
	headlight.rotation.x = deg_to_rad(-7.0)
	headlight.spot_range = 32.0
	headlight.spot_angle = 32.0
	headlight.spot_attenuation = 0.8
	headlight.light_energy = 6.0
	headlight.light_color = LIGHT_MATERIALS["LightFront"]
	headlight.shadow_enabled = false
	headlight.visible = false
	add_child(headlight)
	_make_beam()
	var amber := StandardMaterial3D.new()
	amber.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	amber.albedo_color = Color(1.0, 0.55, 0.05)
	var bulb := SphereMesh.new()
	bulb.radius = 0.035
	bulb.height = 0.07
	bulb.radial_segments = 8
	bulb.rings = 4
	bulb.material = amber
	for side: float in [-1.0, 1.0]:
		for at: Vector3 in [_spec.indicator_front, _spec.indicator_rear]:
			var mi := MeshInstance3D.new()
			mi.mesh = bulb
			mi.position = Vector3(at.x * side, at.y, at.z)
			mi.visible = false
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			if side < 0.0: indicators_left.append(mi)
			else: indicators_right.append(mi)


func _make_beam() -> void:
	# A cheap light shaft: one additive cone whose vertex colour fades to nothing.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sides: int = 16
	var ends: Array[float] = [0.05, 3.2, 7.0]       # metres ahead
	var radii: Array[float] = [0.07, 0.75, 1.5]
	var glow: Array[float] = [0.16, 0.045, 0.0]
	for k in 2:
		for i in sides:
			var a := Vector2.from_angle(TAU * i / sides)
			var b := Vector2.from_angle(TAU * (i + 1) / sides)
			var quad: Array[Vector3] = [
				Vector3(a.x * radii[k], a.y * radii[k], -ends[k]), Vector3(b.x * radii[k], b.y * radii[k], -ends[k]),
				Vector3(b.x * radii[k + 1], b.y * radii[k + 1], -ends[k + 1]), Vector3(a.x * radii[k + 1], a.y * radii[k + 1], -ends[k + 1])]
			for c: int in [0, 1, 2, 0, 2, 3]:
				var g: float = glow[k] if c < 2 else glow[k + 1]
				st.set_color(Color(g, g * 0.94, g * 0.8))
				st.add_vertex(quad[c])
	st.index()
	st.generate_normals()
	var mat := ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = BEAM_SHADER
	st.set_material(mat)
	beam = MeshInstance3D.new()
	beam.name = "Beam"
	beam.mesh = st.commit()
	beam.position = _spec.headlight_pos
	beam.rotation.x = deg_to_rad(-3.0)
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.visible = false
	add_child(beam)


func _make_dust() -> void:
	dust = GPUParticles3D.new()
	dust.name = "Dust"
	dust.amount = 18
	dust.lifetime = 0.8
	dust.local_coords = false
	dust.emitting = false
	dust.position = Vector3(0.0, 0.08, _spec.wheelbase_m * 0.5 + 0.1)
	dust.visibility_aabb = AABB(Vector3(-4.0, -1.0, -4.0), Vector3(8.0, 4.0, 22.0))
	dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(maxf(_spec.rear_track_m * 0.5, 0.08), 0.02, 0.05)
	pm.direction = Vector3(0.0, 0.5, 1.0)
	pm.spread = 25.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.1
	pm.gravity = Vector3(0.0, 0.25, 0.0)
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	var grow_tex := CurveTexture.new()
	grow_tex.curve = grow
	pm.scale_curve = grow_tex
	var fade := Gradient.new()
	fade.set_color(0, Color(0.74, 0.66, 0.54, 0.22))
	fade.set_color(1, Color(0.74, 0.66, 0.54, 0.0))
	var fade_tex := GradientTexture1D.new()
	fade_tex.gradient = fade
	pm.color_ramp = fade_tex
	dust.process_material = pm
	var soft := Gradient.new()
	soft.set_color(0, Color(1.0, 1.0, 1.0, 1.0))
	soft.set_color(1, Color(1.0, 1.0, 1.0, 0.0))
	var puff := GradientTexture2D.new()
	puff.width = 32
	puff.height = 32
	puff.fill = GradientTexture2D.FILL_RADIAL
	puff.fill_from = Vector2(0.5, 0.5)
	puff.fill_to = Vector2(0.5, 0.0)
	puff.gradient = soft
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = puff
	var quad := QuadMesh.new()
	quad.size = Vector2(0.55, 0.55)
	quad.material = mat
	dust.draw_pass_1 = quad
	add_child(dust)


func _update_details(dt: float) -> void:
	# Dust stands in for motion blur: thin at 15 km/h, fuller with speed, none on a wet road.
	var amount: float = smoothstep(DUST_FROM_MPS, DUST_FULL_MPS, absf(_vehicle.speed_mps))
	if _vehicle.skid > 0.5: amount = maxf(amount, 0.8)
	var show_dust: bool = high_detail and amount > 0.03 and _vehicle.is_grounded and _vehicle.grip_scale > 0.85
	if dust.emitting != show_dust: dust.emitting = show_dust
	if show_dust: dust.amount_ratio = amount
	if charm == null: return
	if charm.visible != high_detail:
		charm.visible = high_detail
		if high_detail: charm.reset()
	if high_detail and dt > 0.0: charm.step(_vehicle.linear_velocity, dt)


func _update_lamps(dt: float) -> void:
	var inp: DriverInput = _vehicle.input
	headlight.visible = inp.headlight
	beam.visible = inp.headlight
	_glow("LightFront", 3.0 if inp.headlight else 0.0)
	var braking: bool = _vehicle._brake > 0.05 and not _vehicle._reversing
	_glow("LightRear", 3.5 if braking else (0.8 if inp.headlight else 0.0))
	_blink = fposmod(_blink + dt * BLINK_HZ, 1.0) if inp.indicator != 0 else 0.0
	var on: bool = _blink < 0.5
	for m in indicators_left: m.visible = on and inp.indicator < 0
	for m in indicators_right: m.visible = on and inp.indicator > 0


func _glow(key: String, energy: float) -> void:
	if not _light_mats.has(key): return
	for m: StandardMaterial3D in _light_mats[key]: m.emission_energy_multiplier = energy
