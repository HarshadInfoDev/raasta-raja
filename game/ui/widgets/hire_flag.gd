class_name HireFlag
extends Control
## The metal flag of an old fare meter. Up and red means free for hire, folded down means closed.

var up := 0.0
var words := "":
	set(v):
		words = v
		queue_redraw()
var _tw: Tween


func _init() -> void:
	custom_minimum_size = Vector2(0, 104)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func show_state(online: bool, text_key: String, animate: bool = true) -> void:
	words = text_key
	var to := 1.0 if online else 0.0
	if _tw != null: _tw.kill()
	if animate and is_visible_in_tree():
		_tw = create_tween()
		_tw.tween_method(_set_up, up, to, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else: _set_up(to)


func _set_up(v: float) -> void:
	up = v
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED: queue_redraw()


func _draw() -> void:
	var on := up > 0.5
	var hinge := Vector2(50, 50)
	var length := size.x - 62.0
	# the slot the flag lies in, so the folded shape reads as "down"
	draw_style_box(UiKit.plate(UiKit.IVORY_SHADE, 14), Rect2(Vector2.ZERO, size))
	draw_set_transform(hinge, deg_to_rad(lerpf(3.2, 0.0, up)))
	var h := 36.0
	var tint := UiKit.KITE_DEEP.lerp(UiKit.KITE, up) if on else UiKit.INK_SOFT
	draw_colored_polygon(PackedVector2Array([Vector2(0, -h), Vector2(length - 12, -h), Vector2(length - 44, 0), Vector2(length - 12, h), Vector2(0, h)]), tint)
	draw_colored_polygon(PackedVector2Array([Vector2(0, -h), Vector2(length - 12, -h), Vector2(length - 21, -h + 11), Vector2(0, -h + 11)]), tint.lightened(0.18))
	var text := tr(words)
	KiteBand.paint(self, Vector2(38, 2), text, 46, UiKit.IVORY, UiKit.INK, length - 110)
	draw_circle(Vector2.ZERO, 27, UiKit.INDIGO_DEEP, true, -1.0, true)
	draw_circle(Vector2.ZERO, 13, UiKit.MARIGOLD, true, -1.0, true)
	draw_set_transform(Vector2.ZERO)
