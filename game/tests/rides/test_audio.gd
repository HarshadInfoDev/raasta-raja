extends TestCase
const FakeVehicle := preload("res://tests/rides/fake_vehicle.gd")
const Bench := preload("res://tests/rides/ride_bench.gd")


func _bound(kind: String = "auto") -> Array:
	var car := FakeVehicle.new()
	add_child(car)
	var a := VehicleAudio.new()
	car.add_child(a)
	a.bind(car, kind)
	return [car, a]


func test_loops_cover_the_whole_file() -> void:
	for sound in SoundBank.LOOPS:
		# Read past the cache, so this sees the import settings and not what SoundBank changed.
		var raw := ResourceLoader.load(SoundBank.DIR + sound + ".wav", "", ResourceLoader.CACHE_MODE_IGNORE) as AudioStreamWAV
		equal(raw.loop_mode, AudioStreamWAV.LOOP_FORWARD, sound + " loop mode from import")
		equal(raw.format, AudioStreamWAV.FORMAT_16_BITS, sound + " stays uncompressed")
		var s := SoundBank.stream(sound)
		equal(s.loop_begin, 0, sound + " loop begin")
		equal(s.loop_end, s.data.size() / 2 - 1, sound + " loop end is the last sample, never past it")
		equal(s.data.decode_s16(s.loop_end * 2), s.data.decode_s16(0), sound + " guard sample repeats the first")
		# The step over the join must be no bigger than ordinary steps in the sound.
		var frames := s.data.size() / 2
		var biggest := 0
		for i in range(1, frames, 1 if frames < 90000 else 3):
			biggest = maxi(biggest, absi(s.data.decode_s16(i * 2) - s.data.decode_s16(i * 2 - 2)))
		var join := absi(s.data.decode_s16(0) - s.data.decode_s16(frames * 2 - 2))
		check(join <= biggest, "%s join %d, biggest step %d" % [sound, join, biggest])


func test_shots_do_not_loop() -> void:
	for sound in SoundBank.SHOTS:
		var s := SoundBank.stream(sound)
		equal(s.loop_mode, AudioStreamWAV.LOOP_DISABLED, sound)
		check(s.get_length() > 0.03, sound + " length")


func test_engine_layers_crossfade() -> void:
	for kind: String in ["auto", "bike", "car"]:
		var pair := _bound(kind)
		var car: FakeVehicle = pair[0]
		var a: VehicleAudio = pair[1]
		var last := a.spec.layer_rpm.size() - 1
		for load_step in 3:
			car.engine_load = load_step * 0.5
			var before := -1.0
			for i in 101:
				car.rpm_norm = i / 100.0
				a._process(0.016)
				var power := 0.0
				var centre := 0.0
				for k in last + 1:
					power += a.layer_gain[k] * a.layer_gain[k]
					centre += k * a.layer_gain[k] * a.layer_gain[k]
				near(power, 1.0, 0.001, "equal power")
				check(centre >= before - 0.001, "higher revs use higher layers")
				before = centre
		car.rpm_norm = a.spec.layer_rpm[0] / 6200.0
		car.engine_load = 0.5
		a._process(0.016)
		near(a._engine[0].pitch_scale, 1.0, 0.01, "idle loop plays at its own pitch at idle")
		near(a.layer_gain[0], 1.0, 0.001, "only idle at idle")
		car.rpm_norm = 0.5
		car.engine_load = 0.0
		a._process(0.016)
		var coast := a._engine[1].volume_db + a._engine[2].volume_db
		car.engine_load = 1.0
		a._process(0.016)
		check(maxf(a._engine[1].volume_db, a._engine[2].volume_db) > -20.0 and coast < 0.0, "audible")
		car.free()


func test_load_is_louder_than_coasting() -> void:
	var pair := _bound()
	var car: FakeVehicle = pair[0]
	var a: VehicleAudio = pair[1]
	var loudness: Array[float] = []
	for l: float in [0.0, 1.0]:
		car.rpm_norm = 0.6
		car.engine_load = l
		a._process(0.016)
		var p := 0.0
		for e in a._engine: p += db_to_linear(e.volume_db) ** 2
		loudness.append(10.0 * log(p) / log(10.0))
	near(loudness[1] - loudness[0], 8.0, 0.1, "dB between coast and load")


func test_road_horn_brake_indicator_and_crash() -> void:
	var pair := _bound()
	var car: FakeVehicle = pair[0]
	var a: VehicleAudio = pair[1]
	a._process(0.016)
	check(a._tyre.volume_db < -70.0 and a._wind.volume_db < -70.0 and a._squeal.volume_db < -70.0, "silent when parked")
	car.speed_mps = 12.0
	a._process(0.016)
	check(a._tyre.volume_db > -15.0 and a._wind.volume_db > -30.0, "road and wind at speed")
	car.is_grounded = false
	a._process(0.016)
	check(a._tyre.volume_db < -70.0, "no tyre sound in the air")
	car.is_grounded = true
	car.speed_mps = 3.0
	car.input.brake = 1.0
	for i in 30: a._process(0.016)
	check(a._squeal.volume_db > -20.0, "brakes sing")
	car.speed_mps = -2.0
	for i in 30: a._process(0.016)
	check(a._squeal.volume_db < -70.0, "but not in reverse")
	car.input.horn = true
	for i in 5: a._process(0.016)
	check(a._horn.playing and a._horn.volume_db > -4.0, "horn on")
	car.input.horn = false
	for i in 10: a._process(0.016)
	check(not a._horn.playing, "horn off")
	car.input.indicator = 1
	var ticks_heard := 0
	var last := a._tock
	for i in 125:
		a._process(0.016)
		if a._tock != last: ticks_heard += 1
		last = a._tock
	near(ticks_heard, 6.0, 1.0, "ticks in two seconds")
	car.collided.emit(5.0)
	check(a._thud.playing, "thud")


func test_no_allocation_per_frame() -> void:
	var pair := _bound()
	var car: FakeVehicle = pair[0]
	var a: VehicleAudio = pair[1]
	var city := CityAmbience.new()
	add_child(city)
	await get_tree().process_frame
	car.speed_mps = 9.0
	for i in 200: _frame(car, a, city, i, 12.0)
	var objects := Performance.get_monitor(Performance.OBJECT_COUNT)
	var memory := OS.get_static_memory_usage()
	var peak := OS.get_static_memory_peak_usage()
	for i in 5000: _frame(car, a, city, i, 12.0)
	equal(Performance.get_monitor(Performance.OBJECT_COUNT), objects, "no objects made")
	check(OS.get_static_memory_usage() - memory <= 0, "memory grew by %d bytes" % (OS.get_static_memory_usage() - memory))
	equal(OS.get_static_memory_peak_usage(), peak, "peak memory did not move")
	# With the clock running (a day is 48 minutes), Godot itself takes 56 bytes for each audible volume step.
	memory = OS.get_static_memory_usage()
	for i in 5000: _frame(car, a, city, i, 12.0 + i * 24.0 / 172800.0)
	check(OS.get_static_memory_usage() - memory <= 56 * 5, "more than 5 volume steps in 5000 frames")
	# Speed that changes all the time, over real frames: nothing may pile up either.
	for i in 120:
		car.speed_mps = 7.0 + 5.0 * sin(i * 0.05)
		await get_tree().process_frame
	memory = OS.get_static_memory_usage()
	for i in 600:
		car.speed_mps = 7.0 + 5.0 * sin(i * 0.05)
		await get_tree().process_frame
	check(OS.get_static_memory_usage() - memory < 2048, "600 real frames kept %d bytes" % (OS.get_static_memory_usage() - memory))
	var t := Time.get_ticks_usec()
	for i in 5000: a._process(0.016)
	print("      VehicleAudio frame: %.1f us" % ((Time.get_ticks_usec() - t) / 5000.0))


func _frame(car: FakeVehicle, a: VehicleAudio, city: CityAmbience, i: int, hour: float) -> void:
	car.rpm_norm = 0.5 + 0.4 * sin(i * 0.01)
	car.engine_load = 0.5 + 0.5 * cos(i * 0.02)
	a._process(0.016)
	city.set_time(hour)
	city._process(0.016)


func test_city_follows_the_clock() -> void:
	var city := CityAmbience.new()
	add_child(city)
	city.set_time(10.0)
	for i in 300: city._process(0.016)
	near(city.gain(), 1.0, 0.001, "busy morning")
	check(not city.is_processing(), "sleeps when done")
	city.set_time(27.0)
	check(city.is_processing(), "wakes up")
	for i in 300: city._process(0.016)
	near(city.gain(), 0.338, 0.01, "quiet at three at night")
	check(AudioServer.get_bus_index(SoundBank.BUS_CITY) > 0, "own bus")


func test_ride_sounds() -> void:
	var b := Bench.new()
	add_child(b)
	b.start()
	var s := RideSounds.new()
	add_child(s)
	s.bind(b.rides)
	b.reach(RideManager.State.OFFERED)
	check(s.is_ringing(), "rings for an offer")
	b.rides.accept()
	check(not s.is_ringing(), "stops when accepted")
	b.reach(RideManager.State.OTP)
	b.rides.submit_otp("x")
	check(s._otp_wrong.playing and not s._otp_ok.playing, "wrong code")
	b.rides.submit_otp(b.rides.ride.otp)
	check(s._otp_ok.playing, "right code")
	b.reach(RideManager.State.PAYMENT)
	b.rides.collect_payment()
	check(s._paid.playing, "payment")
	s.tap()
	check(s._tap.playing, "tap")
