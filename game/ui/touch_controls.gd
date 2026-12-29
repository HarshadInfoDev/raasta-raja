class_name TouchControls
extends Control
## Turns fingers, keys and tilt into a DriverInput. Every finger is tracked on its own, and values
## are written inside the input event itself, so the next physics tick already sees them.

signal horn_changed(on: bool)
signal indicator_changed(side: int)
signal camera_requested
signal pause_requested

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


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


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
	if mode == UiSettings.STEER_WHEEL:
		_zones["steer"] = Rect2(left, bottom - 280, 280, 280)
	elif mode == UiSettings.STEER_BUTTONS:
		_zones["steer_left"] = Rect2(left, bottom - 180, 158, 180)
		_zones["steer_right"] = Rect2(left + 174, bottom - 180, 158, 180)
	var ind_y := bottom - (396 if mode == UiSettings.STEER_WHEEL else 296 if mode == UiSettings.STEER_BUTTONS else 100)
	var ind_w := 132.0 if mode == UiSettings.STEER_WHEEL else 158.0
	var span := 280.0 if mode == UiSettings.STEER_WHEEL else 332.0
	_zones["ind_left"] = Rect2(left, ind_y, ind_w, 100)
	_zones["ind_right"] = Rect2(left + span - ind_w, ind_y, ind_w, 100)
	_zones["throttle"] = Rect2(right - 156, bottom - 250, 156, 250)
	_zones["brake"] = Rect2(right - 156 - 18 - 166, bottom - 190, 166, 190)
	_zones["horn"] = Rect2(right - 156 - 18 - 166, bottom - 190 - 16 - 104, 166, 104)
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


func zones() -> Dictionary:
	return _zones


func set_active(on: bool) -> void:
	if active == on: return
	active = on
	visible = on
	if not on: release_all()


func release_all() -> void:
	_finger_zone.clear()
	_keys.clear()
	_wheel_angle = 0.0
	_button_steer = 0.0
	driver_input.throttle = 0.0
	driver_input.brake = 0.0
	driver_input.steer = 0.0
	_set_horn(false)
	queue_redraw()


func _notification(what: int) -> void:
	# A call or the home gesture must never leave the throttle stuck open.
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_WM_WINDOW_FOCUS_OUT]:
		release_all()


func _input(event: InputEvent) -> void:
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
		KEY_L: driver_input.headlight = not driver_input.headlight
		KEY_C: camera_requested.emit()
		KEY_ESCAPE: pause_requested.emit()


func toggle_indicator(side: int) -> void:
	driver_input.indicator = 0 if driver_input.indicator == side else side
	_armed = false
	_blink = 0.0
	Haptics.play("tap")
	indicator_changed.emit(driver_input.indicator)
	queue_redraw()


func _write() -> void:
	driver_input.throttle = 1.0 if _is_held("throttle") or _keys.has("up") else 0.0
	driver_input.brake = 1.0 if _is_held("brake") or _keys.has("down") else 0.0
	_set_horn(_is_held("horn") or _keys.has("horn"))
	driver_input.steer = _steer_now()
	queue_redraw()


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
	var before := driver_input.steer
	if side != 0.0 or _button_steer != 0.0:
		var gain: float = settings.value("sensitivity")
		_button_steer = move_toward(_button_steer, side, BUTTON_RATE * gain * delta * (1.0 if side != 0.0 else 2.0))
	driver_input.steer = _steer_now()
	if not is_equal_approx(before, driver_input.steer): queue_redraw()
	# The indicator cancels itself after the turn, like a real switch.
	var ind := driver_input.indicator
	if ind != 0:
		if driver_input.steer * ind > 0.4: _armed = true
		elif _armed and absf(driver_input.steer) < 0.08: toggle_indicator(ind)
		var lit := fmod(_blink, 0.7) < 0.35
		_blink += delta
		if lit != (fmod(_blink, 0.7) < 0.35): queue_redraw()


func _draw() -> void:
	for z: String in _zones:
		var r: Rect2 = _zones[z]
		var held := _is_held(z)
		match z:
			"steer": _draw_wheel(r)
			"throttle": _draw_pedal(r, held or _keys.has("up"), tr("ui_throttle"), 5)
			"brake": _draw_pedal(r, held or _keys.has("down"), tr("ui_brake"), 3)
			"horn": _draw_pad(r, "horn", held or _keys.has("horn"), UiKit.MARIGOLD)
			"steer_left": _draw_pad(r, "left", held or _keys.has("left"), UiKit.MARIGOLD)
			"steer_right": _draw_pad(r, "right", held or _keys.has("right"), UiKit.MARIGOLD)
			"ind_left": _draw_indicator(r, -1)
			"ind_right": _draw_indicator(r, 1)


func _draw_pad(r: Rect2, icon_name: String, held: bool, hot: Color) -> void:
	draw_style_box(UiKit.framed(hot if held else Color(UiKit.INDIGO_DEEP, 0.78), Color(UiKit.IVORY, 0.85), 3, 18), r)
	var s := minf(r.size.x, r.size.y) * 0.52
	draw_texture_rect(UiKit.icon(icon_name), Rect2(r.get_center() - Vector2(s, s) * 0.5, Vector2(s, s)), false,
		UiKit.INDIGO_DEEP if held else UiKit.IVORY)


func _draw_indicator(r: Rect2, side: int) -> void:
	var on := driver_input.indicator == side
	var lit := on and fmod(_blink, 0.7) < 0.35
	draw_style_box(UiKit.framed(UiKit.MARIGOLD if lit else Color(UiKit.INDIGO_DEEP, 0.78),
		UiKit.MARIGOLD if on else Color(UiKit.IVORY, 0.55), 3, 18), r)
	# An open chevron, so it is not mistaken for the solid steering arrows.
	var c := r.get_center()
	var d := float(side)
	for off in [-13.0, 11.0]:
		draw_polyline(PackedVector2Array([c + Vector2((off - 9.0) * d, -22), c + Vector2((off + 11.0) * d, 0), c + Vector2((off - 9.0) * d, 22)]),
			UiKit.INDIGO_DEEP if lit else UiKit.MARIGOLD, 9.0, true)


func _draw_pedal(r: Rect2, held: bool, text: String, ribs: int) -> void:
	var fill := UiKit.MARIGOLD if held else Color(UiKit.INDIGO_DEEP, 0.78)
	var ink := UiKit.INDIGO_DEEP if held else UiKit.IVORY
	draw_style_box(UiKit.framed(fill, Color(UiKit.IVORY, 0.85), 3, 22), r)
	var gap := 22.0
	var top := r.position.y + 28.0
	for i in ribs:
		draw_line(Vector2(r.position.x + 32, top + i * gap), Vector2(r.end.x - 32, top + i * gap), Color(ink, 0.7), 8.0)
	var font := UiKit.bold_font()
	var fs := 32
	while fs > 22 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > r.size.x - 20: fs -= 1
	var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, Vector2(r.get_center().x - w * 0.5, r.end.y - 32), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, ink)


## A ring with a rickshaw handlebar across it, so the turn is easy to see at the edge of the eye.
func _draw_wheel(r: Rect2) -> void:
	var c := r.get_center()
	var held := _is_held("steer")
	var rad := r.size.x * 0.5 - 14.0
	draw_circle(c, rad + 12.0, Color(UiKit.INDIGO_DEEP, 0.5), true, -1.0, true)
	draw_arc(c, rad, 0, TAU, 72, Color(UiKit.IVORY, 0.9), 13.0, true)
	var shown := _wheel_angle if held else driver_input.steer * 60.0
	var a := deg_to_rad(shown)
	var x := Vector2.RIGHT.rotated(a)
	var y := Vector2.DOWN.rotated(a)
	var bar := PackedVector2Array([c - x * rad + y * 14.0, c - x * 52.0 + y * 6.0, c - x * 26.0 - y * 12.0,
		c + x * 26.0 - y * 12.0, c + x * 52.0 + y * 6.0, c + x * rad + y * 14.0])
	draw_polyline(bar, UiKit.IVORY, 13.0, true)
	for s: float in [-1.0, 1.0]:
		draw_line(c + x * s * (rad - 50.0) + y * 13.0, c + x * s * (rad + 8.0) + y * 14.0, UiKit.MARIGOLD if held else UiKit.INDIGO_LIFT, 28.0, true)
	draw_colored_polygon(PackedVector2Array([c - y * 42.0, c + x * 17.0 - y * 14.0, c + y * 14.0, c - x * 17.0 - y * 14.0]), UiKit.MARIGOLD)
