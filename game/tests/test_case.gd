class_name TestCase
extends Node
## Base for tests. Methods named test_* run in order and may await. Call the checks below.
var _errors: PackedStringArray = []
func check(ok: bool, why: String) -> void:
	if not ok: _errors.append(why)
func near(actual: float, expected: float, tolerance: float, what: String) -> void:
	if not (absf(actual - expected) <= tolerance):
		_errors.append("%s: expected %s +/- %s, got %s" % [what, expected, tolerance, actual])
func equal(actual: Variant, expected: Variant, what: String) -> void:
	if actual != expected: _errors.append("%s: expected %s, got %s" % [what, expected, actual])
func ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame
