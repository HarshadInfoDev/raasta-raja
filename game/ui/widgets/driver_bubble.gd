class_name DriverBubble
extends Control
## What the driver mutters, in a painted bubble on the kerb side of the vehicle.

const WIDTH := 300.0
const TAIL := 24.0
var label: Label
var _key := ""
var _left := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	label = UiKit.label("", "StrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
	label.add_theme_font_size_override("font_size", 28)
	label.add_theme_color_override("font_color", UiKit.INDIGO_DEEP)
	label.add_theme_constant_override("line_spacing", -6)
	label.custom_minimum_size.x = WIDTH - 36.0
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	add_child(label)


func say(text_key: String) -> void:
	_key = text_key
	_write()
	_left = clampf(1.8 + label.text.length() * 0.05, 2.6, 6.0)
	visible = true
	pivot_offset = Vector2(size.x, size.y * 0.5)
	scale = Vector2.ONE * 0.7
	create_tween().tween_property(self, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _write() -> void:
	label.text = UiText.look_up(_key)
	var font := label.get_theme_font("font")
	var need := font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, WIDTH - 36.0, 28, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND)
	label.position = Vector2(18, 8)
	label.size = Vector2(WIDTH - 36.0, need.y)
	size = Vector2(WIDTH + TAIL, need.y + 18.0)
	queue_redraw()


## Keeps the tail at the driver's window. Only the position changes, nothing is drawn again.
func stay_by(vehicle: Node3D, area: Rect2) -> void:
	var cam := get_viewport().get_camera_3d()
	var at := Vector2(area.get_center().x, area.end.y)
	var t := vehicle.get_global_transform_interpolated()
	var mouth := t.origin + t.basis.y * 1.3 - t.basis.x * 0.8
	if cam != null and not cam.is_position_behind(mouth): at = cam.unproject_position(mouth)
	var low := area.position
	var high := (area.end - size).max(low)
	position = (at - Vector2(size.x + 4.0, size.y * 0.6)).clamp(low, high)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and visible: _write()


func _process(delta: float) -> void:
	if not visible or get_tree().paused: return
	_left -= delta
	if _left <= 0.0: visible = false


func _draw() -> void:
	var m := UiMesh.new()
	var y := size.y * 0.6
	m.poly(PackedVector2Array([Vector2(WIDTH - 6, y - 16), Vector2(WIDTH + TAIL, y + 4), Vector2(WIDTH - 6, y + 16)]), UiKit.INDIGO_DEEP)
	m.plate(Rect2(0, 0, WIDTH, size.y), UiKit.MARIGOLD, 16, UiKit.INDIGO_DEEP, 4)
	m.poly(PackedVector2Array([Vector2(WIDTH - 8, y - 10), Vector2(WIDTH + TAIL - 9, y + 3), Vector2(WIDTH - 8, y + 10)]), UiKit.MARIGOLD)
	m.draw(self)
