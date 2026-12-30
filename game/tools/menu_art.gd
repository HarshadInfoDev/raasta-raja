extends Node
## Photo studio for the menu and the loading page: real streets of the game with parked vehicles. Not part of the APK.
## Arguments after "--": <city> <pose.json>. The file is read again whenever its "id" changes; "quit" ends the studio.
## Pose (or several under "list", cards last: they hide the street): id, road, at, dir, hour, step, cam/look [right, up, ahead] from the road point, fov, cars {kind: [right, ahead, yaw]}, driver, paint, card, out
const KINDS: Dictionary = {"auto": "auto_rickshaw", "bike": "bike", "car": "car", "erick": "e_rickshaw"}
var _m: Node
var _cam := Camera3D.new()
var _cars: Dictionary = {}
var _shades: Dictionary = {}

func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	process_mode = PROCESS_MODE_ALWAYS
	RenderingServer.render_loop_enabled = false        # needs --fixed-fps 60; pictures are drawn only for the shots
	UiSettings.shared()._values.graphics = 2
	_m = (load("res://core/main.tscn") as PackedScene).instantiate(); _m.session_seed = 11; _m.city = a[0]; add_child(_m)
	await get_tree().process_frame
	await _m.start("auto")
	_m.governor.enabled = false; _m.governor.step = 0; _m.apply_quality(); _m.hud.visible = false; _m.world.set_quality(2)
	get_viewport().scaling_3d_scale = 1.0; get_viewport().msaa_3d = Viewport.MSAA_8X; RenderingServer.directional_shadow_atlas_set_size(8192, true)
	add_child(_cam); _cam.far = 900.0
	for k: String in KINDS:
		var v: RideVehicle = _m.vehicle if k == "auto" else (load("res://vehicles/%s.tscn" % KINDS[k]) as PackedScene).instantiate()
		if k != "auto": _m.add_child(v); var s := v.spec; _m.add_child(ShadeCard.under(v, AABB(Vector3(-s.hull_half_width_m, 0, -s.hull_front_m), Vector3(s.hull_half_width_m * 2.0, s.hull_top_m, s.hull_front_m + s.hull_back_m))))
		v.freeze = true; _cars[k] = v
	printerr("SHOT studio open")
	var last := ""
	while true:
		await get_tree().process_frame
		var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(a[1]))
		if p is Dictionary and str(p.get("id")) != last:
			last = str(p.id)
			if last == "quit": break
			for q: Dictionary in p.get("list", [p]): await _pose(p.merged(q, true))
	get_tree().quit()

func _pose(p: Dictionary) -> void:
	_m.set_weather(float(p.hour), 0.0)
	var loc: Array = _m.world.layout.locate(p.road, float(p.at)); var e: RoadLayout.Edge = loc[0]
	var d: Vector2 = e.dir(loc[1]) * float(p.dir); var c: Vector2 = e.at(loc[1])
	var f := Vector3(d.x, 0, d.y); var r := f.cross(Vector3.UP); var o := Vector3(c.x, 0, c.y)
	for k: String in _cars:
		var v: RideVehicle = _cars[k]; var q: Variant = p.cars.get(k)
		var at := o + r * float(q[0]) + f * float(q[1]) if q != null else o + Vector3(0, -60, 0)
		var hit := v.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 1.2, at + Vector3.DOWN * 2.0, 1))
		if q != null and not hit.is_empty(): at.y = (hit.position as Vector3).y
		v.visible = q != null
		v.teleport(Transform3D(Basis.looking_at(f, Vector3.UP).rotated(Vector3.UP, deg_to_rad(float(q[2]) if q != null else 0.0)), at)); v.freeze = true
	_m.driver.visible = bool(p.get("driver", true))
	for i in int(p.get("wait", 240)):
		for k: String in _cars: _cars[k].input.headlight = bool(p.get("lamps", true))
		await get_tree().process_frame
	_m.world.traffic.visible = bool(p.get("traffic", false))
	var cam: Array = p.cam; var look: Array = p.look; _cam.fov = float(p.fov)
	_cam.look_at_from_position(o + r * float(cam[0]) + Vector3.UP * float(cam[1]) + f * float(cam[2]), o + r * float(look[0]) + Vector3.UP * float(look[1]) + f * float(look[2])); _cam.make_current()
	get_tree().paused = true
	for k: String in _cars:
		var v: RideVehicle = _cars[k]; v.input.headlight = bool(p.get("lamps", true)); v.visual.update_visual(0.0); v.visual.headlight.visible = false; v.visual.beam.visible = false
		if p.get("paint", {}).has(k): v.visual.set_paint(Color(str(p.paint[k])))
	_m.world.set_headlight(Transform3D.IDENTITY, false)
	for l in _m.find_children("*", "Label", true, false): l.visible = false
	var env: Environment = (_m.find_children("*", "WorldEnvironment", true, false)[0] as WorldEnvironment).environment; var card: bool = p.get("card", false)
	if card:                                        # only the vehicle, on nothing
		for n in _m.find_children("*", "VisualInstance3D", true, false):
			var own := false
			for k: String in _cars: own = own or (p.cars.has(k) and _cars[k].is_ancestor_of(n))
			if not own and not n is Light3D: n.visible = false
		env.background_mode = Environment.BG_CLEAR_COLOR; env.fog_enabled = false; get_viewport().transparent_bg = true
	RenderingServer.render_loop_enabled = true
	for i in 4: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(p.out); RenderingServer.render_loop_enabled = false; get_tree().paused = false; printerr("SHOT ", p.out)
