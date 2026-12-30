class_name MiniMap
extends Control
## Round heading-up map: the streets around, the route in marigold and the stop. The streets are one small picture that
## is made again only when the player has driven out of its middle, so a turning map costs one textured disc.

const WIDTH := 176.0
const NEAR := 130.0  ## metres from the player to the top edge, when the next turn is close
const FAR := 420.0
const RIM := 5.0
const PICTURE := 512
var reach := NEAR
var want_reach := NEAR
var guide: TurnGuide
var player := Transform3D.IDENTITY
var stop := Vector3.ZERO
var has_stop := false
var streets: RoadLayout            ## none: only the route is drawn
var _last: Array = []
var _view: SubViewport
var _paper: Node2D
var _middle := Vector2.INF          ## of the street picture, in metres
var _span := 0.0                    ## metres from edge to edge of the picture


func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, WIDTH)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Zooms so that the next turn is always on the map.
func show_until(metres: float) -> void:
	want_reach = clampf(metres * 1.25, NEAR, FAR)


func _process(delta: float) -> void:
	reach = lerpf(reach, want_reach, 1.0 - exp(-delta * 6.0))


func _me() -> Vector2: return Vector2(size.x * 0.5, size.y * 0.66)
func _scale() -> float: return size.y * 0.64 / reach


func _heading() -> float:
	var f := -player.basis.z
	return Vector2(f.x, f.z).angle() + PI * 0.5


func to_map(p: Vector3) -> Vector2:
	var d := p - player.origin
	return _me() + Vector2(d.x, d.z).rotated(-_heading()) * _scale()


## Asks for a new picture only when the player has visibly moved, turned or zoomed.
func follow(t: Transform3D) -> void:
	var f := -t.basis.z
	var now := [t.origin.snapped(Vector3.ONE * 0.4), snappedf(atan2(f.x, f.z), 0.008), snappedf(reach, 0.8), stop, has_stop, guide.version if guide != null else 0]
	player = t
	if now == _last: return
	_last = now
	if streets != null: _keep_streets()
	queue_redraw()


func _keep_streets() -> void:
	var at := Vector2(player.origin.x, player.origin.z)
	var need := reach * 1.35
	if _view != null and at.distance_to(_middle) + need < _span * 0.5 and _span < reach * 9.0: return
	if _view == null:
		_view = SubViewport.new()
		_view.size = Vector2i(PICTURE, PICTURE)
		_view.disable_3d = true
		_view.transparent_bg = true
		_view.msaa_2d = Viewport.MSAA_4X
		add_child(_view)
		_paper = Node2D.new()
		_paper.draw.connect(_draw_streets)
		_view.add_child(_paper)
	_middle = at
	_span = maxf(need, want_reach * 1.35) * 2.0 + 260.0
	_paper.queue_redraw()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE


func _draw_streets() -> void:
	var k := PICTURE / _span
	var box := Rect2(_middle - Vector2.ONE * _span * 0.5, Vector2.ONE * _span)
	for under: bool in [true, false]:
		for e: RoadLayout.Edge in streets.edges:
			var a := e.pts[0]; var b := e.pts[-1]
			if not box.grow(e.length * 0.5 + 20.0).has_point((a + b) * 0.5): continue
			var line := PackedVector2Array()
			for p in e.pts: line.append((p - box.position) * k)
			var w := maxf(e.half * 2.0 * k, 3.0)
			_paper.draw_polyline(line, Color(0.02, 0.03, 0.08, 0.9) if under else Color(0.52, 0.58, 0.74), w + 3.0 if under else w)
			if not under: for q: Vector2 in [line[0], line[-1]]: _paper.draw_circle(q, w * 0.5, Color(0.52, 0.58, 0.74))


func _draw() -> void:
	var c := size * 0.5
	var r := size.x * 0.5
	var m := UiMesh.new()
	m.glass(Rect2(Vector2.ZERO, size), r, Color(0.055, 0.07, 0.15, 0.80))
	m.draw(self)
	if _view != null:
		var pts := PackedVector2Array(); var uvs := PackedVector2Array(); var head := _heading(); var from := _me(); var at := Vector2(player.origin.x, player.origin.z)
		for i in 40:
			var p := c + Vector2.from_angle(TAU * i / 40.0) * (r - RIM)
			pts.append(p)
			uvs.append(((at + ((p - from) / _scale()).rotated(head)) - _middle) / _span + Vector2(0.5, 0.5))
		draw_colored_polygon(pts, Color(1, 1, 1, 0.92), uvs, _view.get_texture())
	m = UiMesh.new()
	var me := _me()
	if guide != null and guide.route.size() > 1:
		var from := guide.ahead()
		var pts := PackedVector2Array([to_map(from.point)])
		for i in range(int(from.index), guide.route.size()):
			pts.append(to_map(guide.route[i]))
			if guide.route[i].distance_to(player.origin) > reach * 2.2: break
		pts = _inside(pts, c, r - RIM - 5.0)
		if pts.size() > 1 and _length(pts) > 2.0:
			m.stroke(pts, 11.0, Color(0.25, 0.13, 0.0, 0.85))
			m.stroke(pts, 7.0, UiKit.MARIGOLD)
	if has_stop:
		var q := to_map(stop)
		if q.distance_to(c) > r - 20.0: q = c + (q - c).normalized() * (r - 20.0)
		_kite(m, q, 17.0, UiKit.IVORY)
		_kite(m, q, 12.0, UiKit.KITE)
	m.disc(me + Vector2(0, 1), 17.0, Color(1, 1, 1, 0.16))
	m.poly(PackedVector2Array([me + Vector2(0, -16), me + Vector2(12, 12), me + Vector2(0, 6), me + Vector2(-12, 12)]), UiKit.IVORY)
	m.poly(PackedVector2Array([me + Vector2(0, -9), me + Vector2(7, 7), me + Vector2(0, 3.5), me + Vector2(-7, 7)]), UiKit.INDIGO_LIFT)
	m.arc(c, r - 2.5, 0, TAU, 72, 3.0, Color(1, 1, 1, 0.34))
	var n := c + Vector2.UP.rotated(-_heading()) * (r - 13.0)
	m.disc(n, 10.0, UiKit.KITE)
	m.draw(self)
	var font := UiKit.number_font()
	draw_string(font, n + Vector2(-font.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x * 0.5, 6), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 17, UiKit.IVORY)


## The part of a line from its start to where it first leaves the circle.
static func _inside(pts: PackedVector2Array, c: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size():
		if pts[i].distance_to(c) <= r: out.append(pts[i]); continue
		if out.is_empty(): continue
		var hit := Geometry2D.segment_intersects_circle(out[-1], pts[i], c, r)
		if hit >= 0.0: out.append(out[-1].lerp(pts[i], hit))
		break
	return out


static func _length(pts: PackedVector2Array) -> float:
	var l := 0.0
	for i in pts.size() - 1: l += pts[i].distance_to(pts[i + 1])
	return l


func _kite(m: UiMesh, at: Vector2, s: float, c: Color) -> void:
	m.poly(PackedVector2Array([at + Vector2(0, -s), at + Vector2(s * 0.8, -s * 0.1), at + Vector2(0, s), at + Vector2(-s * 0.8, -s * 0.1)]), c)
