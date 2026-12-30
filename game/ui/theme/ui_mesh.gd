class_name UiMesh
extends RefCounted
## Collects flat shapes with soft edges into one triangle list, so a whole widget is one draw call.
## Later shapes cover earlier ones. Add everything, then call draw() inside _draw().

const CORNER := 5       ## steps in each round corner

static var px := 1.0  ## one physical pixel in canvas units; the HUD sets it when the window changes

var _points := PackedVector2Array()
var _colors := PackedColorArray()
var _index := PackedInt32Array()


func draw(on: CanvasItem) -> void:
	if _index.is_empty(): return
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), _index, _points, _colors)


func rect(r: Rect2, color: Color) -> void:
	_fill(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]), color)


## Any simple outline, with a one pixel soft edge.
func poly(outline: PackedVector2Array, color: Color) -> void:
	var clockwise := _area(outline) > 0.0
	_ring(_grow(outline, -0.5 * px, clockwise), _grow(outline, 0.5 * px, clockwise), color, Color(color, 0.0))
	_fill(_grow(outline, -0.5 * px, clockwise), color)


## A pane of smoked glass: a soft shadow round it, a little darker towards the bottom, and a thin bright rim.
func glass(r: Rect2, radius: float, fill := UiKit.GLASS, line := UiKit.GLASS_LINE) -> void:
	_ring(chamfer(r.grow(-2.0), radius - 2.0), chamfer(Rect2(r.position + Vector2(-9, -6), r.size + Vector2(18, 21)), radius + 9.0), Color(0, 0, 0, 0.26), Color(0, 0, 0, 0))
	var inner := chamfer(r.grow(-1.5), radius - 1.5)
	var base := _points.size()
	_fill(inner, fill)
	for i in range(base, _points.size()):
		var u := (_points[i].y - r.position.y) / maxf(r.size.y, 1.0)
		_colors[i] = Color(fill.lightened(0.10 * (1.0 - u)), clampf(fill.a * lerpf(0.88, 1.14, u), 0.0, 1.0))
	var outer := chamfer(r, radius)
	_ring(_grow(outer, -0.5 * px), _grow(outer, 0.5 * px), line, Color(line, 0.0))
	_ring(inner, _grow(outer, -0.5 * px), line, line)


## A panel with round corners, the same shape as UiKit.plate() and UiKit.framed().
func plate(r: Rect2, fill: Color, cut: float, line := Color.TRANSPARENT, width: float = 0.0) -> void:
	var outer := chamfer(r, cut)
	var edge := line if width > 0.0 else fill
	_ring(_grow(outer, -0.5 * px), _grow(outer, 0.5 * px), edge, Color(edge, 0.0))
	if width <= 0.0:
		_fill(_grow(outer, -0.5 * px), fill)
		return
	var inner := chamfer(r.grow(-width), maxf(cut - width, 0.0))
	_ring(inner, _grow(outer, -0.5 * px), line, line)
	_fill(inner, fill)


func disc(c: Vector2, radius: float, color: Color) -> void:
	poly(_circle(c, radius, 0.0, TAU, 64).slice(0, 64), color)


func arc(c: Vector2, radius: float, from: float, to: float, steps: int, width: float, color: Color) -> void:
	var closed := is_equal_approx(to - from, TAU)
	var pts := _circle(c, radius, from, to, steps)
	stroke(pts.slice(0, steps) if closed else pts, width, color, closed)


func line(a: Vector2, b: Vector2, width: float, color: Color) -> void:
	stroke(PackedVector2Array([a, b]), width, color)


func stroke(pts: PackedVector2Array, width: float, color: Color, closed: bool = false) -> void:
	var n := pts.size()
	if n < 2: return
	var base := _points.size()
	var clear := Color(color, 0.0)
	var half := width * 0.5
	var core := maxf(half - 0.5 * px, 0.0)
	for i in n:
		var a := pts[posmod(i - 1, n)] if closed or i > 0 else pts[i]
		var b := pts[(i + 1) % n] if closed or i < n - 1 else pts[i]
		var out := _miter(pts[i] - a, b - pts[i])
		_points.append_array([pts[i] + out * (half + 0.5 * px), pts[i] + out * core, pts[i] - out * core, pts[i] - out * (half + 0.5 * px)])
		_colors.append_array([clear, color, color, clear])
	for i in (n if closed else n - 1):
		var p := base + i * 4
		var q := base + ((i + 1) % n) * 4
		for k in 3: _index.append_array([p + k, q + k, q + k + 1, p + k, q + k + 1, p + k + 1])


## A rectangle with round corners, clockwise. Every radius gives the same number of points.
static func chamfer(r: Rect2, cut: float) -> PackedVector2Array:
	var k := clampf(cut, 0.6, maxf(minf(r.size.x, r.size.y) * 0.5 - 0.8, 0.6))
	var out := PackedVector2Array()
	for c in 4:
		var at := Vector2(r.position.x + k if c in [0, 3] else r.end.x - k, r.position.y + k if c < 2 else r.end.y - k)
		for i in CORNER + 1: out.append(at + Vector2.from_angle(PI + (c + float(i) / CORNER) * PI * 0.5) * k)
	return out


static func _circle(c: Vector2, radius: float, from: float, to: float, steps: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in steps + 1: out.append(c + Vector2.from_angle(lerpf(from, to, float(i) / steps)) * radius)
	return out


## Unit offset to the left of travel, stretched so that both edges of a corner stay parallel.
static func _miter(into: Vector2, away: Vector2) -> Vector2:
	var a := into.normalized() if into.length_squared() > 0.0 else away.normalized()
	var b := away.normalized() if away.length_squared() > 0.0 else a
	var na := Vector2(a.y, -a.x)
	var m := na + Vector2(b.y, -b.x)
	if m.length_squared() < 0.05: return na
	m = m.normalized()
	return m / maxf(m.dot(na), 0.35)


## Moves every edge outwards by `by`. The outline runs clockwise on the screen unless said otherwise.
static func _grow(outline: PackedVector2Array, by: float, clockwise: bool = true) -> PackedVector2Array:
	var n := outline.size()
	var out := PackedVector2Array()
	for i in n:
		var p := outline[i]
		out.append(p + _miter(p - outline[posmod(i - 1, n)], outline[(i + 1) % n] - p) * (by if clockwise else -by))
	return out


## Positive when the outline runs clockwise on the screen, where y points down.
static func _area(outline: PackedVector2Array) -> float:
	var sum := 0.0
	for i in outline.size(): sum += outline[i].cross(outline[(i + 1) % outline.size()])
	return sum


func _ring(inner: PackedVector2Array, outer: PackedVector2Array, inside: Color, outside: Color) -> void:
	var n := inner.size()
	var base := _points.size()
	for i in n:
		_points.append_array([inner[i], outer[i]])
		_colors.append_array([inside, outside])
	for i in n:
		var p := base + i * 2
		var q := base + ((i + 1) % n) * 2
		_index.append_array([p, p + 1, q + 1, p, q + 1, q])


func _fill(outline: PackedVector2Array, color: Color) -> void:
	var base := _points.size()
	var tris := Geometry2D.triangulate_polygon(outline)
	if tris.is_empty(): push_error("UiMesh: outline cannot be filled")
	_points.append_array(outline)
	for i in outline.size(): _colors.append(color)
	for t in tris: _index.append(base + t)
