class_name StarRow
extends Control
## Five stars. Tap or slide to choose when editable, half steps are shown when not.

signal chosen(stars: int)
var stars := 0.0
var editable := false
var star := 40.0
var _finger := -1


static func make(star_size: float, can_edit: bool, value: float = 0.0) -> StarRow:
	var s := StarRow.new()
	s.star = star_size
	s.editable = can_edit
	s.stars = value
	var w := maxf(star_size * 1.12, UiKit.TOUCH_MIN if can_edit else 0.0)
	s.custom_minimum_size = Vector2(w * 5.0, maxf(star_size, UiKit.TOUCH_MIN if can_edit else 0.0))
	s.mouse_filter = Control.MOUSE_FILTER_STOP if can_edit else Control.MOUSE_FILTER_IGNORE
	return s


func show_stars(v: float) -> void:
	stars = v
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not editable: return
	if event is InputEventMouseButton: accept_event()
	if event is InputEventScreenTouch:
		accept_event()
		var t := event as InputEventScreenTouch
		if t.pressed and _finger == -1:
			_finger = t.index
			_pick(t.position.x)
		elif not t.pressed and t.index == _finger: _finger = -1
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _finger:
		_pick((event as InputEventScreenDrag).position.x)


func _pick(x: float) -> void:
	var n := clampi(int(x / (size.x / 5.0)) + 1, 1, 5)
	if is_equal_approx(n, stars): return
	stars = n
	Haptics.play("tap")
	queue_redraw()
	chosen.emit(n)


func _draw() -> void:
	var tex := UiKit.icon("star")
	var w := custom_minimum_size.x / 5.0
	var x0 := (size.x - custom_minimum_size.x) * 0.5
	if editable:
		w = size.x / 5.0
		x0 = 0.0
	for i in 5:
		var r := Rect2(x0 + w * i + (w - star) * 0.5, (size.y - star) * 0.5, star, star)
		draw_texture_rect(tex, r, false, UiKit.IVORY_LINE)
		var fill := clampf(roundf((stars - i) * 2.0) * 0.5, 0.0, 1.0)
		if fill > 0.0:
			var src := Rect2(Vector2.ZERO, Vector2(tex.get_width() * fill, tex.get_height()))
			draw_texture_rect_region(tex, Rect2(r.position, Vector2(star * fill, star)), src, UiKit.MARIGOLD_DEEP)
