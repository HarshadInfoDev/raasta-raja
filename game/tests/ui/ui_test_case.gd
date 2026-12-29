class_name UiTestCase
extends TestCase
## Fingers and staging shared by the UI tests. Touches go through Input, like real ones.
const Preview := preload("res://tests/ui/preview.gd")
var stage: Preview

func open(screen: String, lang: String = "en") -> void:
	if stage == null:
		stage = Preview.new()
		stage.manual = true
		add_child(stage)
	get_window().size = Vector2i(1280, 576)  # 20:9, the tightest height; headless starts taller
	await frames(1)
	await stage.show_screen(screen, lang)
	await frames(16)

func frames(n: int) -> void:
	for i in n: await get_tree().process_frame

func finger(index: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = get_viewport().get_screen_transform() * at
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func slide(index: int, from: Vector2, to: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = get_viewport().get_screen_transform() * to
	e.relative = to - from
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(c: Control, index: int = 0) -> void:
	var at := c.get_global_rect().get_center()
	finger(index, at, true)
	finger(index, at, false)

func zone(z: String) -> Vector2:
	return (stage.hud.controls.zones()[z] as Rect2).get_center()

func buttons(from: Node) -> Array[KitButton]:
	var out: Array[KitButton] = []
	for n in from.find_children("*", "Button", true, false):
		if n is KitButton and (n as KitButton).is_visible_in_tree() and not (n as KitButton).disabled: out.append(n)
	return out

func _exit_tree() -> void:
	get_tree().paused = false
	UiKit.safe_override = null
	Haptics.motor = Callable()
