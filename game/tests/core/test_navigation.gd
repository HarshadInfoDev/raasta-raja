extends TestCase
## The route must not turn into a long detour just because the driver is in the wrong lane.
func test_late_lane_change_beats_a_detour() -> void:
	var w := CityWorld.new(); add_child(w); w.build(load("res://world/packs/sabarpur.tres"), 7)
	var goal := Vector3(196, 0, 192)
	var checked := 0
	# stand 10 m before the end of every lane that has a neighbour, and compare the two lanes
	for lane: RoadGraph.Seg in w.graph.lanes:
		if lane.right_lane == null or lane.length < 30.0: continue
		var p := lane.at(lane.length - 10.0)
		var d := lane.dir(lane.length - 10.0)
		var o: RoadGraph.Seg = lane.right_lane
		var q := o.at(o.length - 10.0)
		var left := w.graph.route_length(w.graph.find_route(p, goal, d))
		var right := w.graph.route_length(w.graph.find_route(q, goal, d))
		checked += 1
		check(absf(left - right) < 40.0, "near %s: %.0f m from the left lane, %.0f m from the right one" % [p.snappedf(1.0), left, right])
	check(checked >= 4, "enough two-lane roads, got %d" % checked)
	w.queue_free()
