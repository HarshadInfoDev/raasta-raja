class_name HireFlag
extends Control
## On duty or not: a wide switch that says so in words.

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
	var m := UiMesh.new()
	var on := UiKit.LEAF
	var tint := UiKit.INK_SOFT.lerp(on, up)
	m.plate(Rect2(Vector2.ZERO, size), tint, 28)
	m.plate(Rect2(Vector2(6, 6), Vector2(size.x - 12, size.y * 0.42)), Color(1, 1, 1, 0.07), 22)
	var track := Rect2(size.x - 128, size.y * 0.5 - 28, 104, 56)
	m.plate(track, Color(0, 0, 0, 0.28), 28)
	m.disc(Vector2(lerpf(track.position.x + 28, track.end.x - 28, up), size.y * 0.5), 22, UiKit.IVORY)
	m.disc(Vector2(lerpf(track.position.x + 28, track.end.x - 28, up), size.y * 0.5), 8, UiKit.MARIGOLD if up > 0.5 else UiKit.IVORY_LINE)
	m.draw(self)
	var font := UiKit.bold_font()
	var fs := 40
	while fs > 22 and font.get_string_size(tr(words), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 170.0: fs -= 2
	KiteBand.draw_text(self, font, Vector2(28, size.y * 0.5 + fs * 0.34), tr(words), fs, UiKit.IVORY)
