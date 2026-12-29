extends TestCase
## Closing the game during a ride and opening it again must give back a drivable game.
const S := RideManager.State
func _open(kind: String) -> Node:
	var m: Node = (load("res://core/main.tscn") as PackedScene).instantiate()
	m.session_seed = 31
	add_child(m)
	await ticks(2)
	await m.start(kind)
	await ticks(20)
	return m
func test_resume_on_the_way_to_a_pickup() -> void:
	for f in ["user://raasta_raja_save.json", "user://raasta_raja_save.json.bak"]:
		if FileAccess.file_exists(f): DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	var m := await _open("auto")
	check(not m.hud.controls.active, "controls rest while the phone shows Home")
	m.rides.go_online()
	for i in 60 * 40:
		await get_tree().physics_frame
		if m.rides.state == S.OFFERED: m.rides.accept()
		if m.rides.state == S.TO_PICKUP: break
	equal(m.rides.state, S.TO_PICKUP, "state before closing")
	check(m.hud.controls.active, "controls are live before closing")
	m.rides.save_now()
	m.queue_free()
	await ticks(5)
	m = await _open("auto")
	equal(m.rides.state, S.TO_PICKUP, "state after opening")
	check(m.hud.controls.active and m.hud.controls.visible, "controls are live after opening")
	check(m.director.person != null, "the passenger waits at the kerb")
	m.hud.driver_input.throttle = 1.0
	await ticks(90)
	check(m.vehicle.speed_mps > 1.0, "the vehicle answers the HUD, speed %.1f" % m.vehicle.speed_mps)
	m.queue_free()
	await ticks(3)
