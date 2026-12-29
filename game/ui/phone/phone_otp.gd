class_name PhoneOtp
extends PhoneScreen
## Four digits from the passenger. The code is checked as soon as the fourth is in.

enum Look {EMPTY, WRONG, RIGHT}
var typed := ""
var look := Look.EMPTY
var hint: Label
var cells := Cells.new()
var keys: Dictionary = {}  ## "0".."9" and "erase" -> KitButton
var _wrong_time := 0.0


class Cells extends Control:
	var typed := ""
	var look := Look.EMPTY
	var shift := 0.0

	func _init() -> void:
		custom_minimum_size = Vector2(0, 74)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var w := 92.0
		var gap := 16.0
		var x0 := (size.x - w * 4 - gap * 3) * 0.5 + shift
		var line: Color = [UiKit.INDIGO, UiKit.KITE, UiKit.LEAF][look]
		var font := UiKit.bold_font()
		for i in 4:
			var r := Rect2(x0 + i * (w + gap), 0, w, 74)
			var next := i == typed.length() and look == Look.EMPTY
			var fill: Color = UiKit.LEAF if look == Look.RIGHT else Color.WHITE
			draw_style_box(UiKit.framed(fill, UiKit.MARIGOLD_DEEP if next else line, 6 if next or look != Look.EMPTY else 3, 14), r)
			if i < typed.length():
				var c := typed[i]
				var tw := font.get_string_size(c, HORIZONTAL_ALIGNMENT_LEFT, -1, 54).x
				draw_string(font, r.position + Vector2((w - tw) * 0.5, 56), c, HORIZONTAL_ALIGNMENT_LEFT, -1, 54,
					UiKit.IVORY if look == Look.RIGHT else line)


func build() -> void:
	title_key = "ui_otp_title"
	add_theme_constant_override("separation", 6)
	hint = UiKit.label("", "StrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
	one_line(hint)
	hint.add_theme_font_size_override("font_size", 28)
	add_child(hint)
	add_child(cells)
	add_child(UiKit.spacer())
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	for k in ["1", "2", "3", "4", "5", "6", "7", "8", "9", "", "0", "erase"]:
		if k == "":
			grid.add_child(UiKit.spacer(1))
			continue
		var b := KitButton.make("" if k == "erase" else k, "QuietButton", "erase" if k == "erase" else "")
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.add_theme_font_size_override("font_size", 42)
		b.pressed.connect(_on_key.bind(k))
		for n in ["normal", "hover", "pressed"]:
			var s := UiKit.theme().get_stylebox(n, "QuietButton").duplicate() as StyleBoxFlat
			s.content_margin_top = 0.0
			b.add_theme_stylebox_override(n, s)
		keys[k] = b
		grid.add_child(b)
	add_child(grid)
	rides.otp_checked.connect(_on_checked)


func start() -> void:
	typed = ""
	_show(Look.EMPTY)
	refresh()


func refresh() -> void:
	if look == Look.RIGHT: hint.text = tr("ui_otp_right")
	elif look == Look.WRONG: hint.text = tr("ui_otp_wrong")
	elif rides.ride != null: hint.text = UiText.t("ui_otp_ask", {"name": first_name(rides.ride.passenger_name)})


func _on_key(k: String) -> void:
	if look == Look.RIGHT: return
	if look == Look.WRONG: start()
	if k == "erase": typed = typed.left(-1)
	elif typed.length() < 4: typed += k
	_show(Look.EMPTY)
	if typed.length() == 4: rides.submit_otp(typed)


func _on_checked(ok: bool) -> void:
	_show(Look.RIGHT if ok else Look.WRONG)
	Haptics.play("right" if ok else "wrong")
	refresh()
	if ok or not is_visible_in_tree(): return
	_wrong_time = 0.9
	var tw := create_tween()
	for x: float in [14.0, -11.0, 7.0, 0.0]:
		tw.tween_method(func(v: float) -> void:
			cells.shift = v
			cells.queue_redraw(), cells.shift, x, 0.05)


func _process(delta: float) -> void:
	if look != Look.WRONG: return
	_wrong_time -= delta
	if _wrong_time <= 0.0: start()


func _show(l: Look) -> void:
	look = l
	cells.look = l
	cells.typed = typed
	hint.add_theme_color_override("font_color", [UiKit.INK, UiKit.KITE, UiKit.LEAF][l])
	cells.queue_redraw()
