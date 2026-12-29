extends UiTestCase
## One ride through the real RideManager, driven only by taps.

func test_whole_ride_shows_the_right_screens() -> void:
	await open("home_off")
	var hud := stage.hud
	var ph := hud.phone
	var r := stage.rides
	var S := RideManager.State
	check(ph.visible and ph.current == ph.home, "offline opens Home")
	check(not hud.controls.active, "pedals are off behind the phone")
	tap(ph.home.toggle)
	equal(r.state, S.ONLINE, "Go online")
	check(not ph.visible and hud.controls.active, "going online clears the road")
	r.tick(10.0)
	equal(r.state, S.OFFERED, "an offer comes")
	await frames(16)
	check(hud.offer.visible and hud.controls.active, "offer card, still able to drive")
	r.tick(5.0)
	await frames(1)
	near(hud.offer.ring.left, 10.0, 0.1, "ring counts down")
	# accept with a second finger while the first one steers
	finger(0, zone("steer"), true)
	tap(hud.offer.accept, 1)
	equal(r.state, S.TO_PICKUP, "accepted by the other hand")
	finger(0, zone("steer"), false)
	check(not hud.offer.visible and not ph.visible, "road is clear on the way to the pickup")
	await frames(3)
	check(hud.minimap.visible and hud.guide.route.size() >= 2, "route is on the map")
	check(hud.turn_card.turn != "none" and hud.turn_card.distance_label.text != "", "turn card shows a turn")
	check(hud.meter.fare.text().to_int() == r.ride.fare_estimate_paise, "meter shows the estimate")
	stage.car.global_position = r.ride.passenger_stop().position
	r.tick(0.1)
	if r.state == S.TO_PICKUP: r.tick(0.1)
	equal(r.state, S.WAITING, "at the pickup")
	r.tick(6.0)
	equal(r.state, S.OTP, "passenger is here")
	await frames(16)
	check(ph.current == ph.otp and ph.modal and not ph.tabs.visible, "keypad is up and has no way to get lost")
	check(hud.notices.chat_box.visible and hud.notices.chat_label.text.contains(r.ride.otp), "the passenger's line has the code")
	await frames(400)
	check(hud.notices.chat_box.visible, "and it stays while the keypad is open")
	var wrong := "0000" if r.ride.otp != "0000" else "1111"
	for d in wrong: tap(ph.otp.keys[d])
	equal(ph.otp.look, PhoneOtp.Look.WRONG, "wrong code is shown as wrong")
	equal(r.state, S.OTP, "wrong code does not end the ride")
	await frames(70)
	equal(ph.otp.typed, "", "wrong code clears itself")
	tap(ph.otp.keys["7"])
	tap(ph.otp.keys["erase"])
	equal(ph.otp.typed, "", "erase works")
	for d in r.ride.otp: tap(ph.otp.keys[d])
	equal(r.state, S.BOARDING, "right code")
	check(ph.visible and ph.otp.look == PhoneOtp.Look.RIGHT, "green code stays for a moment")
	await frames(40)
	check(not ph.visible, "then the phone closes")
	r.boarding_finished()
	equal(r.state, S.DRIVING, "driving")
	await frames(16)
	tap(hud.phone_button)
	check(ph.current == ph.trip and (ph.tab_buttons[ph.trip] as Control).visible, "phone opens on the trip")
	stage.car.speed_mps = 6.0
	await ticks(2)
	check(hud.driver_input.brake > 0.0, "vehicle is braked while the phone hides the pedals")
	stage.car.speed_mps = 0.1
	await ticks(2)
	equal(hud.driver_input.brake, 0.0, "and never pushed into reverse")
	await frames(14)
	tap(ph.close)
	check(not ph.visible, "phone closes")
	stage.car.speed_mps = 0.0
	stage.car.global_position = r.ride.drop.position
	r.tick(0.1)
	equal(r.state, S.ARRIVED, "arrived")
	r.tick(3.1)
	await frames(16)
	check(ph.current == ph.payment and ph.modal, "payment page")
	equal(ph.payment.amount.text().to_int(), r.ride.fare.total_due_paise(), "amount on the drums")
	equal(ph.payment.pattern.visible, r.ride.payment_mode == Ride.CHUKAVI_QR, "pattern only for ChukaviQR")
	var earned := r.ride.fare.player_paise
	tap(ph.payment.done)
	equal(r.state, S.RATING, "paid")
	equal(r.wallet.balance_paise, earned, "wallet got the money")
	check(ph.current == ph.rating and ph.rating.bill.visible, "bill first")
	await frames(3)
	tap(ph.rating.next)
	await frames(3)
	check(ph.rating.stars_page.visible and is_equal_approx(ph.rating.theirs.stars, r.ride.driver_rating), "stars from the passenger")
	var row := ph.rating.mine.get_global_rect()
	finger(0, row.position + Vector2(row.size.x * 0.7, row.size.y * 0.5), true)
	finger(0, row.position + Vector2(row.size.x * 0.7, row.size.y * 0.5), false)
	equal(ph.rating.given, 4, "fourth star")
	tap(ph.rating.finish)
	equal(r.state, S.ONLINE, "ready for the next ride")
	equal(r.history[-1].stars_given, 4, "stars were passed on")
	check(not ph.visible, "road is clear again")

func test_missed_and_cancelled() -> void:
	await open("offer")
	tap(stage.hud.offer.decline)
	equal(stage.rides.state, RideManager.State.ONLINE, "declined")
	await open("offer")
	stage.rides.tick(20.0)
	check(not stage.hud.offer.visible and stage.hud.notices.toast_box.visible, "a missed offer says so")
	await open("trip")
	tap(stage.hud.phone.trip.cancel)
	equal(stage.rides.state, RideManager.State.DRIVING, "first tap only asks")
	await frames(3)
	tap(stage.hud.phone.trip.cancel)
	equal(stage.rides.state, RideManager.State.ONLINE, "second tap cancels")

func _signature() -> String:
	var hud := stage.hud
	var p := hud.phone
	var cam := get_viewport().get_camera_3d()
	return str([stage.rides.state, p.visible, p.current.get_index() if p.current != null else -1, stage.cfg._values, get_tree().paused,
		p.otp.typed, p.rating.given, p.rating.bill.visible, p.settings_view.page, hud.pause_menu.settings_view.page, p.trip.keep.visible,
		p.home._stop_after, cam.get("mode"), hud.driver_input.indicator, _left])

var _left := 0

## Taps every visible button on every screen and demands that something changes.
func test_every_button_does_something() -> void:
	var seen := 0
	for id: String in Preview.SCREENS:
		if id.begins_with("title") or id in ["pickup_buttons", "lefty", "notch", "otp_right", "otp_wrong", "memo_lefty", "earnings_memo"]: continue
		await open(id)
		var count := buttons(stage.hud).size()
		for i in count:
			await open(id)
			_left = 0
			stage.hud.exit_to_title.connect(func() -> void: _left += 1)
			_give_camera_a_mode()
			var all := buttons(stage.hud)
			var b := all[i]
			if get_tree().paused and not stage.hud.pause_menu.is_ancestor_of(b): continue
			var chosen_already: bool = b.theme_type_variation == "PickedButton" and (b.has_meta("value") or not b.icon == UiKit.icon("check"))
			if chosen_already or b == stage.hud.phone.otp.keys.get("erase") and stage.hud.phone.otp.typed == "": continue
			var before := _signature()
			tap(b)
			await frames(1)
			seen += 1
			check(_signature() != before, "%s: button %d '%s' %s did nothing" % [id, i, b.text, b.icon.resource_path.get_file() if b.icon else ""])
	check(seen > 80, "only %d buttons were tried" % seen)

func _give_camera_a_mode() -> void:
	var cam := get_viewport().get_camera_3d()
	var s := GDScript.new()
	s.source_code = "extends Camera3D\nvar mode: int = 0\nvar shake_enabled: bool = true\n"
	s.reload()
	var keep := cam.global_transform
	cam.set_script(s)
	cam.global_transform = keep

func test_title() -> void:
	await open("title")
	var t := stage.get_child(-1) as TitleScreen
	var played := [0]
	t.play_pressed.connect(func() -> void: played[0] += 1)
	tap(t.play)
	equal(played[0], 1, "play emits play_pressed")
	equal(t.play.text, "ui_play", "new game wording")
	t.resume_available = true
	equal(t.play.text, "ui_continue", "saved game wording")
	tap(t.language_buttons["gu"])
	equal(TranslationServer.get_locale(), "gu", "language changes on the first screen")
	equal(t.vehicle, "auto", "auto-rickshaw by default")
	tap(t.vehicle_buttons["bike"])
	equal([t.vehicle, stage.cfg.value("vehicle")], ["bike", "bike"], "bike chosen and stored")
	tap(t.vehicle_buttons["car"])
	equal(t.vehicle, "car", "car chosen")
	tap(t.vehicle_buttons["auto"])
	equal(t.vehicle, "auto", "and back")
	for lang: String in UiText.LANGUAGES:
		stage.cfg.put("language", lang)
		await frames(2)
		check(t._row.get_global_rect().end.x < t._emblem.position.x + 40.0, "title row runs into the emblem in " + lang)
	tap(t._emblem)
	check(t._horn.playing, "the horn honks when touched")
	tap(t.settings_button)
	check(t.settings_panel.visible, "settings open")
	await frames(2)
	tap(t.close)
	check(not t.settings_panel.visible, "settings close")

func test_camera_button_and_shake_setting() -> void:
	await open("pickup")
	_give_camera_a_mode()
	var cam := get_viewport().get_camera_3d()
	tap(stage.hud.camera_button)
	equal(cam.get("mode"), 1, "first person")
	tap(stage.hud.camera_button)
	equal(cam.get("mode"), 0, "back to chase")
	stage.cfg.put("camera_shake", false)
	equal(cam.get("shake_enabled"), false, "shake setting reaches the camera")
	near(stage.world.graph.last_heading.z, -1.0, 0.01, "route is asked for with the heading")

func test_back_key() -> void:
	await open("trip")
	stage.hud.go_back()
	check(not stage.hud.phone.visible, "back closes the phone")
	stage.hud.go_back()
	check(get_tree().paused and stage.hud.pause_menu.visible, "back pauses")
	stage.hud.go_back()
	check(not get_tree().paused, "back resumes")
	await open("pay_cash")
	stage.hud.go_back()
	check(get_tree().paused and stage.rides.state == RideManager.State.PAYMENT, "back never skips payment")

func test_memo_slip_leaves_road_and_controls_alone() -> void:
	for id in ["memo", "memo_lefty", "memo_phone"]:
		for lang: String in UiText.LANGUAGES:
			await open(id, lang)
			var hud := stage.hud
			var slip := hud.memo_slip.get_global_rect()
			check(hud.memo_slip.visible and hud.memo_slip._joke.get_line_count() <= hud.memo_slip._joke.get_visible_line_count(), "%s %s slip is up and its joke fits" % [id, lang])
			var area := get_viewport().get_visible_rect()
			check(area.encloses(slip), "%s slip is on the screen: %s" % [id, slip])
			check(not slip.intersects(Rect2(area.size.x * 0.3, area.size.y * 0.35, area.size.x * 0.4, area.size.y * 0.65)), id + " slip covers the road")
			var others: Array = [hud.pause_button, hud.minimap, hud.turn_card, hud.meter]
			if hud.phone.visible: others.append(hud.phone)
			else: for z: String in hud.controls.zones(): check(not slip.intersects(hud.controls.zones()[z]), "%s slip covers %s" % [id, z])
			for c: Control in others:
				if c.is_visible_in_tree(): check(not slip.intersects(c.get_global_rect()), "%s slip covers %s" % [id, c.get_class()])
	await open("memo")
	finger(0, zone("throttle"), true)
	equal(stage.hud.driver_input.throttle, 1.0, "still driving under a memo")
	finger(0, zone("throttle"), false)
	var second := UiMockMemo.new()
	second.number = 8
	stage.hud.show_memo(second)
	check(stage.hud.memo_slip._number.text.contains("7"), "the second memo waits")
	await frames(230)
	check(stage.hud.memo_slip._number.text.contains("8"), "then it is shown")
	await frames(260)
	check(not stage.hud.memo_slip.visible, "and the last one leaves by itself")

func test_driver_bubble() -> void:
	await open("memo", "gu")
	var b := stage.hud.bubble
	equal(b.label.text, "બ્રેક મને કહ્યા વગર રજા પર ઊતરી ગઈ!", "the driver's line")
	var r := b.get_global_rect()
	for z: String in stage.hud.controls.zones(): check(not r.intersects(stage.hud.controls.zones()[z]), "bubble covers " + z)
	check(r.encloses(b.label.get_global_rect()) and b.label.get_visible_line_count() == b.label.get_line_count(), "text is inside the bubble: %s in %s" % [b.label.get_global_rect(), r])
	await frames(400)
	check(not b.visible, "bubble goes away")

func test_memos_and_dues_in_earnings() -> void:
	await open("earnings_memo")
	var items := PhoneEarnings.entries(stage.rides)
	equal([items[0].title, items[0].amount, items[0].fine], ["Memo dues paid", -2000, true], "dues line")
	equal([items[1].title, items[1].amount, items[1].fine], ["e-Memo", -5000, true], "memo line")
	check(items.size() == 5 and not items[2].fine, "rides are still there")

func test_bus_toast() -> void:
	await open("drive_online")
	Bus.toast.emit("ui_away", {"d": "5 km"})
	equal(stage.hud.notices.toast_label.text, "5 km away", "toast text with its arguments")

## Nothing may stick out of the phone or run over the tab bar, in any language.
func test_pages_fit_in_every_language() -> void:
	for lang: String in UiText.LANGUAGES:
		for id in ["home_off", "home_on", "trip", "trip_cancel", "otp", "pay_qr", "pay_cash", "bill", "stars", "earnings", "earnings_memo", "set_controls", "set_sound", "set_graphics", "set_language"]:
			await open(id, lang)
			var p := stage.hud.phone
			var limit := (p.tabs.get_global_rect().position.y if p.tabs.visible else p.get_global_rect().end.y - 8.0) + 0.5
			var need := p.current.get_combined_minimum_size()
			check(p.current.get_global_rect().end.y <= limit, "%s %s runs %d units over" % [id, lang, p.current.get_global_rect().end.y - limit])
			check(need.x <= PhonePanel.WIDTH - 60.0 + 0.5, "%s %s is %d wide" % [id, lang, need.x])
