extends Node3D
## Joins the areas: title, city, vehicle, people, ride loop, HUD, sound, weather and automatic quality.

const DAY_MINUTES := 48.0
const VEHICLES := {"auto": "res://vehicles/auto_rickshaw.tscn", "bike": "res://vehicles/bike.tscn"}
const CITY_PACK := "res://world/packs/sabarpur.tres"
const SAVE_PATH := "user://raasta_raja_save.json"
const STUCK_S := 3.0

var world: CityWorld
var vehicle: RideVehicle
var rides: RideManager
var hud: Hud
var camera: ChaseCamera
var director: PassengerDirector
var driver: Person
var governor: QualityGovernor
var blur: MotionBlur
var ambience: CityAmbience
var session_seed := 0          ## 0 = a different day every time; tests set a fixed one
var hour := 9.0
var rain := 0.0

var _settings: UiSettings
var _title_layer: CanvasLayer
var _rain_goal := 0.0
var _weather_left := 240.0
var _sky_in := 0.0
var _stuck := 0.0
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	get_tree().quit_on_go_back = false
	Engine.max_fps = 60
	if session_seed == 0: _rng.randomize()
	else: _rng.seed = session_seed
	_settings = UiSettings.shared()
	_settings.apply(get_viewport())
	show_title()
	# lets a build be checked from the command line: -- --start=auto
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--start=") and VEHICLES.has(a.trim_prefix("--start=")): start(a.trim_prefix("--start="))

func show_title() -> void:
	_title_layer = CanvasLayer.new()
	add_child(_title_layer)
	var title: TitleScreen = (load("res://ui/title.tscn") as PackedScene).instantiate()
	title.resume_available = FileAccess.file_exists(SAVE_PATH)
	_title_layer.add_child(title)
	title.play_pressed.connect(func() -> void: start(str(_settings.value("vehicle"))))

## Builds the city and everything in it. `kind` is "auto" or "bike".
func start(kind: String) -> void:
	if world != null: return
	await get_tree().process_frame
	await get_tree().process_frame
	world = CityWorld.new()
	add_child(world)
	world.build(load(CITY_PACK) as CityPack, 7)
	hour = world.pack.start_hour

	vehicle = (load(VEHICLES[kind]) as PackedScene).instantiate()
	add_child(vehicle)
	vehicle.teleport(world.spawn_transform())
	world.set_player(vehicle)

	driver = Person.new()
	add_child(driver)
	driver.setup(1, "driver")
	driver.play("drive_" + kind)
	driver.sit_at(vehicle.mount_point("SeatDriver"))
	driver.set_hand_targets(vehicle.mount_point("HandL"), vehicle.mount_point("HandR"))

	camera = ChaseCamera.new()
	add_child(camera)
	camera.target = vehicle
	camera.make_current()
	camera.snap()
	blur = MotionBlur.new()
	camera.add_child(blur)
	blur.bind(camera, vehicle)

	director = PassengerDirector.new()
	add_child(director)
	director.setup(vehicle, kind == "bike")
	director.seated.connect(func() -> void: rides.boarding_finished())

	rides = RideManager.new()
	rides.vehicle_kind = kind
	rides.save_path = SAVE_PATH
	add_child(rides)
	rides.state_changed.connect(_on_ride_state)
	rides.setup(vehicle, world, _rng.randi())

	hud = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	add_child(hud)
	hud.exit_to_title.connect(_leave)
	hud.camera_changed.connect(_on_camera)
	hud.bind(vehicle, rides, world)

	var sound := VehicleAudio.new()
	vehicle.add_child(sound)
	sound.bind(vehicle, kind)
	var ride_sounds := RideSounds.new()
	add_child(ride_sounds)
	ride_sounds.bind(rides)
	ambience = CityAmbience.new()
	add_child(ambience)

	governor = QualityGovernor.new()
	add_child(governor)
	governor.step_changed.connect(func(_s: int) -> void: apply_quality())
	if OS.is_debug_build(): _add_fps_label()
	_settings.changed.connect(_on_setting)
	_on_setting("graphics")
	_refresh_sky()
	if _title_layer != null: _title_layer.queue_free()
	_title_layer = null
	print("READY ", kind, " after ", Time.get_ticks_msec(), " ms")

## Test builds only: frame rate, and how many effects the automatic control has switched off.
func _add_fps_label() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(label)
	add_child(layer)
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	timer.timeout.connect(func() -> void:
		label.text = "v%s  %d FPS  step %d" % [ProjectSettings.get_setting("application/config/version"), Engine.get_frames_per_second(), governor.step])
	add_child(timer)

func _physics_process(dt: float) -> void:
	if rides == null: return
	rides.tick(dt)
	_rescue(dt)

func _process(dt: float) -> void:
	if governor == null: return
	hour = fposmod(hour + dt * 24.0 / (DAY_MINUTES * 60.0), 24.0)
	_weather_left -= dt
	if _weather_left <= 0.0:
		var raining := _rain_goal > 0.0
		_rain_goal = 0.0 if raining or _rng.randf() > 0.4 else _rng.randf_range(0.5, 1.0)
		_weather_left = _rng.randf_range(120.0, 200.0) if _rain_goal > 0.0 else _rng.randf_range(200.0, 420.0)
	rain = move_toward(rain, _rain_goal, dt / 20.0)
	vehicle.grip_scale = lerpf(1.0, 0.7, rain)
	_sky_in -= dt
	if _sky_in <= 0.0:
		_sky_in = 1.0
		_refresh_sky()

func set_weather(p_hour: float, p_rain: float) -> void:
	hour = p_hour
	rain = p_rain
	_rain_goal = p_rain
	_weather_left = 300.0
	_refresh_sky()

func _refresh_sky() -> void:
	world.set_rain(rain)
	world.set_time(hour)
	ambience.set_time(hour)
	VehicleVisual.fog_amount = maxf(rain, 0.35 if world.is_night else 0.0)
	hud.driver_input.headlight = world.is_night or rain > 0.4

func apply_quality() -> void:
	var preset := int(_settings.value("graphics"))
	world.set_quality(governor.level(preset))
	world.set_volumetrics(governor.volumetrics_on(preset))
	world.set_reflections(governor.reflections_on(preset))
	VehicleVisual.set_beams(governor.volumetrics_on(preset))
	VehicleVisual.high_detail = governor.level(preset) > 0
	blur.enabled = governor.motion_blur_on(preset) and bool(_settings.value("motion_blur"))
	get_viewport().scaling_3d_scale = governor.render_scale(preset)

func _on_setting(key: String) -> void:
	if not key in ["graphics", "auto_quality", "motion_blur"]: return
	var low := int(_settings.value("graphics")) == 0
	Engine.max_fps = 30 if low else 60
	governor.target_fps = 30.0 if low else 60.0
	governor.enabled = bool(_settings.value("auto_quality"))
	governor.reset()  # emits, which applies

func _on_ride_state(state: int, ride: Ride) -> void:
	match state:
		RideManager.State.TO_PICKUP: director.show_waiting(ride.passenger_stop(), ride.look_seed)
		RideManager.State.WAITING:
			if director.phase() == 0: director.show_waiting(ride.passenger_stop(), ride.look_seed)
			director.notice_driver()
		RideManager.State.BOARDING:
			if director.phase() == 0: director.show_waiting(ride.passenger_stop(), ride.look_seed)
			director.start_boarding()
		RideManager.State.DRIVING:
			if director.phase() != 4: director.seat_now(ride.look_seed)
		RideManager.State.ARRIVED: director.start_leaving(ride.drop["kerb"])
		RideManager.State.OFFLINE, RideManager.State.ONLINE:
			if not director.is_leaving(): director.clear()

func _on_camera(mode: int) -> void:
	driver.visible = mode == ChaseCamera.CHASE

## Puts the vehicle back on the nearest lane if it has fallen over or left the map.
func _rescue(dt: float) -> void:
	var p := vehicle.global_position
	var lost := p.y < -4.0 or not world.layout.bounds.grow(40.0).has_point(Vector2(p.x, p.z))
	_stuck = _stuck + dt if vehicle.is_overturned() or lost else 0.0
	if _stuck < STUCK_S: return
	_stuck = 0.0
	var lane := world.graph.nearest_lane(p)
	var at: Vector3 = lane["point"]
	vehicle.teleport(Transform3D(Basis.looking_at(lane["direction"], Vector3.UP), at + Vector3.UP * 0.1))
	camera.snap()

func _leave() -> void:
	rides.save_now()
	get_tree().paused = false
	get_tree().reload_current_scene()

func _notification(what: int) -> void:
	if rides == null: return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST: rides.save_now()
