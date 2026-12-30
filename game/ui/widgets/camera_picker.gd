class_name CameraPicker
extends Control
## All views in one row under the camera button. Comes when the button is held, goes by itself.
## A tap on the button only shows the name of the new view for a moment.

signal picked(mode: int)

const TEXTS: Dictionary = {ChaseCamera.CHASE: "ui_cam_chase", ChaseCamera.WIDE: "ui_cam_wide", ChaseCamera.FIRST_PERSON: "ui_cam_driver", ChaseCamera.COCKPIT: "ui_cam_cockpit",
	ChaseCamera.BONNET: "ui_cam_bonnet", ChaseCamera.CINEMATIC: "ui_cam_cinematic", ChaseCamera.FREE: "ui_cam_free"}
const TILE := Vector2(104, 100)
const STAY_S := 4.0
const NAME_S := 1.3
var buttons: Dictionary = {}        ## mode -> KitButton
var _row := HBoxContainer.new()
var _name := Label.new()
var _left := 0.0
var _back := PanelContainer.new()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_back.add_theme_stylebox_override("panel", UiKit.plate(UiKit.GLASS, 30, 0, Color.BLACK, Vector2(8, 6)))
	add_child(_back)
	var v := VBoxContainer.new(); v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", -2)
	_back.add_child(v)
	_name = UiKit.label("", "LightStrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_name.add_theme_font_size_override("font_size", 25)
	v.add_child(_name)
	_row.add_theme_constant_override("separation", 0)
	v.add_child(_row)
	for m: int in ChaseCamera.ORDER:
		var b := KitButton.make("", "HudButton", ChaseCamera.NAMES[m])
		b.custom_minimum_size = TILE
		b.pressed.connect(func() -> void: picked.emit(m))
		buttons[m] = b
		_row.add_child(b)
	visible = false


func show_name(mode: int) -> void: _show(mode, false, NAME_S)
func open(mode: int) -> void: _show(mode, true, STAY_S)


func _show(mode: int, all: bool, seconds: float) -> void:
	all = all or (visible and _row.visible)         # a row that is open stays open
	_row.visible = all
	_name.text = TEXTS.get(mode, "ui_cam_chase")
	for m: int in buttons: (buttons[m] as KitButton).self_modulate = Color.WHITE if m != mode else UiKit.MARIGOLD
	_left = maxf(seconds, STAY_S if all else 0.0)
	visible = true
	modulate.a = 1.0
	_settle.call_deferred()


## Hangs from its upper right corner, or the left one for left-handed players.
var _corner := Vector2.ZERO
var _to_left := true
func place(corner: Vector2, to_left: bool) -> void: _corner = corner; _to_left = to_left; _settle()
func _settle() -> void:
	_back.reset_size()
	size = _back.size
	position = Vector2(_corner.x - size.x if _to_left else _corner.x, _corner.y)


func _process(delta: float) -> void:
	if not visible: return
	_left -= delta
	modulate.a = clampf(_left / 0.2, 0.0, 1.0)
	if _left <= 0.0: visible = false
