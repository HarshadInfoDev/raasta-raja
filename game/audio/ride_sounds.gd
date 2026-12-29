class_name RideSounds
extends Node
## Phone and ride sounds. bind() follows a RideManager; the UI calls tap() for its buttons.

@export var ring_db: float = -7.0
@export var note_db: float = -8.0
@export var tap_db: float = -14.0

var _ring: AudioStreamPlayer
var _tap: AudioStreamPlayer
var _paid: AudioStreamPlayer
var _otp_ok: AudioStreamPlayer
var _otp_wrong: AudioStreamPlayer
var _last_state: int = -1


func _ready() -> void:
	SoundBank.bus(SoundBank.BUS_UI)
	_ring = _player("ride_request", ring_db)
	_tap = _player("ui_tap", tap_db)
	_paid = _player("payment_success", note_db)
	_otp_ok = _player("otp_ok", note_db)
	_otp_wrong = _player("otp_wrong", note_db)


## Call after this node is in the tree.
func bind(rides: RideManager) -> void:
	rides.state_changed.connect(_on_state)
	rides.otp_checked.connect(_on_otp)
	_on_state(rides.state, rides.ride)


func tap() -> void:
	_tap.play()


func is_ringing() -> bool:
	return _ring.playing


func _player(sound: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = SoundBank.stream(sound)
	p.bus = SoundBank.BUS_UI
	p.volume_db = db
	add_child(p)
	return p


func _on_state(state: int, _ride: Ride) -> void:
	if state == RideManager.State.OFFERED: _ring.play()
	else: _ring.stop()
	if state == RideManager.State.RATING and _last_state == RideManager.State.PAYMENT: _paid.play()
	_last_state = state


func _on_otp(ok: bool) -> void:
	if ok: _otp_ok.play()
	else: _otp_wrong.play()
