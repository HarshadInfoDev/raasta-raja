class_name PhoneEarnings
extends PhoneScreen
## The wallet, straight from its ledger. Lines of one ride are shown together.

var balance: DrumCounter
var today: Label
var dues: Label  ## only there while a memo is not fully paid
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
	dues = UiKit.label("", "StrongLabel")
	dues.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	dues.add_theme_color_override("font_color", UiKit.KITE)
	dues.visible = false
	add_child(dues)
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
		var item := {"title": names.get(ref, UiText.t("ui_old_ride") if ref != "" else UiText.t("ui_carried")),
			"amount": int(e.amount), "parts": [e], "time": int(e.time)}
		if e.reason == "fine": item.title = UiText.t("ui_fine", {"n": ref.trim_prefix("memo-")})
		elif e.reason == "dues": item.title = UiText.t("ui_fine_rest")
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
	dues.visible = rides.wallet.dues_paise > 0
	dues.text = UiText.t("ui_dues_left", {"sum": UiText.money(rides.wallet.dues_paise)})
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
	for item in items.slice(0, 40):
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", -4)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var h := row()
		h.add_child(one_line(UiKit.label(item.title, "StrongLabel")))
		h.add_child(UiKit.label(UiText.money(item.amount), "StrongLabel"))
		v.add_child(h)
		if item.note != "":
			var n := UiKit.label(item.note, "CaptionLabel")
			n.custom_minimum_size.x = 440
			n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(n)
		list.add_child(tile(UiKit.IVORY_SHADE, v, Vector2(16, 8)))
