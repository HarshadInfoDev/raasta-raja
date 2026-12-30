class_name TitleScreen
extends Control
## First screen, after the owner's final picture (art/brand/ridewala_home_owner.png): logo and tagline, cities, vehicles and
## the start button on the dark left side, languages and settings in the upper corner, the street at sunset on the right.
## All places are written in units of that picture; _layout() brings them to the shape of the screen.

signal play_pressed

const LOGO := "res://assets/brand/logo.png"
const ART := "res://assets/brand/home/"
const PAGE := Rect2(0, 0, 1672, 941)
const LOGO_AT := Rect2(96, 33, 360, 252.6)
const WORDS_AT := Rect2(62, 286, 456, 80)
const CITY_HEAD := Vector2(39, 402)
const RIDE_HEAD := Vector2(39, 610)
const HEAD_LINE_TO := 597.0
const CITIES_AT := Rect2(38, 428, 537, 142)
const RIDES_AT := Rect2(38, 639, 558, 131)
const PLAY_AT := Rect2(38, 804, 596, 98)
const BAR_AT := Rect2(1222, 33, 339, 56)
const GEAR_AT := Rect2(1579, 31, 70, 60)
const RIDE_NAMES: Dictionary = {"auto": "ui_ride_auto", "bike": "ui_ride_bike", "car": "ui_ride_car", "erick": "ui_ride_erick"}
const SHORT_LANGUAGES: Dictionary = {"en": "EN"}     ## the others stand with their full name

## "auto", "bike", "car" or "erick", the player's choice. Kept in the setting "vehicle".
var vehicle: String:
	get: return (settings if settings != null else UiSettings.shared()).value("vehicle")

var settings: UiSettings
var street := HomeStreet.new()
var vehicle_buttons: Dictionary = {}
var play: MenuCard
var settings_button: MenuCard
var language_buttons: Dictionary = {}
var city_buttons: Dictionary = {}
var settings_panel := Panel.new()
var settings_view := SettingsView.new()
var close: KitButton
var _page := Control.new()                          ## everything but street and settings
var _bar: MenuPlate
var _bar_lines := Control.new()
var _heads := Control.new()
var _emblem := TextureRect.new()
var _words: Array[Label] = [Label.new(), Label.new()]
var _play_row := HBoxContainer.new()
var _play_icon := UiKit.icon_rect("play", 64, UiKit.NIGHT)
var _thanks := UiKit.label("", "CaptionLabel", HORIZONTAL_ALIGNMENT_CENTER)
var _settings_title := UiKit.label("ui_settings", "TitleLabel")
var _shade := ColorRect.new()
var _horn := AudioStreamPlayer.new()
var _honk_tween: Tween
var _k := 1.0
var _wide: Dictionary = {}                          ## width of every city card right now, the chosen one is wider


func _ready() -> void:
	UiText.ensure_loaded()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiKit.theme()
	if settings == null: settings = UiSettings.shared()
	settings.apply(get_viewport())
	settings.changed.connect(_on_setting)
	add_child(street)
	street.alive(int(settings.value("graphics")) > 0)
	_page.set_anchors_preset(Control.PRESET_FULL_RECT); _page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_page)
	_make_logo()
	for c: Control in [_heads, _bar_lines]: c.mouse_filter = Control.MOUSE_FILTER_IGNORE; c.set_anchors_preset(Control.PRESET_FULL_RECT)
	_heads.draw.connect(_draw_heads); _page.add_child(_heads)
	_make_cities(); _make_rides(); _make_play(); _make_bar(); _make_settings()
	_mark_language()
	for id: String in city_buttons: _wide[id] = _city_width(id)
	for all: Dictionary in [city_buttons, vehicle_buttons, language_buttons]: for id: String in all: (all[id] as MenuCard).plate.pick((all[id] as MenuCard).get_meta("picked"))
	resized.connect(_layout)
	_layout()


func _make_logo() -> void:
	_emblem.texture = load(LOGO)
	_emblem.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_emblem.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_emblem.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventScreenTouch and (e as InputEventScreenTouch).pressed: honk())
	_page.add_child(_emblem)
	_horn.stream = load("res://assets/audio/horn_auto.wav") as AudioStream
	if _horn.stream == null: push_error("TitleScreen: horn sound missing")
	_horn.bus = AudioServer.get_bus_name(UiSettings.bus_index("Vehicle"))
	add_child(_horn)
	for l in _words:
		l.add_theme_font_override("font", UiKit.slant_font()); l.add_theme_color_override("font_color", UiKit.CREAM)
		l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_page.add_child(l)


func _make_cities() -> void:
	for c: Dictionary in Cities.list():
		var more := {"dusk": 0.72, "radius": 15.0}
		var path: String = ART + "city_%s.webp" % c.id
		if ResourceLoader.exists(path): more["picture"] = load(path)     # a city without a picture has the plain plate
		var b := MenuCard.card(Rect2(CITIES_AT.position, Vector2(242, CITIES_AT.size.y)), more)
		b.words.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.words.add_theme_color_override("font_color", Color.WHITE)
		b.words_size = 28.0; b.words_at = 0.785
		b.pressed.connect(func() -> void: settings.put("city", c.id))
		city_buttons[c.id] = b; _page.add_child(b)


func _make_rides() -> void:
	var n := UiSettings.VEHICLES.size(); var gap := 10.0; var w := (RIDES_AT.size.x - gap * (n - 1)) / n
	for i in n:
		var kind := UiSettings.VEHICLES[i]
		var pic := load(ART + "ride_%s.webp" % kind) as Texture2D
		var s := Vector2(pic.get_size()) * 0.5                             # the pictures are twice as fine as the page
		var x := (w - s.x) * 0.5; var y := 97.0 - s.y
		var b := MenuCard.card(Rect2(RIDES_AT.position + Vector2((w + gap) * i, 0), Vector2(w, RIDES_AT.size.y)),
			{"picture": pic, "place": Vector4(x / w, y / RIDES_AT.size.y, (x + s.x) / w, (y + s.y) / RIDES_AT.size.y)})
		b.words.text = RIDE_NAMES[kind]; b.words_size = 22.0; b.words_at = 0.815
		b.pressed.connect(func() -> void: settings.put("vehicle", kind))
		vehicle_buttons[kind] = b; _page.add_child(b)
	_mark_vehicle()


func _make_play() -> void:
	play = MenuCard.card(PLAY_AT, {"top_color": Color("FFC21F"), "low_color": Color("FFA204"), "line_color": Color("FFE48A"), "line": 2.4,
		"radius": 15.0, "shine": 1.0, "glow_color": Color(1.0, 0.63, 0.05, 0.62)}, {}, 26.0)
	play.words.visible = false
	play.focus_mode = Control.FOCUS_ALL
	play.pressed.connect(func() -> void: play_pressed.emit())
	_play_row.alignment = BoxContainer.ALIGNMENT_CENTER; _play_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UiKit.label("ui_play"); l.uppercase = true
	l.add_theme_font_override("font", UiKit.heavy_font()); l.add_theme_color_override("font_color", Color("0B0D14"))
	_play_row.add_child(_play_icon); _play_row.add_child(l); play.add_child(_play_row)
	_page.add_child(play)


func _make_bar() -> void:
	_bar = MenuPlate.new({"top_color": Color(0.075, 0.095, 0.16, 0.94), "low_color": Color(0.055, 0.07, 0.125, 0.96), "line_color": Color(0.86, 0.87, 0.94, 0.75),
		"line": 1.6, "radius": 28.0, "glow_color": Color(0.01, 0.02, 0.05, 0.55)}, {}, 14.0)
	_bar.show_behind_parent = false
	_page.add_child(_bar)
	_bar_lines.draw.connect(_draw_bar_lines)
	var spots := {"en": Vector2(0, 104), "gu": Vector2(104, 126), "hi": Vector2(230, 109)}
	for code: String in UiText.LANGUAGES:
		var at: Vector2 = spots[code]
		var none := Color(0.05, 0.4, 0.15, 0.0)
		var b := MenuCard.card(Rect2(BAR_AT.position + Vector2(at.x, 0), Vector2(at.y, BAR_AT.size.y)), {"top_color": none, "low_color": none, "line_color": Color(0.1, 0.8, 0.3, 0.0),
			"radius": 9.0, "line": 2.6, "sides": Vector2(27.0 if code == "en" else 9.0, 27.0 if code == "hi" else 9.0)},
			{"top_color": Color("128A35"), "low_color": Color("064A1A"), "line_color": Color("1FD34F"), "glow_color": Color(0.1, 0.8, 0.3, 0.45)}, 12.0)
		b.words.text = SHORT_LANGUAGES.get(code, UiText.LANGUAGES[code]); b.words.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.words_size = 25.0; b.words_at = 0.5
		b.pressed.connect(func() -> void: settings.put("language", code))
		language_buttons[code] = b; _page.add_child(b)
	_page.add_child(_bar_lines)
	settings_button = MenuCard.card(GEAR_AT, {"top_color": Color(0.075, 0.095, 0.16, 0.94), "low_color": Color(0.055, 0.07, 0.125, 0.96), "line_color": Color(0.86, 0.87, 0.94, 0.6),
		"radius": 17.0, "glow_color": Color(0.01, 0.02, 0.05, 0.5)}, {}, 14.0)
	settings_button.words.visible = false
	var g := Control.new(); g.name = "Gear"; g.mouse_filter = Control.MOUSE_FILTER_IGNORE; settings_button.add_child(g)
	g.draw.connect(func() -> void: draw_gear(g, UiKit.CREAM))
	settings_button.pressed.connect(show_settings.bind(true))
	_page.add_child(settings_button)


func _make_settings() -> void:
	_shade.color = Color(0.01, 0.02, 0.06, 0.62); _shade.set_anchors_preset(Control.PRESET_FULL_RECT); _shade.visible = false
	add_child(_shade)
	settings_panel.theme = UiKit.night_theme()
	settings_panel.add_theme_stylebox_override("panel", UiKit.night_sheet())
	settings_panel.visible = false
	settings_view.settings = settings
	settings_view.look = UiKit.night_theme()
	close = KitButton.make("", "DarkButton", "close")
	UiKit.bare(close)
	close.pressed.connect(show_settings.bind(false))
	_thanks.text = "Map data © OpenStreetMap contributors (ODbL). Motion data: mocap.cs.cmu.edu"     # the licences ask for these words
	_thanks.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_thanks.add_theme_font_size_override("font_size", 17)
	for c: Control in [_settings_title, settings_view, close, _thanks]: settings_panel.add_child(c)
	add_child(settings_panel)


## Squash, stretch and a short toot.
func honk() -> void:
	Haptics.play("horn")
	_horn.play()
	if _honk_tween != null: _honk_tween.kill()
	_honk_tween = create_tween()
	for step: Array in [[Vector2(1.06, 0.94), 0.06], [Vector2(0.96, 1.05), 0.09], [Vector2.ONE, 0.09]]:
		_honk_tween.tween_property(_emblem, "scale", step[0], step[1])
	_honk_tween.tween_interval(0.16)
	_honk_tween.tween_callback(_horn.stop)


func _on_setting(key: String) -> void:
	if key.begins_with("volume_"): settings.apply_volume(key)
	elif key == "graphics":
		settings.apply_graphics(get_viewport()); street.alive(int(settings.value("graphics")) > 0)
	elif key == "vehicle": _mark_vehicle()
	elif key == "city": _mark_city()
	elif key == "language":
		UiText.set_language(settings.value("language"))
		_mark_language()
		_layout()


func _mark_language() -> void:
	var now: String = settings.value("language")
	for code: String in language_buttons: (language_buttons[code] as MenuCard).pick(code == now)
	for id: String in city_buttons: (city_buttons[id] as MenuCard).words.text = Cities.title(id, now)
	_words[0].text = "%s %s" % [UiText.t("ui_tagline_1"), UiText.t("ui_tagline_2")]; _words[1].text = UiText.t("ui_tagline_3")
	_bar_lines.queue_redraw(); _mark_city()


func _mark_city() -> void:
	for id: String in city_buttons:
		var b := city_buttons[id] as MenuCard; b.pick(id == settings.value("city"))
		if not is_inside_tree() or not _wide.has(id): continue
		var tw := b.create_tween()
		tw.tween_method(func(w: float) -> void: _wide[id] = w; _place_cities(), float(_wide[id]), _city_width(id), UiKit.MOTION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _mark_vehicle() -> void:
	for kind: String in vehicle_buttons: (vehicle_buttons[kind] as MenuCard).pick(kind == vehicle)


## The chosen card is a little wider, as in the owner's picture. More cities share the same row.
func _city_width(id: String) -> float:
	var n := city_buttons.size(); var small := minf(242.0, (CITIES_AT.size.x - 35.0 - 17.0 * (n - 1)) / n)
	return small + (35.0 if id == settings.value("city") else 0.0)


func show_settings(on: bool) -> void:
	settings_panel.visible = on
	_shade.visible = on
	_page.visible = not on


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if settings_panel.visible: show_settings(false)
		else: get_tree().quit()


## Where the left side of the owner's picture begins on this screen, clear of the camera hole.
func _origin() -> Vector2:
	var m := UiKit.safe_margins(get_viewport())
	return Vector2(maxf(m.x - 24.0 * _k, 0.0), (size.y - PAGE.size.y * _k) * 0.5)


## The same for the upper right corner.
func _corner() -> Vector2:
	var m := UiKit.safe_margins(get_viewport())
	return Vector2(size.x - PAGE.size.x * _k - maxf(m.z - 23.0 * _k, 0.0), 0.0)


func _layout() -> void:
	_k = minf(size.x / PAGE.size.x, size.y / PAGE.size.y)
	var o := _origin(); var c := _corner()
	_emblem.position = o + LOGO_AT.position * _k; _emblem.size = LOGO_AT.size * _k; _emblem.pivot_offset = _emblem.size * 0.5
	var font := UiKit.slant_font(); var fs := UiKit.fit_size(font, _words[0].text, WORDS_AT.size.x * _k, 35.0 * _k)
	for i in 2:
		_words[i].add_theme_font_size_override("font_size", fs)
		_words[i].reset_size(); _words[i].position = o + Vector2(WORDS_AT.position.x, 306.0 + 40.0 * i) * _k - Vector2(0, _words[i].size.y * 0.5)
	_place_cities()
	for k: String in vehicle_buttons: (vehicle_buttons[k] as MenuCard).lay(o, _k)
	play.bleed = Vector2(0, maxf((UiKit.TOUCH_MIN - PLAY_AT.size.y * _k) * 0.5, 0.0)); play.lay(o, _k)
	var l := _play_row.get_child(1) as Label
	_play_icon.custom_minimum_size = Vector2.ONE * 66.0 * _k
	_play_row.add_theme_constant_override("separation", int(16.0 * _k))
	l.add_theme_font_size_override("font_size", UiKit.fit_size(UiKit.heavy_font(), l.atr(l.text).to_upper(), PLAY_AT.size.x * 0.68 * _k, 47.0 * _k))
	_play_row.size = play.size; _play_row.position = Vector2(-6.0 * _k, 0)
	_bar.position = c + BAR_AT.position * _k; _bar.size = BAR_AT.size * _k; _bar.fit(_k)
	var miss := maxf((UiKit.TOUCH_MIN - BAR_AT.size.y * _k) * 0.5, 0.0)       # the bar is slim, the place that feels the thumb is not
	for code: String in language_buttons:
		(language_buttons[code] as MenuCard).bleed = Vector2(0, miss); (language_buttons[code] as MenuCard).lay(c, _k)
	settings_button.bleed = Vector2(maxf(8.0 * _k, (64.0 - GEAR_AT.size.x * _k) * 0.5), miss); settings_button.lay(c, _k)
	var g := settings_button.get_node("Gear") as Control
	g.size = Vector2.ONE * 40.0 * _k; g.position = (settings_button.size - g.size) * 0.5
	g.queue_redraw(); _heads.queue_redraw(); _bar_lines.queue_redraw()
	var m := UiKit.safe_margins(get_viewport()); var w := minf(760.0, size.x - m.x - m.z)
	settings_panel.size = Vector2(w, minf(640.0, size.y - 24.0))
	settings_panel.position = ((size - settings_panel.size) * 0.5).floor()
	_settings_title.position = Vector2(36, 12); _settings_title.size = Vector2(w - 160, 76)
	close.position = Vector2(w - 104, 2); close.size = Vector2(96, 96)
	settings_view.position = Vector2(34, 104); settings_view.size = Vector2(w - 68, 470)
	_thanks.position = Vector2(20, settings_panel.size.y - 40); _thanks.size = Vector2(w - 40, 30)


func _place_cities() -> void:
	var x := CITIES_AT.position.x; var o := _origin()
	for id: String in city_buttons:
		var b := city_buttons[id] as MenuCard
		b.area = Rect2(x, CITIES_AT.position.y, float(_wide.get(id, 242.0)), CITIES_AT.size.y)
		b.plate._mat.set_shader_parameter("place", _covering(b.area.size))
		b.lay(o, _k); x += b.area.size.x + 17.0


## The picture (2:1) fills a card of any width without being pulled out of shape.
func _covering(s: Vector2) -> Vector4:
	var want := s.y * 2.03                                                     # width of the picture at the height of the card
	if want >= s.x: var over := (want / s.x - 1.0) * 0.5; return Vector4(-over, 0.0, 1.0 + over, 1.0)
	var tall := (s.x / want - 1.0) * 0.5; return Vector4(0.0, -tall, 1.0, 1.0 + tall)


## Eight teeth and a hole.
static func draw_gear(on: Control, color: Color) -> void:
	var c := on.size * 0.5; var r := on.size.x * 0.5; var rim := PackedVector2Array()
	for i in 8:
		var a := TAU * i / 8.0
		for p: Array in [[-0.27, 0.74], [-0.15, 1.0], [0.15, 1.0], [0.27, 0.74]]: rim.append(c + Vector2.from_angle(a + float(p[0])) * r * float(p[1]))
	var hole := PackedVector2Array(); var n := rim.size()
	for i in n: hole.append(c + (rim[i] - c).normalized() * r * 0.37)
	var pts := rim + hole; var idx := PackedInt32Array(); var cols := PackedColorArray([color])
	for i in n: var j := (i + 1) % n; idx.append_array([i, j, n + i, j, n + j, n + i])
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), idx, pts, cols)
	for ring: PackedVector2Array in [rim, hole]: on.draw_polyline(ring + PackedVector2Array([ring[0]]), color, 1.4, true)


func _draw_heads() -> void:
	var f := UiKit.menu_font(); var o := _origin(); var fs := int(26.0 * _k)
	for h: Array in [["ui_city", CITY_HEAD], ["ui_vehicle", RIDE_HEAD]]:
		var said := tr(h[0]).to_upper(); var at: Vector2 = o + (h[1] as Vector2) * _k
		_heads.draw_string(f, at + Vector2(0, fs * 0.36), said, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.CREAM)
		var from := at.x + f.get_string_size(said, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 14.0 * _k; var to := o.x + HEAD_LINE_TO * _k
		var y := roundf(at.y) + 0.5
		_heads.draw_polyline_colors([Vector2(from, y), Vector2(lerpf(from, to, 0.6), y), Vector2(to, y)], [Color(0.8, 0.84, 0.92, 0.42), Color(0.8, 0.84, 0.92, 0.30), Color(0.8, 0.84, 0.92, 0.0)], 1.5)


func _draw_bar_lines() -> void:
	var c := _corner(); var now: String = settings.value("language")
	for h: Array in [[104.0, "en", "gu"], [230.0, "gu", "hi"]]:
		if now in h: continue
		var x := roundf(c.x + (BAR_AT.position.x + float(h[0])) * _k) + 0.5
		_bar_lines.draw_line(Vector2(x, c.y + 45.0 * _k), Vector2(x, c.y + 77.0 * _k), Color(1, 1, 1, 0.32), 1.5)
