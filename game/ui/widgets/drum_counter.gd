class_name DrumCounter
extends Control
## Money on turning number drums, like the old mechanical fare meter. The paise drums are red.

var paise: int = 0
var digits := 4             ## rupee drums
var cell := Vector2(34, 54)
var with_paise := true
var _cells: Array[Drum] = []


class Drum extends Control:
	var digit := 0
	var turn := 0.0  ## 0 showing old digit, 1 showing new
	var old := 0
	var red := false
	var blank := false
	var _tw: Tween

	func roll(to: int, animate: bool) -> void:
		if to == digit: return
		old = digit
		digit = to
		if _tw != null: _tw.kill()
		if not animate or not is_inside_tree():
			turn = 1.0
			queue_redraw()
			return
		turn = 0.0
		_tw = create_tween()
		_tw.tween_method(func(v: float) -> void:
			turn = v
			queue_redraw(), 0.0, 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

	func _draw() -> void:
		var back := UiKit.KITE_DEEP if red else UiKit.INK
		draw_rect(Rect2(Vector2.ZERO, size), back)
		draw_rect(Rect2(0, size.y * 0.26, size.x, size.y * 0.48), back.lightened(0.10))
		var font := UiKit.bold_font()
		var fs := int(size.y * 0.80)
		var base := size.y * 0.5 + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
		var tint := UiKit.IVORY if not blank else Color(UiKit.IVORY, 0.38)
		for pair: Array in [[old, -turn], [digit, 1.0 - turn]]:
			if absf(pair[1]) >= 1.0: continue
			var s := str(pair[0])
			var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_string(font, Vector2((size.x - w) * 0.5, base + pair[1] * size.y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tint)


static func make(rupee_digits: int, cell_size: Vector2, show_paise: bool = true) -> DrumCounter:
	var d := DrumCounter.new()
	d.digits = rupee_digits
	d.cell = cell_size
	d.with_paise = show_paise
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d._build()
	return d


func _build() -> void:
	var x := cell.y * 0.62
	for i in digits + (2 if with_paise else 0):
		var c := Drum.new()
		c.red = i >= digits
		if i == digits: x += cell.x * 0.32
		c.position = Vector2(x, 0)
		c.size = cell
		c.turn = 1.0
		c.clip_contents = true
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
		_cells.append(c)
		x += cell.x + 3
	custom_minimum_size = Vector2(x - 3, cell.y)
	_mark_blanks()


func show_value(to_paise: int, animate: bool = true) -> void:
	if to_paise < 0: push_error("DrumCounter: negative amount")
	paise = clampi(to_paise, 0, int(pow(10, digits)) * 100 - 1)
	var s := str(paise / 100).pad_zeros(digits) + (("%02d" % (paise % 100)) if with_paise else "")
	for i in _cells.size(): _cells[i].roll(int(s[i]), animate)
	_mark_blanks()


func _mark_blanks() -> void:
	var lead := digits - str(paise / 100).length()
	for i in _cells.size():
		_cells[i].blank = i < lead
		_cells[i].queue_redraw()


func text() -> String:
	var s := ""
	for c in _cells: s += str(c.digit)
	return s


func _draw() -> void:
	var font := UiKit.bold_font()
	var fs := int(cell.y * 0.80)
	var base := cell.y * 0.5 + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	draw_string(font, Vector2(0, base), "₹", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, get_theme_color("font_color", "Label") if theme_type_variation == "" else UiKit.MARIGOLD)
	if with_paise:
		var dot := _cells[digits].position.x - cell.x * 0.16 - 1.5
		draw_circle(Vector2(dot, cell.y - 7), 3.5, get_theme_color("font_color", "Label") if theme_type_variation == "" else UiKit.MARIGOLD, true, -1.0, true)
