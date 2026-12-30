class_name MeterPlate
extends Control
## The digital instrument: speed in the middle over a bar of light, the limit and the tank on the left, the fare and
## the hire flag on the right. It stands low in the middle, over the player's own vehicle, where nothing is hidden.
## The pane is drawn once; while driving only the speed is written again, and only when the number changes.

const WIDE := Vector2(446, 106)
const BARS := 20
var fare: DrumCounter
var top_kmh := 60.0
var electric := false
var lights := false:
	set(v): if lights != v: lights = v; queue_redraw()
var _flag_key := ""
var _flag_color := UiKit.INK_SOFT
var _shown := 0
var _limit := 0
var _fuel := 1.0
var _number := Control.new()


func _init() -> void:
	custom_minimum_size = WIDE
	size = WIDE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	fare = DrumCounter.make(4, Vector2(15.5, 36), true, true)
	fare.theme_type_variation = "LightLabel"
	fare.position = Vector2(298, 53)
	add_child(fare)
	_number.position = Vector2(WIDE.x * 0.5 - 4.0, 0)
	_number.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_number.draw.connect(_draw_number)
	add_child(_number)


func show_flag(text_key: String, color: Color) -> void:
	if text_key == _flag_key and color == _flag_color: return
	_flag_key = text_key
	_flag_color = color
	queue_redraw()


func show_speed(kmh: float) -> void:
	if _shown == roundi(kmh): return
	_shown = roundi(kmh)
	_number.queue_redraw()


## 0 = no limit known here.
func show_limit(kmh: int) -> void:
	if kmh == _limit: return
	_limit = kmh
	queue_redraw()
	_number.queue_redraw()


func show_fuel(share: float) -> void:
	if absf(share - _fuel) < 0.02: return
	_fuel = share
	queue_redraw()


func too_fast() -> bool: return _limit > 0 and _shown > _limit + 3


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED: queue_redraw()


func _draw() -> void:
	var m := UiMesh.new()
	m.glass(Rect2(Vector2.ZERO, size), 30.0)
	if _limit > 0:
		m.disc(Vector2(48, 53), 30.0, UiKit.KITE)
		m.disc(Vector2(48, 53), 23.5, UiKit.IVORY)
	var low := _fuel < 0.2
	m.rect(Rect2(92, 72, 50, 7), Color(1, 1, 1, 0.18))
	if _fuel > 0.02: m.rect(Rect2(92, 72, 50.0 * clampf(_fuel, 0.0, 1.0), 7), UiKit.KITE.lightened(0.2) if low else UiKit.IVORY)
	if _flag_key != "": m.plate(Rect2(298, 14, 132, 32), _flag_color, 16)
	m.draw(self)
	var pic := UiKit.icon("battery" if electric else "fuel")
	draw_texture_rect(pic, Rect2(101, 30, 32, 32), false, UiKit.KITE.lightened(0.25) if low else Color(UiKit.IVORY, 0.85))
	if lights: draw_texture_rect(UiKit.icon("lights"), Rect2(144, 14, 26, 26), false, Color("7FE3A8"))
	if _limit > 0: _centered(self, UiKit.number_font(), 34, str(_limit), Vector2(48, 64), UiKit.INK)
	if _flag_key == "": return
	var bold := UiKit.bold_font(); var fs := 21; var text := tr(_flag_key)
	while fs > 15 and bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 116.0: fs -= 1
	_centered(self, bold, fs, text, Vector2(364, 30.0 + (bold.get_ascent(fs) - bold.get_descent(fs)) * 0.5), UiKit.IVORY)


func _draw_number() -> void:
	var hot := too_fast()
	var ink := Color("FF5A6E") if hot else UiKit.IVORY
	_centered(_number, UiKit.number_font(), 82, str(_shown), Vector2(0, 66), ink)
	_centered(_number, UiKit.body_font(), 18, tr("ui_kmh"), Vector2(0, 98), Color(UiKit.IVORY, 0.75))
	var m := UiMesh.new()
	var lit := int(ceilf(clampf(_shown / top_kmh, 0.0, 1.0) * BARS))
	for i in BARS:
		var x := (i - BARS * 0.5) * 6.6
		var c := Color(1, 1, 1, 0.16)
		if i < lit: c = ink if hot else UiKit.MARIGOLD.lerp(UiKit.KITE.lightened(0.15), clampf((i - BARS * 0.6) / (BARS * 0.4), 0.0, 1.0))
		m.rect(Rect2(x, 73, 4.2, 7), c)
	m.draw(_number)


static func _centered(on: CanvasItem, font: Font, fs: int, text: String, at: Vector2, ink: Color) -> void:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	on.draw_string(font, at - Vector2(w * 0.5, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)
