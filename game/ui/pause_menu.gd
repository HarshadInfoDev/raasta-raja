class_name PauseMenu
extends Control
## Stops the world. Resume, settings, and the way back to the title when somebody listens for it.

signal resumed
signal exit_pressed
signal test_pressed
var resume: KitButton
var exit: KitButton
var test: KitButton
var settings_view := SettingsView.new()
var _panel := Panel.new()
var _band := KiteBand.new()
var _left := VBoxContainer.new()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	_panel.add_theme_stylebox_override("panel", UiKit.framed(UiKit.IVORY, UiKit.INDIGO_DEEP, 8, 26))
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_band.title = "ui_paused"
	_panel.add_child(_band)
	resume = KitButton.make("ui_resume", "GoButton", "play")
	resume.pressed.connect(func() -> void: resumed.emit())
	exit = KitButton.make("ui_exit_title", "QuietButton", "leave")
	exit.pressed.connect(func() -> void: exit_pressed.emit())
	_left.add_theme_constant_override("separation", 16)
	_left.add_child(resume)
	_left.add_child(exit)
	test = KitButton.make("ui_speed_test", "QuietButton")
	test.pressed.connect(func() -> void: test_pressed.emit())
	_left.add_child(test)
	_panel.add_child(_left)
	_panel.add_child(settings_view)
	resized.connect(_layout)
	_layout()


func _layout() -> void:
	var m := UiKit.safe_margins(get_viewport())
	var w := minf(1080.0, size.x - m.x - m.z)
	var h := 620.0
	_panel.size = Vector2(w, h)
	_panel.position = ((size - _panel.size) * 0.5).floor()
	_band.position = Vector2(8, 8)
	_band.size = Vector2(w - 16, 88)
	_left.position = Vector2(34, 122)
	_left.size = Vector2(360, 0)
	settings_view.position = Vector2(430, 122)
	settings_view.size = Vector2(w - 464, h - 150)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(UiKit.INDIGO_DEEP, 0.72))
