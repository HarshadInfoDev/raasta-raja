class_name KiteBand
extends Control
## The head of a panel: its name on deep blue, one fold of kite paper and a short marigold line.

const RADIUS := 28.0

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
	var r := Rect2(Vector2.ZERO, size)
	var m := UiMesh.new()
	var top := UiMesh.chamfer(Rect2(r.position, r.size + Vector2(0, 60)), RADIUS)     # round above, straight below
	var shape := PackedVector2Array()
	for p in top: shape.append(Vector2(p.x, minf(p.y, size.y)))
	m.poly(shape.slice(0, 2 * (UiMesh.CORNER + 1)) + PackedVector2Array([Vector2(size.x, size.y), Vector2(0, size.y)]), fill)
	m.poly(PackedVector2Array([Vector2(size.x - 150, 0), Vector2(size.x - RADIUS, 0), Vector2(size.x, RADIUS), Vector2(size.x, size.y), Vector2(size.x - 236, size.y)]), fill.lightened(0.07))
	m.rect(Rect2(28, size.y - 15, 46, 5), UiKit.MARIGOLD)
	m.draw(self)
	var font := UiKit.bold_font()
	var fs := font_size - 6
	while fs > 24 and font.get_string_size(tr(title), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 140.0: fs -= 2
	draw_text(self, font, Vector2(28, size.y * 0.5 - 6 + fs * 0.34), tr(title), fs, UiKit.IVORY)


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
