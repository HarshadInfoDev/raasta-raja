class_name QualityGovernor
extends Node
## Watches the real frame rate and turns costly effects off, one at a time, when the phone cannot keep up.
## Order: planar reflections, motion blur, volumetric light, then fewer 3D pixels, then the preset level.
## 3D pixels are a fixed budget, not a share of the screen: a tablet with a huge screen does not have a huge GPU.
## It gives one step back only after a long calm period, and never the same step twice, so it cannot flicker.

signal step_changed(step: int)

const WINDOW_S := 2.0
const CALM_S := 45.0
const WARMUP_S := 6.0
const LAST_STEP := 8
## Millions of 3D pixels for the presets Low, Medium, High. The HUD always stays at full sharpness.
const PIXEL_BUDGET: Array[float] = [0.55, 1.0, 1.7]
const PIXEL_SHARE: Array[float] = [1.0, 1.0, 1.0, 1.0, 0.78, 0.62, 0.62, 0.48, 0.48]
const LEVEL_DROP: Array[int] = [0, 0, 0, 0, 0, 0, 1, 1, 2]

@export var target_fps := 60.0
@export var low_share := 0.86   ## under 52 of 60 counts as slow
@export var high_share := 0.97

var step := 0                   ## 0 = everything the preset allows
var enabled := true
var _time := 0.0
var _frames := 0
var _slow_windows := 0
var _calm := 0.0
var _warm := 0.0
var _burned: Array[bool] = []

func _init() -> void:
	_burned.resize(LAST_STEP + 1)

func reset() -> void:
	step = 0
	_warm = 0.0
	_calm = 0.0
	_slow_windows = 0
	_burned.fill(false)
	step_changed.emit(step)

func _process(dt: float) -> void:
	feed(dt)

## Separate from _process so that tests can drive it.
func feed(dt: float) -> void:
	if not enabled: return
	if dt > 0.5: return  # a pause or a load, not a slow phone
	_warm += dt
	if _warm < WARMUP_S: return
	_time += dt
	_frames += 1
	if _time < WINDOW_S: return
	var fps := _frames / _time
	_time = 0.0
	_frames = 0
	if fps < target_fps * low_share:
		_calm = 0.0
		_slow_windows += 1
		if _slow_windows >= 2 and step < LAST_STEP:
			_slow_windows = 0
			_burned[step] = true
			step += 1
			step_changed.emit(step)
	else:
		_slow_windows = 0
		_calm = _calm + WINDOW_S if fps >= target_fps * high_share else 0.0
		if _calm >= CALM_S and step > 0 and not _burned[step - 1]:
			_calm = 0.0
			step -= 1
			step_changed.emit(step)

func reflections_on(preset: int) -> bool: return preset >= 2 and step < 1
func motion_blur_on(preset: int) -> bool: return preset >= 1 and step < 2
func volumetrics_on(preset: int) -> bool: return preset >= 1 and step < 3
func level(preset: int) -> int: return maxi(0, preset - LEVEL_DROP[step])

## Scale for the 3D picture on a screen of `screen` pixels.
func render_scale(preset: int, screen: Vector2i) -> float:
	var wanted := PIXEL_BUDGET[clampi(preset, 0, 2)] * PIXEL_SHARE[step] * 1000000.0
	return clampf(sqrt(wanted / maxf(1.0, float(screen.x) * screen.y)), 0.3, 1.0)
