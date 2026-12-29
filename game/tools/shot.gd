extends Node
## Usage: ... res://tools/shot.tscn -- <scene.tscn> <out.png> [frames]
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var s: Node = (load(a[0]) as PackedScene).instantiate()
	add_child(s)
	for i in (int(a[2]) if a.size() > 2 else 30): await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[1])
	print("SHOT ", a[1], " draws ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " tris ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()
