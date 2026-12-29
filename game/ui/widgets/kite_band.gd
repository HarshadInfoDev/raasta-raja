class_name KiteBand
extends Control
## The painted board at the top of a panel: sign lettering on folded kite paper with a pinstripe.

var title := "":
	set(v):
		title = v
		queue_redraw()
var fill := UiKit.INDIGO
var font_size := 46


func _init() -> void:
	custom_minimum_size = Vector2(0, 88)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED: queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	var cut := 18.0  # follows the cut corners of the panel frame
	draw_colored_polygon(PackedVector2Array([Vector2(0, cut), Vector2(cut, 0), Vector2(w - cut, 0), Vector2(w, cut), Vector2(w, h), Vector2(0, h)]), fill)
	var fold := fill.lightened(0.09)
	draw_colored_polygon(PackedVector2Array([Vector2(w, cut), Vector2(w - cut, 0), Vector2(w - h * 1.6, 0), Vector2(w, h)]), fold)
	draw_colored_polygon(PackedVector2Array([Vector2(w - h * 1.6, 0), Vector2(w - h * 2.7, h), Vector2(w - h * 0.62, h * 0.62)]), fill.lightened(0.045))
	draw_rect(Rect2(0, h - 7, w, 7), UiKit.MARIGOLD)
	paint(self, Vector2(26, h * 0.5 - 4), tr(title), font_size, UiKit.MARIGOLD, UiKit.INDIGO_DEEP, w - 130)


## Sign-painter lettering: a hard drop shade and one flat colour. `mid_left` is the middle of the left edge.
static func paint(on: CanvasItem, mid_left: Vector2, text: String, fs: int, tint: Color, shade: Color, max_w: float = 0.0) -> void:
	var font := UiKit.display_font()
	if max_w > 0.0:
		while fs > 26 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > max_w: fs -= 2
	var p := mid_left + Vector2(0, fs * 0.34)
	for i in range(int(fs / 12.0), 0, -1):
		draw_text(on, font, p + Vector2(i, i), text, fs, shade)
	draw_text(on, font, p, text, fs, tint)


static func draw_text(on: CanvasItem, font: Font, p: Vector2, text: String, fs: int, c: Color) -> void:
	on.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
