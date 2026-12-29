class_name PhoneHome
extends PhoneScreen
## Go online or offline, today's money, and how the driver is doing.

signal went_online
var flag := HireFlag.new()
var toggle: KitButton
var money: DrumCounter
var today_label: Label
var done_label: Label
var average_label: Label
var _stop_after := false


func build() -> void:
	title_key = "ui_home"
	add_theme_constant_override("separation", 7)
	add_child(flag)
	toggle = KitButton.make("", "GoButton")
	toggle.pressed.connect(_on_toggle)
	add_child(toggle)
	add_child(UiKit.spacer())
	today_label = UiKit.label("ui_today", "StrongLabel")
	add_child(today_label)
	money = DrumCounter.make(5, Vector2(48, 62))
	add_child(money)
	add_child(UiKit.spacer())
	var facts := row(14)
	done_label = UiKit.label("", "StrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
	average_label = UiKit.label("", "StrongLabel")
	var stars := row(8)
	stars.alignment = BoxContainer.ALIGNMENT_CENTER
	stars.add_child(UiKit.icon_rect("star", 34, UiKit.MARIGOLD_DEEP))
	stars.add_child(average_label)
	for inner: Control in [done_label, stars]:
		var t := tile(UiKit.IVORY_SHADE, inner)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		facts.add_child(t)
	add_child(facts)


func refresh() -> void:
	var s := rides.state
	var online := s != RideManager.State.OFFLINE
	if s <= RideManager.State.ONLINE: _stop_after = false
	flag.show_state(online, flag_key(s))
	if not online:
		toggle.text = "ui_go_online"
		toggle.theme_type_variation = "GoButton"
	elif s <= RideManager.State.OFFERED:
		toggle.text = "ui_go_offline"
		toggle.theme_type_variation = "StopButton"
	else:
		toggle.text = "ui_keep_working" if _stop_after else "ui_stop_after"
		toggle.theme_type_variation = "GoButton" if _stop_after else "QuietButton"
	money.show_value(maxi(earned_since(rides.wallet, today_start()), 0))
	done_label.text = UiText.t("ui_rides_done", {"n": rides.rides_done})
	average_label.text = "%.1f" % rides.driver_average()


static func flag_key(s: int) -> String:
	if s == RideManager.State.OFFLINE: return "ui_flag_closed"
	if s <= RideManager.State.OFFERED: return "ui_flag_free"
	if s < RideManager.State.DRIVING: return "ui_flag_booked"
	return "ui_flag_hired"


func _on_toggle() -> void:
	var s := rides.state
	if s == RideManager.State.OFFLINE:
		rides.go_online()
		Haptics.play("accepted")
		went_online.emit()
	elif s <= RideManager.State.OFFERED: rides.go_offline()
	elif _stop_after:
		_stop_after = false
		rides.go_online()  # clears the wish to stop after this ride
	else:
		_stop_after = true
		rides.go_offline()
	refresh()


## Unix time of the last local midnight.
static func today_start() -> int:
	var now := int(Time.get_unix_time_from_system())
	var bias: int = int(Time.get_time_zone_from_system().bias) * 60
	return now - posmod(now + bias, 86400)


static func is_ride_money(reason: String) -> bool:
	return reason.begins_with("fare_") or reason in ["commission", "tip"]


static func earned_since(wallet: Wallet, from_time: int) -> int:
	var sum := 0
	for e in wallet.ledger():
		if int(e.time) >= from_time and is_ride_money(e.reason): sum += int(e.amount)
	return sum
