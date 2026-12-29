class_name PhoneEarnings
extends PhoneScreen
## The wallet, straight from its ledger. Lines of one ride are shown together.

## Ledger reasons that are not ride money.
const NAMED: Dictionary = {"carried": "ui_carried", "memo": "ui_memo", "dues": "ui_dues_paid"}
var balance: DrumCounter
var today: Label
var list := VBoxContainer.new()
var scroll := ScrollContainer.new()


func build() -> void:
	title_key = "ui_earnings"
	add_theme_constant_override("separation", 8)
	var top := row()
	top.add_child(one_line(UiKit.label("ui_balance", "StrongLabel")))
	today = UiKit.label("")
	top.add_child(today)
	add_child(top)
	balance = DrumCounter.make(6, Vector2(42, 66))
	add_child(balance)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	list.mouse_filter = Control.MOUSE_FILTER_PASS
	scroll.add_child(list)
	add_child(scroll)


## [{title, note, amount}] newest first.
static func entries(m: RideManager) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var by_ref: Dictionary = {}
	var names: Dictionary = {}
	for h in m.history: names["ride-%d" % int(h.id)] = h.name
	if m.ride != null: names[m.ride.ref()] = m.ride.passenger_name
	for e in m.wallet.ledger():
		var ref: String = e.ref
		if ref != "" and by_ref.has(ref):
			by_ref[ref].amount += int(e.amount)
			by_ref[ref].parts.append(e)
			continue
		var title := UiText.t(NAMED.get(e.reason, "ui_other_money"))
		if PhoneHome.is_ride_money(e.reason): title = names.get(ref, UiText.t("ui_old_ride"))
		var item := {"title": title, "fine": int(e.amount) < 0 and e.reason in ["memo", "dues"],
			"amount": int(e.amount), "parts": [e], "time": int(e.time)}
		if ref != "": by_ref[ref] = item
		out.append(item)
	for item in out:
		var notes: PackedStringArray = []
		for e: Dictionary in item.parts:
			var key: String = {"fare_cash": "ui_cash", "fare_chukavi_qr": "ui_chukavi", "commission": "ui_bill_commission", "tip": "ui_bill_tip"}.get(e.reason, "")
			if key != "": notes.append(UiText.t(key) + " " + UiText.money(e.amount))
		item.note = ", ".join(notes)
	out.reverse()
	return out


func refresh() -> void:
	balance.show_value(rides.wallet.balance_paise)
	today.text = UiText.t("ui_today_sum", {"sum": UiText.money(PhoneHome.earned_since(rides.wallet, PhoneHome.today_start()))})
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	var items := entries(rides)
	if items.is_empty():
		var none := UiKit.label("ui_no_earnings")
		none.custom_minimum_size.x = 470
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		list.add_child(none)
	var dues := dues_of(rides.wallet)
	if dues > 0: _add_item(UiText.t("ui_dues"), UiText.t("ui_dues_note"), -dues, true)
	for item in items.slice(0, 40): _add_item(item.title, item.note, item.amount, item.fine)


## Fines the wallet could not pay yet, in paise.
static func dues_of(wallet: Wallet) -> int:
	return int(wallet.get(&"dues_paise")) if &"dues_paise" in wallet else 0


func _add_item(title: String, note: String, amount: int, is_fine: bool) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := row()
	h.add_child(one_line(UiKit.label(title, "StrongLabel")))
	var money := UiKit.label(UiText.money(amount), "StrongLabel")
	if is_fine: money.add_theme_color_override("font_color", UiKit.KITE_DEEP)
	h.add_child(money)
	v.add_child(h)
	if note != "":
		var n := UiKit.label(note, "CaptionLabel")
		n.custom_minimum_size.x = 440
		n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(n)
	list.add_child(tile(UiKit.IVORY_SHADE, v, Vector2(16, 8)))
