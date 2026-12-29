class_name Notices
extends VBoxContainer
## Short messages under the meter: what the passenger says, and small game notes (Bus.toast).

const TOAST_TIME := 3.2
const CHAT_TIME := 5.5
var toast_box: PanelContainer
var toast_label: Label
var chat_box: PanelContainer
var chat_name: Label
var chat_label: Label
var pinned := false  ## the spoken code stays up while the keypad is open
var _toast_left := 0.0
var _chat_left := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(600, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_constant_override("separation", 10)
	toast_label = UiKit.label("", "LightStrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
	toast_label.custom_minimum_size.x = 540
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	toast_box = PhoneScreen.tile(UiKit.INDIGO, toast_label, Vector2(24, 10))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat_name = UiKit.label("", "CaptionLabel")
	chat_name.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	chat_name.add_theme_color_override("font_color", UiKit.KITE)
	chat_label = UiKit.label("", "StrongLabel")
	chat_label.add_theme_font_size_override("font_size", 30)
	chat_label.custom_minimum_size.x = 540
	chat_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	chat_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	v.add_child(chat_name)
	v.add_child(chat_label)
	chat_box = PhoneScreen.tile(UiKit.IVORY, v, Vector2(24, 8))
	add_child(toast_box)
	add_child(chat_box)
	toast_box.visible = false
	chat_box.visible = false


func toast(text: String) -> void:
	toast_label.text = text
	_toast_left = TOAST_TIME
	_pop(toast_box)


func say(who: String, text: String, pin: bool = false) -> void:
	chat_name.text = who
	chat_label.text = text
	pinned = pin
	_chat_left = CHAT_TIME
	_pop(chat_box)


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
