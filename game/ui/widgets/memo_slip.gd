class_name MemoSlip
extends Control
## The traffic camera's little gift: a paper slip that drops in with one soft flash and leaves by itself.

const STAY := 4.0
const FLASH := 0.3  ## strongest whiteness of the single flash, kept low for sensitive eyes
var from_left := false
var waiting: Array[RefCounted] = []
var _left := 0.0
var _memo: RefCounted
var _paper := Control.new()
var _flash := ColorRect.new()
var _number: Label
var _title: Label
var _joke: Label
var _fine: Label
var _tw: Tween


func _init() -> void:
	size = Vector2(344, 246)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	_flash.top_level = true
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flash.color = Color(1, 1, 1, 0)
	add_child(_flash)
	_paper.size = size
	_paper.pivot_offset = size * 0.5
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.draw.connect(_draw_paper)
	add_child(_paper)
	var head := _add(UiKit.label("ui_memo", "LightTitleLabel"), Rect2(16, 0, 200, 44))
	head.add_theme_font_size_override("font_size", 32)
	_number = _add(UiKit.label("", "LightLabel", HORIZONTAL_ALIGNMENT_RIGHT), Rect2(196, 0, 132, 44))
	_number.add_theme_font_size_override("font_size", 25)
	_title = _add(UiKit.label("", "StrongLabel"), Rect2(16, 45, 312, 40))
	_title.add_theme_font_size_override("font_size", 28)
	_joke = _add(UiKit.label(""), Rect2(16, 84, 312, 102))
	_joke.add_theme_constant_override("line_spacing", -12)
	_joke.custom_minimum_size.x = 312
	_joke.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_joke.max_lines_visible = 3
	_joke.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_fine = _add(UiKit.label("", "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER), Rect2(16, 187, 312, 44))
	_fine.add_theme_font_size_override("font_size", 31)
	_fine.add_theme_color_override("font_color", UiKit.KITE)


func _add(l: Label, r: Rect2) -> Label:
	l.position = r.position
	l.size = r.size
	l.clip_text = true
	l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_paper.add_child(l)
	return l


## A Memo has kind, fine_paise, number, title_key and joke_key.
func add(memo: RefCounted) -> void:
	for key in ["fine_paise", "number", "title_key", "joke_key"]:
		if not key in memo:
			push_error("MemoSlip: the memo has no '%s'" % key)
			return
	if visible: waiting.append(memo)
	else: _show(memo)


func _show(memo: RefCounted) -> void:
	_memo = memo
	_left = STAY
	visible = true
	_write()
	Haptics.play("memo")
	if _tw != null: _tw.kill()
	_paper.position.x = -420.0 if from_left else 420.0
	_paper.rotation = 0.0
	_flash.size = get_viewport_rect().size
	_flash.color.a = FLASH
	_tw = create_tween().set_parallel()
	_tw.tween_property(_flash, "color:a", 0.0, 0.22)
	_tw.tween_property(_paper, "position:x", 0.0, UiKit.MOTION).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.tween_property(_paper, "rotation", deg_to_rad(-1.5), UiKit.MOTION)


func _write() -> void:
	_number.text = UiText.t("ui_memo_number", {"n": _memo.get("number")})
	_title.text = UiText.look_up(_memo.get("title_key"))
	_joke.text = UiText.look_up(_memo.get("joke_key"))
	for fs in [25, 23, 21]:  # a long joke gets smaller letters before it gets cut
		_joke.add_theme_font_size_override("font_size", fs)
		if _joke.get_visible_line_count() >= _joke.get_line_count(): break
	_fine.text = UiText.t("ui_memo_fine", {"sum": UiText.money(_memo.get("fine_paise"), false)})


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and visible and _memo != null: _write()


func _process(delta: float) -> void:
	if not visible or get_tree().paused: return
	_left -= delta
	if _left > 0.0: return
	visible = false
	if not waiting.is_empty(): _show(waiting.pop_front())


func _draw_paper() -> void:
	var m := UiMesh.new()
	var w := size.x
	var h := size.y - 5.0
	var teeth := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h)])  # torn off the pad
	for i in range(1, 16): teeth.append(Vector2(w - w * i / 16.0, h - (9.0 if i % 2 == 1 else 0.0)))
	teeth.append(Vector2(0, h))
	var shade := PackedVector2Array()
	for p in teeth: shade.append(p + Vector2(5, 6))
	m.poly(shade, Color(UiKit.INDIGO_DEEP, 0.55))
	m.poly(teeth, UiKit.IVORY)
	m.rect(Rect2(0, 0, w, 44), UiKit.KITE)
	m.plate(Rect2(14, 188, w - 28, 42), UiKit.IVORY, 10, UiKit.KITE, 4)  # the rubber stamp
	m.draw(_paper)
