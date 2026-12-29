class_name QualityGovernor
extends Node
## Watches the real frame rate and turns costly effects off when the phone cannot keep up.
## Order: planar reflections, motion blur, volumetric light, MSAA, fine surface shaders, preset level and pixel
## count in two rounds, and at the very end a steady 30 FPS.
## It gives one step back only after a long calm period, and never the same step twice, so it cannot flicker.
## The step is remembered between sessions, so a slow phone starts smooth instead of learning it again.

signal step_changed(step: int)

const WINDOW_S := 2.0
const CALM_S := 45.0
const WARMUP_S := 6.0
const LAST_STEP := 10
const STEADY_FPS := 30.0
const FAR_BELOW := 0.6          ## under this share of the target it goes down three steps at once
const HURRY := 3
const LOCK_BELOW := 0.75        ## 45 to 52 of 60 is still nicer than a locked 30
## 3D picture height in lines for low, medium and high: share of the screen, and never more than the cap.
## The interface is always drawn at the full screen resolution.
const SHARE: Array[float] = [0.70, 0.82, 0.92]
const LINES: Array[float] = [600.0, 900.0, 1200.0]
const FEWEST_LINES := 432.0

@export var target_fps := 60.0
@export var low_share := 0.86   ## under 52 of 60 counts as slow
@export var high_share := 0.97

var step := 0                   ## 0 = everything the preset allows
var enabled := true
var memory_path := ""           ## where the step is kept, empty = nowhere
var _memory_key := ""
var _time := 0.0
var _frames := 0
var _slow_windows := 0
var _calm := 0.0
var _warm := 0.0
var _burned: Array[bool] = []

func _init() -> void:
	_burned.resize(LAST_STEP + 1)

## Starts again from step 0, or from the step learned earlier under the same `key` (preset and app version).
func reset(key: String = "") -> void:
	_memory_key = key
	step = _recall() if enabled else 0
	_time = 0.0
	_frames = 0
	_warm = 0.0
	_calm = 0.0
	_slow_windows = 0
	## Only the last step down may be tried again. A phone that was merely hot recovers one step per session.
	for i in _burned.size(): _burned[i] = i < step - 1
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
	var goal := fps_cap()
	_time = 0.0
	_frames = 0
	if fps < goal * low_share:
		_calm = 0.0
		_slow_windows += 1
		if _slow_windows >= 2 and step < LAST_STEP and (step < LAST_STEP - 1 or fps < goal * LOCK_BELOW):
			_slow_windows = 0
			var to := mini(step + HURRY, LAST_STEP - 1) if fps < goal * FAR_BELOW and step < LAST_STEP - 1 else step + 1
			for i in range(step, to): _burned[i] = true
			_go(to)
	else:
		_slow_windows = 0
		_calm = _calm + WINDOW_S if fps >= goal * high_share else 0.0
		if _calm >= CALM_S and step > 0 and not _burned[step - 1]:
			_calm = 0.0
			_go(step - 1)

func _go(to: int) -> void:
	step = to
	_remember()
	step_changed.emit(step)

func _recall() -> int:
	if memory_path == "" or _memory_key == "": return 0
	var f := ConfigFile.new()
	if f.load(memory_path) != OK or str(f.get_value("quality", "key", "")) != _memory_key: return 0
	return clampi(int(f.get_value("quality", "step", 0)), 0, LAST_STEP)

func _remember() -> void:
	if memory_path == "" or _memory_key == "": return
	var f := ConfigFile.new()
	f.set_value("quality", "key", _memory_key)
	f.set_value("quality", "step", step)
	var err := f.save(memory_path)
	if err != OK: push_error("QualityGovernor: cannot save %s (%s)" % [memory_path, error_string(err)])

func reflections_on(preset: int) -> bool: return preset >= 2 and step < 1
func motion_blur_on(preset: int) -> bool: return preset >= 1 and step < 2
func volumetrics_on(preset: int) -> bool: return preset >= 1 and step < 3
func msaa_on(preset: int) -> bool: return preset >= 1 and step < 4
func fine_surfaces_on(preset: int) -> bool: return preset >= 1 and step < 5
func level(preset: int) -> int: return maxi(0, preset - (0 if step < 6 else (1 if step < 8 else 2)))
func fps_cap() -> float: return minf(target_fps, STEADY_FPS) if step >= LAST_STEP else target_fps

## Height of the 3D picture in lines, for a screen of `screen_h` lines.
func lines(preset: int, screen_h: float) -> float:
	var p := clampi(preset, 0, 2)
	var most := minf(screen_h * SHARE[p], LINES[p])
	return maxf(most * (1.0 if step < 7 else (0.78 if step < 9 else 0.6)), minf(FEWEST_LINES, most))
func render_scale(preset: int, screen_h: float) -> float: return lines(preset, screen_h) / maxf(screen_h, 1.0)
