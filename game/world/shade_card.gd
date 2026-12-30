class_name ShadeCard
extends MeshInstance3D
## Dark ground under things that move, so that nothing seems to float. One material for all of them; the sky tells it
## where the sun stands. On phones that draw no real shadows the same card also shows the shadow thrown by the sun.
## As a node it follows one vehicle or person flat over the ground; crowds and traffic put the mesh into their own.

static var _mat: ShaderMaterial
var follow: Node3D
var half := Vector2(0.6, 1.3)
var middle := 0.0                    ## metres behind the origin


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://world/shaders/shade.gdshader")
		_mat.render_priority = 1         # over the paint of the road
	return _mat


## `box` as the thing stands: its sides and its height. Lies 2 cm over y = 0.
static func add_to(m: ArrayMesh, box: AABB, is_round := false) -> void:
	var a := []; a.resize(Mesh.ARRAY_MAX)
	var c := box.get_center(); var h := Vector2(box.size.x, box.size.z) * 0.5
	var v := PackedVector3Array(); var uv := PackedVector2Array(); var uv2 := PackedVector2Array(); var col := PackedColorArray()
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		v.append(Vector3(c.x + q.x * (h.x + 2.5), 0.02, c.z + q.y * (h.y + 2.5))); uv.append(q); uv2.append(h); col.append(Color(clampf(box.end.y / 4.0, 0.0, 1.0), 1.0 if is_round else 0.0, 0))
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_TEX_UV2] = uv2; a[Mesh.ARRAY_COLOR] = col; a[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 0, 2, 3])
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(m.get_surface_count() - 1, material())


static func person_mesh() -> ArrayMesh:
	var m := ArrayMesh.new()
	add_to(m, AABB(Vector3(-0.24, 0, -0.19), Vector3(0.48, 1.62, 0.38)), true)
	return m


static func under(thing: Node3D, box: AABB) -> ShadeCard:
	var c := ShadeCard.new(); var m := ArrayMesh.new()
	add_to(m, AABB(Vector3(-box.size.x * 0.5, 0, -box.size.z * 0.5), box.size)); c.mesh = m
	c.follow = thing; c.middle = box.get_center().z; c.top_level = true
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; c.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF; c.process_priority = 90
	return c


## Real shadows on: only the soft dark right under the thing. Off: the sun's shadow too.
static func light(to_sun: Vector3, strength: float, real_shadows: bool) -> void:
	var m := material(); var o := -to_sun / maxf(to_sun.y, 0.42); o.y = 0.0
	m.set_shader_parameter("sun_off", o); m.set_shader_parameter("cast", 0.0 if real_shadows else 0.52 * clampf(strength, 0.0, 1.0)); m.set_shader_parameter("contact", 0.42 if real_shadows else 0.58)


## A bike leans and a car nods; what lies on the road does neither.
func _process(_dt: float) -> void:
	if follow == null: return
	var t := follow.get_global_transform_interpolated(); var z := t.basis.z; var x := Vector3.UP.cross(z)
	if x.length_squared() < 0.05: visible = false; return
	x = x.normalized(); z = z.normalized()
	visible = t.basis.y.y > 0.5
	global_transform = Transform3D(Basis(x, z.cross(x), z), t.origin + z * middle)
