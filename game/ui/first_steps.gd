class_name FirstSteps
extends PanelContainer
## Shows a new player what to do, one short sentence at a time, during the first ride.
## Every hint goes away when the thing is done. Nothing is blocked and nothing has to be read.

signal finished

const TOP_WIDTH := 400.0
## Hints for the ride itself hang on its state, the others are waiting for one action each.
const ACTIONS: PackedStringArray = ["go", "steer", "stop", "horn"]
const TEXTS: Dictionary = {"go": "ui_first_go", "steer": "ui_first_steer", "stop": "ui_first_stop", "horn": "ui_first_horn", "free": "ui_first_wait",
	"pickup": "ui_first_pickup", "otp": "ui_first_otp", "drive": "ui_first_drive", "bye": "ui_first_bye"}
const BYE_S := 9.0

var hint := ""
var label: Label
var _vehicle: RideVehicle
var _rides: RideManager
var _learned := 0
var _bye := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_theme_stylebox_override("panel", UiKit.framed(UiKit.IVORY, UiKit.MARIGOLD, 5, 16, Vector2(18, 8)))
	label = UiKit.label("", "StrongLabel", HORIZONTAL_ALIGNMENT_CENTER)
	label.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.custom_minimum_size.x = TOP_WIDTH - 46.0
	label.add_theme_font_size_override("font_size", 28)
	add_child(label)
	visible = false


func begin(vehicle: RideVehicle, rides: RideManager) -> void:
	_vehicle = vehicle
	_rides = rides
	rides.ride_ended.connect(func(_r: Ride, why: int) -> void: if why == RideManager.End.COMPLETED: _learned = 99)


## The next thing to learn, or "" for silence.
func _next(dt: float) -> String:
	var input := _vehicle.input
	var fast := absf(_vehicle.speed_mps)
	if _bye > 0.0:
		_bye -= dt
		if _bye <= 0.0: finished.emit()
		return "bye"
	match _rides.state:
		RideManager.State.OFFLINE, RideManager.State.OFFERED, RideManager.State.BOARDING, RideManager.State.WAITING, \
		RideManager.State.ARRIVED, RideManager.State.PAYMENT, RideManager.State.RATING: return ""
		RideManager.State.OTP: return "otp"
	if _learned == 99:
		_bye = BYE_S
		return "bye"
	if _learned < ACTIONS.size():
		var done := false
		match ACTIONS[_learned]:
			"go": done = fast > 3.0
			"steer": done = absf(input.steer) > 0.3
			"stop": done = input.brake > 0.3 or fast < 0.5
			"horn": done = input.horn
		if done: _learned += 1
	if _learned < ACTIONS.size(): return ACTIONS[_learned]
	match _rides.state:
		RideManager.State.TO_PICKUP: return "pickup"
		RideManager.State.DRIVING: return "drive"
	return "free"


## covered: something else has the player's eye, like the phone.
func tick(dt: float, covered: bool, foot: Vector2) -> void:
	var now := _next(dt)
	if now != hint or label.text == "":
		hint = now
		_write()
	visible = hint != "" and (not covered or hint == "otp")
	size = Vector2(TOP_WIDTH, 0)
	position = Vector2(foot.x - TOP_WIDTH * 0.5, foot.y - size.y)


func _write() -> void:
	label.text = UiText.t(TEXTS[hint]) if hint != "" else ""


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _rides != null: _write()
