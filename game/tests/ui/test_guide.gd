extends TestCase
func _guide(points: Array) -> TurnGuide:
	var g := TurnGuide.new()
	g.set_route(PackedVector3Array(points))
	return g

func test_right_and_left() -> void:
	var g := _guide([Vector3(0, 0, 0), Vector3(0, 0, -100), Vector3(80, 0, -100), Vector3(80, 0, -200)])
	var i := g.update(Vector3(1, 0, -20))
	equal(i.turn, "right", "north then east is a right turn")
	near(i.distance, 80.0, 4.0, "distance to the corner")
	near(i.remaining, 260.0, 1.0, "distance left")
	i = g.update(Vector3(40, 0, -100))
	equal(i.turn, "left", "east then north is a left turn")
	near(i.distance, 40.0, 4.0, "distance to the second corner")
	i = g.update(Vector3(80, 0, -170))
	equal(i.turn, "arrive", "nothing left but the stop")

func test_bend_is_not_a_turn_but_rounded_corner_is() -> void:
	var bend: Array = []
	for k in 30: bend.append(Vector3(150.0 * (1.0 - cos(k * 0.05)), 0, -150.0 * sin(k * 0.05)))
	equal(_guide(bend).update(bend[0]).turn, "straight", "a 150 m curve is just road")
	var corner: Array = [Vector3(0, 0, 60)]
	for k in 10: corner.append(Vector3(8.0 * (1.0 - cos(k * PI / 18.0)), 0, -8.0 * sin(k * PI / 18.0)))
	corner.append(Vector3(100, 0, -8))
	var i := _guide(corner).update(corner[0])
	equal(i.turn, "right", "an 8 m corner made of points")
	near(i.distance, 66.0, 6.0, "distance to the middle of the corner")

func test_dense_straight_road_is_thinned_without_moving_the_corner() -> void:
	var dense: Array = []
	for k in 40: dense.append(Vector3(0, 0, -3.0 * k))
	for k in range(1, 40): dense.append(Vector3(3.0 * k, 0, -117))
	var g := _guide(dense)
	check(g.route.size() < 10, "still %d points" % g.route.size())
	near(g.length(), 234.0, 0.1, "same length")
	var i := g.update(Vector3.ZERO)
	equal(i.turn, "right", "same turn")
	near(i.distance, 117.0, 5.0, "same place")

func test_uturn_off_route_and_empty() -> void:
	var g := _guide([Vector3(0, 0, 0), Vector3(0, 0, -90), Vector3(-5, 0, -90), Vector3(-5, 0, 0)])
	equal(g.update(Vector3(0, 0, -5)).turn, "uturn", "there and back")
	equal(g.update(Vector3(0, 0, -20)).off_route, false, "on the line")
	equal(g.update(Vector3(60, 0, -40)).off_route, true, "60 m away")
	equal(_guide([]).update(Vector3.ZERO).turn, "none", "no route")
	equal(_guide([Vector3.ONE, Vector3.ONE]).update(Vector3.ZERO).turn, "none", "no length")
