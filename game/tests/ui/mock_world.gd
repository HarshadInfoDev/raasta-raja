class_name UiMockWorld
extends Node
## A square grid of streets every 100 m that follows the CityWorld contract.
class Graph extends RefCounted:
	var last_heading := Vector3.ZERO
	func find_route(from: Vector3, to: Vector3, heading: Vector3 = Vector3.ZERO) -> PackedVector3Array:
		last_heading = heading
		if from.distance_to(to) < 1.0: return PackedVector3Array([from, to])
		return PackedVector3Array([from, Vector3(from.x, 0, to.z), to]) if absf(from.z - to.z) > 1.0 and absf(from.x - to.x) > 1.0 else PackedVector3Array([from, to])
	func route_length(r: PackedVector3Array) -> float:
		var l := 0.0
		for i in r.size() - 1: l += r[i].distance_to(r[i + 1])
		return l
	func nearest_lane(p: Vector3) -> Dictionary:
		return {"point": p, "direction": Vector3.FORWARD, "limit_mps": 11.0, "distance": 0.0}
var graph := Graph.new()
var _n := 0
func random_stop(rng: RandomNumberGenerator, near: Vector3, min_d: float, max_d: float) -> Dictionary:
	_n += 1
	var d := clampf(minf(max_d, 220.0 + 900.0 * rng.randf()), min_d, max_d) * 0.7
	var p := near + Vector3(d, 0, -d)
	return {"position": p, "kerb": p + Vector3(-3, 0, 0), "heading": 0.0, "name_key": ["ui_mock_chowk", "ui_mock_market"][_n % 2]}
static func install_names() -> void:
	for row: Array in [["en", "Teen Darwaja Chowk", "Law Garden Market"], ["gu", "ત્રણ દરવાજા ચોક", "લો ગાર્ડન માર્કેટ"], ["hi", "तीन दरवाज़ा चौक", "लॉ गार्डन मार्केट"]]:
		var t := Translation.new()
		t.locale = row[0]
		t.add_message("ui_mock_chowk", row[1])
		t.add_message("ui_mock_market", row[2])
		TranslationServer.add_translation(t)
