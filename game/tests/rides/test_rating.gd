extends TestCase
const DT := 1.0 / 60.0


## A trip at steady speed, 100 seconds, with gentle ends.
func _trip(estimate_s: float, route_m: float, dirt: float = 0.0, limit: float = 14.0) -> RatingTracker:
	var t := RatingTracker.new()
	t.begin(RideRules.new(), estimate_s, route_m, dirt)
	var v := 0.0
	for i in 6000:
		v = move_toward(v, 10.0 if i < 5600 else 0.0, 1.5 * DT)
		t.tick(DT, v, 0.0, limit, false)
	return t


func test_clean_trip_is_five_stars() -> void:
	var t := _trip(100.0, 920.0)
	near(t.stars("calm"), 5.0, 0.05, "stars")
	near(t.time_s, 100.0, 0.1, "time")


func test_each_factor_costs_stars() -> void:
	var best := _trip(100.0, 920.0).stars("calm")
	var t := _trip(100.0, 920.0)
	t.add_collision(5.0)
	check(t.safety() < 0.7 and t.stars("calm") < best - 0.4, "collision")
	t = _trip(100.0, 920.0)
	for i in 6: t.add_bump(2.0)
	check(t.smoothness() < 0.8 and t.stars("calm") < best, "bumps")
	check(_trip(60.0, 920.0).punctuality() < 0.6, "late")
	check(_trip(100.0, 600.0).route() < 0.7, "detour")
	near(_trip(100.0, 920.0, 0.5).cleanliness(), 0.5, 0.001, "dirt")
	check(_trip(100.0, 920.0, 0.0, 6.0).safety() < 0.4, "speeding")


func test_harsh_driving_is_felt() -> void:
	var t := RatingTracker.new()
	t.begin(RideRules.new(), 100.0, 600.0, 0.0)
	var v := 0.0
	for i in 6000:
		v = move_toward(v, 12.0 if (i / 180) % 2 == 0 else 0.0, 7.0 * DT)
		t.tick(DT, v, 0.0, 14.0, false)
	check(t.smoothness() < 0.2, "stop and go, got %s" % t.smoothness())
	t = RatingTracker.new()
	t.begin(RideRules.new(), 100.0, 600.0, 0.0)
	for i in 1800: t.tick(DT, 10.0, i * DT * 0.6, 14.0, false)
	check(t.smoothness() < 0.2, "6 m/s2 of cornering, got %s" % t.smoothness())


func test_mood_changes_the_weights() -> void:
	var late := _trip(55.0, 920.0)
	check(late.stars("hurry") < late.stars("family"), "being late matters more to a passenger in a hurry")
	var rough := _trip(100.0, 920.0)
	for i in 8: rough.add_bump(3.0)
	check(rough.stars("family") < rough.stars("hurry"), "bumps matter more to a family")
	var rules := RideRules.new()
	for mood: String in PassengerGenerator.MOODS:
		var sum := 0
		for w: int in rules.rating_weights[mood]: sum += w
		equal(sum, 100, "weights of " + mood)


func test_worst_trip_stays_in_range() -> void:
	var t := RatingTracker.new()
	t.begin(RideRules.new(), 1.0, 1.0, 1.0)
	for i in 50: t.add_collision(20.0)
	for i in 600: t.tick(DT, 30.0 if i % 2 == 0 else 0.0, float(i), 5.0, true)
	near(t.stars("calm"), 1.0, 0.001, "stars")
