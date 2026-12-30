class_name LoadingScreen
extends Control
## Stands over everything while the city is built, on the same street as the home screen: logo, name of the city, the part
## being built and the chosen vehicle on a road that is as far as the work is. Building blocks the main thread, so
## step() lets the frame loop draw one picture and tick() draws one from inside the work. Nothing here waits for show.

const TIPS := 6
const AFTER: Dictionary = {"roads": [0.20, "ui_load_buildings"], "road_mesh": [0.32, "ui_load_buildings"], "buildings": [0.52, "ui_load_buildings"],
	"meshes": [0.62, "ui_load_life"], "collision": [0.70, "ui_load_life"], "life": [0.80, "ui_load_vehicle"],
	"people": [0.87, "ui_load_vehicle"], "hud": [0.93, "ui_load_vehicle"], "rules": [0.97, "ui_load_vehicle"]}   ## finished part of the city: how far, what comes next
const ROAD_AT := Rect2(62, 560, 530, 62)

var bar := 0.0
var street := HomeStreet.new()
var _city := UiKit.label("")
var _tip: Label
var _words: Array[Label] = [Label.new(), Label.new()]
var _logo := TextureRect.new()
var _road := ColorRect.new()
var _mat := ShaderMaterial.new()
var _ride := Node2D.new()
var _thanks := UiKit.label("")
var _stage := "ui_load_roads"
var _ink := RID()               ## the stage and the percentage, written without the frame loop
var _k := 1.0


func _init(city: String = "", pick: int = 0, kind: String = "auto") -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = UiKit.theme()
	add_child(street)
	_logo.texture = load(TitleScreen.LOGO)
	_logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_logo)
	for l in _words: l.add_theme_font_override("font", UiKit.slant_font())
	_words[0].text = "%s %s" % [UiText.t("ui_tagline_1"), UiText.t("ui_tagline_2")]; _words[1].text = UiText.t("ui_tagline_3")
	_city.text = city; _city.add_theme_font_override("font", UiKit.heavy_font())
	_tip = UiKit.label(["ui_tip_1", "ui_tip_2", "ui_tip_3", "ui_tip_4", "ui_tip_5", "ui_tip_6"][absi(pick) % TIPS])
	_tip.add_theme_constant_override("line_spacing", -8); _tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART; _tip.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_thanks.text = "Map data © OpenStreetMap contributors (ODbL)"
	for l: Label in [_words[0], _words[1], _city, _thanks]: l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for l: Label in [_words[0], _words[1], _city, _tip, _thanks]: l.add_theme_color_override("font_color", UiKit.CREAM if l not in [_tip, _thanks] else UiKit.MIST.lightened(0.2)); add_child(l)
	_mat.shader = load("res://ui/theme/road_strip.gdshader")
	_road.material = _mat; _road.mouse_filter = Control.MOUSE_FILTER_IGNORE; add_child(_road)
	var disc := Polygon2D.new(); var ring: PackedVector2Array = []
	for i in 48: ring.append(Vector2.from_angle(TAU * i / 48.0) * 38.0)
	disc.polygon = ring; disc.color = UiKit.GOLD; disc.antialiased = true; _ride.add_child(disc)
	var face := Sprite2D.new(); face.texture = UiKit.icon(kind); face.modulate = UiKit.NIGHT; face.scale = Vector2.ONE * 0.46; _ride.add_child(face)
	_road.add_child(_ride)
	resized.connect(_layout)


func _ready() -> void:
	street.alive(false)
	_ink = RenderingServer.canvas_item_create(); RenderingServer.canvas_item_set_parent(_ink, get_canvas_item())
	_layout()


func _exit_tree() -> void:
	if _ink.is_valid(): RenderingServer.free_rid(_ink); _ink = RID()


func _layout() -> void:
	_k = minf(size.x / 1672.0, size.y / 941.0)
	var m := UiKit.safe_margins(get_viewport()) if is_inside_tree() else Vector4.ZERO
	var o := Vector2(maxf(m.x - 24.0 * _k, 0.0), (size.y - 941.0 * _k) * 0.5)
	_logo.position = o + TitleScreen.LOGO_AT.position * _k; _logo.size = TitleScreen.LOGO_AT.size * _k      # as on the home screen, so nothing jumps
	var fs := UiKit.fit_size(UiKit.slant_font(), _words[0].text, TitleScreen.WORDS_AT.size.x * _k, 35.0 * _k)
	for i in 2:
		_words[i].add_theme_font_size_override("font_size", fs); _words[i].reset_size()
		_words[i].position = o + Vector2(62, 306.0 + 40.0 * i) * _k - Vector2(0, _words[i].size.y * 0.5)
	var wide := ROAD_AT.size.x * _k
	for e: Array in [[_city, 54.0, 470.0, UiKit.heavy_font()], [_thanks, 17.0, 905.0, UiKit.body_font()]]:
		var l := e[0] as Label
		l.add_theme_font_size_override("font_size", UiKit.fit_size(e[3], l.text, wide, float(e[1]) * _k)); l.reset_size()
		l.position = o + Vector2(ROAD_AT.position.x, float(e[2])) * _k - Vector2(0, l.size.y * 0.5)
	_road.position = o + ROAD_AT.position * _k; _road.size = ROAD_AT.size * _k; _mat.set_shader_parameter("box", ROAD_AT.size)
	_ride.scale = Vector2.ONE * _k
	_tip.add_theme_font_size_override("font_size", int(27.0 * _k)); _tip.position = o + Vector2(62, 736) * _k; _tip.size = Vector2(wide, 130.0 * _k)
	_show()


## Goes straight to the renderer: works in the middle of the building, when no frame is running.
func _show() -> void:
	_mat.set_shader_parameter("share", bar)
	var w := ROAD_AT.size * _k; _ride.position = Vector2(lerpf(46.0 * _k, w.x - 46.0 * _k, bar), w.y * 0.5)
	if not _ink.is_valid(): return
	RenderingServer.canvas_item_clear(_ink)
	var f := UiKit.menu_font(); var percent := "%d%%" % int(bar * 100.0); var fs := int(27.0 * _k); var y := _road.position.y + _road.size.y + 42.0 * _k
	var right := f.get_string_size(percent, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	f.draw_string(_ink, Vector2(_road.position.x + _road.size.x - right, y), percent, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UiKit.GOLD)
	var said := tr(_stage)
	f.draw_string(_ink, Vector2(_road.position.x, y), said, HORIZONTAL_ALIGNMENT_LEFT, -1, UiKit.fit_size(f, said, _road.size.x - right - 24.0 * _k, fs), UiKit.CREAM)


## Shows how far it is and lets the frame loop draw one picture.
func step(share: float, stage: String = "") -> void:
	bar = clampf(share, bar, 1.0)
	if stage != "": _stage = stage
	_show()
	await get_tree().process_frame
	await get_tree().process_frame


## A part of the city is ready, see CityWorld.progress.
func tick(part: String) -> void:
	if not AFTER.has(part): return
	bar = maxf(bar, float(AFTER[part][0])); _stage = AFTER[part][1]
	_show()
	if DisplayServer.get_name() != "headless": RenderingServer.force_draw(true)


## Full road, then the street of the game comes through. Takes no touch while it fades.
func leave() -> void:
	bar = 1.0; _show(); mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween(); tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	tw.tween_property(self, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_QUAD)
	await tw.finished
