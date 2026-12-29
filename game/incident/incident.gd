class_name Incident
extends RefCounted
## What is known about one accident. Plain data.
var severity := 0                  ## 0 scrape, 1 bump, 2 crash, 3 serious
var strength := 0.0                ## metres/second of the impact
var speed := 0.0                   ## of the player's vehicle just before
var limit := 10.0
var kind := "object"               ## person, vehicle, object
var at := Vector3.ZERO
var lane_point := Vector3.ZERO
var dir := Vector3.FORWARD         ## of the traffic lane
var left := Vector3.LEFT
var kerb := 2.0                    ## metres from the lane line to the kerb on the left
var lane_right := 1.6              ## and to the right edge of the lane
var age := 0.0
var agent: TrafficField.Agent      ## the other vehicle, if any
var at_fault := false
var judged := false
var player_left := false

static func grade(kind: String, strength: float, speed: float) -> int:
	if kind == "person": return 1 if speed < 2.0 else (2 if speed < 5.0 else 3)
	return 0 if strength < 2.5 else (1 if strength < 5.0 else (2 if strength < 9.0 else 3))

## A point `along` metres down the road and `out` metres left of the kerb (negative: on the road).
func beside(along: float, out: float) -> Vector3:
	var p := lane_point + dir * along + left * (kerb + out)
	p.y = 0.15 if out > 0.05 else 0.0
	return p
