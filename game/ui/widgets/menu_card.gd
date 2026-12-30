class_name MenuCard
extends KitButton
## A choice of the menu: a picture, a name and, when it is the chosen one, a green line of light round it. Also carries
## the plain plates of the menu (language bar, settings, start). Places are given in the owner's picture, see TitleScreen.

const FILL := {"top_color": Color("141C2C"), "low_color": Color("0B111E"), "line_color": Color(0.72, 0.76, 0.86, 0.55), "radius": 13.0, "line": 1.6}
const PICKED := {"line_color": Color("48E85C"), "glow_color": Color(0.16, 0.92, 0.34, 0.55), "line": 4.0}
const GLOW := 20.0

var area := Rect2()              ## in the owner's picture
var plate: MenuPlate
var words := Label.new()
var words_at := 0.8              ## height of the name on the card
var words_size := 22.0
var bleed := Vector2.ZERO        ## how far the finger may miss, in units of the screen


static func card(p_area: Rect2, extra: Dictionary = {}, on: Dictionary = PICKED, margin: float = GLOW) -> MenuCard:
	var c := MenuCard.new()
	c.focus_mode = Control.FOCUS_NONE
	c.area = p_area
	c.plate = MenuPlate.new(FILL.merged(extra, true), on.duplicate(), margin)
	c.add_child(c.plate)
	c.words.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; c.words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	c.words.add_theme_font_override("font", UiKit.menu_font())
	c.words.add_theme_color_override("font_color", UiKit.CREAM)
	c.add_child(c.words)
	UiKit.bare(c)
	return c


## Brings the card to the screen: `at` is where the owner's picture begins, `k` its scale.
func lay(at: Vector2, k: float) -> void:
	var r := Rect2(at + area.position * k, area.size * k).grow_individual(bleed.x, bleed.y, bleed.x, bleed.y)
	position = r.position; size = r.size
	plate.position = bleed; plate.size = area.size * k; plate.fit(k)
	var font := words.get_theme_font("font"); var said := words.atr(words.text)
	if words.uppercase: said = said.to_upper()
	words.add_theme_font_size_override("font_size", UiKit.fit_size(font, said, area.size.x * k * 0.9, words_size * k))
	var h := words_size * k * 1.9
	words.size = Vector2(area.size.x * k, h); words.position = bleed + Vector2(0, area.size.y * k * words_at - h * 0.5)


func pick(on: bool) -> void:
	set_meta("picked", on); plate.pick(on)


## The part a thumb sees, without the room around it.
func seen() -> Rect2: return Rect2(global_position + bleed * scale, plate.size)


func _show_held(on: bool) -> void:
	super(on)
	if plate != null: plate.modulate = Color(0.82, 0.82, 0.86) if on else Color.WHITE
