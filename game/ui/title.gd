class_name TitleScreen
extends Control
## First screen: the painted name, the crowned rickshaw on its kite, and three languages in plain sight.

signal play_pressed

## True when a saved game exists: the main button then says Continue.
@export var resume_available: bool = false:
	set(v):
		resume_available = v
		if play != null: play.text = "ui_continue" if v else "ui_play"

## "auto", "bike" or "car", the player's choice. Kept in the setting "vehicle".
var vehicle: String:
	get: return (settings if settings != null else UiSettings.shared()).value("vehicle")

var settings: UiSettings
var vehicle_buttons: Dictionary = {}
var play: KitButton
var settings_button: KitButton
var language_buttons: Dictionary = {}
var settings_panel := Panel.new()
var settings_view := SettingsView.new()
var close: KitButton
var _emblem := TextureRect.new()
var _kites: Array[TextureRect] = []
var _strings: Array[Vector2] = []
var _row := HBoxContainer.new()
var _langs := HBoxContainer.new()
var _band := KiteBand.new()
var _time := 0.0
var _name_at := Vector2.ZERO


func _ready() -> void:
	UiText.ensure_loaded()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	if settings == null: settings = UiSettings.shared()
	settings.apply(get_viewport())
	settings.changed.connect(_on_setting)
	for k: Array in [["kite_ivory", 0.62], ["kite_red", 0.95], ["kite_leaf", 0.5]]:
		var t := TextureRect.new()
		t.texture = _art(k[0])
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		t.size = Vector2(160, 190) * float(k[1])
		t.pivot_offset = t.size * 0.5
		_kites.append(t)
		add_child(t)
	_emblem.texture = _art("emblem")
	_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_emblem)
	play = KitButton.make("", "", "play")
	resume_available = resume_available
	play.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	play.custom_minimum_size = Vector2(340, 112)
	play.add_theme_font_size_override("font_size", 40)
	play.focus_mode = Control.FOCUS_ALL
	play.pressed.connect(func() -> void: play_pressed.emit())
	settings_button = KitButton.make("", "HudButton", "settings")
	settings_button.custom_minimum_size = Vector2(112, 112)
	settings_button.add_theme_constant_override("icon_max_width", 56)
	settings_button.pressed.connect(show_settings.bind(true))
	_row.add_theme_constant_override("separation", 10)
	_row.add_child(play)
	for kind: String in UiSettings.VEHICLES:
		var v := KitButton.make("", "HudButton", kind)
		v.custom_minimum_size = Vector2(118, 112)  # three in a row, clear of the emblem
		v.add_theme_constant_override("icon_max_width", 78)
		v.pressed.connect(func() -> void: settings.put("vehicle", kind))
		vehicle_buttons[kind] = v
		_row.add_child(v)
	_mark_vehicle()
	_row.add_child(settings_button)
	add_child(_row)
	_langs.add_theme_constant_override("separation", 10)
	for code: String in UiText.LANGUAGES:
		var b := KitButton.make(UiText.LANGUAGES[code], "HudButton")
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.custom_minimum_size = Vector2(162, 96)
		b.pressed.connect(func() -> void: settings.put("language", code))
		language_buttons[code] = b
		_langs.add_child(b)
	add_child(_langs)
	_mark_language()
	settings_panel.add_theme_stylebox_override("panel", UiKit.framed(UiKit.IVORY, UiKit.INDIGO_DEEP, 8, 26))
	settings_panel.visible = false
	_band.title = "ui_settings"
	settings_view.settings = settings
	close = KitButton.make("", "HudButton", "close")
	UiKit.bare(close)
	close.pressed.connect(show_settings.bind(false))
	for c: Control in [_band, settings_view, close]: settings_panel.add_child(c)
	add_child(settings_panel)
	resized.connect(_layout)
	_layout()


func _art(file: String) -> Texture2D:
	var t := load("res://ui/art/%s.svg" % file) as Texture2D
	if t == null: push_error("TitleScreen: art missing " + file)
	return t


func _on_setting(key: String) -> void:
	if key.begins_with("volume_"): settings.apply_volume(key)
	elif key == "graphics": settings.apply_graphics(get_viewport())
	elif key == "vehicle": _mark_vehicle()
	elif key == "language":
		UiText.set_language(settings.value("language"))
		_mark_language()
		queue_redraw()


func _mark_language() -> void:
	for code: String in language_buttons:
		(language_buttons[code] as KitButton).theme_type_variation = "QuietButton" if code == settings.value("language") else "HudButton"


func _mark_vehicle() -> void:
	for kind: String in vehicle_buttons:
		(vehicle_buttons[kind] as KitButton).theme_type_variation = "QuietButton" if kind == vehicle else "HudButton"


func show_settings(on: bool) -> void:
	settings_panel.visible = on
	for c: Control in [_row, _langs, _emblem]: c.visible = not on


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if settings_panel.visible: show_settings(false)
		else: get_tree().quit()


func _layout() -> void:
	var m := UiKit.safe_margins(get_viewport())
	var left := m.x + 56.0
	_langs.position = Vector2(left, m.y + 8.0)
	_row.position = Vector2(left, size.y - m.w - 126.0)
	var top := _langs.position.y + 96.0
	_name_at = Vector2(left, (top + _row.position.y) * 0.5)
	var h := minf(size.y - 60.0, 700.0)
	_emblem.size = Vector2(h * 0.912, h)
	_emblem.position = Vector2(size.x - m.z - _emblem.size.x - 40.0, (size.y - h) * 0.5)
	_strings = [Vector2(size.x * 0.515, size.y * 0.10), Vector2(size.x * 0.88, size.y * 0.05), Vector2(size.x * 0.545, size.y * 0.66)]
	var w := minf(700.0, size.x - m.x - m.z)
	settings_panel.size = Vector2(w, 610)
	settings_panel.position = ((size - settings_panel.size) * 0.5).floor()
	_band.position = Vector2(8, 8)
	_band.size = Vector2(w - 16, 88)
	close.position = Vector2(w - 104, 0)
	close.size = Vector2(96, 96)
	settings_view.position = Vector2(34, 116)
	settings_view.size = Vector2(w - 68, 470)
	queue_redraw()


func _process(delta: float) -> void:
	_time += delta
	for i in _kites.size():
		var p := _time * (0.5 + 0.13 * i) + i * 2.1
		_kites[i].position = _strings[i] + Vector2(sin(p) * 9.0, cos(p * 1.3) * 6.0)
		_kites[i].rotation = sin(p * 0.9) * 0.09 + (0.22 if i == 1 else -0.18)


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_rect(Rect2(Vector2.ZERO, size), UiKit.INDIGO)
	# the sky is one sheet of folded kite paper
	draw_colored_polygon(PackedVector2Array([Vector2.ZERO, Vector2(w * 0.40, 0), Vector2(0, h * 0.78)]), UiKit.INDIGO.lightened(0.05))
	draw_colored_polygon(PackedVector2Array([Vector2(w * 0.40, 0), Vector2(w, 0), Vector2(w, h * 0.45)]), UiKit.INDIGO.lightened(0.09))
	draw_colored_polygon(PackedVector2Array([Vector2(w, h * 0.45), Vector2(w, h), Vector2(w * 0.32, h)]), UiKit.INDIGO.darkened(0.16))
	var a := tr("ui_title_line_1")
	var b := tr("ui_title_line_2")
	var font := UiKit.display_font()
	var fs := mini(200, int((_row.position.y - _langs.position.y - 96.0) * 0.44))
	var room := w * 0.52 - _name_at.x
	while fs > 80 and maxf(font.get_string_size(a, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, font.get_string_size(b, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 70.0) > room: fs -= 4
	KiteBand.paint(self, _name_at + Vector2(0, -fs * 0.58), a, fs, UiKit.MARIGOLD, UiKit.INDIGO_DEEP)
	KiteBand.paint(self, _name_at + Vector2(70, fs * 0.36), b, fs, UiKit.IVORY, UiKit.KITE)
