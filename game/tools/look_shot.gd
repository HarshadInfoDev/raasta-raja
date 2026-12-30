extends Node
## Free camera pictures of a city: res://tools/look_shot.tscn -- <city> <folder> <hour> <x,y,z,tx,ty,tz;...>. Not part of the APK.
func _ready() -> void:
	var a := OS.get_cmdline_user_args(); var w := CityWorld.new(); add_child(w); w.build(load(Cities.pack_path(a[0])), 7)
	w.set_time(float(a[2])); var cam := Camera3D.new(); add_child(cam); cam.make_current(); cam.fov = 60.0; cam.far = 900.0; var me := Node3D.new(); add_child(me); w.set_player(me); var n := 0
	for q in a[3].split(";"):
		var v := q.split_floats(","); var p := Vector3(v[0], v[1], v[2]); cam.look_at_from_position(p, Vector3(v[3], v[4], v[5])); me.position = p; w.traffic._filled = false
		RenderingServer.render_loop_enabled = false       # needs --fixed-fps 60
		for i in 60: await get_tree().process_frame
		RenderingServer.render_loop_enabled = true
		for i in 3: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/r%d.png" % [a[1], n]); n += 1; print("SHOT ", q)
	get_tree().quit()
