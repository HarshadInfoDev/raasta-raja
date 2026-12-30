class_name UiKit
extends RefCounted
## Colours, fonts, plates and the shared Theme.
## The look: painted rickshaw panels. Corners are cut like kite paper, buttons sit on a darker
## lower lip like a raised enamel plate, headings use sign-painter lettering.
## Sizes are in design units: the 720 high canvas on a 360 dp high phone makes 2 units = 1 dp.

const INDIGO := Color("2B2F77")
const INDIGO_DEEP := Color("1A1D50")
const INDIGO_LIFT := Color("4A4FA3")
const MARIGOLD := Color("F2A71B")
const MARIGOLD_DEEP := Color("B06F06")
const IVORY := Color("F6F0E4")
const IVORY_SHADE := Color("E3D9C3")
const IVORY_LINE := Color("C9BC9F")
const INK := Color("1C1D2B")
const INK_SOFT := Color("55546A")
const LEAF := Color("0B6B4B")
const LEAF_DEEP := Color("064530")
const KITE := Color("C1244A")
const KITE_DEEP := Color("7E1230")

const TOUCH_MIN := 96.0  ## 48 dp
const GAP := 16.0
const MOTION := 0.18     ## seconds, every transition stays under 0.25

const SIZE_CAPTION := 25
const SIZE_BODY := 29
const SIZE_STRONG := 32
const SIZE_TITLE := 44
const SIZE_BIG := 64

const FONT_DIR := "res://assets/fonts/"
## All icons live in one picture, so any number of them in a row is one draw call.
const ICON_SHEET := "res://assets/icons/ui_icons.svg"
const ICON_CELLS: Dictionary = {
	"auto": Rect2(4,4,144,96), "back": Rect2(156,4,96,96), "bike": Rect2(308,4,144,96), "camera": Rect2(460,4,96,96),
	"cash": Rect2(612,4,96,96), "chat": Rect2(764,4,96,96), "check": Rect2(4,108,96,96), "close": Rect2(156,108,96,96),
	"earnings": Rect2(308,108,96,96), "erase": Rect2(460,108,96,96), "globe": Rect2(612,108,96,96), "grabber": Rect2(764,108,60,72),
	"home": Rect2(4,212,96,96), "horn": Rect2(156,212,96,96), "leave": Rect2(308,212,96,96), "left": Rect2(460,212,96,96),
	"car": Rect2(4,420,144,96), "garage": Rect2(156,420,96,96), "erick": Rect2(308,420,144,96),
	"pause": Rect2(612,212,96,96), "person": Rect2(764,212,96,96), "phone": Rect2(4,316,96,96), "play": Rect2(156,316,96,96),
	"right": Rect2(308,316,96,96), "settings": Rect2(460,316,96,96), "star": Rect2(612,316,96,96), "trip": Rect2(764,316,96,96),
}

static var _theme: Theme
static var _fonts: Dictionary = {}
static var _icons: Dictionary = {}
static var safe_override: Variant = null  ## Vector4(left, top, right, bottom) for tests and previews


static func display_font() -> Font:
	return _font("display", ["mogra-latin-400", "mogra-gujarati-400", "yatra-one-devanagari-400"])


static func body_font() -> Font:
	return _font("body", ["mukta-vaani-latin-500", "mukta-vaani-gujarati-500", "mukta-devanagari-500"])


static func bold_font() -> Font:
	return _font("bold", ["mukta-vaani-latin-700", "mukta-vaani-gujarati-700", "mukta-devanagari-700"])


static func _font(id: String, files: Array[String]) -> Font:
	if _fonts.has(id): return _fonts[id]
	var chain: Array[Font] = []
	for f: String in files + ["noto-sans-gujarati-gujarati-500", "noto-sans-devanagari-devanagari-500"]:
		var path := FONT_DIR + f + ".ttf"
		var font := load(path) as Font
		if font == null:
			push_error("UiKit: font missing " + path)
			continue
		chain.append(font)
	var v := FontVariation.new()
	if not chain.is_empty():
		v.base_font = chain[0]
		v.fallbacks = chain.slice(1)
	_fonts[id] = v
	return v


static func icon(icon_name: String) -> Texture2D:
	if _icons.has(icon_name): return _icons[icon_name]
	var sheet := load(ICON_SHEET) as Texture2D
	if sheet == null or not ICON_CELLS.has(icon_name):
		push_error("UiKit: icon missing " + icon_name)
		return null
	var t := AtlasTexture.new()
	t.atlas = sheet
	t.region = ICON_CELLS[icon_name]
	_icons[icon_name] = t
	return t


## A flat plate with cut corners. `lip` is the darker lower edge.
static func plate(fill: Color, cut: float = 14.0, lip: float = 0.0, lip_color: Color = Color.BLACK,
		pad: Vector2 = Vector2(20, 10)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.set_corner_radius_all(int(cut))
	s.corner_detail = 1
	s.anti_aliasing = true
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y + lip
	if lip > 0.0:
		s.border_width_bottom = int(lip)
		s.border_color = lip_color
	return s


static func framed(fill: Color, line: Color, width: int = 3, cut: float = 14.0, pad: Vector2 = Vector2(20, 10)) -> StyleBoxFlat:
	var s := plate(fill, cut, 0.0, Color.BLACK, pad)
	s.set_border_width_all(width)
	s.border_color = line
	return s


static func theme() -> Theme:
	if _theme != null: return _theme
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = SIZE_BODY
	t.set_color("font_color", "Label", INK)
	_label(t, "TitleLabel", display_font(), SIZE_TITLE, INDIGO)
	_label(t, "BigLabel", display_font(), SIZE_BIG, INDIGO)
	_label(t, "StrongLabel", bold_font(), SIZE_STRONG, INK)
	_label(t, "CaptionLabel", body_font(), SIZE_CAPTION, INK_SOFT)
	_label(t, "LightLabel", body_font(), SIZE_BODY, IVORY)
	_label(t, "LightStrongLabel", bold_font(), SIZE_STRONG, IVORY)
	_label(t, "LightTitleLabel", display_font(), SIZE_TITLE, IVORY)
	_label(t, "GoldTitleLabel", display_font(), SIZE_TITLE, MARIGOLD)
	_button(t, "Button", MARIGOLD, MARIGOLD_DEEP, INDIGO_DEEP)
	_button(t, "GoButton", LEAF, LEAF_DEEP, IVORY)
	_button(t, "StopButton", KITE, KITE_DEEP, IVORY)
	_button(t, "QuietButton", IVORY_SHADE, IVORY_LINE, INDIGO)
	_button(t, "HudButton", INDIGO_LIFT.darkened(0.12), INDIGO_DEEP, IVORY)
	_button(t, "PickedButton", INDIGO, INDIGO_DEEP, IVORY)
	var empty := StyleBoxEmpty.new()
	t.set_stylebox("panel", "ScrollContainer", empty)
	var groove := plate(IVORY_LINE, 6, 0, Color.BLACK, Vector2(0, 7))
	var filled := plate(INDIGO, 6, 0, Color.BLACK, Vector2(0, 7))
	t.set_stylebox("slider", "HSlider", groove)
	t.set_stylebox("grabber_area", "HSlider", filled)
	t.set_stylebox("grabber_area_highlight", "HSlider", filled)
	for n in ["grabber", "grabber_highlight", "grabber_disabled"]:
		t.set_icon(n, "HSlider", icon("grabber"))
	var bar := plate(IVORY_SHADE, 4, 0, Color.BLACK, Vector2(5, 5))
	var grab := plate(INDIGO_LIFT, 4, 0, Color.BLACK, Vector2(5, 5))
	t.set_stylebox("scroll", "VScrollBar", bar)
	for n in ["grabber", "grabber_highlight", "grabber_pressed"]:
		t.set_stylebox(n, "VScrollBar", grab)
	_theme = t
	return t


static func _label(t: Theme, type: String, font: Font, size: int, color: Color) -> void:
	t.set_type_variation(type, "Label")
	t.set_font("font", type, font)
	t.set_font_size("font_size", type, size)
	t.set_color("font_color", type, color)


static func _button(t: Theme, type: String, fill: Color, lip: Color, text: Color) -> void:
	if type != "Button": t.set_type_variation(type, "Button")
	var up := plate(fill, 14, 7, lip)
	var down := plate(fill.darkened(0.12), 14, 2, lip)
	down.content_margin_top += 5.0
	down.expand_margin_top = -5.0
	var off := plate(IVORY_SHADE, 14, 0)
	off.content_margin_bottom += 7.0
	for n in ["normal", "hover", "hover_pressed"]: t.set_stylebox(n, type, up)
	t.set_stylebox("pressed", type, down)
	t.set_stylebox("disabled", type, off)
	var ring := framed(Color.TRANSPARENT, IVORY if type != "QuietButton" else INDIGO, 4, 16)
	ring.draw_center = false
	ring.set_expand_margin_all(5)
	t.set_stylebox("focus", type, ring)
	t.set_font("font", type, bold_font())
	t.set_font_size("font_size", type, SIZE_STRONG)
	t.set_constant("h_separation", type, 12)
	t.set_constant("icon_max_width", type, 44)
	for n in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color",
			"icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color", "icon_hover_pressed_color"]:
		t.set_color(n, type, text)
	t.set_color("font_disabled_color", type, INK_SOFT)
	t.set_color("icon_disabled_color", type, INK_SOFT)


## Space to keep free on each side, in canvas units: (left, top, right, bottom).
static func safe_margins(vp: Viewport) -> Vector4:
	const EDGE := 24.0
	if safe_override != null:
		var o: Vector4 = safe_override
		return Vector4(maxf(o.x, EDGE), maxf(o.y, EDGE), maxf(o.z, EDGE), maxf(o.w, EDGE))
	if not (OS.has_feature("mobile") and vp is Window): return Vector4(EDGE, EDGE, EDGE, EDGE)
	var win := Vector2((vp as Window).size)
	if win.x < 1.0 or win.y < 1.0: return Vector4(EDGE, EDGE, EDGE, EDGE)
	var safe := DisplayServer.get_display_safe_area()
	var origin := Vector2(DisplayServer.window_get_position())
	var k := vp.get_visible_rect().size.x / win.x
	var a := (Vector2(safe.position) - origin) * k
	var b := (win - (Vector2(safe.end) - origin)) * k
	return Vector4(maxf(a.x, EDGE), maxf(a.y, EDGE), maxf(b.x, EDGE), maxf(b.y, EDGE))


static func luminance(c: Color) -> float:
	var l := c.srgb_to_linear()
	return 0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b


static func contrast(a: Color, b: Color) -> float:
	var x := luminance(a)
	var y := luminance(b)
	return (maxf(x, y) + 0.05) / (minf(x, y) + 0.05)


static func label(text: String, variation: String = "", align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.theme_type_variation = variation
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


static func icon_rect(icon_name: String, size: float, tint: Color) -> TextureRect:
	var r := TextureRect.new()
	r.texture = icon(icon_name)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = Vector2(size, size)
	r.modulate = tint
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


## An icon that sits on a painted band, with no plate of its own.
static func bare(b: Button) -> void:
	for n in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(n, StyleBoxEmpty.new())


## Narrow sides, for several buttons in one row.
static func tight(b: Button, side: float = 6.0) -> void:
	for n in ["normal", "hover", "pressed"]:
		var s := theme().get_stylebox(n, b.theme_type_variation)
		if not s is StyleBoxFlat: continue
		var own := s.duplicate() as StyleBoxFlat
		own.content_margin_left = side
		own.content_margin_right = side
		b.add_theme_stylebox_override(n, own)


static func spacer(size: float = 0.0) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if size > 0.0: c.custom_minimum_size = Vector2(size, size)
	else:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c
