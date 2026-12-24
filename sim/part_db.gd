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
	return float(all()[id].get(key, 0.0)) if has(id) else 0.0


## A text field such as "socket", or "" when the part has none.
static func text(id: String, key: String) -> String:
	return str(all()[id].get(key, "")) if has(id) else ""


## stat -> how it reads in a description.
const SPECS := [["tf", "%.1f TF"], ["ram", "%.0f GB"], ["capacity", "supplies %.0f W"], ["watts", "uses %.0f W"], ["cooling", "cooling +%.0f"], ["gpu_slots", "%.0f GPU slot(s)"], ["bays", "%.0f card slots"], ["rent", "earns $%.0f/min"], ["ai_slots", "holds %.0f AIs"]]


## The numbers that matter for a part, in one line.
static func specs(id: String) -> String:
	var parts: Array[String] = []
	for item: Array in SPECS:
		var value := stat(id, item[0])
		if value > 0.0:
			parts.append(Lang.t(item[1], [value]))
	if text(id, "socket") != "":
		parts.append(Lang.t("socket %s", [text(id, "socket")]))
	return " · ".join(parts)
