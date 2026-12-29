class_name Haptics
extends RefCounted
## Vibration patterns. Each step is [milliseconds on, strength 0..1, milliseconds of rest after].

const PATTERNS: Dictionary = {
	"tap": [[12, 0.35, 0]],
	"horn": [[25, 0.5, 0]],
	"request": [[45, 0.7, 90], [45, 0.7, 90], [90, 0.9, 0]],
	"accepted": [[30, 0.5, 50], [70, 0.9, 0]],
	"wrong": [[60, 0.9, 60], [60, 0.9, 0]],
	"right": [[20, 0.4, 40], [40, 0.7, 0]],
	"paid": [[20, 0.4, 40], [20, 0.6, 40], [20, 0.8, 40], [110, 1.0, 0]],
	"memo": [[30, 0.6, 70], [30, 0.6, 70], [140, 1.0, 0]],
	"bump": [[28, 0.6, 0]],
	"bump_big": [[45, 0.9, 30], [22, 0.5, 0]],
	"hit": [[120, 1.0, 40], [60, 0.7, 0]],
}
## Tests replace this to record instead of vibrate: func(ms: int, strength: float).
static var motor := Callable()
static var _busy_until := 0


static func play(pattern: String) -> void:
	if not PATTERNS.has(pattern):
		push_error("Haptics: unknown pattern " + pattern)
		return
	if not UiSettings.shared().value("haptics"): return
	var now := Time.get_ticks_msec()
	if now < _busy_until and pattern in ["tap", "bump"]: return  # do not talk over a longer pattern
	var tree := Engine.get_main_loop() as SceneTree
	var at := 0
	for step: Array in PATTERNS[pattern]:
		if at == 0: _pulse(step[0], step[1])
		else: tree.create_timer(at / 1000.0, true, false, true).timeout.connect(_pulse.bind(step[0], step[1]))
		at += int(step[0]) + int(step[2])
	_busy_until = now + at


static func _pulse(ms: int, strength: float) -> void:
	if motor.is_valid(): motor.call(ms, strength)
	else: Input.vibrate_handheld(ms, strength)
