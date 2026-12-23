class_name PartDB
extends RefCounted
## Read-only part catalog loaded from data/parts.json. Adding a part is a data edit
## plus a model at assets/models/<id>.glb.

const PATH := "res://data/parts.json"

static var _parts: Dictionary = {}


static func all() -> Dictionary:
	if _parts.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		assert(parsed is Dictionary, "data/parts.json is missing or malformed")
		_parts = parsed
		_parts.make_read_only()
	return _parts


static func has(id: String) -> bool:
	return all().has(id)


static func display_name(id: String) -> String:
	return str(all()[id]["name"])


static func category(id: String) -> String:
	return str(all()[id]["cat"])


static func price(id: String) -> float:
	return float(all()[id]["price"])


static func stat(id: String, key: String) -> float:
	return float(all()[id].get(key, 0.0))
