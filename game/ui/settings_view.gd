class_name SettingsView
extends VBoxContainer
## Settings, used by the phone, the pause menu and the title. Six short pages, no scrolling.

const PAGES: Array[String] = ["ui_set_controls", "ui_set_sound", "ui_graphics", "ui_language", "ui_set_memes", "ui_set_camera"]
const PICTURES: Array[String] = ["cam_cockpit", "speaker", "star", "globe", "horn", "camera"]
var settings: UiSettings
var look: Theme = UiKit.theme()   ## the dark home screen gives its own
var page := 0
var controls: Dictionary = {}  ## setting key -> the control that changes it (for tests)
var tab_buttons: Array[KitButton] = []
var _pages: Array[VBoxContainer] = []


func _init() -> void:
	add_theme_constant_override("separation", 12)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _ready() -> void:
	if settings == null: settings = UiSettings.shared()
	var tabs := PhoneScreen.row(4)
	for i in PAGES.size():
		var b := KitButton.make(PAGES[i], "QuietButton", PICTURES[i])
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.custom_minimum_size.x = 80.0        # six share the width of the phone
		b.clip_text = true
		b.add_theme_constant_override("icon_max_width", 38)
		b.add_theme_constant_override("v_separation", 0)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 17)
		b.pressed.connect(show_page.bind(i))
		tab_buttons.append(b)
		tabs.add_child(b)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 0 if i == 4 else 10)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pages.append(v)
	add_child(tabs)
	for v in _pages: add_child(v)
	var steer: Array = [["ui_steer_wheel", UiSettings.STEER_WHEEL], ["ui_steer_buttons", UiSettings.STEER_BUTTONS]]
	if UiSettings.tilt_available(): steer.append(["ui_steer_tilt", UiSettings.STEER_TILT])
	_choice(_pages[0], "ui_steering", "steering", steer)
	_slider(_pages[0], "ui_sensitivity", "sensitivity", 0.5, 1.5)
	var pair := PhoneScreen.row(10)
	_pages[0].add_child(pair)
	_toggle(pair, "ui_left_handed", "left_handed")
	_toggle(pair, "ui_haptics", "haptics")
	var all := PhoneScreen.row(24)  # two side by side, six rows would not fit
	var talk := PhoneScreen.row(24)
	var street := PhoneScreen.row(24)
	_pages[1].add_child(all)
	_pages[1].add_child(talk)
	_pages[1].add_child(street)
	_slider(all, "ui_volume_master", "volume_master", 0.0, 1.0, true)
	_slider(all, "ui_volume_music", "volume_music", 0.0, 1.0, true)
	_slider(talk, "ui_volume_voice", "volume_voice", 0.0, 1.0, true)
	_slider(talk, "ui_volume_comic", "volume_comic", 0.0, 1.0, true)
	_slider(street, "ui_volume_vehicle", "volume_vehicle", 0.0, 1.0, true)
	_slider(street, "ui_volume_city", "volume_city", 0.0, 1.0, true)
	var langs: Array = []
	for code: String in UiText.LANGUAGES: langs.append([UiText.LANGUAGES[code], code])
	_choice(_pages[2], "ui_graphics", "graphics", [["ui_low", 0], ["ui_medium", 1], ["ui_high", 2]])
	_toggle(_pages[2], "ui_auto_quality", "auto_quality")
	var looks := PhoneScreen.row(10)
	_pages[2].add_child(looks)
	_toggle(looks, "ui_motion_blur", "motion_blur")
	_choice(_pages[3], "ui_language", "language", langs, false)
	_toggle(_pages[3], "ui_voice_jokes", "voice_jokes")
	var fun := PhoneScreen.row(10)
	_pages[4].add_child(fun)
	_toggle(fun, "ui_meme_audio", "meme_audio")
	var own := KitButton.make("ui_my_sounds", "QuietButton", "horn")
	own.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	own.add_theme_font_size_override("font_size", 26)
	own.add_theme_constant_override("icon_max_width", 34)
	own.pressed.connect(func() -> void: add_child(PackScreen.new()))
	controls["my_sounds"] = own
	fun.add_child(own)
	_choice(_pages[4], "ui_meme_mode", "meme_mode", [["ui_meme_clean", "clean"], ["ui_meme_unfiltered", "unfiltered"]])
	var spoken: Array = [["ui_as_menu", "auto"]]
	for code: String in UiText.LANGUAGES: spoken.append([UiText.LANGUAGES[code], code])
	_choice(_pages[4], "ui_voice_language", "voice_language", spoken, true, 23)
	_slider(_pages[5], "ui_camera_distance", "camera_distance", 0.7, 1.6)
	_slider(_pages[5], "ui_camera_lens", "camera_lens", -10.0, 12.0, false, 1.0)
	_slider(_pages[5], "ui_hud_size", "hud_size", 0.8, 1.15)
	_toggle(_pages[5], "ui_camera_shake", "camera_shake")
	settings.changed.connect(_on_changed)
	show_page(0)


func show_page(i: int) -> void:
	page = i
	for k in _pages.size():
		_pages[k].visible = k == i
		var kind := "PickedButton" if k == i else "QuietButton"
		tab_buttons[k].theme_type_variation = kind
		for n in ["normal", "hover", "pressed"]:  # six tabs share the width, so their sides are tighter
			var s := look.get_stylebox(n, kind).duplicate() as StyleBoxFlat
			s.content_margin_left = 2.0
			s.content_margin_right = 2.0
			tab_buttons[k].add_theme_stylebox_override(n, s)


func _on_changed(key: String) -> void:
	var c: Variant = controls.get(key)
	if c is HSlider: (c as HSlider).set_value_no_signal(settings.value(key))
	elif c is Array:
		for b: KitButton in c: _mark(b, settings.value(key) == b.get_meta("value"))
	elif c is KitButton: _mark_toggle(c, settings.value(key))


func _choice(to: VBoxContainer, title: String, key: String, options: Array, translate: bool = true, font: int = 29) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(UiKit.label(title, "StrongLabel"))
	if to == _pages[4]: v.add_theme_constant_override("separation", -2)
	var h := PhoneScreen.row(10)
	var made: Array = []
	for o: Array in options:
		var b := KitButton.make(o[0], "QuietButton")
		if not translate: b.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
		b.set_meta("value", o[1])
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", font)
		b.set_meta("tight", font < 29)
		b.pressed.connect(func() -> void: settings.put(key, o[1]))
		_mark(b, settings.value(key) == o[1])
		made.append(b)
		h.add_child(b)
	controls[key] = made
	v.add_child(h)
	to.add_child(v)


func _mark(b: KitButton, on: bool) -> void:
	b.theme_type_variation = "PickedButton" if on else "QuietButton"
	if b.get_meta("tight", false): UiKit.tight(b, 6.0, look)


func _toggle(to: Container, title: String, key: String) -> void:
	var b := KitButton.make(title, "QuietButton", "check")
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 26)
	if key == "auto_quality": b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART  # the only long one
	b.add_theme_constant_override("icon_max_width", 34)
	b.pressed.connect(func() -> void: settings.put(key, not settings.value(key)))
	controls[key] = b
	_mark_toggle(b, settings.value(key))
	to.add_child(b)


func _mark_toggle(b: KitButton, on: bool) -> void:
	_mark(b, on)
	b.icon = UiKit.icon("check" if on else "close")


## `half`: the name stands above, so that two fit beside each other.
func _slider(to: Container, title: String, key: String, low: float, high: float, half: bool = false, step: float = 0.05) -> void:
	var h: BoxContainer = VBoxContainer.new() if half else PhoneScreen.row(16)
	if half:
		h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_theme_constant_override("separation", -18)
	else: h.custom_minimum_size.y = UiKit.TOUCH_MIN
	var l := UiKit.label(title, "StrongLabel")
	if not half: l.custom_minimum_size.x = 176
	l.add_theme_font_size_override("font_size", 25 if half else 29)
	h.add_child(l)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.value = settings.value(key)
	s.focus_mode = Control.FOCUS_NONE
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_FILL
	if half: s.custom_minimum_size.y = UiKit.TOUCH_MIN - 10.0  # as tall as the page allows
	s.value_changed.connect(func(v: float) -> void: settings.put(key, snappedf(v, 0.01)))
	controls[key] = s
	h.add_child(s)
	to.add_child(h)
