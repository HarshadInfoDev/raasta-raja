class_name MiniMap
extends Control
## Heading-up map of the route ahead. Only the route is drawn, so it reads at a glance.

const NEAR := 130.0  ## metres from the player to the top edge, when the next turn is close
const FAR := 560.0
var reach := NEAR
var want_reach := NEAR
var guide: TurnGuide
var player := Transform3D.IDENTITY
var stop := Vector3.ZERO
var has_stop := false


func _init() -> void:
	custom_minimum_size = Vector2(206, 206)
	size = custom_minimum_size
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


## Zooms so that the next turn is always on the map.
func show_until(metres: float) -> void:
	want_reach = clampf(metres * 1.25, NEAR, FAR)


func _process(delta: float) -> void:
	reach = lerpf(reach, want_reach, 1.0 - exp(-delta * 6.0))


func _scale() -> float:
	return size.y * 0.72 / reach


func to_map(p: Vector3) -> Vector2:
	var d := p - player.origin
	var f := -player.basis.z
	var head := Vector2(f.x, f.z).angle() + PI * 0.5
	return Vector2(size.x * 0.5, size.y * 0.72) + Vector2(d.x, d.z).rotated(-head) * _scale()


func _draw() -> void:
	draw_style_box(UiKit.plate(UiKit.INDIGO_DEEP, 20), Rect2(Vector2.ZERO, size))
	var me := Vector2(size.x * 0.5, size.y * 0.72)
	for ring in [50.0, 100.0]:
		draw_arc(me, ring * _scale(), PI * 1.05, PI * 1.95, 40, Color(UiKit.INDIGO_LIFT, 0.6), 2.0, true)
	if guide != null and guide.route.size() > 1:
		var from := guide.ahead()
		var pts := PackedVector2Array([to_map(from.point)])
		for i in range(int(from.index), guide.route.size()):
			pts.append(to_map(guide.route[i]))
			if guide.route[i].distance_to(player.origin) > reach * 2.5: break
		if pts.size() > 1 and _length(pts) > 2.0:
			draw_polyline(pts, UiKit.IVORY, 15.0, true)
			draw_polyline(pts, UiKit.MARIGOLD_DEEP, 9.0, true)
	if has_stop:
		var q := to_map(stop).clamp(Vector2(24, 28), size - Vector2(24, 24))
		_kite(q, 17.0, UiKit.IVORY)
		_kite(q, 12.0, UiKit.KITE)
	draw_colored_polygon(PackedVector2Array([me + Vector2(0, -20), me + Vector2(15, 15), me + Vector2(0, 7), me + Vector2(-15, 15)]), UiKit.IVORY)
	draw_colored_polygon(PackedVector2Array([me + Vector2(0, -12), me + Vector2(9, 9), me + Vector2(0, 4), me + Vector2(-9, 9)]), UiKit.INDIGO)
	var edge := UiKit.framed(Color.TRANSPARENT, UiKit.INDIGO_LIFT, 3, 20)
	edge.draw_center = false
	draw_style_box(edge, Rect2(Vector2.ZERO, size))


static func _length(pts: PackedVector2Array) -> float:
	var l := 0.0
	for i in pts.size() - 1: l += pts[i].distance_to(pts[i + 1])
	return l


func _kite(at: Vector2, s: float, c: Color) -> void:
	draw_colored_polygon(PackedVector2Array([at + Vector2(0, -s), at + Vector2(s * 0.8, -s * 0.1), at + Vector2(0, s), at + Vector2(-s * 0.8, -s * 0.1)]), c)
