class_name MenuPlate
extends Control
## The look of one plate of the menu, see menu_plate.gdshader. Lies behind the words of a button and fades between two states.

var picked := false
var _rect := ColorRect.new()
var _mat := ShaderMaterial.new()
var _margin := 0.0
var _tw: Tween
var _share := 0.0
var _rest: Dictionary = {}          ## shader values when not picked
var _on: Dictionary = {}            ## and when picked


func _init(rest: Dictionary, on: Dictionary = {}, margin: float = 0.0) -> void:
	_rest = rest; _on = on; _margin = margin
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	show_behind_parent = true
	_mat.shader = load("res://ui/theme/menu_plate.gdshader")
	_rect.material = _mat; _rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rect)
	for k: String in rest: _mat.set_shader_parameter(k, rest[k])
	resized.connect(_fit)


## Sizes are given for the owner's picture; `zoom` brings them to the screen.
func fit(zoom: float) -> void:
	_mat.set_shader_parameter("margin", _margin * zoom)
	for k: String in ["radius", "line"]: _rest[k + "_px"] = float(_rest.get(k, 0.0)) * zoom
	_on["line_px"] = float(_on.get("line", _rest.get("line", 0.0))) * zoom
	_mat.set_shader_parameter("radius", _rest.radius_px)
	if _rest.has("sides"): _mat.set_shader_parameter("sides", (_rest.sides as Vector2) * zoom)
	_rect.position = -Vector2.ONE * _margin * zoom
	_rect.set_meta("grow", _margin * zoom * 2.0)
	_fit(); _blend(_share)


func _fit() -> void:
	_rect.size = size + Vector2.ONE * float(_rect.get_meta("grow", 0.0))
	_mat.set_shader_parameter("full", _rect.size)


func pick(on: bool) -> void:
	if on == picked and _share == (1.0 if on else 0.0): return
	picked = on
	if _tw != null: _tw.kill()
	if not is_inside_tree(): _blend(1.0 if on else 0.0); return
	_tw = create_tween()
	_tw.tween_method(_blend, _share, 1.0 if on else 0.0, UiKit.MOTION).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _blend(s: float) -> void:
	_share = s
	for k: String in _on:
		if k == "line": continue
		if k == "line_px": _mat.set_shader_parameter("line", lerpf(float(_rest.get("line_px", 1.0)), float(_on.line_px), s)); continue
		_mat.set_shader_parameter(k, (_rest.get(k, Color(_on[k], 0.0)) as Color).lerp(_on[k], s))
	if _on.is_empty() or not _on.has("line_px"): _mat.set_shader_parameter("line", float(_rest.get("line_px", _rest.get("line", 1.0))))
