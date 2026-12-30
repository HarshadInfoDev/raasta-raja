class_name SpeechBubble
extends Control
## Subtitles of what is said around the vehicle. A small bubble low beside the steering. Its tail points at the driver
## when the driver talks; for others it has no tail and says who it is.
## It grows upwards from its lower edge, takes no touch and leaves by itself.

const STAY := 4.2          ## at least this long
const READ_ON := 1.4       ## and this much longer than the voice
const FADE := 0.15
const TAIL := 22.0

var label: Label
var tail_right := true     ## the driver is to the right of the bubble
var who: Label
var _box := PanelContainer.new()
var _stay := STAY
var _age := STAY


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	visible = false
	_box.add_theme_stylebox_override("panel", UiKit.framed(Color(UiKit.IVORY, 0.95), Color(1, 1, 1, 0.9), 2, 24, Vector2(18, 6)))
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	label = UiKit.label("", "StrongLabel")
	label.add_theme_font_size_override("font_size", 25)
	label.add_theme_constant_override("line_spacing", -6)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	who = UiKit.label("", "CaptionLabel")
	who.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	who.add_theme_color_override("font_color", UiKit.KITE)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(who)
	v.add_child(label)
	_box.add_child(v)


## `speaker` is empty for the driver.
func say(text: String, seconds: float = 0.0, speaker: String = "") -> void:
	_age = 0.0
	_stay = maxf(STAY, seconds + READ_ON)
	label.text = text
	who.text = speaker
	who.visible = speaker != ""
	visible = true
	modulate.a = 0.0


func is_drivers() -> bool:
	return visible and not who.visible


## `foot` is the lower corner on the side away from the driver.
func place(foot: Vector2, width: float, driver_on_right: bool) -> void:
	tail_right = driver_on_right
	label.custom_minimum_size.x = width - TAIL - 32.0
	# A wrapped label knows its height only once it has its width.
	label.size.x = label.custom_minimum_size.x
	_box.reset_size()
	size = Vector2(width, _box.get_combined_minimum_size().y)
	_box.size = Vector2(width - TAIL, size.y)
	_box.position.x = 0.0 if tail_right else TAIL
	position = Vector2(foot.x if tail_right else foot.x - width, foot.y - size.y)
	queue_redraw()


func _process(delta: float) -> void:
	if not visible: return
	_age += delta
	modulate.a = clampf(minf(_age, _stay - _age) / FADE, 0.0, 1.0)
	if _age >= _stay: visible = false


func _draw() -> void:
	if who.visible: return
	var m := UiMesh.new()
	var x := size.x - TAIL - 3.0 if tail_right else TAIL + 3.0
	var tip := size.x if tail_right else 0.0
	var y := size.y - 24.0
	var tail := PackedVector2Array([Vector2(x, y - 14.0), Vector2(tip, y + 4.0), Vector2(x, y + 12.0)])
	if not tail_right: tail.reverse()
	m.poly(tail, Color(UiKit.IVORY, 0.95))
	m.draw(self)
