class_name LoadingScreen
extends Control
## Stands over everything while the city is built: logo, what is happening, a line of advice. Never names a city itself,
## the pack does. Building blocks the main thread, so step() is called between the parts and draws one picture each time.

const TIPS := 6
var bar := 0.0
var _what := UiKit.label("ui_loading", "LightStrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
var _tip: Label
var _words := HBoxContainer.new()
var _logo := TextureRect.new()
var _line := Control.new()


func _init(city: String = "", pick: int = 0) -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiKit.theme()
	add_child(Backdrop.new())
	_logo.texture = load(TitleScreen.LOGO)
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(_logo)
	_what.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	_what.text = UiText.t("ui_loading", {"city": city})
	_tip = UiKit.label(["ui_tip_1", "ui_tip_2", "ui_tip_3", "ui_tip_4", "ui_tip_5", "ui_tip_6"][absi(pick) % TIPS], "LightLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_tip.add_theme_color_override("font_color", Color(UiKit.IVORY, 0.78))
	_words.alignment = BoxContainer.ALIGNMENT_CENTER
	_words.add_theme_constant_override("separation", 16)
	for k: String in ["ui_tagline_1", "ui_tagline_2", "ui_tagline_3"]:
		var l := UiKit.label(k, "GoldTitleLabel")
		l.add_theme_font_size_override("font_size", 36)
		_words.add_child(l)
	for c: Control in [_words, _what, _tip, _line]: add_child(c)
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.draw.connect(func() -> void:
		var m := UiMesh.new()
		m.plate(Rect2(0, 0, _line.size.x, 10), Color(1, 1, 1, 0.16), 5)
		if bar > 0.03: m.plate(Rect2(0, 0, _line.size.x * bar, 10), UiKit.MARIGOLD, 5)
		m.draw(_line))
	resized.connect(_layout)


func _ready() -> void: _layout()


func _layout() -> void:
	var h := size.y * 0.60
	_logo.size = Vector2(h * 1254.0 / 880.0, h)
	_logo.position = Vector2((size.x - _logo.size.x) * 0.5, size.y * 0.015)
	_words.position = Vector2(0, size.y * 0.625); _words.size = Vector2(size.x, 50)
	var y := size.y * 0.722
	_what.position = Vector2(0, y); _what.size = Vector2(size.x, 40)
	_line.size = Vector2(minf(560.0, size.x - 80.0), 10); _line.position = Vector2((size.x - _line.size.x) * 0.5, y + 52)
	_tip.position = Vector2(40, y + 66); _tip.size = Vector2(size.x - 80, 44)


## Shows how far it is and lets one picture be drawn.
func step(share: float) -> void:
	bar = clampf(share, 0.0, 1.0)
	_line.queue_redraw()
	await get_tree().process_frame
	await get_tree().process_frame
