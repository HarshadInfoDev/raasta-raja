class_name CountdownRing
extends Control
## Seconds left to answer, as a closing ring with the number inside.

var total := 15.0
var left := 15.0


func _init() -> void:
	custom_minimum_size = Vector2(116, 116)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_time(seconds: float, out_of: float) -> void:
	left = clampf(seconds, 0.0, out_of)
	total = maxf(out_of, 0.1)
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 8.0
	var hot := left <= 5.0
	var m := UiMesh.new()
	m.arc(c, r, 0, TAU, 64, 11.0, UiKit.IVORY_LINE)
	if left > 0.0: m.arc(c, r, -PI * 0.5, -PI * 0.5 + TAU * minf(left / total, 0.9999), 64, 11.0, UiKit.KITE if hot else UiKit.INDIGO)
	m.draw(self)
	var font := UiKit.bold_font()
	var s := str(ceili(left))
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 50).x
	draw_string(font, c + Vector2(-w * 0.5, 17), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 50, UiKit.KITE if hot else UiKit.INDIGO)
