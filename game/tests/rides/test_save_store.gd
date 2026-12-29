extends TestCase
const PATH := "user://test_store.json"


func _fresh() -> SaveStore:
	var s := SaveStore.new(PATH)
	s.erase()
	for f in DirAccess.get_files_at("user://"):
		if f.begins_with("test_store.json"): DirAccess.remove_absolute("user://" + f)
	return s


func _spoil(path: String) -> void:
	var bytes := FileAccess.get_file_as_bytes(path)
	bytes[bytes.size() / 2] = bytes[bytes.size() / 2] ^ 1
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_buffer(bytes)
	f.close()


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _two_saves() -> void:
	var s := _fresh()
	s.data = {"n": "one"}
	s.flush()
	s.data = {"n": "two"}
	s.flush()


func test_round_trip() -> void:
	_two_saves()
	var s := SaveStore.new(PATH)
	equal(s.load_all(), SaveStore.Status.OK, "status")
	equal(s.data, {"n": "two"}, "data")
	check(FileAccess.file_exists(PATH + ".bak"), "one backup")
	check(not FileAccess.file_exists(PATH + ".tmp"), "no leftover temp file")


func test_missing_save_is_new() -> void:
	equal(_fresh().load_all(), SaveStore.Status.NEW, "status")


func test_one_flipped_bit_falls_back_to_backup() -> void:
	_two_saves()
	_spoil(PATH)
	var s := SaveStore.new(PATH)
	equal(s.load_all(), SaveStore.Status.RECOVERED, "status")
	equal(s.data, {"n": "one"}, "backup data")
	# Saving again must not push the damaged file over the good backup.
	s.data = {"n": "three"}
	s.flush()
	_spoil(PATH)
	s = SaveStore.new(PATH)
	equal(s.load_all(), SaveStore.Status.RECOVERED, "status after second damage")
	equal(s.data, {"n": "one"}, "the good backup is still there")


func test_cut_short_and_garbage() -> void:
	_two_saves()
	_write(PATH, FileAccess.get_file_as_string(PATH).left(40))
	var s := SaveStore.new(PATH)
	equal(s.load_all(), SaveStore.Status.RECOVERED, "truncated main file")
	for junk: String in ["", "null", "[]", "{}", "{\"version\":1}", "{\"version\":1,\"payload\":5,\"checksum\":\"x\"}"]:
		_write(PATH, junk)
		_write(PATH + ".bak", junk)
		s = SaveStore.new(PATH)
		equal(s.load_all(), SaveStore.Status.LOST, "junk '%s'" % junk)
		equal(s.data, {}, "no data from junk")
	s.data = {"n": "new"}
	check(s.flush(), "can save again after a total loss")
	equal(SaveStore.new(PATH).load_all(), SaveStore.Status.OK, "status after that")


func test_killed_between_the_two_renames() -> void:
	_two_saves()
	# Main was moved to the backup, the finished temp file was not swapped in yet.
	DirAccess.rename_absolute(PATH, PATH + ".tmp")
	var s := SaveStore.new(PATH)
	equal(s.load_all(), SaveStore.Status.RECOVERED, "status")
	equal(s.data, {"n": "two"}, "the newer data wins over the backup")


func test_newer_version_is_kept() -> void:
	_fresh()
	var payload := "{\"future\":true}"
	_write(PATH, JSON.stringify({"version": 9, "checksum": payload.sha256_text(), "payload": payload}))
	var s := SaveStore.new(PATH)
	equal(s.load_all(), SaveStore.Status.NEWER, "status")
	s.data = {"n": "old app"}
	s.flush()
	s.flush()
	check(FileAccess.get_file_as_string(PATH + ".v9").contains("future"), "the newer save was moved aside")
