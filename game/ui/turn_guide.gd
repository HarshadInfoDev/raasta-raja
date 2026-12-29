class_name TurnGuide
extends RefCounted
## Reads a route polyline and answers: which way next, how far, how much is left. No nodes, no UI.

const LOOK := 12.0        ## metres before and after a point used to measure its bend
const STEP := 3.0
const COARSE := 6.0       ## scan step until a bend is found
const TURN_DEG := 32.0    ## below this the road only curves
const SHARP_DEG := 140.0
const OFF_ROUTE := 22.0
const ARRIVE := 45.0      ## inside this with no turn left, show the stop instead of an arrow

var route := PackedVector3Array()
var version := 0          ## goes up with every new route
var _cum := PackedFloat32Array()
var _along := 0.0


func set_route(points: PackedVector3Array) -> void:
	route = PackedVector3Array()
	for p in points:  # drop repeated points, they have no direction
		if route.is_empty() or _flat(p).distance_to(_flat(route[-1])) > 0.05: route.append(p)
	route = _straighten(route)
	version += 1
	_cum = PackedFloat32Array()
	var total := 0.0
	for i in route.size():
		if i > 0: total += _flat(route[i]).distance_to(_flat(route[i - 1]))
		_cum.append(total)
	_along = 0.0


## Straight stretches keep only their ends. Roads give a point every 3 m, most of which say nothing.
static func _straighten(r: PackedVector3Array) -> PackedVector3Array:
	if r.size() < 3: return r
	var out := PackedVector3Array([r[0]])
	var first := (_flat(r[1]) - _flat(r[0])).normalized()
	for i in range(1, r.size() - 1):
		var here := _flat(r[i])
		var step := (_flat(r[i + 1]) - here).normalized()
		if absf(first.angle_to(step)) < 0.007 and here.distance_to(_flat(out[-1])) < 60.0: continue
		out.append(r[i])
		first = step
	out.append(r[-1])
	return out


func length() -> float:
	return _cum[-1] if _cum.size() > 0 else 0.0


## -> {turn: String, distance: float to that turn or the end, remaining: float, off_route: bool}
## turn is one of none, straight, left, right, uturn, arrive.
func update(pos: Vector3) -> Dictionary:
	if route.size() < 2: return {"turn": "none", "distance": 0.0, "remaining": 0.0, "off_route": false}
	var off := _project(pos)
	var remaining := maxf(length() - _along, 0.0)
	var out := {"turn": "straight", "distance": remaining, "remaining": remaining, "off_route": off > OFF_ROUTE}
	var s := _along + 2.0
	while s < length() - 3.0:
		var bend := _bend(s)
		if absf(bend) >= TURN_DEG:
			var peak := s  # walk to the middle of the bend
			while s < length() - 3.0 and s - peak < LOOK * 2.0:
				s += STEP
				var b := _bend(s)
				if signf(b) == signf(bend) and absf(b) > absf(bend) + 0.5:
					bend = b
					peak = s
			if absf(bend) > SHARP_DEG: out.turn = "uturn"
			else: out.turn = "right" if bend > 0.0 else "left"
			out.distance = maxf(peak - _along, 0.0)
			return out
		s += COARSE
	if remaining < ARRIVE: out.turn = "arrive"
	return out


## Index of the first route point still ahead, and the exact place we are at on the line.
func ahead() -> Dictionary:
	if route.size() < 2: return {"index": 0, "point": Vector3.ZERO}
	return {"index": _segment(_along) + 1, "point": _at(_along)}


func _project(pos: Vector3) -> float:
	var p := _flat(pos)
	var best := INF
	var best_along := _along
	for i in route.size() - 1:
		if _cum[i + 1] < _along - 30.0: continue
		var a := _flat(route[i])
		var b := _flat(route[i + 1])
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var along := _cum[i] + a.distance_to(q)
		# A route may pass the same place twice, so prefer the part near where we already were.
		var d := p.distance_to(q) + maxf(absf(along - _along) - 60.0, 0.0) * 0.05
		if d < best:
			best = d
			best_along = along
	_along = best_along
	return p.distance_to(_flat(_at(_along)))


## Signed heading change in degrees around a place on the route, positive to the right.
func _bend(s: float) -> float:
	var here := _flat(_at(s))
	var a := here - _flat(_at(maxf(s - LOOK, 0.0)))
	var b := _flat(_at(minf(s + LOOK, length()))) - here
	if a.length() < 0.5 or b.length() < 0.5: return 0.0
	return rad_to_deg(a.angle_to(b))


func _segment(s: float) -> int:
	return clampi(_cum.bsearch(s, false) - 1, 0, route.size() - 2)


func _at(s: float) -> Vector3:
	var i := _segment(s)
	return route[i].lerp(route[i + 1], clampf((s - _cum[i]) / maxf(_cum[i + 1] - _cum[i], 0.001), 0.0, 1.0))


## x right, y towards +Z, so a positive angle turns right when seen from above.
static func _flat(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)
