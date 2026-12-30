class_name Notices
extends Control
## Short messages: what the passenger says stands low beside the instrument, small game notes (Bus.toast) run
## through the narrow strip at the very top. The road between them stays free.

const TOAST_TIME := 3.2
const CHAT_TIME := 5.5
var toast_box: PanelContainer
var toast_label: Label
var chat_box: PanelContainer
var chat_name: Label
var chat_label: Label
var pinned := false  ## the spoken code stays up while the keypad is open
var _strip := Rect2(0, 0, 600, 60)
var _foot := Vector2.ZERO
var _wide := 330.0
var _to_right := true
var _toast_left := 0.0
var _chat_left := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_label = UiKit.label("", "LightStrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
	toast_label.add_theme_font_size_override("font_size", 25)
	toast_label.add_theme_constant_override("line_spacing", -6)
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	toast_box = PhoneScreen.tile(UiKit.INDIGO, toast_label, Vector2(24, 6))
	toast_box.add_theme_stylebox_override("panel", UiKit.plate(Color(UiKit.INDIGO_DEEP, 0.86), 26, 0, Color.BLACK, Vector2(24, 6)))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat_name = UiKit.label("", "CaptionLabel")
	chat_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	chat_name.add_theme_color_override("font_color", UiKit.KITE)
	chat_label = UiKit.label("", "StrongLabel")
	chat_label.add_theme_font_size_override("font_size", 25)
	chat_label.add_theme_constant_override("line_spacing", -6)
	chat_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chat_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(chat_name)
	v.add_child(chat_label)
	chat_box = PhoneScreen.tile(UiKit.IVORY, v, Vector2(20, 6))
	chat_box.add_theme_stylebox_override("panel", UiKit.framed(Color(UiKit.IVORY, 0.95), Color(1, 1, 1, 0.9), 2, 24, Vector2(20, 6)))
	add_child(toast_box)
	add_child(chat_box)
	toast_box.visible = false
	chat_box.visible = false


## strip: where notes may stand, from its upper edge. foot: the lower corner of the passenger's words, growing up and
## away from it, `to_right` or to the left.
func place(strip: Rect2, foot: Vector2, wide: float, to_right: bool) -> void:
	_strip = strip; _foot = foot; _wide = wide; _to_right = to_right
	_settle()


func _settle() -> void:
	var font := toast_label.get_theme_font("font")
	var need := font.get_string_size(toast_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x + 4.0
	toast_label.custom_minimum_size.x = minf(need, _strip.size.x - 48.0)
	toast_label.size.x = toast_label.custom_minimum_size.x
	toast_box.size = toast_box.get_combined_minimum_size()
	toast_box.position = Vector2(_strip.get_center().x - toast_box.size.x * 0.5, _strip.position.y)
	chat_label.custom_minimum_size.x = _wide - 40.0
	chat_label.size.x = chat_label.custom_minimum_size.x
	chat_box.reset_size()
	chat_box.position = Vector2(_foot.x if _to_right else _foot.x - _wide, _foot.y - chat_box.size.y)


func toast(text: String) -> void:
	toast_label.text = text
	_toast_left = TOAST_TIME
	_pop(toast_box)
	_settle()


func say(who: String, text: String, pin: bool = false) -> void:
	chat_name.text = who
	chat_label.text = text
	pinned = pin
	_chat_left = CHAT_TIME
	_pop(chat_box)
	_settle()
	_settle.call_deferred()              # a wrapped line knows its height only now


func clear_chat() -> void:
	pinned = false
	_chat_left = 0.0
	chat_box.visible = false


func _pop(box: Control) -> void:
	box.visible = true
	box.modulate.a = 0.0
	if is_inside_tree(): create_tween().tween_property(box, "modulate:a", 1.0, 0.12)
	else: box.modulate.a = 1.0


func _process(delta: float) -> void:
	if toast_box.visible:
		_toast_left -= delta
		if _toast_left <= 0.0: toast_box.visible = false
	if chat_box.visible and not pinned:
		_chat_left -= delta
		if _chat_left <= 0.0: chat_box.visible = false
