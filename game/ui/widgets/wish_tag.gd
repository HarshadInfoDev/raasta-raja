class_name WishTag
extends PanelContainer
## The passenger's special wish: a strip under the offer, and a small reminder while driving.

const NAMES: Dictionary = {"train": "ui_wish_train", "cake": "ui_wish_cake", "call": "ui_wish_call", "slow": "ui_wish_slow", "rules": "ui_wish_rules"}
const RULES: Dictionary = {"train": "ui_wish_train_rule", "cake": "ui_wish_cake_rule", "call": "ui_wish_call_rule", "slow": "ui_wish_slow_rule", "rules": "ui_wish_rules_rule"}

var label: Label
var _shown := ""


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	label = UiKit.label("", "StrongLabel")
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.add_theme_font_size_override("font_size", 26)
	add_child(label)
	visible = false


## On the offer: who it is, what is wanted and what it pays.
func offer(r: Ride) -> void:
	visible = r.special != ""
	if visible: _write("%s: %s  +%s" % [UiText.t(NAMES[r.special]), UiText.t(RULES[r.special]), UiText.money(r.special_paise, false)], UiKit.MARIGOLD, UiKit.INDIGO_DEEP)


## While driving: short, with the clock for the train.
func ride(rides: RideManager) -> void:
	var r := rides.ride
	visible = r != null and r.special != "" and rides.state == RideManager.State.DRIVING
	if not visible: return
	if r.special_lost: _write(UiText.t("ui_wish_lost"), UiKit.IVORY_SHADE, UiKit.INK_SOFT)
	elif r.special == "train":
		var left := maxi(ceili(SpecialRides.time_left(rides)), 0)
		_write("%s  %d:%02d" % [UiText.t(NAMES.train), left / 60, left % 60], UiKit.KITE if left < 20 else UiKit.MARIGOLD, UiKit.IVORY if left < 20 else UiKit.INDIGO_DEEP)
	else: _write(UiText.t(RULES[r.special]), UiKit.MARIGOLD, UiKit.INDIGO_DEEP)


func _write(text: String, fill: Color, ink: Color) -> void:
	var now := text + fill.to_html()
	if now == _shown: return
	_shown = now
	label.text = text
	label.add_theme_color_override("font_color", ink)
	add_theme_stylebox_override("panel", UiKit.plate(fill, 22, 6, Color.BLACK, Vector2(18, 3)))
	size = Vector2.ZERO
