class_name Hud
extends CanvasLayer
## Everything on the glass while driving. The upper part of the picture belongs to the road and its signals: only one
## slim strip stands there. Steering, map, instrument and pedals share the lower edge, over the own vehicle.
## Owner: call bind() once, after RideManager.setup(). The HUD never ticks the RideManager.

signal camera_changed(mode: int)
signal exit_to_title
signal speed_test           ## the player wants to know how fast this phone is
signal paused_changed(paused: bool)
signal rerouted             ## the driver has left the route and a new one was made

const GUIDE_EVERY := 0.2
const REROUTE_EVERY := 1.5
const AUTO_BRAKE_ABOVE := 0.4   ## m/s, while a phone page covers the pedals
const SAYS := {"passenger": "ui_says_passenger", "pedestrian": "ui_says_pedestrian", "traffic": "ui_says_traffic", "shopkeeper": "ui_says_shopkeeper"}
const LINGER := 0.5             ## seconds the green OTP stays before the page closes

var driver_input: DriverInput:
	get: return controls.driver_input

var settings: UiSettings
var controls := TouchControls.new()
var minimap := MiniMap.new()
var turn_card := TurnCard.new()
var meter := MeterPlate.new()
var signal_chip := SignalChip.new()
var picker := CameraPicker.new()
var offer := OfferCard.new()
var phone := PhonePanel.new()
var notices := Notices.new()
var memo_slip := MemoSlip.new()
var bubble := SpeechBubble.new()
var wish := WishTag.new()
var first_steps: FirstSteps      ## only during the very first ride
var pause_menu := PauseMenu.new()
var pause_button: KitButton
var camera_button: KitButton
var phone_button: KitButton
var guide := TurnGuide.new()

var _vehicle: RideVehicle
var _rides: RideManager
var _world: Node
var _root := Control.new()
var _rules: TrafficRules
var _garage: Garage
var _state: int = -1
var _guide_in := 0.0
var _reroute_in := 0.0
var _target := Vector3.INF
var _linger := 0.0
var _last_line: Array = []  ## key, args


func _init() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS


func _ready() -> void:
	UiText.ensure_loaded()
	if settings == null: settings = UiSettings.shared()
	settings.apply(get_viewport())
	settings.changed.connect(_on_setting)
	get_tree().quit_on_go_back = false
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.theme = UiKit.theme()
	add_child(_root)
	controls.settings = settings
	for c: Control in [controls, minimap, turn_card, signal_chip, meter, notices, bubble, memo_slip, wish]: _root.add_child(c)
	pause_button = KitButton.make("", "HudButton", "pause")
	camera_button = KitButton.make("", "HudButton", "camera")
	phone_button = KitButton.make("", "HudButton", "phone")
	for b: KitButton in [camera_button, pause_button, phone_button]:
		_root.add_child(b)
		b.size = Vector2(96, 96)  # after it has its theme, or the raw icon size sticks
	_root.add_child(picker)
	_root.add_child(offer)
	_root.add_child(phone)
	pause_menu.settings_view.settings = settings
	_root.add_child(pause_menu)
	minimap.guide = guide
	pause_button.pressed.connect(set_paused.bind(true))
	camera_button.pressed.connect(toggle_camera)
	camera_button.held.connect(func() -> void: picker.open(_camera_mode()))
	picker.picked.connect(set_camera)
	controls.looked.connect(func(by: Vector2, pinch: float) -> void: _tell_camera(&"look_by", [by, pinch]))
	controls.look_ended.connect(func() -> void:
		_tell_camera(&"look_released", [])
		var cam := get_viewport().get_camera_3d()
		if cam != null and &"zoom" in cam: settings.put("camera_distance", snappedf(cam.get(&"zoom"), 0.01)))
	phone_button.pressed.connect(_on_phone_button)
	pause_menu.resumed.connect(set_paused.bind(false))
	pause_menu.exit_pressed.connect(func() -> void:
		set_paused(false)
		exit_to_title.emit())
	pause_menu.test_pressed.connect(func() -> void:
		set_paused(false)
		speed_test.emit())
	controls.camera_requested.connect(toggle_camera)
	controls.pause_requested.connect(set_paused.bind(true))
	controls.horn_changed.connect(func(on: bool) -> void: Bus.horn_pressed.emit(on))
	Bus.toast.connect(show_toast)
	get_viewport().size_changed.connect(layout)
	layout()


func bind(vehicle: RideVehicle, rides: RideManager, world: Node) -> void:
	if _rides != null:
		push_error("Hud: bind() was called twice")
		return
	_vehicle = vehicle
	_rides = rides
	_world = world
	vehicle.input = driver_input
	vehicle.collided.connect(func(s: float) -> void: Haptics.play("hit" if s > 1.5 else "bump_big"))
	vehicle.bumped.connect(func(s: float) -> void: Haptics.play("bump_big" if s > 1.5 else "bump"))
	offer.setup(rides)
	phone.settings_view.settings = settings
	phone.setup(rides)
	phone.home.went_online.connect(func() -> void: close_phone())
	phone.closed.connect(close_phone)
	rides.state_changed.connect(_on_state)
	rides.passenger_said.connect(_on_said)
	rides.ride_ended.connect(_on_ended)
	var spec := vehicle.spec
	if spec != null:
		controls.bar_kind = "wheel_car" if spec.id == "car" else ("bar_bike" if spec.kind == VehicleSpec.Kind.BIKE else "bar_auto")
		meter.top_kmh = spec.top_speed_kmh * 1.05
		meter.electric = spec.electric
	if world is CityWorld: minimap.streets = (world as CityWorld).layout
	layout()
	_on_state(rides.state, rides.ride)


## Speed limit and the next signal come from the one who also writes the memos.
func watch(rules: TrafficRules) -> void: _rules = rules


func layout() -> void:
	if not is_inside_tree(): return
	UiKit.zoom = UiKit.hud_zoom(get_viewport(), settings.value("hud_size"))
	_root.scale = Vector2.ONE * UiKit.zoom
	_root.size = get_viewport().get_visible_rect().size / UiKit.zoom
	var m := UiKit.safe_margins(get_viewport())
	UiMesh.px = 1.0 / maxf(get_viewport().get_screen_transform().get_scale().x * UiKit.zoom, 0.1)
	var vs := _root.size
	var lefty: bool = settings.value("left_handed")
	var put := func(c: Control, x: float, y: float) -> void:
		c.position = Vector2((vs.x - m.z - (x - m.x) - c.size.x) if lefty else x, y)
	var right := vs.x - m.z
	var foot := vs.y - m.w
	# the strip at the top
	put.call(turn_card, m.x, m.y)
	put.call(signal_chip, m.x + TurnCard.WIDE.x + 12.0, m.y)
	put.call(phone_button, right - 96.0, m.y)
	put.call(camera_button, right - 96.0 * 2, m.y)
	if phone.visible: put.call(pause_button, right - PhonePanel.WIDTH - 16.0 - 96.0, foot - 96.0)
	else: put.call(pause_button, right - 96.0 * 3, m.y)
	picker.place(Vector2(m.x if lefty else right, m.y + 98.0), not lefty)
	# the lower edge
	var beside := m.x + controls.steering_width() + 18.0
	put.call(minimap, m.x if phone.visible else beside, foot - MiniMap.WIDTH)
	meter.position = Vector2((vs.x - meter.size.x) * 0.5, foot - meter.size.y)
	if _rides != null:
		phone.place(Vector2(m.x if lefty else right - PhonePanel.WIDTH, m.y), minf(vs.y - m.y - m.w, 760.0))
		offer.place(Vector2(vs.x * 0.5, foot))
	var asking := offer.visible
	var covered := phone.visible and Rect2(meter.position, meter.size).intersects(Rect2(phone.position, phone.size))
	meter.visible = not asking and not covered
	minimap.visible = not asking
	_place_talk()


## What is said stands low, left and right of the instrument; notes of the game run through the strip at the top.
## The memo slip hangs under the top buttons, or under the turn strip while the phone is there.
func _place_talk() -> void:
	var m := UiKit.safe_margins(get_viewport())
	var vs := _root.size
	var lefty: bool = settings.value("left_handed")
	var on_left := lefty != phone.visible
	memo_slip.from_left = on_left
	memo_slip.position = Vector2(m.x if on_left else vs.x - m.z - MemoSlip.WIDTH, m.y + (150.0 if phone.visible else 100.0))
	# the driver and people outside: over the map
	var map := Rect2(minimap.position, minimap.size)
	var edge := map.end.x if lefty else map.position.x
	var room := edge - vs.x * 0.60 if lefty else vs.x * 0.40 - edge
	bubble.place(Vector2(edge, (offer.position.y if offer.visible else map.position.y) - 10.0), clampf(room, 250.0, 360.0), not lefty)
	# the passenger: on the other side of the instrument, or beside the phone
	var side := meter.position.x - 12.0 if lefty else meter.position.x + meter.size.x + 12.0
	var pedals: Rect2 = controls.zones()["brake"]
	var wide := (side - pedals.end.x if lefty else pedals.position.x - side) - 12.0
	var low := vs.y - m.w
	if phone.visible:
		side = phone.position.x + phone.size.x + 18.0 if lefty else phone.position.x - 18.0
		notices.place(_strip(m, vs, lefty), Vector2(side, meter.position.y - 12.0), 340.0, lefty)
	else: notices.place(_strip(m, vs, lefty), Vector2(side, low), clampf(wide, 210.0, 340.0), not lefty)


## Free room at the top between the turn strip with its signal and the buttons.
func _strip(m: Vector4, vs: Vector2, lefty: bool) -> Rect2:
	var a := m.x + TurnCard.WIDE.x + SignalChip.WIDE.x + 28.0
	var b := vs.x - m.z - 96.0 * 3 - 12.0
	if phone.visible: b = vs.x - m.z - PhonePanel.WIDTH - 18.0
	if b - a < 320.0: a = b - 320.0
	return Rect2(vs.x - b if lefty else a, m.y, b - a, 60.0)


## The goals of the day: on the phone's money page, and a short note when something happens.
func show_goals(goals: DailyGoals) -> void:
	phone.earnings.show_goals(goals)
	goals.step.connect(func(g: DailyGoals.Goal) -> void: show_toast("ui_goal_step", {"goal": PhoneEarnings.goal_text(g), "now": PhoneEarnings.goal_state(g)}))
	goals.done.connect(func(g: DailyGoals.Goal) -> void:
		show_toast("ui_goal_done", {"goal": PhoneEarnings.goal_text(g), "sum": UiText.money(g.reward_paise, false)})
		Haptics.play("accepted"))
	goals.failed.connect(func(g: DailyGoals.Goal) -> void: show_toast("ui_goal_failed", {"goal": PhoneEarnings.goal_text(g)}))
	goals.record.connect(func(p: int) -> void: show_toast("ui_goal_record", {"sum": UiText.money(p, false)}))


## The garage on the phone, and a note when the vehicle wants something.
func show_garage(garage: Garage) -> void:
	_garage = garage
	phone.garage.show_garage(garage)
	garage.fuel_low.connect(show_toast.bind("ui_charge_low" if garage.is_electric() else "ui_fuel_low", {}))
	garage.fuel_empty.connect(show_toast.bind("ui_charge_empty" if garage.is_electric() else "ui_fuel_empty", {}))
	garage.worn.connect(show_toast.bind("ui_worn", {}))


## Hints for somebody who has never driven before.
func teach() -> void:
	if first_steps != null or not settings.value("first_steps"): return
	first_steps = FirstSteps.new()
	_root.add_child(first_steps)
	_root.move_child(first_steps, offer.get_index())
	first_steps.begin(_vehicle, _rides)
	first_steps.finished.connect(func() -> void:
		settings.put("first_steps", false)
		first_steps.queue_free()
		first_steps = null)


## Special wishes of passengers, and the driver's level.
func show_missions(special: SpecialRides, career: Career) -> void:
	special.done.connect(func(r: Ride) -> void: show_toast("ui_wish_done", {"sum": UiText.money(r.special_paise, false)}))
	special.failed.connect(func(_r: Ride) -> void: show_toast("ui_wish_failed", {}))
	phone.home.career = career
	career.level_up.connect(func(level: int, prize: int) -> void:
		show_toast("ui_level_up", {"n": level, "title": PhoneHome.title_of(level), "sum": UiText.money(prize, false)})
		Haptics.play("accepted"))


## A pursuit by the police is announced, so that nobody wonders what the siren wants.
func show_chase(chase: PoliceChase) -> void:
	chase.began.connect(show_toast.bind("ui_chase_on", {}))
	chase.ended.connect(func(how: String) -> void: if how == "called_off": show_toast("ui_chase_off", {}))


## A traffic memo as a paper slip, for a few seconds.
func show_memo(memo: Memo) -> void:
	memo_slip.show_memo(memo)
	_place_talk()
	Haptics.play("wrong")


## Subtitle of a spoken line. The passenger's go where the passenger's messages are, all others into the bubble.
func voice_says(role: String, who: String, text: String, seconds: float) -> void:
	if role == "passenger" and not notices.pinned:
		phone.rating.last_line = text
		phone.trip.last_line = text
		if phone.current == phone.rating or phone.current == phone.trip: phone.refresh()
		if phone.current == phone.rating: return
		_last_line = []
		notices.say(who, text)
		return
	# The driver has the bubble first: strangers do not wipe out what the driver is just saying.
	if role != "driver" and bubble.is_drivers(): return
	bubble.say(text, seconds, "" if role == "driver" else (who if who != "" else tr(SAYS.get(role, ""))))
	_place_talk()


func _on_setting(key: String) -> void:
	match key:
		"language": UiText.set_language(settings.value("language"))
		"graphics": settings.apply_graphics(get_viewport())
		"left_handed", "hud_size", "steering": layout()
		"camera_distance", "camera_lens": _apply_shake()
		"camera_shake": _apply_shake()
		_: if key.begins_with("volume_"): settings.apply_volume(key)


# --- Ride state ---

func _on_state(s: int, _ride: Ride) -> void:
	var before := _state
	_state = s
	_target = Vector3.INF
	var stop := _rides.target_stop()
	if not stop.is_empty(): _target = stop.position
	_reroute_in = 0.0
	_guide_in = 0.0
	if before == RideManager.State.OTP and s == RideManager.State.BOARDING and phone.visible:
		_linger = LINGER
	else:
		_linger = 0.0
		_show_for_state()
	if s == RideManager.State.OFFERED: Haptics.play("request")
	_refresh_texts()


func _show_for_state() -> void:
	if _state != RideManager.State.OFFERED: offer.shut()
	match _state:
		RideManager.State.OFFLINE: open_phone(phone.home)
		RideManager.State.OFFERED:
			notices.clear_chat()
			close_phone()
			offer.open()
		RideManager.State.OTP: open_phone(phone.otp, true)
		RideManager.State.PAYMENT: open_phone(phone.payment, true)
		RideManager.State.RATING:
			notices.clear_chat()
			open_phone(phone.rating, true)
		_:
			if notices.pinned: notices.clear_chat()
			# also when the game resumes a saved ride: nothing has opened or closed the phone yet
			if phone.modal or phone.current == phone.home or not phone.visible: close_phone()
			else: phone.refresh()
	layout()


func open_phone(page: PhoneScreen, modal: bool = false) -> void:
	controls.set_active(false)
	phone_button.visible = false
	camera_button.visible = false
	phone.open(page, modal, not settings.value("left_handed"))
	layout()


func close_phone() -> void:
	phone.shut()
	phone_button.visible = true
	camera_button.visible = true
	controls.set_active(not get_tree().paused)
	layout()


func _on_phone_button() -> void:
	open_phone(phone.trip if _rides.ride != null else phone.home)


func _on_said(key: String, args: Dictionary) -> void:
	var line := RideDialogue.text(key, args)
	phone.trip.last_line = line
	phone.rating.last_line = line
	if phone.current == phone.rating or phone.current == phone.trip:
		phone.refresh()
		if phone.current == phone.rating: return
	var who := _rides.ride.passenger_name if _rides.ride != null else ""
	_last_line = [key, args]
	notices.say(who, line, _state == RideManager.State.OTP)


func _on_ended(_ride: Ride, reason: int) -> void:
	phone.trip.last_line = ""
	match reason:
		RideManager.End.TIMED_OUT: show_toast("ui_end_missed", {})
		RideManager.End.PASSENGER_CANCELLED: show_toast("ui_end_passenger", {})
		RideManager.End.DRIVER_CANCELLED: show_toast("ui_end_driver", {})


func show_toast(message_key: String, args: Dictionary) -> void:
	notices.toast(UiText.t(message_key, args))


# --- Pause and camera ---

func set_paused(on: bool) -> void:
	if get_tree().paused == on: return
	get_tree().paused = on
	pause_menu.visible = on
	pause_menu.exit.visible = not exit_to_title.get_connections().is_empty()
	pause_menu.test.visible = not speed_test.get_connections().is_empty() and _rides != null and _rides.ride == null
	controls.set_active(not on and not phone.visible)
	paused_changed.emit(on)


func toggle_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not (&"mode" in cam):
		push_error("Hud: the active camera has no 'mode' to switch")
		return
	set_camera(cam.call(&"next_mode") if cam.has_method(&"next_mode") else 1 - int(cam.get(&"mode")))


func set_camera(to: int) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or not (&"mode" in cam): return
	cam.set(&"mode", to)
	picker.show_name(to)
	camera_changed.emit(to)


func _camera_mode() -> int:
	var cam := get_viewport().get_camera_3d()
	return int(cam.get(&"mode")) if cam != null and &"mode" in cam else 0


func _tell_camera(what: StringName, args: Array) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam != null and cam.has_method(what): cam.callv(what, args)


## The camera can be swapped at any time, so the setting is handed to whichever one is active.
func _apply_shake() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null: return
	if &"shake_enabled" in cam: cam.set(&"shake_enabled", settings.value("camera_shake"))
	if &"fov_wish" in cam: cam.set(&"fov_wish", settings.value("camera_lens"))
	if &"zoom" in cam and not controls.is_looking(): cam.set(&"zoom", settings.value("camera_distance"))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST: go_back()
	elif what == NOTIFICATION_APPLICATION_PAUSED and _rides != null and is_inside_tree(): set_paused(true)
	elif what == NOTIFICATION_TRANSLATION_CHANGED and _rides != null: _refresh_texts()


func go_back() -> void:
	if get_tree().paused: set_paused(false)
	elif phone.visible and not phone.modal and _state != RideManager.State.OFFLINE: close_phone()
	else: set_paused(true)


# --- Every frame ---

func _physics_process(_delta: float) -> void:
	if _vehicle == null or not phone.visible or get_tree().paused: return
	# The pedals are hidden, so the vehicle is brought to a gentle stop. Braking on would reverse it.
	driver_input.brake = 0.6 if _vehicle.speed_mps > AUTO_BRAKE_ABOVE else 0.0


func _process(delta: float) -> void:
	if _rides == null or get_tree().paused: return
	if _linger > 0.0:
		_linger -= delta
		if _linger <= 0.0: _show_for_state()
	meter.show_speed(absf(_vehicle.speed_mps) * 3.6)
	if first_steps != null:
		var middle := _root.size.x * 0.5
		if phone.visible: middle = _root.size.x - middle if settings.value("left_handed") else _root.size.x * 0.40
		first_steps.tick(delta, phone.visible or offer.visible, Vector2(middle, meter.position.y - 12.0))
	_guide_in -= delta
	_reroute_in -= delta
	if _guide_in <= 0.0:
		_guide_in = GUIDE_EVERY
		_guide()
	if minimap.visible:
		minimap.follow(_vehicle.get_global_transform_interpolated())


func _guide() -> void:
	_apply_shake()
	var info := {"turn": "none", "distance": 0.0, "remaining": 0.0, "off_route": false}
	if _target != Vector3.INF and _state in [RideManager.State.TO_PICKUP, RideManager.State.DRIVING]:
		if minimap.stop != _target or guide.route.is_empty(): _reroute()
		info = guide.update(_vehicle.global_position)
		if info.off_route and _reroute_in <= 0.0:
			_reroute()
			info = guide.update(_vehicle.global_position)
			rerouted.emit()
	else: guide.set_route(PackedVector3Array())
	minimap.has_stop = _target != Vector3.INF
	minimap.show_until(info.distance)
	var road := _rules.ahead() if _rules != null else {}
	meter.show_limit(int(road.get("limit", 0)))
	signal_chip.show_ahead(road if not phone.visible and not get_tree().paused else {})
	meter.lights = driver_input.headlight
	if _garage != null: meter.show_fuel(_garage.mine.fuel)
	var place := ""
	var stop := _rides.target_stop()
	if not stop.is_empty(): place = tr(stop.name_key)
	wish.ride(_rides)
	wish.position = Vector2(turn_card.position.x, turn_card.position.y + turn_card.size.y + 8.0)
	if settings.value("left_handed"): wish.position.x = turn_card.position.x + turn_card.size.x - wish.size.x
	wish.visible = wish.visible and turn_card.visible and not phone.visible
	turn_card.show_state(info.turn, UiText.distance(info.distance) if info.turn != "none" else "", _status_text(), place)


func _reroute() -> void:
	_reroute_in = REROUTE_EVERY
	minimap.stop = _target
	var graph: Object = _world.get(&"graph")
	if graph == null:
		push_error("Hud: world has no road graph")
		return
	# RoadGraph can take the heading too, which avoids routes that begin with a U-turn on the spot.
	if graph.get_method_argument_count(&"find_route") >= 3:
		guide.set_route(graph.call(&"find_route", _vehicle.global_position, _target, -_vehicle.global_basis.z))
	else: guide.set_route(graph.call(&"find_route", _vehicle.global_position, _target))


func _status_text() -> String:
	var who := PhoneScreen.first_name(_rides.ride.passenger_name) if _rides.ride != null else ""
	match _state:
		RideManager.State.OFFLINE: return tr("ui_st_offline")
		RideManager.State.TO_PICKUP: return UiText.t("ui_st_to_pickup", {"name": who})
		RideManager.State.WAITING: return UiText.t("ui_st_waiting", {"name": who})
		RideManager.State.OTP: return tr("ui_st_otp")
		RideManager.State.BOARDING: return UiText.t("ui_st_boarding", {"name": who})
		RideManager.State.DRIVING: return UiText.t("ui_st_driving", {"name": who})
		RideManager.State.ARRIVED: return tr("ui_st_arrived")
		RideManager.State.PAYMENT: return tr("ui_st_payment")
		RideManager.State.RATING: return tr("ui_st_done")
	return tr("ui_st_online")


func _refresh_texts() -> void:
	if not is_inside_tree(): return
	var r := _rides.ride
	var tint := UiKit.LEAF
	if _state == RideManager.State.OFFLINE: tint = UiKit.INK_SOFT
	elif _state <= RideManager.State.OFFERED: tint = UiKit.KITE
	meter.show_flag(PhoneHome.flag_key(_state), tint)
	var paise := 0
	if r != null: paise = r.fare.total_due_paise() if r.fare != null else r.fare_estimate_paise
	meter.fare.show_value(paise)
	_guide_in = 0.0
	if notices.chat_box.visible and not _last_line.is_empty(): notices.chat_label.text = RideDialogue.text(_last_line[0], _last_line[1])


func _exit_tree() -> void:
	UiKit.zoom = 1.0
	get_tree().paused = false
