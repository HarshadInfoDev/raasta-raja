extends TestCase
func _feed(g: QualityGovernor, fps: float, seconds: float) -> void:
	for i in int(fps * seconds): g.feed(1.0 / fps)
func test_fast_phone_keeps_everything() -> void:
	var g := QualityGovernor.new(); _feed(g, 60.0, 60.0)
	equal(g.step, 0, "step"); check(g.reflections_on(2) and g.motion_blur_on(2) and g.volumetrics_on(2), "all on"); g.free()
func test_slow_phone_drops_in_order() -> void:
	var g := QualityGovernor.new(); var seen: Array[int] = []; g.step_changed.connect(func(s: int) -> void: seen.append(s))
	_feed(g, 40.0, 11.0)
	equal(seen, [1] as Array[int], "first step"); check(not g.reflections_on(2) and g.motion_blur_on(2), "only reflections off")
	_feed(g, 40.0, 45.0)
	equal(g.step, QualityGovernor.LAST_STEP, "last step"); check(not g.volumetrics_on(2) and not g.motion_blur_on(2), "effects off"); equal(g.level(2), 0, "level"); check(not g.msaa_on(2) and not g.fine_surfaces_on(2), "smoothing and fine surfaces off")
	for i in seen.size(): equal(seen[i], i + 1, "one step at a time")
	g.free()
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
	var g := QualityGovernor.new(); _feed(g, 23.0, 24.0); check(g.step >= 9, "step %d after 24 s at 23 FPS" % g.step); g.free()
func test_steady_30_is_the_last_resort() -> void:
	var g := QualityGovernor.new(); _feed(g, 48.0, 90.0); equal(g.step, QualityGovernor.LAST_STEP - 1, "48 FPS is not locked"); near(g.fps_cap(), 60.0, 0.01, "cap"); g.free()
	g = QualityGovernor.new(); _feed(g, 38.0, 90.0); equal(g.step, QualityGovernor.LAST_STEP, "38 FPS is locked"); near(g.fps_cap(), 30.0, 0.01, "cap")
	_feed(g, 30.0, 300.0); equal(g.step, QualityGovernor.LAST_STEP, "a steady 30 stays"); g.free()
	g = QualityGovernor.new(); g.target_fps = 30.0; _feed(g, 30.0, 60.0); equal(g.step, 0, "low preset at its own 30"); g.free()
func test_picture_height_has_a_pixel_budget() -> void:
	var g := QualityGovernor.new()
	near(g.lines(1, 720.0), 590.4, 0.1, "small phone keeps its share"); near(g.lines(1, 1080.0), 885.6, 0.1, "phone"); near(g.lines(1, 1600.0), 900.0, 0.1, "tablet is capped"); near(g.lines(2, 1600.0), 1200.0, 0.1, "high on a tablet")
	g.step = 7; near(g.lines(1, 1600.0), 702.0, 0.1, "first cut"); g.step = 9; near(g.lines(1, 1600.0), 540.0, 0.1, "second cut"); near(g.render_scale(1, 1600.0), 0.3375, 0.001, "scale")
	near(g.lines(1, 720.0), 432.0, 0.1, "never under the floor"); near(g.lines(0, 480.0), 336.0, 0.1, "a tiny screen is not raised")
	var last := INF
	for i in QualityGovernor.LAST_STEP + 1: g.step = i; var l := g.lines(2, 1200.0); check(l <= last, "step %d raises the resolution" % i); last = l
	g.free()
func test_step_is_remembered() -> void:
	const PATH := "user://test_quality.cfg"
	DirAccess.remove_absolute(PATH)
	var g := QualityGovernor.new(); g.memory_path = PATH; g.reset("1 0.1"); equal(g.step, 0, "nothing learned yet"); _feed(g, 40.0, 20.0); var learned := g.step; check(learned >= 2, "learned %d" % learned); g.free()
	g = QualityGovernor.new(); g.memory_path = PATH; g.reset("1 0.1"); equal(g.step, learned, "next session starts there")
	_feed(g, 60.0, 60.0); equal(g.step, learned - 1, "one step back is tried"); _feed(g, 60.0, 200.0); equal(g.step, learned - 1, "but only one")
	g.reset("2 0.1"); equal(g.step, 0, "another preset starts fresh"); g.reset("1 0.2"); equal(g.step, 0, "another version starts fresh")
	g.enabled = false; g.reset("1 0.1"); equal(g.step, 0, "switched off means the full preset"); g.free(); DirAccess.remove_absolute(PATH)
