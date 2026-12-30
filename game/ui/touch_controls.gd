class_name TouchControls
extends Control
## Turns fingers, keys and tilt into a DriverInput. Every finger is tracked on its own, and values
## are written inside the input event itself, so the next physics tick already sees them.

signal horn_changed(on: bool)
signal indicator_changed(side: int)
signal camera_requested
signal pause_requested
signal looked(by: Vector2, zoom: float)   ## a free finger drags the view, two pinch it. by: shares of the screen height
signal look_ended

const WHEEL := 240.0
const WHEEL_TURN := 95.0     ## degrees of on-screen turn for full lock at sensitivity 1
const KICK := 0.3            ## steering given at once by a button press, the rest follows quickly
const BUTTON_RATE := 5.0     ## full steering per second for buttons and keys
const TILT_FULL := 28.0      ## degrees of phone roll for full lock at sensitivity 1
const TILT_DEAD := 2.0
const SLOP := 14.0
const SLIDES: Dictionary = {"throttle": "brake", "brake": "throttle", "steer_left": "steer_right", "steer_right": "steer_left"}

var driver_input := DriverInput.new()
var settings: UiSettings
var active := false          ## false while a phone screen or the pause menu is in front
var gravity_source := Callable()  ## tests supply a Vector3 here

var _zones: Dictionary = {}  ## name -> Rect2
var _finger_zone: Dictionary = {}  ## finger index -> zone name
var _keys: Dictionary = {}
var _wheel_angle := 0.0      ## degrees
var _wheel_grab := 0.0
var _button_steer := 0.0
var _armed := false          ## indicator has seen its turn begin
var _blink := 0.0
var _bar := Control.new()
var _look: Array = []
var _eyes: Dictionary = {}   ## fingers on the road itself: index -> place
var _sunk: Dictionary = {}  ## zone -> 0..1, how far the picture of the key has gone down
var _lights_mine := false    ## the player has used the switch; until day and night change it stays that way
var _lights_wanted := false
var bar_kind := "bar_auto":  ## picture on the steering disc: wheel_car, bar_auto or bar_bike
	set(v): bar_kind = v; _bar.queue_redraw()


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bar.draw.connect(_draw_bar)
	add_child(_bar)


func _ready() -> void:
	visible = active
	if settings == null: settings = UiSettings.shared()
	settings.changed.connect(func(_k: String) -> void: layout())
	resized.connect(layout)
	layout()


func layout() -> void:
	release_all()
	_zones.clear()
	var m := UiKit.safe_margins(get_viewport())
	var vs := size
	var bottom := vs.y - m.w
	var left := m.x
	var right := vs.x - m.z
	var mode: int = settings.value("steering")
	var span := WHEEL if mode == UiSettings.STEER_WHEEL else 292.0
	var above := 0.0
	if mode == UiSettings.STEER_WHEEL:
		_zones["steer"] = Rect2(left, bottom - WHEEL, WHEEL, WHEEL)
		above = WHEEL + 10.0
	elif mode == UiSettings.STEER_BUTTONS:
		_zones["steer_left"] = Rect2(left, bottom - 150, 140, 150)
		_zones["steer_right"] = Rect2(left + 152, bottom - 150, 140, 150)
		above = 160.0
	_zones["ind_left"] = Rect2(left, bottom - above - 96, 104, 96)
	_zones["ind_right"] = Rect2(left + span - 104, bottom - above - 96, 104, 96)
	_zones["throttle"] = Rect2(right - 140, bottom - 218, 140, 218)
	_zones["brake"] = Rect2(right - 140 - 12 - 156, bottom - 156, 156, 156)
	_zones["horn"] = Rect2(right - 140 - 12 - 156 + 24, bottom - 156 - 10 - 108, 108, 108)
	_zones["lights"] = Rect2(right - 118, bottom - 218 - 8 - 96, 96, 96)
	if settings.value("left_handed"):
		for z: String in _zones:
			# Left and right indicators and steering keys keep their order, the whole group moves.
			var r: Rect2 = _zones[z]
			var twin: String = {"ind_left": "ind_right", "steer_left": "steer_right"}.get(z, "")
			if twin == "" and z in ["ind_right", "steer_right"]: continue
			if twin != "":
				var r2: Rect2 = _zones[twin]
				var x := left + right - r2.end.x
				_zones[z] = Rect2(x, r.position.y, r.size.x, r.size.y)
				_zones[twin] = Rect2(left + right - r.end.x, r2.position.y, r2.size.x, r2.size.y)
			else: _zones[z] = Rect2(left + right - r.end.x, r.position.y, r.size.x, r.size.y)
	queue_redraw()
	_bar.queue_redraw()


func zones() -> Dictionary:
	return _zones


func set_active(on: bool) -> void:
	if active == on: return
	active = on
	visible = on
	if not on: release_all()


## How far the steering group reaches into the picture, for what stands beside it.
func steering_width() -> float: return (_zones["ind_right"] as Rect2).end.x - (_zones["ind_left"] as Rect2).position.x


func is_looking() -> bool: return not _eyes.is_empty()


func release_all() -> void:
	_finger_zone.clear()
	_eyes.clear()
	_keys.clear()
	_wheel_angle = 0.0
	_button_steer = 0.0
	driver_input.throttle = 0.0
	driver_input.brake = 0.0
	driver_input.steer = 0.0
	_set_horn(false)
	_refresh()


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED: queue_redraw()
	# A call or the home gesture must never leave the throttle stuck open.
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		release_all()


func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag: event = event.xformed_by(get_global_transform().affine_inverse())
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if not active: return
			var z := _zone_at(t.position)
			if z == "": return
			_finger_zone[t.index] = z
			_press(z, t.position)
			get_viewport().set_input_as_handled()
		elif _finger_zone.has(t.index):
			var z: String = _finger_zone[t.index]
			_finger_zone.erase(t.index)
			if z == "steer" and not _is_held("steer"): _wheel_angle = 0.0
			_write()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if not _finger_zone.has(d.index): return
		var z: String = _finger_zone[d.index]
		if z == "steer":
			var a := _angle_at(d.position)
			_wheel_angle = clampf(_wheel_angle + wrapf(a - _wheel_grab, -180.0, 180.0), -WHEEL_TURN * 1.6, WHEEL_TURN * 1.6)
			_wheel_grab = a
		elif SLIDES.has(z):  # a thumb may slide from one pedal to the other without lifting
			var other: String = SLIDES[z]
			if _zones.has(other) and (_zones[other] as Rect2).has_point(d.position):
				_finger_zone[d.index] = other
				if other.begins_with("steer"): _button_steer = KICK * (-1.0 if other == "steer_left" else 1.0)
		_write()
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and not (event as InputEventKey).echo:
		_key(event as InputEventKey)


## What no button and no key wanted: the road itself. One finger turns the view, two bring it closer.
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and active and _eyes.size() < 2: _eyes[touch.index] = touch.position
		elif not touch.pressed and _eyes.erase(touch.index) and _eyes.is_empty(): look_ended.emit()
	elif event is InputEventScreenDrag and _eyes.has((event as InputEventScreenDrag).index):
		var drag := event as InputEventScreenDrag
		var high := maxf(get_viewport_rect().size.y, 1.0)
		if _eyes.size() == 1: looked.emit((drag.position - (_eyes[drag.index] as Vector2)) / high, 1.0)
		else:
			var other := Vector2.ZERO
			for i: int in _eyes: if i != drag.index: other = _eyes[i]
			looked.emit(Vector2.ZERO, clampf(maxf(other.distance_to(_eyes[drag.index]), 20.0) / maxf(other.distance_to(drag.position), 20.0), 0.8, 1.25))
		_eyes[drag.index] = drag.position


func _zone_at(p: Vector2) -> String:
	var best := ""
	var best_d := INF
	for z: String in _zones:
		var r: Rect2 = _zones[z]
		if not r.grow(SLOP).has_point(p): continue
		var d := p.distance_squared_to(p.clamp(r.position, r.end))
		if d < best_d or (d == best_d and p.distance_to(r.get_center()) < p.distance_to((_zones[best] as Rect2).get_center())):
			best = z
			best_d = d
	return best


func _press(z: String, p: Vector2) -> void:
	match z:
		"steer": _wheel_grab = _angle_at(p)
		"steer_left": _button_steer = -KICK
		"steer_right": _button_steer = KICK
		"ind_left": toggle_indicator(-1)
		"ind_right": toggle_indicator(1)
		"horn": Haptics.play("horn")
		"lights": toggle_lights()
		_: Haptics.play("tap")
	_write()


func _angle_at(p: Vector2) -> float:
	return rad_to_deg((p - (_zones["steer"] as Rect2).get_center()).angle())


func _is_held(z: String) -> bool:
	return _finger_zone.values().has(z)


func _key(k: InputEventKey) -> void:
	if not active and k.pressed: return
	var code := k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
	var action: String = {KEY_W: "up", KEY_UP: "up", KEY_S: "down", KEY_DOWN: "down", KEY_SPACE: "down",
		KEY_A: "left", KEY_LEFT: "left", KEY_D: "right", KEY_RIGHT: "right", KEY_H: "horn"}.get(code, "")
	if action != "":
		if k.pressed: _keys[action] = true
		else: _keys.erase(action)
		if k.pressed and action in ["left", "right"]: _button_steer = KICK * (-1.0 if action == "left" else 1.0)
		_write()
		return
	if not k.pressed: return
	match code:
		KEY_Q: toggle_indicator(-1)
		KEY_E: toggle_indicator(1)
		KEY_L: toggle_lights()
		KEY_C: camera_requested.emit()
		KEY_ESCAPE: pause_requested.emit()


func toggle_indicator(side: int) -> void:
	driver_input.indicator = 0 if driver_input.indicator == side else side
	_armed = false
	_blink = 0.0
	Haptics.play("tap")
	indicator_changed.emit(driver_input.indicator)
	_refresh()


func toggle_lights() -> void:
	_lights_mine = true
	driver_input.headlight = not driver_input.headlight
	Haptics.play("tap")
	_refresh()


## The lamps follow the dark by themselves until the player uses the switch, and again after the next dusk or dawn.
func auto_lights(dark: bool) -> void:
	if dark != _lights_wanted: _lights_mine = false
	_lights_wanted = dark
	if not _lights_mine: driver_input.headlight = dark


func _write() -> void:
	driver_input.throttle = 1.0 if _is_held("throttle") or _keys.has("up") else 0.0
	driver_input.brake = 1.0 if _is_held("brake") or _keys.has("down") else 0.0
	_set_horn(_is_held("horn") or _keys.has("horn"))
	driver_input.steer = _steer_now()
	_refresh()


func _set_horn(on: bool) -> void:
	if driver_input.horn == on: return
	driver_input.horn = on
	horn_changed.emit(on)


func _steer_now() -> float:
	var gain: float = settings.value("sensitivity") if settings != null else 1.0
	var out := 0.0
	if _button_side() != 0.0 or _button_steer != 0.0: out = _button_steer
	elif _is_held("steer"): out = _wheel_angle / WHEEL_TURN * gain
	elif settings != null and settings.value("steering") == UiSettings.STEER_TILT and active: out = _tilt() * gain
	return clampf(out, -1.0, 1.0)


func _button_side() -> float:
	var l := _is_held("steer_left") or _keys.has("left")
	var r := _is_held("steer_right") or _keys.has("right")
	return float(r) - float(l)


func _tilt() -> float:
	var g: Vector3 = gravity_source.call() if gravity_source.is_valid() else Input.get_gravity()
	if g.length() < 1.0: return 0.0
	var roll := rad_to_deg(atan2(g.x, Vector2(g.y, g.z).length()))
	return signf(roll) * maxf(absf(roll) - TILT_DEAD, 0.0) / (TILT_FULL - TILT_DEAD)


func _physics_process(delta: float) -> void:
	if not active: return
	var side := _button_side()
	if side != 0.0 or _button_steer != 0.0:
		var gain: float = settings.value("sensitivity")
		_button_steer = move_toward(_button_steer, side, BUTTON_RATE * gain * delta * (1.0 if side != 0.0 else 2.0))
	driver_input.steer = _steer_now()
	# The indicator cancels itself after the turn, like a real switch.
	var ind := driver_input.indicator
	if ind != 0:
		if driver_input.steer * ind > 0.4: _armed = true
		elif _armed and absf(driver_input.steer) < 0.08: toggle_indicator(ind)
		_blink += delta
	_refresh()


## Redraws only when a pad looks different, not on every movement of the handlebar.
func _refresh() -> void:
	var held := _is_held("steer")
	_bar.rotation = deg_to_rad(_wheel_angle if held else driver_input.steer * 60.0)
	var look := [_finger_zone.values(), _keys.keys(), driver_input.indicator, _lit(), driver_input.headlight]
	if look == _look: return
	_look = look
	queue_redraw()
	_bar.queue_redraw()


func _lit() -> bool:
	return driver_input.indicator != 0 and fmod(_blink, 0.7) < 0.35


## The keys go down and come up again in a few frames; only then are they drawn anew.
func _process(delta: float) -> void:
	var moved := false
	for z: String in _zones:
		if z == "steer": continue           # only its picture turns
		var want := 1.0 if _hot(z) else 0.0
		var now: float = _sunk.get(z, 0.0)
		if now == want: continue
		_sunk[z] = move_toward(now, want, delta * (14.0 if want > now else 7.0))
		moved = true
	if moved: queue_redraw()


## Glass first, in one mesh, then the pictures from the two sheets.
func _draw() -> void:
	var m := UiMesh.new()
	_bar.visible = _zones.has("steer")
	for z: String in _zones:
		var r: Rect2 = _zones[z]
		match z:
			"steer": _bar.position = r.get_center()
			"throttle", "brake": pass
			"ind_left": _add_indicator(m, r, -1)
			"ind_right": _add_indicator(m, r, 1)
			"steer_left", "steer_right": m.glass(_down(z, r.grow(-3.0)), 30.0, UiKit.GLASS.lerp(UiKit.MARIGOLD, _sunk.get(z, 0.0)))
			_:
				var c := r.get_center()
				var rad: float = (minf(r.size.x, r.size.y) * 0.5 - 6.0) * (1.0 - 0.06 * _sunk.get(z, 0.0))
				m.glass(Rect2(c - Vector2.ONE * rad, Vector2.ONE * rad * 2.0), rad, UiKit.GLASS.lerp(UiKit.MARIGOLD, _sunk.get(z, 0.0)))
				if z == "lights" and driver_input.headlight: m.arc(c, rad - 5.0, 0, TAU, 40, 3.5, Color("7FE3A8"))
	m.draw(self)
	for pair: Array in [["horn", "horn", 0.50], ["lights", "lights", 0.44], ["steer_left", "left", 0.50], ["steer_right", "right", 0.50]]:
		if not _zones.has(pair[0]): continue
		var r: Rect2 = _zones[pair[0]]
		var s := minf(r.size.x, r.size.y) * float(pair[2])
		var ink := Color("7FE3A8") if pair[0] == "lights" and driver_input.headlight else UiKit.IVORY
		draw_texture_rect(UiKit.icon(pair[1]), Rect2(r.get_center() - Vector2(s, s) * 0.5, Vector2(s, s)), false, ink.lerp(UiKit.INDIGO_DEEP, _sunk.get(pair[0], 0.0)))
	_draw_pedal("throttle", "pedal_go", "ui_throttle", Color("7FE3A8"))
	_draw_pedal("brake", "pedal_stop", "ui_brake", Color("FF7484"))


func _hot(z: String) -> bool:
	return _is_held(z) or _keys.has({"throttle": "up", "brake": "down", "horn": "horn", "steer_left": "left", "steer_right": "right"}.get(z, ""))


func _down(z: String, r: Rect2) -> Rect2:
	var k: float = 1.0 - 0.05 * _sunk.get(z, 0.0)
	return Rect2(r.get_center() - r.size * k * 0.5, r.size * k)


func _add_indicator(m: UiMesh, r: Rect2, side: int) -> void:
	var on := driver_input.indicator == side
	var lit := on and _lit()
	var c := r.get_center()
	m.glass(Rect2(c - Vector2(46, 36), Vector2(92, 72)), 30.0, Color("23C274") if lit else UiKit.GLASS, Color("23C274") if on else UiKit.GLASS_LINE)
	var d := float(side)                         # the open arrow of a real switch
	var ink := UiKit.IVORY if lit or not on else Color("7FE3A8")
	m.poly(PackedVector2Array([c + Vector2(26 * d, 0), c + Vector2(2 * d, -22), c + Vector2(2 * d, -9), c + Vector2(-24 * d, -9), c + Vector2(-24 * d, 9), c + Vector2(2 * d, 9), c + Vector2(2 * d, 22)]), ink)


## A pedal goes down into the floor: it gets smaller and a line of light says that it is on.
func _draw_pedal(z: String, art: String, word: String, light: Color) -> void:
	if not _zones.has(z): return
	var p: float = _sunk.get(z, 0.0)
	var r: Rect2 = _zones[z]
	var cell: Rect2 = UiKit.HUD_CELLS[art]
	var pic: Vector2 = r.size * Vector2(cell.size.x / (cell.size.x - 30.0), cell.size.y / (cell.size.y - 30.0)) * (1.0 - 0.055 * p)
	draw_texture_rect(UiKit.hud_art(art), Rect2(r.get_center() - pic * 0.5 + Vector2(0, 3.0 * p), pic), false, Color.WHITE.lerp(Color(0.80, 0.82, 0.90), p))
	var k := 1.0 - 0.055 * p
	var m := UiMesh.new()
	var bar := Rect2(r.get_center().x - 24.0, r.get_center().y + (r.size.y * 0.5 - 20.0) * k, 48, 5)
	m.plate(bar, light if p > 0.01 else Color(1, 1, 1, 0.20), 2.5)
	m.draw(self)
	_write_word(r, tr(word), light.lerp(UiKit.IVORY, 0.35 if p > 0.5 else 1.0), r.get_center().y + (r.size.y * 0.5 - 29.0) * k)


func _write_word(r: Rect2, text: String, ink: Color, y: float) -> void:
	var font := UiKit.bold_font()
	var fs := 25
	while fs > 18 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 34: fs -= 1
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, Vector2(r.get_center().x - w * 0.5, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


## The steering itself, as this vehicle has it. It only rotates, so it is drawn once.
func _draw_bar() -> void:
	if not _zones.has("steer"): return
	var w := (_zones["steer"] as Rect2).size.x * 480.0 / 460.0
	_bar.draw_texture_rect(UiKit.hud_art(bar_kind), Rect2(-w * 0.5, -w * 0.5, w, w), false, Color(1, 1, 1, 0.96))
