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
	_feed(g, 40.0, 60.0)
	equal(g.step, QualityGovernor.LAST_STEP, "last step"); check(not g.volumetrics_on(2) and not g.motion_blur_on(2), "effects off"); equal(g.level(2), 0, "level"); g.free()
func test_no_flicker() -> void:
	var g := QualityGovernor.new(); var n := [0]; g.step_changed.connect(func(_s: int) -> void: n[0] += 1)
	for i in 10:
		_feed(g, 40.0, 5.0); _feed(g, 60.0, 100.0)
	check(n[0] <= QualityGovernor.LAST_STEP, "changes stay few, got %d" % n[0]); g.free()
func test_one_hitch_is_ignored() -> void:
	var g := QualityGovernor.new(); _feed(g, 60.0, 10.0); g.feed(3.0); _feed(g, 60.0, 10.0); equal(g.step, 0, "step"); g.free()
func test_blur_only_when_fast() -> void:
	near(MotionBlur.amount(20.0 / 3.6), 0.0, 0.0001, "20 km/h"); near(MotionBlur.amount(55.0 / 3.6), 1.0, 0.0001, "55 km/h")
func test_big_screens_do_not_cost_more() -> void:
	var g := QualityGovernor.new()
	for size: Vector2i in [Vector2i(2560, 1600), Vector2i(1920, 1200), Vector2i(1600, 720)]:
		var k := g.render_scale(1, size)
		check(k * k * size.x * size.y <= 1.01e6, "%s draws %.2f million 3D pixels" % [size, k * k * size.x * size.y / 1e6])
	near(g.render_scale(2, Vector2i(1280, 720)), 1.0, 0.001, "a small screen is drawn at full size"); g.free()
