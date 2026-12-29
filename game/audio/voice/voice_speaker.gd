class_name VoiceSpeaker
extends AudioStreamPlayer3D
## One mouth in the city: sits at the head of the person who talks and goes along with it. Pooled by VoiceDirector.

const REACH_M := 28.0              ## nobody is heard further than this
const FULL_M := 3.0                ## full loudness up to about here
const ABOARD_FULL_M := 9.0         ## the player's own people stay clear, also from the chase camera
const ABOARD_REACH_M := 60.0
const FADE_S := 0.1

var person: VoicePerson
var level_db := 0.0
var _fading := -1.0


func _init() -> void:
	bus = SoundBank.BUS_VOICE
	attenuation_model = ATTENUATION_INVERSE_DISTANCE
	attenuation_filter_db = -30.0
	doppler_tracking = DOPPLER_TRACKING_DISABLED
	panning_strength = 0.8
	physics_interpolation_mode = PHYSICS_INTERPOLATION_MODE_OFF
	set_process(false)


func say(sound: AudioStream, who: VoicePerson, db: float, pitch: float, dull_hz: float) -> void:
	var aboard := who.role == "driver" or who.role == "passenger"
	unit_size = ABOARD_FULL_M if aboard else FULL_M
	max_distance = ABOARD_REACH_M if aboard else REACH_M
	attenuation_filter_cutoff_hz = dull_hz
	person = who
	level_db = db
	volume_db = db
	pitch_scale = pitch
	stream = sound
	_fading = -1.0
	_follow()
	play()
	set_process(true)


## Breaks off without a click.
func cut() -> void:
	if playing and _fading < 0.0: _fading = FADE_S


func is_free() -> bool:
	return person == null


func rest() -> void:
	stop()
	stream = null
	person = null
	set_process(false)


func _follow() -> void:
	var at := person.head()
	if at != Vector3.INF: global_position = at


func _process(dt: float) -> void:
	if not playing:
		rest()
		return
	_follow()
	if _fading < 0.0: return
	_fading -= dt
	if _fading <= 0.0: rest()
	else: volume_db = level_db + SoundBank.to_db(_fading / FADE_S)
