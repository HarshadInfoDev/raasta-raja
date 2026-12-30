class_name VoiceDirector
extends Node
## Decides who talks and when, so that it stays funny. VoiceSenses tells what happened, VoiceEvents says how much
## it matters, VoiceBank finds a line that was not heard lately, VoiceSpeaker plays it at the person's head.
## One line at a time near the player and at most two further off. A higher priority may interrupt a lower one.

signal said(line_id: String, role: String)
signal captioned(role: String, who: String, text: String, seconds: float)

const FAR_AT_ONCE := 2
const SPEAKERS := 4
const NEAR_M := 9.0                ## strangers within this distance count as near the player
const LATE_S := 0.7                ## a recording that takes longer to load is only shown
const TAIL_S := 0.08
const LAST_WORD_S := 1.2           ## a line this close to its end is not broken off for a code or a bill
const DUCK_DB := -4.0
const DUCK_IN := 40.0              ## dB a second
const DUCK_OUT := 9.0
const PITCH := 0.03                ## a little different every time
## Strangers are a little louder than the player's own people, because they call across a street.
const STRANGER_DB := 3.0
## From inside the vehicle, by kind: how much softer, and above which frequency the distance dulls a voice.
## Not said in a vehicle that runs on a battery.
const PETROL_LINES: PackedStringArray = ["engine_dead_01", "cancel_03", "horn_spam_05"]
const OUTSIDE_DB := {"auto": -2.5, "car": -6.0, "bike": 0.0, "erick": -1.0}
const OUTSIDE_HZ := {"auto": 2600.0, "car": 1400.0, "bike": 3500.0, "erick": 3400.0}
const OPEN_AIR_HZ := 3500.0
const OWN: PackedStringArray = ["driver", "passenger"]

class Talk:
	var event: String
	var person: VoicePerson
	var clip: VoiceBank.Clip
	var priority: int
	var near: bool
	var answer: bool               ## a reply to somebody else's line
	var start: float               ## on the director's clock
	var end: float = INF
	var speaker: VoiceSpeaker
	var face: HumanAvatar          ## whose lips move
	var looks := false             ## turned the head to the player for this line
	var began := false

class Waiting:
	var event: String
	var person: VoicePerson
	var until: float

var rng := RandomNumberGenerator.new()
var settings: UiSettings
var bank: VoiceBank
var senses: VoiceSenses
var comic: ComicSounds
var music: MemeAudio
var packs: MemePacks               ## the player's own clips
## While somebody is hurt nobody jokes: only events of the accident itself are heard, and no comic sounds.
var serious := false:
	set(on):
		serious = on
		if music != null: music.serious = on
		if on and comic != null:
			silence()
			comic.hush()
var near_talk: Talk
var far_talks: Array[Talk] = []

var _main: Node
var _rides: RideManager
var _driver: VoicePerson
var _passenger: VoicePerson
var _speakers: Array[VoiceSpeaker] = []
var _clock := 0.0
var _again: Dictionary = {}        ## event -> clock time from which it counts again
var _quiet_until := 0.0
var _chat_from := 0.0
var _far_from := 0.0
var _idle_chat := 0.0              ## when somebody on board starts to talk by themselves
var _waiting: Waiting
var _duck := 0.0
var _duckers: Array[AudioEffectAmplify] = []


## `main` is core/main.gd, or anything with its vehicle, rides, traffic_rules, world, hud, camera, driver and director.
func bind(main: Node) -> void:
	if _main != null:
		push_error("VoiceDirector: bind() was called twice")
		return
	_main = main
	if settings == null: settings = UiSettings.shared()
	if bank == null: bank = VoiceBank.shared()
	var own: Object = main.get(&"vehicle")
	var made: Object = own.get(&"spec") if own != null else null
	bank.left_out = PETROL_LINES if made != null and made.get(&"electric") == true else PackedStringArray()
	for b: StringName in [SoundBank.BUS_VOICE, SoundBank.BUS_COMIC, SoundBank.BUS_CITY, SoundBank.BUS_VEHICLE]: SoundBank.bus(b)
	_duckers = [SoundBank.ducker(SoundBank.BUS_CITY), SoundBank.ducker(SoundBank.BUS_VEHICLE)]
	for i in SPEAKERS:
		var s := VoiceSpeaker.new()
		add_child(s)
		_speakers.append(s)
	comic = ComicSounds.new()
	add_child(comic)
	comic.rng.seed = rng.seed + 1
	if music == null: music = MemeAudio.new()
	music.rng.seed = rng.seed + 2
	add_child(music)
	if packs == null: packs = MemePacks.new()
	add_child(packs)
	_read_settings()
	_rides = main.get(&"rides")
	_rides.state_changed.connect(_on_state)
	_idle_chat = INF
	var hud: Object = main.get(&"hud")
	if hud != null: captioned.connect(Callable(hud, &"voice_says"))
	settings.changed.connect(_on_setting)
	senses = VoiceSenses.new()
	senses.happened.connect(happen)
	add_child(senses)
	senses.bind(main)


## Something happened. Returns the id of the line that will be said for it, or "" when nobody has anything to say.
func happen(event: String, person: VoicePerson = null) -> String:
	if not VoiceEvents.TABLE.has(event):
		push_error("VoiceDirector: unknown event " + event)
		return ""
	if not settings.value("voice_jokes") or not _allowed_now(event): return ""
	if not settings.value("meme_audio") and not VoiceEvents.is_plain(event): return ""
	if _clock < float(_again.get(event, -INF)): return ""
	if not music.after(event): comic.after(event)
	var again: float = VoiceEvents.fact(event, "again", 10.0)
	if rng.randf() > float(VoiceEvents.fact(event, "chance", 1.0)):
		_again[event] = _clock + again * 0.5
		return ""
	var id := _try(event, person)
	if id != "": _again[event] = _clock + again * rng.randf_range(0.85, 1.4)
	return id


## Everybody stops at once.
func silence() -> void:
	_waiting = null
	if near_talk != null: _break_off(near_talk)
	near_talk = null
	for t in far_talks: _break_off(t)
	far_talks.clear()


# --- Who may talk now ---

func _state() -> int:
	return _rides.state


func _allowed_now(event: String) -> bool:
	if serious and not VoiceEvents.is_grave(event): return false
	match _state():
		RideManager.State.OTP: return VoiceEvents.IN_OTP.has(event)
		RideManager.State.PAYMENT: return VoiceEvents.IN_PAYMENT.has(event)
	return true


func _try(event: String, person: VoicePerson) -> String:
	var p: int = VoiceEvents.fact(event, "p", VoiceEvents.CHAT)
	if person == null: person = _someone_for(event)
	if person == null: return ""
	if not _is_near(person): return _try_far(event, person, p)
	if near_talk != null and p <= near_talk.priority or near_talk == null and not _pause_is_over(p):
		var keep: float = VoiceEvents.fact(event, "keep", 0.0)
		if keep > 0.0 and (_waiting == null or int(VoiceEvents.fact(_waiting.event, "p", 0)) <= p):
			_waiting = Waiting.new()
			_waiting.event = event
			_waiting.person = person
			_waiting.until = _clock + keep
		return ""
	var t := _prepare(event, person, p)
	if t == null: return ""
	if near_talk != null: _break_off(near_talk)
	t.near = true
	near_talk = t
	return t.clip.line.id


func _pause_is_over(p: int) -> bool:
	if p >= VoiceEvents.MEMO: return true
	return _clock >= _quiet_until and (p > VoiceEvents.CHAT or _clock >= _chat_from)


func _try_far(event: String, person: VoicePerson, p: int) -> String:
	if far_talks.size() >= FAR_AT_ONCE or _clock < _far_from: return ""
	# Nobody calls across the street while the passenger has something important to say.
	if near_talk != null and near_talk.priority >= VoiceEvents.RIDE and near_talk.person.role == "passenger": return ""
	for t in far_talks: if t.person.same_as(person): return ""
	if person.head().distance_to(_ears()) > VoiceSpeaker.REACH_M: return ""
	var t := _prepare(event, person, p)
	if t == null: return ""
	far_talks.append(t)
	_far_from = _clock + VoiceEvents.between(rng, VoiceEvents.FAR_GAP_S)
	return t.clip.line.id


func _prepare(event: String, person: VoicePerson, p: int) -> Talk:
	var clip := _own_clip(event) if packs.has_clip(event) else null
	if clip == null:
		var lang := spoken()
		bank.shown = language()
		clip = bank.pick(event, person.role, person.filter(bank, lang), lang, rng)
		if clip == null: return null
		bank.request(clip)
	var t := Talk.new()
	t.event = event
	t.person = person
	t.clip = clip
	t.priority = p
	t.start = _clock + VoiceEvents.between(rng, VoiceEvents.fact(event, "react", [0.1, 0.4]))
	return t


## One of the player's clips instead of the game's line, or null when it is the game's turn.
func _own_clip(event: String) -> VoiceBank.Clip:
	if not settings.value("meme_audio") or VoiceEvents.is_grave(event): return null
	if not packs.replaces(event) and rng.randf() < 0.5: return null
	var own := packs.pick(event, rng)
	var c := VoiceBank.Clip.new()
	c.custom = true
	c.path = own.path(packs.root)
	c.seconds = own.seconds
	c.line = VoiceBank.Line.new()
	c.line.id = "pack:%s/%s" % [own.pack, own.file]
	c.line.event = event
	packs.request(c.path)
	return c


func _sound_state(c: VoiceBank.Clip) -> int:
	return packs.state(c.path) if c.custom else bank.state(c)


func _someone_for(event: String) -> VoicePerson:
	var roles: Dictionary = VoiceEvents.fact(event, "roles", {})
	var able: Array[VoicePerson] = []
	var sum := 0.0
	for role: String in roles:
		var who := own_person(role) if OWN.has(role) else senses.bystander(role)
		if event == "pickup_wait" and role == "passenger": who = _on_the_phone()
		if who == null or not bank.has_pool(event, role) and not packs.has_clip(event): continue
		able.append(who)
		sum += roles[role]
	var at := rng.randf() * sum
	for who in able:
		at -= roles[who.role]
		if at <= 0.0: return who
	return null if able.is_empty() else able[-1]


## The driver, or the passenger while there is one close by.
func own_person(role: String) -> VoicePerson:
	if role == "driver":
		if _driver == null:
			var a := _main.get(&"driver") as HumanAvatar
			if a == null: return null
			_driver = VoicePerson.of_avatar("driver", a, 0)
		return _driver
	if role != "passenger": return null
	var crew: Object = _main.get(&"director")
	var rider: HumanAvatar = crew.get(&"person") if crew != null and is_instance_valid(crew.get(&"person")) else null
	if rider == null or rider.is_queued_for_deletion() or _rides.ride == null: return null
	if _state() < RideManager.State.WAITING: return null
	if _passenger == null or _passenger.avatar != rider:
		_passenger = VoicePerson.of_avatar("passenger", rider, _rides.ride.look_seed, PhoneScreen.first_name(_rides.ride.passenger_name))
	return _passenger


## The passenger who still waits rings the driver: heard from the vehicle.
func _on_the_phone() -> VoicePerson:
	var crew: Object = _main.get(&"director")
	var rider: HumanAvatar = crew.get(&"person") if crew != null and is_instance_valid(crew.get(&"person")) else null
	if rider == null or _rides.ride == null: return null
	var p := VoicePerson.of_avatar("passenger", rider, _rides.ride.look_seed, PhoneScreen.first_name(_rides.ride.passenger_name))
	p.via = _main.get(&"vehicle")
	return p


func _is_near(p: VoicePerson) -> bool:
	return OWN.has(p.role) or p.head().distance_to(_ears()) <= NEAR_M


func _ears() -> Vector3:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam.global_position if cam != null else (_main.get(&"vehicle") as Node3D).global_position


## The language people talk: the player's choice, or that of the menu.
func spoken() -> String:
	var chosen: String = settings.value("voice_language")
	return chosen if VoiceBank.LANGUAGES.has(chosen) else language()


## The language of the menu and of the subtitles.
static func language() -> String:
	var l := TranslationServer.get_locale().left(2)
	return l if VoiceBank.LANGUAGES.has(l) else "en"


# --- Every frame ---

func _process(dt: float) -> void:
	if _main == null: return
	_clock += dt
	bank.now += dt
	if near_talk != null and _run(near_talk): _near_is_over(near_talk)
	for i in range(far_talks.size() - 1, -1, -1):
		if _run(far_talks[i]): far_talks.remove_at(i)
	if near_talk == null:
		if _waiting != null: _try_waiting()
		elif _clock >= _idle_chat and _state() == RideManager.State.DRIVING:
			_idle_chat = _clock + VoiceEvents.between(rng, VoiceEvents.IDLE_CHAT_S)
			happen("ride_chat")
	_move_duck(dt)
	music.talking = near_talk != null and near_talk.began
	music.mood = _mood()


## Moves one talk on. True when it is over.
func _run(t: Talk) -> bool:
	if t.began:
		if t.face != null and t.person.face() != t.face: _let_go(t, true)      # the close-up figure now belongs to somebody else
		if _clock < t.end: return false
		_let_go(t, false)
		if t.speaker != null and t.speaker.person == t.person: t.speaker.rest()
		return true
	if _clock < t.start: return false
	if _sound_state(t.clip) == VoiceBank.LOADING and _clock < t.start + LATE_S: return false
	_begin(t)
	return false


func _begin(t: Talk) -> void:
	t.began = true
	t.end = _clock + t.clip.seconds + TAIL_S
	t.face = t.person.face()
	if t.event == "ped_greet" and t.face != null and t.face.ik().gaze == null:
		t.face.look_towards(_main.get(&"vehicle"))
		t.looks = true
	if _sound_state(t.clip) == VoiceBank.READY:
		var pitch := rng.randf_range(1.0 - PITCH, 1.0 + PITCH) if not t.clip.custom else 1.0
		t.end = _clock + t.clip.seconds / pitch + TAIL_S
		t.speaker = _free_speaker()
		var own := OWN.has(t.person.role)
		var kind := _kind_around() if not own else ""
		t.speaker.say(packs.stream(t.clip.path) if t.clip.custom else bank.stream(t.clip), t.person, (0.0 if own else STRANGER_DB) + float(OUTSIDE_DB.get(kind, 0.0)), pitch, OUTSIDE_HZ.get(kind, OPEN_AIR_HZ))
		if t.face != null and t.clip.mouth != "": t.face.speak(t.clip.mouth, t.clip.line.mood, pitch)
	said.emit(t.clip.line.id, t.person.role)
	if t.clip.text != "": captioned.emit(t.person.role, t.person.name, t.clip.text, t.clip.seconds)


## The kind of vehicle the camera sits in, or "" from outside.
func _kind_around() -> String:
	var cam: Object = _main.get(&"camera")
	return _rides.vehicle_kind if cam != null and &"mode" in cam and ChaseCamera.is_inside(int(cam.get(&"mode"))) else ""


func _free_speaker() -> VoiceSpeaker:
	for s in _speakers: if s.is_free(): return s
	_speakers[0].rest()      # only a line that is fading out can be in the way
	return _speakers[0]


func _near_is_over(t: Talk) -> void:
	near_talk = null
	_quiet_until = _clock + VoiceEvents.between(rng, VoiceEvents.GAP_S[t.priority])
	_chat_from = _clock + VoiceEvents.between(rng, VoiceEvents.CHAT_GAP_S)
	_idle_chat = _clock + VoiceEvents.between(rng, VoiceEvents.IDLE_CHAT_S)
	if not music.after_line(t.event): comic.after_line(t.event)
	if t.answer or t.clip.custom or not OWN.has(t.person.role) or rng.randf() >= float(VoiceEvents.fact(t.event, "reply", 0.0)): return
	if _waiting != null and int(VoiceEvents.fact(_waiting.event, "p", 0)) >= VoiceEvents.RIDE or not _allowed_now(t.event): return
	var other := own_person("passenger" if t.person.role == "driver" else "driver")
	if other == null: return
	var r := _prepare(t.event, other, VoiceEvents.CHAT)
	if r == null: return
	r.start = _clock + VoiceEvents.between(rng, VoiceEvents.REPLY_S)
	r.near = true
	r.answer = true
	near_talk = r


func _try_waiting() -> void:
	if _clock > _waiting.until or not _allowed_now(_waiting.event):
		_waiting = null
		return
	if not _pause_is_over(VoiceEvents.fact(_waiting.event, "p", VoiceEvents.CHAT)): return
	var w := _waiting
	_waiting = null
	if OWN.has(w.person.role) and w.person.via == null: w.person = own_person(w.person.role)
	if w.person != null and _try(w.event, w.person) != "": _again[w.event] = _clock + float(VoiceEvents.fact(w.event, "again", 10.0))


func _break_off(t: Talk) -> void:
	if not t.began: return
	if t.speaker != null and t.speaker.person == t.person: t.speaker.cut()
	_let_go(t, true)


func _let_go(t: Talk, hush: bool) -> void:
	if is_instance_valid(t.face):
		if hush: t.face.hush()
		if t.looks: t.face.look_towards(null)
	t.face = null
	t.looks = false


# --- Quiet moments ---

func _on_state(state: int, _ride: Ride) -> void:
	_idle_chat = _clock + VoiceEvents.between(rng, VoiceEvents.IDLE_CHAT_S)
	if state != RideManager.State.OTP and state != RideManager.State.PAYMENT: return
	_waiting = null
	# The code and the bill are read in peace.
	if near_talk != null and not _allowed_now(near_talk.event) and not (near_talk.began and near_talk.end - _clock < LAST_WORD_S):
		_break_off(near_talk)
		near_talk = null
	for t in far_talks: _break_off(t)
	far_talks.clear()


func _on_setting(key: String) -> void:
	if key in ["voice_jokes", "meme_audio"] and not settings.value(key):
		silence()
		comic.hush()
	if key in ["voice_jokes", "meme_audio", "meme_mode"]: _read_settings()


func _read_settings() -> void:
	music.on = bool(settings.value("meme_audio")) and bool(settings.value("voice_jokes"))
	bank.unfiltered = settings.value("meme_mode") == "unfiltered"


## What the background music should feel like.
func _mood() -> String:
	var hunt: Object = _main.get(&"chase")
	if hunt != null and bool(hunt.get(&"active")): return "chase"
	if _state() < RideManager.State.ONLINE or _state() == RideManager.State.OTP: return ""
	return "jam" if senses.in_jam() else "ride"


# --- Everything else steps back while somebody talks ---

func _move_duck(dt: float) -> void:
	var goal := DUCK_DB if near_talk != null and near_talk.speaker != null else 0.0
	if _duck == goal: return
	_duck = move_toward(_duck, goal, (DUCK_IN if goal < _duck else DUCK_OUT) * dt)
	for e in _duckers: e.volume_db = _duck


func _exit_tree() -> void:
	for e in _duckers: e.volume_db = 0.0
