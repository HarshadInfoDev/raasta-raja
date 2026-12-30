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
		p.otp.typed, p.rating.given, p.rating.bill.visible, p.settings_view.page, p.settings_view.get_child_count(), hud.pause_menu.settings_view.page, p.trip.keep.visible,
		p.home._stop_after, p.garage.page, [p.garage.garage.mine.fuel, p.garage.garage.mine.wear, p.garage.garage.mine.levels, p.garage.garage.mine.paint] if p.garage.garage != null else [], cam.get("mode"), hud.driver_input.indicator, _left])

var _left := 0

## Taps every visible button on every screen and demands that something changes.
func test_every_button_does_something() -> void:
	var seen := 0
	for id: String in Preview.SCREENS:
		if id.begins_with("title") or id in ["loading", "pickup_buttons", "lefty", "notch", "otp_right", "otp_wrong"]: continue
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

## Height between the band and the tabs on a 720 unit high screen, the lowest there is. The test window may be higher.
const PAGE_ROOM := 720.0 - 48.0 - 96.0 - 114.0 - 16.0

func test_garage_pages_fit_and_sell() -> void:
	for lang: String in UiText.LANGUAGES:
		for id in ["garage_care", "garage_upgrades", "garage_paint"]:
			await open(id, lang)
			var p := stage.hud.phone
			check(p.garage.get_combined_minimum_size().y <= PAGE_ROOM, "%s in %s is %.0f high" % [id, lang, p.garage.get_combined_minimum_size().y])
			check(not p.garage.note.text.contains("{"), "note is filled in")
	await open("garage_care")
	var g := stage.hud.phone.garage
	var had := stage.rides.wallet.balance_paise
	var price := g.garage.fuel_price()
	tap(g.fuel_button)
	equal(stage.rides.wallet.balance_paise, had - price, "fuel is paid for")
	check(g.fuel_button.disabled, "a full tank is not sold twice")
	var items := PhoneEarnings.entries(stage.rides)
	equal(items[0].title, "Fuel", "and the wallet says what it was for")

func test_first_ride_is_explained_step_by_step() -> void:
	await open("first_go")
	var hud := stage.hud
	var f := hud.first_steps
	equal(f.hint, "go", "first the pedal")
	check(f.visible, "and it is seen")
	var shown := [f.label.text]
	stage.car.speed_mps = 5.0
	await frames(2)
	equal(f.hint, "steer", "then the wheel")
	hud.driver_input.steer = 0.6
	await frames(2)
	equal(f.hint, "stop", "then the brake")
	stage.car.speed_mps = 0.0
	await frames(2)
	equal(f.hint, "horn", "then the horn")
	hud.driver_input.horn = true
	await frames(2)
	hud.driver_input.horn = false
	equal(f.hint, "free", "and waiting")
	shown.append(f.label.text)
	check(shown[0] != shown[1], "other words")
	stage.rides.tick(10.0)
	await frames(2)
	check(not f.visible, "quiet while an offer is there")
	stage.rides.accept()
	await frames(2)
	equal(f.hint, "pickup", "on the way")
	stage.car.global_position = stage.rides.ride.passenger_stop().position
	stage.rides.tick(0.1)
	if stage.rides.state == RideManager.State.TO_PICKUP: stage.rides.tick(0.1)
	stage.rides.tick(6.0)
	await frames(2)
	equal([f.hint, f.visible], ["otp", true], "the code, although the phone is open")
	check(not f.get_global_rect().intersects(Rect2(hud.phone.position, hud.phone.size)), "beside the phone")
	stage.rides.submit_otp(stage.rides.ride.otp)
	stage.rides.boarding_finished()
	await frames(50)
	equal(f.hint, "drive", "rules of the road")
	stage.car.global_position = stage.rides.ride.drop.position
	stage.rides.tick(0.1)
	stage.rides.tick(4.0)
	stage.rides.collect_payment()
	stage.rides.finish_rating(5)
	hud.close_phone()
	await frames(3)
	equal(f.hint, "bye", "well done")
	f._bye = 0.001
	await frames(3)
	check(hud.first_steps == null, "gone")
	equal(stage.cfg.value("first_steps"), false, "and never again")
	hud.teach()
	check(hud.first_steps == null, "not even when asked")

func test_home_with_a_level_fits() -> void:
	for lang: String in UiText.LANGUAGES:
		await open("home_on", lang)
		var p := stage.hud.phone
		check(p.home.level_label.visible and not p.home.level_label.text.contains("{"), "level is shown: " + p.home.level_label.text)
		check(p.home.get_combined_minimum_size().y <= PAGE_ROOM, "home in %s is %.0f high" % [lang, p.home.get_combined_minimum_size().y])
		await open("offer_wish", lang)
		var w := stage.hud.offer.wish
		check(w.visible and w.size.x <= stage.hud.offer.size.x + 40.0, "%s: the wish is %.0f wide" % [lang, w.size.x])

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
	tap(t.city_buttons["sabarpur"])
	equal(stage.cfg.value("city"), "sabarpur", "city chosen and stored")
	tap(t.city_buttons["ahmedabad"])
	tap(t.vehicle_buttons["bike"])
	equal([t.vehicle, stage.cfg.value("vehicle")], ["bike", "bike"], "bike chosen and stored")
	tap(t.vehicle_buttons["auto"])
	equal(t.vehicle, "auto", "and back")
	for lang: String in UiText.LANGUAGES:
		stage.cfg.put("language", lang)
		await frames(2)
		check(not t._row.get_global_rect().intersects(Rect2(t._emblem.position, t._emblem.size)), "title row runs into the logo in " + lang)
		check(not Rect2(t._words.position, t._words.size).grow(4.0).intersects(Rect2(t._emblem.position, t._emblem.size)), "the tagline runs into the logo in " + lang)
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

func test_bus_toast() -> void:
	await open("drive_online")
	Bus.toast.emit("ui_away", {"d": "5 km"})
	equal(stage.hud.notices.toast_label.text, "5 km away", "toast text with its arguments")

## Nothing may stick out of the phone or run over the tab bar, in any language.
func test_pages_fit_in_every_language() -> void:
	for lang: String in UiText.LANGUAGES:
		for id in ["home_off", "home_on", "trip", "trip_cancel", "otp", "pay_qr", "pay_cash", "bill", "stars", "earnings", "goals", "set_controls", "set_sound", "set_graphics", "set_language", "set_memes"]:
			await open(id, lang)
			var p := stage.hud.phone
			var limit := (p.tabs.get_global_rect().position.y if p.tabs.visible else p.get_global_rect().end.y - 8.0) + 0.5
			var need := p.current.get_combined_minimum_size()
			check(p.current.get_global_rect().end.y <= limit, "%s %s runs %d units over" % [id, lang, p.current.get_global_rect().end.y - limit])
			check(need.x <= PhonePanel.WIDTH - 60.0 + 0.5, "%s %s is %d wide" % [id, lang, need.x])

## The name everywhere the player reads it, and the loading page in every language on phone and tablet.
func test_brand() -> void:
	equal(ProjectSettings.get_setting("application/config/name"), "RideWala", "name of the application")
	check(not FileAccess.get_file_as_string("res://ui/strings.csv").to_lower().contains("bhopu"), "the old name is gone")          # ભોંપુ stays as the word for a horn
	for lang: String in UiText.LANGUAGES:
		TranslationServer.set_locale(lang)
		for c: Dictionary in Cities.list():
			for pick in LoadingScreen.TIPS:
				var l := LoadingScreen.new(Cities.title(c.id, lang), pick); add_child(l); await frames(1)
				check(l._what.text.contains(Cities.title(c.id, lang)), "names the city that is opened: " + l._what.text)
				check(l._tip.get_minimum_size().x < l.size.x - 60.0 and not l.tr(l._tip.text).begins_with("ui_"), "%s tip %d fits" % [lang, pick])
				l.queue_free()
	TranslationServer.set_locale("en")
