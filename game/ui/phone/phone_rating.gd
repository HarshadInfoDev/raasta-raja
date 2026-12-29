class_name PhoneRating
extends PhoneScreen
## After the ride: first the bill, line by line, then stars in both directions.

var bill := VBoxContainer.new()
var stars_page := VBoxContainer.new()
var next: KitButton
var finish: KitButton
var mine: StarRow
var theirs: StarRow
var given := 0
var _gave_label: Label
var _score_label: Label
var _ask_label: Label
var _thanks: Label
var last_line := ""


func build() -> void:
	title_key = "ui_bill"
	for page: VBoxContainer in [bill, stars_page]:
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(page)
	bill.add_theme_constant_override("separation", 0)
	stars_page.add_theme_constant_override("separation", 8)
	next = KitButton.make("ui_next", "")
	next.pressed.connect(_show_page.bind(true))
	add_child(next)
	_gave_label = one_line(UiKit.label("", "StrongLabel", HORIZONTAL_ALIGNMENT_CENTER))
	stars_page.add_child(_gave_label)
	theirs = StarRow.make(58, false)
	stars_page.add_child(theirs)
	_score_label = UiKit.label("", "StrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
	stars_page.add_child(_score_label)
	_thanks = UiKit.label("", "", HORIZONTAL_ALIGNMENT_CENTER)
	_thanks.custom_minimum_size.x = 490
	_thanks.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_thanks.max_lines_visible = 2
	stars_page.add_child(_thanks)
	stars_page.add_child(UiKit.spacer())
	_ask_label = one_line(UiKit.label("", "StrongLabel", HORIZONTAL_ALIGNMENT_CENTER))
	stars_page.add_child(_ask_label)
	mine = StarRow.make(70, true)
	mine.chosen.connect(func(n: int) -> void:
		given = n
		_label_finish())
	stars_page.add_child(mine)
	finish = KitButton.make("", "GoButton")
	finish.pressed.connect(func() -> void: rides.finish_rating(given))
	add_child(finish)


func start() -> void:
	given = 0
	mine.show_stars(0)
	_show_page(false)


func _show_page(second: bool) -> void:
	bill.visible = not second
	next.visible = not second
	stars_page.visible = second
	finish.visible = second
	title_key = "ui_rating" if second else "ui_bill"
	refresh()


func _label_finish() -> void:
	finish.text = "ui_save_rating" if given > 0 else "ui_skip_rating"
	finish.theme_type_variation = "GoButton" if given > 0 else "QuietButton"


func refresh() -> void:
	var r := rides.ride
	if r == null or r.fare == null: return
	for c in bill.get_children():
		bill.remove_child(c)
		c.queue_free()
	var f := r.fare
	_line("ui_bill_base", "", f.base_paise)
	_line("ui_bill_distance", UiText.distance(f.distance_m), f.distance_paise)
	_line("ui_bill_time", UiText.t("ui_minutes", {"n": maxi(1, roundi(f.time_s / 60.0))}), f.time_paise)
	if f.surge_paise > 0: _line("ui_bill_surge", "%d%%" % (f.surge_pct - 100), f.surge_paise)
	_line("ui_bill_commission", "", -f.commission_paise)
	if f.tip_paise > 0: _line("ui_bill_tip", "", f.tip_paise)
	if r.special_won: _line("ui_bill_wish", "", r.special_paise)
	bill.add_child(UiKit.spacer())
	var total := row()
	total.add_child(one_line(UiKit.label("ui_bill_you_get", "TitleLabel")))
	var sum := UiKit.label(UiText.money(f.player_paise + (r.special_paise if r.special_won else 0)), "TitleLabel", HORIZONTAL_ALIGNMENT_RIGHT)
	total.add_child(sum)
	bill.add_child(tile(UiKit.IVORY_SHADE, total, Vector2(18, 4)))
	bill.add_child(UiKit.spacer(14))
	var who := first_name(r.passenger_name)
	_gave_label.text = UiText.t("ui_gave_you", {"name": who})
	theirs.show_stars(r.driver_rating)
	_score_label.text = "%.1f" % r.driver_rating
	_thanks.text = "“%s”" % last_line if last_line != "" else ""
	_ask_label.text = UiText.t("ui_rate_them", {"name": who})
	_label_finish()


func _line(key: String, note: String, paise: int) -> void:
	var h := row()
	h.custom_minimum_size.y = 50
	h.add_child(UiKit.label(key))
	h.add_child(one_line(UiKit.label(note, "CaptionLabel")))
	h.add_child(UiKit.label(UiText.money(paise), "StrongLabel", HORIZONTAL_ALIGNMENT_RIGHT))
	bill.add_child(h)
