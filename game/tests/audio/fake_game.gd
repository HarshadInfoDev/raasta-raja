extends Node
## The parts of core/main.gd that the voices look at, small enough to play ten minutes in a second.
const FakeVehicle := preload("res://tests/rides/fake_vehicle.gd")

class FakeHud extends Node:
	signal rerouted
	var captions: Array = []
	func voice_says(role: String, who: String, text: String, seconds: float) -> void: captions.append([role, who, text, seconds])

class FakeRules extends TrafficRules:
	var red := false
	var breaker := false
	func waiting_at_red() -> bool: return red
	func at_breaker() -> bool: return breaker

class FakeLane extends RefCounted:
	var limit := 12.0
	func nearest_lane(_p: Vector3) -> Dictionary: return {"limit_mps": limit}

class FakeCity extends Node:
	var graph := FakeLane.new()
	var is_night := false

class FakeCrew extends Node:
	var person: HumanAvatar

class FakeCamera extends Camera3D:
	var mode := ChaseCamera.CHASE

const INDEX := {"dhol.ogg": {"events": ["mission_done", "day_record"], "kind": "sting", "s": 3.0}, "brass.ogg": {"events": ["mission_done", "mission_failed", "crash_big"], "kind": "sting", "s": 3.0},
	"sad.ogg": {"events": ["mission_failed"], "kind": "sting", "s": 3.0}, "chase.ogg": {"events": ["police_chase"], "kind": "loop", "s": 30.0},
	"raga.ogg": {"events": ["long_jam"], "kind": "loop", "s": 30.0}, "kite.ogg": {"events": ["ride_start"], "kind": "loop", "s": 30.0}}

var pack_root := "user://test_no_packs/"
var vehicle := FakeVehicle.new()
var rides := RideManager.new()
var traffic_rules := FakeRules.new()
var world := FakeCity.new()
var hud := FakeHud.new()
var director := FakeCrew.new()
var camera := FakeCamera.new()
var driver := HumanAvatar.new()
var rain := 0.0
var voices := VoiceDirector.new()


## `bank` null: made-up lines with tones as recordings.
func open(p_bank: VoiceBank = null, seed := 5) -> void:
	voices.packs = MemePacks.new()
	voices.packs.root = pack_root
	voices.music = MemeAudio.new()
	voices.music.index = INDEX
	var sound := tone(0.5)
	voices.music.loader = func(_p: String) -> AudioStream: return sound
	for n: Node in [vehicle, rides, traffic_rules, world, hud, director, camera, driver]: add_child(n)
	rides.vehicle_kind = "auto"
	driver.setup(1, "driver")
	camera.position = Vector3(0, 2.5, 6)
	camera.make_current()
	voices.settings = UiSettings.new()
	voices.settings.path = "user://test_voices.cfg"
	voices.bank = p_bank if p_bank != null else made_up_bank()
	voices.rng.seed = seed
	add_child(voices)
	voices.bind(self)
	voices.set_process(false)
	voices.senses.set_physics_process(false)
	voices.comic.set_process(false)
	voices.music.set_process(false)


## Puts somebody on the back seat and the ride into a state, telling everybody.
func ride(state: int, cash := true) -> void:
	if rides.ride == null:
		rides.ride = Ride.new()
		rides.ride.id = 7
		rides.ride.passenger_name = "Asha Patel"
		rides.ride.fare = FareBreakdown.new()
	rides.ride.payment_mode = Ride.CASH if cash else Ride.CHUKAVI_QR
	if director.person == null:
		director.person = HumanAvatar.new()
		director.add_child(director.person)
		director.person.setup(3, "passenger")
	rides.state = state
	rides.state_changed.emit(state, rides.ride)


## Time goes by for the voices only.
func pass_time(seconds: float, step := 0.05) -> void:
	for i in ceili(seconds / step):
		voices._process(step)
		voices.comic._process(step)
		voices.music._process(step)


static func tone(seconds := 0.3) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = 8000
	var b := PackedByteArray()
	b.resize(int(seconds * 8000.0) * 2)
	for i in b.size() / 2: b.encode_s16(i * 2, int(sin(i * 0.4) * 6000.0))
	w.data = b
	return w


## Eight lines for every event and role that VoiceEvents knows, all recorded by three voices.
static func made_up_bank() -> VoiceBank:
	var b := VoiceBank.new()
	var csv: PackedStringArray = [",".join(VoiceBank.COLUMNS)]
	var clips := {}
	for event: String in VoiceEvents.TABLE:
		for role: String in VoiceEvents.TABLE[event].roles:
			for i in 8:
				var id := "%s_%s_%d" % [event, role, i]
				csv.append("%s,%s,%s,any,any,%s,1,\"Line %s, said\",ગુજ %s,हिन %s," % [id, event, role, ["happy", "angry"][i % 2], id, id, id])
				clips[id] = {}
				for lang in VoiceBank.LANGUAGES:
					clips[id][lang] = []
					for v in ["driver", "man", "woman"]: clips[id][lang].append({"v": v, "s": 1.4 + 0.2 * i, "m": "0369630369630369630369630"})
	b.voices = {"driver": {"role": ["driver"], "sex": "m", "age": "adult", "bodies": ["m1_driver"]},
		"man": {"role": ["passenger", "pedestrian", "traffic", "shopkeeper"], "sex": "m", "age": "adult", "bodies": ["m2_office", "m3_elder", "m4_student", "m5_shopkeeper", "m6_bearded"]},
		"woman": {"role": ["passenger", "pedestrian"], "sex": "f", "age": "adult", "bodies": ["w1_saree", "w2_salwar", "w3_kurti", "w4_office", "w5_elder", "w6_tee"]}}
	b.add_lines("\n".join(csv))
	b.add_clips(clips)
	var sound := tone()
	b.loader = func(_path: String) -> AudioStream: return sound
	return b
