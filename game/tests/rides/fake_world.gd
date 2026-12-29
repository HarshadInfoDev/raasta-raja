extends Node
## A 1.6 km square of open streets that follows the CityWorld contract.

class FakeGraph extends RefCounted:
	var limit_mps: float = 13.9
	var against_traffic: bool = false
	var blocked: bool = false
	var vehicle: Node3D
	func find_route(from: Vector3, to: Vector3) -> PackedVector3Array:
		if blocked: return PackedVector3Array()
		return PackedVector3Array([from, Vector3(to.x, 0, from.z), to])
	func route_length(r: PackedVector3Array) -> float:
		var m: float = 0.0
		for i in r.size() - 1: m += r[i].distance_to(r[i + 1])
		return m
	func nearest_lane(p: Vector3) -> Dictionary:
		if maxf(absf(p.x), absf(p.z)) > 4000.0: return {}
		var forward := -vehicle.global_basis.z
		return {"point": p, "direction": -forward if against_traffic else forward, "limit_mps": limit_mps,
			"distance": maxf(0.0, maxf(absf(p.x), absf(p.z)) - 800.0)}

var graph := FakeGraph.new()


func random_stop(rng: RandomNumberGenerator, near: Vector3, min_d: float, max_d: float) -> Dictionary:
	for i in 30:
		var p := near + Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU) * rng.randf_range(min_d, max_d)
		if maxf(absf(p.x), absf(p.z)) > 800.0: continue
		p.y = 0.0
		return {"position": p, "kerb": p + Vector3(-2, 0.15, 0), "heading": 0.0, "name_key": "STOP_TEST"}
	return {}
