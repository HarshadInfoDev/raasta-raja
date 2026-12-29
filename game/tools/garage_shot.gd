extends Node
## Pictures of the garage in the real game. Arguments after "--": <folder> <auto|bike|car> [language]. Not part of the APK.
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var s := UiSettings.shared()
	s._values.language = a[2] if a.size() > 2 else "en"
	s._values.graphics = 1
	var main: Node = (load("res://core/main.tscn") as PackedScene).instantiate()
	main.session_seed = 5
	add_child(main)
	await get_tree().process_frame
	await main.start(a[1])
	main.set_weather(10.0, 0.0)
	main.rides.wallet.post(2000000, "goal")
	main.hud.phone.show_page(main.hud.phone.garage)
	main.hud.phone.garage.show_part(2)
	for id: String in ["factory", "plum", "kite", "sky"]:
		main.garage.paint(id)
		for i in 20: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/%s_%s.png" % [a[0], a[1], id])
		print("PIC ", id)
	get_tree().quit()
