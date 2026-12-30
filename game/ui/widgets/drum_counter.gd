class_name DrumCounter
extends Control
## Money on turning number drums. On the glass the figures stand free, elsewhere each has its dark window; paise are small.

var paise: int = 0
var digits := 4             ## rupee drums
var cell := Vector2(34, 54)
var with_paise := true
var plain := false          ## no windows behind the figures
var _cells: Array[Drum] = []


class Drum extends Control:
	signal stopped
	var digit := 0
	var turn := 1.0  ## 0 showing old digit, 1 showing new
	var old := 0
	var red := false
	var blank := false
	var plain := false
	var _tw: Tween

	## Only a turning drum draws itself, cut to its window. Standing drums are drawn together by the counter.
	func roll(to: int, animate: bool) -> void:
		if to == digit: return
		old = digit
		digit = to
		if _tw != null: _tw.kill()
		if not animate or not is_inside_tree():
			_stop()
			return
		turn = 0.0
		visible = true
		_tw = create_tween()
		_tw.tween_method(func(v: float) -> void:
			turn = v
			queue_redraw(), 0.0, 1.0, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_tw.tween_callback(_stop)

	func _stop() -> void:
		turn = 1.0
		visible = false
		stopped.emit()

	func _draw() -> void:
		var m := UiMesh.new()
		if not plain: add_back(m, Rect2(Vector2.ZERO, size), red)
		m.draw(self)
		draw_digit(self, Rect2(Vector2(0, -turn * size.y), size), old, blank)
		draw_digit(self, Rect2(Vector2(0, (1.0 - turn) * size.y), size), digit, blank)

	static func add_back(m: UiMesh, r: Rect2, is_red: bool) -> void:
		m.plate(r, UiKit.KITE_DEEP if is_red else UiKit.INK, 7)

	static func draw_digit(on: CanvasItem, r: Rect2, d: int, faint: bool) -> void:
		var font := UiKit.number_font()
		var fs := int(r.size.y * 0.92)
		var base := r.size.y * 0.5 + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
		var w := font.get_string_size(str(d), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		on.draw_string(font, r.position + Vector2((r.size.x - w) * 0.5, base), str(d), HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			Color(UiKit.IVORY, 0.38) if faint else UiKit.IVORY)


static func make(rupee_digits: int, cell_size: Vector2, show_paise: bool = true, no_windows: bool = false) -> DrumCounter:
	var d := DrumCounter.new()
	d.digits = rupee_digits
	d.cell = cell_size
	d.with_paise = show_paise
	d.plain = no_windows
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	d._build()
	return d


func _build() -> void:
	var x := cell.y * 0.62
	for i in digits + (2 if with_paise else 0):
		var c := Drum.new()
		c.red = i >= digits
		c.plain = plain
		if i == digits: x += cell.x * 0.32
		c.position = Vector2(x, 0)
		c.size = cell
		c.visible = false
		c.clip_contents = true
		c.stopped.connect(queue_redraw)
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
	queue_redraw()


func text() -> String:
	var s := ""
	for c in _cells: s += str(c.digit)
	return s


func _draw() -> void:
	var tint := get_theme_color("font_color", "Label") if theme_type_variation == "" else UiKit.MARIGOLD
	var m := UiMesh.new()
	if not plain: for c in _cells: Drum.add_back(m, Rect2(c.position, c.size), c.red)
	if with_paise: m.disc(Vector2(_cells[digits].position.x - cell.x * 0.16 - 1.5, cell.y - 7), 3.5, tint)
	m.draw(self)
	var font := UiKit.number_font()
	var fs := int(cell.y * 0.92)
	var base := cell.y * 0.5 + (font.get_ascent(fs) - font.get_descent(fs)) * 0.5
	draw_string(font, Vector2(0, base), "₹", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tint)
	for c in _cells:
		if not c.visible: Drum.draw_digit(self, Rect2(c.position, c.size), c.digit, c.blank)
