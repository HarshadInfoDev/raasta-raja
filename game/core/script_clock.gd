class_name ScriptClock
extends Node
## How long the game's own code takes, measured from before the first node to after the last one. The engine's own
## counters show the worst frame of a second and include waiting for the graphics chip, which says little.

class End extends Node:
	var clock: ScriptClock
	func _process(_dt: float) -> void: clock._sum += Time.get_ticks_usec() - clock._from
	func _physics_process(_dt: float) -> void: clock._sum += Time.get_ticks_usec() - clock._from

var _from := 0
var _sum := 0
var _frames := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -100000; process_physics_priority = -100000
	var e := End.new(); e.clock = self; e.process_priority = 100000; e.process_physics_priority = 100000; e.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(e)

func _process(_dt: float) -> void: _frames += 1; _from = Time.get_ticks_usec()
func _physics_process(_dt: float) -> void: _from = Time.get_ticks_usec()

## Milliseconds per picture since the last call, physics steps included.
func take() -> float:
	var ms := _sum / 1000.0 / maxi(_frames, 1)
	_sum = 0; _frames = 0
	return ms
