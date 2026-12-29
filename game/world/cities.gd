class_name Cities
extends RefCounted
## The list of cities the player can choose, read from packs/cities.json. A new city needs a pack and a line there, no code.

const FILE := "res://world/packs/cities.json"
static var _list: Array = []

static func list() -> Array:
	if _list.is_empty():
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(FILE))
		if v is Array: _list = v
		else: push_error("Cities: cannot read " + FILE)
	return _list

static func has(id: String) -> bool:
	return list().any(func(c: Dictionary) -> bool: return c.id == id)

## The first city of the list when the id is unknown.
static func pack_path(id: String) -> String:
	for c: Dictionary in list(): if c.id == id: return c.pack
	push_error("Cities: unknown city " + id)
	return list()[0].pack

static func title(id: String, language: String) -> String:
	for c: Dictionary in list(): if c.id == id: return c.name.get(language, c.name.en)
	return id
