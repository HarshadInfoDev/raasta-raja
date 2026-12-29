extends VehicleRig
## A passenger gets in and out of every vehicle: no jumps, and through an open door where there is one.

func _board(path: String, kind: String) -> void:
	await spawn(path, at(100.0, 150.0))
	var d := PassengerDirector.new()
	add_child(d)
	d.setup(car, kind)
	var kerb := Vector3(97.0, 0.15, 147.0)
	d.show_waiting({"kerb": kerb, "position": Vector3(98.5, 0.0, 147.0)}, 3)
	await ticks(5)
	var done: Array[bool] = [false, false]
	d.seated.connect(func() -> void: done[0] = true)
	d.left.connect(func() -> void: done[1] = true)
	d.start_boarding()
	var n: int = await _watch(d, func() -> bool: return done[0], kind)
	check(done[0], "%s: never seated" % kind)
	equal(d.phase(), 4, kind + " riding")
	equal(d.person.current_anim, PassengerDirector.RIDE_ANIM[kind], kind + " animation")
	equal(d.person.get_parent(), car.mount_point("SeatPassenger"), kind + " sits on the seat")
	near(car.visual.door, 0.0, 0.001, kind + " door is shut before the ride goes on")
	d.start_leaving(kerb)
	var m: int = await _watch(d, func() -> bool: return d.phase() == 0, kind)
	check(done[1], "%s: never got out" % kind)
	check(d.person.global_position.distance_to(kerb) < 0.5, "%s: ends at %s" % [kind, d.person.global_position])
	near(car.visual.door, 0.0, 0.001, kind + " door is shut in the end")
	say("%s: in after %.1f s, back on the kerb after %.1f s" % [kind, n / 60.0, m / 60.0])
	d.free()

## Runs until `over` and looks at every tick: how far the person moves, and where the door is when the body passes the sill.
func _watch(d: PassengerDirector, over: Callable, kind: String) -> int:
	var last: Vector3 = d.person.global_position
	var fastest: float = 0.0
	var passed_shut: int = 0
	var i: int = 0
	while i < 1500 and not over.call():
		await ticks(1)
		i += 1
		var p: Vector3 = d.person.global_position
		fastest = maxf(fastest, p.distance_to(last))
		last = p
		var x: float = (car.global_transform.affine_inverse() * p).x
		if kind == "car" and x > -0.98 and x < -0.55 and car.visual.door < 0.95: passed_shut += 1
	await ticks(40)
	check(fastest < 0.09, "%s: somebody jumps %.2f m in one tick" % [kind, fastest])
	equal(passed_shut, 0, "ticks spent inside a door that is not open")
	return i

func test_boarding_and_leaving() -> void:
	await _board(CAR, "car")
	await _board(AUTO, "auto")
	await _board(BIKE, "bike")
