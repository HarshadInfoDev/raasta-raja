class_name TurnCard
extends Control
## Next turn as one slim strip in the top corner: arrow, distance, what to do now and where.

const WIDE := Vector2(404, 84)
var turn := "none"
var distance_label: Label
var status_label: Label
var place_label: Label


func _init() -> void:
	size = WIDE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	distance_label = _line("LightStrongLabel", 38)
	distance_label.add_theme_font_override("font", UiKit.number_font())
	status_label = _line("LightLabel", 23)
	status_label.add_theme_color_override("font_color", UiKit.MARIGOLD)
	place_label = _line("LightStrongLabel", 24)
	_arrange(false, false)


func _line(kind: String, fs: int) -> Label:
	var l := UiKit.label("", kind)
	l.add_theme_font_size_override("font_size", fs)
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	add_child(l)
	return l


## With no route only the status stands there, and the strip shrinks to fit it.
func show_state(new_turn: String, distance: String, status: String, place: String) -> void:
	var guided := new_turn != "none"
	var longer := distance.length() != distance_label.text.length()
	distance_label.text = distance
	status_label.text = status
	place_label.text = place
	if turn != new_turn or place_label.visible != (place != "") or longer: turn = new_turn; _arrange(guided, place != "")


func _arrange(guided: bool, placed: bool) -> void:
	distance_label.visible = guided
	place_label.visible = placed
	var left := 86.0 if guided else 20.0
	var w := UiKit.number_font().get_string_size(distance_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 38).x + 14.0 if guided else 0.0
	distance_label.position = Vector2(left, -1); distance_label.size = Vector2(w, 48)
	status_label.position = Vector2(left + w, 9 if guided else 8); status_label.size = Vector2(WIDE.x - left - w - 14.0, 36)
	place_label.position = Vector2(left, 46 if guided else 38); place_label.size = Vector2(WIDE.x - left - 14.0, 36)
	size = Vector2(WIDE.x, WIDE.y if guided or placed else 52.0)
	queue_redraw()


func _draw() -> void:
	var m := UiMesh.new()
	m.glass(Rect2(Vector2.ZERO, size), 24.0)
	if turn != "none":
		m.plate(Rect2(9, 9, 66, 66), UiKit.MARIGOLD, 18)
		add_arrow(m, Rect2(14, 13, 56, 58), turn, UiKit.INDIGO_DEEP)
	m.draw(self)


static func add_arrow(m: UiMesh, r: Rect2, kind: String, color: Color) -> void:
	var u := minf(r.size.x, r.size.y) / 10.0
	var o := r.get_center() - Vector2(5, 5) * u
	var w := 1.9 * u
	var pts: PackedVector2Array
	var tip: Vector2
	var dir: Vector2
	match kind:
		"left", "right":
			pts = [Vector2(6.6, 9.3), Vector2(6.6, 5.2), Vector2(5.4, 4.0), Vector2(3.6, 4.0)]
			tip = Vector2(0.4, 4.0)
			dir = Vector2.LEFT
		"uturn":
			pts = [Vector2(7.6, 9.3), Vector2(7.6, 3.4), Vector2(6.2, 2.0), Vector2(4.4, 2.0), Vector2(3.0, 3.4), Vector2(3.0, 5.4)]
			tip = Vector2(3.0, 9.0)
			dir = Vector2.DOWN
		"arrive":
			m.poly(PackedVector2Array([o + Vector2(5, 0.4) * u, o + Vector2(8.4, 4) * u, o + Vector2(5, 9.7) * u, o + Vector2(1.6, 4) * u]), color)
			m.poly(PackedVector2Array([o + Vector2(5, 2.4) * u, o + Vector2(6.4, 3.9) * u, o + Vector2(5, 5.4) * u, o + Vector2(3.6, 3.9) * u]), UiKit.MARIGOLD)
			return
		_:
			pts = [Vector2(5, 9.3), Vector2(5, 4.0)]
			tip = Vector2(5, 0.5)
			dir = Vector2.UP
	var flip := kind == "right"
	var out := PackedVector2Array()
	for p in pts: out.append(o + (Vector2(10.0 - p.x, p.y) if flip else p) * u)
	if flip:
		tip.x = 10.0 - tip.x
		dir.x = -dir.x
	m.stroke(out, w, color)
	var n := dir.orthogonal()
	m.poly(PackedVector2Array([o + tip * u, o + (tip - dir * 3.8 + n * 2.9) * u, o + (tip - dir * 3.8 - n * 2.9) * u]), color)
