class_name SkyRig
extends Node3D
## Sun, moon, sky, fog, glow, colour grading and rain for one world. All looks are blended from the table below.

## hour: [sky top, horizon, sun colour, sun energy, ambient colour, ambient energy, fog density, night, grade]
const KEYS: Array = [
	[0.0, Color(0.035, 0.065, 0.170), Color(0.090, 0.140, 0.270), Color(0.55, 0.68, 1.0), 0.50, Color(0.30, 0.41, 0.70), 0.95, 0.0026, 1.0, 3],
	[5.0, Color(0.045, 0.080, 0.200), Color(0.130, 0.170, 0.300), Color(0.55, 0.68, 1.0), 0.45, Color(0.32, 0.42, 0.68), 0.95, 0.0034, 1.0, 3],
	[6.3, Color(0.230, 0.330, 0.540), Color(0.860, 0.660, 0.480), Color(1.0, 0.66, 0.40), 0.80, Color(0.60, 0.60, 0.68), 0.85, 0.0046, 0.40, 2],
	[7.5, Color(0.250, 0.430, 0.700), Color(0.840, 0.760, 0.620), Color(1.0, 0.84, 0.64), 1.55, Color(0.68, 0.71, 0.76), 1.12, 0.0038, 0.0, 0],
	[10.0, Color(0.200, 0.400, 0.720), Color(0.740, 0.770, 0.760), Color(1.0, 0.94, 0.83), 1.70, Color(0.70, 0.74, 0.80), 1.12, 0.0027, 0.0, 0],
	[13.0, Color(0.200, 0.400, 0.720), Color(0.740, 0.770, 0.750), Color(1.0, 0.96, 0.90), 1.65, Color(0.72, 0.75, 0.80), 1.06, 0.0025, 0.0, 1],
	[16.0, Color(0.230, 0.400, 0.680), Color(0.800, 0.770, 0.680), Color(1.0, 0.90, 0.73), 1.65, Color(0.70, 0.71, 0.75), 1.08, 0.0029, 0.0, 1],
	[17.8, Color(0.260, 0.350, 0.560), Color(0.900, 0.690, 0.470), Color(1.0, 0.73, 0.44), 1.70, Color(0.66, 0.62, 0.64), 1.02, 0.0030, 0.05, 2],
	[18.7, Color(0.170, 0.220, 0.420), Color(0.800, 0.520, 0.360), Color(1.0, 0.60, 0.34), 0.80, Color(0.54, 0.51, 0.59), 1.0, 0.0038, 0.55, 2],
	[19.6, Color(0.045, 0.080, 0.210), Color(0.150, 0.180, 0.320), Color(0.55, 0.68, 1.0), 0.42, Color(0.32, 0.42, 0.70), 0.95, 0.0030, 1.0, 3],
	[24.0, Color(0.035, 0.065, 0.170), Color(0.090, 0.140, 0.270), Color(0.55, 0.68, 1.0), 0.50, Color(0.30, 0.41, 0.70), 0.95, 0.0026, 1.0, 3]]
enum Grade {MORNING, NOON, GOLDEN, NIGHT, RAIN}
## lift, gain, saturation, contrast for each grade
const GRADES: Array = [
	[Vector3(0.020, 0.020, 0.026), Vector3(1.02, 1.00, 0.97), 1.04, 1.00],
	[Vector3(0.022, 0.020, 0.018), Vector3(1.02, 1.00, 0.96), 1.00, 1.02],
	[Vector3(0.022, 0.018, 0.018), Vector3(1.04, 1.00, 0.92), 1.04, 1.00],
	[Vector3(0.012, 0.018, 0.038), Vector3(1.00, 1.00, 1.04), 1.06, 0.98],
	[Vector3(0.016, 0.022, 0.028), Vector3(0.97, 1.00, 1.02), 0.92, 1.00]]
const LUT := 16
const SUNRISE := 6.0
const SUNSET := 18.9

var hour := 9.0
var rain := 0.0
var night := 0.0
var sun: DirectionalLight3D
var env: Environment
var materials: Array[ShaderMaterial] = []    ## everything with `night` and `wet`
var sky_mat: ShaderMaterial
var rain_mat: ShaderMaterial
var rain_node: Node3D
var shadow_distance := 45.0
var shadows := true
var _luts: Array[PackedByteArray] = []
var _lut_tex: ImageTexture3D
var _lut_state := Vector4(-1, -1, -1, -1)

func setup(noise: Texture2D) -> void:
	sun = DirectionalLight3D.new()
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL      # one pass: half the shadow cost
	sun.directional_shadow_fade_start = 0.75
	sun.shadow_bias = 0.05; sun.shadow_normal_bias = 1.4; sun.shadow_blur = 0.8; sun.light_angular_distance = 0.0
	add_child(sun)
	sky_mat = ShaderMaterial.new(); sky_mat.shader = load("res://world/shaders/sky.gdshader"); sky_mat.set_shader_parameter("noise_tex", noise)
	var sky := Sky.new(); sky.sky_material = sky_mat; sky.radiance_size = Sky.RADIANCE_SIZE_128; sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL      # one blur level per frame, no hitch
	env = Environment.new()
	env.background_mode = Environment.BG_SKY; env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES; env.tonemap_exposure = 0.92; env.tonemap_white = 6.0
	env.fog_enabled = true; env.fog_sky_affect = 0.0
	env.glow_enabled = true; env.glow_intensity = 0.55; env.glow_strength = 1.0; env.glow_bloom = 0.0; env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE; env.glow_hdr_threshold = 1.05; env.glow_hdr_scale = 1.6
	for i in 7: env.set_glow_level(i, [0.0, 0.8, 1.0, 0.7, 0.35, 0.0, 0.0][i])
	env.adjustment_enabled = true
	for g: Array in GRADES: _luts.append(_make_lut(g))
	_lut_tex = ImageTexture3D.new(); _lut_tex.create(Image.FORMAT_RGB8, LUT, LUT, LUT, false, _slices(_luts[0]))
	env.adjustment_color_correction = _lut_tex
	var we := WorldEnvironment.new(); we.environment = env; add_child(we)
	_make_rain()

func apply(h: float, r: float) -> void:
	hour = fposmod(h, 24.0); rain = clampf(r, 0.0, 1.0)
	var i := 0
	while i < KEYS.size() - 2 and KEYS[i + 1][0] <= hour: i += 1
	var a: Array = KEYS[i]; var b: Array = KEYS[i + 1]; var t := clampf((hour - a[0]) / (b[0] - a[0]), 0.0, 1.0)
	night = lerpf(a[8], b[8], t)
	var top: Color = (a[1] as Color).lerp(b[1], t); var hor: Color = (a[2] as Color).lerp(b[2], t)
	var grey := top.lerp(hor, 0.5); var lum := grey.get_luminance()
	var over := Color(lum * 0.92, lum * 0.98, lum * 1.05)
	top = top.lerp(over * 0.72, rain * 0.85); hor = hor.lerp(over, rain * 0.80)
	sky_mat.set_shader_parameter("top", top); sky_mat.set_shader_parameter("horizon", hor); sky_mat.set_shader_parameter("ground", hor.darkened(0.45))
	sky_mat.set_shader_parameter("sun_glow", a[3].lerp(b[3], t)); sky_mat.set_shader_parameter("glow_amount", 0.75 * (1.0 - rain * 0.9) * (0.25 if night > 0.9 else 1.0))
	sky_mat.set_shader_parameter("cloud", lerpf(0.30, 1.0, rain)); sky_mat.set_shader_parameter("night", night)
	## One light plays the sun by day and the moon by night, dimmed to nothing while they swap.
	var day := (hour - SUNRISE) / (SUNSET - SUNRISE)
	var is_sun := day > 0.0 and day < 1.0
	var swap := clampf(minf(absf(hour - SUNRISE), absf(hour - SUNSET)) / 0.25, 0.0, 1.0)
	var elev := deg_to_rad(maxf(5.0, sin(day * PI) * 66.0)) if is_sun else deg_to_rad(38.0)
	var azim := lerpf(-1.75, 1.75, day) if is_sun else 2.3
	## Azimuth 0 is south; the sun travels east, south, west.
	var to_sun := Vector3(-sin(azim) * cos(elev), sin(elev), cos(azim) * cos(elev))
	sun.basis = Basis.looking_at(-to_sun, Vector3.UP)
	sun.light_color = (a[3] as Color).lerp(b[3], t); sun.light_energy = lerpf(a[4], b[4], t) * swap * (1.0 - 0.86 * rain)
	_shadow_state()
	env.ambient_light_color = (a[5] as Color).lerp(b[5], t).lerp(Color(0.62, 0.68, 0.74) if night < 0.5 else Color(0.30, 0.40, 0.66), rain * 0.6); env.ambient_light_energy = lerpf(a[6], b[6], t) * (1.0 + rain * (0.35 if night < 0.5 else 0.0))
	env.fog_light_color = hor; env.fog_density = lerpf(a[7], b[7], t) * (1.0 + rain * 1.6); env.fog_sun_scatter = 0.15 * (1.0 - night) * (1.0 - rain)
	for m in materials: m.set_shader_parameter("night", night); m.set_shader_parameter("wet", clampf(rain * 1.4, 0.0, 1.0))
	rain_node.visible = rain > 0.02
	rain_mat.set_shader_parameter("amount", rain); rain_mat.set_shader_parameter("bright", lerpf(0.75, 0.34, night))
	_grade(a[9], b[9], t)

func set_shadow_quality(on: bool, distance: float) -> void:
	shadows = on; shadow_distance = distance; _shadow_state()

func _shadow_state() -> void:
	## Overcast and moonlight cast no useful shadow, so they are free.
	sun.shadow_enabled = shadows and night < 0.6 and rain < 0.6 and sun.light_energy > 0.15
	sun.directional_shadow_max_distance = shadow_distance
	ShadeCard.light(sun.basis.z, sun.light_energy * (1.0 - rain) * (1.0 - night), sun.shadow_enabled)

# ---- colour grading ----

func _make_lut(g: Array) -> PackedByteArray:
	var o: PackedByteArray = []; o.resize(LUT * LUT * LUT * 3)
	var lift: Vector3 = g[0]; var gain: Vector3 = g[1]; var i := 0
	for b in LUT:
		for gr in LUT:
			for r in LUT:
				var c := Vector3(r, gr, b) / (LUT - 1.0)
				c = c * gain + lift * (Vector3.ONE - c)
				var l := c.dot(Vector3(0.299, 0.587, 0.114)); c = Vector3(l, l, l).lerp(c, g[2])
				c = (c - Vector3(0.46, 0.46, 0.46)) * g[3] + Vector3(0.46, 0.46, 0.46)
				o[i] = clampi(roundi(c.x * 255.0), 0, 255); o[i + 1] = clampi(roundi(c.y * 255.0), 0, 255); o[i + 2] = clampi(roundi(c.z * 255.0), 0, 255)
				i += 3
	return o

func _slices(d: PackedByteArray) -> Array[Image]:
	var o: Array[Image] = []; var n := LUT * LUT * 3
	for i in LUT: o.append(Image.create_from_data(LUT, LUT, false, Image.FORMAT_RGB8, d.slice(i * n, (i + 1) * n)))
	return o

func _grade(ga: int, gb: int, t: float) -> void:
	var want := Vector4(ga, gb, snappedf(t if ga != gb else 0.0, 0.1), snappedf(rain * 0.8, 0.1))
	if want == _lut_state: return
	_lut_state = want
	var a := _luts[ga]; var b := _luts[gb]; var r := _luts[Grade.RAIN]; var o := a.duplicate()
	if want.z > 0.0 or want.w > 0.0:
		for i in o.size(): o[i] = int(lerpf(lerpf(a[i], b[i], want.z), r[i], want.w * (1.0 - night * 0.7)))
	_lut_tex.update(_slices(o))

# ---- rain ----

func _make_rain() -> void:
	rain_node = Node3D.new(); add_child(rain_node)
	rain_mat = ShaderMaterial.new(); rain_mat.shader = load("res://world/shaders/rain.gdshader")
	var rng := RandomNumberGenerator.new(); rng.seed = 5
	for kind in 2:      # 0 falling streaks, 1 splashes on the ground
		var m := QuadMesh.new(); m.size = Vector2(0.012, 0.34) if kind == 0 else Vector2(0.13, 0.13)
		var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.mesh = m; mm.instance_count = 1000 if kind == 0 else 420
		for i in mm.instance_count: mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf_range(0, 22), rng.randf_range(0, 12) if kind == 0 else -50.0, rng.randf_range(0, 22))))
		var n := MultiMeshInstance3D.new(); n.multimesh = mm; n.material_override = rain_mat; n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; n.custom_aabb = AABB(Vector3(-3000, -200, -3000), Vector3(6000, 400, 6000)); n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		rain_node.add_child(n)
