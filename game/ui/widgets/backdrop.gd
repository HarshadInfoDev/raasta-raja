class_name Backdrop
extends Control
## The night of the RideWala logo with a lit sky behind it and the road in its three colours. Behind title and loading page.

const NIGHT := Color("000620")
const ROAD: Array[Color] = [Color("F27612"), Color("FFECC8"), Color("149646")]


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), NIGHT)
	var pts := PackedVector2Array(); var cols := PackedColorArray(); var idx := PackedInt32Array()
	var c := Vector2(size.x * 0.66, size.y * 0.40); pts.append(c); cols.append(Color("2B3FA8"))
	for ring: Array in [[0.22, Color("1C2C82")], [0.45, Color("0A1450")], [0.78, NIGHT]]:
		for i in 48: pts.append(c + Vector2.from_angle(TAU * i / 48.0) * size.x * float(ring[0])); cols.append(ring[1])
	for i in 48:
		var j := (i + 1) % 48; idx.append_array([0, 1 + i, 1 + j])
		for r in 2: var p := 1 + r * 48; idx.append_array([p + i, p + 48 + i, p + 48 + j, p + i, p + 48 + j, p + j])
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), idx, pts, cols)
	var m := UiMesh.new()
	for k in 3:
		var line := PackedVector2Array()
		for i in 41: var u := i / 40.0; line.append(Vector2(u * (size.x + 80.0) - 40.0, size.y * (0.955 + 0.030 * k) - sin(u * PI * 0.92 + 0.12) * size.y * 0.075))
		m.stroke(line, size.y * 0.018, Color(ROAD[k], 0.9))
	m.draw(self)
