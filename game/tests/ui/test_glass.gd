extends UiTestCase
## The glass over the road: free upper picture, views, lamps, looking round, sizes for phones and tablets.

## The part of the picture where the road, its signals and people are: nothing of ours may stand in it while driving.
func test_road_window_is_free_on_every_screen() -> void:
	for s: Array in [[Vector2i(1600, 720), 1.0], [Vector2i(1600, 800), 1.0], [Vector2i(1600, 900), 1.0], [Vector2i(1600, 1000), 0.8], [Vector2i(1600, 1200), 0.78], [Vector2i(1780, 720), 1.0]]:
		for lefty in [false, true]:
			for steering in [UiSettings.STEER_WHEEL, UiSettings.STEER_BUTTONS, UiSettings.STEER_TILT]:
				var v := SubViewport.new(); v.size = s[0]; add_child(v); UiKit.zoom_override = s[1]
				var hud := (load("res://ui/hud.tscn") as PackedScene).instantiate() as Hud
				hud.settings = UiSettings.new(); hud.settings.path = "user://test_glass.cfg"; hud.settings._values.language = "en"; hud.settings._values.left_handed = lefty; hud.settings._values.steering = steering
				v.add_child(hud); hud.controls.set_active(true); hud.layout()
				var size := Vector2(s[0]); var what := "%s %s steering %d" % [s[0], "left" if lefty else "right", steering]
				var window := Rect2(size.x * 0.20, size.y * 0.165, size.x * 0.60, size.y * 0.40)
				var parts := {}
				for c: Control in [hud.turn_card, hud.signal_chip, hud.minimap, hud.meter, hud.pause_button, hud.camera_button, hud.phone_button]: parts[str(c.get_script().resource_path.get_file(), parts.size())] = Rect2(c.position * float(s[1]), c.size * float(s[1]))
				for z: String in hud.controls.zones(): var r: Rect2 = hud.controls.zones()[z]; parts[z] = Rect2(r.position * float(s[1]), r.size * float(s[1]))
				var sum := 0.0
				for k: String in parts:
					var r: Rect2 = parts[k]; sum += r.get_area()
					check(not r.intersects(window), "%s: %s stands in the road window: %s" % [what, k, r])
					check(Rect2(Vector2.ZERO, size).encloses(r), "%s: %s leaves the screen: %s" % [what, k, r])
					for o: String in parts: if k < o: check(not r.grow(-0.5).intersects(parts[o]), "%s: %s overlaps %s" % [what, k, o])
				if lefty == false and steering == 0: print("      %s: glass over %.0f %% of the picture" % [s[0], sum / size.x / size.y * 100.0])
				check(sum / size.x / size.y < 0.30, "%s: too much glass" % what)
				v.queue_free(); await frames(1)
	UiKit.zoom_override = 0.0; UiKit.zoom = 1.0

func test_views_by_tap_and_by_picker() -> void:
	await open("pickup")
	var cam := ChaseCamera.new(); stage.add_child(cam); cam.make_current(); var told: Array = []
	stage.hud.camera_changed.connect(func(m: int) -> void: told.append(m))
	for i in ChaseCamera.ORDER.size(): tap(stage.hud.camera_button); await frames(1)
	equal(told, [ChaseCamera.WIDE, ChaseCamera.FIRST_PERSON, ChaseCamera.COCKPIT, ChaseCamera.BONNET, ChaseCamera.CINEMATIC, ChaseCamera.FREE, ChaseCamera.CHASE], "a tap goes through all seven")
	check(stage.hud.picker.visible and not stage.hud.picker._row.visible, "only the name is shown")
	var at := stage.hud.camera_button.get_global_rect().get_center()
	told.clear(); finger(0, at, true); await get_tree().create_timer(0.5).timeout; await frames(3)
	check(stage.hud.picker._row.visible, "holding opens the row"); finger(0, at, false); equal(told, [], "and is not a tap as well")
	var screen := get_viewport().get_visible_rect()
	for m: int in stage.hud.picker.buttons: check(screen.encloses((stage.hud.picker.buttons[m] as Control).get_global_rect()), "view %d is on the screen" % m)
	tap(stage.hud.picker.buttons[ChaseCamera.BONNET]); equal([cam.mode, told], [ChaseCamera.BONNET, [ChaseCamera.BONNET]], "picked")
	await get_tree().create_timer(CameraPicker.STAY_S + 0.4).timeout; await frames(2); check(not stage.hud.picker.visible, "goes by itself")

func test_finger_on_the_road_looks_round_and_does_not_drive() -> void:
	await open("pickup")
	var cam := ChaseCamera.new(); stage.add_child(cam); cam.mode = ChaseCamera.FREE; cam.make_current()
	var d := stage.hud.driver_input; var road := Vector2(800, 260)
	finger(3, road, true); slide(3, road, road + Vector2(144, 36)); await frames(1)
	near(cam._look.x, 144.0 / get_viewport().get_visible_rect().size.y * ChaseCamera.LOOK_RATE, 0.5, "turned right"); check(cam._look.y > 1.0, "and up over the roof")
	equal([d.steer, d.throttle, d.brake], [0.0, 0.0, 0.0], "no driving")
	finger(1, zone("throttle"), true); equal(d.throttle, 1.0, "the other thumb still drives"); finger(1, zone("throttle"), false)
	finger(4, Vector2(500, 300), true); var was := cam.zoom; slide(4, Vector2(500, 300), Vector2(700, 290)); check(cam.zoom > was, "fingers together: further away, %.2f" % cam.zoom)
	finger(3, road, false); finger(4, road, false); near(stage.cfg.value("camera_distance"), snappedf(cam.zoom, 0.01), 0.011, "the distance is kept")

func test_lamp_switch() -> void:
	await open("pickup")
	var c := stage.hud.controls; var d := c.driver_input
	c.auto_lights(false); check(not d.headlight, "day"); c.auto_lights(true); check(d.headlight, "by itself at dusk")
	finger(0, zone("lights"), true); finger(0, zone("lights"), false); check(not d.headlight, "switched off by hand")
	c.auto_lights(true); check(not d.headlight, "and stays off"); c.auto_lights(false); c.auto_lights(true); check(d.headlight, "until the next evening")

func test_instrument() -> void:
	await open("driving")
	var m := stage.hud.meter
	m.show_limit(40); m.show_speed(41.0); check(not m.too_fast(), "a little over is not shouted at"); m.show_speed(52.0); check(m.too_fast(), "52 at 40")
	var drawn := [0]; m.draw.connect(func() -> void: drawn[0] += 1); m._number.draw.connect(func() -> void: drawn[0] += 1)
	stage.hud.set_process(false)
	await frames(3); drawn[0] = 0
	for i in 20: m.show_speed(52.1); m.show_limit(40); m.show_fuel(0.8); await frames(1)
	check(drawn[0] <= 1, "nothing is drawn again while nothing changes: %d" % drawn[0]); stage.hud.set_process(true)

func test_chip_and_words_in_all_languages() -> void:
	for lang: String in UiText.LANGUAGES:
		await open("driving", lang)
		for m: int in ChaseCamera.ORDER:
			stage.hud.picker.show_name(m); await frames(1); var words := stage.hud.picker._name.tr(stage.hud.picker._name.text)
			check(not words.begins_with("ui_") and words != "", "%s has no name for view %d" % [lang, m])
		var chip := stage.hud.signal_chip
		chip.show_ahead({"light": 2, "light_m": 44.0, "light_s": 7.2}); check(chip.visible, "44 m away"); equal([chip.light, chip._left, chip._metres], [2, 8, 40], "red, 8 s, 40 m")
		chip.show_ahead({"light": 2, "light_m": 130.0, "light_s": 7.2}); check(not chip.visible, "too far"); chip.show_ahead({"light": -1}); check(not chip.visible, "no signal")

func test_tablet_draws_smaller_keys() -> void:
	near(UiKit.hud_zoom(get_viewport()), 1.0, 0.001, "nothing changes at a desk"); near(UiKit.hud_zoom(get_viewport(), 0.8), 0.8, 0.001, "the player's own size")
	await open("pickup"); stage.cfg.put("hud_size", 0.8); await frames(2)
	var at := zone("throttle") * UiKit.zoom; finger(0, at, true); equal(stage.hud.driver_input.throttle, 1.0, "the smaller pedal is found under the finger"); finger(0, at, false); stage.cfg.put("hud_size", 1.0)
