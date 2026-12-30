class_name KitButton
extends Button
## A button any finger can press. Godot turns only the first finger into a mouse, so a plain Button
## is dead while the other thumb steers. This one listens to the touches themselves.

signal held                ## kept down for a while; `pressed` then stays away

const HOLD_S := 0.38
@export var haptic: String = "tap"
var finger := -1
var _held_style := false
var _down_at := 0
var _was_held := false
var _tw: Tween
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
			_was_held = false
			_show_held(true)
			if not held.get_connections().is_empty(): _wait_for_hold()
			if haptic != "": Haptics.play(haptic)
		elif touch.index == finger:
			finger = -1
			_show_held(false)
			if not touch.canceled and not disabled and not _was_held and Rect2(Vector2.ZERO, size).grow(12).has_point(touch.position):
				pressed.emit()
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == finger:
		_show_held(Rect2(Vector2.ZERO, size).grow(12).has_point((event as InputEventScreenDrag).position))


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		finger = -1
		_show_held(false)


func _wait_for_hold() -> void:
	_down_at += 1
	var press := _down_at
	await get_tree().create_timer(HOLD_S, true).timeout
	if press != _down_at or finger == -1 or not is_inside_tree(): return
	_was_held = true
	Haptics.play("tap")
	held.emit()


func _show_held(on: bool) -> void:
	if on == _held_style: return
	_held_style = on
	if is_inside_tree():                                # gives way under the thumb
		pivot_offset = size * 0.5
		if _tw != null: _tw.kill()
		_tw = create_tween()
		_tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		_tw.tween_property(self, "scale", Vector2.ONE * (0.955 if on else 1.0), 0.07 if on else 0.16).set_trans(Tween.TRANS_BACK if not on else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if get_theme_stylebox("pressed") is StyleBoxEmpty:  # a bare icon shows the press by its tint
		self_modulate = UiKit.MARIGOLD if on else Color.WHITE
		return
	for n in ["normal", "hover"]:
		if on:
			_rest[n] = get_theme_stylebox(n) if has_theme_stylebox_override(n) else null
			add_theme_stylebox_override(n, get_theme_stylebox("pressed"))
		elif _rest.get(n) != null: add_theme_stylebox_override(n, _rest[n])
		else: remove_theme_stylebox_override(n)
