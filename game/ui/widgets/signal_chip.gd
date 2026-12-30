class_name SignalChip
extends Control
## The next traffic signal in small: the light it shows now, how long still, and how far. It appears on the way to a
## signal, so that nobody has to search the sky for it, whatever the view.

const WIDE := Vector2(216, 60)
const FROM_M := 95.0
const LIT: Array[Color] = [Color("2EE58C"), Color("FFC02E"), Color("FF4B57")]
var light := -1              ## 0 green, 1 yellow, 2 red, -1 none
var _left := -1
var _metres := -1


func _init() -> void:
	size = WIDE
	custom_minimum_size = WIDE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false


## `ahead` as TrafficRules.ahead(): light, light_m, light_s.
func show_ahead(ahead: Dictionary) -> void:
	var on: bool = int(ahead.get("light", -1)) >= 0 and float(ahead.get("light_m", INF)) < FROM_M
	visible = on
	if not on: light = -1; return
	var now: Array = [int(ahead.light), ceili(ahead.light_s), int(maxf(ahead.light_m, 0.0) / 5.0) * 5]
	if now == [light, _left, _metres]: return
	light = now[0]; _left = now[1]; _metres = now[2]
	queue_redraw()


func _draw() -> void:
	var m := UiMesh.new()
	m.glass(Rect2(Vector2.ZERO, size), 28.0)
	for i in 3:                                  # red first, as the lamps stand from the top
		var k := 2 - i
		var at := Vector2(31 + i * 34, 30)
		if k == light: m.disc(at, 17.0, Color(LIT[k], 0.28))
		m.disc(at, 12.5, LIT[k] if k == light else Color(LIT[k].darkened(0.55), 0.55))
	m.draw(self)
	var font := UiKit.number_font()
	draw_string(font, Vector2(126, 30), "%d s" % _left, HORIZONTAL_ALIGNMENT_LEFT, -1, 30, LIT[light])
	draw_string(font, Vector2(126, 50), UiText.distance(_metres), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, Color(UiKit.IVORY, 0.8))
