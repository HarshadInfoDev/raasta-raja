extends TestCase
## The speed test measures every phase, writes one page and leaves the game as it found it.

func test_measures_and_puts_everything_back() -> void:
	for f in ["user://raasta_raja_save.json", "user://raasta_raja_save.json.bak"]:
		if FileAccess.file_exists(f): DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	var main: Node = (load("res://core/main.tscn") as PackedScene).instantiate()
	main.session_seed = 3; main.city = "sabarpur"
	add_child(main); await ticks(2); await main.start("auto"); await ticks(20)
	main.rides.go_online()
	var cam := main.get_viewport().get_camera_3d(); var input: DriverInput = main.vehicle.input; var scale_ := main.get_viewport().scaling_3d_scale; var step: int = main.governor.step
	main.hud.set_paused(true)
	check(main.hud.pause_menu.test.visible, "the button is there")
	main.hud.pause_menu.test.pressed.emit()
	var t := main.get_node("SpeedTest") as SpeedTest
	check(t != null and not get_tree().paused, "it runs"); t.seconds = 0.15
	var page := [""]; t.finished.connect(func(r: String) -> void: page[0] = r)
	var i := 0
	while page[0] == "" and i < 60000: await get_tree().process_frame; i += 1
	check(page[0] != "", "it ends")
	for q: Array in SpeedTest.PHASES.slice(1): check(page[0].contains(q[0] + ":"), "result for " + q[0])
	print(page[0])
	await ticks(3)
	equal(main.get_viewport().get_camera_3d(), cam, "camera"); equal(main.vehicle.input, input, "controls"); near(main.get_viewport().scaling_3d_scale, scale_, 0.001, "picture size")
	equal([main.governor.step, main.governor.enabled, main.hud.visible, main.world.traffic.visible, main.world.crowd.visible], [step, true, true, true, true], "all back")
	equal(main.world.traffic.process_mode, Node.PROCESS_MODE_INHERIT, "traffic runs")
	equal(main.rides.state, RideManager.State.ONLINE, "still online")
	var card: SpeedCard = null
	for c in main.get_children(): if c is SpeedCard: card = c
	check(card != null and card.text_label.text == page[0], "the page is shown")
	main.queue_free(); await ticks(3)

func test_not_during_a_ride() -> void:
	var main: Node = (load("res://core/main.tscn") as PackedScene).instantiate()
	main.session_seed = 3; main.city = "sabarpur"
	add_child(main); await ticks(2); await main.start("auto"); await ticks(5)
	main.rides.go_online(); var i := 0
	while main.rides.state != RideManager.State.OFFERED and i < 1200: await get_tree().physics_frame; i += 1
	main.hud.set_paused(true); check(not main.hud.pause_menu.test.visible, "hidden while somebody waits"); main.hud.set_paused(false)
	main._speed_test(); check(not main.has_node("SpeedTest"), "and refused")
	main.queue_free(); await ticks(3)
