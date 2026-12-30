class_name UiKit
extends RefCounted
## Colours, fonts, plates and the shared Theme.
## The look: smoked glass over the road and clean light pages on the phone, with the marigold and the kite of the
## painted rickshaw as the only loud things. Everything on the glass stays out of the driver's view, see Hud.layout().
## Sizes are in design units: the 720 high canvas on a 360 dp high phone makes 2 units = 1 dp.

const INDIGO := Color("2C358F")
const INDIGO_DEEP := Color("11152E")
const INDIGO_LIFT := Color("4856C4")
const MARIGOLD := Color("FFB01F")
const MARIGOLD_DEEP := Color("B06F06")
const IVORY := Color("F7F8FC")
const IVORY_SHADE := Color("E7EAF3")
const IVORY_LINE := Color("C5CBDD")
const INK := Color("141828")
const INK_SOFT := Color("525A72")
const LEAF := Color("0A7350")
const LEAF_DEEP := Color("064530")
const KITE := Color("D3204A")
const KITE_DEEP := Color("7E1230")

const GLASS := Color(0.045, 0.058, 0.125, 0.66)      ## panels over the road
const GLASS_LINE := Color(1, 1, 1, 0.16)

## Menu and loading page: the colours of the owner's home screen
const NIGHT := Color("080D23")
const SLATE := Color("162137")
const GOLD := Color("FFB021")
const RIDE_GREEN := Color("22C55E")
const CREAM := Color("FFF3DC")
const MIST := Color("94A3B8")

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
	"auto": Rect2(4,4,144,96), "bike": Rect2(156,4,144,96), "car": Rect2(308,4,144,96), "erick": Rect2(460,4,144,96),
	"back": Rect2(612,4,96,96), "camera": Rect2(716,4,96,96), "cash": Rect2(820,4,96,96), "chat": Rect2(924,4,96,96),
	"check": Rect2(4,108,96,96), "close": Rect2(108,108,96,96), "earnings": Rect2(212,108,96,96), "erase": Rect2(316,108,96,96),
	"globe": Rect2(420,108,96,96), "home": Rect2(524,108,96,96), "horn": Rect2(628,108,96,96), "leave": Rect2(732,108,96,96),
	"left": Rect2(836,108,96,96), "right": Rect2(4,212,96,96), "garage": Rect2(108,212,96,96), "pause": Rect2(212,212,96,96),
	"person": Rect2(316,212,96,96), "phone": Rect2(420,212,96,96), "play": Rect2(524,212,96,96), "settings": Rect2(628,212,96,96),
	"star": Rect2(732,212,96,96), "trip": Rect2(836,212,96,96), "lights": Rect2(4,316,96,96), "fuel": Rect2(108,316,96,96),
	"battery": Rect2(212,316,96,96), "signal": Rect2(316,316,96,96), "speaker": Rect2(420,316,96,96), "cam_chase": Rect2(524,316,96,96),
	"cam_driver": Rect2(628,316,96,96), "cam_cockpit": Rect2(732,316,96,96), "cam_bonnet": Rect2(836,316,96,96), "cam_wide": Rect2(4,420,96,96),
	"cam_cinematic": Rect2(108,420,96,96), "cam_free": Rect2(212,420,96,96), "grabber": Rect2(316,420,60,72),
}
## Steering wheel, handlebars and pedals (tools/ui/make_hud_art.py), also one picture.
const HUD_SHEET := "res://assets/ui/hud_sheet.png"
const HUD_CELLS: Dictionary = {"wheel_car": Rect2(0, 0, 480, 480), "bar_auto": Rect2(480, 0, 480, 480), "bar_bike": Rect2(0, 480, 480, 480),
	"pedal_go": Rect2(480, 480, 216, 336), "pedal_stop": Rect2(704, 480, 256, 256)}

static var _theme: Theme
static var _night: Theme
static var _fonts: Dictionary = {}
static var _icons: Dictionary = {}
static var zoom_override := 0.0          ## for tests and previews
static var zoom := 1.0                   ## of the canvas the HUD draws on, set by the HUD
static var safe_override: Variant = null  ## Vector4(left, top, right, bottom) for tests and previews


static func display_font() -> Font:
	return _font("display", ["mogra-latin-400", "mogra-gujarati-400", "yatra-one-devanagari-400"])


static func body_font() -> Font:
	return _font("body", ["mukta-vaani-latin-500", "mukta-vaani-gujarati-500", "mukta-devanagari-500"])


static func bold_font() -> Font:
	return _font("bold", ["mukta-vaani-latin-700", "mukta-vaani-gujarati-700", "mukta-devanagari-700"])


## Speed, distances and money on the glass: narrow, square figures that can be read in a blink.
static func number_font() -> Font:
	return _font("number", ["rajdhani-700", "mukta-vaani-gujarati-700", "mukta-devanagari-700"])


static func menu_font() -> Font:
	return _font("menu", ["montserrat-latin-700", "mukta-vaani-gujarati-700", "mukta-devanagari-700"])


static func heavy_font() -> Font:
	return _font("heavy", ["montserrat-latin-800", "mukta-vaani-gujarati-700", "mukta-devanagari-700"])


## The slanted line under the logo. Gujarati and Hindi have no italic and stand upright: leaned over, their signs come apart.
static func slant_font() -> Font:
	return _font("slant", ["montserrat-latin-800-italic", "mukta-vaani-gujarati-700", "mukta-devanagari-700"])


## The largest size up to `size` at which the words stay inside `width`.
static func fit_size(font: Font, text: String, width: float, size: float) -> int:
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 100).x / 100.0
	return maxi(int(minf(size, width / maxf(w, 0.01))), 10)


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


static func hud_art(id: String) -> Texture2D:
	if _icons.has(id): return _icons[id]
	var t := AtlasTexture.new()
	t.atlas = load(HUD_SHEET) as Texture2D
	t.region = HUD_CELLS[id]
	_icons[id] = t
	return t


## How large the glass is drawn: a tablet has the same canvas on twice the paper, so everything can be smaller there
## and a thumb still finds it. 2 canvas units are 1 dp on a phone.
static func hud_zoom(vp: Viewport, wish: float = 1.0) -> float:
	var k := 1.0
	if OS.has_feature("mobile") and vp is Window:
		var dp := (vp as Window).size.x * 160.0 / maxf(DisplayServer.screen_get_dpi(), 80.0)
		k = clampf(vp.get_visible_rect().size.x / maxf(dp, 1.0) / 2.0, 0.78, 1.0)
	return zoom_override if zoom_override > 0.0 else clampf(k * wish, 0.7, 1.2)


## A flat plate with round corners. `lip` only leaves room below; buttons no longer have a painted lower edge.
static func plate(fill: Color, cut: float = 14.0, lip: float = 0.0, lip_color: Color = Color.BLACK,
		pad: Vector2 = Vector2(20, 10)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.set_corner_radius_all(int(cut))
	s.corner_detail = 8
	s.anti_aliasing = true
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	if lip > 0.0:                    # raised: a soft shadow and a thin darker line below
		s.border_width_bottom = 2
		s.border_color = Color(lip_color, 0.55)
		s.shadow_color = Color(0.03, 0.04, 0.10, 0.22)
		s.shadow_size = int(lip)
		s.shadow_offset = Vector2(0, lip * 0.5)
	return s


static func framed(fill: Color, line: Color, width: int = 3, cut: float = 14.0, pad: Vector2 = Vector2(20, 10)) -> StyleBoxFlat:
	var s := plate(fill, cut, 0.0, Color.BLACK, pad)
	s.set_border_width_all(width)
	s.border_color = line
	return s


## A light page over the game: phone, offer, pause.
static func sheet() -> StyleBoxFlat:
	var s := framed(IVORY, Color(1, 1, 1, 0.9), 2, 30)
	s.shadow_color = Color(0, 0, 0, 0.34)
	s.shadow_size = 22
	s.shadow_offset = Vector2(0, 8)
	return s


static func theme() -> Theme:
	if _theme != null: return _theme
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = SIZE_BODY
	t.set_color("font_color", "Label", INK)
	_label(t, "TitleLabel", bold_font(), SIZE_TITLE, INDIGO)
	_label(t, "BigLabel", number_font(), SIZE_BIG, INDIGO)
	_label(t, "StrongLabel", bold_font(), SIZE_STRONG, INK)
	_label(t, "CaptionLabel", body_font(), SIZE_CAPTION, INK_SOFT)
	_label(t, "LightLabel", body_font(), SIZE_BODY, IVORY)
	_label(t, "LightStrongLabel", bold_font(), SIZE_STRONG, IVORY)
	_label(t, "LightTitleLabel", bold_font(), SIZE_TITLE, IVORY)
	_label(t, "GoldTitleLabel", bold_font(), SIZE_TITLE, MARIGOLD)
	_button(t, "Button", MARIGOLD, MARIGOLD_DEEP, INDIGO_DEEP)
	_button(t, "GoButton", LEAF, LEAF_DEEP, IVORY)
	_button(t, "StopButton", KITE, KITE_DEEP, IVORY)
	_button(t, "QuietButton", IVORY_SHADE, IVORY_LINE, INDIGO)
	_button(t, "HudButton", GLASS, INDIGO_DEEP, IVORY)
	for n in ["normal", "hover", "pressed", "hover_pressed"]:   # a round glass key, drawn smaller than the place that feels the thumb
		var g := plate(MARIGOLD if "pressed" in n else GLASS, 40)
		g.set_expand_margin_all(-10.0)
		g.set_border_width_all(2)
		g.border_color = GLASS_LINE
		t.set_stylebox(n, "HudButton", g)
	for n in ["icon_pressed_color", "icon_hover_pressed_color"]: t.set_color(n, "HudButton", INDIGO_DEEP)
	_button(t, "DarkButton", Color("1B2663"), Color("060A24"), IVORY)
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


## The same parts on the dark pages before the game: settings of the home screen.
static func night_theme() -> Theme:
	if _night != null: return _night
	var t := theme().duplicate(true) as Theme
	for n: String in ["StrongLabel", "TitleLabel"]: t.set_color("font_color", n, CREAM)
	t.set_color("font_color", "CaptionLabel", MIST); t.set_color("font_color", "Label", CREAM)
	_button(t, "QuietButton", Color("23314E"), NIGHT, CREAM)
	_button(t, "PickedButton", Color("12813F"), NIGHT, Color.WHITE)
	_button(t, "Button", GOLD, MARIGOLD_DEEP, NIGHT)
	for n: String in ["QuietButton", "PickedButton"]:
		for look: String in ["normal", "hover", "hover_pressed", "pressed"]:
			var s := t.get_stylebox(look, n).duplicate() as StyleBoxFlat
			s.set_border_width_all(2); s.border_color = RIDE_GREEN if n == "PickedButton" else Color("3A4A6B")
			t.set_stylebox(look, n, s)
	t.set_stylebox("slider", "HSlider", plate(Color("33415F"), 6, 0, Color.BLACK, Vector2(0, 7)))
	for n: String in ["grabber_area", "grabber_area_highlight"]: t.set_stylebox(n, "HSlider", plate(RIDE_GREEN, 6, 0, Color.BLACK, Vector2(0, 7)))
	_night = t
	return t


static func night_sheet() -> StyleBoxFlat:
	var s := framed(SLATE, Color(1, 1, 1, 0.22), 2, 26)
	s.shadow_color = Color(0, 0, 0, 0.5); s.shadow_size = 26; s.shadow_offset = Vector2(0, 8)
	return s


static func _label(t: Theme, type: String, font: Font, size: int, color: Color) -> void:
	t.set_type_variation(type, "Label")
	t.set_font("font", type, font)
	t.set_font_size("font_size", type, size)
	t.set_color("font_color", type, color)


static func _button(t: Theme, type: String, fill: Color, lip: Color, text: Color) -> void:
	if type != "Button": t.set_type_variation(type, "Button")
	var up := plate(fill, 20, 6, lip)
	var down := plate(fill.darkened(0.14), 20, 2, lip)
	var off := plate(IVORY_SHADE, 20, 0)
	for n in ["normal", "hover", "hover_pressed"]: t.set_stylebox(n, type, up)
	t.set_stylebox("pressed", type, down)
	t.set_stylebox("disabled", type, off)
	var ring := framed(Color.TRANSPARENT, IVORY if type != "QuietButton" else INDIGO, 4, 22)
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
	const EDGE := 20.0
	if zoom != 1.0:
		var z := zoom
		zoom = 1.0
		var o := safe_margins(vp) / z
		zoom = z
		return Vector4(maxf(o.x, EDGE), maxf(o.y, EDGE), maxf(o.z, EDGE), maxf(o.w, EDGE))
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
static func tight(b: Button, side: float = 6.0, from: Theme = null) -> void:
	for n in ["normal", "hover", "pressed"]:
		var s := (from if from != null else theme()).get_stylebox(n, b.theme_type_variation)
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
