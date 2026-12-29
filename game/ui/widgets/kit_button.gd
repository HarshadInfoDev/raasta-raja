class_name KitButton
extends Button
## A button any finger can press. Godot turns only the first finger into a mouse, so a plain Button
## is dead while the other thumb steers. This one listens to the touches themselves.

@export var haptic: String = "tap"
var finger := -1
var _held_style := false
var _rest: Dictionary = {}  ## overrides to put back after a press


static func make(text_key: String, variation: String = "", icon_name: String = "") -> KitButton:
	var b := KitButton.new()
	b.text = text_key
	b.theme_type_variation = variation
	if icon_name != "":
		b.icon = UiKit.icon(icon_name)
		b.expand_icon = false
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT if text_key != "" else HORIZONTAL_ALIGNMENT_CENTER
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(UiKit.TOUCH_MIN, UiKit.TOUCH_MIN)
	return b


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		accept_event()  # the same press also arrives as a touch
	elif event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		accept_event()
		if touch.pressed:
			if disabled or finger != -1: return
			finger = touch.index
			_show_held(true)
			if haptic != "": Haptics.play(haptic)
		elif touch.index == finger:
			finger = -1
			_show_held(false)
			if not touch.canceled and not disabled and Rect2(Vector2.ZERO, size).grow(12).has_point(touch.position):
				pressed.emit()
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == finger:
		_show_held(Rect2(Vector2.ZERO, size).grow(12).has_point((event as InputEventScreenDrag).position))


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		finger = -1
		_show_held(false)


func _show_held(on: bool) -> void:
	if on == _held_style: return
	_held_style = on
	if get_theme_stylebox("pressed") is StyleBoxEmpty:  # a bare icon shows the press by its tint
		self_modulate = UiKit.MARIGOLD if on else Color.WHITE
		return
	for n in ["normal", "hover"]:
		if on:
			_rest[n] = get_theme_stylebox(n) if has_theme_stylebox_override(n) else null
			add_theme_stylebox_override(n, get_theme_stylebox("pressed"))
		elif _rest.get(n) != null: add_theme_stylebox_override(n, _rest[n])
		else: remove_theme_stylebox_override(n)
