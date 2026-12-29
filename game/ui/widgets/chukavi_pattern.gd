class_name ChukaviPattern
extends Control
## ChukaviQR: an invented mosaic of kites. It has no finder squares, timing lines or data, so no
## camera can read it as a payment code.

const N := 9
var pattern_seed := 1


func _init() -> void:
	custom_minimum_size = Vector2(250, 250)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_seed(s: int) -> void:
	pattern_seed = s
	queue_redraw()


func _draw() -> void:
	draw_style_box(UiKit.framed(Color.WHITE, UiKit.INDIGO, 6, 26), Rect2(Vector2.ZERO, size))
	var rng := RandomNumberGenerator.new()
	rng.seed = pattern_seed
	var step := (size.x - 36.0) / N
	var tints: Array[Color] = [UiKit.INDIGO, UiKit.INDIGO, UiKit.KITE, UiKit.MARIGOLD]
	for y in N:
		for x in (N + 1) / 2:  # mirrored left to right like rangoli
			var kind := rng.randi_range(0, 3)
			var tint := tints[rng.randi_range(0, 3)]
			for mx: int in [x, N - 1 - x]:
				if absi(mx - N / 2) <= 1 and absi(y - N / 2) <= 1: continue
				var c := Vector2(18 + (mx + 0.5) * step, 18 + (y + 0.5) * step)
				_piece(c, step * 0.5, kind, tint, mx != x)
	var mid := size * 0.5
	_piece(mid, step * 1.5, 1, UiKit.MARIGOLD, false)
	_piece(mid, step * 0.9, 1, UiKit.INDIGO, false)


func _piece(c: Vector2, h: float, kind: int, tint: Color, flip: bool) -> void:
	var f := -1.0 if flip else 1.0
	match kind:
		0: draw_colored_polygon(PackedVector2Array([c + Vector2(-h * f, -h), c + Vector2(h * f, -h), c + Vector2(-h * f, h)]), tint)
		1: draw_colored_polygon(PackedVector2Array([c + Vector2(0, -h), c + Vector2(h, 0), c + Vector2(0, h), c + Vector2(-h, 0)]), tint)
		2: draw_colored_polygon(PackedVector2Array([c + Vector2(0, -h), c + Vector2(h, 0), c + Vector2(-h, 0)]), tint)
