class_name PhoneScreen
extends VBoxContainer
## Base for one page of the in-game phone. `refresh()` rebuilds what the page shows from the ride data.

var rides: RideManager
var title_key := ""


func _init() -> void:
	add_theme_constant_override("separation", 14)
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func setup(manager: RideManager) -> void:
	rides = manager
	build()


func build() -> void:
	pass


func refresh() -> void:
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and rides != null and is_visible_in_tree(): refresh()


static func row(gap: int = 12) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", gap)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


static func tile(fill: Color, inner: Control, pad: Vector2 = Vector2(18, 10)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiKit.plate(fill, 14, 0, Color.BLACK, pad))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(inner)
	return p


static func one_line(l: Label) -> Label:
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	l.clip_text = true
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func first_name(full: String) -> String:
	return full.get_slice(" ", 0)
