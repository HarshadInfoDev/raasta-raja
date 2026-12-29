extends Node
## The title screen as a picture: res://tools/title_shot.tscn -- <file.png> [language]
func _ready() -> void:
	var a := OS.get_cmdline_user_args(); var n: Node = (load("res://ui/title.tscn") as PackedScene).instantiate(); add_child(n)
	if a.size() > 1: UiSettings.shared().put("language", a[1])
	for i in 10: await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[0]); get_tree().quit()
