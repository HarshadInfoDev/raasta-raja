class_name VoiceBank
extends RefCounted
## All recorded lines: which exist, who can say them, which were heard lately, and their sound files.
## lines.csv has the texts, voices.json the voices, clips.json the recordings. Without a recording there is only text.

class Line:
	var id: String
	var event: String
	var role: String
	var sex: String
	var age: String
	var mood: String
	var weight: float
	var cheeky := false            ## only in Unfiltered Mode
	var text: Dictionary           ## language -> subtitle
	var clips: Dictionary = {}     ## language -> {voice id -> [seconds, mouth]}
	var said_at := -INF
	var turn := 0                  ## counts up with every line that is said; 0 = not yet

class Clip:
	var line: Line
	var language: String
	var voice: String
	var text: String
	var path := ""                 ## "" = there is no recording
	var custom := false            ## the player's own file, loaded by MemePacks
	var seconds: float
	var mouth := ""

const LINES := "res://audio/voice/lines.csv"
const VOICES := "res://audio/voice/voices.json"
const CLIPS := "res://assets/voice/clips.json"
const SOUNDS := "res://assets/voice/"
const COLUMNS: PackedStringArray = ["id", "event", "role", "sex", "age", "mood", "weight", "en", "gu", "hi", "tone"]
const LANGUAGES: PackedStringArray = ["en", "gu", "hi"]
const CHEEKY_WEIGHT := 1.6          ## who asks for Unfiltered Mode wants to hear it
const REST_SHARE := 0.6            ## share of a pool that must have its turn before a line comes back
const REST_S := 90.0
const CACHE := 10                  ## sound files kept in memory
enum {LOADING, READY, MISSING}

static var _shared: VoiceBank

var unfiltered := false
var shown := ""                   ## language of the subtitles, "" = the one that is spoken
var now := 0.0                     ## seconds, moved on by the director
var lines: Dictionary = {}         ## id -> Line
var voices: Dictionary = {}        ## id -> {role, sex, age, bodies}
## Tests give their own func(path) -> AudioStream (or null). Not set: files, loaded in the background.
var loader: Callable
var _pools: Dictionary = {}        ## "event/role" -> Array[Line]
var _spoken_in: Dictionary = {}    ## language -> {voice id: true}
var _turn := 0
var _streams: Dictionary = {}      ## path -> AudioStream, oldest first; null = missing
var _asked: Dictionary = {}        ## path -> true while it loads


## One for the whole session, so nobody repeats himself after a visit to the title screen.
var left_out: PackedStringArray = []  ## lines that make no sense in the vehicle of today
static func shared() -> VoiceBank:
	if _shared == null:
		_shared = VoiceBank.new()
		_shared.load_files()
	return _shared


static func has_files() -> bool:
	return FileAccess.file_exists(LINES)


func load_files() -> void:
	if not has_files():
		push_error("VoiceBank: %s is missing, nobody will talk" % LINES)
		return
	add_lines(FileAccess.get_file_as_string(LINES))
	voices = _json(VOICES)
	add_clips(_json(CLIPS))


static func _json(path: String) -> Dictionary:
	var j := load(path) as JSON if ResourceLoader.exists(path) else null
	if j == null or not j.data is Dictionary:
		push_error("VoiceBank: cannot read " + path)
		return {}
	return j.data


## Rows as in lines.csv, first row the column names.
func add_lines(csv: String) -> void:
	var rows := _rows(csv)
	if rows.is_empty() or rows[0] != COLUMNS and rows[0] != COLUMNS.slice(0, -1):      # the last column is optional
		push_error("VoiceBank: the columns must be " + ",".join(COLUMNS))
		return
	for r in rows.slice(1):
		if r.size() == 1 and r[0].strip_edges() == "": continue
		if r.size() != rows[0].size() or not VoiceEvents.TABLE.has(r[1]) or lines.has(r[0]):
			push_error("VoiceBank: bad, unknown or double line '%s'" % ",".join(r).left(80))
			continue
		var l := Line.new()
		l.id = r[0]; l.event = r[1]; l.role = r[2]; l.sex = r[3]; l.age = r[4]; l.mood = r[5]
		l.weight = maxf(float(r[6]), 0.01) if r[6].is_valid_float() else 1.0
		l.text = {"en": r[7], "gu": r[8], "hi": r[9]}
		if r.size() == COLUMNS.size():
			l.cheeky = r[10] == "cheeky"
			if r[10] != "" and not l.cheeky: push_error("VoiceBank: unknown tone of " + l.id)
		if l.cheeky: l.weight *= CHEEKY_WEIGHT
		lines[l.id] = l
		var key := l.event + "/" + l.role
		if not _pools.has(key): _pools[key] = []
		_pools[key].append(l)


## Comma-separated cells with "quotes" where needed.
static func _rows(csv: String) -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	for raw in csv.trim_prefix("\ufeff").split("\n"):
		var row: PackedStringArray = []
		var cell := ""
		var quoted := false
		var s := raw.trim_suffix("\r")
		var i := 0
		while i < s.length():
			var c := s[i]
			if quoted and c == "\"" and i + 1 < s.length() and s[i + 1] == "\"":
				cell += c
				i += 1
			elif c == "\"": quoted = not quoted
			elif c == "," and not quoted:
				row.append(cell)
				cell = ""
			else: cell += c
			i += 1
		row.append(cell)
		out.append(row)
	return out


## As in clips.json.
func add_clips(clips: Dictionary) -> void:
	for id: String in clips:
		if not lines.has(id):
			push_error("VoiceBank: a recording of the unknown line " + id)
			continue
		var l: Line = lines[id]
		for lang: String in clips[id]:
			var by_voice := {}
			for c: Dictionary in clips[id][lang]:
				by_voice[c.v] = [float(c.s), str(c.m)]
				if not _spoken_in.has(lang): _spoken_in[lang] = {}
				_spoken_in[lang][c.v] = true
			l.clips[lang] = by_voice


func has_pool(event: String, role: String) -> bool:
	return _pools.has(event + "/" + role)


func pool(event: String, role: String) -> Array:
	return _pools.get(event + "/" + role, [])


## The voice of a person: always the same one for the same body, role and salt. "" when nobody fits.
## Pass "" as body for people who are never seen, such as the drivers of other vehicles.
func voice_for(body: String, role: String, lang: String, salt: int) -> String:
	var spoken: Dictionary = _spoken_in.get(lang, {})
	var sex := str(HumanBody.facts(body).get("sex", "")) if body != "" else ""
	var fit: Array[String] = []
	var best := 0
	for id: String in voices:
		if not spoken.is_empty() and not spoken.has(id): continue
		var v: Dictionary = voices[id]
		var score := 0
		if body == "": score = 4
		elif (v.get("bodies", []) as Array).has(body): score = 4
		elif v.get("sex", "") == sex: score = 1
		else: continue
		if (v.get("role", []) as Array).has(role): score += 2
		elif body == "": continue
		if score > best:
			best = score
			fit.clear()
		if score == best: fit.append(id)
	if fit.is_empty(): return ""
	fit.sort()
	return fit[posmod(hash(salt), fit.size())]


## Chooses a line and remembers it as said. `who` is a voice id, or {sex, age} and perhaps {voice}.
## Null when nothing fits or everything that fits was heard too recently.
func pick(event: String, role: String, who: Variant, lang: String, rng: RandomNumberGenerator) -> Clip:
	var facts: Dictionary = {}
	if who is Dictionary: facts = who
	elif voices.has(who): facts = (voices[who] as Dictionary).merged({"voice": who})
	var voice := str(facts.get("voice", ""))
	var fit: Array[Line] = []
	var voiced: Array[Line] = []
	for l: Line in pool(event, role):
		if l.cheeky and not unfiltered or left_out.has(l.id): continue
		if (l.clips.get(lang, {}) as Dictionary).has(voice): voiced.append(l)      # whoever recorded it may say it
		elif _suits(l.sex, facts.get("sex", "any")) and _suits(l.age, facts.get("age", "any")): fit.append(l)
	if not voiced.is_empty(): fit = voiced
	if fit.is_empty(): return null
	fit.sort_custom(func(a: Line, b: Line) -> bool: return a.turn < b.turn)
	var free := fit.size() - mini(floori(fit.size() * REST_SHARE), fit.size() - 1)
	var sum := 0.0
	var fresh: Array[Line] = []
	for i in fit.size():
		var l := fit[i]
		if l.turn > 0 and (i >= free or now - l.said_at < REST_S): continue
		fresh.append(l)
		sum += l.weight
	if fresh.is_empty(): return null
	var at := rng.randf() * sum
	var chosen: Line = fresh[-1]
	for l in fresh:
		at -= l.weight
		if at <= 0.0:
			chosen = l
			break
	_turn += 1
	chosen.turn = _turn
	chosen.said_at = now
	return clip_of(chosen, voice, lang)


static func _suits(wanted: String, actual: String) -> bool:
	return wanted == "any" or actual == "any" or wanted == actual


func clip_of(l: Line, voice: String, lang: String) -> Clip:
	var c := Clip.new()
	c.line = l
	c.language = lang
	c.voice = voice
	c.text = l.text.get(shown if shown != "" else lang, l.text.en)
	c.seconds = 0.9 + c.text.length() * 0.055      # time to read it
	var made: Dictionary = l.clips.get(lang, {})
	if made.has(voice):
		c.path = SOUNDS + "%s/%s__%s.ogg" % [lang, l.id, voice]
		c.seconds = made[voice][0]
		c.mouth = made[voice][1]
	return c


# --- The sound files ---

## Starts loading in the background. Call it as soon as the line is chosen; the speaker needs a moment to react anyway.
func request(c: Clip) -> void:
	if c.path == "" or _streams.has(c.path) or _asked.has(c.path): return
	if loader.is_valid(): _keep(c.path, loader.call(c.path) as AudioStream)
	elif not ResourceLoader.exists(c.path) or ResourceLoader.load_threaded_request(c.path) != OK: _keep(c.path, null)
	else: _asked[c.path] = true


func state(c: Clip) -> int:
	if c.path == "": return MISSING
	if _asked.has(c.path):
		var s := ResourceLoader.load_threaded_get_status(c.path)
		if s == ResourceLoader.THREAD_LOAD_IN_PROGRESS: return LOADING
		_asked.erase(c.path)
		_keep(c.path, ResourceLoader.load_threaded_get(c.path) as AudioStream if s == ResourceLoader.THREAD_LOAD_LOADED else null)
	return READY if _streams.get(c.path) != null else MISSING


func stream(c: Clip) -> AudioStream:
	return _streams.get(c.path)


func _keep(path: String, s: AudioStream) -> void:
	if s == null: push_error("VoiceBank: missing recording " + path)
	_streams[path] = s
	while _streams.size() > CACHE: _streams.erase(_streams.keys()[0])


func cached() -> int:
	return _streams.size()
