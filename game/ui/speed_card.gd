class_name SpeedCard
extends CanvasLayer
## The result of the speed test on one page, made to be photographed or copied.

signal closed
var text_label: Label
var copy: KitButton


func _init(report: String) -> void:
	layer = 61
	process_mode = Node.PROCESS_MODE_ALWAYS
	var back := ColorRect.new(); back.color = UiKit.INDIGO_DEEP; back.set_anchors_preset(Control.PRESET_FULL_RECT); add_child(back)
	back.theme = UiKit.theme()
	var box := VBoxContainer.new(); box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 28); box.add_theme_constant_override("separation", 12); back.add_child(box)
	var head := UiKit.label("ui_speed_send", "StrongLabel"); head.add_theme_color_override("font_color", UiKit.MARIGOLD); head.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; box.add_child(head)
	text_label = UiKit.label(report, "StrongLabel"); text_label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED; text_label.add_theme_color_override("font_color", UiKit.IVORY); text_label.add_theme_font_size_override("font_size", 33); text_label.add_theme_constant_override("line_spacing", -4)
	text_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; box.add_child(text_label)
	box.add_child(UiKit.spacer())
	var row := HBoxContainer.new(); row.add_theme_constant_override("separation", 16); box.add_child(row)
	copy = KitButton.make("ui_speed_copy", "GoButton"); copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL; copy.pressed.connect(func() -> void: DisplayServer.clipboard_set(report); copy.text = "ui_speed_copied"); row.add_child(copy)
	var shut := KitButton.make("ui_speed_close", "QuietButton"); shut.size_flags_horizontal = Control.SIZE_EXPAND_FILL; shut.pressed.connect(func() -> void: closed.emit(); queue_free()); row.add_child(shut)
