class_name MemoSlip
extends Control
## The funny traffic memo: a camera flash, a paper slip that slides in from the edge, and off it goes
## again by itself. It never takes a touch. The HUD decides where it stands.

const WIDTH := 330.0       ## just fits beside the passenger's messages, also with a notch
const STAY := 4.0          ## seconds on the screen, slides included
const SLIDE := UiKit.MOTION
const FLASH := 0.3
const GLOW := 420.0

var card := PanelContainer.new()
var from_left := false     ## which screen edge it comes from
var _number: Label
var _title: Label
var _joke: Label
var _fine: Label
var _note: Label
var _white := ColorRect.new()
var _glow := TextureRect.new()
var _memo: Memo
var _age := STAY


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE  # waits with the game behind the pause menu
	visible = false
	size = Vector2(WIDTH, 0)
	_glow.texture = _glow_texture()
	_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glow)
	card.add_theme_stylebox_override("panel", UiKit.framed(UiKit.IVORY, UiKit.KITE_DEEP, 4, 14, Vector2(4, 4)))
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.custom_minimum_size.x = WIDTH
	add_child(card)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(col)
	var head := PhoneScreen.row(8)
	head.add_child(UiKit.icon_rect("camera", 32, UiKit.IVORY))
	var name_label := PhoneScreen.one_line(UiKit.label("ui_memo_head", "LightStrongLabel"))
	name_label.add_theme_font_size_override("font_size", 27)
	head.add_child(name_label)
	_number = _text("LightLabel", 25)
	head.add_child(_number)
	col.add_child(PhoneScreen.tile(UiKit.KITE, head, Vector2(12, 0)))
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", -4)
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title = _text("StrongLabel", 28)
	_joke = _text("CaptionLabel", 25)
	_joke.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_joke.add_theme_constant_override("line_spacing", -8)
	_joke.custom_minimum_size.x = WIDTH - 36.0
	body.add_child(_title)
	body.add_child(_joke)
	var foot := PhoneScreen.row(10)
	_fine = _text("StrongLabel", 30)
	_fine.add_theme_color_override("font_color", UiKit.KITE)
	_note = _text("CaptionLabel", 25)
	foot.add_child(_fine)
	foot.add_child(_note)
	body.add_child(foot)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 14)
	pad.add_theme_constant_override("margin_right", 14)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_child(body)
	col.add_child(pad)
	_white.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_white)


static func _text(variation: String, font_size: int) -> Label:
	var l := UiKit.label("", variation)
	l.add_theme_font_size_override("font_size", font_size)
	l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	return l


static func _glow_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.colors = [Color.WHITE, Color(1, 1, 1, 0)]
	g.offsets = [0.0, 1.0]
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t


func show_memo(memo: Memo) -> void:
	_memo = memo
	_age = 0.0
	_write()
	visible = true
	_pose()


func _write() -> void:
	_number.text = UiText.t("ui_memo_no", {"n": _memo.number})
	_title.text = RideDialogue.text(_memo.title_key, _memo.args)
	_joke.text = RideDialogue.text(_memo.joke_key)
	_fine.text = UiText.money(_memo.fine_paise, _memo.fine_paise % 100 != 0)
	var due := _memo.unpaid_paise
	_note.text = UiText.t("ui_memo_due", {"sum": UiText.money(due, due % 100 != 0)}) if due > 0 else UiText.t("ui_memo_paid")
	card.reset_size()
	size = card.get_combined_minimum_size()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _memo != null and visible: _write()


func _process(delta: float) -> void:
	if not visible: return
	_age += delta
	if _age >= STAY:
		visible = false
		return
	_pose()


func _pose() -> void:
	var out := 1.0 - minf(minf(_age, STAY - _age) / SLIDE, 1.0)
	card.position.x = (WIDTH + 80.0) * out * out * (-1.0 if from_left else 1.0)
	card.size = size
	var flash := maxf(1.0 - _age / FLASH, 0.0)
	_glow.visible = flash > 0.0
	_white.visible = flash > 0.0
	_glow.size = Vector2(GLOW, GLOW)
	_glow.position = (size - _glow.size) * 0.5
	_glow.modulate.a = flash * 0.9
	_white.position = card.position
	_white.size = size
	_white.color = Color(1, 1, 1, flash * 0.85)
