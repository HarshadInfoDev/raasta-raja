extends UiTestCase
## The memo slip and the driver's bubble: what they say, where they stand, and that they go away.
const LAYOUTS: PackedStringArray = ["pickup", "pickup_buttons", "lefty", "notch"]


const SAMPLE := "The bumper wanted a hug. Who am I to refuse such a warm invitation?"

func _memos() -> Array[Memo]:
	var out: Array[Memo] = []
	for kind in Memo.KINDS:
		for n in Memo.JOKES: out.append(Memo.make(kind, 100 + n, 8000, 7950, {"speed": 118, "limit": 45}))
	return out


## The part of the picture a driver must see: the middle of the road ahead.
func _road() -> Rect2:
	var s := get_viewport().get_visible_rect().size
	return Rect2(s.x * 0.42, s.y * 0.2, s.x * 0.16, s.y * 0.8)


func _check_free(r: Rect2, what: String, with_phone: bool = false) -> void:
	var hud := stage.hud
	var m := UiKit.safe_margins(get_viewport())
	var screen := get_viewport().get_visible_rect().size
	check(Rect2(m.x, m.y, screen.x - m.x - m.z, screen.y - m.y - m.w).grow(0.5).encloses(r), "%s leaves the safe area: %s" % [what, r])
	var taken: Dictionary = {"road": _road()}
	if with_phone:
		taken = {"phone": hud.phone.get_global_rect(), "pause": hud.pause_button.get_global_rect()}
	else:
		taken.merge(hud.controls.zones())
		for b: Control in [hud.pause_button, hud.camera_button, hud.phone_button]: taken["button %d" % taken.size()] = b.get_global_rect()
	for c: Control in [hud.minimap, hud.turn_card, hud.meter, hud.notices, hud.offer]:
		if c.is_visible_in_tree(): taken[c.get_script().resource_path.get_file()] = c.get_global_rect()
	for k: String in taken: check(not r.intersects(taken[k]), "%s overlaps %s: %s and %s" % [what, k, r, taken[k]])


func test_slip_stands_clear_in_every_layout_and_language() -> void:
	for lang: String in UiText.LANGUAGES:
		for id in LAYOUTS:
			await open(id, lang)
			var slip := stage.hud.memo_slip
			stage.hud.notices.say("Someone", "A long line from the passenger that needs two rows of text to be shown", false)
			for memo in _memos():
				stage.hud.show_memo(memo)
				await frames(14)
				var what := "%s %s %s" % [id, lang, memo.joke_key]
				near(slip.card.position.x, 0.0, 0.5, what + " has arrived")
				_check_free(slip.card.get_global_rect(), what)
				near(slip.card.get_combined_minimum_size().x, MemoSlip.WIDTH, 0.5, what + " text fits")


func test_slip_beside_the_offer_and_the_phone() -> void:
	await open("offer")
	stage.hud.show_memo(_memos()[0])
	await frames(14)
	_check_free(stage.hud.memo_slip.card.get_global_rect(), "slip with an offer")
	await open("trip")
	stage.hud.show_memo(_memos()[0])
	stage.hud.voice_says("driver", "", SAMPLE, 2.0)
	await frames(14)
	_check_free(stage.hud.memo_slip.card.get_global_rect(), "slip beside the phone", true)
	_check_free(stage.hud.bubble.get_global_rect(), "bubble beside the phone", true)


func test_slip_flashes_and_leaves_by_itself() -> void:
	await open("pickup")
	var slip := stage.hud.memo_slip
	check(not slip.visible, "no slip before a memo")
	stage.hud.show_memo(_memos()[0])
	check(slip.visible and slip._white.visible and slip._white.color.a > 0.8, "flash")
	check(slip.card.position.x > 200.0, "starts outside")
	await frames(24)
	check(slip.visible and not slip._white.visible and not slip._glow.visible, "flash is over, slip is there")
	await frames(200)
	check(slip.visible, "still there after 3.7 s")
	await frames(30)
	check(not slip.visible, "gone after about 4 s")


func test_flash_stays_off_the_road() -> void:
	for id in ["pickup", "lefty"]:
		await open(id)
		stage.hud.show_memo(_memos()[0])
		for c: Control in [stage.hud.memo_slip._glow, stage.hud.memo_slip._white]:
			check(not c.get_global_rect().intersects(_road()), "%s: %s over the road" % [id, c.get_global_rect()])


func test_nothing_takes_a_touch() -> void:
	await open("pickup")
	stage.hud.show_memo(_memos()[0])
	stage.hud.voice_says("driver", "", SAMPLE, 2.0)
	for top: Control in [stage.hud.memo_slip, stage.hud.bubble]:
		for c: Node in [top] + top.find_children("*", "Control", true, false):
			equal((c as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE, "%s in %s" % [c.get_class(), top.get_script().resource_path])
	finger(0, zone("throttle"), true)
	equal(stage.hud.driver_input.throttle, 1.0, "still driving")
	finger(0, zone("throttle"), false)


func test_slip_text() -> void:
	await open("pickup")
	var slip := stage.hud.memo_slip
	stage.hud.show_memo(Memo.make("speeding", 12, 5000, 0, {"speed": 62, "limit": 45}))
	equal([slip._title.text, slip._number.text, slip._fine.text, slip._note.text], ["62 in a 45 km/h zone", "No. 12", "₹50", "Cut from your wallet"], "paid at once")
	stage.hud.show_memo(Memo.make("signal", 13, 5000, 1250))
	equal(slip._note.text, "Still due: ₹12.50", "partly unpaid")
	stage.cfg.put("language", "gu")
	await frames(2)
	check(slip._note.text.contains("બાકી"), "follows the language")
	stage.cfg.put("language", "en")


func test_every_line_fits_the_bubble() -> void:
	var all: Dictionary = VoiceBank.shared().lines if VoiceBank.has_files() else {}
	if all.is_empty(): print("      SKIP  lines.csv is not there yet, only samples were tried")
	for lang: String in UiText.LANGUAGES:
		for id in LAYOUTS:
			await open(id, lang)
			var b := stage.hud.bubble
			var texts: PackedStringArray = [SAMPLE]
			for l: VoiceBank.Line in all.values(): if l.role != "passenger": texts.append(l.text[lang])
			for text in texts:
				for role: String in ["driver", "shopkeeper"]:
					b.visible = false
					stage.hud.voice_says(role, "", text, 2.0)
					equal([b.visible, b.label.text, b.who.visible], [true, text, role != "driver"], "shown for " + role)
					_check_free(b.get_global_rect(), "%s %s %s" % [id, lang, text])
					check(b.size.y < 230.0, "%s %s '%s' is %d high" % [id, lang, text, b.size.y])
			await frames(2)
			near(b.get_global_rect().size.y, b._box.get_combined_minimum_size().y, 1.0, "bubble height is right from the first frame")


func test_who_gets_the_bubble() -> void:
	await open("pickup")
	var hud := stage.hud
	hud.voice_says("traffic", "", "Move!", 1.0)
	check(hud.bubble.who.text == tr("ui_says_traffic") and hud.bubble.who.text != "ui_says_traffic", "a stranger is announced")
	hud.voice_says("driver", "", SAMPLE, 1.0)
	hud.voice_says("traffic", "", "Move!", 1.0)
	equal(hud.bubble.label.text, SAMPLE, "strangers wait while the driver talks")
	hud.voice_says("passenger", "Asha", "Slowly!", 1.0)
	equal([hud.notices.chat_name.text, hud.notices.chat_label.text], ["Asha", "Slowly!"], "the passenger has the message box")
	await open("otp")
	hud = stage.hud
	var code := hud.notices.chat_label.text
	hud.voice_says("passenger", "Asha", "No, no!", 1.0)
	equal(hud.notices.chat_label.text, code, "the spoken code stays readable")
	equal(hud.bubble.label.text, "No, no!", "and the line goes to the bubble")


func test_bubble_leaves_by_itself() -> void:
	await open("pickup")
	stage.hud.voice_says("driver", "", SAMPLE, 2.0)
	await frames(200)
	check(stage.hud.bubble.visible, "time to read it")
	await frames(70)
	check(not stage.hud.bubble.visible, "then it goes")


func test_jokes_switch() -> void:
	await open("set_language")
	var b: KitButton = stage.hud.phone.settings_view.controls["voice_jokes"]
	check(b.is_visible_in_tree() and stage.cfg.value("voice_jokes"), "on the language page, on at first")
	tap(b)
	equal(stage.cfg.value("voice_jokes"), false, "off")
	equal(b.icon, UiKit.icon("close"), "and shown as off")


func test_settings_page_is_no_taller_than_the_others() -> void:
	var v := SettingsView.new()
	v.settings = UiSettings.new()
	add_child(v)
	var tall: Array[float] = []
	for i in SettingsView.PAGES.size():
		v.show_page(i)
		tall.append(v.get_combined_minimum_size().y)
	check(tall[3] <= maxf(tall[0], tall[2]), "language page %s" % str(tall))
	check(tall[1] <= maxf(tall[0], tall[2]), "sound page %s" % str(tall))
	check(tall[4] <= maxf(tall[0], tall[2]), "meme page %s" % str(tall))


func test_earnings_name_the_fines() -> void:
	await open("home_on")
	var w := stage.rides.wallet
	w.charge_fine(w.balance_paise + 700)
	stage.hud.open_phone(stage.hud.phone.earnings)
	var page := stage.hud.phone.earnings
	check(page.dues.visible and page.dues.text.contains("₹7.00"), "what is left to pay")
	equal(PhoneEarnings.entries(stage.rides)[0].title, "Traffic memo no. 1", "fine line")
	w.post(1400, "gift")
	page.refresh()
	check(not page.dues.visible, "paid")
	equal(PhoneEarnings.entries(stage.rides)[0].title, "Old memo cleared", "dues line")
