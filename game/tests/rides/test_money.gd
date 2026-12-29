extends TestCase
const Q := Ride.CHUKAVI_QR


func test_worked_example() -> void:
	var b := FareCalculator.compute("bike", 2000, 300, 100, 500)
	equal(b.gross_paise, 4100, "gross")
	equal(b.commission_paise, 615, "commission")
	equal(b.player_paise, 3985, "player")
	equal(b.running_cost_paise, 440, "running cost")
	equal(FareCalculator.compute("auto", 2000, 300, 100, 0).gross_paise, 3000 + 2800 + 750, "auto gross")
	equal(FareCalculator.compute("car", 1000, 60, 100, 0).commission_paise, 1350, "car commission 18%")


func test_surge_and_rounding() -> void:
	var b := FareCalculator.compute("bike", 2000, 300, 120, 0)
	equal(b.surge_paise, 820, "20 percent of 41.00")
	equal(b.gross_paise, 4920, "gross with surge")
	# 1 m of bike distance is 0.8 paise, 1 s of auto time is 2.5 paise: both round to the nearest.
	equal(FareCalculator.compute("bike", 1, 0).distance_paise, 1, "0.8 paise")
	equal(FareCalculator.compute("auto", 0, 1).time_paise, 3, "2.5 paise")


func test_lines_always_add_up() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 3000:
		var kind: String = FareCalculator.RATES.keys()[i % 3]
		var b := FareCalculator.compute(kind, rng.randi_range(0, 30000), rng.randi_range(0, 7200), rng.randi_range(100, 250), rng.randi_range(0, 9999))
		if b.base_paise + b.distance_paise + b.time_paise + b.surge_paise != b.gross_paise \
				or b.gross_paise - b.commission_paise + b.tip_paise != b.player_paise:
			check(false, "lines do not add up in case %d" % i)
			return
	for f: String in FareBreakdown.FIELDS:
		equal(typeof(FareCalculator.compute("auto", 1234, 567, 120, 100).get(f)), TYPE_INT, f + " type")


func test_wallet_refuses_bad_changes() -> void:
	var w := Wallet.new()
	check(not w.post(-1, "spend"), "overdraft must be refused")
	check(not w.post(0, "nothing"), "zero must be refused")
	check(w.post(500, "gift") and w.post(-200, "tea"), "normal changes")
	equal(w.balance_paise, 300, "balance")
	var b := FareCalculator.compute("bike", 2000, 300, 100, 500)
	check(w.post_ride(b, Q, "ride-1"), "first booking")
	check(not w.post_ride(b, Q, "ride-1"), "the same ride must not be booked twice")
	equal(w.balance_paise, 4285, "balance after ride")
	equal(w.ledger_sum(), 4285, "ledger sum")
	w.ledger()[0].amount = 999999
	equal(w.ledger_sum(), 4285, "ledger() must be a copy")


func test_wallet_invariant_over_many_changes() -> void:
	var w := Wallet.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var expected: Array[int] = [0]
	w.changed.connect(func(_b: int, delta: int, _r: String) -> void: expected[0] += delta)
	for i in 2000:
		if rng.randf() < 0.7: w.post_ride(FareCalculator.compute("auto", rng.randi_range(100, 4000), rng.randi_range(30, 900), 110, 500), Q, "ride-%d" % i)
		else: w.post(-rng.randi_range(1, 60000), "spend")
		if w.balance_paise != w.ledger_sum() or w.balance_paise < 0 or w.balance_paise != expected[0]:
			check(false, "invariant broken at change %d" % i)
			return
	check(w.ledger().size() <= Wallet.MAX_ENTRIES, "ledger stays short")
	var copy := Wallet.new()
	copy.restore(JSON.parse_string(JSON.stringify(w.to_dict())))
	equal(copy.balance_paise, w.balance_paise, "balance after JSON")
	equal(copy.ledger(), w.ledger(), "ledger after JSON")
	equal(typeof(copy.ledger()[0].amount), TYPE_INT, "amount type after JSON")
	check(copy.post(1, "x"), "restored wallet works")
	equal(copy.ledger()[-1].seq, w.ledger()[-1].seq + 1, "sequence goes on")


func test_fine_never_goes_below_zero() -> void:
	var w := Wallet.new()
	equal(w.post_fine(5000, "signal", "memo-1"), 0, "nothing to pay with")
	equal([w.balance_paise, w.dues_paise, w.ledger().size()], [0, 5000, 0], "all of it is owed")
	w.post(2000, "gift")
	equal([w.balance_paise, w.dues_paise], [0, 3000], "small earnings go to the dues")
	var b := FareCalculator.compute("bike", 2000, 300, 100, 500)
	w.post_ride(b, Q, "ride-1")
	equal([w.balance_paise, w.dues_paise], [985, 0], "the rest comes out of the next ride")
	equal(w.post_fine(4000, "speeding", "memo-2"), 985, "part paid")
	equal([w.balance_paise, w.dues_paise, w.ledger_sum()], [0, 3015, 0], "part owed")
	var copy := Wallet.new()
	copy.restore(JSON.parse_string(JSON.stringify(w.to_dict())))
	equal([copy.dues_paise, copy.balance_paise], [3015, 0], "dues after JSON")
	var old: Dictionary = w.to_dict()
	old.erase("dues")
	old.erase("memos")
	copy.restore(old)
	equal(copy.dues_paise, 0, "a save from before memos still loads")


func test_big_amounts_survive_json() -> void:
	var w := Wallet.new()
	w.post(9007199254740993, "more than a float can hold")
	var copy := Wallet.new()
	copy.restore(JSON.parse_string(JSON.stringify(w.to_dict())))
	equal(copy.balance_paise, 9007199254740993, "exact")
