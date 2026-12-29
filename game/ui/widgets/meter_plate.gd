class_name MeterPlate
extends Control
## Speed dial, fare drums and the hire flag in one enamel plate at the top of the windscreen.

const DIAL_MAX := 80.0
var speed_kmh := 0.0
var fare: DrumCounter
var flag_text: Label
var _shown := -1
var _needle := 0.0
var _flag_color := UiKit.INK_SOFT


func _init() -> void:
	custom_minimum_size = Vector2(416, 150)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	flag_text = UiKit.label("", "LightStrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
	flag_text.add_theme_font_size_override("font_size", 27)
	flag_text.position = Vector2(178, 13)
	flag_text.size = Vector2(216, 42)
	fare = DrumCounter.make(4, Vector2(29, 46))
	fare.theme_type_variation = "LightLabel"
	fare.position = Vector2(178, 88)
	add_child(flag_text)
	add_child(fare)


func show_flag(text_key: String, color: Color) -> void:
	flag_text.text = text_key
	_flag_color = color
	queue_redraw()


func show_speed(kmh: float) -> void:
	speed_kmh = kmh
	_needle = lerpf(_needle, minf(kmh, DIAL_MAX), 0.35)
	if absf(_needle - kmh) > 0.15 or _shown != roundi(kmh):
		_shown = roundi(kmh)
		queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	draw_style_box(UiKit.framed(UiKit.INDIGO_DEEP, UiKit.INDIGO_LIFT, 3, 20), r)
	# hire flag
	var f := Rect2(178, 13, 216, 42)
	draw_colored_polygon(PackedVector2Array([f.position, f.position + Vector2(f.size.x, 0), f.end - Vector2(18, f.size.y * 0.5),
		f.end, f.position + Vector2(0, f.size.y)]), _flag_color)
	var c := Vector2(88, 86)
	var rad := 66.0
	var a0 := deg_to_rad(150.0)
	var a1 := deg_to_rad(390.0)
	draw_arc(c, rad, a0, a1, 48, UiKit.IVORY, 3.0, true)
	for i in 9:
		var a := lerpf(a0, a1, i / 8.0)
		var dir := Vector2.from_angle(a)
		draw_line(c + dir * (rad - (15.0 if i % 2 == 0 else 9.0)), c + dir * rad, UiKit.IVORY, 4.0 if i % 2 == 0 else 2.5, true)
	var na := lerpf(a0, a1, _needle / DIAL_MAX)
	var nd := Vector2.from_angle(na)
	var side := nd.orthogonal() * 7.0
	draw_colored_polygon(PackedVector2Array([c + nd * 34.0 + side, c + nd * (rad + 3.0), c + nd * 34.0 - side]), UiKit.MARIGOLD)
	var font := UiKit.bold_font()
	var s := str(maxi(_shown, 0))
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 50).x
	draw_string(font, c + Vector2(-w * 0.5, 17), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 50, UiKit.IVORY)
	var unit := tr("ui_kmh")
	var body := UiKit.body_font()
	var uw := body.get_string_size(unit, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	draw_string(body, c + Vector2(-uw * 0.5, 50), unit, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, UiKit.IVORY)
