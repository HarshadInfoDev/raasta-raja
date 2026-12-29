class_name PhonePayment
extends PhoneScreen
## What the passenger pays, and how.

var amount: DrumCounter
var pattern := ChukaviPattern.new()
var cash_art: PanelContainer
var line: Label
var done: KitButton


func build() -> void:
	title_key = "ui_payment"
	var mid := CenterContainer.new()
	amount = DrumCounter.make(4, Vector2(54, 82))
	mid.add_child(amount)
	add_child(mid)
	line = UiKit.label("", "StrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
	line.custom_minimum_size.x = 490
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(line)
	var art := CenterContainer.new()
	art.size_flags_vertical = Control.SIZE_EXPAND_FILL
	art.add_child(pattern)
	cash_art = tile(UiKit.LEAF, UiKit.icon_rect("cash", 170, UiKit.IVORY), Vector2(44, 14))
	art.add_child(cash_art)
	add_child(art)
	done = KitButton.make("", "GoButton", "check")
	done.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	done.haptic = ""
	done.pressed.connect(func() -> void:
		Haptics.play("paid")
		rides.collect_payment())
	add_child(done)


func refresh() -> void:
	var r := rides.ride
	if r == null or r.fare == null: return
	var qr := r.payment_mode == Ride.CHUKAVI_QR
	amount.show_value(r.fare.total_due_paise())
	pattern.visible = qr
	pattern.show_seed(r.id * 7919 + 13)
	cash_art.visible = not qr
	line.text = UiText.t("ui_pay_qr" if qr else "ui_pay_cash", {"name": first_name(r.passenger_name)})
	done.text = "ui_got_payment" if qr else "ui_got_cash"
