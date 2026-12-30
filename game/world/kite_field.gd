class_name KiteField
extends MultiMeshInstance3D
## Kites over the river, as in the weeks around Uttarayan. One draw, moved by the shader alone.
## Up only while it is light and dry.

const COLORS: Array[Color] = [Color(0.90, 0.16, 0.20), Color(0.98, 0.70, 0.08), Color(0.10, 0.55, 0.42), Color(0.20, 0.28, 0.72), Color(0.88, 0.25, 0.55), Color(0.96, 0.94, 0.88), Color(0.95, 0.42, 0.08)]

## spots: where somebody stands with a kite, on the ground.
func setup(spots: PackedVector3Array, seed: int) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = seed
	var mm := MultiMesh.new(); mm.transform_format = MultiMesh.TRANSFORM_3D; mm.use_colors = true; mm.use_custom_data = true; mm.mesh = _kite(); mm.instance_count = spots.size() * 2
	for i in spots.size() * 2:
		var at := spots[i / 2] + Vector3(rng.randf_range(-14.0, 14.0), rng.randf_range(13.0, 34.0), rng.randf_range(-14.0, 14.0))
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf_range(-0.9, 0.9) + (PI * 0.5 if i % 2 else 0.0)).scaled(Vector3.ONE * rng.randf_range(1.5, 2.6)), at))
		mm.set_instance_color(i, COLORS[rng.randi() % COLORS.size()]); mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), 0, 0))
	multimesh = mm
	var m := ShaderMaterial.new(); m.shader = load("res://world/shaders/kites.gdshader"); material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	extra_cull_margin = 12.0

func set_weather(night: float, rain: float) -> void: visible = night < 0.25 and rain < 0.15

static func _kite() -> ArrayMesh:
	var v: PackedVector3Array = []; var c: PackedColorArray = []; var u: PackedVector2Array = []; var ix: PackedInt32Array = []
	var quad := func(p: Array, col: Color, w: Array) -> void:
		var o := v.size()
		for k in 4: v.append(p[k]); c.append(col); u.append(w[k])
		ix.append_array([o, o + 1, o + 2, o, o + 2, o + 3])
	var z := Vector2.ZERO
	quad.call([Vector3(0, 0.95, 0), Vector3(0.8, 0.05, 0), Vector3(0, -0.75, 0), Vector3(-0.8, 0.05, 0)], Color(1, 1, 1), [z, z, z, z])
	quad.call([Vector3(0, 0.52, 0.01), Vector3(0.34, 0.05, 0.01), Vector3(0, -0.36, 0.01), Vector3(-0.34, 0.05, 0.01)], Color(0.55, 0.55, 0.6), [z, z, z, z])
	## Tail in three pieces and a string that ends in the haze below.
	for i in 3:
		var y0 := -0.75 - i * 0.55; var y1 := y0 - 0.55
		quad.call([Vector3(-0.05, y0, 0), Vector3(0.05, y0, 0), Vector3(0.05, y1, 0), Vector3(-0.05, y1, 0)], Color(0.95, 0.95, 0.95), [Vector2(0.0011, i / 3.0), Vector2(0.0011, i / 3.0), Vector2(0.0011, (i + 1) / 3.0), Vector2(0.0011, (i + 1) / 3.0)])
	quad.call([Vector3(-0.02, 0.0, 0.02), Vector3(0.02, 0.0, 0.02), Vector3(3.02, -14.0, 2.0), Vector3(2.98, -14.0, 2.0)], Color(0.8, 0.8, 0.8), [Vector2(0.0011, 0), Vector2(0.0011, 0), Vector2(1, 0), Vector2(1, 0)])
	var a := []; a.resize(Mesh.ARRAY_MAX); a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_TEX_UV2] = u; a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new(); m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a); return m
