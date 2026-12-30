extends TestCase
func _feed(g: QualityGovernor, fps: float, seconds: float) -> void:
	for i in int(fps * seconds): g.feed(1.0 / fps)
func test_fast_phone_keeps_everything() -> void:
	var g := QualityGovernor.new(); _feed(g, 60.0, 60.0)
	equal(g.step, 0, "step"); check(g.reflections_on(2) and g.motion_blur_on(2) and g.volumetrics_on(2), "all on"); g.free()
func test_phone_just_short_of_60_loses_only_extras() -> void:
	var g := QualityGovernor.new(); var seen: Array = []; g.step_changed.connect(func(s: int) -> void: seen.append([s, g.steady]))
	_feed(g, 48.0, 15.0)
	equal(seen, [[1, false]], "first step"); check(not g.reflections_on(2) and g.motion_blur_on(2), "only reflections off")
	_feed(g, 48.0, 8.5); equal(seen, [[1, false], [2, false], [3, false]], "one at a time")
	check(g.fine_surfaces_on(1) and g.msaa_on(1) and g.level(2) == 2, "the picture itself is untouched"); near(g.lines(1, 1600.0), 900.0, 0.1, "all lines")
	_feed(g, 48.0, 4.5); equal([g.step, g.steady], [1, true], "then a steady 30 with the full picture"); near(g.fps_cap(), 30.0, 0.01, "cap")
	check(g.motion_blur_on(1) and g.volumetrics_on(1) and g.fine_surfaces_on(1), "everything is back"); near(g.lines(1, 1600.0), 900.0, 0.1, "all lines")
	_feed(g, 30.0, 300.0); equal([g.step, g.steady], [1, true], "and there it stays"); g.free()
func test_slow_phone_drops_in_order() -> void:
	var g := QualityGovernor.new(); g.steady = true; var seen: Array[int] = []; g.step_changed.connect(func(s: int) -> void: seen.append(s))
	_feed(g, 22.0, 60.0)
	equal(g.step, QualityGovernor.LAST_STEP, "last step"); check(not g.volumetrics_on(2) and not g.motion_blur_on(2), "effects off"); equal(g.level(2), 0, "level"); check(not g.msaa_on(2) and not g.fine_surfaces_on(2), "smoothing and fine surfaces off")
	for i in seen.size(): equal(seen[i], i + 1, "one step at a time")
	g.free()
func test_pixels_stay_when_the_graphics_chip_is_idle() -> void:
	var g := QualityGovernor.new(); g.steady = true; g.gpu_ms = 15.0; _feed(g, 22.0, 90.0)
	equal(g.step, QualityGovernor.LAST_STEP, "went all the way"); near(g.lines(1, 1600.0), 900.0, 0.1, "but kept its lines"); g.free()
	g = QualityGovernor.new(); g.steady = true; g.gpu_ms = 42.0; _feed(g, 22.0, 90.0); near(g.lines(1, 1600.0), 900.0 * 0.89 * 0.89 * 0.88 * 0.86, 0.1, "a busy chip draws fewer"); g.free()
func test_no_flicker() -> void:
	var g := QualityGovernor.new(); var n := [0]; g.step_changed.connect(func(_s: int) -> void: n[0] += 1)
	for i in 10:
		_feed(g, 40.0, 5.0); _feed(g, 60.0, 100.0)
	check(n[0] <= QualityGovernor.LAST_STEP, "changes stay few, got %d" % n[0]); g.free()
func test_one_hitch_is_ignored() -> void:
	var g := QualityGovernor.new(); _feed(g, 60.0, 10.0); g.feed(3.0); _feed(g, 60.0, 10.0); equal(g.step, 0, "step"); g.free()
func test_blur_only_when_fast() -> void:
	near(MotionBlur.amount(20.0 / 3.6), 0.0, 0.0001, "20 km/h"); near(MotionBlur.amount(55.0 / 3.6), 1.0, 0.0001, "55 km/h")
func test_very_slow_phone_goes_down_fast() -> void:
	var g := QualityGovernor.new(); _feed(g, 23.0, 15.0); check(g.steady, "steady after 15 s at 23 FPS"); _feed(g, 14.0, 13.0); check(g.step >= 9, "step %d at 14 FPS" % g.step); g.free()
func test_low_preset_has_its_own_30() -> void:
	var g := QualityGovernor.new(); g.target_fps = 30.0; _feed(g, 30.0, 60.0); equal([g.step, g.steady], [0, false], "nothing to do"); _feed(g, 24.0, 5.0); equal([g.step, g.steady], [1, false], "goes down like the others"); g.free()
func test_picture_height_has_a_pixel_budget() -> void:
	var g := QualityGovernor.new()
	near(g.lines(1, 720.0), 590.4, 0.1, "small phone keeps its share"); near(g.lines(1, 1080.0), 885.6, 0.1, "phone"); near(g.lines(1, 1600.0), 900.0, 0.1, "tablet is capped"); near(g.lines(2, 1600.0), 1200.0, 0.1, "high on a tablet")
	g.step = 4; near(g.lines(1, 1600.0), 801.0, 0.1, "first cut"); g.step = 10; near(g.lines(1, 1600.0), 539.5, 0.2, "last cut"); near(g.render_scale(1, 1600.0), 0.3372, 0.001, "scale")
	near(g.lines(1, 720.0), 432.0, 0.1, "never under the floor"); near(g.lines(0, 480.0), 336.0, 0.1, "a tiny screen is not raised")
	var last := INF
	for i in QualityGovernor.LAST_STEP + 1: g.step = i; var l := g.lines(2, 1200.0); check(l <= last, "step %d raises the resolution" % i); last = l
	g.free()
func test_step_is_remembered() -> void:
	const PATH := "user://test_quality.cfg"
	DirAccess.remove_absolute(PATH)
	var g := QualityGovernor.new(); g.memory_path = PATH; g.reset("1 0.1"); equal(g.step, 0, "nothing learned yet"); _feed(g, 48.0, 23.5); var learned := g.step; check(learned >= 2 and not g.steady, "learned %d" % learned); g.free()
	g = QualityGovernor.new(); g.memory_path = PATH; g.reset("1 0.1"); equal(g.step, learned, "next session starts there")
	_feed(g, 60.0, 60.0); equal(g.step, learned - 1, "one step back is tried"); _feed(g, 60.0, 200.0); equal(g.step, learned - 1, "but only one")
	_feed(g, 29.0, 15.0); check(g.steady, "settled"); g.reset("1 0.1"); check(g.steady and g.step == 1, "that is remembered too")
	g.reset("2 0.1"); check(not g.steady, "fresh"); equal(g.step, 0, "another preset starts fresh"); g.reset("1 0.2"); equal(g.step, 0, "another version starts fresh")
	g.enabled = false; g.reset("1 0.1"); equal(g.step, 0, "switched off means the full preset"); g.free(); DirAccess.remove_absolute(PATH)
## The tablet photo of 0.9.0: step 6 at a steady 30, 713 lines, no shadows, but the chip needed only 22.8 of 33 ms.
func test_room_to_spare_brings_the_picture_back() -> void:
	var g := QualityGovernor.new(); g.steady = true; g.step = 6; for i in 6: g._burned[i] = true
	var cost := func() -> float: return 10.0 + 12.8 * pow(g.lines(1, 1600.0) / 712.9, 2.0) + (3.5 if g.step < 6 else 0.0)
	near(cost.call(), 22.8, 0.05, "as on the tablet")
	for i in 160: g.gpu_ms = cost.call(); _feed(g, minf(30.0, 1000.0 / cost.call()), 2.0)
	check(g.step <= 4, "shadows and sharper lines are back, step %d" % g.step); check(cost.call() < 33.0, "and it still holds 30: %.1f ms" % cost.call()); check(g.level(1) == 1, "shadows")
	var stays := g.step; for i in 100: g.gpu_ms = cost.call(); _feed(g, minf(30.0, 1000.0 / cost.call()), 2.0)
	equal(g.step, stays, "and rests there"); g.free()
func test_a_step_that_fails_is_tried_twice_at_most() -> void:
	var g := QualityGovernor.new(); g.steady = true; g.step = 6; g.gpu_ms = 20.0; var n := [0]; g.step_changed.connect(func(_s: int) -> void: n[0] += 1)
	for i in 300: _feed(g, 30.0 if g.step >= 6 else 24.0, 2.0)
	equal([g.step, n[0]], [6, 4], "two tries, two ways back"); g.free()
## The owner's tablet: 90 Hz, Mali-G57 MC2. 45 is even there, 60 is not.
func test_a_screen_of_90_has_a_pace_in_between() -> void:
	var g := QualityGovernor.new(); g.use_screen(90.0)
	_feed(g, 40.0, 40.0); equal([g.gear, g.fps_cap()], [1, 45.0], "45 before 30"); check(g.level(1) == 1, "with shadows")
	_feed(g, 45.0, 120.0); equal([g.gear, g.step], [1, 1], "and there it stays with the full picture")
	_feed(g, 34.0, 60.0); equal([g.gear, g.fps_cap()], [2, 30.0], "30 when 45 is too much"); check(g.step <= 2, "the picture comes back, step %d" % g.step)
	g.free(); g = QualityGovernor.new(); g.use_screen(60.0); equal(g.rates.size(), 2, "not on a screen of 60"); g.free()
func test_the_pace_in_between_gets_one_more_chance() -> void:
	for holds: bool in [true, false]:
		var g := QualityGovernor.new(); g.use_screen(90.0); g.steady = true; g.step = 1; g.gpu_ms = 20.0; g._burned[0] = true
		for i in 60: _feed(g, minf(g.fps_cap(), 45.0 if holds else 36.0), 5.0)
		equal([g.gear, g.step], [1, 1] if holds else [2, 1], "holds" if holds else "goes back and leaves it"); g.free()
func test_a_stutter_does_not_cost_the_picture() -> void:
	var g := QualityGovernor.new(); g.steady = true; g.step = 1; _feed(g, 30.0, 12.0)
	for i in 20:
		_feed(g, 30.0, 1.9); g.feed(0.4)       # one long frame in every window, as while shaders are made
	equal(g.step, 1, "step"); g.free()
func test_the_speed_test_decides() -> void:
	var g := QualityGovernor.new(); g.use_screen(90.0); g.steady = true; g.step = 6
	g.settle(45.0, 1); equal([g.fps_cap(), g.step, g.level(1)], [45.0, 1, 1], "45 with shadows"); _feed(g, 45.0, 100.0); equal([g.gear, g.step], [1, 1], "it stays"); g.free()
