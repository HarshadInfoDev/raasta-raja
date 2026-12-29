class_name MemePacks
extends Node
## The player's own clips: MP3, WAV and OGG in user://meme_packs/<pack>/. A file belongs to the event its name begins
## with ("crash_big_1.mp3") or to the one chosen on the pack screen, kept in pack.json beside the files.
## Files are read and decoded on a worker thread. A broken or too large one is skipped and named in `problems`.
## Nothing leaves the phone.

signal scanned

const DIR := "user://meme_packs/"
const GROUP := &"meme_packs"
const MINE := "my_sounds"            ## the pack that imported files go into
const ENDINGS: PackedStringArray = ["mp3", "wav", "ogg"]
const MAX_S := 8.0
const MIN_S := 0.1
const MAX_BYTES := 2 * 1024 * 1024
const MAX_CLIPS := 60
const CACHE_BYTES := 6 * 1024 * 1024
enum {LOADING, READY, MISSING}

class Clip:
	var pack: String
	var file: String
	var event := ""                 ## "" = not bound to anything yet
	var seconds := 0.0
	var turn := 0
	func path(root: String) -> String: return root + pack + "/" + file

class Pack:
	var name: String
	var on := true
	var replace := false            ## true: instead of the game's own lines, false: mixed with them
	var clips: Array[Clip] = []

var root := DIR                      ## tests use another folder
var packs: Array[Pack] = []
var problems: Array[Dictionary] = [] ## {pack, file, reason}: the pack screen has words for the reasons
var busy: bool:
	get: return _job >= 0
var _job := -1                       ## the running scan
var _again := false
var _by_event: Dictionary = {}       ## event -> Array[Clip], only packs that are on
var _replaced: Dictionary = {}       ## event -> true
var _turn := 0
var _streams: Dictionary = {}        ## path -> [AudioStream or null, bytes], oldest first
var _loads: Dictionary = {}          ## path -> [task id, result Array]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group(GROUP)              # the pack screen tells everybody when something has changed
	scan()


func _exit_tree() -> void:
	if _job >= 0: WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	for path: String in _loads: WorkerThreadPool.wait_for_task_completion(_loads[path][0])
	_loads.clear()


# --- What is there ---

## Looks at all packs in the background, then `scanned`.
func scan() -> void:
	if _job >= 0:
		_again = true
		return
	var found: Array = [[], []]
	_job = WorkerThreadPool.add_task(_look.bind(root, found), false, "meme packs")
	set_process(true)
	_found = found

var _found: Array = []


func _process(_dt: float) -> void:
	if _job < 0:
		set_process(false)
		return
	if not WorkerThreadPool.is_task_completed(_job): return
	WorkerThreadPool.wait_for_task_completion(_job)
	_job = -1
	packs.assign(_found[0])
	problems.assign(_found[1])
	_found = []
	_sort()
	scanned.emit()
	if _again:
		_again = false
		scan()


## Runs on a worker thread: touches nothing but its arguments.
static func _look(dir: String, out: Array) -> void:
	if not DirAccess.dir_exists_absolute(dir): return
	var many := 0
	var names := DirAccess.get_directories_at(dir)
	names.sort()
	for name in names:
		var p := Pack.new()
		p.name = name
		var card := _card(dir + name)
		p.on = bool(card.get("on", true))
		p.replace = str(card.get("mode", "mix")) == "replace"
		var chosen: Dictionary = card.get("events", {}) if card.get("events", {}) is Dictionary else {}
		var files := DirAccess.get_files_at(dir + name)
		files.sort()
		for f in files:
			if not ENDINGS.has(f.get_extension().to_lower()): continue
			if many >= MAX_CLIPS:
				out[1].append({"pack": name, "file": f, "reason": "many"})
				continue
			var read := read_sound(dir + name + "/" + f)
			if read[1] != "":
				out[1].append({"pack": name, "file": f, "reason": read[1]})
				continue
			var c := Clip.new()
			c.pack = name
			c.file = f
			c.seconds = (read[0] as AudioStream).get_length()
			c.event = str(chosen.get(f, event_in(f)))
			if c.event != "" and not VoiceEvents.TABLE.has(c.event): c.event = ""
			p.clips.append(c)
			many += 1
		out[0].append(p)


static func _card(folder: String) -> Dictionary:
	var path := folder + "/pack.json"
	if not FileAccess.file_exists(path): return {}
	var j := JSON.new()
	return j.data if j.parse(FileAccess.get_file_as_string(path)) == OK and j.data is Dictionary else {}


## The longest event name the file name begins with: "crash_big_1.mp3" -> "crash_big".
static func event_in(file: String) -> String:
	var name := file.get_basename().to_lower().replace(" ", "_").replace("-", "_")
	var best := ""
	for e: String in VoiceEvents.TABLE:
		if e.length() > best.length() and (name == e or name.begins_with(e) and name[e.length()] in "_0123456789 ("): best = e
	return best


# --- Reading a file ---

## [AudioStream or null, reason or ""]. Goes by what is inside, not by the ending. Any thread.
static func read_sound(path: String) -> Array:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return [null, "unreadable"]
	if f.get_length() > MAX_BYTES: return [null, "big"]
	var b := f.get_buffer(MAX_BYTES + 1)
	f.close()
	return sound_from(b)


static func sound_from(b: PackedByteArray) -> Array:
	if b.size() > MAX_BYTES: return [null, "big"]
	var s: AudioStream = null
	match kind_of(b):
		"ogg": if _whole_ogg(b): s = AudioStreamOggVorbis.load_from_buffer(b)
		"wav": if _whole_wav(b): s = AudioStreamWAV.load_from_buffer(b)
		"mp3": s = AudioStreamMP3.load_from_buffer(b)
		_: return [null, "kind"]
	if s == null: return [null, "broken"]
	var seconds := s.get_length()
	if not is_finite(seconds) or seconds < MIN_S: return [null, "broken"]
	if seconds > MAX_S: return [null, "long"]
	if s is AudioStreamWAV: (s as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_DISABLED
	else: s.set("loop", false)
	return [s, ""]


## By the first bytes; a file from the Android picker often has no name to go by.
static func kind_of(b: PackedByteArray) -> String:
	if b.size() < 64: return ""
	var head := b.slice(0, 4).get_string_from_ascii()
	if head == "OggS": return "ogg"
	if head == "RIFF" and b.slice(8, 12).get_string_from_ascii() == "WAVE": return "wav"
	if head.begins_with("ID3") or b[0] == 0xFF and (b[1] & 0xE6) == 0xE2: return "mp3"
	return ""


## Only sound chunks that lie inside the file, in a format the engine reads.
static func _whole_wav(b: PackedByteArray) -> bool:
	var at := 12
	var format := false
	while at + 8 <= b.size():
		var id := b.slice(at, at + 4).get_string_from_ascii()
		var n := b.decode_u32(at + 4)
		if at + 8 + n > b.size(): return false
		if id == "fmt ":
			if n < 16: return false
			var channels := b.decode_u16(at + 10)
			var rate := b.decode_u32(at + 12)
			var bits := b.decode_u16(at + 22)
			format = b.decode_u16(at + 8) in [1, 3, 0xFFFE] and channels in [1, 2] and rate >= 4000 and rate <= 192000 and bits in [8, 16, 24, 32]
		elif id == "data": return format and n > 0
		at += 8 + n + (n & 1)
	return false


## Every page must be complete and lead to the next one, and the first packet must be Vorbis.
static func _whole_ogg(b: PackedByteArray) -> bool:
	var at := 0
	var pages := 0
	while at + 27 <= b.size():
		if b[at] != 0x4F or b[at + 1] != 0x67 or b[at + 2] != 0x67 or b[at + 3] != 0x53: return false
		var parts := b[at + 26]
		if at + 27 + parts > b.size(): return false
		var n := 27 + parts
		for i in parts: n += b[at + 27 + i]
		if at + n > b.size(): return false
		if pages == 0 and b.slice(at + 27 + parts, at + 27 + parts + 7) != PackedByteArray([1, 0x76, 0x6F, 0x72, 0x62, 0x69, 0x73]): return false
		pages += 1
		at += n
	return pages >= 2 and at == b.size()


# --- Playing: the same three calls as VoiceBank ---

func _sort() -> void:
	_by_event.clear()
	_replaced.clear()
	for p in packs:
		if not p.on: continue
		for c in p.clips:
			if c.event == "": continue
			if not _by_event.has(c.event): _by_event[c.event] = []
			_by_event[c.event].append(c)
			if p.replace: _replaced[c.event] = true


func has_clip(event: String) -> bool: return _by_event.has(event)
func replaces(event: String) -> bool: return _replaced.has(event)


## The one that was heard longest ago, with a little luck among the older half.
func pick(event: String, rng: RandomNumberGenerator) -> Clip:
	var fit: Array = (_by_event.get(event, []) as Array).duplicate()
	if fit.is_empty(): return null
	fit.sort_custom(func(a: Clip, b: Clip) -> bool: return a.turn < b.turn)
	var c: Clip = fit[rng.randi() % ceili(fit.size() / 2.0)]
	_turn += 1
	c.turn = _turn
	return c


func request(path: String) -> void:
	if _streams.has(path) or _loads.has(path): return
	var out: Array = []
	_loads[path] = [WorkerThreadPool.add_task(func() -> void: out.append_array(read_sound(path)), false, "meme clip"), out]


func state(path: String) -> int:
	if _loads.has(path):
		if not WorkerThreadPool.is_task_completed(_loads[path][0]): return LOADING
		WorkerThreadPool.wait_for_task_completion(_loads[path][0])
		var out: Array = _loads[path][1]
		_loads.erase(path)
		_streams[path] = [out[0], _weight(out[0])]
		var sum := 0
		for k: String in _streams: sum += _streams[k][1]
		while sum > CACHE_BYTES and _streams.size() > 1:
			var old: String = _streams.keys()[0]
			sum -= _streams[old][1]
			_streams.erase(old)
	return READY if _streams.has(path) and _streams[path][0] != null else MISSING


func stream(path: String) -> AudioStream:
	return _streams[path][0] if _streams.has(path) else null


static func _weight(s: AudioStream) -> int:
	if s is AudioStreamWAV: return (s as AudioStreamWAV).data.size()
	if s is AudioStreamMP3: return (s as AudioStreamMP3).data.size()
	return int(s.get_length() * 24000.0) if s != null else 0


func cached_bytes() -> int:
	var sum := 0
	for k: String in _streams: sum += _streams[k][1]
	return sum


# --- Changes from the pack screen ---

func pack(name: String) -> Pack:
	for p in packs: if p.name == name: return p
	return null


func set_on(p: Pack, on: bool) -> void:
	p.on = on
	_save(p)


func set_replace(p: Pack, on: bool) -> void:
	p.replace = on
	_save(p)


func bind_clip(c: Clip, event: String) -> void:
	c.event = event
	_save(pack(c.pack))


func delete_clip(c: Clip) -> void:
	var p := pack(c.pack)
	if p == null: return
	p.clips.erase(c)
	_streams.erase(c.path(root))
	if DirAccess.remove_absolute(c.path(root)) != OK: push_error("MemePacks: cannot delete " + c.path(root))
	_save(p)


func _save(p: Pack) -> void:
	_sort()
	if p == null: return
	var events := {}
	for c in p.clips: events[c.file] = c.event
	DirAccess.make_dir_recursive_absolute(root + p.name)
	var f := FileAccess.open(root + p.name + "/pack.json", FileAccess.WRITE)
	if f == null:
		push_error("MemePacks: cannot write the card of " + p.name)
		return
	f.store_string(JSON.stringify({"on": p.on, "mode": "replace" if p.replace else "mix", "events": events}, "\t"))


## Copies picked files (paths, or content:// addresses from Android) into the player's own pack.
## `done` gets the refused ones as {file, reason}.
func import_files(paths: PackedStringArray, done: Callable) -> void:
	var refused: Array[Dictionary] = []
	var many := 0
	for p in packs: many += p.clips.size()
	for path in paths:
		# Read here, because Android gives its content:// files to the main thread; checked and written over there.
		var why := "many" if many >= MAX_CLIPS else ""
		var bytes := PackedByteArray()
		if why == "":
			var f := FileAccess.open(path, FileAccess.READ)
			if f == null: why = "unreadable"
			elif f.get_length() > MAX_BYTES: why = "big"
			else: bytes = f.get_buffer(MAX_BYTES + 1)
		var out: Array = [why]
		if why == "":
			var id := WorkerThreadPool.add_task(_keep_file.bind(name_of(path), bytes, root + MINE + "/", out), false, "meme import")
			while is_inside_tree() and not WorkerThreadPool.is_task_completed(id): await get_tree().process_frame
			WorkerThreadPool.wait_for_task_completion(id)
			if not is_inside_tree(): return
		if out[0] == "": many += 1
		else: refused.append({"pack": MINE, "file": name_of(path), "reason": out[0]})
	scan()
	await scanned
	done.call(refused)


static func _keep_file(name: String, bytes: PackedByteArray, to: String, out: Array) -> void:
	out[0] = sound_from(bytes)[1]
	if out[0] != "": return
	DirAccess.make_dir_recursive_absolute(to)
	var ending := "." + kind_of(bytes)
	var file := name + ending
	var n := 2
	while FileAccess.file_exists(to + file):
		file = "%s_%d%s" % [name, n, ending]
		n += 1
	var f := FileAccess.open(to + file, FileAccess.WRITE)
	if f == null or not f.store_buffer(bytes): out[0] = "unwritten"


## A file name that is safe on every phone, also from an address such as content://.../document/primary%3ADownload%2Fhorn.mp3
static func name_of(path: String) -> String:
	var last := path.uri_decode().replace("\\", "/").get_slice("?", 0)
	last = last.substr(maxi(last.rfind("/"), last.rfind(":")) + 1)
	if ENDINGS.has(last.get_extension().to_lower()): last = last.get_basename()
	last = last.validate_filename().replace(".", "_").strip_edges().left(40)
	return last if last != "" else "sound"


func clips_left() -> int:
	return packs.reduce(func(n: int, p: Pack) -> int: return n + p.clips.size(), 0)
