class_name DriverInput
extends RefCounted
## One tick of driving intent. Written by touch controls, keyboard or a test; read by RideVehicle.
var throttle: float = 0.0   ## 0..1
var brake: float = 0.0      ## 0..1, holds reverse when stopped
var steer: float = 0.0      ## -1..1, positive steers right
var horn: bool = false
var indicator: int = 0      ## -1 left, 0 off, 1 right
var headlight: bool = false
