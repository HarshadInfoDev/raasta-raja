class_name QualityGovernor
extends Node
## Watches the real frame rate and keeps the game smooth with the best picture this phone can draw.
## A phone that cannot hold 60 pictures a second loses only the extras that nobody misses; if that is not enough the
## game does not spoil the picture any further, it settles on a steady 30, which leaves twice the time for each
## picture, and starts again from the full picture. Only a phone too slow for that loses more, step by step.
## Fewer pixels help only when the graphics chip is the slow part, so those steps are passed over when it is not.
## It gives one step back only after a long calm period, and never the same step twice, so it cannot flicker.
## What it learned is remembered between sessions, so a slow phone starts smooth instead of learning it again.
## At a steady 30 the graphics chip tells how much of the time it needs. With clear room to spare a lost step is tried
## again, even one that was lost before: the start of a session is busier than the drive that follows. A step that
## fails twice is left alone for good.

signal step_changed(step: int)

const WINDOW_S := 2.0
const CALM_S := 45.0
const WARMUP_S := 6.0
const LAST_STEP := 10
const EXTRAS := 3               ## steps a phone may lose while it still aims at 60
const STEADY_FPS := 30.0
const FAR_BELOW := 0.6          ## under this share of the target it goes down three steps at once
const HURRY := 3
## 3D picture height in lines for low, medium and high: share of the screen, and never more than the cap.
## The interface is always drawn at the full screen resolution.
const SHARE: Array[float] = [0.70, 0.82, 0.92]
const LINES: Array[float] = [600.0, 900.0, 1200.0]
const FEWEST_LINES := 432.0
const PIXEL_STEPS: Dictionary = {4: 0.89, 5: 0.89, 7: 0.88, 10: 0.86} ## step -> what it leaves of the height
const GPU_BUSY := 0.6           ## share of the frame from which on the graphics chip is what holds things up

const TRY_AFTER_S := 16.0       ## calm time before a step is tried again at 30
const TRIES := 2
const ROOM := 0.90              ## share of the frame that the graphics chip may need after the step, by estimate
const COST: Dictionary = {6: 1.22, 8: 1.12, 9: 1.10}  ## what a step that is not about pixels gives back to the chip, at most

@export var target_fps := 60.0
@export var low_share := 0.86   ## under 52 of 60 counts as slow
@export var high_share := 0.97

var step := 0                   ## 0 = everything the preset allows
var steady := false             ## has settled on 30
var gpu_ms := 0.0               ## the graphics chip's time per picture, set from outside; 0 = this phone does not tell
var enabled := true
var memory_path := ""           ## where the step is kept, empty = nowhere
var _memory_key := ""
var _time := 0.0
var _frames := 0
var _slow_windows := 0
var _calm := 0.0
var _warm := 0.0
var _tries: Dictionary = {}     ## step -> how often it was tried again and failed
var _trying := 0                ## seconds since a step was given back on trial, 0 = none
var _burned: Array[bool] = []
var _spared: Dictionary = {}    ## pixel steps that were passed over

func _init() -> void:
	_burned.resize(LAST_STEP + 1)

## Starts again from step 0, or from the step learned earlier under the same `key` (preset and app version).
func reset(key: String = "") -> void:
	_memory_key = key
	step = 0; steady = false; _spared.clear(); _tries.clear(); _trying = 0
	if enabled: _recall()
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
		if _slow_windows < 2 or step >= LAST_STEP: return
		_slow_windows = 0
		if _trying > 0:                          # the step on trial was too much: only that one goes back
			_trying = 0
			_tries[step] = int(_tries.get(step, 0)) + 1
			_burned[step] = true
			_go(step + 1)
			return
		var far := fps < goal * FAR_BELOW
		if fps_cap() > STEADY_FPS and (far or step >= EXTRAS):
			steady = true; _spared.clear()
			for i in _burned.size(): _burned[i] = i < 1
			_go(1)                       # the mirror picture stays off: it draws the street a second time
			return
		var to := mini(step + (HURRY if far else 1), LAST_STEP)
		var idle := gpu_ms > 0.0 and gpu_ms < GPU_BUSY * 1000.0 / maxf(fps, 1.0)
		for i in range(step + 1, LAST_STEP + 1):
			if i > to: break
			if idle and PIXEL_STEPS.has(i): _spared[i] = true; to = mini(to + 1, LAST_STEP)
		for i in range(step, to): _burned[i] = true
		_go(to)
	else:
		_slow_windows = 0
		_calm = _calm + WINDOW_S if fps >= goal * high_share else 0.0
		if _trying > 0:
			_trying += int(WINDOW_S)
			if _trying > 30: _trying = 0         # it holds
		if steady and _calm >= TRY_AFTER_S and step > 1 and _may_try(step - 1):
			_calm = 0.0
			_spared.erase(step)
			_trying = 1
			_go(step - 1)
		elif _calm >= CALM_S and step > 0 and not _burned[step - 1]:
			_calm = 0.0
			_spared.erase(step)
			_go(step - 1)

func _may_try(to: int) -> bool:
	if gpu_ms <= 0.0 or int(_tries.get(to, 0)) >= TRIES: return false
	var more: float = COST.get(step, 1.04)
	if PIXEL_STEPS.has(step) and not _spared.has(step): more = 1.0 / (PIXEL_STEPS[step] * PIXEL_STEPS[step])
	return gpu_ms * more < 1000.0 / fps_cap() * ROOM


func _go(to: int) -> void:
	step = to
	_remember()
	step_changed.emit(step)

func _recall() -> void:
	if memory_path == "" or _memory_key == "": return
	var f := ConfigFile.new()
	if f.load(memory_path) != OK or str(f.get_value("quality", "key", "")) != _memory_key: return
	step = clampi(int(f.get_value("quality", "step", 0)), 0, LAST_STEP)
	steady = bool(f.get_value("quality", "steady", false))
	for i: int in f.get_value("quality", "spared", []): _spared[i] = true
	_tries = f.get_value("quality", "tries", {})

func _remember() -> void:
	if memory_path == "" or _memory_key == "": return
	var f := ConfigFile.new()
	f.set_value("quality", "key", _memory_key)
	f.set_value("quality", "step", step)
	f.set_value("quality", "steady", steady)
	f.set_value("quality", "spared", _spared.keys())
	f.set_value("quality", "tries", _tries)
	var err := f.save(memory_path)
	if err != OK: push_error("QualityGovernor: cannot save %s (%s)" % [memory_path, error_string(err)])

func reflections_on(preset: int) -> bool: return preset >= 2 and step < 1
func motion_blur_on(preset: int) -> bool: return preset >= 1 and step < 2
func volumetrics_on(preset: int) -> bool: return preset >= 1 and step < 3
func fine_surfaces_on(preset: int) -> bool: return preset >= 1 and step < 8
func msaa_on(preset: int) -> bool: return preset >= 1 and step < 9
func level(preset: int) -> int: return maxi(0, preset - (0 if step < 6 else (1 if step < 9 else 2)))
func fps_cap() -> float: return minf(target_fps, STEADY_FPS) if steady else target_fps

## Height of the 3D picture in lines, for a screen of `screen_h` lines.
func lines(preset: int, screen_h: float) -> float:
	var p := clampi(preset, 0, 2)
	var most := minf(screen_h * SHARE[p], LINES[p]); var share := 1.0
	for i: int in PIXEL_STEPS: if step >= i and not _spared.has(i): share *= PIXEL_STEPS[i]
	return maxf(most * share, minf(FEWEST_LINES, most))
func render_scale(preset: int, screen_h: float) -> float: return lines(preset, screen_h) / maxf(screen_h, 1.0)
