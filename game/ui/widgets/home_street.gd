class_name HomeStreet
extends Control
## The street of the owner's home screen behind menu and loading page. The picture is anchored to the right, the night of
## the logo carries on to the left, so it fills every shape of screen. On low graphics it stands still.

const PICTURE := "res://assets/brand/home/street.webp"
const SIZE := Vector2(1672, 941)                 ## of the owner's picture, all places of the menu are given in it
const NIGHT := Color("030B1F")
var _street := TextureRect.new()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	var night := ColorRect.new(); night.color = NIGHT; night.set_anchors_preset(Control.PRESET_FULL_RECT); night.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(night)
	_street.texture = load(PICTURE)
	_street.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_street.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_street)
	resized.connect(_layout)


func _ready() -> void: _layout()


## Moving light costs a phone little, a slow one gets the plain picture.
func alive(on: bool) -> void:
	if on == (_street.material != null): return
	var m := ShaderMaterial.new(); m.shader = load("res://ui/theme/street_life.gdshader")
	_street.material = m if on else null


func _layout() -> void:
	var k := maxf(size.y / SIZE.y, minf(size.x / SIZE.x, size.y / SIZE.y * 1.14))    # a long phone may cut a little sky and road
	_street.size = SIZE * k
	var over := maxf(_street.size.x - size.x, 0.0)
	_street.position = Vector2(size.x - _street.size.x + over * 0.35, (size.y - _street.size.y) * 0.42)
