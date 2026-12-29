class_name PhoneTrip
extends PhoneScreen
## The ride in hand: who, from where, to where, how much, and a way out.

var body: VBoxContainer
var cancel: KitButton
var keep: KitButton
var _name: Label
var _mood: Label
var _rating: Label
var _from: Label
var _to: Label
var _facts: Label
var _pay: Label
var _pay_icon: TextureRect
var _last: Label
var last_line := ""


func build() -> void:
	title_key = "ui_trip"
	add_theme_constant_override("separation", 7)
	var who := row(16)
	who.add_child(UiKit.icon_rect("person", 52, UiKit.INDIGO))
	_name = UiKit.label("", "StrongLabel")
	_mood = one_line(UiKit.label("", "CaptionLabel"))
	who.add_child(_name)
	who.add_child(_mood)
	who.add_child(UiKit.icon_rect("star", 32, UiKit.MARIGOLD_DEEP))
	_rating = UiKit.label("", "StrongLabel")
	who.add_child(_rating)
	add_child(who)
	var stops := VBoxContainer.new()
	stops.add_theme_constant_override("separation", 4)
	for pair: Array in [["person", UiKit.LEAF], ["trip", UiKit.KITE]]:
		var h := row(14)
		h.add_child(UiKit.icon_rect(pair[0], 36, pair[1]))
		var l := one_line(UiKit.label("", "StrongLabel"))
		h.add_child(l)
		stops.add_child(h)
		if pair[0] == "person": _from = l
		else: _to = l
	add_child(tile(UiKit.IVORY_SHADE, stops, Vector2(18, 6)))
	var money := row(14)
	_facts = one_line(UiKit.label("", "StrongLabel"))
	money.add_child(_facts)
	_pay_icon = UiKit.icon_rect("cash", 40, UiKit.INDIGO)
	money.add_child(_pay_icon)
	_pay = UiKit.label("", "StrongLabel")
	money.add_child(_pay)
	add_child(money)
	_last = UiKit.label("")
	_last.custom_minimum_size.x = 490
	_last.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_last.max_lines_visible = 2
	_last.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_last.add_theme_constant_override("line_spacing", -8)
	_last.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_last.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_last)
	var actions := row(14)
	keep = KitButton.make("ui_keep_ride", "GoButton")
	cancel = KitButton.make("ui_cancel_ride", "QuietButton")
	for b: KitButton in [keep, cancel]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(b)
	keep.pressed.connect(_ask.bind(false))
	cancel.pressed.connect(func() -> void:
		if keep.visible: rides.cancel()
		else: _ask(true))
	add_child(actions)
	_ask(false)


## Cancelling costs something, so it takes a second tap on a button that has changed colour.
func _ask(on: bool) -> void:
	keep.visible = on
	cancel.text = "ui_cancel_yes" if on else "ui_cancel_ride"
	cancel.theme_type_variation = "StopButton" if on else "QuietButton"


func refresh() -> void:
	var r := rides.ride
	if r == null: return
	_name.text = r.passenger_name
	_mood.text = tr("MOOD_" + r.mood.to_upper())
	_rating.text = "%.1f" % r.passenger_rating
	_from.text = tr(r.pickup.name_key)
	_to.text = tr(r.drop.name_key)
	_facts.text = UiText.money(r.fare_estimate_paise, false) + "   " + UiText.distance(r.distance_m)
	var qr := r.payment_mode == Ride.CHUKAVI_QR
	_pay.text = "ui_chukavi" if qr else "ui_cash"
	_pay_icon.texture = UiKit.icon("phone" if qr else "cash")
	_last.text = "“%s”" % last_line if last_line != "" else ""
	cancel.visible = rides.state <= RideManager.State.DRIVING
	_ask(false)
