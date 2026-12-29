class_name PhoneEarnings
extends PhoneScreen
## The wallet, straight from its ledger. Lines of one ride are shown together.

var balance: DrumCounter
var today: Label
var dues: Label  ## only there while a memo is not fully paid
var list := VBoxContainer.new()
var scroll := ScrollContainer.new()
var goals: DailyGoals
var goal_rows: Array[Array] = []     ## [text, state] labels of today's goals
const GOAL_TEXTS: Dictionary = {"rides": "ui_goal_rides", "earn": "ui_goal_earn", "calm": "ui_goal_calm", "stars": "ui_goal_stars",
	"quiet": "ui_goal_quiet", "clean": "ui_goal_clean", "far": "ui_goal_far"}

const SPENT: Dictionary = {"fuel": "ui_fuel", "service": "ui_service", "upgrade": "ui_garage_upgrades", "paint": "ui_garage_paint", "special": "ui_bill_wish", "level": "ui_level_prize"}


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
		elif e.reason == "goal": item.title = UiText.t("ui_goal_reward")
		elif SPENT.has(e.reason): item.title = UiText.t(SPENT[e.reason])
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
	goal_rows.clear()
	if goals != null: list.add_child(_goals_tile())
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


# --- Today's goals ---

func show_goals(p_goals: DailyGoals) -> void:
	goals = p_goals
	for s: Signal in [goals.step, goals.done, goals.failed]: s.connect(func(_g: DailyGoals.Goal) -> void: _on_goals())
	goals.changed.connect(_on_goals)


func _on_goals() -> void:
	if is_visible_in_tree(): refresh()


func _goals_tile() -> PanelContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(UiKit.label("ui_goals_today", "StrongLabel"))
	for g in goals.goals:
		var line := row(8)
		var what := one_line(UiKit.label(goal_text(g), "CaptionLabel"))
		var state := UiKit.label("+" + UiText.money(g.reward_paise, false) if g.is_done else goal_state(g), "CaptionLabel")
		for l: Label in [what, state]:
			l.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
			l.add_theme_color_override("font_color", UiKit.LEAF if g.is_done else UiKit.INK)
			line.add_child(l)
		v.add_child(line)
		goal_rows.append([what, state])
	return tile(UiKit.MARIGOLD.lerp(UiKit.IVORY, 0.6), v, Vector2(16, 8))


static func goal_text(g: DailyGoals.Goal) -> String:
	var n: String = {"earn": UiText.money(g.need, false), "calm": str(g.need / 60), "far": str(g.need / 1000)}.get(g.kind, str(g.need))
	return UiText.t(GOAL_TEXTS[g.kind], {"n": n})


## How far it is: "1/3", or a share for things that are not counted one by one.
static func goal_state(g: DailyGoals.Goal) -> String:
	return "%d/%d" % [int(g.have), g.need] if DailyGoals.COUNTED.has(g.kind) else "%d%%" % int(g.share() * 100.0)
