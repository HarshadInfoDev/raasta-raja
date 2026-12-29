class_name MeterPlate
extends Control
## Speed dial, fare drums and the hire flag in one enamel plate at the top of the windscreen.
## The face is drawn once. While driving only the needle turns and the number is written again.

const DIAL_MAX := 80.0
const CENTER := Vector2(88, 86)
const RADIUS := 66.0
const FROM := 150.0  ## degrees
const TO := 390.0
var fare: DrumCounter
var _flag_key := ""
var _flag_color := UiKit.INK_SOFT
var _shown := 0
var _angle := 0.0    ## where the needle is, in km/h
var _needle := Control.new()
var _number := Control.new()


func _init() -> void:
	custom_minimum_size = Vector2(416, 150)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	fare = DrumCounter.make(4, Vector2(29, 46))
	fare.theme_type_variation = "LightLabel"
	fare.position = Vector2(178, 88)
	add_child(fare)
	for c: Control in [_needle, _number]:
		c.position = CENTER
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(c)
	_needle.rotation = deg_to_rad(FROM)
	_needle.draw.connect(_draw_needle)
	_number.draw.connect(_draw_number)


func show_flag(text_key: String, color: Color) -> void:
	if text_key == _flag_key and color == _flag_color: return
	_flag_key = text_key
	_flag_color = color
	queue_redraw()


func show_speed(kmh: float) -> void:
	_angle = lerpf(_angle, minf(kmh, DIAL_MAX), 0.35)
	_needle.rotation = deg_to_rad(lerpf(FROM, TO, _angle / DIAL_MAX))
	if _shown != roundi(kmh):
		_shown = roundi(kmh)
		_number.queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED: queue_redraw()


func _draw() -> void:
	var m := UiMesh.new()
	m.plate(Rect2(Vector2.ZERO, size), UiKit.INDIGO_DEEP, 20, UiKit.INDIGO_LIFT, 3)
	var f := Rect2(178, 13, 216, 42)
	m.poly(PackedVector2Array([f.position, f.position + Vector2(f.size.x, 0), f.end - Vector2(18, f.size.y * 0.5),
		f.end, f.position + Vector2(0, f.size.y)]), _flag_color)
	m.arc(CENTER, RADIUS, deg_to_rad(FROM), deg_to_rad(TO), 48, 3.0, UiKit.IVORY)
	for i in 9:
		var dir := Vector2.from_angle(deg_to_rad(lerpf(FROM, TO, i / 8.0)))
		m.line(CENTER + dir * (RADIUS - (15.0 if i % 2 == 0 else 9.0)), CENTER + dir * RADIUS, 4.0 if i % 2 == 0 else 2.5, UiKit.IVORY)
	m.draw(self)
	_centered(self, UiKit.body_font(), 24, tr("ui_kmh"), CENTER + Vector2(0, 50))
	if _flag_key == "": return
	var bold := UiKit.bold_font()
	_centered(self, bold, 27, tr(_flag_key), Vector2(f.get_center().x, roundf(f.position.y + (f.size.y - bold.get_height(27)) * 0.5) + bold.get_ascent(27) + 1.0))


func _draw_needle() -> void:
	var m := UiMesh.new()
	m.poly(PackedVector2Array([Vector2(34, 7), Vector2(RADIUS + 3.0, 0), Vector2(34, -7)]), UiKit.MARIGOLD)
	m.draw(_needle)


func _draw_number() -> void:
	_centered(_number, UiKit.bold_font(), 50, str(_shown), Vector2(0, 17))


static func _centered(on: CanvasItem, font: Font, fs: int, text: String, at: Vector2) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	on.draw_string(font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.IVORY)
