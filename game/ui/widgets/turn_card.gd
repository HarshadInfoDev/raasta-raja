class_name TurnCard
extends Control
## Next turn: a painted arrow, the distance, and one line that says what to do now.

var turn := "none"
var distance_label: Label
var status_label: Label
var place_label: Label


func _init() -> void:
	size = Vector2(330, 206)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	distance_label = UiKit.label("", "LightTitleLabel")
	distance_label.position = Vector2(126, 18)
	distance_label.size = Vector2(196, 74)
	status_label = UiKit.label("", "LightStrongLabel")
	status_label.position = Vector2(18, 108)
	status_label.size = Vector2(300, 42)
	status_label.add_theme_font_size_override("font_size", 28)
	status_label.add_theme_color_override("font_color", UiKit.MARIGOLD)
	place_label = UiKit.label("", "LightLabel")
	place_label.position = Vector2(18, 148)
	place_label.size = Vector2(300, 42)
	place_label.add_theme_font_size_override("font_size", 27)
	for l: Label in [distance_label, status_label, place_label]:
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.clip_text = true
		add_child(l)


## With no route only the status line shows, and the card shrinks to fit it.
func show_state(new_turn: String, distance: String, status: String, place: String) -> void:
	var guided := new_turn != "none"
	distance_label.text = distance
	distance_label.visible = guided
	status_label.text = status
	place_label.text = place
	place_label.visible = place != ""
	var top := 108.0 if guided else 14.0
	status_label.position.y = top
	place_label.position.y = top + 40.0
	var h := top + (98.0 if place != "" else 56.0)
	if turn != new_turn or not is_equal_approx(size.y, h):
		turn = new_turn
		size.y = h
		queue_redraw()


func _draw() -> void:
	draw_style_box(UiKit.framed(UiKit.INDIGO_DEEP, UiKit.INDIGO_LIFT, 3, 20), Rect2(Vector2.ZERO, size))
	if turn == "none": return
	draw_style_box(UiKit.plate(UiKit.MARIGOLD, 14), Rect2(16, 16, 96, 82))
	draw_arrow(self, Rect2(22, 18, 84, 78), turn, UiKit.INDIGO_DEEP)


static func draw_arrow(on: CanvasItem, r: Rect2, kind: String, color: Color) -> void:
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
			on.draw_colored_polygon(PackedVector2Array([o + Vector2(5, 0.4) * u, o + Vector2(8.4, 4) * u, o + Vector2(5, 9.7) * u, o + Vector2(1.6, 4) * u]), color)
			on.draw_colored_polygon(PackedVector2Array([o + Vector2(5, 2.4) * u, o + Vector2(6.4, 3.9) * u, o + Vector2(5, 5.4) * u, o + Vector2(3.6, 3.9) * u]), UiKit.MARIGOLD)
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
	on.draw_polyline(out, color, w, true)
	var n := dir.orthogonal()
	on.draw_colored_polygon(PackedVector2Array([o + tip * u, o + (tip - dir * 3.8 + n * 2.9) * u, o + (tip - dir * 3.8 - n * 2.9) * u]), color)
