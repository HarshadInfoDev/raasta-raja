class_name OfferCard
extends Control
## A ride request. It comes up from below, over the own vehicle, so the road and its signals stay in view.

var rides: RideManager
var accept: KitButton
var decline: KitButton
var ring := CountdownRing.new()
var wish := WishTag.new()
var _fare: Label
var _who: Label
var _rating: Label
var _near: Label
var _trip: Label
var _to: Label
var _total := 15.0
var _tw: Tween
var _home_y := 0.0


func _init() -> void:
	visible = false  # nothing to show before the HUD is bound


func setup(manager: RideManager) -> void:
	rides = manager
	size = Vector2(760, 284)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var back := Panel.new()
	back.add_theme_stylebox_override("panel", UiKit.sheet())
	back.size = size
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	var col := VBoxContainer.new()
	col.position = Vector2(26, 14)
	col.size = size - Vector2(52, 34)
	col.add_theme_constant_override("separation", 10)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(col)
	var top := PhoneScreen.row(24)
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top.add_child(ring)
	var money := VBoxContainer.new()
	money.add_theme_constant_override("separation", -8)
	money.alignment = BoxContainer.ALIGNMENT_CENTER
	money.custom_minimum_size.x = 190
	_fare = UiKit.label("", "BigLabel")
	_trip = UiKit.label("")
	money.add_child(_fare)
	money.add_child(_trip)
	top.add_child(money)
	var facts := VBoxContainer.new()
	facts.add_theme_constant_override("separation", 2)
	facts.alignment = BoxContainer.ALIGNMENT_CENTER
	facts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var who := PhoneScreen.row(8)
	_who = PhoneScreen.one_line(UiKit.label("", "StrongLabel"))
	_rating = UiKit.label("", "StrongLabel")
	who.add_child(_who)
	who.add_child(UiKit.icon_rect("star", 30, UiKit.MARIGOLD_DEEP))
	who.add_child(_rating)
	facts.add_child(who)
	for pair: Array in [["person", UiKit.LEAF], ["trip", UiKit.KITE]]:
		var h := PhoneScreen.row(10)
		h.add_child(UiKit.icon_rect(pair[0], 32, pair[1]))
		var l := PhoneScreen.one_line(UiKit.label("", "StrongLabel" if pair[0] == "person" else ""))
		h.add_child(l)
		facts.add_child(h)
		if pair[0] == "person": _near = l
		else: _to = l
	top.add_child(facts)
	col.add_child(top)
	var acts := PhoneScreen.row(16)
	decline = KitButton.make("ui_decline", "QuietButton", "close")
	accept = KitButton.make("ui_accept", "GoButton", "check")
	accept.haptic = ""
	decline.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	accept.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	accept.size_flags_stretch_ratio = 1.7
	accept.pressed.connect(func() -> void:
		Haptics.play("accepted")
		rides.accept())
	decline.pressed.connect(func() -> void: rides.decline())
	acts.add_child(decline)
	acts.add_child(accept)
	col.add_child(acts)
	wish.position = Vector2(26, -60.0)
	add_child(wish)
	visible = false


## `foot`: middle of the lower edge.
func place(foot: Vector2) -> void:
	_home_y = foot.y - size.y
	position = Vector2(foot.x - size.x * 0.5, _home_y)


func open() -> void:
	refresh()
	_total = maxf(rides.time_left(), 1.0)
	visible = true
	if _tw != null: _tw.kill()
	position.y = _home_y + 70.0
	modulate.a = 0.0
	_tw = create_tween().set_parallel()
	_tw.tween_property(self, "position:y", _home_y, UiKit.MOTION).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_property(self, "modulate:a", 1.0, UiKit.MOTION * 0.6)


func shut() -> void:
	visible = false


func refresh() -> void:
	var r := rides.ride
	if r == null: return
	_fare.text = UiText.money(r.fare_estimate_paise, false)
	_trip.text = UiText.t("ui_trip_of", {"d": UiText.distance(r.distance_m)})
	_who.text = r.passenger_name
	_rating.text = "%.1f" % r.passenger_rating
	_near.text = UiText.t("ui_away", {"d": UiText.distance(r.pickup_distance_m)})
	_to.text = tr(r.drop.name_key)
	wish.offer(r)


func _process(_delta: float) -> void:
	if visible: ring.show_time(rides.time_left(), _total)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and rides != null and visible: refresh()
