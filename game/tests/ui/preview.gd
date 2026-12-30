extends Node
## Draws any UI state for a screenshot. Args after the scene, or the PREVIEW variable: "<screen> <lang>".
## All in one run: PREVIEW_ALL="outdir" with PREVIEW_LANGS="en,gu" writes one picture per screen.
const SCREENS: PackedStringArray = ["title", "title_settings", "loading", "home_off", "home_on", "drive_online", "offer", "pickup", "pickup_buttons",
	"lefty", "waiting", "otp", "otp_wrong", "otp_right", "driving", "trip", "trip_cancel", "arrived", "pay_qr", "pay_cash", "bill", "stars", "earnings",
	"set_controls", "set_sound", "set_graphics", "set_language", "set_memes", "set_camera", "goals", "garage_care", "garage_upgrades", "garage_paint", "pause", "notch", "memo", "quip", "offer_wish", "driving_wish", "driving_train", "bill_wish", "first_go", "first_otp"]
var manual := false  ## set by tests, which call show_screen() themselves
var stage: Node3D
var hud: Hud
var car: UiMockVehicle
var rides: RideManager
var world: UiMockWorld
var cfg := UiSettings.new()

func _ready() -> void:
	UiMockWorld.install_names()
	cfg.path = "user://preview_settings.cfg"
	Haptics.motor = func(_m: int, _s: float) -> void: pass
	if manual: return
	var out := OS.get_environment("PREVIEW_ALL")
	if out == "":
		var want := OS.get_environment("PREVIEW").split(" ")
		await show_screen(want[0], want[1] if want.size() > 1 else "en")
		return
	var only := OS.get_environment("PREVIEW_ONLY")
	for lang in OS.get_environment("PREVIEW_LANGS").split(","):
		for s in SCREENS if only == "" else only.split(","):
			await show_screen(s, lang)
			for i in 14: await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [out, s, lang])
			print("CANVAS %s %s %d draws" % [s, lang, canvas_draws()])
	get_tree().quit()

## Draw calls of the 2D layer alone, in the last drawn frame.
func canvas_draws() -> int:
	return RenderingServer.viewport_get_render_info(get_viewport().get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_CANVAS,
		RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME)

func clear() -> void:
	get_tree().paused = false
	UiKit.safe_override = null
	for c in get_children(): c.queue_free()
	await get_tree().process_frame

func show_screen(id: String, lang: String) -> void:
	await clear()
	for k in UiSettings.DEFAULTS: cfg._values[k] = UiSettings.DEFAULTS[k]
	cfg._values.language = lang
	if id.begins_with("title"):
		var t: TitleScreen = (load("res://ui/title.tscn") as PackedScene).instantiate()
		t.settings = cfg
		add_child(t)
		if id == "title_settings": t.show_settings(true)
		return
	if id == "loading":
		UiText.set_language(lang)
		var l := LoadingScreen.new(Cities.title("ahmedabad", lang), 1); l.bar = 0.62; l._stage = "ui_load_life"; add_child(l)
		return
	if id == "pickup_buttons": cfg._values.steering = UiSettings.STEER_BUTTONS
	if id == "lefty": cfg._values.left_handed = true
	if id == "notch": UiKit.safe_override = Vector4(84, 0, 0, 40)
	_stage()
	var S := RideManager.State
	if id == "home_off": return
	var history := id in ["home_on", "earnings", "goals", "stars", "bill"] or id.begins_with("garage")
	if history: for i in 3: await _whole_ride(i)
	if id == "goals":
		var goals := DailyGoals.new()
		goals.date = func() -> String: return "2026-12-29"
		hud.add_child(goals)
		var rules := TrafficRules.new()
		hud.add_child(rules)
		goals.setup(rides, car, rules)
		goals.goals[0].is_done = true
		hud.show_goals(goals)
	if id.begins_with("garage"):
		var garage := Garage.new()
		hud.add_child(garage)
		rides.wallet.post(90000, "goal")
		garage.setup(rides, car, "auto")
		hud.show_garage(garage)
		garage.mine.fuel = 0.4
		garage.mine.wear = 0.3
		garage.upgrade("engine")
		garage.paint("plum")
		rides.go_offline()
		hud.phone.show_page(hud.phone.garage)
		hud.phone.garage.show_part(["garage_care", "garage_upgrades", "garage_paint"].find(id))
		return
	if id in ["earnings", "goals"] or id.begins_with("set_"):
		hud.open_phone(hud.phone.settings_page if id.begins_with("set_") else hud.phone.earnings)
		if id.begins_with("set_"): hud.phone.settings_view.show_page(["set_controls", "set_sound", "set_graphics", "set_language", "set_memes", "set_camera"].find(id))
		return
	if id.begins_with("first"): hud.teach()
	rides.go_online()
	hud.close_phone()
	if id == "first_go":
		await _settle(4)
		return
	if id == "home_on":
		var career := Career.new()
		hud.add_child(career)
		career.setup(rides)
		hud.phone.home.career = career
		hud.open_phone(hud.phone.home)
		return
	if id == "drive_online":
		hud.show_toast("ui_end_missed", {})
		return
	rides.tick(10.0)
	if id.ends_with("_wish") or id == "driving_train":
		rides.ride.special = "train" if id == "driving_train" else "cake"
		rides.ride.special_paise = 3500
		hud.offer.refresh()
	if id in ["offer", "offer_wish"]:
		rides.tick(4.0)
		return
	rides.ride.payment_mode = Ride.CASH if id == "pay_cash" else Ride.CHUKAVI_QR
	rides.accept()
	car.speed_mps = 8.6
	if id in ["pickup", "pickup_buttons", "lefty", "notch"]:
		hud.controls.driver_input.steer = 0.4
		if id != "lefty": hud.controls.toggle_indicator(1)
		await _settle(5)
		return
	if id == "memo":
		hud.show_memo(Memo.make("signal", 7, 5000, 2000))
		await _settle(8)
		return
	if id == "quip":
		hud.voice_says("driver", "", "The bumper wanted a hug. Who am I to refuse?", 3.0)
		await _settle(8)
		return
	if id == "pause":
		hud.set_paused(true)
		return
	car.global_position = rides.ride.passenger_stop().position
	car.speed_mps = 0.0
	rides.tick(0.1)
	if rides.state == S.TO_PICKUP: rides.tick(0.1)
	if id == "waiting": return
	rides.tick(6.0)
	if id == "first_otp":
		await _settle(4)
		return
	if id.begins_with("otp"):
		var code: String = {"otp": rides.ride.otp.left(2), "otp_wrong": "0000", "otp_right": rides.ride.otp}[id]
		await _settle(14)
		for d in code: hud.phone.otp.keys[d].pressed.emit()
		return
	rides.submit_otp(rides.ride.otp)
	hud._linger = 0.01
	rides.boarding_finished()
	car.speed_mps = 7.2
	car.global_position += Vector3(0, 0, -40)
	await _settle(4)
	if id.begins_with("driving"): return
	if id.begins_with("trip"):
		hud.open_phone(hud.phone.trip)
		if id == "trip_cancel": hud.phone.trip.cancel.pressed.emit()
		return
	for i in 60:
		car.global_position.x += 7.0
		rides.tick(1.0)
	car.global_position = rides.ride.drop.position
	car.speed_mps = 0.0
	rides.tick(0.1)
	if id == "arrived": return
	rides.tick(3.1)
	if id.begins_with("pay"): return
	rides.collect_payment()
	if id == "stars":
		hud.phone.rating.next.pressed.emit()
		hud.phone.rating.mine.show_stars(4)
		hud.phone.rating.given = 4
		hud.phone.rating.refresh()

func _whole_ride(i: int) -> void:
	rides.go_online()
	rides.tick(10.0)
	rides.ride.payment_mode = Ride.CASH if i == 1 else Ride.CHUKAVI_QR
	rides.accept()
	for t in [rides.ride.passenger_stop().position]: car.global_position = t
	rides.tick(0.1)
	rides.tick(6.0)
	rides.submit_otp(rides.ride.otp)
	rides.boarding_finished()
	for k in 80: rides.tick(1.0)
	car.global_position = rides.ride.drop.position
	rides.tick(0.1)
	rides.tick(3.1)
	rides.collect_payment()
	rides.finish_rating(4)
	rides.go_offline()

func _settle(n: int) -> void:
	for i in n: await get_tree().process_frame

func _stage() -> void:
	stage = Node3D.new()
	add_child(stage)
	# a bright noon street, the worst case for reading the screen
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("bcd6ea")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	stage.add_child(env)
	for b: Array in [[Vector3(400, 0.1, 400), Vector3(0, -0.05, 0), Color("d8c9a8")], [Vector3(9, 0.12, 400), Vector3(0, -0.04, 0), Color("6e6a68")],
			[Vector3(8, 9, 60), Vector3(-13, 4.5, -40), Color("f1e2c4")], [Vector3(8, 12, 60), Vector3(13, 6, -50), Color("e7a487")], [Vector3(1.4, 1.7, 2.6), Vector3(-2, 0.85, 0), Color("f2a71b")]]:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = b[0]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = b[2]
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		box.material = mat
		mi.mesh = box
		mi.position = b[1]
		stage.add_child(mi)
	var cam := Camera3D.new()
	cam.position = Vector3(-2, 3.0, 6.5)
	cam.rotation_degrees.x = -10
	stage.add_child(cam)
	cam.make_current()
	world = UiMockWorld.new()
	stage.add_child(world)
	car = UiMockVehicle.new()
	stage.add_child(car)
	rides = RideManager.new()
	rides.save_path = ""
	rides.vehicle_kind = "auto"
	stage.add_child(rides)
	rides.setup(car, world, 11)
	hud = (load("res://ui/hud.tscn") as PackedScene).instantiate()
	hud.settings = cfg
	hud.exit_to_title.connect(func() -> void: pass)
	stage.add_child(hud)
	hud.bind(car, rides, world)
