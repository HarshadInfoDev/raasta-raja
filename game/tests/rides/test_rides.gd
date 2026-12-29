extends TestCase
const Bench := preload("res://tests/rides/ride_bench.gd")
const S := RideManager.State
const E := RideManager.End
const PATH := "user://test_rides.json"


func _bench(path: String = "", rng_seed: int = 7, tidy: bool = true) -> Bench:
	var b := Bench.new()
	add_child(b)
	b.start(path, rng_seed, tidy)
	return b


func _clear_save() -> void:
	SaveStore.new(PATH).erase()


func test_happy_path() -> void:
	var b := _bench()
	b.dt = 1.0 / 60.0
	check(b.reach(S.OFFERED), "an offer comes")
	var r := b.rides.ride
	check(r.passenger_name != "" and PassengerGenerator.MOODS.has(r.mood), "passenger")
	check(r.otp.length() == 4 and r.otp.is_valid_int(), "four digit otp, got " + r.otp)
	check(r.distance_m >= 60 and r.fare_estimate_paise > 3000, "distance and estimate")
	near(b.rides.time_left(), 15.0, 0.1, "offer timer")
	check(b.reach(S.PAYMENT), "ride gets to payment")
	equal(b.rides.wallet.balance_paise, 0, "nothing paid yet")
	var f := r.fare
	equal(f.distance_m, r.distance_m, "billed by the suggested route")
	near(f.time_s, b.rides.tracker.time_s, 1.0, "billed time")
	check(r.driver_rating >= 4.5, "a gentle driver gets a good rating, got %s" % r.driver_rating)
	check(b.reach(S.RATING), "paid")
	equal(b.rides.wallet.balance_paise, f.player_paise, "wallet")
	b.rides.finish_rating(4)
	equal(b.states, PackedInt32Array([S.OFFLINE, S.ONLINE, S.OFFERED, S.TO_PICKUP, S.WAITING, S.OTP, S.BOARDING,
		S.DRIVING, S.ARRIVED, S.PAYMENT, S.RATING, S.ONLINE]), "state order")
	equal(b.ends, PackedInt32Array([E.COMPLETED]), "end reason")
	equal(b.ended.passenger_stars, 4, "stars given")
	equal(b.rides.history[0].earned, f.player_paise, "history")
	check(b.lines.has("DLG_OTP") and b.lines.has(RideDialogue.mood_line("CHAT", r.mood, 1)), "dialogue")


func test_arrival_needs_nine_metres_and_under_three_kmh() -> void:
	var b := _bench()
	b.reach(S.TO_PICKUP)
	var stop: Vector3 = b.rides.ride.pickup.position
	b.car.global_position = stop + Vector3(9.1, 0, 0)
	b.pass_time(1.0)
	equal(b.rides.state, S.TO_PICKUP, "9.1 m is too far")
	b.car.global_position = stop + Vector3(8.9, 0, 0)
	b.car.speed_mps = 3.05 / 3.6
	b.pass_time(1.0)
	equal(b.rides.state, S.TO_PICKUP, "3.05 km/h is too fast")
	b.car.speed_mps = -3.05 / 3.6
	b.pass_time(1.0)
	equal(b.rides.state, S.TO_PICKUP, "rolling back is still moving")
	b.car.global_position = stop + Vector3(0, 6, 0)
	b.car.speed_mps = 0.0
	b.pass_time(1.0)
	equal(b.rides.state, S.TO_PICKUP, "on a flyover above")
	b.car.global_position = stop + Vector3(8.9, 0, 0)
	b.car.speed_mps = 2.9 / 3.6
	b.rides.tick(b.dt)
	equal(b.rides.state, S.WAITING, "8.9 m at 2.9 km/h")


func test_decline_and_timeout() -> void:
	var b := _bench()
	b.reach(S.OFFERED)
	b.rides.decline()
	equal(b.rides.state, S.ONLINE, "after decline")
	b.reach(S.OFFERED)
	b.pass_time(14.8)
	equal(b.rides.state, S.OFFERED, "still open at 14.8 s")
	b.pass_time(0.5)
	equal(b.rides.state, S.ONLINE, "closed at 15.3 s")
	equal(b.ends, PackedInt32Array([E.DECLINED, E.TIMED_OUT]), "reasons")
	check(b.rides.ride == null, "no ride left over")
	equal(b.rides.driver_average(), 5.0, "declining costs nothing")


func test_driver_cancel_in_every_state() -> void:
	for s: int in [S.TO_PICKUP, S.WAITING, S.OTP, S.BOARDING, S.DRIVING]:
		var b := _bench()
		check(b.reach(s), "reach %d" % s)
		b.rides.cancel()
		equal(b.rides.state, S.ONLINE, "state after cancel in %d" % s)
		equal(b.ends, PackedInt32Array([E.DRIVER_CANCELLED]), "reason")
		equal(b.rides.wallet.balance_paise, 0, "no money")
		equal(b.rides.driver_average(), 1.0 if s == S.DRIVING else 5.0, "rating cost in %d" % s)
	for s: int in [S.ARRIVED, S.PAYMENT, S.RATING]:
		var b := _bench()
		b.reach(s)
		b.rides.cancel()
		equal(b.rides.state, s, "too late to cancel in %d" % s)


func test_passenger_cancels() -> void:
	var b := _bench()
	b.rides.rules.cancel_chance = 1.0
	b.reach(S.TO_PICKUP)
	b.pass_time(51.0)
	equal(b.ends, PackedInt32Array([E.PASSENGER_CANCELLED]), "changed plans")
	check(b.lines.has("DLG_CANCEL_PLAN"), "says why")
	b = _bench()
	b.reach(S.TO_PICKUP)
	b.pass_time(b.rides.ride.patience_s + 1.0)
	equal(b.ends, PackedInt32Array([E.PASSENGER_CANCELLED]), "waited too long")
	check(b.lines.has("DLG_CANCEL_LATE"), "says why")
	b = _bench()
	b.reach(S.OTP)
	b.pass_time(121.0)
	equal(b.ends, PackedInt32Array([E.PASSENGER_CANCELLED]), "nobody types the code")
	b = _bench()
	b.reach(S.DRIVING)
	for i in 2500:
		if b.ends.is_empty(): b.pass_time(1.0)
	equal(b.ends, PackedInt32Array([E.PASSENGER_CANCELLED]), "never driven to the drop")
	equal(b.rides.wallet.balance_paise, 0, "no pay for that")


func test_wrong_pin() -> void:
	var b := _bench()
	b.rides.rules.wrong_pin_chance = 1.0
	b.reach(S.TO_PICKUP)
	var r := b.rides.ride
	check(r.pin_was_wrong and not r.true_pickup.is_empty(), "pin is wrong")
	var real: Vector3 = r.true_pickup.position
	var off := real.distance_to(r.pickup.position)
	check(off > 9.0 and off <= 120.0, "at most 120 m away, got %s" % off)
	b.states.clear()
	b.car.global_position = r.pickup.position
	b.rides.tick(b.dt)
	equal(b.rides.state, S.TO_PICKUP, "nobody at the pin")
	equal(b.states, PackedInt32Array([S.TO_PICKUP]), "listeners are told to route again")
	equal(b.rides.target_stop().position, real, "target moved")
	check(b.lines[-1].begins_with("DLG_PIN_"), "chat hint")
	check(b.reach(S.RATING), "the ride can be finished")
	# Stopping next to the passenger without visiting the pin also works.
	b = _bench("", 8)
	b.rides.rules.wrong_pin_chance = 1.0
	b.reach(S.TO_PICKUP)
	b.car.global_position = b.rides.ride.true_pickup.position
	b.rides.tick(b.dt)
	equal(b.rides.state, S.WAITING, "found the passenger directly")


func test_wrong_otp_never_fails_the_ride() -> void:
	var b := _bench()
	b.reach(S.OTP)
	var wrong := "0000" if b.rides.ride.otp != "0000" else "1111"
	for i in 40:
		check(not b.rides.submit_otp(wrong), "wrong code")
		b.pass_time(20.0)
	equal(b.rides.state, S.OTP, "still waiting for the code")
	check(b.lines.has("DLG_OTP_WRONG"), "passenger repeats it")
	check(b.rides.submit_otp(" %s " % b.rides.ride.otp), "right code")
	equal(b.rides.state, S.BOARDING, "boarding")


func test_driving_off_without_the_passenger() -> void:
	for s: int in [S.WAITING, S.OTP, S.BOARDING]:
		var b := _bench()
		b.reach(s)
		b.car.global_position += Vector3(20, 0, 0)
		b.rides.tick(b.dt)
		equal(b.rides.state, S.TO_PICKUP, "back to pickup from %d" % s)
		check(b.reach(S.RATING), "can still be finished")


func test_actions_in_the_wrong_state_do_nothing() -> void:
	for s: int in S.values():
		var b := _bench()
		check(b.reach(s), "reach %d" % s)
		if s != S.OFFERED: b.rides.accept(); b.rides.decline()
		if s != S.OTP: check(not b.rides.submit_otp("1234"), "otp")
		if s != S.BOARDING: b.rides.boarding_finished()
		if s != S.PAYMENT: b.rides.collect_payment()
		if s != S.RATING: b.rides.finish_rating(5)
		if s != S.OFFLINE: b.rides.go_online()
		equal(b.rides.state, s, "unchanged")


func test_unattended_states_move_on() -> void:
	var b := _bench()
	b.reach(S.BOARDING)
	b.pass_time(31.0)
	equal(b.rides.state, S.DRIVING, "boarding safety net")
	b.reach(S.PAYMENT)
	b.pass_time(61.0)
	equal(b.rides.state, S.RATING, "payment time-out still pays")
	check(b.rides.wallet.balance_paise > 0, "paid")
	b.pass_time(61.0)
	equal(b.rides.rides_done, 1, "rating time-out finishes the ride")


func test_go_offline() -> void:
	var b := _bench()
	b.reach(S.ONLINE)
	b.rides.go_offline()
	b.pass_time(60.0)
	equal(b.rides.state, S.OFFLINE, "no offers when offline")
	b.reach(S.OFFERED)
	b.rides.go_offline()
	equal(b.rides.state, S.OFFLINE, "offline declines the offer")
	b.reach(S.DRIVING)
	b.rides.go_offline()
	equal(b.rides.state, S.DRIVING, "the passenger is taken there first")
	b.reach(S.RATING)
	b.rides.finish_rating(5)
	equal(b.rides.state, S.OFFLINE, "then the shift ends")


func test_bad_driving_is_noticed() -> void:
	var b := _bench()
	b.reach(S.DRIVING)
	b.car.collided.emit(6.0)
	b.pass_time(20.0)
	b.car.bumped.emit(2.5)
	b.pass_time(20.0)
	b.world.graph.limit_mps = 4.0
	b.car.speed_mps = 12.0
	b.pass_time(1.0)
	b.pass_time(20.0)
	b.world.graph.against_traffic = true
	b.pass_time(20.0)
	for key: String in ["DLG_CRASH", "DLG_SPEEDING", "DLG_WRONG_SIDE"]: check(b.lines.has(key), key)
	check(b.lines.has("DLG_BUMP_1") or b.lines.has("DLG_BUMP_2"), "bump")
	b.reach(S.RATING)
	check(b.ended == null and b.rides.ride.driver_rating < 4.0, "rating suffers, got %s" % b.rides.ride.driver_rating)
	check(b.rides.dirt > 0.0, "dirt")
	# A clean, careful trip with the same passenger rates higher; collisions outside a trip do not count.
	b = _bench()
	b.reach(S.TO_PICKUP)
	b.car.collided.emit(9.0)
	b.reach(S.RATING)
	check(b.rides.ride.driver_rating >= 4.5, "crash before pickup is not the passenger's business")


func test_cash_is_whole_rupees_and_time_is_capped() -> void:
	var seen := {}
	for i in 12:
		var b := _bench("", 100 + i)
		b.reach(S.DRIVING)
		b.pass_time(b.rides.ride.estimate_s * 3.0)
		b.reach(S.PAYMENT)
		var r := b.rides.ride
		seen[r.payment_mode] = true
		if r.payment_mode == Ride.CASH: equal(r.fare.total_due_paise() % 100, 0, "whole rupees")
		check(r.fare.time_s <= ceili(r.estimate_s * 1.5), "idling must not pay")
		b.free()
	equal(seen.size(), 2, "both ways of paying turn up")


func test_no_reachable_stop() -> void:
	var b := _bench()
	b.world.graph.blocked = true
	b.rides.go_online()
	b.pass_time(30.0)
	equal(b.rides.state, S.ONLINE, "keeps looking")
	b.world.graph.blocked = false
	check(b.reach(S.OFFERED), "recovers")


func test_far_off_the_map() -> void:
	var b := _bench()
	b.reach(S.DRIVING)
	b.car.global_position = Vector3(9000, 0, 0)
	b.car.speed_mps = 40.0
	b.pass_time(0.6)  # the lane is looked up twice a second
	var speeding: float = b.rides.tracker.to_dict().speeding
	b.pass_time(3.0)
	equal(b.rides.state, S.DRIVING, "goes on where no lane is near")
	equal(b.rides.tracker.to_dict().speeding, speeding, "an unknown limit costs nothing")


func test_kind_comes_from_the_vehicle() -> void:
	var b := _bench()
	equal(b.rides.vehicle_kind, "auto", "auto")
	b.car.spec.id = "bike"
	b.rides.vehicle_kind = ""
	b.rides.setup(b.car, b.world, 1)
	equal(b.rides.vehicle_kind, "bike", "bike")
	for i in 40:
		check(PassengerGenerator.generate(b.rides._rng, "bike").mood != "family", "no family on a bike")


# --- Kill and resume ---

func test_kill_and_resume_in_every_state() -> void:
	for s: int in S.values():
		_clear_save()
		var b := _bench(PATH, 40 + s)
		check(b.reach(s), "reach %d" % s)
		if s == S.DRIVING:
			b.pass_time(b.rides.rules.autosave_s + 0.5)
		var before := b.rides.ride.to_dict() if b.rides.ride != null else {}
		var saved_money := b.rides.wallet.balance_paise
		var at := b.car.global_position
		b.kill()
		b.states.clear()
		b.start(PATH, 999)
		equal(b.rides.state, s, "state after resume")
		equal(b.states, PackedInt32Array([s]), "the UI is told")
		equal(b.rides.wallet.balance_paise, saved_money, "money in %d" % s)
		var after := b.rides.ride.to_dict() if b.rides.ride != null else {}
		before.erase("patience_s")
		after.erase("patience_s")
		# As text, because a float may come back from JSON one last bit different.
		equal(JSON.stringify(after), JSON.stringify(before), "ride in state %d" % s)
		if s != S.OFFLINE:
			near(b.car.global_position.distance_to(at), 0.0, 0.01, "vehicle is put back in %d" % s)
		check(b.reach(S.ONLINE) if s == S.OFFLINE else true, "online")
		if s > S.ONLINE:
			for i in 40000:
				if not b.ends.is_empty(): break
				b.drive_step()
			equal(b.ends, PackedInt32Array([E.COMPLETED]), "finished after resume in %d" % s)
			equal(b.rides.wallet.balance_paise, b.ended.fare.player_paise, "paid exactly once in %d" % s)
			equal(b.rides.wallet.balance_paise, b.rides.wallet.ledger_sum(), "ledger")
		b.free()


func test_killed_every_few_seconds() -> void:
	_clear_save()
	var b := _bench(PATH, 5, false)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var kills := 0
	for i in 200000:
		if b.rides.rides_done >= 5: break
		b.drive_step()
		if rng.randf() < 0.002:
			kills += 1
			b.kill()
			b.start(PATH, rng.randi(), false)
			equal(b.rides.wallet.balance_paise, b.rides.wallet.ledger_sum(), "ledger after kill")
	equal(b.rides.rides_done, 5, "five rides finished in spite of %d kills" % kills)
	check(kills > 20, "the test really killed the app, %d" % kills)
	var fares := 0
	for e in b.rides.wallet.ledger():
		if str(e.reason).begins_with("fare_"): fares += 1
	equal(fares, 5, "five fares, none lost and none double")


func test_rating_is_not_rerolled_by_restarting() -> void:
	_clear_save()
	var b := _bench(PATH, 12)
	b.reach(S.ARRIVED)
	var fare := b.rides.ride.fare.to_dict()
	b.kill()
	b.start(PATH, 1)
	b.reach(S.PAYMENT)
	equal(b.rides.ride.fare.to_dict(), fare, "same fare and tip")


func test_corrupted_ride_save() -> void:
	_clear_save()
	var b := _bench(PATH, 3)
	b.reach(S.RATING)
	b.rides.finish_rating(5)
	b.reach(S.DRIVING)
	var money := b.rides.wallet.balance_paise
	b.kill()
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	f.store_string("{\"version\":1,\"payl")
	f.close()
	b.start(PATH, 4)
	equal(b.rides.store.status, SaveStore.Status.RECOVERED, "backup used")
	equal(b.rides.wallet.balance_paise, money, "money is safe")
	check(b.reach(S.PAYMENT), "game goes on")


func test_save_from_another_map() -> void:
	_clear_save()
	var b := _bench(PATH, 3)
	b.reach(S.RATING)
	b.rides.finish_rating(5)
	b.reach(S.DRIVING)
	var money := b.rides.wallet.balance_paise
	b.rides.ride.drop.position = Vector3(90000, 0, 0)
	b.car.global_position = Vector3(5000, 0, 0)
	b.rides.save_now()
	b.kill()
	# Only the vehicle is off the map: the ride goes on from the spawn point.
	b.start(PATH, 4)
	equal(b.car.teleports, 0, "not put somewhere without a road")
	equal(b.rides.state, S.DRIVING, "ride kept")
	b.kill()
	b.rides = null
	_restart_blocked(b)
	equal(b.rides.state, S.ONLINE, "unreachable ride is dropped")
	equal(b.rides.wallet.balance_paise, money, "money is safe")


func _restart_blocked(b: Bench) -> void:
	b.car = Bench.FakeVehicle.new()
	b.add_child(b.car)
	b.world = Bench.FakeWorld.new()
	b.world.graph.vehicle = b.car
	b.world.graph.blocked = true
	b.add_child(b.world)
	b.rides = RideManager.new()
	b.add_child(b.rides)
	b.rides.save_path = PATH
	b.rides.setup(b.car, b.world, 1)


func test_save_cost() -> void:
	_clear_save()
	var b := _bench(PATH, 3)
	for i in 60: b.rides.wallet.post_ride(FareCalculator.compute("auto", 1500, 300, 110, 500), Ride.CASH, "ride-x%d" % i)
	b.reach(S.DRIVING)
	var t := Time.get_ticks_usec()
	for i in 50: b.rides.save_now()
	var ms := (Time.get_ticks_usec() - t) / 50000.0
	print("      one save: %.2f ms, %d bytes" % [ms, FileAccess.get_file_as_bytes(PATH).size()])
	check(ms < 8.0, "a save must fit in half a frame here, took %s ms" % ms)


# --- Random rides ---

func test_300_random_rides() -> void:
	var tally := {}
	var used := {}
	var moods := {}
	var wrong_pins := 0
	for i in 300:
		var b := _bench("", 1000 + i, false)
		b.dt = 0.1
		var rng := RandomNumberGenerator.new()
		rng.seed = i
		var top: float = rng.randf_range(4.0, 15.0)
		var mischief: float = rng.randf() * 0.004
		var answer: float = rng.randf()  # some offers are declined, some ignored
		var guard := 0
		while b.ends.is_empty() and guard < 60000:
			guard += 1
			if b.rides.state > S.ONLINE and rng.randf() < mischief:
				match rng.randi_range(0, 7):
					0: b.rides.cancel()
					1: b.rides.decline()
					2: b.rides.submit_otp("%04d" % rng.randi_range(0, 9999))
					3: b.car.global_position += Vector3(rng.randf_range(-30, 30), 0, rng.randf_range(-30, 30))
					4: b.pass_time(rng.randf_range(1, 40))
					5: b.car.collided.emit(rng.randf_range(0.6, 9.0))
					6: b.car.bumped.emit(rng.randf_range(0.35, 3.0))
					7: b.rides.go_offline()
			elif b.rides.state == S.OFFERED and answer < 0.08: b.rides.decline()
			elif b.rides.state == S.OFFERED and answer < 0.16: b.rides.tick(b.dt)
			else: b.drive_step(top)
			if b.rides.ride != null:
				used[b.rides.state] = true
				moods[b.rides.ride.mood] = true
		if b.ends.size() != 1:
			check(false, "seed %d is stuck in state %d" % [i, b.rides.state])
			return
		var why: int = b.ends[0]
		tally[E.keys()[why]] = int(tally.get(E.keys()[why], 0)) + 1
		if b.ended.pin_was_wrong: wrong_pins += 1
		var expected: int = b.ended.fare.player_paise if why == E.COMPLETED else 0
		if b.rides.wallet.balance_paise != expected or b.rides.wallet.ledger_sum() != expected:
			check(false, "seed %d: money is wrong" % i)
		if why == E.COMPLETED and (b.ended.driver_rating < 1.0 or b.ended.driver_rating > 5.0):
			check(false, "seed %d: rating %s" % [i, b.ended.driver_rating])
		b.free()
		if i % 50 == 0: await get_tree().process_frame
	print("      ", tally, " wrong pins: ", wrong_pins)
	equal(used.size(), 9, "every ride state was visited")
	equal(moods.size(), 5, "every mood turned up")
	check(int(tally.get("COMPLETED", 0)) >= 150 and tally.size() == 5, "every ending turned up")
