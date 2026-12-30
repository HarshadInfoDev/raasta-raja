extends Node3D
## Joins the areas: title, city, vehicle, people, ride loop, HUD, sound, weather and automatic quality.

const DAY_MINUTES := 48.0
const VEHICLES := {"auto": "res://vehicles/auto_rickshaw.tscn", "bike": "res://vehicles/bike.tscn", "car": "res://vehicles/car.tscn", "erick": "res://vehicles/e_rickshaw.tscn"}
const SAVE_PATH := "user://raasta_raja_save.json"
const STUCK_S := 3.0
const QUALITY_PATH := "user://quality.cfg"

var world: CityWorld
var vehicle: RideVehicle
var rides: RideManager
var hud: Hud
var traffic_rules: TrafficRules
var voices: VoiceDirector
var incidents: IncidentDirector
var chase: PoliceChase
var goals: DailyGoals
var garage: Garage
var special: SpecialRides
var career: Career
var camera: ChaseCamera
var director: PassengerDirector
var driver: HumanAvatar
var governor: QualityGovernor
var clock: ScriptClock
var blur: MotionBlur
var ambience: CityAmbience
var session_seed := 0          ## 0 = a different day every time; tests set a fixed one
var city := ""                 ## "" = the player's choice; tests set a fixed one
var hour := 9.0
var rain := 0.0

var _settings: UiSettings
var _title_layer: CanvasLayer
var _loading: LoadingScreen     ## over the title while the city is built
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

## The loading page gives way to the street.
func _uncover(layer: CanvasLayer, page: LoadingScreen) -> void:
	if layer == null: return
	for c in layer.get_children(): if c != page: c.queue_free()
	if page != null: await page.leave()
	if is_instance_valid(layer): layer.queue_free()

func show_title() -> void:
	_title_layer = CanvasLayer.new()
	add_child(_title_layer)
	var title: TitleScreen = (load("res://ui/title.tscn") as PackedScene).instantiate()
	_title_layer.add_child(title)
	title.play_pressed.connect(func() -> void: start(str(_settings.value("vehicle"))))

## Builds the city and everything in it. `kind` is one of VEHICLES.
func start(kind: String) -> void:
	if world != null or _loading != null: return
	if city == "": city = _settings.value("city")
	_loading = LoadingScreen.new(Cities.title(city, _settings.value("language")), _rng.randi() if session_seed == 0 else 0, kind)
	_title_layer.add_child(_loading)
	await _loading.step(0.08, "ui_load_roads")
	CrowdLook.wanted = CrowdLook.HUMAN
	world = CityWorld.new()
	add_child(world)
	world.progress = _loading.tick
	world.build(load(Cities.pack_path(city)) as CityPack, 7)
	await _loading.step(0.8, "ui_load_vehicle")
	hour = world.pack.start_hour

	vehicle = (load(VEHICLES[kind]) as PackedScene).instantiate()
	add_child(vehicle)
	var s := vehicle.spec
	add_child(ShadeCard.under(vehicle, AABB(Vector3(-s.hull_half_width_m, 0, -s.hull_front_m), Vector3(s.hull_half_width_m * 2.0, s.hull_top_m, s.hull_front_m + s.hull_back_m))))
	vehicle.teleport(world.spawn_transform())
	world.set_player(vehicle)

	driver = HumanAvatar.new()
	add_child(driver)
	driver.setup(1, "driver")
	driver.play("drive_" + HumanAvatar.pose_kind(kind))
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
	director.setup(vehicle, kind)
	director.seated.connect(func() -> void: rides.boarding_finished())

	rides = RideManager.new()
	rides.vehicle_kind = kind
	rides.save_path = SAVE_PATH
	add_child(rides)
	rides.state_changed.connect(_on_ride_state)
	rides.setup(vehicle, world, _rng.randi())

	_loading.tick("people")
	hud = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	add_child(hud)
	hud.exit_to_title.connect(_leave)
	hud.speed_test.connect(_speed_test)
	hud.camera_changed.connect(_on_camera)
	hud.bind(vehicle, rides, world)

	traffic_rules = TrafficRules.new()
	add_child(traffic_rules)
	traffic_rules.setup(vehicle, world, rides.wallet)
	traffic_rules.memo_issued.connect(func(_m: Memo) -> void: rides.save_now())
	traffic_rules.memo_issued.connect(hud.show_memo)
	hud.watch(traffic_rules)
	goals = DailyGoals.new()
	add_child(goals)
	goals.setup(rides, vehicle, traffic_rules)
	hud.show_goals(goals)
	special = SpecialRides.new()
	add_child(special)
	special.setup(rides, vehicle, traffic_rules)
	career = Career.new()
	add_child(career)
	career.setup(rides)
	hud.show_missions(special, career)
	if rides.rides_done == 0: hud.teach()
	_loading.tick("hud")
	voices = VoiceDirector.new()
	voices.rng.seed = _rng.seed  # its own generator, so the weather and the rides stay as they were
	add_child(voices)
	voices.bind(self)
	incidents = IncidentDirector.new()
	incidents.rng.seed = _rng.seed + 1
	add_child(incidents)
	incidents.bind(self)
	garage = Garage.new()
	add_child(garage)
	garage.setup(rides, vehicle, kind)
	garage.damage = incidents.damage
	hud.show_garage(garage)
	chase = PoliceChase.new()
	chase.rng.seed = _rng.seed + 3
	add_child(chase)
	chase.bind(self)
	hud.show_chase(chase)

	_loading.tick("rules")
	var sound := VehicleAudio.new()
	vehicle.add_child(sound)
	sound.bind(vehicle, kind)
	var ride_sounds := RideSounds.new()
	add_child(ride_sounds)
	ride_sounds.bind(rides)
	ambience = CityAmbience.new()
	add_child(ambience)

	governor = QualityGovernor.new()
	governor.use_screen(DisplayServer.screen_get_refresh_rate())
	add_child(governor)
	governor.step_changed.connect(func(_s: int) -> void: apply_quality())
	clock = ScriptClock.new(); add_child(clock)
	_measure_phone()
	_settings.changed.connect(_on_setting)
	_on_setting("graphics")
	_refresh_sky()
	_uncover(_title_layer, _loading)
	_title_layer = null; _loading = null
	print("READY ", kind, " after ", Time.get_ticks_msec(), " ms")

## Once a second: tells the quality control how busy the graphics chip is. Test builds show it at the bottom: frame rate,
## how many quality steps down (/30 or /45 = the pace it has settled on), height of the 3D picture, and per picture in milliseconds the game's own
## code, the preparation of drawing and the graphics chip (? = this phone does not tell).
func _measure_phone() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)      # over the strip that is only sky
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.add_theme_font_size_override("font_size", 15)
	label.add_theme_constant_override("outline_size", 4)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	layer.add_child(label)
	add_child(layer)
	var rid := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	layer.visible = OS.is_debug_build()
	timer.timeout.connect(func() -> void:
		var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
		var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
		governor.gpu_ms = gpu
		if speed_test_runs(): return
		label.text = "v%s  %d FPS  step %d%s  %d lines  code %.1f  draw %.1f  gpu %s ms" % [ProjectSettings.get_setting("application/config/version"), Engine.get_frames_per_second(), governor.step, ("/%d" % int(governor.fps_cap())) if governor.steady else "",
			roundi(get_window().size.y * get_viewport().scaling_3d_scale), clock.take(), cpu, ("%.1f" % gpu) if gpu > 0.0 else "?"])
	add_child(timer)

func _physics_process(dt: float) -> void:
	if rides == null: return
	rides.tick(dt)
	if traffic_rules != null: traffic_rules.tick(dt)
	if goals != null: goals.tick(dt)
	if garage != null: garage.tick(dt)
	if special != null: special.tick(dt)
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
	var lamp: SpotLight3D = vehicle.visual.headlight
	world.set_headlight(lamp.get_global_transform_interpolated(), lamp.visible)
	driver.visible = camera.sees_driver()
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
	hud.controls.auto_lights(world.is_night or rain > 0.4)

func apply_quality() -> void:
	var preset := int(_settings.value("graphics"))
	world.set_quality(governor.level(preset))
	world.set_volumetrics(governor.volumetrics_on(preset))
	world.set_reflections(governor.reflections_on(preset))
	VehicleVisual.set_beams(governor.volumetrics_on(preset))
	VehicleVisual.high_detail = governor.level(preset) > 0
	blur.enabled = governor.motion_blur_on(preset) and bool(_settings.value("motion_blur"))
	world.set_fine(governor.fine_surfaces_on(preset))
	incidents.low = governor.level(preset) == 0 or governor.step >= 7
	var vp := get_viewport()
	vp.scaling_3d_scale = governor.render_scale(preset, get_window().size.y)
	vp.msaa_3d = UiSettings.GRAPHICS[preset].msaa if governor.msaa_on(preset) else Viewport.MSAA_DISABLED
	vp.anisotropic_filtering_level = Viewport.ANISOTROPY_4X if governor.fine_surfaces_on(preset) else Viewport.ANISOTROPY_2X
	Engine.max_fps = int(governor.fps_cap())

func _on_setting(key: String) -> void:
	if not key in ["graphics", "auto_quality", "motion_blur"]: return
	if key == "motion_blur": apply_quality(); return
	var preset := int(_settings.value("graphics"))
	governor.target_fps = 30.0 if preset == 0 else 60.0
	governor.enabled = bool(_settings.value("auto_quality"))
	governor.memory_path = QUALITY_PATH
	governor.reset("%d %s" % [preset, ProjectSettings.get_setting("application/config/version")])  # emits, which applies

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

func _on_camera(_mode: int) -> void:
	driver.visible = camera.sees_driver()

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

func speed_test_runs() -> bool: return has_node("SpeedTest")

## Measures this phone and shows the result on one page.
func _speed_test() -> void:
	if rides.ride != null or has_node("SpeedTest"): return
	var was_online := rides.state != RideManager.State.OFFLINE
	rides.go_offline()
	var t := SpeedTest.new(); t.name = "SpeedTest"; add_child(t)
	t.finished.connect(func(report: String) -> void:
		print(report)
		t.queue_free()
		add_child(SpeedCard.new(report))
		if was_online: rides.go_online())
	t.begin(self)

func _leave() -> void:
	rides.save_now()
	get_tree().paused = false
	get_tree().reload_current_scene()

func _notification(what: int) -> void:
	if rides == null: return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST: rides.save_now()
