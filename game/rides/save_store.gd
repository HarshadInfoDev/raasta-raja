class_name SaveStore
extends RefCounted
## Versioned JSON with a checksum. Written to a temporary file, then swapped in, keeping one backup.
## `data` holds one Dictionary per area ("rides", "wallet", ...). Change it, then call flush().

enum Status {
	NEW,       ## no save existed
	OK,
	RECOVERED, ## the main file was missing or damaged, an older or half-swapped good copy was used
	LOST,      ## files existed but none was readable
	NEWER,     ## written by a newer app; it was moved aside and not touched
}

const VERSION: int = 1

var path: String
var data: Dictionary = {}
var status: Status = Status.NEW

## Only a main file known to be good may replace the backup.
var _main_good: bool = false


func _init(save_path: String) -> void:
	path = save_path


func load_all() -> Status:
	data = {}
	_main_good = false
	var any_file: bool = false
	# A finished .tmp beside a missing or damaged main file is newer than the backup.
	for p: String in [path, path + ".tmp", path + ".bak"]:
		if not FileAccess.file_exists(p): continue
		any_file = true
		var found: Variant = _read(p)
		if found is Dictionary:
			data = found
			_main_good = p == path
			status = Status.OK if _main_good else Status.RECOVERED
			return status
		if found is int and int(found) > VERSION:
			var aside: String = "%s.v%d" % [path, int(found)]
			if DirAccess.rename_absolute(p, aside) != OK: push_error("SaveStore: cannot move %s aside" % p)
			status = Status.NEWER
			return status
	status = Status.LOST if any_file else Status.NEW
	if status == Status.LOST: push_warning("SaveStore: no readable copy of %s" % path)
	return status


func flush() -> bool:
	var payload: String = JSON.stringify(data, "", true, true)
	var text: String = JSON.stringify({"version": VERSION, "checksum": payload.sha256_text(), "payload": payload})
	var tmp: String = path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("SaveStore: cannot write %s (%s)" % [tmp, error_string(FileAccess.get_open_error())])
		return false
	f.store_string(text)
	f.flush()
	var write_error: Error = f.get_error()
	f.close()
	if write_error != OK:
		push_error("SaveStore: write failed (%s)" % error_string(write_error))
		return false
	if _main_good and FileAccess.file_exists(path):
		if DirAccess.rename_absolute(path, path + ".bak") != OK:
			push_error("SaveStore: cannot rotate the backup")
			return false
	_main_good = false
	if DirAccess.rename_absolute(tmp, path) != OK:
		push_error("SaveStore: cannot swap in the new save")
		return false
	_main_good = true
	return true


func erase() -> void:
	for p: String in [path, path + ".tmp", path + ".bak"]:
		if FileAccess.file_exists(p): DirAccess.remove_absolute(p)
	data = {}
	_main_good = false
	status = Status.NEW


## The data Dictionary, or the version number if it is newer than this app, or null if damaged.
func _read(p: String) -> Variant:
	var outer: Variant = _parse(FileAccess.get_file_as_bytes(p).get_string_from_utf8())
	if not outer is Dictionary: return null
	var payload: Variant = outer.get("payload")
	if not payload is String or outer.get("checksum") != (payload as String).sha256_text(): return null
	var version: int = int(outer.get("version", 0))
	if version > VERSION: return version
	if version < 1: return null
	return _parse(payload)


static func _parse(text: String) -> Variant:
	var json := JSON.new()
	return json.data if json.parse(text) == OK else null


## JSON numbers are floats, so exact integers (money, seeds) travel as text.
static func pack_int(v: int) -> String:
	return str(v)


static func unpack_int(v: Variant, fallback: int = 0) -> int:
	if v is String and (v as String).is_valid_int(): return (v as String).to_int()
	push_error("SaveStore: expected an integer as text, got %s" % str(v))
	return fallback
