class_name SoundBank
extends RefCounted
## Loads the synthesised WAVs from assets/audio with their loop points set, and owns the audio buses.
## Loops are set here as well as in the .import files, so a lost import setting cannot break them.

const DIR: String = "res://assets/audio/"
const LOOPS: PackedStringArray = [
	"engine_auto_idle", "engine_auto_low", "engine_auto_mid", "engine_auto_high",
	"engine_bike_idle", "engine_bike_low", "engine_bike_mid", "engine_bike_high",
	"engine_car_idle", "engine_car_low", "engine_car_mid", "engine_car_high", "horn_car",
	"horn_auto", "horn_bike", "tyre_roll", "brake_squeal", "wind", "city_ambience", "ride_request",
]
const SHOTS: PackedStringArray = [
	"ui_tap", "payment_success", "otp_ok", "otp_wrong", "collision_thud", "indicator_tick",
]
## Bus names are shared with the volume sliders in UiSettings.
const BUS_VEHICLE: StringName = &"Vehicle"
const BUS_CITY: StringName = &"City"
const BUS_UI: StringName = &"UI"
const BUS_VOICE: StringName = &"Voice"
const BUS_COMIC: StringName = &"Comic"
const BUS_MUSIC: StringName = &"Music"
const SILENT_DB: float = -80.0


static func stream(sound: String) -> AudioStreamWAV:
	var s := load(DIR + sound + ".wav") as AudioStreamWAV
	if s == null:
		push_error("SoundBank: missing sound '%s'" % sound)
		return null
	if LOOPS.has(sound):
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_begin = 0
		# The mixer also reads the sample AT loop_end. One past the last sample crashes Android at once,
		# although computers forgive it.
		s.loop_end = frames(s) - 1
	return s


## Whole samples in a 16-bit stream.
static func frames(s: AudioStreamWAV) -> int:
	return s.data.size() / (4 if s.stereo else 2)


## Makes the bus if it is not there yet and returns its name.
static func bus(bus_name: StringName) -> StringName:
	if AudioServer.get_bus_index(bus_name) < 0:
		AudioServer.add_bus()
		var i: int = AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, &"Master")
	return bus_name


static func to_db(linear: float) -> float:
	return linear_to_db(linear) if linear > 0.0001 else SILENT_DB


## The effect that makes a bus step back while somebody talks. One per bus, however often a game starts.
static func ducker(bus_name: StringName) -> AudioEffectAmplify:
	var b := AudioServer.get_bus_index(bus_name)
	for i in AudioServer.get_bus_effect_count(b):
		var e := AudioServer.get_bus_effect(b, i)
		if e is AudioEffectAmplify and e.resource_name == "duck":
			(e as AudioEffectAmplify).volume_db = 0.0
			return e
	var made := AudioEffectAmplify.new()
	made.resource_name = "duck"
	AudioServer.add_bus_effect(b, made)
	return made
