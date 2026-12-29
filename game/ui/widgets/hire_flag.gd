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
	var m := UiMesh.new()
	# the slot the flag lies in, so the folded shape reads as "down"
	m.plate(Rect2(Vector2.ZERO, size), UiKit.IVORY_SHADE, 14)
	var swing := Transform2D(deg_to_rad(lerpf(3.2, 0.0, up)), hinge)
	var h := 36.0
	var tint := UiKit.KITE_DEEP.lerp(UiKit.KITE, up) if on else UiKit.INK_SOFT
	m.poly(swing * PackedVector2Array([Vector2(0, -h), Vector2(length - 12, -h), Vector2(length - 44, 0), Vector2(length - 12, h), Vector2(0, h)]), tint)
	m.poly(swing * PackedVector2Array([Vector2(0, -h), Vector2(length - 12, -h), Vector2(length - 21, -h + 11), Vector2(0, -h + 11)]), tint.lightened(0.18))
	m.disc(hinge, 27, UiKit.INDIGO_DEEP)
	m.disc(hinge, 13, UiKit.MARIGOLD)
	m.draw(self)
	draw_set_transform_matrix(swing)
	KiteBand.paint(self, Vector2(38, 2), tr(words), 46, UiKit.IVORY, UiKit.INK, length - 110)
	draw_set_transform(Vector2.ZERO)
