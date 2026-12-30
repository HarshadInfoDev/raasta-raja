class_name TitleScreen
extends Control
## First screen: the RideWala logo, which honks when touched, three languages, the cities and the vehicles in plain sight.

signal play_pressed

const LOGO := "res://assets/brand/logo.png"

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
var city_buttons: Dictionary = {}
var settings_panel := Panel.new()
var settings_view := SettingsView.new()
var close: KitButton
var _emblem := TextureRect.new()
var _horn := AudioStreamPlayer.new()
var _honk_tween: Tween
var _row := HBoxContainer.new()
var _langs := HBoxContainer.new()
var _cities := HBoxContainer.new()
var _band := KiteBand.new()
var _words := VBoxContainer.new()
var _small: Label


func _ready() -> void:
	UiText.ensure_loaded()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	if settings == null: settings = UiSettings.shared()
	settings.apply(get_viewport())
	settings.changed.connect(_on_setting)
	add_child(Backdrop.new())
	_emblem.texture = load(LOGO)
	_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_emblem.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed: honk())
	add_child(_emblem)
	_horn.stream = load("res://assets/audio/horn_auto.wav") as AudioStream
	if _horn.stream == null: push_error("TitleScreen: horn sound missing")
	_horn.bus = AudioServer.get_bus_name(UiSettings.bus_index("Vehicle"))
	add_child(_horn)
	play = KitButton.make("", "", "play")
	resume_available = resume_available
	play.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	play.custom_minimum_size = Vector2(262, 104)
	play.add_theme_font_size_override("font_size", 36)
	play.focus_mode = Control.FOCUS_ALL
	play.pressed.connect(func() -> void: play_pressed.emit())
	settings_button = KitButton.make("", "DarkButton", "settings")
	settings_button.custom_minimum_size = Vector2(104, 104)
	settings_button.add_theme_constant_override("icon_max_width", 56)
	settings_button.pressed.connect(show_settings.bind(true))
	_row.add_theme_constant_override("separation", 12)
	_row.add_child(play)
	for kind: String in UiSettings.VEHICLES:
		var v := KitButton.make("", "DarkButton", kind)
		v.custom_minimum_size = Vector2(104, 104)
		v.add_theme_constant_override("icon_max_width", 80)
		v.pressed.connect(func() -> void: settings.put("vehicle", kind))
		vehicle_buttons[kind] = v
		_row.add_child(v)
	_mark_vehicle()
	_row.add_child(settings_button)
	add_child(_row)
	_langs.add_theme_constant_override("separation", 10)
	for code: String in UiText.LANGUAGES:
		var b := KitButton.make(UiText.LANGUAGES[code], "DarkButton")
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.custom_minimum_size = Vector2(162, 96)
		b.pressed.connect(func() -> void: settings.put("language", code))
		language_buttons[code] = b
		_langs.add_child(b)
	add_child(_langs)
	_cities.add_theme_constant_override("separation", 10)
	for c: Dictionary in Cities.list():
		var b := KitButton.make("", "DarkButton")
		b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.custom_minimum_size = Vector2(210, 80)
		b.pressed.connect(func() -> void: settings.put("city", c.id))
		city_buttons[c.id] = b
		_cities.add_child(b)
	add_child(_cities)
	_words.add_theme_constant_override("separation", -14)
	_words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k: String in ["ui_tagline_1", "ui_tagline_2", "ui_tagline_3"]:
		var l := UiKit.label(k, "LightTitleLabel")
		l.add_theme_font_size_override("font_size", 58)
		if k == "ui_tagline_3": l.add_theme_color_override("font_color", UiKit.MARIGOLD)
		_words.add_child(l)
	_small = UiKit.label("ui_tagline_small", "LightLabel")
	_small.add_theme_font_size_override("font_size", 25)
	_small.add_theme_color_override("font_color", Color(UiKit.IVORY, 0.72))
	add_child(_words)
	add_child(_small)
	_mark_language()
	settings_panel.add_theme_stylebox_override("panel", UiKit.sheet())
	settings_panel.visible = false
	_band.title = "ui_settings"
	settings_view.settings = settings
	close = KitButton.make("", "DarkButton", "close")
	UiKit.bare(close)
	close.pressed.connect(show_settings.bind(false))
	for c: Control in [_band, settings_view, close]: settings_panel.add_child(c)
	add_child(settings_panel)
	resized.connect(_layout)
	_layout()


## Squash, stretch and a short toot.
func honk() -> void:
	Haptics.play("horn")
	_horn.play()
	if _honk_tween != null: _honk_tween.kill()
	_honk_tween = create_tween()
	for step: Array in [[Vector2(1.10, 0.90), 0.06], [Vector2(0.94, 1.07), 0.09], [Vector2.ONE, 0.09]]:
		_honk_tween.tween_property(_emblem, "scale", step[0], step[1])
	_honk_tween.tween_interval(0.16)
	_honk_tween.tween_callback(_horn.stop)


func _on_setting(key: String) -> void:
	if key.begins_with("volume_"): settings.apply_volume(key)
	elif key == "graphics": settings.apply_graphics(get_viewport())
	elif key == "vehicle": _mark_vehicle()
	elif key == "city": _mark_city()
	elif key == "language":
		UiText.set_language(settings.value("language"))
		_mark_language()
		queue_redraw()


func _mark_language() -> void:
	for code: String in language_buttons:
		(language_buttons[code] as KitButton).theme_type_variation = "QuietButton" if code == settings.value("language") else "DarkButton"
	_mark_city()


func _mark_city() -> void:
	for id: String in city_buttons:
		var b := city_buttons[id] as KitButton
		b.text = Cities.title(id, settings.value("language"))
		b.theme_type_variation = "QuietButton" if id == settings.value("city") else "DarkButton"


func _mark_vehicle() -> void:
	for kind: String in vehicle_buttons:
		(vehicle_buttons[kind] as KitButton).theme_type_variation = "QuietButton" if kind == vehicle else "DarkButton"


func show_settings(on: bool) -> void:
	settings_panel.visible = on
	for c: Control in [_row, _langs, _cities, _emblem, _words, _small]: c.visible = not on


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if settings_panel.visible: show_settings(false)
		else: get_tree().quit()


func _layout() -> void:
	var m := UiKit.safe_margins(get_viewport())
	var left := m.x + 56.0
	_langs.position = Vector2(left, m.y + 8.0)
	_row.position = Vector2(left, size.y - m.w - 126.0)
	_cities.position = Vector2(left, _langs.position.y + 108.0)
	# the logo takes the right side, as large as the row below it allows
	var ratio := 1254.0 / 880.0
	var wide := minf(size.x - m.z - left - 620.0, (_row.position.y - 24.0) * ratio)
	_emblem.size = Vector2(wide, wide / ratio)
	_emblem.pivot_offset = _emblem.size * 0.5
	_emblem.position = Vector2(size.x - m.z - wide - 24.0, maxf((_row.position.y - _emblem.size.y) * 0.5 + 6.0, 12.0))
	_words.reset_size()
	var top := _cities.position.y + 80.0
	_words.position = Vector2(left, (top + _row.position.y - _words.get_combined_minimum_size().y - 34.0) * 0.5)
	_small.position = Vector2(left, _words.position.y + _words.get_combined_minimum_size().y + 2.0)
	var w := minf(700.0, size.x - m.x - m.z)
	settings_panel.size = Vector2(w, 610)
	settings_panel.position = ((size - settings_panel.size) * 0.5).floor()
	_band.position = Vector2(2, 2)
	_band.size = Vector2(w - 4, 94)
	close.position = Vector2(w - 104, 0)
	close.size = Vector2(96, 96)
	settings_view.position = Vector2(34, 116)
	settings_view.size = Vector2(w - 68, 470)
	queue_redraw()


func _draw() -> void:
	## The licences of the map and of the motion data ask for these words.
	var thanks := "Map data © OpenStreetMap contributors (ODbL)   ·   Motion data: mocap.cs.cmu.edu"
	var f := get_theme_default_font()
	draw_string(f, Vector2(size.x - UiKit.safe_margins(get_viewport()).z - f.get_string_size(thanks, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x - 24.0, size.y - 14.0), thanks, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Color(1, 1, 1, 0.62))
