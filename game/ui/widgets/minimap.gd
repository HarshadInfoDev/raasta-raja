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
var _last: Array = []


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


## Asks for a new picture only when the player has visibly moved, turned or zoomed.
func follow(t: Transform3D) -> void:
	var f := -t.basis.z
	var now := [t.origin.snapped(Vector3.ONE * 0.2), snappedf(atan2(f.x, f.z), 0.004), snappedf(reach, 0.5), stop, has_stop, guide.version if guide != null else 0]
	player = t
	if now == _last: return
	_last = now
	queue_redraw()


func _draw() -> void:
	var m := UiMesh.new()
	var box := Rect2(Vector2.ZERO, size)
	m.plate(box, UiKit.INDIGO_DEEP, 20)
	var me := Vector2(size.x * 0.5, size.y * 0.72)
	for ring in [50.0, 100.0]:
		m.arc(me, ring * _scale(), PI * 1.05, PI * 1.95, 40, 2.0, Color(UiKit.INDIGO_LIFT, 0.6))
	if guide != null and guide.route.size() > 1:
		var from := guide.ahead()
		var pts := PackedVector2Array([to_map(from.point)])
		for i in range(int(from.index), guide.route.size()):
			pts.append(to_map(guide.route[i]))
			if guide.route[i].distance_to(player.origin) > reach * 1.6: break
		if pts.size() > 1 and _length(pts) > 2.0:
			m.stroke(pts, 15.0, UiKit.IVORY)
			m.stroke(pts, 9.0, UiKit.MARIGOLD_DEEP)
	if has_stop:
		var q := to_map(stop).clamp(Vector2(24, 28), size - Vector2(24, 24))
		_kite(m, q, 17.0, UiKit.IVORY)
		_kite(m, q, 12.0, UiKit.KITE)
	m.poly(PackedVector2Array([me + Vector2(0, -20), me + Vector2(15, 15), me + Vector2(0, 7), me + Vector2(-15, 15)]), UiKit.IVORY)
	m.poly(PackedVector2Array([me + Vector2(0, -12), me + Vector2(9, 9), me + Vector2(0, 4), me + Vector2(-9, 9)]), UiKit.INDIGO)
	m.stroke(UiMesh.chamfer(box.grow(-1.5), 19.0), 3.0, UiKit.INDIGO_LIFT, true)
	m.draw(self)


static func _length(pts: PackedVector2Array) -> float:
	var l := 0.0
	for i in pts.size() - 1: l += pts[i].distance_to(pts[i + 1])
	return l


func _kite(m: UiMesh, at: Vector2, s: float, c: Color) -> void:
	m.poly(PackedVector2Array([at + Vector2(0, -s), at + Vector2(s * 0.8, -s * 0.1), at + Vector2(0, s), at + Vector2(-s * 0.8, -s * 0.1)]), c)
