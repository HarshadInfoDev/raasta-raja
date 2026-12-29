class_name MeshBuf
extends RefCounted
## Geometry collected as quads only, so prefabs can be merged with native packed-array calls and one shared
## index pattern fits every mesh. The texture layer travels in the vertex colour's alpha.

## Slices of city_albedo / city_nr, then the sign sheet, then special behaviours of city.gdshader.
const PLAIN := 0
const PLASTER := 1
const LIME := 2
const CONCRETE := 3
const BRICK := 4
const SHUTTER := 5
const WOOD := 6
const CARVED := 7
const WINDOW := 8
const OLD_WINDOW := 9
const GROCERY := 10
const CLOTH_SHOP := 11
const MEDICAL := 12
const PAVER := 13
const DIRT := 14
const TIN := 15
const KERB := 16
const ROOF := 17
const POSTERS := 18
const BARK := 19
const CLOTH := 20
const GLASS := 21
const STONE := 22
const DOOR := 23
const SIGNS := 24        ## 24..27 are sign sheet slices 0..3
const COW := 28          ## plain, legs swing with the instance phase
const LAMP := 29         ## glows at night only
const PAINT := 30        ## takes the instance tint
const LIGHT := 31        ## always glows
const NEON := 32         ## sign sheet slice 4, glows strongly at night
const STEP := 5.0        ## alpha steps between layers, same number in city.gdshader
## Metres covered by one repeat of each tiling slice.
const TILE: PackedFloat32Array = [1.5, 3.0, 3.0, 3.0, 1.92, 1.6, 1.2, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 2.0, 3.0, 1.5, 1.0, 4.0, 3.0, 1.0, 1.5, 1.0, 2.4, 1.0]

var v: PackedVector3Array = []
var n: PackedVector3Array = []
var uv: PackedVector2Array = []
var c: PackedColorArray = []
static var _pattern: PackedInt32Array = []

static func lay(col: Color, layer: int) -> Color: return Color(col.r, col.g, col.b, layer * STEP / 255.0)
static func shade(col: Color, k: float) -> Color: return Color(col.r * k, col.g * k, col.b * k, col.a)

func quads() -> int: return v.size() / 4

## Corners as seen from the front: bottom left, bottom right, top right, top left.
func quad(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, bottom: Color, top: Color) -> void:
	var nn := (cc - a).cross(d - b).normalized()      # diagonals, so three-cornered quads work too
	v.append(a); v.append(b); v.append(cc); v.append(d)
	n.append(nn); n.append(nn); n.append(nn); n.append(nn)
	uv.append(ua); uv.append(ub); uv.append(uc); uv.append(ud)
	c.append(bottom); c.append(bottom); c.append(top); c.append(top)

## Same, but flips itself to look along `face`.
func quad_to(face: Vector3, a: Vector3, b: Vector3, cc: Vector3, d: Vector3, ua: Vector2, ub: Vector2, uc: Vector2, ud: Vector2, ca: Color, cd: Color) -> void:
	if (cc - a).cross(d - b).dot(face) >= 0.0: quad(a, b, cc, d, ua, ub, uc, ud, ca, cd)
	else:
		quad(b, a, d, cc, ub, ua, ud, uc, ca, cd)

## Picture quad: the whole slice (or uvr part of it) once.
func pic(a: Vector3, b: Vector3, cc: Vector3, d: Vector3, col: Color, uvr: Rect2 = Rect2(0, 0, 1, 1)) -> void:
	quad(a, b, cc, d, Vector2(uvr.position.x, uvr.end.y), uvr.end, Vector2(uvr.end.x, uvr.position.y), uvr.position, col, col)

## Rectangle in a plane parallel to XY at depth z, facing +Z, with real-scale texture.
func wall(x0: float, x1: float, y0: float, y1: float, z: float, col: Color, layer: int, low: float = 1.0) -> void:
	var t := TILE[layer]
	var k := lay(col, layer)
	quad(Vector3(x0, y0, z), Vector3(x1, y0, z), Vector3(x1, y1, z), Vector3(x0, y1, z), Vector2(x0, -y0) / t, Vector2(x1, -y0) / t, Vector2(x1, -y1) / t, Vector2(x0, -y1) / t, shade(k, low), k)

## Axis box with real-scale texture. skip: letters of faces to leave out, from "lrudfb" (f is +Z).
func box(lo: Vector3, hi: Vector3, col: Color, layer: int, skip: String = "") -> void:
	var t := TILE[layer] if layer < 24 else 1.0
	var k := lay(col, layer)
	var s := (hi - lo) / t
	var o := Vector2(lo.x + lo.z, -lo.y) / t
	var w := Vector2(s.x, 0); var h := Vector2(0, -s.y); var d := Vector2(s.z, 0); var dv := Vector2(0, -s.z)
	var A := lo; var B := Vector3(hi.x, lo.y, lo.z); var C := Vector3(hi.x, hi.y, lo.z); var D := Vector3(lo.x, hi.y, lo.z)
	var E := Vector3(lo.x, lo.y, hi.z); var F := Vector3(hi.x, lo.y, hi.z); var G := hi; var H := Vector3(lo.x, hi.y, hi.z)
	if not "f" in skip: quad(E, F, G, H, o, o + w, o + w + h, o + h, k, k)
	if not "b" in skip: quad(B, A, D, C, o, o + w, o + w + h, o + h, k, k)
	if not "l" in skip: quad(A, E, H, D, o, o + d, o + d + h, o + h, k, k)
	if not "r" in skip: quad(F, B, C, G, o, o + d, o + d + h, o + h, k, k)
	if not "u" in skip: quad(H, G, C, D, o, o + w, o + w + dv, o + dv, k, k)
	if not "d" in skip: var u := shade(k, 0.55); quad(A, B, F, E, o, o + w, o + w + dv, o + dv, u, u)

## Tapered tube between two points.
func tube(p0: Vector3, p1: Vector3, r0: float, r1: float, sides: int, col: Color, layer: int, cap: bool = false) -> void:
	var ax := (p1 - p0).normalized()
	var x := ax.cross(Vector3.RIGHT if absf(ax.x) < 0.8 else Vector3.UP).normalized()
	var y := ax.cross(x)
	var k := lay(col, layer)
	var t := TILE[layer] if layer < 24 else 1.0
	var l := p0.distance_to(p1) / t
	for i in sides:
		var a0 := TAU * i / sides; var a1 := TAU * (i + 1) / sides
		var d0 := x * cos(a0) + y * sin(a0); var d1 := x * cos(a1) + y * sin(a1)
		var u0 := r0 * a0 / t; var u1 := r0 * a1 / t
		v.append(p0 + d0 * r0); v.append(p0 + d1 * r0); v.append(p1 + d1 * r1); v.append(p1 + d0 * r1)
		n.append(d0); n.append(d1); n.append(d1); n.append(d0)
		uv.append(Vector2(u0, 0)); uv.append(Vector2(u1, 0)); uv.append(Vector2(u1, -l)); uv.append(Vector2(u0, -l))
		for q in 4: c.append(k)
	if cap:
		for i in range(0, sides, 2):
			var a0 := TAU * i / sides; var a1 := TAU * (i + 1) / sides; var a2 := TAU * (i + 2) / sides
			quad(p1, p1 + (x * cos(a0) + y * sin(a0)) * r1, p1 + (x * cos(a1) + y * sin(a1)) * r1, p1 + (x * cos(a2) + y * sin(a2)) * r1, Vector2.ZERO, Vector2(0.1, 0), Vector2(0.1, 0.1), Vector2(0, 0.1), k, k)

## Skin over rings that all have the same number of points, with smooth normals. Rings run clockwise when
## seen from the start of the loft. pick(normal, ring, point) may return another colour + layer.
func loft(rings: Array[PackedVector3Array], col: Color, layer: int, closed: bool = true, pick: Callable = Callable()) -> void:
	var m := rings[0].size(); var r := rings.size()
	var nm: Array[PackedVector3Array] = []
	for i in r:
		var row: PackedVector3Array = []
		for j in m:
			var a := rings[mini(i + 1, r - 1)][j] - rings[maxi(i - 1, 0)][j]
			var b := rings[i][(j + 1) % m if closed else mini(j + 1, m - 1)] - rings[i][(j + m - 1) % m if closed else maxi(j - 1, 0)]
			row.append(b.cross(a).normalized())
		nm.append(row)
	var k := lay(col, layer)
	for i in r - 1:
		for j in (m if closed else m - 1):
			var j1 := (j + 1) % m
			var kk := k
			var flat := (nm[i][j] + nm[i][j1] + nm[i + 1][j] + nm[i + 1][j1]).normalized()
			if pick.is_valid(): kk = pick.call(flat, i, j)
			v.append(rings[i][j]); v.append(rings[i][j1]); v.append(rings[i + 1][j1]); v.append(rings[i + 1][j])
			n.append(nm[i][j]); n.append(nm[i][j1]); n.append(nm[i + 1][j1]); n.append(nm[i + 1][j])
			uv.append(Vector2(j, i) * 0.3); uv.append(Vector2(j + 1, i) * 0.3); uv.append(Vector2(j + 1, i + 1) * 0.3); uv.append(Vector2(j, i + 1) * 0.3)
			for q in 4: c.append(kk)

func add(p: MeshBuf, t: Transform3D) -> void:
	v.append_array(t * p.v)
	n.append_array(Transform3D(t.basis.orthonormalized(), Vector3.ZERO) * p.n)
	uv.append_array(p.uv); c.append_array(p.c)

## Copy with the paint layer replaced by a fixed colour, for parked vehicles merged into the street.
func painted(col: Color) -> MeshBuf:
	var o := MeshBuf.new()
	o.v = v.duplicate(); o.n = n.duplicate(); o.uv = uv.duplicate(); o.c = c.duplicate()
	for i in o.c.size():
		if roundi(o.c[i].a * 255.0 / STEP) == PAINT: o.c[i] = lay(col * o.c[i].r, PLAIN)
	return o

static func pattern(q: int) -> PackedInt32Array:
	if _pattern.size() < q * 6:
		var i := _pattern.size() / 6
		var want := maxi(q, 4096)
		_pattern.resize(want * 6)
		while i < want:
			var o := i * 6; var b := i * 4
			_pattern[o] = b; _pattern[o + 1] = b + 3; _pattern[o + 2] = b + 2
			_pattern[o + 3] = b; _pattern[o + 4] = b + 2; _pattern[o + 5] = b + 1
			i += 1
	return _pattern.slice(0, q * 6)

func surface(mesh: ArrayMesh, mat: Material) -> void:
	if v.is_empty(): return
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = pattern(quads())
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	mesh.surface_set_material(mesh.get_surface_count() - 1, mat)

func faces() -> PackedVector3Array:
	var o: PackedVector3Array = []
	o.resize(quads() * 6)
	for i in quads():
		var b := i * 4; var k := i * 6
		o[k] = v[b]; o[k + 1] = v[b + 3]; o[k + 2] = v[b + 2]; o[k + 3] = v[b]; o[k + 4] = v[b + 2]; o[k + 5] = v[b + 1]
	return o
