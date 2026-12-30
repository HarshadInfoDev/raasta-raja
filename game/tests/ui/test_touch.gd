extends UiTestCase
## Touches must reach driver_input in the same frame: these checks never wait before looking.

func test_pedals_answer_at_once() -> void:
	await open("pickup_buttons")
	var d := stage.hud.driver_input
	equal(stage.car.input, d, "vehicle reads the HUD input")
	finger(0, zone("throttle"), true)
	equal(d.throttle, 1.0, "throttle on touch")
	finger(0, zone("throttle"), false)
	equal(d.throttle, 0.0, "throttle on release")
	finger(0, zone("brake"), true)
	equal(d.brake, 1.0, "brake on touch")
	finger(0, zone("brake"), false)
	equal(d.brake, 0.0, "brake on release")

func test_steer_while_throttle_and_horn() -> void:
	await open("pickup_buttons")
	var d := stage.hud.driver_input
	var heard: Array[bool] = []
	var listen := func(on: bool) -> void: heard.append(on)
	Bus.horn_pressed.connect(listen)
	finger(0, zone("steer_right"), true)
	check(d.steer > 0.2, "steer starts in the same frame, got %s" % d.steer)
	finger(1, zone("throttle"), true)
	finger(2, zone("horn"), true)
	check(d.steer > 0.2 and d.throttle == 1.0 and d.horn, "three fingers at once")
	await ticks(20)
	near(d.steer, 1.0, 0.01, "full steer after a third of a second")
	finger(1, zone("throttle"), false)
	check(d.throttle == 0.0 and d.steer > 0.9 and d.horn, "lifting one finger leaves the others alone")
	finger(2, zone("horn"), false)
	finger(0, zone("steer_right"), false)
	await ticks(20)
	near(d.steer, 0.0, 0.01, "steering returns to centre")
	equal(heard, [true, false], "horn told the Bus once each way")
	Bus.horn_pressed.disconnect(listen)

func test_wheel_turns_and_multitouch() -> void:
	await open("pickup")
	var d := stage.hud.driver_input
	var c := zone("steer")
	var a := c + Vector2(0, -100)
	finger(3, a, true)
	finger(4, zone("throttle"), true)
	var b := c + Vector2(0, -100).rotated(deg_to_rad(47.5))
	slide(3, a, b)
	near(d.steer, 0.5, 0.02, "47.5 degrees is half lock")
	equal(d.throttle, 1.0, "throttle under the other thumb")
	slide(3, b, c + Vector2(0, -100).rotated(deg_to_rad(-80)))
	check(d.steer < -0.7, "turned left, got %s" % d.steer)
	finger(3, a, false)
	near(d.steer, 0.0, 0.001, "wheel released")
	finger(4, zone("throttle"), false)

func test_thumb_slides_between_pedals() -> void:
	await open("pickup")
	var d := stage.hud.driver_input
	finger(0, zone("throttle"), true)
	slide(0, zone("throttle"), zone("brake"))
	check(d.brake == 1.0 and d.throttle == 0.0, "sliding onto the brake swaps the pedals")
	finger(0, zone("brake"), false)
	equal(d.brake, 0.0, "released")

func test_indicator_toggles_and_cancels_after_turn() -> void:
	await open("pickup_buttons")
	var d := stage.hud.driver_input
	d.indicator = 0
	finger(0, zone("ind_left"), true)
	finger(0, zone("ind_left"), false)
	equal(d.indicator, -1, "left on")
	finger(1, zone("ind_right"), true)
	finger(1, zone("ind_right"), false)
	equal(d.indicator, 1, "right replaces left")
	finger(0, zone("steer_right"), true)
	await ticks(20)
	equal(d.indicator, 1, "stays on during the turn")
	finger(0, zone("steer_right"), false)
	await ticks(20)
	equal(d.indicator, 0, "cancels after the turn")

func test_tilt() -> void:
	await open("pickup")
	var t := stage.hud.controls
	stage.cfg._values.steering = UiSettings.STEER_TILT
	t.layout()
	var g := [Vector3(0, -9.8, 0)]
	t.gravity_source = func() -> Vector3: return g[0]
	await ticks(2)
	near(t.driver_input.steer, 0.0, 0.001, "level phone")
	g[0] = Vector3(sin(deg_to_rad(15)), -cos(deg_to_rad(15)), 0) * 9.8
	await ticks(2)
	near(t.driver_input.steer, 0.5, 0.01, "half of the tilt range to the right")
	g[0].x = -g[0].x
	await ticks(2)
	near(t.driver_input.steer, -0.5, 0.01, "same to the left")

## Rebuilding the pads on every movement of the handlebar would waste the frame on a phone.
func test_steering_turns_the_bar_without_drawing_the_pads_again() -> void:
	await open("pickup")
	var t := stage.hud.controls
	stage.hud.driver_input.indicator = 0
	var at := zone("steer") + Vector2(0, -100)
	finger(0, at, true)
	await frames(3)
	var drawn := [0]
	t.draw.connect(func() -> void: drawn[0] += 1)
	for i in 12:
		var to := zone("steer") + Vector2(0, -100).rotated(deg_to_rad(4.0 * (i + 1)))
		slide(0, at, to)
		at = to
		await frames(1)
	near(rad_to_deg(t._bar.rotation), 48.0, 0.5, "bar follows the finger")
	equal(drawn[0], 0, "pads drawn while steering")
	finger(1, zone("horn"), true)
	await frames(20)
	check(drawn[0] >= 2 and drawn[0] <= 8, "a key goes down in a few frames, not for ever: %d" % drawn[0])
	drawn[0] = 0
	await frames(20)
	equal(drawn[0], 0, "and then rests")
	finger(1, zone("horn"), false)
	finger(0, at, false)

func test_keyboard() -> void:
	await open("pickup")
	var d := stage.hud.driver_input
	for on: bool in [true, false]:
		for k: Key in [KEY_W, KEY_D]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			e.pressed = on
			Input.parse_input_event(e)
		Input.flush_buffered_events()
		if on: check(d.throttle == 1.0 and d.steer > 0.2, "W and D drive")
		else: equal(d.throttle, 0.0, "keys released")

func test_focus_loss_drops_everything() -> void:
	await open("pickup")
	var d := stage.hud.driver_input
	finger(0, zone("throttle"), true)
	stage.hud.controls.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	equal(d.throttle, 0.0, "a phone call must not leave the throttle open")
	finger(0, zone("throttle"), false)

func test_targets_are_big_enough_safe_and_apart() -> void:
	for id in ["pickup", "pickup_buttons", "lefty", "notch"]:
		await open(id)
		var hud := stage.hud
		var m := UiKit.safe_margins(get_viewport())
		var area := Rect2(m.x, m.y, 0, 0).expand(get_viewport().get_visible_rect().size - Vector2(m.z, m.w))
		var rects: Dictionary = hud.controls.zones().duplicate()
		for b in [hud.pause_button, hud.camera_button, hud.phone_button]: rects["button %d" % rects.size()] = b.get_global_rect()
		rects["minimap"] = hud.minimap.get_global_rect()
		rects["turn"] = hud.turn_card.get_global_rect()
		rects["meter"] = hud.meter.get_global_rect()
		for a: String in rects:
			var r: Rect2 = rects[a]
			if not a in ["turn", "meter", "minimap"]: check(r.size.x >= UiKit.TOUCH_MIN and r.size.y >= UiKit.TOUCH_MIN, "%s %s is under 48 dp: %s" % [id, a, r.size])
			check(area.grow(0.5).encloses(r), "%s %s leaves the safe area: %s" % [id, a, r])
			for b: String in rects:
				if a < b: check(not r.intersects(rects[b]), "%s: %s overlaps %s" % [id, a, b])

func test_left_handed_moves_steering_to_the_right() -> void:
	await open("pickup_buttons")
	check(zone("steer_left").x < 800.0 and zone("throttle").x > 800.0, "default sides")
	stage.cfg.put("left_handed", true)
	check(zone("steer_left").x > 800.0 and zone("throttle").x < 800.0, "swapped sides")
	check(zone("steer_left").x < zone("steer_right").x, "left arrow is still on the left")
	check(zone("ind_left").x < zone("ind_right").x, "left indicator is still on the left")
	stage.cfg.put("left_handed", false)
