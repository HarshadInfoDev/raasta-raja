class_name UiSettings
extends RefCounted
## Player settings, saved to user://settings.cfg. Read anywhere with UiSettings.shared().value("...").

signal changed(key: String)

const PATH := "user://settings.cfg"
const VEHICLES: Array[String] = ["auto", "bike", "car", "erick"]
const MEME_MODES: Array[String] = ["clean", "unfiltered"]
const VOICE_LANGUAGES: Array[String] = ["auto", "en", "gu", "hi"]  ## auto = as the menu
const STEER_WHEEL := 0
const STEER_BUTTONS := 1
const STEER_TILT := 2
const DEFAULTS: Dictionary = {
	"language": "", "steering": STEER_WHEEL, "sensitivity": 1.0, "left_handed": false,
	"camera_shake": true, "camera_distance": 1.0, "camera_lens": 0.0, "hud_size": 1.0, "haptics": true, "voice_jokes": true,
	"meme_audio": true, "meme_mode": "clean", "voice_language": "auto",
	"volume_master": 1.0, "volume_voice": 1.0, "volume_comic": 1.0, "volume_music": 0.8, "volume_vehicle": 1.0, "volume_city": 1.0,
	"graphics": 1, "auto_quality": true, "motion_blur": true,  ## the last two are applied by core/
	"vehicle": "auto", "city": "ahmedabad",
	"first_steps": true,  ## hints for a new player, off after the first ride
}
## Render scale, MSAA and shadow map size for low, medium and high.
const GRAPHICS: Array[Dictionary] = [
	{"scale": 0.65, "msaa": Viewport.MSAA_DISABLED, "shadow": 1024},
	{"scale": 0.85, "msaa": Viewport.MSAA_2X, "shadow": 2048},
	{"scale": 1.0, "msaa": Viewport.MSAA_4X, "shadow": 4096},
]
const VOLUME_BUS: Dictionary = {"volume_master": "Master", "volume_voice": "Voice", "volume_comic": "Comic", "volume_music": "Music", "volume_vehicle": "Vehicle", "volume_city": "City"}

static var _shared: UiSettings
var path := PATH
var _values: Dictionary = DEFAULTS.duplicate()


static func shared() -> UiSettings:
	if _shared == null:
		_shared = UiSettings.new()
		_shared.load_file()
	return _shared


func load_file() -> void:
	var cfg := ConfigFile.new()
	var err := cfg.load(path)
	if err != OK and err != ERR_FILE_NOT_FOUND:
		push_error("UiSettings: cannot read %s (%s), using defaults" % [path, error_string(err)])
	for key: String in DEFAULTS:
		var v: Variant = cfg.get_value("player", key, DEFAULTS[key])
		if typeof(v) != typeof(DEFAULTS[key]):
			push_error("UiSettings: bad value for " + key)
			v = DEFAULTS[key]
		_values[key] = v
	if not UiText.LANGUAGES.has(_values.language): _values.language = UiText.device_language()
	if not VEHICLES.has(_values.vehicle):
		push_error("UiSettings: unknown vehicle " + str(_values.vehicle))
		_values.vehicle = DEFAULTS.vehicle
	if not Cities.has(_values.city):
		push_error("UiSettings: unknown city " + str(_values.city))
		_values.city = DEFAULTS.city
	if not MEME_MODES.has(_values.meme_mode): _values.meme_mode = DEFAULTS.meme_mode
	if not VOICE_LANGUAGES.has(_values.voice_language): _values.voice_language = DEFAULTS.voice_language
	_values.graphics = clampi(int(_values.graphics), 0, GRAPHICS.size() - 1)
	_values.steering = clampi(int(_values.steering), STEER_WHEEL, STEER_TILT)
	if _values.steering == STEER_TILT and not tilt_available(): _values.steering = STEER_WHEEL


func value(key: String) -> Variant:
	if not _values.has(key): push_error("UiSettings: unknown key " + key)
	return _values.get(key)


func put(key: String, v: Variant) -> void:
	if not DEFAULTS.has(key):
		push_error("UiSettings: unknown key " + key)
		return
	if _values[key] == v: return
	_values[key] = v
	save()
	changed.emit(key)


func save() -> void:
	var cfg := ConfigFile.new()
	for key: String in _values: cfg.set_value("player", key, _values[key])
	var err := cfg.save(path)
	if err != OK: push_error("UiSettings: cannot save (%s)" % error_string(err))


## Applies language, sound and graphics. Called once by the title and by the HUD.
func apply(vp: Viewport) -> void:
	UiText.set_language(_values.language)
	for key: String in VOLUME_BUS: apply_volume(key)
	apply_graphics(vp)


## Only at the start and when the preset changes, so it never undoes what auto_quality has lowered.
func apply_graphics(vp: Viewport) -> void:
	var g: Dictionary = GRAPHICS[_values.graphics]
	vp.scaling_3d_scale = g.scale
	vp.msaa_3d = g.msaa
	RenderingServer.directional_shadow_atlas_set_size(g.shadow, true)


func apply_volume(key: String) -> void:
	var bus := bus_index(VOLUME_BUS[key])
	AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(_values[key], 0.0001)))
	AudioServer.set_bus_mute(bus, _values[key] <= 0.001)


## The bus for a volume slider, made here if the audio area has not made it yet.
static func bus_index(bus: String) -> int:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0: return i
	AudioServer.add_bus()
	i = AudioServer.bus_count - 1
	AudioServer.set_bus_name(i, bus)
	AudioServer.set_bus_send(i, "Master")
	return i


## Tilt needs a sensor and the project switch input_devices/sensors/enable_gravity.
static func tilt_available() -> bool:
	return OS.has_feature("mobile") and bool(ProjectSettings.get_setting("input_devices/sensors/enable_gravity", false))
